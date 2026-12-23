#!/usr/bin/env python3
"""Makes every sound in the game from nothing but arithmetic.

    python3 tools/make_sounds.py            all of them, in parallel
    python3 tools/make_sounds.py shot1      just one
"""
import array, math, os, random, sys, wave
from multiprocessing import Pool

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sounds")
TAU = math.tau


def n(sec):
    return int(sec * RATE)


def save(name, buf, peak=0.9):
    if isinstance(buf[0], list):         # left and right: soft sounds, half the rate is enough
        two = [low(side[-RATE // 10:] + side, 9000)[RATE // 10::2] for side in buf]   # warmed up, or the loop clicks
        top = max(max(abs(x) for x in side) for side in two)
        data = array.array("h", (int(x / top * peak * 32767) for pair in zip(*two) for x in pair))
        with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
            w.setnchannels(2); w.setsampwidth(2); w.setframerate(RATE // 2)
            w.writeframes(data.tobytes())
        return
    top = max(1e-9, max(abs(x) for x in buf))
    data = array.array("h", (int(max(-1, min(1, x / top * peak)) * 32767) for x in buf))
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(data.tobytes())


def noise(rnd, count):
    return [rnd.uniform(-1, 1) for _ in range(count)]


def low(buf, cut):
    """One-pole low-pass; cut is Hz, or a function of seconds."""
    y, out = 0.0, []
    f = cut if callable(cut) else None
    k = 0 if f else 1 - math.exp(-TAU * cut / RATE)
    for i, x in enumerate(buf):
        if f and i % 32 == 0:
            k = 1 - math.exp(-TAU * f(i / RATE) / RATE)
        y += k * (x - y)
        out.append(y)
    return out


def high(buf, cut):
    return [a - b for a, b in zip(buf, low(buf, cut))]


def sweep(count, freq, shape=math.sin):
    ph, out = 0.0, []
    for i in range(count):
        ph += TAU * freq(i / RATE) / RATE
        out.append(shape(ph))
    return out


def saw(p):
    return (p / TAU % 1.0) * 2 - 1


def square(p):
    return 1.0 if p % TAU < math.pi else -1.0


def env(buf, f):
    return [x * f(i / RATE) for i, x in enumerate(buf)]


def add(*parts):
    out = [0.0] * max(len(p) for p in parts)
    for p in parts:
        for i, x in enumerate(p):
            out[i] += x
    return out


def gain(buf, g):
    return [x * g for x in buf]


def drive(buf, g):
    return [math.tanh(x * g) for x in buf]


def loop(buf, fade):
    """Folds the end over the start so that it repeats without a click."""
    f = n(fade)
    body = buf[:-f]
    for i in range(f):
        k = i / f
        body[i] = body[i] * math.sqrt(k) + buf[len(body) + i] * math.sqrt(1 - k)
    return body


def shot(seed):
    r = random.Random(seed)
    top = 1750 + 90 * seed
    c = n(0.2)
    zap = env(sweep(c, lambda t: 150 + top * math.exp(-t * 34), square), lambda t: math.exp(-t * 24))
    body = env(sweep(c, lambda t: 62 + 260 * math.exp(-t * 45)), lambda t: math.exp(-t * 19))
    snap = env(high(noise(r, c), 3000), lambda t: math.exp(-t * 130))
    return drive(add(gain(low(zap, 5200), 0.55), gain(body, 1.1), gain(snap, 0.5)), 1.7)


def boom(seed, size):
    r = random.Random(seed)
    sec = 0.55 + size * 1.3
    c = n(sec)
    k = 7.5 / (1 + size * 2.4)
    thump = env(sweep(c, lambda t: 34 + (150 - 50 * size) * math.exp(-t * 15)), lambda t: math.exp(-t * k * 0.9))
    roar = env(low(noise(r, c), lambda t: 180 + (5200 - 1800 * size) * math.exp(-t * k * 1.3)), lambda t: math.exp(-t * k))
    crack = env(high(noise(r, c), 1800), lambda t: math.exp(-t * 42))
    bits = [0.0] * c
    for _ in range(int(8 + size * 22)):
        at, f, a = r.uniform(0.03, sec * 0.6), r.uniform(900, 3800), r.uniform(0.05, 0.2)
        for i in range(min(n(0.05), c - n(at))):
            bits[n(at) + i] += a * math.sin(TAU * f * i / RATE) * math.exp(-i / RATE * 90)
    out = drive(add(gain(thump, 1.3), gain(roar, 1.8), gain(crack, 0.5), bits), 1.8)
    return env(out, lambda t: min(1, (sec - t) / 0.08))


def boom_fuel():
    """A crack, a deep drop, then a long burning roll with echoes of itself."""
    r = random.Random(21)
    sec = 3.0
    c = n(sec)
    first = boom(6, 1.0)
    drop = env(sweep(c, lambda t: 27 + 120 * math.exp(-t * 5)), lambda t: math.exp(-t * 1.9))
    burn = env(low(noise(r, c), lambda t: 130 + 2600 * math.exp(-t * 1.5)), lambda t: min(1, t / 0.12) * math.exp(-t * 1.7))
    out = add(first, gain(drop, 1.0), gain(burn, 1.5))
    for k in range(6):
        at, b = n(0.10 + k * 0.085), boom(30 + k, 0.25)
        for i, x in enumerate(b[:c - at]):
            out[at + i] += x * 0.38 * 0.86 ** k
    return env(drive(out, 1.5), lambda t: min(1, max(0, (sec - t) / 0.4)))


def whoosh(seed):
    r = random.Random(seed)
    sec = 0.62
    hump = lambda t: math.exp(-((t - 0.24) / 0.105) ** 2)
    a = low(noise(r, n(sec)), lambda t: 350 + 3200 * hump(t))
    return env(high(a, 180), hump)


def hit():
    r = random.Random(5)
    c = n(0.9)
    metal = [sum(math.sin(TAU * f * i / RATE) * math.exp(-i / RATE * d) for f, d in ((213, 7), (347, 9), (571, 13), (889, 17))) * 0.22 for i in range(c)]
    slam = env(sweep(c, lambda t: 40 + 130 * math.exp(-t * 22)), lambda t: math.exp(-t * 6))
    crush = env(low(noise(r, c), 2600), lambda t: math.exp(-t * 15))
    return drive(add(metal, gain(slam, 1.4), gain(crush, 1.6)), 2.0)


def chip():
    r = random.Random(9)
    c = n(0.12)
    return add(env(high(noise(r, c), 1500), lambda t: math.exp(-t * 60)), env(sweep(c, lambda t: 420 + 500 * math.exp(-t * 60)), lambda t: math.exp(-t * 45)))


def metal(seed, base, sec, fade, bite):
    """Something hard on steel: bent overtones that die one by one, and a click."""
    r = random.Random(seed)
    c = n(sec)
    parts = [env(high(noise(r, c), 2500), lambda t: bite * math.exp(-t * 90))]
    for k, m in enumerate((1.0, 1.52, 2.31, 2.97, 4.16, 5.43)):
        f = base * m * r.uniform(0.985, 1.015)
        parts.append(env(sweep(c, lambda t, f=f: f), lambda t, k=k: 0.6 / (1 + k * 0.45) * math.exp(-t * fade * (1 + k * 0.4))))
    return env(add(*parts), lambda t: min(1, t / 0.001, (sec - t) / 0.02))


def crash():
    return drive(add(metal(5, 92, 1.5, 3.2, 1.2), gain(metal(6, 231, 1.5, 4.5, 0.5), 0.6), gain(boom(8, 0.3), 0.7)), 1.6)


def engine():
    r = random.Random(3)
    c = n(2.4)
    hum = [0.5 * saw(TAU * 55 * i / RATE) + 0.5 * saw(TAU * 55.42 * i / RATE + 1) + 0.6 * math.sin(TAU * 27.5 * i / RATE) for i in range(c)]
    return loop(add(low(hum, 240), gain(low(noise(r, c), 420), 1.3)), 0.4)


def rush():
    r = random.Random(4)
    c = n(2.4)
    return loop(add(gain(high(low(noise(r, c), 2200), 300), 1.0), gain(low(noise(r, c), 160), 2.2)), 0.4)


def alarm():
    c = n(0.42)
    return env(low(sweep(c, lambda t: 620 if t < 0.16 else 465, square), 1900), lambda t: min(1, t / 0.005) * (1 if t < 0.32 else max(0, (0.42 - t) / 0.1)))


def powerdown():
    c = n(1.6)
    return env(low(sweep(c, lambda t: 30 + 190 * math.exp(-t * 2.4), saw), 900), lambda t: min(1, t / 0.01) * max(0, 1 - t / 1.6))


BEAT = 60 / 96
LONG = n(BEAT * 4 * 16)          # both layers of the music: 16 bars, exactly
# Four chords of four bars: bass, then the voices above it.
CHORDS = [(55.0, [110.0, 164.81, 246.94, 261.63, 329.63]), (43.65, [87.31, 130.81, 220.0, 246.94, 329.63]),
          (41.20, [82.41, 123.47, 196.0, 246.94, 293.66]), (36.71, [73.42, 110.0, 174.61, 220.0, 329.63])]


def wrap(buf, count):
    """What rings on past the end comes back at the start: no seam."""
    out = buf[:count] + [0.0] * (count - len(buf))
    for i in range(count, len(buf)):
        out[i % count] += buf[i]
    return out


def music_calm():
    """Wide, slow and dark: strings of detuned saws that open and close, over a
    low drone. Left and right are out of step, so it fills the room."""
    sides = []
    bar = n(BEAT * 4)
    for side in (0, 1):
        r = random.Random(70 + side)
        out = [0.0] * (LONG + n(3))
        for c, (root, voices) in enumerate(CHORDS):
            at, long = c * bar * 4, bar * 4 + n(2.4)
            sec = long / RATE
            mix = [0.0] * long
            for v, f in enumerate(voices):
                for det in (r.uniform(-0.0045, -0.001), r.uniform(0.001, 0.0045)):
                    ph, step, slow, deep = r.random(), f * (1 + det) / RATE, r.uniform(0.08, 0.2), r.uniform(0, TAU)
                    loud = [0.9, 0.8, 0.55, 0.5, 0.36][v]
                    for i in range(long):
                        ph += step
                        if ph >= 1:
                            ph -= 1
                        if i % 64 == 0:
                            swell = loud * (0.65 + 0.35 * math.sin(TAU * slow * i / RATE + deep))
                        mix[i] += (2 * ph - 1) * swell
            opened = lambda t: 420 + 1350 * (0.5 - 0.5 * math.cos(TAU * t / (sec - 2.4))) + 90 * math.sin(TAU * t * 0.31 + side)
            mix = low(low(mix, opened), lambda t: opened(t) * 1.6)
            drone = sweep(long, lambda t: root)
            air = band(noise(r, long), lambda t: 700 + 260 * math.sin(TAU * t / 7.3 + side * 2), 5.0)
            for i in range(long):
                t = i / RATE
                e = min(1, t / 2.4, (sec - t) / 2.4)
                out[(at + i) % LONG] += (mix[i] * 0.16 + drone[i] * 0.10 + air[i] * 0.22) * math.sin(e * math.pi / 2)
        sides.append(wrap(hall(out[:LONG], 2.6, 1.1), LONG))
    return sides


def music_drive():
    """The same bars with a pulse under them: a growling bass, a heavy drum in
    half time, metal and breath for the rhythm. No tune: danger has none."""
    r = random.Random(81)
    step = BEAT / 4
    out = [0.0] * LONG
    wet = [0.0] * LONG
    def put(to, at, buf, g):
        a = n(step * at)
        for i, x in enumerate(buf):
            to[(a + i) % LONG] += x * g
    accent = [1, 0, .5, .35, 0, .7, .3, .45, .85, 0, .5, .3, .6, .25, .75, .4]
    kick = env(sweep(n(0.5), lambda t: 41 + 125 * math.exp(-t * 30)), lambda t: min(1, t / 0.002) * math.exp(-t * 7))
    kick = drive(add(kick, gain(env(low(noise(r, n(0.5)), 2200), lambda t: math.exp(-t * 90)), 0.5)), 1.8)
    slam = env(band(noise(r, n(0.5)), lambda t: 420 + 900 * math.exp(-t * 18), 1.1), lambda t: math.exp(-t * 11))
    tom = env(sweep(n(0.6), lambda t: 72 + 70 * math.exp(-t * 14)), lambda t: math.exp(-t * 6.5))
    for s in range(16 * 16):
        bar, k = divmod(s, 16)
        root = CHORDS[bar // 4][0]
        a = accent[k]
        if a:
            f = root * (2 if k in (5, 14) else 1)
            # Two saws a hair apart growl; the filter opens more towards the end of each chord.
            c = n(step * 1.7)
            v = add(sweep(c, lambda t: f, saw), sweep(c, lambda t: f * 1.007, saw), sweep(c, lambda t: f * 2.003, saw))
            top = 420 + 1500 * a + 420 * (bar % 4)
            v = env(low(low(v, lambda t: 110 + top * math.exp(-t * 13)), 2600), lambda t: min(1, t / 0.004) * math.exp(-t * 7.5))
            put(out, s, drive(v, 1.3), 0.55 * a)
        if k in (0, 7) or k == 10 and bar % 2:
            put(out, s, kick, 0.95 if k == 0 else 0.6)
        if k == 8:
            put(out, s, slam, 1.1); put(wet, s, slam, 0.9)
        if k % 2 == 1 or k in (4, 12):
            put(out, s, env(high(noise(r, n(0.07)), 5200), lambda t: math.exp(-t * (55 if k % 4 else 28))), 0.05 + 0.05 * r.random())
        if bar % 4 == 3 and k in (11, 12, 14, 15):
            put(out, s, tom, 0.55); put(wet, s, tom, 0.5)
    # Before each new chord a breath is drawn in.
    for c in range(4):
        m = n(BEAT * 4)
        pull = env(band(noise(r, m), lambda t: 300 + 2400 * (t / (BEAT * 4)) ** 2, 1.6), lambda t: (t / (BEAT * 4)) ** 3)
        put(wet, c * 64 + 48, pull, 2.6)
    return drive(add(out, wrap(gain(hall(wet, 1.7, 1.0), 0.7), LONG)), 1.0)


def swell(notes, sec, up, seed):
    """Many detuned saws behind a filter that opens (up) or shuts, in a big room."""
    r = random.Random(seed)
    c = n(sec)
    out = [0.0] * c
    for f in notes:
        for k in range(4):
            d = 1 + r.uniform(-0.006, 0.006)
            out = add(out, gain(sweep(c, lambda t: f * d * (1 if up else 1 - 0.10 * (t / sec) ** 2), saw), 0.22))
    if up:
        out = low(low(out, lambda t: 180 + 2600 * min(1, t / 0.5) * math.exp(-t * 0.9)), 3500)
        out = env(out, lambda t: min(1, t / 0.12) * math.exp(-max(0, t - 0.6) * 1.5) * min(1, (sec - t) / 0.3))
    else:
        out = low(low(out, lambda t: 140 + 1500 * math.exp(-t * 1.6)), 2500)
        out = env(out, lambda t: min(1, t / 0.03) * math.exp(-t * 1.1) * min(1, (sec - t) / 0.3))
    return out


def win():
    r = random.Random(91)
    hit = env(sweep(n(1.6), lambda t: 38 + 90 * math.exp(-t * 11)), lambda t: math.exp(-t * 2.6))
    air = env(band(noise(r, n(2.4)), lambda t: 400 + 2600 * math.exp(-t * 1.2), 1.4), lambda t: min(1, t / 0.2) * math.exp(-t * 1.6))
    return hall(drive(add(gain(swell([55, 110, 164.81, 220, 277.18, 329.63], 3.0, True, 92), 0.55), gain(hit, 0.9), gain(air, 0.7)), 1.2), 2.6, 1.0)


def lose():
    hit = env(sweep(n(2.0), lambda t: 30 + 80 * math.exp(-t * 7)), lambda t: math.exp(-t * 1.9))
    return hall(drive(add(gain(swell([55, 82.41, 87.31, 130.81], 2.6, False, 93), 0.6), gain(hit, 0.9)), 1.3), 2.2, 0.9)


def fuel():
    """A valve opens and the tank fills: a rush that rises, and the engine's hum."""
    r = random.Random(94)
    c = n(0.7)
    gush = env(band(noise(r, c), lambda t: 380 + 2300 * (t / 0.7) ** 1.4, 2.2), lambda t: min(1, t / 0.03) * (1 - t / 0.7) ** 1.2)
    hum = env(low(add(sweep(c, lambda t: 82 + 100 * t / 0.7, saw), sweep(c, lambda t: (82 + 100 * t / 0.7) * 1.5, saw)), lambda t: 500 + 1500 * t), lambda t: min(1, t / 0.05) * (1 - t / 0.7))
    clack = env(band(noise(r, c), lambda t: 1500, 3.0), lambda t: math.exp(-t * 70))
    return hall(drive(add(gain(gush, 5.0), gain(hum, 0.55), gain(clack, 3.0)), 1.3), 0.6, 0.35)


def repair():
    """Two plates lock in place, a motor drives them home."""
    r = random.Random(95)
    c = n(0.75)
    motor = env(low(sweep(c, lambda t: 120 + 160 * min(1, t / 0.4), saw), 1500), lambda t: min(1, t / 0.04) * (1 if t < 0.36 else math.exp(-(t - 0.36) * 22)))
    out = gain(motor, 0.4)
    for at, g in ((0.0, 0.7), (0.38, 1.0)):
        k = add(gain(band(noise(r, n(0.3)), lambda t: 1150, 7.0), 5.0), gain(band(noise(r, n(0.3)), lambda t: 2650, 9.0), 4.0), gain(sweep(n(0.3), lambda t: 70 + 120 * math.exp(-t * 40)), 1.1))
        k = env(k, lambda t: math.exp(-t * 19))
        for i, x in enumerate(k):
            if n(at) + i < c:
                out[n(at) + i] += x * g
    return hall(drive(out, 1.3), 0.7, 0.4)


def enemy_shot():
    """Lower and rougher than the player's gun, so the ear can tell them apart."""
    r = random.Random(44)
    c = n(0.34)
    buzz = env(sweep(c, lambda t: 95 + 560 * math.exp(-t * 13), saw), lambda t: min(1, t / 0.004) * math.exp(-t * 13))
    ring = env(sweep(c, lambda t: 190 + 900 * math.exp(-t * 11)), lambda t: math.exp(-t * 16))
    snap = env(low(noise(r, c), 1800), lambda t: math.exp(-t * 60))
    return drive(add(gain(low(buzz, 2600), 0.8), gain(ring, 0.5), gain(snap, 0.7)), 2.2)


def flyby():
    """Two engines going past: the pitch drops as they leave."""
    r = random.Random(45)
    sec = 1.3
    c = n(sec)
    hump = lambda t: math.exp(-((t - 0.42) / (0.15 if t < 0.42 else 0.30)) ** 2)
    fall = lambda t: 1.0 + 0.32 * math.tanh((0.42 - t) * 9)
    tone = add(sweep(c, lambda t: 118 * fall(t), saw), sweep(c, lambda t: 163 * fall(t), saw), sweep(c, lambda t: 121 * fall(t), saw))
    air = low(noise(r, c), lambda t: 400 + 3000 * hump(t))
    out = env(add(gain(low(tone, 1500), 0.4), gain(air, 1.5)), hump)
    return env(drive(out, 1.5), lambda t: min(1, (sec - t) / 0.1))


def band(buf, freq, q):
    """A resonant band-pass (state variable filter); freq is a function of seconds."""
    lo = bp = 0.0
    out = []
    f = 0.0
    for i, x in enumerate(buf):
        if i % 32 == 0:
            f = 2 * math.sin(math.pi * min(freq(i / RATE), RATE / 7) / RATE)
        lo += f * bp
        bp += f * (x - lo - bp / q)
        out.append(bp / q)
    return out


def hall(buf, sec, wet):
    """A big dark room: eight echoes that feed themselves, blurred by two all-passes."""
    size = len(buf) + n(sec)
    dry = buf + [0.0] * (size - len(buf))
    tail = [0.0] * size
    for d in (0.0297, 0.0371, 0.0411, 0.0437, 0.0533, 0.0617, 0.0719, 0.0833):
        k = n(d)
        keep = 10 ** (-3 * d / sec)
        line, soft = [0.0] * k, 0.0
        for i in range(size):
            y = line[i % k]
            soft += 0.28 * (y - soft)
            line[i % k] = dry[i] + soft * keep
            tail[i] += y / 8
    for d in (0.005, 0.0017):
        k = n(d)
        line = [0.0] * k
        for i in range(size):
            y = line[i % k]
            x = tail[i] + 0.7 * y
            line[i % k] = x
            tail[i] = y - 0.7 * x
    return [a + wet * b for a, b in zip(dry, tail)]


def well():
    """Close to a dead star: no notes, only weight. A rumble that heaves, air
    being torn, and the hull groaning under the strain."""
    r = random.Random(61)
    sec = 9.0
    c = n(sec)
    deep = low(low(noise(r, c), 95), 95)
    heave = lambda t: 0.62 + 0.25 * math.sin(TAU * t / 3.1) + 0.13 * math.sin(TAU * t / 1.27 + 1)
    torn = band(noise(r, c), lambda t: 210 + 95 * math.sin(TAU * t / 4.3) + 40 * math.sin(TAU * t / 1.9), 3.5)
    body = add(gain(env(deep, heave), 9.0), gain(env(torn, lambda t: 0.5 + 0.5 * math.sin(TAU * t / 2.6) ** 2), 5.0))
    # Groans: a slipping, uneven rasp through the hull's own resonances.
    for _ in range(5):
        at, long, f = r.uniform(0.3, sec - 2.2), r.uniform(0.7, 1.4), r.uniform(26, 44)
        m = n(long)
        ph, slip = 0.0, []
        for i in range(m):
            ph += f * (1 + 0.35 * math.sin(TAU * 0.9 * i / RATE)) / RATE * r.uniform(0.6, 1.4)
            slip.append(1.0 if ph % 1.0 < 0.06 else 0.0)
        g = add(band(slip, lambda t: 172 + 30 * t, 14), gain(band(slip, lambda t: 391 - 40 * t, 18), 0.6), gain(band(slip, lambda t: 640, 16), 0.25))
        for i, x in enumerate(g):
            body[n(at) + i] += x * 2.2 * math.sin(math.pi * i / m) ** 2
    return loop(drive(body, 1.6), 1.2)


def swing():
    """Flung out by a dead star: a breath in, a blow in the chest, then a roar
    that tears past and falls away into the distance."""
    r = random.Random(62)
    c = n(2.4)
    hit = 0.16
    after = lambda t: max(0.0, t - hit)
    breath = env(band(noise(r, c), lambda t: 250 + 2600 * min(1, t / hit) ** 2, 1.2), lambda t: (t / hit) ** 2.5 if t < hit else math.exp(-after(t) * 40))
    blow = env(sweep(c, lambda t: 44 + 105 * math.exp(-after(t) * 8)), lambda t: 0 if t < hit else min(1, after(t) / 0.004) * math.exp(-after(t) * 2.8))
    crack = env(low(noise(r, c), 1500), lambda t: 0 if t < hit else math.exp(-after(t) * 26))
    roar = env(band(noise(r, c), lambda t: 130 + 1500 * math.exp(-after(t) * 2.1), 1.6), lambda t: 0 if t < hit else min(1, after(t) / 0.05) * math.exp(-after(t) * 2.0))
    flutter = env(band(noise(r, c), lambda t: 90 + 420 * math.exp(-after(t) * 1.6), 4.0), lambda t: (0 if t < hit else math.exp(-after(t) * 1.7)) * (0.6 + 0.4 * math.sin(TAU * 17 * t * math.exp(-t * 0.35))))
    out = drive(add(gain(breath, 5.0), gain(blow, 0.85), gain(crack, 1.6), gain(roar, 13.0), gain(flutter, 16.0)), 1.5)
    out = hall(out, 1.6, 0.8)
    sec = len(out) / RATE
    return env(out, lambda t: min(1, (sec - t) / 0.5))


JOBS = {
    "well": well, "swing": swing,
    "enemy_shot": enemy_shot, "flyby": flyby,
    "shot1": lambda: shot(1), "shot2": lambda: shot(2), "shot3": lambda: shot(3),
    "boom_small1": lambda: boom(1, 0.0), "boom_small2": lambda: boom(2, 0.08),
    "boom_mid1": lambda: boom(3, 0.4), "boom_mid2": lambda: boom(4, 0.5),
    "boom_big": lambda: boom(6, 1.0), "boom_fuel": boom_fuel,
    "whoosh1": lambda: whoosh(1), "whoosh2": lambda: whoosh(2),
    "hit": hit, "chip": chip, "clang": lambda: metal(4, 610, 0.32, 13, 0.7), "crash": crash, "engine": engine, "rush": rush, "alarm": alarm, "powerdown": powerdown,
    "fuel": fuel, "repair": repair, "win": win, "lose": lose,
    "music_calm": music_calm, "music_drive": music_drive,
}


def make(name):
    save(name, JOBS[name]())
    return name


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    with Pool(max(1, (os.cpu_count() or 2) - 2)) as pool:
        for done in pool.imap_unordered(make, sys.argv[1:] or list(JOBS)):
            print("made", done)
