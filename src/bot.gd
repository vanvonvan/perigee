class_name Bot
extends RefCounted
## Plays the game like a person: it sees late, reacts late and aims a little
## off. `skill` runs from 0 (slow and clumsy) to 1 (sharp).

var skill: float
var rng := RandomNumberGenerator.new()
var _controls := Sim.Controls.new()
var _next: Array = []       # decisions made, not yet carried out: [when, controls]
var _think := 0.0
var _idle := Sim.Controls.new()
var _gate: Station.Gate      # the one it is steering for, and how far off it judged
var _slip := Vector2.ZERO

func _init(level: float, seed_value := 1) -> void:
	skill = level
	rng.seed = seed_value

func play(s: Sim, dt: float) -> Sim.Controls:
	_think -= dt
	if _think <= 0.0:
		_think = lerpf(0.34, 0.09, skill)
		_controls = Sim.Controls.new()
		_decide(s)
		_next.append([s.time + lerpf(0.5, 0.12, skill), _controls])
	while _next.size() > 1 and _next[1][0] <= s.time:
		_next.pop_front()
	return _next[0][1] if _next[0][0] <= s.time else _idle

func _decide(s: Sim) -> void:
	var b := s.basis()
	var goal := s.planet_pos
	if s.inside:
		_tunnel(s)
		return
	if s.station:
		var at := s.station.along(s.pos)
		var line := Vector2((s.station.place.affine_inverse() * s.pos).x, (s.station.place.affine_inverse() * s.pos).y).length()
		if at < -Station.MOUTH:
			# Line up first, then go in.
			goal = s.station.place * Vector3(0, 0, maxf(60.0, -at - 330.0) if line > 14.0 else -200.0)
	# Fetch fuel or repairs when needed and in front.
	var best := 700.0
	var lining_up := goal != s.planet_pos and s.fuel > 20.0
	for p in s.pickups:
		if lining_up:
			break
		var need := s.fuel < 72.0 if p.kind == Sim.FUEL else s.hull < 75.0
		var d := p.pos - s.pos
		if need and d.normalized().dot(-b.z) > 0.5 and d.length() < best:
			best = d.length()
			goal = p.pos
	var want := _toward(b, goal - s.pos)
	# Swerve from the most urgent rock, and shoot it.
	var danger: Sim.Rock = null
	for r in s.rocks:
		if r.heat > lerpf(0.45, 0.12, skill) and (danger == null or r.heat > danger.heat):
			danger = r
	_controls.fire = false
	if danger != null:
		var rel := danger.vel - s.velocity()
		var d := danger.pos - s.pos
		var t := maxf(0.0, -d.dot(rel) / rel.length_squared())
		var miss := b.inverse() * (d + rel * t)
		var away := -Vector2(miss.x, miss.y)
		if away.length() < 0.3:
			away = Vector2(1, 0.4)
		want = away.normalized()
		_aim_at(s, danger)
	else:
		for r in s.rocks:
			var d := r.pos - s.pos
			if d.length() < 260.0 and d.normalized().dot(-b.z) > 0.97:
				_aim_at(s, r)
				break
	_controls.stick = want
	_controls.boost = false

## Through the station: find a clear place in the next gate and drift to it,
## easing off on the way. Clumsy players misjudge where the gap is.
func _tunnel(s: Sim) -> void:
	var st := s.station
	var here := st.along(s.pos)
	var f := st.place.basis.inverse() * s.forward()
	var drift := (Vector2(f.x, f.y) + Station.slope(here) * signf(f.z)) * s.speed
	# What it does now takes effect a moment later: judge from there.
	var q := st.off(s.pos) + drift * lerpf(0.4, 0.12, skill)
	var next: Station.Gate = null
	for g in st.gates:
		if g.s > here + 2.0 and not g.open:
			next = g
			break
	var goal := Vector2.ZERO
	_controls.fire = false
	if next and next.s - here < 330.0:
		var when := s.time + (next.s - here) / s.speed
		if next.kind == Station.DOOR:
			_controls.aim = st.gate_spot(next) + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * lerpf(9.0, 2.0, skill)
			_controls.fire = true
		else:
			var best := 1e9
			for i in 40:
				var c := Vector2.from_angle(i * 2.4) * 33.0 * sqrt(i / 40.0)
				var cost := c.distance_to(q) + maxf(0.0, 10.0 - Station.room(next, c, when)) * 12.0
				if cost < best:
					best = cost
					goal = c
			if next != _gate:
				_gate = next
				_slip = Vector2(rng.randfn(), rng.randfn()) * lerpf(6.0, 1.0, skill)
			goal += _slip
	var want := ((goal - q) * lerpf(1.7, 2.6, skill)).limit_length(80.0)
	_controls.stick = ((want - drift) / 110.0).limit_length(1.0)

func _aim_at(s: Sim, r: Sim.Rock) -> void:
	var dist := r.pos.distance_to(s.pos)
	var slip := dist * lerpf(0.09, 0.012, skill)
	_controls.aim = r.pos + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * slip
	_controls.fire = true

func _toward(b: Basis, d: Vector3) -> Vector2:
	var l := b.inverse() * d.normalized()
	var v := Vector2(l.x, l.y) * 2.5
	if l.z > 0.0:
		v = Vector2(signf(l.x), v.y)
	return v.limit_length(1.0)
