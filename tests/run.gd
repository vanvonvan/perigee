extends SceneTree
## Runs every test without a window: make test

var passed := 0
var failed := 0

func _initialize() -> void:
	# "-- bots 0.5 2" runs one bot on planet 2; "-- rules" runs everything else.
	var args := OS.get_cmdline_user_args()
	if args.size() == 3 and args[0] == "bots":
		play_bot(float(args[1]), int(args[2]))
		_done()
		return
	if args.size() == 3 and args[0] == "endless":
		play_endless(float(args[1]), int(args[2]))
		_done()
		return
	if args.size() == 3 and args[0] == "straight":
		shooting_alone(int(args[1]), args[2] == "steel")
		_done()
		return
	for m in get_method_list():
		var n: String = m.name
		if n.begins_with("test_") and call(n) != true:
			failed += 1
			printerr("FAIL %s: did not finish" % n)
	_done()

func _done() -> void:
	print("Results: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func ok(yes: bool, what: String) -> void:
	if yes:
		passed += 1
	else:
		failed += 1
		printerr("FAIL " + what)

func empty(seed_value := 1) -> Sim:
	var s := Sim.new(seed_value)
	s.rocks.clear()
	s.refill = false
	s._steel_in = 1e9; s._cross_in = 1e9; s._path_in = 1e9; s._threat_in = 1e9; s._fuel_in = 1e9; s._repair_in = 1e9
	return s

func has(s: Sim, t: String) -> bool:
	return s.events.any(func(e): return e.t == t)

func rock(s: Sim, at: Vector3, r := 4.0) -> Sim.Rock:
	var k := s._add_rock(at, Vector3.ZERO, r)
	k.kind = Sim.ROCK
	return k

func run(s: Sim, c: Sim.Controls, seconds: float) -> void:
	for i in int(seconds * 60.0):
		s.step(1.0 / 60.0, c)

func finish(s: Sim, b: Bot) -> void:
	while not s.over() and s.time < 400.0:
		s.step(1.0 / 60.0, b.play(s, 1.0 / 60.0))
		s.events.clear()

func test_never_stops() -> bool:
	var s := empty()
	var c := Sim.Controls.new()
	c.brake = true
	run(s, c, 5.0)
	ok(s.speed >= Sim.BRAKE - 1.0, "braking never stops the ship")
	c.brake = false
	c.boost = true
	run(s, c, 3.0)
	ok(s.speed > 290.0, "boost is fast")
	return true

func test_steering() -> bool:
	var s := empty()
	var c := Sim.Controls.new()
	c.stick = Vector2(1, 0)
	run(s, c, 0.5)
	ok(s.forward().x > 0.3, "stick right turns right")
	s = empty()
	c.stick = Vector2(0, 1)
	run(s, c, 0.5)
	ok(s.forward().y > 0.3, "stick up climbs")
	run(s, c, 5.0)
	ok(s.pitch <= Sim.MAX_PITCH, "the ship never ends upside down")
	return true

func test_fuel_and_drift() -> bool:
	var s := empty()
	var c := Sim.Controls.new()
	run(s, c, Sim.FUEL_SECONDS + 1.0)
	ok(s.state == Sim.DRIFTING, "an empty tank means drifting, not losing")
	ok(has(s, "low_fuel") and has(s, "drift"), "low fuel warns first")
	s._add_pickup(s.pos + s.forward() * 20.0, Sim.FUEL)
	run(s, c, 0.5)
	ok(s.state == Sim.FLYING and s.fuel > 20.0, "fuel rescues a drifting ship")
	run(s, c, 40.0)
	ok(s.state == Sim.LOST and s.lost_to == "OUT OF FUEL", "drifting too long loses")
	return true

func test_boost_burns_more_per_mile() -> bool:
	var a := empty()
	var b := empty()
	var c := Sim.Controls.new()
	run(a, c, 10.0)
	c.boost = true
	run(b, c, 10.0)
	ok((100.0 - b.fuel) / b.pos.length() > (100.0 - a.fuel) / a.pos.length() * 1.15, "boost costs more per mile")
	return true

func test_direct_hit_and_graze() -> bool:
	var s := empty()
	rock(s, s.pos + s.forward() * 60.0)
	run(s, Sim.Controls.new(), 1.0)
	var direct := 100.0 - s.hull
	ok(direct > 20.0, "a direct hit hurts")
	s = empty()
	rock(s, s.pos + s.forward() * 60.0 + Vector3.RIGHT * 4.9)
	run(s, Sim.Controls.new(), 1.0)
	var graze := 100.0 - s.hull
	ok(graze > 0.0 and graze < direct * 0.6, "a graze hurts less (%s, %s)" % [graze, direct])
	return true

func test_fast_ship_cannot_skip_through() -> bool:
	for i in 20:
		var s := empty()
		s.speed = Sim.BOOST
		var c := Sim.Controls.new()
		c.boost = true
		rock(s, s.pos + s.forward() * (60.0 + i * 0.5), 2.2)
		run(s, c, 1.0)
		if s.hits != 1:
			ok(false, "boosting passed through a small rock")
			return true
	ok(true, "")
	return true

func test_near_miss() -> bool:
	var s := empty()
	rock(s, s.pos + s.forward() * 60.0 + Vector3.RIGHT * 11.0)
	run(s, Sim.Controls.new(), 1.0)
	ok(s.nears == 1 and s.hull == 100.0, "a close pass counts once")
	s.chain = 16.0
	ok(s.multiplier() == 5, "the multiplier stops at 5")
	rock(s, s.pos + s.forward() * 60.0)
	run(s, Sim.Controls.new(), 1.0)
	ok(s.multiplier() == 1, "a hit resets the multiplier")
	return true

func test_shooting() -> bool:
	var s := empty()
	var r := rock(s, s.pos + s.forward() * 300.0)
	r.kind = Sim.FUEL_ROCK
	var c := Sim.Controls.new()
	c.fire = true
	c.aim = r.pos + Vector3(4, 0, 0)
	run(s, c, 0.6)
	ok(s.kills == 1 and s.score > 0.0, "a shot destroys a small rock")
	ok(s.pickups.size() == 1, "a fuel rock leaves fuel")
	s = empty()
	r = rock(s, s.pos + s.forward() * 300.0 + Vector3(90, 0, 0))
	c.aim = s.pos + s.forward() * 300.0
	run(s, c, 0.6)
	ok(s.kills == 0, "aim help doesn't hit rocks far from the aim")
	return true

func test_cans_come_to_the_ship() -> bool:
	for speed: float in [Sim.CRUISE, Sim.BOOST]:
		for side: float in [30.0, 65.0, 180.0]:
			var s := empty()
			s.fuel = 50.0
			s.speed = speed
			var c := Sim.Controls.new()
			c.boost = speed == Sim.BOOST
			s._add_pickup(Vector3(side, 0, -300), Sim.FUEL)
			run(s, c, 3.0)
			var got := has(s, "pickup")
			ok(got == (side < 100.0), "speed %.0f, can %.0f to the side: taken %s" % [speed, side, got])
	return true

func test_shot_fuel_blows_up() -> bool:
	var s := empty()
	s._add_pickup(Vector3(0, 0, -420), Sim.FUEL)
	s.pickups[0].age = 5.0
	rock(s, Vector3(40, 0, -420))
	rock(s, Vector3(0, 70, -420), 12.0)
	rock(s, Vector3(-190, 0, -420))
	var c := Sim.Controls.new()
	c.fire = true
	c.aim = Vector3(0, 0, -420)
	run(s, c, 0.45)
	c.fire = false
	run(s, c, 0.6)
	ok(has(s, "fuel_boom") and s.pickups.is_empty(), "a shot blows up a fuel can")
	ok(s.kills == 2 and s.rocks.size() == 1, "the blast breaks near rocks, big ones too, not far ones (%d)" % s.kills)
	ok(s.hull == 100.0, "the blast doesn't hurt the ship")
	s = empty()
	s._add_pickup(Vector3(0, 0, -100), Sim.FUEL)
	s.pickups[0].age = 5.0
	run(s, c, 0.05)
	c.fire = true
	run(s, c, 1.0)
	ok(has(s, "pickup") and not has(s, "fuel_boom"), "a can on its way in is safe from shots")
	s = empty()
	for z: float in [-300.0, -370.0, -440.0]:
		s._add_pickup(Vector3(200, 0, z), Sim.FUEL)
		s.pickups[-1].age = 5.0
	s._blow_up(s.pickups[0])
	run(s, Sim.Controls.new(), 1.2)
	ok(s.events.filter(func(e): return e.t == "fuel_boom").size() == 3, "cans set each other off")
	return true

func test_rocks_cross_from_the_side() -> bool:
	var close := 0
	for i in 30:
		var s := empty(i + 1)
		s._cross(1)
		var r := s.rocks[0]
		ok(absf(r.vel.normalized().dot(s.forward())) < 0.1, "it flies across our way")
		ok(r.pos.distance_to(s.pos) < r.reach, "it isn't dropped as soon as it starts")
		var least := 999.0
		for k in 300:
			s.step(1.0 / 60.0, Sim.Controls.new())
			if s.rocks.is_empty() or s.hits > 0:
				least = 0.0
				break
			least = minf(least, r.pos.distance_to(s.pos))
		if least < 30.0:
			close += 1
	ok(close >= 24, "most of them pass close (%d of 30)" % close)
	return true

func test_rocks_keep_their_speed() -> bool:
	var s := Sim.new(77)
	var was := {}
	var changed := 0
	for i in 900:
		s.step(1.0 / 60.0, Sim.Controls.new())
		s.hull = 100.0
		if s.hits > 0:       # a graze may push a rock; that isn't what is tested
			s.hits = 0
			was.clear()
		for r in s.rocks:
			if was.has(r.id) and r.age > 0.05 and r.wheel == Vector3.ZERO and not (was[r.id] as Vector3).is_equal_approx(r.vel):
				changed += 1
			was[r.id] = r.vel
	ok(changed == 0, "no rock changes speed by itself (%d did)" % changed)
	return true

func test_new_rocks_do_not_grow() -> bool:
	# Growing looks like rushing closer, and the end of it like braking.
	var s := empty()
	var r := rock(s, Vector3(0, 0, -500), 6.0)
	var first := View.rock_place(r, s.time).basis.get_scale().x
	run(s, Sim.Controls.new(), 0.7)
	var later := View.rock_place(r, s.time).basis.get_scale().x
	ok(first > 6.0 and is_equal_approx(first, later), "a new rock has its full size at once (%.2f, %.2f)" % [first, later])
	return true

func test_blast_moves_the_ship_unhurt() -> bool:
	for at: Vector3 in [Vector3(0, 0, -200), Vector3(-90, 0, -170), Vector3(60, 60, -260)]:
		var s := empty()
		s._add_pickup(at, Sim.FUEL)
		s._blow_up(s.pickups[0])
		while not has(s, "shoved") and s.time < 2.0:
			s.step(1.0 / 60.0, Sim.Controls.new())
		rock(s, s.pos + (s.velocity() + s.push) * 0.15)      # right in the way
		run(s, Sim.Controls.new(), 1.2)
		ok(has(s, "shoved"), "the wave reaches the ship")
		var off := Vector2(s.pos.x, s.pos.y).length()
		ok(off > 20.0, "and throws it aside (%.0f)" % off)
		ok(s.hull == 100.0, "without hurting it")
		ok(s.pos.z < -120.0 and s.push.length() < 20.0, "it flies on, and steadies")
		if at.x != 0.0:
			ok(signf(s.pos.x) == -signf(at.x), "it is thrown away from the blast")
	var far := empty()
	far._add_pickup(Vector3(0, 0, -900), Sim.FUEL)
	far._blow_up(far.pickups[0])
	run(far, Sim.Controls.new(), 1.5)
	ok(not has(far, "shoved"), "a far blast isn't felt")
	return true

func station_sim(s_: float, q := Vector2.ZERO) -> Sim:
	var s := Sim.new(1, 12500.0, 2)
	s.rocks.clear()
	s.refill = false
	s._steel_in = 1e9; s._cross_in = 1e9; s._path_in = 1e9; s._threat_in = 1e9; s._fuel_in = 1e9; s._repair_in = 1e9
	s.pos = s.station.spot(s_, q)
	s.best_gap = s.gap()
	s.inside = s.station.holds(s.pos)
	s._face(-s.station.place.basis.z)
	return s

func test_station_gates_can_all_be_passed() -> bool:
	var st := Sim.new(1, 12500.0, 2).station
	for g in st.gates:
		if g.kind == Station.DOOR:
			continue
		for t in 20:
			var room := -99.0
			for i in 200:
				var c := Vector2.from_angle(i * 2.4) * 36.0 * sqrt(i / 200.0)
				room = maxf(room, Station.room(g, c, t * 0.37))
			ok(room > 9.0, "gate at %d always leaves room (%.0f)" % [g.s, room])
	return true

func test_station_enter_and_leave() -> bool:
	var s := station_sim(-300.0)
	s.station.gates.clear()
	var c := Sim.Controls.new()
	run(s, c, 2.0)
	ok(s.inside and has(s, "enter"), "flying at the mouth goes in")
	var fuel := s.fuel
	var stuck := 0.0
	while s.inside and not s.over() and stuck < 40.0:
		s.step(1.0 / 60.0, c)
		stuck += 1.0 / 60.0
	ok(not s.over() and has(s, "through"), "without steering the tunnel carries a ship through (hull %.0f)" % s.hull)
	ok(s.hull == 100.0, "and doesn't scratch it")
	s = station_sim(100.0, Vector2(-12, 6))
	s.station.gates.clear()
	var most := 0.0
	while s.station.along(s.pos) < Station.LONG - 50.0 and not s.over():
		s.step(1.0 / 60.0, c)
		most = maxf(most, s.station.off(s.pos).distance_to(Vector2(-12, 6)))
	ok(most < 8.0, "the bends never drag the ship sideways (%.1f)" % most)
	ok(s.fuel >= fuel, "the tunnel burns no fuel")
	return true

func test_station_walls() -> bool:
	for boost in [false, true]:
		var s := station_sim(300.0)
		s.station.gates.clear()
		var c := Sim.Controls.new()
		c.stick = Vector2(1, 0)
		c.boost = boost
		for i in 180:
			s.step(1.0 / 60.0, c)
			var at := s.station.along(s.pos)
			if at > 0.0 and at < Station.LONG and s.station.off(s.pos).length() > Station.inner(at):
				ok(false, "the ship got through the wall at %d" % at)
				return true
		ok(s.tunnel_hits > 0, "steering into the wall costs hull")
		ok(not s.over(), "but doesn't kill at once")
	return true

func test_station_from_outside() -> bool:
	var s := station_sim(600.0, Vector2(130, 0))
	ok(not s.inside, "beside the station isn't inside")
	s._face((s.station.spot(700.0, Vector2.ZERO) - s.pos).normalized())
	run(s, Sim.Controls.new(), 2.0)
	ok(not s.inside and s.hits > 0 and s.hits < 4 and not s.over(), "the outside is solid: the ship bounces off (%d)" % s.hits)
	s = station_sim(-900.0, Vector2(300, 0))
	run(s, Sim.Controls.new(), 8.0)
	ok(s.hits == 0 and not s.inside, "missing the entrance just flies past")
	return true

func test_station_doors_and_gates() -> bool:
	var s := station_sim(700.0)
	s.station.gates = s.station.gates.filter(func(g): return g.kind == Station.DOOR)
	var door: Station.Gate = s.station.gates[0]
	var c := Sim.Controls.new()
	c.fire = true
	c.aim = s.station.gate_spot(door)
	for i in 60:
		s._face((s.station.spot(s.station.along(s.pos) + 40.0, Vector2.ZERO) - s.pos).normalized())
		c.aim = s.station.gate_spot(door)
		s.step(1.0 / 60.0, c)
	ok(door.open and s.doors_opened == 1, "shooting the core opens a door")
	s = station_sim(1190.0)
	run(s, Sim.Controls.new(), 0.5)
	ok(s.state == Sim.LOST and has(s, "lost"), "flying into a closed door is the end")
	ok(s.station.along(s.pos) < 1230.0, "and the ship stops in front of it")
	s = station_sim(450.0, Vector2(12, 0))
	s.safe = 5.0
	run(s, Sim.Controls.new(), 0.5)
	ok(s.state == Sim.LOST, "so is a gate, even just after another hit")
	s = station_sim(450.0, Vector2(-20, 0))
	run(s, Sim.Controls.new(), 0.5)
	ok(s.state == Sim.FLYING and s.hits == 0, "the free side is free")
	return true

func test_pickups_fill_up_to_the_top() -> bool:
	for kind: int in [Sim.FUEL, Sim.REPAIR]:
		for start: float in [30.0, 95.0]:
			var s := empty()
			s.fuel = start
			s.hull = start
			s._add_pickup(s.pos, kind)
			s.step(1.0 / 60.0, Sim.Controls.new())
			var full := minf(100.0, start + (26.0 if kind == Sim.FUEL else 35.0))
			var got := s.fuel if kind == Sim.FUEL else s.hull
			var other := s.hull if kind == Sim.FUEL else s.fuel
			ok(absf(got - full) < 0.2, "pickup %d fills %.0f to %.0f (got %.1f)" % [kind, start, full, got])
			ok(absf(other - start) < 0.2, "and leaves the other gauge alone")
			ok(s.score >= 25.0, "and gives points")
	return true

func test_tank_lasts_as_long_as_it_says() -> bool:
	var s := empty()
	s.pos = Vector3(0, 0, 1e5)       # a long way from anything
	while s.state == Sim.FLYING:
		s.step(1.0 / 60.0, Sim.Controls.new())
	ok(absf(s.time - Sim.FUEL_SECONDS) < 0.2, "a full tank lasts %.1f s" % s.time)
	return true

func test_hull_runs_out() -> bool:
	var s := empty()
	s.hull = 5.0
	s._hurt(4.0, Vector3.RIGHT, true)
	ok(s.state == Sim.FLYING, "a little hull is enough")
	s._hurt(4.0, Vector3.RIGHT, true)
	ok(s.state == Sim.LOST and s.hull == 0.0 and s.lost_to == "SHIP DESTROYED", "no hull left loses")
	return true

func test_miles_count_once() -> bool:
	var s := empty()
	s.best_gap = s.gap()
	s._measure()
	var toward := s.planet_pos.normalized()
	s.pos += toward * 1000.0
	s._measure()
	ok(absf(s.score - 100.0) < 0.5, "100 miles closer is 100 points (%.1f)" % s.score)
	s.pos -= toward * 500.0
	s._measure()
	s.pos += toward * 500.0
	s._measure()
	ok(absf(s.score - 100.0) < 0.5, "going back and forth earns nothing more")
	return true

func test_multiplier_multiplies() -> bool:
	var got: Array[float] = []
	for chain: float in [0.0, 8.0]:
		var s := empty()
		s.chain = chain
		s._add_pickup(s.pos, Sim.FUEL)
		var m := s.multiplier()
		s._take_pickups(0.01)
		got.append(s.score / m)
	ok(got[0] == 25.0 and got[1] == 25.0, "points are multiplied (%s)" % [got])
	return true

func test_arrival_bonus() -> bool:
	var got: Array[float] = []
	for left: float in [0.5, 1.0]:
		var s := empty()
		s.pos = s.planet_pos + Vector3(0, 0, s.planet_r + 300.0)
		s.best_gap = s.gap()
		s.fuel = 100.0 * left
		s.hull = 100.0 * left
		s._measure()
		got.append(s.score)
	ok(got == [750.0, 1500.0], "fuel and hull left are worth points (%s)" % [got])
	return true

func test_station_points() -> bool:
	var s := station_sim(-1200.0)
	s.station.gates.clear()
	s.station.cans.clear()
	run(s, Sim.Controls.new(), 9.0)
	ok(s.station.hoops.all(func(h): return h.taken), "flying straight in takes every hoop")
	while s.inside:
		s.step(1.0 / 60.0, Sim.Controls.new())
	var end: Array = s.events.filter(func(e): return e.t == "through")
	ok(end.size() == 1 and end[0].clean and end[0].points == 1000 * s.multiplier(), "a clean way through pays double")
	return true

func test_score_only_for_getting_closer() -> bool:
	var s := empty()
	s.yaw = PI
	run(s, Sim.Controls.new(), 5.0)
	ok(s.score == 0.0, "flying away earns nothing")
	return true

## No choice of keys may leave the player without one, nor may a broken file.
func test_keys() -> bool:
	var k := Keys.new()
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var some := [KEY_A, KEY_W, KEY_K, KEY_SPACE, KEY_P, KEY_M, -1, -2, -3, KEY_ESCAPE, -4, 0, KEY_J]
	for i in 600:
		k.bind(Keys.ACTIONS[r.randi() % 10], r.randi() % 2, some[r.randi() % some.size()])
		var seen := {}
		for a in Keys.ACTIONS:
			if k.of[a][0] == 0:
				ok(false, "%s has no key" % a)
			for code in k.of[a]:
				if code != 0 and seen.has(code):
					ok(false, "one key does two things")
				seen[code] = true
	ok(k.bind("shoot", 0, KEY_ESCAPE) != "" and k.bind("shoot", 0, -MOUSE_BUTTON_WHEEL_UP) != "", "escape and the wheel stay free")
	for bad: Variant in ["x", [1], [KEY_ESCAPE, 0], [KEY_W, 0], [0, 0], ["a", "b"], null]:
		var c := ConfigFile.new()
		if bad != null:
			c.set_value("keys", "shoot", bad)
		k.load(c)
		ok(k.of == Keys.DEFAULTS, "a file with %s gives the first keys" % [bad])
	ok(k.say("shoot") == "LEFT BUTTON" and k.say("shoot", true) == "RIGHT TRIGGER" and Keys.name_of(KEY_SPACE) == "SPACE", "they have names")
	return true

## The music's two layers must have the same length, or they drift apart; and it
## drives harder when there is trouble.
func test_music() -> bool:
	var calm: AudioStreamWAV = load("res://assets/sounds/music_calm.wav")
	var hard: AudioStreamWAV = load("res://assets/sounds/music_drive.wav")
	ok(absf(calm.get_length() - 40.0) < 0.01 and absf(calm.get_length() - hard.get_length()) < 0.001, "both layers last 40 s")
	var s := empty()
	var quiet := Audio.danger(s)
	s._post_guards(Vector3(0, 0, -500), Vector3.FORWARD, 1, 100.0)
	ok(Audio.danger(s) > quiet + 0.2 and Audio.danger(s) <= 1.0, "raiders make it drive")
	return true

func test_arrival() -> bool:
	var s := empty()
	s.pos = s.planet_pos + Vector3(0, 0, s.planet_r + 340.0)
	s.best_gap = 100.0
	run(s, Sim.Controls.new(), 1.0)
	ok(s.state == Sim.ARRIVED and has(s, "arrived"), "reaching the planet wins")
	return true

func test_doing_nothing_loses() -> bool:
	var longest := 0.0
	for i in 24:
		var s := Sim.new(100 + i, 12500.0, [1, 2, Sim.ENDLESS][i % 3])
		while not s.over():
			s.step(1.0 / 60.0, Sim.Controls.new())
			s.events.clear()
		ok(s.state == Sim.LOST, "no input must lose")
		longest = maxf(longest, s.time)
	print("no input: lost after at most %.0f s" % longest)
	ok(longest < 45.0, "no input loses soon (%.0f s)" % longest)
	return true

## How often each kind of player should reach each planet, in 10 flights.
const EXPECT := {1: {0.0: [6, 10], 0.5: [8, 10], 1.0: [8, 10]}, 2: {0.0: [0, 6], 0.5: [6, 10], 1.0: [8, 10]}, 3: {0.0: [0, 7], 0.5: [5, 10], 1.0: [8, 10]}, 4: {0.0: [0, 7], 0.5: [5, 10], 1.0: [8, 10]}, 5: {0.0: [0, 7], 0.5: [5, 10], 1.0: [8, 10]}, 6: {0.0: [0, 7], 0.5: [5, 10], 1.0: [8, 10]}, 7: {0.0: [0, 5], 0.5: [4, 9], 1.0: [8, 10]}}

func play_bot(skill: float, level: int) -> void:
	var won := 0
	var line := ""
	for i in 10:
		var s := Sim.new(200 + i, 12500.0, level)
		finish(s, Bot.new(skill, i))
		if s.state == Sim.ARRIVED:
			won += 1
		line += " %s%.0fs/h%.0f/f%.0f/k%d/n%d/hit%d/t%d/d%d/g%d" % ["W" if s.state == Sim.ARRIVED else "L", s.time, s.hull, s.fuel, s.kills, s.nears, s.hits, s.tunnel_hits, s.doors_opened, s.crashed]
	print("planet %d bot %.1f won %d of 10:%s" % [level, skill, won, line])
	var want: Array = EXPECT[level][skill]
	ok(won >= want[0] and won <= want[1], "planet %d bot %.1f won %d, expected %s" % [level, skill, won, want])

## Miles each kind of player lasts in the endless flight: the middle one of five.
## Everybody is lost in the end.
const LASTS := {0.0: [250, 3000], 0.5: [900, 5000], 1.0: [2500, 12000]}

func play_endless(skill: float, first: int) -> void:
	var miles: Array[int] = []
	var line := ""
	for i in 5:
		var s := Sim.new(400 + first + i, 12500.0, Sim.ENDLESS)
		var b := Bot.new(skill, first + i)
		while not s.over() and s.time < 1200.0:
			s.step(1.0 / 60.0, b.play(s, 1.0 / 60.0))
			s.events.clear()
		ok(s.state == Sim.LOST, "endless ends some time")
		miles.append(int(s.miles))
		line += " %dmi/%ds/j%d/w%d%s/h%.0f/f%.0f/%s" % [s.miles, s.time, s.jumps, s.world, s.mix, s.hull, s.fuel, s.lost_to.replace(" ", "_")]
	miles.sort()
	print("planet 8 bot %.1f, from %d: %d miles;%s" % [skill, first, miles[2], line])
	ok(miles[2] >= LASTS[skill][0] and miles[2] <= LASTS[skill][1], "endless bot %.1f: %d miles, expected %s" % [skill, miles[2], LASTS[skill]])

func test_endless_jumps_from_planet_to_planet() -> bool:
	var s := Sim.new(3, 12500.0, Sim.ENDLESS)
	var seen := {}
	ok(s.station == null, "it doesn't begin with the station")
	for i in 14:
		if i == 7:
			ok(seen.size() == 7, "all seven planets come before one comes again (%s)" % [seen.keys()])
		seen[s.world] = true
		ok((s.station != null) == s.mix.has(2) and not (s.mix.has(5) and s.mix.has(6)), "its station, and a way through (%s)" % [s.mix])
		s._lay_steel()
		s.hull = 60.0
		s.fuel = 10.0
		s.state = Sim.DRIFTING if i == 3 else Sim.FLYING
		s.pos = s.planet_pos.normalized() * (s.planet_pos.length() - s.planet_r - 320.0 - Sim.JUMP_AT + 1.0)
		var had := s.miles
		s.events.clear()
		s._measure()
		ok(s.jumps == i + 1 and has(s, "jump") and s.state == Sim.FLYING, "near the planet it jumps")
		ok(s.hull == 60.0 and absf(s.fuel - 10.0 - 25.0 * maxf(0.3, 1.0 - 0.09 * (i + 1))) < 0.01, "the hull stays as it was, and there is some fuel")
		ok(s.miles > had + 600.0 and s.pos == Vector3.ZERO and s.gap() > 8000.0, "the miles count on, the next planet is far")
		ok(s.rocks.all(func(r): return r.pos.length() > 100.0 and r.kind != Sim.STEEL) and s.stars.is_empty(), "nothing is in the way at once")
	return true

func test_big_rocks_split_on_bronte() -> bool:
	for level in [1, 3]:
		var s := empty()
		s.level = level
		s._destroy(rock(s, Vector3(0, 0, -400), 14.0))
		ok(s.rocks.size() == (3 if level == 3 else 0), "planet %d: %d pieces" % [level, s.rocks.size()])
	var s := empty()
	s.level = 3
	s._destroy(rock(s, Vector3(0, 0, -400), 14.0))
	for r in s.rocks:
		ok(r.r < 14.0 * 0.61 and r.piece, "pieces are smaller")
		ok(Vector2(r.vel.x, r.vel.y).length() > 20.0 and r.vel.z <= 0.01, "and fly aside, not at the ship")
	var n := 0
	while not s.rocks.is_empty() and n < 200:
		n += 1
		s._destroy(s.rocks[0])
	ok(n >= 3 and n < 40, "shooting on, it ends (%d)" % n)
	rock(s, Vector3(0, 0, -400), 14.0)
	s._add_pickup(Vector3(30, 0, -400), Sim.FUEL)
	s._blow_up(s.pickups[0])
	run(s, Sim.Controls.new(), 0.6)
	ok(s.rocks.is_empty(), "fire leaves no pieces")
	return true

func test_swarm_has_fuel_that_blows_it_up() -> bool:
	var s := empty()
	s.level = 3
	s._lay_swarm()
	ok(s.rocks.size() > 50 and s.pickups.size() == 1, "a swarm and a can")
	s._blow_up(s.pickups[0])
	run(s, Sim.Controls.new(), 0.6)
	ok(s.rocks.size() < 6, "the can clears it (%d left)" % s.rocks.size())
	return true

## The user's wish: raiders pass by and shoot, but don't hunt the player down.
func test_raiders_pass_by_once() -> bool:
	for kind in 3:
		for i in 8:
			var s := empty(i + 1)
			s.raids = kind
			s._raid()
			ok(not s.raiders.is_empty(), "somebody comes")
			var r := s.raiders[0]
			if kind < 2:
				ok(r.pos.distance_to(s.pos) > 480.0, "from far away (%.0f)" % r.pos.distance_to(s.pos))
			var bend := r.bend
			var c := Sim.Controls.new()
			c.stick = Vector2(0.5, 0.2)      # fly somewhere else
			var turned := 0.0
			var before := r.vel.normalized()
			for k in 1200:
				s.hull = 100.0
				s.fuel = 90.0
				s.step(1.0 / 60.0, c)
				turned = maxf(turned, before.angle_to(r.vel.normalized()))
			ok(turned < 1.0 and r.bend == bend, "it doesn't turn after the ship (%.2f)" % turned)
			ok(s.raiders.is_empty(), "and is gone")
	return true

## On the last planet: guards stay at their post, and a can in the middle gets them all.
func test_guards_stay_at_their_post() -> bool:
	var s := empty()
	s.level = Sim.LAST
	s._posted = true
	s._post_guards(Vector3(0, 0, -900), Vector3(0, 0, -1), 3, Sim.POST_R)
	var shots := 0
	for i in 240:
		s._move_raiders(1.0 / 60.0)
		s.pos.z -= 2.0
		shots += s.events.filter(func(e): return e.t == "enemy_shot").size()
		s.events.clear()
		s.slugs.clear()
		for r in s.raiders:
			ok(absf(r.pos.distance_to(Vector3(0, 0, -900)) - Sim.POST_R) < 0.5, "it circles its post")
	ok(s.raiders.size() == 3 and shots >= 8, "they shoot at who comes near (%d)" % shots)
	s._add_pickup(Vector3(0, 0, -900), Sim.FUEL)
	s._blow_up(s.pickups[-1])
	for i in 60:
		s._move_waves(1.0 / 60.0)
	ok(s.raiders.is_empty() and s.raiders_down == 3, "one blast gets them all")
	s._post_guards(Vector3(0, 0, -900), Vector3(0, 0, -1), 3, Sim.POST_R)
	s.pos = Vector3(0, 0, -1400)
	for i in 60:
		s._move_raiders(1.0 / 60.0)
	ok(s.raiders.is_empty(), "whoever is past is rid of them")
	return true

## The last planet brings every danger, each in its turn.
func test_last_planet_brings_everything() -> bool:
	var s := Sim.new(5, 12500.0, Sim.LAST)
	var met := {}
	while s.gap() > 50.0 and s.time < 200.0:
		# Carried along by hand, unhurt, so that all of it goes by.
		s.step(1.0 / 60.0, Sim.Controls.new())
		s.state = Sim.FLYING
		s.hull = 100.0
		s.fuel = 100.0
		s.pos = s.planet_pos.normalized() * (s.time * 200.0) + Vector3(0, 700, 0)
		s._face((s.planet_pos - s.pos).normalized())
		if s.swarms > 0: met.swarm = true
		if s.raiders.any(func(r): return r.wheel != Vector3.ZERO): met.guards = true
		if s.stars.size() > 0: met.star = true
		if s.machines > 0: met.machine = true
		if s.raids > 0: met.raid = true
	ok(s.station != null and met.size() == 5, "everything comes: %s" % [met.keys()])
	return true

func test_raider_shots_can_be_dodged() -> bool:
	var straight := 0
	var swerved := 0
	for i in 12:
		for swerve in [false, true]:
			var s := empty(i + 1)
			s.raids = 0
			s._raid()
			var c := Sim.Controls.new()
			var bursts := 0
			for k in 420:
				# Starts to turn a quarter of a second after the shots leave.
				if swerve and not s.slugs.is_empty() and s.slugs[0].life < 2.75:
					c.stick = Vector2(1, 0)
				s.step(1.0 / 60.0, c)
				bursts += s.events.filter(func(e): return e.t == "enemy_shot").size()
				s.events.clear()
			ok(bursts >= 4, "it shoots (%d)" % bursts)
			if swerve:
				swerved += s.hits
			else:
				straight += s.hits
	ok(straight >= 9, "flying straight on gets hit (%d in 12)" % straight)
	ok(swerved <= 3, "swerving helps (%d in 12)" % swerved)
	return true

func test_raiders_can_be_shot_and_crash() -> bool:
	var s := empty()
	s._raid()
	var r := s.raiders[0]
	r.pos = Vector3(0, 0, -400)
	r.vel = Vector3.ZERO
	r.bend = Vector3.ZERO
	var c := Sim.Controls.new()
	c.fire = true
	c.aim = r.pos
	run(s, c, 1.2)
	ok(s.raiders_down == 1 and s.score >= 250, "shots bring it down")
	for kind in 2:
		s = empty()
		s._raid()
		r = s.raiders[0]
		r.vel = Vector3(0, 0, 100)
		r.bend = Vector3.ZERO
		r.pos = Vector3(300, 0, -500)
		var k := rock(s, Vector3(300, 0, -440), 15.0 if kind else 4.0)
		if kind:
			k.kind = Sim.STEEL
		run(s, Sim.Controls.new(), 0.8)
		ok(s.raiders.is_empty() == (kind == 1), "steel ends it, a small rock doesn't")
		ok(s.score < 50 and s.rocks.has(k) == (kind == 1), "and that earns nothing")
	s = empty()
	s._raid()
	s.raiders[0].pos = Vector3(60, 0, -500)
	s.raiders[0].vel = Vector3.ZERO
	s._add_pickup(Vector3(0, 0, -500), Sim.FUEL)
	s._blow_up(s.pickups[0])
	run(s, Sim.Controls.new(), 0.5)
	ok(s.raiders_down == 1, "so does a fuel blast")
	return true

## Each machine turns as one piece, and at every moment there is a way through.
func test_machines_turn_and_can_be_passed() -> bool:
	for kind in 3:
		for i in 6:
			var s := empty(i + 1)
			s._face(Vector3(0, 0, -1))
			s._build_machine(Vector3(0, 0, -1), 600.0, Vector3.ZERO, Vector3.RIGHT, Vector3.UP, kind)
			var parts := s.rocks.duplicate()
			ok(parts.size() > 20 and parts.size() < 60, "machine %d has %d parts" % [kind, parts.size()])
			var arm := (parts[3].pos as Vector3).distance_to(parts[4].pos)
			for t in 5:
				run(s, Sim.Controls.new(), 0.4)
				# Room for the ship, within reach of the straight line?
				var best := 0.0
				for k in 200:
					var at := Vector2.from_angle(k * 2.4) * 110.0 * sqrt(k / 200.0)
					var room := 99.0
					for r in parts:
						room = minf(room, at.distance_to(Vector2(r.pos.x, r.pos.y)) - r.r)
					best = maxf(best, room)
				ok(best > 9.0, "machine %d leaves room (%.0f)" % [kind, best])
			ok(absf((parts[3].pos as Vector3).distance_to(parts[4].pos) - arm) < 0.1, "it keeps its shape")
			ok(parts[5].pos.distance_to(parts[5].hub) > 10.0 and parts[5].vel.length() > 5.0, "and turns")
	return true

func test_fuel_blows_a_machine_apart() -> bool:
	for kind in 3:
		var s := empty()
		s._build_machine(Vector3(0, 0, -1), 600.0, Vector3.ZERO, Vector3.RIGHT, Vector3.UP, kind)
		s._add_pickup(Vector3(30, 20, -555), Sim.FUEL)
		s._blow_up(s.pickups[0])
		run(s, Sim.Controls.new(), 1.2)
		ok(s.rocks.all(func(r): return r.loose), "every part flies off")
	return true

func star_sim(off: float) -> Sim:
	var s := empty()
	s._star_in = 1e9
	s.level = 6
	var k := Sim.Star.new()
	k.pos = Vector3(off, 0, -700)
	k.axis = Vector3.UP
	s.stars.append(k)
	return s

## Too close falls in, close is thrown on for free, far away feels nothing.
func test_dead_star_pulls_and_throws() -> bool:
	for off: float in [0.0, 60.0, 120.0, 180.0]:
		var s := star_sim(off)
		run(s, Sim.Controls.new(), 7.0)
		ok(s.state == Sim.LOST and s.lost_to == "PULLED INTO A DEAD STAR", "%.0f beside it falls in" % off)
	for off: float in [230.0, 250.0]:
		var s := star_sim(off)
		var fastest := 0.0
		var used := 0.0
		for i in 900:
			var before := s.fuel
			s.step(1.0 / 60.0, Sim.Controls.new())
			fastest = maxf(fastest, s.speed)
			if s.surge > 0.0:
				used += before - s.fuel
		ok(s.state == Sim.FLYING and s.swings == 1, "%.0f beside it swings past, once (%d)" % [off, s.swings])
		ok(fastest > 290.0 and used < 0.1, "fast, and for free (%.0f, %.1f)" % [fastest, used])
		ok(s.pos.x > 15.0, "its way bends towards the star (%.0f)" % s.pos.x)
		ok(s.speed < 170.0, "then the speed is normal again (%.0f)" % s.speed)
	var s := star_sim(900.0)
	run(s, Sim.Controls.new(), 8.0)
	ok(s.swings == 0 and absf(s.pos.x) < 0.1, "a far one does nothing")
	# The pull grows steeply: the user found it weak, and in life it is fierce close by.
	var pulls: Array[float] = []
	for far in [400.0, 200.0, 100.0]:
		s = star_sim(0.0)
		s.stars[0].pos = Vector3(far, 0, 0)
		for i in 60:
			s.pos = Vector3.ZERO
			s._pull(1.0 / 60.0)
		pulls.append(s._fall.length())
	ok(pulls[0] < 10.0 and pulls[1] > 20.0 and pulls[2] > 90.0, "soft far out, savage close in (%s)" % [pulls])
	# Whoever aims right at it can still turn away in time.
	s = star_sim(0.0)
	var c := Sim.Controls.new()
	run(s, c, 1.8)
	c.stick = Vector2(1, 0)
	run(s, c, 0.7)
	c.stick = Vector2.ZERO
	run(s, c, 4.0)
	ok(s.state == Sim.FLYING, "there is time to steer clear")
	return true

## The user's wish: shots curve near a dead star.
func test_shots_curve_round_dead_stars() -> bool:
	var angles: Array[float] = []
	for off: float in [0.0, 110.0, 200.0, 700.0]:
		var s := star_sim(off)
		s.stars[0].pos = Vector3(off, 0, -350)
		var b := Sim.Bolt.new()
		b.vel = Vector3(0, 0, -Sim.BOLT_SPEED)
		s.bolts.append(b)
		for i in 40:
			s._move_bolts(1.0 / 60.0)
		ok(s.bolts.is_empty() == (off == 0.0), "only a shot right at it is swallowed (%.0f)" % off)
		if off > 0.0:
			angles.append(rad_to_deg(b.vel.angle_to(Vector3(0, 0, -1))))
			ok(absf(b.vel.length() - Sim.BOLT_SPEED) < 0.1 and b.vel.x >= 0.0, "it keeps its speed and bends inwards")
	ok(angles[0] > 35.0 and angles[1] > 10.0 and angles[1] < angles[0] and angles[2] == 0.0, "the closer, the sharper (%s)" % [angles])
	return true

func test_dead_star_swallows_rocks() -> bool:
	var s := star_sim(0.0)
	var r := rock(s, Vector3(90, 0, -700))
	run(s, Sim.Controls.new(), 2.5)
	ok(not s.rocks.has(r), "a rock near it falls in")
	return true

## Shots only spark on steel.
func test_steel_cannot_be_broken() -> bool:
	var s := empty()
	var r := rock(s, Vector3(0, 0, -160), 16.0)
	r.kind = Sim.STEEL
	var c := Sim.Controls.new()
	c.fire = true
	c.aim = r.pos
	var sparks := 0
	for i in 50:
		s.step(1.0 / 60.0, c)
		sparks += s.events.filter(func(e): return e.t == "spark").size()
		s.events.clear()
	ok(sparks > 3, "shots spark on it (%d)" % sparks)
	ok(s.rocks.has(r) and r.pos == Vector3(0, 0, -160) and r.vel == Vector3.ZERO and r.flash == 0.0, "and do nothing to it")
	ok(s.kills == 0, "nor do they count")
	return true

## The user's wish: a fuel blast changes where the spheres fly, but doesn't break them.
func test_fuel_blast_throws_steel() -> bool:
	var s := empty()
	var near := rock(s, Vector3(60, 0, -400), 15.0)
	var off := rock(s, Vector3(-200, 0, -400), 15.0)
	var far := rock(s, Vector3(0, 0, -950), 15.0)
	var wheel := rock(s, Vector3(0, 90, -400), 15.0)
	wheel.hub = Vector3(0, 130, -400)
	wheel.wheel = Vector3(0, 0, 0.4)
	for r in [near, off, far, wheel]:
		r.kind = Sim.STEEL
	s._add_pickup(Vector3(0, 0, -400), Sim.FUEL)
	s._blow_up(s.pickups[0])
	run(s, Sim.Controls.new(), 1.0)
	ok(s.rocks.size() == 4 and s.kills == 0, "it breaks none")
	ok(near.vel.x > 100.0 and near.pos.x > 120.0, "a near one flies off (%.0f)" % near.vel.x)
	ok(off.vel.x < -40.0 and off.vel.length() < near.vel.length(), "a farther one the other way, slower (%.0f)" % off.vel.x)
	ok(far.vel == Vector3.ZERO, "a far one stays")
	ok(wheel.wheel == Vector3.ZERO and wheel.vel.y > 60.0, "one in a turning wall breaks out")
	var v := near.vel
	run(s, Sim.Controls.new(), 0.5)
	ok(near.vel == v, "one blast throws once")
	return true

func test_thrown_steel_knocks_steel() -> bool:
	var s := empty()
	var a := rock(s, Vector3(200, 0, -300), 14.0)
	var b := rock(s, Vector3(260, 0, -300), 14.0)
	a.kind = Sim.STEEL
	b.kind = Sim.STEEL
	s._set_loose(a, Vector3(100, 0, 0))
	run(s, Sim.Controls.new(), 1.0)
	ok(b.vel.x > 80.0 and a.vel.x < 20.0, "it passes its speed on (%.0f, %.0f)" % [a.vel.x, b.vel.x])
	ok(absf(a.vel.x + b.vel.x - 100.0) < 0.1, "and none is lost or made")
	ok(a.pos.distance_to(b.pos) >= 27.0, "they don't overlap")
	return true

## A blast in front of a wall must open the straight way.
func test_blast_opens_a_wall() -> bool:
	var walls := 0
	var open := 0
	var cans := 0
	for i in 60:
		var s := empty(i + 1)
		s.steels = 5
		s._lay_steel()
		if s.rocks.size() < 5:
			continue
		walls += 1
		run(s, Sim.Controls.new(), 0.1)
		if s.pickups.is_empty():
			continue
		cans += 1
		s._blow_up(s.pickups[0])
		s.calm = 0.0
		var c := Sim.Controls.new()
		for k in 600:
			s.step(1.0 / 60.0, c)
			if s.over() or s.rocks.is_empty():
				break
		open += int(s.hits == 0)
	ok(cans >= 3 and cans < walls, "some walls have a can (%d of %d)" % [cans, walls])
	ok(open >= cans * 0.8, "shooting it opens the way (%d of %d)" % [open, cans])
	return true

## Head-on into steel ends the flight, as the user asked. A touch on the side
## costs hull, and the ship slides round it, never through it.
func test_hitting_steel() -> bool:
	for off: float in [0.0, 0.5, 6.0, 9.0, 13.0, 16.0]:
		var s := empty()
		var r := rock(s, Vector3(off, 0, -120), 18.0)
		r.kind = Sim.STEEL
		var least := 99.0
		for i in 150:
			s.step(1.0 / 60.0, Sim.Controls.new())
			least = minf(least, s.pos.distance_to(r.pos))
		ok(least > 15.0, "the ship stays outside (%.1f)" % least)
		ok(s.hits == 1, "one crash, one hit (%d at %.1f)" % [s.hits, off])
		if off < 11.0:
			ok(s.state == Sim.LOST and s.lost_to == "CRASHED INTO STEEL", "head-on destroys the ship (%.1f)" % off)
		else:
			ok(s.state == Sim.FLYING and s.hull == 80.0, "a touch only hurts (%.0f at %.1f)" % [s.hull, off])
			ok(s.pos.z < -150.0, "and gets past it (%.0f at %.1f)" % [s.pos.z, off])
	var s := empty()
	rock(s, Vector3(0, 0, -120), 18.0).kind = Sim.STEEL
	s.calm = 5.0
	run(s, Sim.Controls.new(), 3.0)
	ok(s.state == Sim.FLYING and s.hull == 100.0 and s.pos.z < -150.0, "thrown at it by a blast, the ship survives")
	return true

## The user found the spheres too static.
func test_some_steel_spins_and_some_walls_turn() -> bool:
	var fast := 0
	var slow := 0
	var turning := 0
	var still := 0
	for i in 60:
		var s := empty(i + 1)
		s.steels = 5
		s._lay_steel()
		for r in s.rocks:
			if absf(r.spin) > 1.5:
				fast += 1
			else:
				slow += 1
			ok(absf(r.axis.y) < 0.5, "it doesn't spin round its own strip, where nobody would see it")
		if s.rocks.size() < 5:
			continue
		var r := s.rocks[0]
		turning += int(r.wheel != Vector3.ZERO)
		still += int(r.wheel == Vector3.ZERO)
		var from := r.pos
		var arm := r.pos.distance_to(r.hub)
		var gap := s.rocks[0].pos.distance_to(s.rocks[1].pos)
		var pace := r.vel.length()
		run(s, Sim.Controls.new(), 2.0)
		ok((from.distance_to(r.pos) > 5.0) == (r.wheel != Vector3.ZERO), "a turning wall turns, a still one doesn't")
		ok(absf(r.pos.distance_to(r.hub) - arm) < 0.1 and absf(s.rocks[0].pos.distance_to(s.rocks[1].pos) - gap) < 0.1, "it keeps its shape")
		ok(absf(r.vel.length() - pace) < 0.01, "and its speed")
	ok(fast > 40 and slow > 20, "some spin fast, some don't (%d, %d)" % [fast, slow])
	ok(turning >= 5 and still >= 2, "some walls turn, some don't (%d, %d)" % [turning, still])
	return true

## The user got to the planet by flying straight at it and shooting. A pilot who
## does only that, and shoots very well, must lose, and because of the steel.
func shooting_alone(level: int, steel: bool) -> void:
	var won := 0
	var hits := 0
	for i in 10:
		var s := Sim.new(300 + i, 12500.0, level)
		if not steel:
			s._steel_in = 1e9
		var bot := Bot.new(1.0, i)
		bot.dodges = false
		finish(s, bot)
		won += int(s.state == Sim.ARRIVED)
		hits += s.hits
	print("no input but straight on and shooting, planet %d, %s steel: won %d of 10, %.1f hits a flight" % [level, "with" if steel else "without", won, hits / 10.0])
	if steel:
		ok(won <= 1, "planet %d: shooting without dodging mustn't win (%d of 10)" % [level, won])
	else:
		ok(won >= 6, "planet %d: this pilot is good enough to prove something (%d of 10)" % [level, won])

## The user saw huge rocks appear from nowhere. A new one ahead must be a speck,
## with time left to dodge it, however fast the ship goes.
func test_no_sudden_rocks() -> bool:
	for mode: String in ["cruise", "boost", "brake", "bronte"]:
		var s := Sim.new(31, 12500.0, 3 if mode == "bronte" else 1)
		var bot := Bot.new(0.8)
		var widest := 0.0
		var soonest := 99.0
		var born := 0
		while not s.over() and s.time < 25.0:
			var c := bot.play(s, 1.0 / 60.0)
			c.boost = mode == "boost"
			c.brake = mode == "brake"
			s.fuel = 90.0
			s.hull = 100.0
			s.step(1.0 / 60.0, c)
			s.events.clear()
			for r in s.rocks:
				var d := r.pos - s.pos
				if r.piece or r.age > 0.017 or s.time < 0.1 or d.dot(s.forward()) < 0.75 * d.length():
					continue
				born += 1
				widest = maxf(widest, rad_to_deg(2.0 * atan(r.r * 1.12 / d.length())))
				soonest = minf(soonest, d.length() / (s.velocity() - r.vel).length())
		ok(born > 100, "%s: rocks appeared (%d)" % [mode, born])
		ok(widest < 2.5, "%s: a new rock looks tiny (%.1f degrees)" % [mode, widest])
		ok(soonest > 2.4, "%s: a new rock leaves time to dodge (%.1f s)" % [mode, soonest])
	ok(View.near_fade(1.0, 19.0) == 0.0 and View.near_fade(60.0, 19.0) == 1.0, "a rock at the camera is see-through")
	var last := 0.0
	for i in 200:
		var now := View.near_fade(20.0 + i * 0.2, 19.0)
		ok(now - last < 0.05, "and changes gradually")
		last = now
	return true
