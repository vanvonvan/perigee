class_name Bot
extends RefCounted
## Plays the game like a person: it sees late, reacts late and aims a little
## off. `skill` runs from 0 (slow and clumsy) to 1 (sharp).

var skill: float
var dodges := true          # false: only flies at its goal, and shoots very well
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
	if not dodges and not s.inside:
		return _gunner(s)
	_think -= dt
	if _think <= 0.0:
		_think = lerpf(0.34, 0.09, skill)
		_controls = Sim.Controls.new()
		_decide(s)
		_next.append([s.time + lerpf(0.5, 0.12, skill), _controls])
	while _next.size() > 1 and _next[1][0] <= s.time:
		_next.pop_front()
	return _next[0][1] if _next[0][0] <= s.time else _idle

## Never swerves, but hits whatever is about to hit it, at once and exactly.
func _gunner(s: Sim) -> Sim.Controls:
	_controls = Sim.Controls.new()
	_decide(s)
	_controls.fire = false
	var first: Sim.Rock = null
	for r in s.rocks:
		if r.heat > 0.0 and (first == null or r.heat > first.heat):
			first = r
	if first != null:
		var t := first.pos.distance_to(s.pos) / Sim.BOLT_SPEED
		_controls.aim = first.pos + first.vel * t
		_controls.fire = true
	return _controls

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
			# Near the entrance only small corrections: aim well down the tunnel.
			goal = s.station.place * Vector3(0, 0, -at - 330.0 if line > 14.0 and at < -650.0 else -200.0)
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
	if dodges:
		goal = _round_steel(s, goal)
	var want := _toward(b, goal - s.pos)
	# Swerve from the most urgent rock, and shoot it.
	var danger: Sim.Rock = null
	var worst := 0.0
	for r in s.rocks:
		# Steel comes first: it kills, and it can't be shot.
		var steel := r.kind == Sim.STEEL
		var urgent := r.heat + (1.0 if steel else 0.0)
		if dodges and r.heat > (lerpf(0.2, 0.05, skill) if steel else lerpf(0.45, 0.12, skill)) and (danger == null or urgent > worst):
			danger = r
			worst = urgent
	_controls.fire = false
	if dodges and danger == null:
		for k in s.slugs:
			var rel := k.vel - s.velocity()
			var d := k.pos - s.pos
			var t := -d.dot(rel) / rel.length_squared()
			if t < 0.0 or t > lerpf(0.7, 1.5, skill):
				continue
			var miss := b.inverse() * (d + rel * t)
			if miss.length() < 9.0:
				var away := -Vector2(miss.x, miss.y)
				# Aimed right at it: go on turning the way it already does.
				want = (away.normalized() if away.length() > 4.0 else Vector2(1, 0.4) * (1.0 if s.turn.x >= 0.0 else -1.0)).normalized()
				break
	if danger != null:
		var rel := danger.vel - s.velocity()
		var d := danger.pos - s.pos
		var t := maxf(0.0, -d.dot(rel) / rel.length_squared())
		var miss := b.inverse() * (d + rel * t)
		var away := -Vector2(miss.x, miss.y)
		if away.length() < 0.3:
			away = Vector2(1, 0.4)
		want = away.normalized()
		if danger.kind != Sim.STEEL:
			_aim_at(s, danger)
	else:
		for r in s.raiders:
			var d := r.pos - s.pos
			if d.length() < 620.0 and d.normalized().dot(-b.z) > 0.85:
				_controls.aim = r.pos + r.vel * d.length() / Sim.BOLT_SPEED + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * lerpf(0.05, 0.012, skill) * d.length()
				_controls.fire = true
				_controls.stick = want
				return
		for r in s.rocks:
			var d := r.pos - s.pos
			if r.kind != Sim.STEEL and d.length() < 260.0 and d.normalized().dot(-b.z) > 0.97:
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

## Where to fly so that no steel is in the way: the clear spot nearest to the
## straight line, as seen at the distance of the first sphere in the way.
func _round_steel(s: Sim, goal: Vector3) -> Vector3:
	var way := (goal - s.pos).normalized()
	var room := lerpf(9.0, 13.0, skill)
	var near: Array[Sim.Rock] = []
	var first: Sim.Rock = null
	for r in s.rocks:
		if r.kind != Sim.STEEL:
			continue
		var d := r.pos - s.pos
		var along := d.dot(way)
		if along < -5.0 or along > lerpf(330.0, 520.0, skill) * maxf(1.0, s.speed / Sim.CRUISE) or along > s.pos.distance_to(goal):
			continue
		near.append(r)
		var when := along / s.speed
		if (_later(r, when) - s.pos - way * along).length() < r.r + room and (first == null or along < (first.pos - s.pos).dot(way)):
			first = r
	# Swings past a dead star, but keeps well clear of it.
	for star in s.stars:
		var d := star.pos - s.pos
		var along := d.dot(way)
		if along < -20.0 or along > 900.0 * maxf(1.0, s.speed / Sim.CRUISE):
			continue
		var k := Sim.Rock.new()
		k.pos = star.pos
		k.r = lerpf(205.0, 160.0, skill)      # the clumsier, the wider
		near.append(k)
		if (d - way * along).length() < k.r + room and (first == null or along < (first.pos - s.pos).dot(way)):
			first = k
	if first == null:
		return goal
	var far := maxf(30.0, (first.pos - s.pos).dot(way))
	var right := way.cross(Vector3.UP).normalized()
	var up := right.cross(way)
	var best := goal
	var least := 1e9
	for i in 48:
		var at := s.pos + way * far + (right * cos(i * 2.4) + up * sin(i * 2.4)) * maxf(120.0, first.r + 75.0) * sqrt((i + 1) / 48.0)
		var cost := at.distance_to(s.pos + s.forward() * far)
		for r in near:
			cost += maxf(0.0, r.r + room + 2.0 - at.distance_to(_later(r, far / s.speed))) * 25.0
		if cost < least:
			least = cost
			best = at
	return best

static func _later(r: Sim.Rock, t: float) -> Vector3:
	if r.wheel == Vector3.ZERO:
		return r.pos + r.vel * t
	return r.hub + (r.pos - r.hub).rotated(r.wheel.normalized(), r.wheel.length() * t)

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
