class_name Sim
extends RefCounted
## The rules of the game, with no drawing and no sound. Call step() with the
## player's Controls; read the state, and drain `events` for what happened.

enum { FLYING, DRIFTING, ARRIVED, LOST }
enum { ROCK, FUEL_ROCK, STEEL }
enum { FUEL, REPAIR }

const SHIP_R := 1.5          # smaller than the ship looks, so close calls are forgiven
const CRUISE := 150.0
const BOOST := 310.0
const BRAKE := 95.0
const FIELD_R := 700.0       # rocks live inside this distance
const FIELD_N := 420
const FRONTAL := 0.65        # how far off the middle of a sphere a crash is still head-on, 0-1
const STEEL_CRASH := 9
const STAR_CRASH := 10
const PULL := 1.1e6          # of a dead star: speed towards it, times the distance squared
const PULL_FAR := 640.0
const SHOT_BEND := 27.0       # how sharply shots curve round a star
const NO_RETURN := 86.0      # here it pulls as fast as the ship can fly; boosting helps a little longer
const SWING_R := 200.0       # pass a star closer than this and it throws you on
const SURGE := 330.0
const SPECK := 75.0          # new rocks start this many times their size away, so they look tiny
const WARNING := 3.6         # and at least this many seconds of flying away
const BOLT_SPEED := 1100.0
const BOLT_LIFE := 0.75
const FIRE_EVERY := 0.105
const FUEL_SECONDS := 42.0   # a full tank at cruising speed
const DRIFT_SECONDS := 10.0
const NEAR_GAP := 10.0
const PULL_R := 125.0         # cans this close come to the ship: about its turning circle
const TAKE_R := 16.0
const WAVE_R := 105.0         # how far a fuel can blows up what is round it
const WAVE_SPEED := 260.0
const PUSH_R := 480.0         # beyond the fire the wave can't burn, but it still pushes the ship
const PUSH := 150.0           # how hard, right next to the blast
const CAN_SAFE := 1.5         # seconds a new can can't be shot, so that a fuel rock's can survives
const GUIDE := 2.0            # how strongly the tunnel turns the nose along itself
const TUNNEL := 195.0         # the station carries the ship along, faster and for free
const MAX_PITCH := 1.35
const SPLITS := 6.5           # on Bronte, rocks at least this big break into three
const RAIDER_R := 9.0         # raiders: they fly past and shoot, and never turn back
const SLUG_SPEED := 380.0
const CHARGE := 0.55          # their guns glow this long before a burst
const LAST := 7              # the planet where all the dangers work together
const ENDLESS := 8           # from planet to planet, until the ship is lost
const STRETCH := 8500.0      # how far apart the planets are there
const JUMP_AT := 1000.0      # so close to a planet the ship jumps on to the next
const POST_R := 112.0        # how far out guards circle: a fuel blast in the middle gets them
const JOLT := 190.0            # how fast a fuel blast throws a sphere of steel, right beside it
const UNITS_PER_MILE := 10.0

class Controls:
	var stick := Vector2.ZERO    # x right, y up, length up to 1
	var aim := Vector3.ZERO      # the point in the world to shoot at
	var fire := false
	var boost := false
	var brake := false

class Rock:
	var pos: Vector3
	var vel: Vector3
	var r: float
	var hp: int
	var kind := ROCK
	var id: int
	var shape: int
	var axis: Vector3
	var spin: float
	var turned := 0.0        # how far steel has spun; its spin can change
	var piece := false       # broke off a bigger rock
	var loose := false       # steel that a blast has thrown
	var age := 0.0
	var heat := 0.0          # 0..1, how soon it will hit the ship
	var flash := 0.0
	var closing := false
	var threat := false
	var tail := false        # crosses the way ahead, trailing dust
	var dead := false
	var hub := Vector3.ZERO  # what a turning wall turns round
	var wheel := Vector3.ZERO    # its axis, as long as it turns fast; zero for none
	var reach := 0.0         # farther away than this it is left behind

class Pickup:
	var pos: Vector3
	var pulled := false
	var kind: int
	var age := 0.0

class Wave:
	var pos: Vector3
	var r := 0.0
	var rocks := 0
	var burnt_out := false
	var felt := false        # has it passed the ship?
	var thrown := {}         # the steel it has passed

class Star:
	var pos: Vector3
	var r := 28.0
	var axis: Vector3        # of the disc round it
	var age := 0.0
	var least := 1e9         # how close the ship came
	var used := false

class Raider:
	var pos: Vector3
	var vel: Vector3
	var bend: Vector3        # its line curves a little, always the same way
	var hp := 5
	var id: int
	var age := 0.0
	var flash := 0.0
	var wait := 0.4          # until the next burst
	var charge := 0.0        # 0..1, the glow before it
	var left := 0            # shots left in this burst
	var from_behind := false
	var hub := Vector3.ZERO  # what a guard circles; it stays at its post
	var wheel := Vector3.ZERO    # zero for raiders that fly past
	var passed := false

class Slug:
	var pos: Vector3
	var vel: Vector3
	var life := 3.0

class Bolt:
	var pos: Vector3
	var vel: Vector3
	var life := BOLT_LIFE

var rng := RandomNumberGenerator.new()
var state := FLYING
var time := 0.0
var pos := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var turn := Vector2.ZERO     # turning speed now, for banking the ship
var speed := CRUISE
var hull := 100.0
var fuel := 100.0
var drift_left := DRIFT_SECONDS
var safe := 0.0              # seconds left without damage after a hit
var calm := 0.0              # the same, but after a shove: the ship isn't hurt, so it doesn't blink
var push := Vector3.ZERO     # how a blast is moving the ship
var boosting := false
var braking := false

var refill := true           # tests of single things turn this off
var level := 1
var field_n := FIELD_N
var swarms := 0
var _swarm_in := 500.0       # units of flight until the next swarm
var world := 1               # whose sky and planet are seen
var jumps := 0               # endless: planets left behind
var mix: Array[int] = []     # endless: the dangers here, called by the planet that brought them
var miles := 0.0
var _worlds: Array[int] = [] # endless: still to come before any comes again
var station: Station         # null when the flight has none
var inside := false          # in the station's tunnel
var tunnel_hits := 0
var doors_opened := 0
var _way := Vector2.ZERO     # the tunnel's direction a step ago: yaw, pitch
var _guided := false
var crashed := -1            # the kind of gate that ended the flight, or STEEL_CRASH

var planet_pos: Vector3
var planet_r := 5000.0
var start_gap: float
var best_gap: float

var score := 0.0
var chain := 0.0             # builds the multiplier; a hit empties it
var kills := 0
var nears := 0
var hits := 0
var lost_to := ""

var rocks: Array[Rock] = []
var pickups: Array[Pickup] = []
var bolts: Array[Bolt] = []
var waves: Array[Wave] = []
var raiders: Array[Raider] = []
var slugs: Array[Slug] = []
var raids := 0
var _posted := false         # the station's guards
var raiders_down := 0
var _raid_in := 4.0
var stars: Array[Star] = []
var swings := 0
var surge := 0.0             # seconds left of the push from a swing: fast, and free
var near_star := 0.0         # 0..1, how hard one pulls now
var _fall := Vector3.ZERO
var _star_in := 500.0
var machines := 0
var _machine_in := 300.0     # units of flight until the next machine
var events: Array[Dictionary] = []

var _next_id := 0
var _gun := 0
var _reload := 0.0
var _path_in := 1.0
var _threat_in := 2.5
var _cross_in := 4.0
var _fuel_in := 5.0
var _repair_in := 20.0
var _steel_in := 900.0       # how far to fly until the next steel is put in the way
var steels := 0

func _init(seed_value: int, distance := 12500.0, level_ := 1) -> void:
	rng.seed = seed_value
	level = level_
	if level == 3:
		field_n = 560
	world = level
	if level == LAST:
		distance = 15000.0
		_swarm_in = 150.0
		_star_in = 100.0
	if level == ENDLESS:
		distance = STRETCH
		_choose()
	_enter(distance)

## A new piece of space: a planet far ahead, and rocks all round.
func _enter(distance: float) -> void:
	# The planet is off to one side, so that finding it is the first thing to do.
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	planet_pos = Vector3(side * 0.42, 0.10, -1.0).normalized() * (distance + planet_r)
	start_gap = gap()
	best_gap = start_gap
	if level == 2:
		var way := planet_pos.normalized()
		station = Station.new(way * 3400.0, way)
	elif level == LAST:
		var way := planet_pos.normalized()
		station = Station.new(way * 4000.0, way)
	elif level == ENDLESS and mix.has(2):
		var way := planet_pos.normalized()
		station = Station.new(way * 1900.0, way)
	for i in field_n:
		var p := _in_ball(FIELD_R)
		if p.length() > 130.0:
			_add_rock(p, _in_ball(9.0), _size())

## Endless: which planet comes next, and what waits there. It always brings its
## own danger; later others join in.
func _choose() -> void:
	if _worlds.is_empty():
		_worlds = [1, 2, 3, 4, 5, 6, 7]
	# Gently at first: the station comes second at the earliest.
	var easy := _worlds.filter(func(w: int) -> bool: return w < 5 and (w != 2 or jumps > 0)) if jumps < 2 else _worlds
	world = easy[rng.randi() % easy.size()]
	_worlds.erase(world)
	mix.clear()
	if world > 1 and world < 7:
		mix.append(world)
	var count := 1 + mini(2, jumps / 3) + (1 if world == 7 and jumps > 3 else 0)
	var others: Array[int] = [3, 4, 5, 6]
	while mix.size() < count and not others.is_empty():
		var k := others[rng.randi() % others.size()]
		others.erase(k)
		# Machines and dead stars together could leave no way through.
		if not mix.has(k) and not (k == 5 and mix.has(6) or k == 6 and mix.has(5)):
			mix.append(k)

## Fuel gets short in the endless flight: less in every can.
func _can_worth() -> float:
	return maxf(0.3, 1.0 - 0.09 * jumps) if level == ENDLESS else 1.0

## Just before the planet the ship is flung on to the next. Whatever was near
## stays behind; hull, points and what is left of the fuel come along.
func _jump() -> void:
	jumps += 1
	_choose()
	var worth := 250 * jumps
	score += worth
	fuel = minf(100.0, fuel + 25.0 * _can_worth())
	if state == DRIFTING:
		state = FLYING
		drift_left = DRIFT_SECONDS
	pos = Vector3.ZERO
	yaw = 0.0
	pitch = 0.0
	turn = Vector2.ZERO
	push = Vector3.ZERO
	_fall = Vector3.ZERO
	surge = 0.0
	near_star = 0.0
	inside = false
	_guided = false
	station = null
	_posted = false
	for a: Array in [rocks, pickups, bolts, waves, raiders, slugs, stars, events]:
		a.clear()
	_swarm_in = 150.0
	_star_in = 100.0
	_machine_in = 300.0
	_raid_in = 4.0
	_steel_in = 900.0
	_threat_in = 2.5
	_cross_in = 4.0
	_enter(STRETCH)
	for r in rocks:
		r.age = 9.0              # there already, not fading in
	events.append({t = "jump", points = worth})

func basis() -> Basis:
	return Basis.from_euler(Vector3(pitch, yaw, 0.0))

func forward() -> Vector3:
	return -basis().z

func velocity() -> Vector3:
	return forward() * speed

## How far there is still to fly before the planet catches the ship.
func gap() -> float:
	return maxf(0.0, pos.distance_to(planet_pos) - planet_r - 320.0)

func progress() -> float:
	return 1.0 - best_gap / start_gap

## How hard things are, 0..1: more towards the planet, or with every jump.
func hardness() -> float:
	return minf(1.0, (jumps + progress()) * 0.13) if level == ENDLESS else progress()

## Do raiders guard the fuel and the station, and does steel turn round stars?
func guarded() -> bool:
	return level == LAST or level == ENDLESS and jumps >= 4

## Is this danger about here? Each is called by the planet that brought it. On
## the last one they come in turns, and work together: guarded swarms, a guarded
## station (its own thing), dead stars in steel rings, machines and raiders.
func brings(danger: int) -> bool:
	if level == ENDLESS:
		return mix.has(danger)
	if level != LAST:
		return level == danger
	var flown := start_gap - best_gap
	match danger:
		3: return flown < 2300.0
		6: return flown > 5900.0 and flown < 8000.0
		5: return flown > 8900.0
		4: return flown > 9700.0
	return false

func multiplier() -> int:
	return 1 + mini(4, int(chain / 4.0))

func over() -> bool:
	return state == ARRIVED or state == LOST

func step(dt: float, c: Controls) -> void:
	time += dt
	if over():
		_step_after(dt)
		return
	var from := pos
	_fly(dt, c)
	if station:
		_touch_station(from, dt)
		if over():
			return
	if level >= 6:
		_pull(dt)
		if over():
			return
	_burn(dt)
	if over():
		return
	_shoot(dt, c)
	_move_bolts(dt)
	_move_waves(dt)
	_move_rocks(dt)
	_move_raiders(dt)
	_take_pickups(dt)
	_spawn(dt)
	_measure()

func _step_after(dt: float) -> void:
	if state == ARRIVED:
		# On down into the air, never into the ground.
		speed = lerpf(speed, 190.0, 1.0 - exp(-dt * 1.5))
		pos += velocity() * dt
		var up := pos - planet_pos
		if up.length() < planet_r + 70.0:
			pos = planet_pos + up.normalized() * (planet_r + 70.0)
	for r in rocks:
		r.pos += r.vel * dt
		r.heat = 0.0
	for r in raiders:
		r.pos += r.vel * dt
		r.charge = 0.0
	for k in slugs:
		k.pos += k.vel * dt
	_move_bolts(dt)
	_move_waves(dt)

func _fly(dt: float, c: Controls) -> void:
	var drifting := state == DRIFTING
	boosting = c.boost and not drifting
	braking = c.brake and not boosting and not drifting
	var want := BOOST if boosting else (BRAKE if braking else CRUISE)
	if drifting:
		want = 80.0
	elif inside:
		want = BOOST if boosting else (130.0 if braking else TUNNEL)
	if surge <= 0.0:
		speed = lerpf(speed, want, 1.0 - exp(-dt * (0.35 if drifting else 2.6)))
	if surge > 0.0:
		speed = lerpf(speed, SURGE, 1.0 - exp(-dt * 3.0))
	surge = maxf(0.0, surge - dt)
	var stick := c.stick.limit_length(1.0)
	var rate := Vector2(1.45, 1.2)
	if boosting:
		rate *= 0.62
	elif braking:
		rate *= 1.3
	elif drifting:
		rate *= 0.4
	turn = turn.lerp(stick * rate, 1.0 - exp(-dt * 7.0))
	yaw = wrapf(yaw - turn.x * dt, -PI, PI)
	pitch = clampf(pitch + turn.y * dt, -MAX_PITCH, MAX_PITCH)
	if inside:
		_guide(dt)
	else:
		_guided = false
	pos += (velocity() + push + _fall) * dt
	push *= exp(-dt * 2.4)
	safe = maxf(0.0, safe - dt)
	calm = maxf(0.0, calm - dt)

func _burn(dt: float) -> void:
	if state == DRIFTING:
		drift_left -= dt
		if drift_left <= 0.0:
			_lose("OUT OF FUEL")
		return
	if inside or surge > 0.0:
		return
	var burn := 100.0 / FUEL_SECONDS
	if boosting:
		burn *= 2.7
	elif braking:
		burn *= 0.8
	var before := fuel
	fuel = maxf(0.0, fuel - burn * dt)
	if before >= 25.0 and fuel < 25.0:
		events.append({t = "low_fuel"})
	if fuel <= 0.0:
		state = DRIFTING
		drift_left = DRIFT_SECONDS
		events.append({t = "drift"})

func _shoot(dt: float, c: Controls) -> void:
	_reload = maxf(0.0, _reload - dt)
	if not c.fire or _reload > 0.0:
		return
	_reload = FIRE_EVERY
	_gun = 1 - _gun
	var b := basis()
	var from := pos + b * Vector3(2.1 if _gun == 1 else -2.1, -0.3, -1.4)
	var dir := (c.aim - from).normalized()
	if dir.dot(-b.z) < 0.2:
		dir = -b.z
	dir = _assist(from, dir)
	var bolt := Bolt.new()
	bolt.pos = from
	bolt.vel = dir * BOLT_SPEED
	bolts.append(bolt)
	events.append({t = "shot", pos = from})

## Nudges a shot onto a rock that is very nearly under the aim, leading it.
func _assist(from: Vector3, dir: Vector3) -> Vector3:
	var best := 0.0
	var out := dir
	for r in rocks:
		var d := r.pos - from
		var dist := d.length()
		if dist > 620.0 or dist < 5.0:
			continue
		var lead := (d + r.vel * (dist / BOLT_SPEED)).normalized()
		var room := 0.035 + r.r / dist
		var off := lead.angle_to(dir) if lead.dot(dir) > 0.9 else 9.0
		if off < room:
			var worth := (1.0 - off / room) + r.heat + 60.0 / (dist + 60.0)
			if worth > best:
				best = worth
				out = lead
	for r in raiders:
		var d := r.pos - from
		var dist := d.length()
		var lead := (d + r.vel * (dist / BOLT_SPEED)).normalized()
		var room := 0.045 + RAIDER_R / maxf(dist, 1.0)
		if dist < 800.0 and lead.dot(dir) > 0.9 and lead.angle_to(dir) < room:
			var worth := 1.6 - lead.angle_to(dir) / room
			if worth > best:
				best = worth
				out = lead
	if inside:
		for g in station.gates:
			var d := station.gate_spot(g) - from
			if g.kind == Station.DOOR and not g.open and d.length() < 620.0 and d.angle_to(dir) < 0.05 + 12.0 / d.length():
				return d.normalized()
	return out

func _move_bolts(dt: float) -> void:
	for i in range(bolts.size() - 1, -1, -1):
		var b := bolts[i]
		b.life -= dt
		b.vel = _bent(b.pos, b.vel, dt)
		if b.vel == Vector3.ZERO:
			bolts.remove_at(i)
			continue
		var move := b.vel * dt
		var hit: Rock = null
		var hit_at := 2.0
		for r in rocks:
			var d := r.pos - b.pos
			var reach := r.r + 1.3
			if absf(d.x) > 60.0 or absf(d.y) > 60.0 or absf(d.z) > 60.0:
				continue
			var k := clampf(d.dot(move) / move.length_squared(), 0.0, 1.0)
			if (d - move * k).length_squared() < reach * reach and k < hit_at:
				hit = r
				hit_at = k
		if _bolt_hits_raider(b.pos, move, hit_at):
			bolts.remove_at(i)
			continue
		if inside and _bolt_hits_station(b.pos, move):
			bolts.remove_at(i)
			continue
		var can := _can_hit(b.pos, move) if hit == null else null
		b.pos += move
		if can != null:
			_blow_up(can)
			b.life = 0.0
		if hit != null and hit.kind == STEEL:
			# Sparks, and nothing else.
			events.append({t = "spark", pos = hit.pos + (b.pos - move * (1.0 - hit_at) - hit.pos).normalized() * hit.r})
		elif hit != null:
			_damage_rock(hit, b.pos - move * (1.0 - hit_at))
		if hit != null or b.life <= 0.0:
			bolts.remove_at(i)

func _damage_rock(r: Rock, at: Vector3) -> void:
	r.hp -= 1
	r.flash = 1.0
	r.vel += (r.pos - pos).normalized() * 8.0 / r.r
	if r.hp > 0:
		events.append({t = "chip", pos = at, r = r.r})
		return
	_destroy(r)

func _destroy(r: Rock, splits := true) -> void:
	kills += 1
	chain += 1.0
	var worth := int((20 if r.r < 5.0 else (50 if r.r < 10.0 else 120)) * multiplier())
	score += worth
	events.append({t = "boom", pos = r.pos, r = r.r, vel = r.vel, kind = r.kind, points = worth})
	if r.kind == FUEL_ROCK:
		_add_pickup(r.pos, FUEL)
	elif splits and brings(3) and r.r >= SPLITS:
		_split(r)
	r.dead = true
	rocks.erase(r)

## Three pieces fly apart, across the line of fire: shot from afar they spread
## out of the way, shot late they are all round the ship. Fire leaves none.
func _split(r: Rock) -> void:
	var way := (r.pos - pos).normalized()
	var side := way.cross(basis().y).normalized()
	var turn_ := rng.randf_range(0.0, TAU)
	for i in 3:
		var out := side.rotated(way, turn_ + i * TAU / 3.0)
		var k := _add_rock(r.pos + out * r.r * 0.6, r.vel * 0.5 + out * rng.randf_range(24.0, 42.0) + way * rng.randf_range(0.0, 14.0), r.r * rng.randf_range(0.5, 0.6))
		k.kind = ROCK
		k.piece = true

## A can that is already on its way to the ship can't be shot: the same hand
## steers and aims, so flying at fuel would destroy it.
func _can_hit(from: Vector3, move: Vector3) -> Pickup:
	for p in pickups:
		if p.kind != FUEL or p.pulled or p.age < CAN_SAFE:
			continue
		var d := p.pos - from
		var k := clampf(d.dot(move) / move.length_squared(), 0.0, 1.0)
		if (d - move * k).length() < 5.5:
			return p
	return null

func _blow_up(p: Pickup) -> void:
	pickups.erase(p)
	var w := Wave.new()
	w.pos = p.pos
	waves.append(w)
	chain += 1.0
	var worth := 100 * multiplier()
	score += worth
	events.append({t = "fuel_boom", pos = p.pos, points = worth})

## Burning fuel spreads: it breaks rocks as it reaches them, and sets off cans.
func _move_waves(dt: float) -> void:
	for i in range(waves.size() - 1, -1, -1):
		var w := waves[i]
		w.r += WAVE_SPEED * dt
		if not over() and not w.felt and pos.distance_to(w.pos) < w.r:
			w.felt = true
			_shove(w)
		if not over():
			_throw_steel(w)
		if not over() and not w.burnt_out:
			for k in range(rocks.size() - 1, -1, -1):
				var r := rocks[k]
				if r.kind != STEEL and r.pos.distance_to(w.pos) < w.r + r.r:
					w.rocks += 1
					_destroy(r, false)
			for r: Raider in raiders.duplicate():
				if r.pos.distance_to(w.pos) < w.r + RAIDER_R:
					_down(r, true)
			if station:
				for g in station.gates:
					if g.kind == Station.DOOR and not g.open and station.gate_spot(g).distance_to(w.pos) < w.r:
						_open(g)
			for p: Pickup in pickups.duplicate():
				if p.kind == FUEL and not p.pulled and p.age >= CAN_SAFE and p.pos.distance_to(w.pos) < w.r:
					_blow_up(p)
		if w.r >= WAVE_R and not w.burnt_out:
			w.burnt_out = true
			if w.rocks >= 3:
				events.append({t = "fuel_combo", pos = w.pos, rocks = w.rocks})
		if w.r >= PUSH_R:
			waves.remove_at(i)

## Nothing breaks steel, but a fuel blast throws it, out of a turning wall too.
func _throw_steel(w: Wave) -> void:
	for r in rocks:
		if r.kind != STEEL or w.thrown.has(r.id):
			continue
		var far := r.pos.distance_to(w.pos)
		if far > w.r + r.r:
			continue
		w.thrown[r.id] = true
		var force := 1.0 - far / PUSH_R
		if force <= 0.0:
			continue
		var out := (r.pos - w.pos).normalized() if far > 0.1 else basis().x
		_set_loose(r, r.vel + out * JOLT * force * 14.0 / r.r)
		r.spin += signf(r.spin) * 7.0 * force

func _set_loose(r: Rock, vel: Vector3) -> void:
	r.wheel = Vector3.ZERO
	r.loose = true
	r.vel = vel

## Thrown steel knocks other steel away, like billiard balls.
func _knock_steel() -> void:
	var heard := 0
	var steel := rocks.filter(func(r: Rock) -> bool: return r.kind == STEEL)
	for a: Rock in steel:
		if not a.loose:
			continue
		for b: Rock in steel:
			if b == a or b.loose and b.id < a.id:
				continue
			var d := b.pos - a.pos
			if d.length() >= a.r + b.r or d.length() < 0.01:
				continue
			var n := d.normalized()
			var hard := (a.vel - b.vel).dot(n)
			if hard <= 0.0:
				continue
			var ma := a.r ** 3
			var mb := b.r ** 3
			var hit := 1.9 * hard / (ma + mb)
			_set_loose(b, b.vel + n * hit * ma)
			a.vel -= n * hit * mb
			# A machine blown apart would clang forty times at once.
			heard += 1
			if heard <= 2:
				events.append({t = "spark", pos = a.pos + n * a.r})

## The wave throws the ship aside and turns its nose away, but never hurts it,
## nor lets it be hurt by a rock it is thrown into.
func _shove(w: Wave) -> void:
	var force := 1.0 - pos.distance_to(w.pos) / PUSH_R
	if force <= 0.0:
		return
	var b := basis()
	var away := b.inverse() * (pos - w.pos).normalized()
	# Mostly sideways: straight back would only feel like braking.
	var side := Vector2(away.x, away.y)
	if side.length() < 0.12:
		side = Vector2(away.x + (0.6 if rng.randf() < 0.5 else -0.6), 0.8)
	side = side.normalized()
	push = (push + (b.x * side.x + b.y * side.y - b.z * -0.35 * signf(away.z)) * PUSH * force).limit_length(PUSH * 1.2)
	turn += Vector2(side.x, side.y) * 2.6 * force
	calm = maxf(calm, 0.6 + 0.7 * force)
	events.append({t = "shoved", force = force, side = side.x})

func _move_rocks(dt: float) -> void:
	_knock_steel()
	var v := velocity()
	var i := rocks.size() - 1
	while i >= 0:
		var r := rocks[i]
		r.age += dt
		if r.flash > 0.0:
			r.flash = maxf(0.0, r.flash - dt * 7.0)
		r.turned += r.spin * dt
		if r.wheel != Vector3.ZERO:
			_turn(r, dt)
		else:
			r.pos += r.vel * dt
		if station and r.loose and _rock_hits_station(r, true):
			r.pos -= r.vel * dt
			r.vel *= -0.6
			events.append({t = "spark", pos = r.pos})
		elif station and _rock_hits_station(r):
			rocks.remove_at(i)
			i -= 1
			continue
		var d := r.pos - pos
		var d2 := d.length_squared()
		if d2 > r.reach * r.reach:
			if r.threat or r.kind == STEEL or rocks.size() > field_n:
				rocks.remove_at(i)
			else:
				_recycle(r)
			i -= 1
			continue
		r.heat = 0.0
		if d2 < 250000.0 or r.kind == STEEL:
			var rel := r.vel - v
			var closing := d.dot(rel) < 0.0
			var rr := rel.length_squared()
			if closing and rr > 1.0:
				var ttc := -d.dot(rel) / rr
				if ttc < 2.6:
					var miss := (d + rel * ttc).length() - r.r
					if miss < 5.0:
						r.heat = (1.0 - ttc / 2.6) * clampf((5.0 - miss) / 3.0, 0.0, 1.0)
			# Where was the closest point during this step?
			var back := clampf(d.dot(rel) / maxf(rr, 1.0), 0.0, dt)
			var close := (d - rel * back).length() - r.r * 0.9
			if close < SHIP_R and r.kind == STEEL:
				_hit_steel(r)
				if over():
					return
			elif close < SHIP_R:
				if _hit_ship(r, close):
					rocks.remove_at(i)
					i -= 1
					if over():
						return
					continue
			elif r.closing and not closing and close < NEAR_GAP + SHIP_R and safe <= 0.0:
				_near(r, d, close - SHIP_R)
			r.closing = closing
		i -= 1

## Steel doesn't give way. Head-on is the end; a touch on the side hurts, and the
## ship scrapes round it. A blast that throws the ship at it does no harm.
func _hit_steel(r: Rock) -> void:
	var b := basis()
	var out := (pos - r.pos).normalized()
	var side := b.inverse() * out
	var flat := Vector2(side.x, side.y)
	var frontal := flat.length() < FRONTAL
	if flat.length() < 0.15:
		flat = Vector2(0.15 if side.x >= 0.0 else -0.15, 0.05)
	flat = flat.normalized()
	if frontal and calm <= 0.0:
		hits += 1
		hull = 0.0
		crashed = STEEL_CRASH
		events.append({t = "hit", pos = pos - out * SHIP_R, harm = 100.0, graze = false, side = -side.x, steel = true})
		_lose("CRASHED INTO STEEL")
		return
	if safe <= 0.0 and calm <= 0.0:
		hull = maxf(0.0, hull - 20.0)
		hits += 1
		safe = 0.9
		chain = 0.0
		events.append({t = "hit", pos = pos - out * SHIP_R, harm = 20.0, graze = true, side = -side.x, steel = true})
		push += (b.x * flat.x + b.y * flat.y) * 45.0
		turn += flat
	out = (out + (b.x * flat.x + b.y * flat.y) * 0.12).normalized()
	pos = r.pos + out * (r.r * 0.9 + SHIP_R)
	r.closing = false
	if hull <= 0.0:
		_lose("CRASHED INTO STEEL")

## True if the rock broke on the ship. A glancing touch costs little.
func _hit_ship(r: Rock, _close: float) -> bool:
	if safe > 0.0 or calm > 0.0:
		return false
	var rel := r.vel - velocity()
	var d := r.pos - pos
	var along := absf(d.normalized().dot(rel.normalized()))
	var graze := along < 0.6
	var harm := 12.0 if graze else 22.0 + minf(r.r, 14.0) * 1.6
	hull = maxf(0.0, hull - harm)
	hits += 1
	safe = 0.9
	chain = 0.0
	events.append({t = "hit", pos = pos + d.normalized() * SHIP_R, harm = harm, graze = graze, side = basis().x.dot(d.normalized())})
	if hull <= 0.0:
		_lose("SHIP DESTROYED")
		return false
	if graze:
		r.vel += d.normalized() * 30.0
		return false
	events.append({t = "boom", pos = r.pos, r = r.r, vel = r.vel, kind = r.kind, points = 0})
	return true

func _near(r: Rock, d: Vector3, space: float) -> void:
	nears += 1
	chain += 1.5
	var worth := int(lerpf(60.0, 20.0, clampf(space / NEAR_GAP, 0.0, 1.0))) * multiplier()
	score += worth
	events.append({t = "near", pos = r.pos, side = basis().x.dot(d.normalized()), points = worth, r = r.r})

func _take_pickups(dt: float) -> void:
	for i in range(pickups.size() - 1, -1, -1):
		var p := pickups[i]
		p.age += dt
		var d := pos - p.pos
		var dist := d.length()
		p.pulled = dist < PULL_R
		if p.pulled:
			# Stronger the closer it is, and it keeps up with the ship.
			var k := 1.0 - dist / PULL_R
			p.pos += d.normalized() * minf(dist, speed * lerpf(0.55, 1.7, k) * dt)
		if dist < TAKE_R:
			if p.kind == FUEL:
				fuel = minf(100.0, fuel + 26.0 * _can_worth())
				if state == DRIFTING:
					state = FLYING
					score += 250
					events.append({t = "rescued"})
			else:
				hull = minf(100.0, hull + 35.0)
			score += 25 * multiplier()
			events.append({t = "pickup", kind = p.kind, pos = p.pos})
			pickups.remove_at(i)
		elif dist > 2000.0 or (dist > 260.0 and d.dot(forward()) > 0.0):
			pickups.remove_at(i)

func _measure() -> void:
	var g := gap()
	if g < best_gap:
		score += (best_gap - g) / UNITS_PER_MILE
		miles += (best_gap - g) / UNITS_PER_MILE
		best_gap = g
	if level == ENDLESS:
		if g <= JUMP_AT:
			_jump()
		return
	if g <= 0.0:
		state = ARRIVED
		var bonus := int(fuel * 10.0 + hull * 5.0)
		score += bonus
		events.append({t = "arrived", bonus = bonus})

func _lose(why: String) -> void:
	state = LOST
	lost_to = why
	events.append({t = "lost", pos = pos})

# ---- the station ----

func _touch_station(from: Vector3, dt: float) -> void:
	var s := station.along(pos)
	var was := station.along(from)
	for h in station.hoops:
		if not h.taken and pos.distance_to(h.pos) < 34.0:
			h.taken = true
			chain += 1.0
			var worth := 30 * multiplier()
			score += worth
			events.append({t = "hoop", pos = h.pos, points = worth})
	if s < -Station.MOUTH - 400.0 or s > Station.LONG + 400.0:
		return
	var q := station.off(pos)
	var out := q.length()
	var r := Station.inner(s)
	var before := inside
	if s > -Station.MOUTH and s < Station.LONG:
		# Which side of the wall? Coming in at the lip, the nearer one.
		if inside or out < (r + Station.outer(s)) * 0.5 and (was <= -Station.MOUTH or was >= Station.LONG):
			inside = true
			if out > r - 2.0:
				_slide(s, q, r - 2.0, dt)
			_cross_gates(was, s, station.off(from), station.off(pos))
		elif out < Station.outer(s) + 2.0:
			_bounce(station.place.basis * Vector3(q.x, q.y, 0.0).normalized(), Station.outer(s) + 2.0 - out)
	else:
		inside = false
	if inside and not before:
		events.append({t = "enter"})
	elif before and not inside:
		if s >= Station.LONG:
			var worth := (500 + (500 if tunnel_hits == 0 else 0)) * multiplier()
			score += worth
			events.append({t = "through", points = worth, clean = tunnel_hits == 0})
		else:
			events.append({t = "left"})
	if not inside:
		for at: float in Station.RINGS:
			var hub := Station.bend(at)
			var l := station.place.affine_inverse() * pos
			var flat := Vector2(l.x, l.y) - hub
			var gap_ := Vector2(flat.length() - Station.RING_R, -l.z - at)
			if gap_.length() < Station.RING_THICK + 2.0:
				var n := gap_.normalized()
				var side := flat.normalized() * n.x
				_bounce(station.place.basis * Vector3(side.x, side.y, -n.y), Station.RING_THICK + 2.0 - gap_.length())

## The tunnel carries the ship round its bends. Steering moves it off the
## middle; letting go flies straight on.
func _guide(dt: float) -> void:
	var s := station.along(pos)
	var f := station.place.basis.inverse() * forward()
	var way := -1.0 if f.z < 0.0 else 1.0
	var tilt := Station.slope(s) * -way if s > 0.0 else Vector2.ZERO
	var want := (station.place.basis * Vector3(tilt.x, tilt.y, way)).normalized()
	var to := Vector2(atan2(-want.x, -want.z), asin(want.y))
	# Turn exactly as much as the tunnel does: lagging behind it would drag the
	# ship sideways into the gates.
	if _guided:
		yaw += angle_difference(_way.x, to.x)
		pitch += to.y - _way.y
	_way = to
	_guided = true
	var k := 1.0 - exp(-dt * GUIDE)
	yaw = lerp_angle(yaw, to.x, k)
	pitch = lerpf(pitch, to.y, k)

## Along the tunnel's wall: sparks and a little damage, and the nose is turned
## back the way the tunnel goes.
func _slide(s: float, q: Vector2, limit: float, dt: float) -> void:
	var n := q.normalized()
	var b := Station.bend(s)
	var l := n * limit + b
	pos = station.place * Vector3(l.x, l.y, -s)
	var f := station.place.basis.inverse() * forward()
	var way := -1.0 if f.z < 0.0 else 1.0
	var tilt := Station.slope(s) if s > 0.0 else Vector2.ZERO
	var across := Vector2(f.x, f.y) / maxf(0.2, absf(f.z)) - tilt * -way
	var outward := across.dot(n)
	if outward > -0.10:
		across -= n * (outward + 0.10)
	across = across.limit_length(0.8) + tilt * -way
	_face(station.place.basis * Vector3(across.x, across.y, way).normalized())
	push = Vector3.ZERO
	if safe <= 0.0 and calm <= 0.0:
		var harm := 3.0 + clampf(outward, 0.0, 1.0) * 10.0
		_hurt(harm, station.place.basis * Vector3(n.x, n.y, 0.0), true)
		safe = 0.7
	elif rng.randf() < dt * 25.0:
		events.append({t = "scrape", pos = pos + station.place.basis * Vector3(n.x, n.y, 0.0) * 2.5})

func _face(f: Vector3) -> void:
	pitch = clampf(asin(clampf(f.y, -1.0, 1.0)), -MAX_PITCH, MAX_PITCH)
	yaw = atan2(-f.x, -f.z)

## Off the outside of the station.
func _bounce(n: Vector3, deep: float) -> void:
	pos += n * deep
	var f := forward()
	if f.dot(n) < 0.15:
		_face((f - n * (f.dot(n) - 0.35)).normalized())
	if safe <= 0.0 and calm <= 0.0:
		_hurt(22.0, -n, false)

func _hurt(harm: float, way: Vector3, graze: bool, why := "SHIP DESTROYED") -> void:
	hull = maxf(0.0, hull - harm)
	hits += 1
	if station:
		tunnel_hits += 1
	safe = 0.9
	chain = chain * 0.5 if graze else 0.0
	events.append({t = "hit", pos = pos + way * SHIP_R, harm = harm, graze = graze, side = basis().x.dot(way), shot = why == "SHOT DOWN"})
	if hull <= 0.0:
		_lose(why)

func _cross_gates(was: float, now: float, q0: Vector2, q1: Vector2) -> void:
	for g in station.gates:
		if (was - g.s) * (now - g.s) > 0.0 or was == now:
			continue
		var q := q0.lerp(q1, clampf((g.s - was) / (now - was), 0.0, 1.0))
		var space := Station.room(g, q, time) - SHIP_R
		var side := basis().x.dot(station.place.basis * Vector3(signf(q.x), 0, 0))
		if space < 0.0:
			# Gates are solid: this is the end, whatever the hull.
			pos = station.spot(g.s, q) - forward() * SHIP_R
			hits += 1
			tunnel_hits += 1
			crashed = g.kind
			hull = 0.0
			_lose("CRASHED INTO A CLOSED DOOR" if g.kind == Station.DOOR else "CRASHED INTO A GATE")
			return
		else:
			events.append({t = "gate", side = side})
			if space < 7.0:
				nears += 1
				chain += 1.5
				var worth := 40 * multiplier()
				score += worth
				events.append({t = "near", pos = pos, side = side, points = worth, r = 6.0})

func _bolt_hits_station(at: Vector3, move: Vector3) -> bool:
	var s0 := station.along(at)
	var s1 := station.along(at + move)
	for g in station.gates:
		if s0 > g.s or s1 < g.s or g.open:
			continue
		var p := at + move * ((g.s - s0) / maxf(0.01, s1 - s0))
		var q := station.off(p)
		if Station.room(g, q, time) > 0.0:
			continue
		if g.kind == Station.DOOR and q.length() < Station.CORE_R + 3.0:
			g.hp -= 1
			if g.hp <= 0:
				_open(g)
			else:
				events.append({t = "chip", pos = p, r = 6.0})
		else:
			events.append({t = "scrape", pos = p})
		return true
	if s1 > 0.0 and s1 < Station.LONG and station.off(at + move).length() > Station.INNER:
		events.append({t = "scrape", pos = at + move})
		return true
	return false

func _open(g: Station.Gate) -> void:
	g.open = true
	doors_opened += 1
	chain += 1.0
	var worth := 100 * multiplier()
	score += worth
	events.append({t = "door", pos = station.gate_spot(g), points = worth})

func _rock_hits_station(r: Rock, quiet := false) -> bool:
	var s := station.along(r.pos)
	if s < -Station.MOUTH - r.r or s > Station.LONG + r.r:
		return false
	if station.off(r.pos).length() > Station.outer(s) + r.r:
		return false
	if not quiet and not inside and r.pos.distance_to(pos) < 600.0:
		events.append({t = "boom", pos = r.pos, r = r.r, vel = Vector3.ZERO, kind = ROCK, points = 0})
	return true

## Puts out the station's cans as the ship gets near them.
func _stock_station() -> void:
	var s := station.along(pos)
	for c in station.cans:
		if not c.out and c.s - s < 620.0:
			c.out = true
			_add_pickup(station.spot(c.s, c.q), c.kind)

# ---- filling space ----

func _spawn(dt: float) -> void:
	if inside:
		_stock_station()
		if level == LAST:
			_star_due(dt)        # seen on the way out
		return
	while refill and rocks.size() < field_n - 60:      # the station used some up
		var lost := _add_rock(pos, _in_ball(9.0), _size())
		_recycle(lost)
	var p := hardness()
	# Rocks close to the way ahead: these make the flying.
	_path_in -= dt * speed / CRUISE
	if _path_in <= 0.0:
		_path_in = lerpf(0.42, 0.24, p) * (0.65 if level == 3 else 1.0)
		var big := _size()
		var at := _ahead(first_seen(big, speed), rng.randfn(0.0, 42.0), rng.randfn(0.0, 30.0))
		_add_rock(at, _in_ball(10.0), big)
	if brings(3):
		_swarm_in -= dt * speed
		if _swarm_in <= 0.0:
			_lay_swarm()
	_star_due(dt)
	if brings(5):
		_machine_in -= dt * speed
		if _machine_in <= 0.0:
			_lay_machine()
	if brings(4):
		_raid_in -= dt
		if _raid_in <= 0.0:
			_raid()
	if station and guarded() and not _posted and station.along(pos) > -1700.0:
		_posted = true
		_post_guards(station.spot(-Station.MOUTH - 430.0, Vector2.ZERO), -station.place.basis.z, 3, 150.0)
	_steel_in -= dt * speed
	if _steel_in <= 0.0:
		_lay_steel()
	# Rocks thrown at the ship: these stop it from flying straight.
	_threat_in -= dt
	if _threat_in <= 0.0:
		_threat_in = lerpf(1.35, 0.5, p) / (1.0 + maxf(0.0, jumps - 7) * 0.12) * ([1.0, 1.0, 0.7, 1.15][mini(level, 4) - 1] as float) * rng.randf_range(0.8, 1.2)
		var pace := rng.randf_range(50.0, 110.0)
		var big := rng.randf_range(3.5, 8.0)
		var far := first_seen(big, speed + pace * 0.5)
		var at := _ahead(far, rng.randf_range(-230.0, 230.0), rng.randf_range(-120.0, 150.0))
		var soon := far / (speed + pace)
		var meet := pos + velocity() * soon + _in_ball(3.0)
		var r := _add_rock(at, (meet - at) / soon, big)
		r.threat = true
	# Rocks that cross the way ahead from the side, sometimes a whole shower.
	_cross_in -= dt
	if _cross_in <= 0.0:
		_cross_in = lerpf(3.4, 1.8, p) * rng.randf_range(0.7, 1.3)
		_cross(5 + rng.randi() % 4 if rng.randf() < 0.22 else 1)
	_fuel_in -= dt
	if _fuel_in <= 0.0:
		_fuel_in = 34.0 if level == 3 else 24.0 if level == 6 else minf(38.0, 14.0 + 2.5 * jumps) if level == ENDLESS else 16.0      # on Bronte it is in the swarms
		var a := rng.randf_range(0.0, TAU)
		var out := rng.randf_range(40.0, 130.0)
		_add_pickup(_ahead(640.0, cos(a) * out, sin(a) * out * 0.6), FUEL)
	_repair_in -= dt
	if _repair_in <= 0.0:
		_repair_in = 24.0 if level == 3 else minf(40.0, 14.0 + 2.5 * jumps)
		if hull < 80.0:
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			_add_pickup(_ahead(640.0, side * rng.randf_range(40.0, 120.0), rng.randf_range(-40.0, 40.0)), REPAIR)

func _star_due(dt: float) -> void:
	if brings(6):
		_star_in -= dt * speed
		if _star_in <= 0.0:
			_add_star()

## A thick swarm on the way to the planet: go round it, or through it for the
## fuel in the middle, or shoot the fuel and blow the swarm up.
func _lay_swarm() -> void:
	var way := (planet_pos - pos).normalized()
	if way.dot(forward()) < 0.4:
		_swarm_in = 60.0
		return
	_swarm_in = lerpf(1400.0, 900.0, hardness()) * rng.randf_range(0.85, 1.15)
	var wide := 90.0
	var far := first_seen(15.0, speed) + wide
	if gap() < far:
		return
	swarms += 1
	var at := pos + way * far + _in_ball(35.0)
	var drift := _in_ball(6.0)
	for i in 58:
		var big := rng.randf_range(11.0, 15.0) if i < 5 else rng.randf_range(2.8, 7.0)
		var off := _in_ball(wide)
		if off.length() < 24.0:
			off = off.normalized() * 24.0       # room for the can
		_add_rock(at + off, drift + _in_ball(3.0), big)
	_add_pickup(at, FUEL)
	if guarded():
		_post_guards(at, way, 2 + mini(swarms - 1, 1), POST_R)

# ---- dead stars ----

## A dead star beside the way, near enough that flying straight on ends in it.
## Rocks circle it, and often fuel waits close by.
func _add_star() -> void:
	var way := (planet_pos - pos).normalized()
	if way.dot(forward()) < 0.4:
		_star_in = 60.0
		return
	_star_in = lerpf(2000.0, 1400.0, hardness()) * rng.randf_range(0.85, 1.15)
	var far := first_seen(27.0, speed)
	if gap() < far + 300.0:
		return
	var s := Star.new()
	s.r = rng.randf_range(25.0, 33.0)
	var a := rng.randf_range(0.0, TAU)
	var right := way.cross(Vector3.UP).normalized()
	var up := right.cross(way)
	var side := right * cos(a) + up * sin(a)
	s.pos = pos + way * far + side * rng.randf_range(20.0, 85.0)
	s.axis = (up + right * rng.randf_range(-0.7, 0.7) + way * rng.randf_range(0.15, 0.6) * (1.0 if rng.randf() < 0.5 else -1.0)).normalized()
	stars.append(s)
	var u := s.axis.cross(way).normalized()
	var v := s.axis.cross(u)
	if guarded():
		_ring_star(s, way, right, up)
	for i in 0 if guarded() else 20:
		var b := rng.randf_range(0.0, TAU)
		var out := rng.randf_range(165.0, 270.0)
		var off := (u * cos(b) + v * sin(b)) * out + s.axis * rng.randfn(0.0, 7.0)
		var k := _add_rock(s.pos + off, Vector3.ZERO, rng.randf_range(2.5, 8.0))
		k.threat = true          # gone when left behind
		k.hub = s.pos
		k.wheel = s.axis * 95.0 / out
	if rng.randf() < 0.6:
		_add_pickup(s.pos - side * 165.0, FUEL)

## Steel turns round the star: a hoop with gaps, and three arms inside. Between
## the arms there is always room to swing past.
func _ring_star(s: Star, way: Vector3, right: Vector3, up: Vector3) -> void:
	var wheel := way * rng.randf_range(0.26, 0.36) * (1.0 if rng.randf() < 0.5 else -1.0)
	var start := rng.randf_range(0.0, TAU)
	for i in 36:
		if i % 12 < 8:
			var a := start + i * TAU / 36.0
			_add_part(s.pos, (right * cos(a) + up * sin(a)) * 250.0, 14.0, wheel)
	for arm in 3:
		var a := start + (arm * 12 + 3.5) * TAU / 36.0
		for k in 4:
			_add_part(s.pos, (right * cos(a) + up * sin(a)) * (136.0 + k * 29.0), 11.5, wheel)

## A shot's way near dead stars: it curves, keeps its speed, and is gone (zero)
## once it is inside. Much stronger than in life, or nobody would see it.
func _bent(at: Vector3, vel: Vector3, dt: float) -> Vector3:
	for s in stars:
		var d := s.pos - at
		var far := d.length()
		if far < s.r:
			return Vector3.ZERO
		if far < 480.0:
			var pace := vel.length()
			vel = (vel + d / far * pace * pace * SHOT_BEND / (far * far) * dt).normalized() * pace
	return vel

## Everything falls towards a star. Whoever passes close and gets away again is
## thrown on: fast for some seconds, for no fuel.
func _pull(dt: float) -> void:
	var want := Vector3.ZERO
	near_star = 0.0
	var drag := Vector2.ZERO
	for i in range(stars.size() - 1, -1, -1):
		var s := stars[i]
		s.age += dt
		var d := s.pos - pos
		var far := d.length()
		if far < s.r + SHIP_R:
			hull = 0.0
			crashed = STAR_CRASH
			_lose("PULLED INTO A DEAD STAR")
			return
		if far > 500.0 and d.dot(forward()) < 0.0:
			stars.remove_at(i)
			continue
		if far < PULL_FAR:
			want += d / far * minf(PULL / (far * far), 420.0) * smoothstep(PULL_FAR, PULL_FAR * 0.6, far)
			near_star = maxf(near_star, clampf(1.0 - (far - 70.0) / 280.0, 0.0, 1.0))
			# It drags the nose round too; steering is stronger, but only just.
			var l := basis().inverse() * d / far
			drag += Vector2(l.x, l.y).limit_length(1.0) * minf(1.05, 9000.0 / (far * far))
		s.least = minf(s.least, far)
		if not s.used and s.least < SWING_R and far > s.least + 25.0 and d.dot(forward()) < 0.0:
			s.used = true
			var close := clampf((SWING_R - s.least) / (SWING_R - 95.0), 0.0, 1.0)
			surge = 2.2 + 1.8 * close
			swings += 1
			chain += 1.0 + 2.0 * close
			var worth := int(200.0 + 500.0 * close) * multiplier()
			score += worth
			events.append({t = "swing", pos = pos, points = worth, close = close})
		for k in rocks:
			if k.kind == STEEL or k.wheel != Vector3.ZERO:
				continue
			var e := s.pos - k.pos
			var out := e.length_squared()
			if out < s.r * s.r:
				k.dead = true
			elif out < 90000.0:
				k.vel += e / sqrt(out) * minf(900000.0 / out, 260.0) * dt
		rocks = rocks.filter(func(k: Rock) -> bool: return not k.dead)
	_fall = _fall.lerp(want, 1.0 - exp(-dt * 6.0))
	yaw = wrapf(yaw - drag.x * dt, -PI, PI)
	pitch = clampf(pitch + drag.y * dt, -MAX_PITCH, MAX_PITCH)

# ---- raiders ----

## One to three raiders fly past. Their line is set here, once: beside where the
## ship will be, from ahead, across the way or from behind. They never follow.
func _raid() -> void:
	_raid_in = lerpf(4.6, 2.5, hardness()) * rng.randf_range(0.85, 1.15)
	raids += 1
	var kind := (raids - 1) % 3 if raids <= 3 else rng.randi() % 3
	var b := basis()
	var a := rng.randf_range(0.0, TAU)
	var side := b.x * cos(a) + b.y * sin(a)
	var soon := 4.4
	var vel := forward() * -95.0
	var meet := pos + velocity() * soon + side * rng.randf_range(34.0, 58.0)
	if kind == 1:
		# Crosses well ahead of the ship, so that it can be led and shot.
		vel = side * 150.0 + forward() * 60.0
		meet = pos + velocity() * soon + forward() * 170.0 + _in_ball(30.0)
	elif kind == 2:
		side = b.x * signf(cos(a)) + b.y * 0.45
		soon = 3.6
		vel = velocity() + forward() * 130.0
		meet = pos + velocity() * soon + side * rng.randf_range(34.0, 46.0)
	var bend := side.cross(vel.normalized()) * rng.randf_range(-9.0, 9.0)
	var count := 1 if raids <= 3 else 1 + rng.randi() % (2 if hardness() < 0.45 else 3)
	var beside := vel.normalized().cross(side).normalized()
	for i in count:
		var r := Raider.new()
		_next_id += 1
		r.id = _next_id
		r.bend = bend
		r.vel = vel - bend * soon
		r.pos = meet - vel * soon + bend * soon * soon * 0.5 + beside * (i - (count - 1) * 0.5) * 34.0 - vel.normalized() * absf(i - (count - 1) * 0.5) * 22.0
		r.from_behind = kind == 2
		r.wait = 0.5 + i * 0.35
		raiders.append(r)

## Guards circle what they guard, and shoot at a ship that comes near. They
## stay there: whoever is past them is rid of them.
func _post_guards(at: Vector3, way: Vector3, count: int, out: float) -> void:
	var side := way.cross(Vector3.UP).normalized()
	var start := rng.randf_range(0.0, TAU)
	var wheel := way * 0.62 * (1.0 if rng.randf() < 0.5 else -1.0)
	for i in count:
		var r := Raider.new()
		_next_id += 1
		r.id = _next_id
		r.hub = at
		r.wheel = wheel
		r.pos = at + side.rotated(way, start + i * TAU / count) * out
		r.vel = wheel.cross(r.pos - at)
		r.wait = 0.3 + i * 0.7
		raiders.append(r)

func _move_raiders(dt: float) -> void:
	for i in range(raiders.size() - 1, -1, -1):
		var r := raiders[i]
		r.age += dt
		r.flash = maxf(0.0, r.flash - dt * 7.0)
		if r.wheel != Vector3.ZERO:
			r.pos = r.hub + (r.pos - r.hub).rotated(r.wheel.normalized(), r.wheel.length() * dt)
			r.vel = r.wheel.cross(r.pos - r.hub)
		else:
			r.vel += r.bend * dt
			r.pos += r.vel * dt
		var d := r.pos - pos
		var far := d.length()
		var rel := r.vel - velocity()
		if d.dot(rel) > 0.0 and not r.passed and r.age > 0.5:
			r.passed = true
			if far < 220.0:
				events.append({t = "flyby", pos = r.pos, side = basis().x.dot(d.normalized())})
		if r.age > 3.0 and far > (1700.0 if r.wheel != Vector3.ZERO else 1300.0) or r.passed and d.dot(forward()) < 0.0 and far > 260.0:
			raiders.remove_at(i)
			continue
		if far < RAIDER_R + SHIP_R and safe <= 0.0 and calm <= 0.0:
			_down(r, false)
			_hurt(40.0, d.normalized(), false, "HIT A RAIDER")
			if over():
				return
			continue
		if _raider_hits_rock(r):
			continue
		_raider_shoots(r, d, far, dt)
	for i in range(slugs.size() - 1, -1, -1):
		var k := slugs[i]
		k.life -= dt
		var from := k.pos - pos
		k.vel = _bent(k.pos, k.vel, dt)
		if k.vel == Vector3.ZERO:
			slugs.remove_at(i)
			continue
		k.pos += k.vel * dt
		if k.life <= 0.0 or inside or _slug_hits_rock(k):
			slugs.remove_at(i)
			continue
		# Both move: where were they closest during this step?
		var move := (k.vel - velocity()) * dt
		var at := clampf(-from.dot(move) / maxf(move.length_squared(), 0.001), 0.0, 1.0)
		if (from + move * at).length() < SHIP_R + 1.6 and safe <= 0.0 and calm <= 0.0:
			slugs.remove_at(i)
			_hurt(16.0, -k.vel.normalized(), true, "SHOT DOWN")
			if over():
				return

## Only from in front, where the player can see it coming, and not from so
## close that there is no time to swerve.
func _raider_shoots(r: Raider, d: Vector3, far: float, dt: float) -> void:
	var sees := not inside and d.normalized().dot(forward()) > 0.55 and far > 190.0 and far < 780.0
	if r.left > 0:
		r.wait -= dt
		if r.wait <= 0.0:
			r.left -= 1
			r.wait = 0.13 if r.left > 0 else (2.3 if r.wheel != Vector3.ZERO else 1.5)
			_fire_at_ship(r)
		return
	if not sees:
		r.charge = maxf(0.0, r.charge - dt * 3.0)
		return
	r.wait -= dt
	if r.wait <= 0.0:
		r.charge += dt / CHARGE
		if r.charge >= 1.0:
			r.charge = 0.0
			r.left = 4
			r.wait = 0.0

## Aims at where the ship will be if it flies straight on.
func _fire_at_ship(r: Raider) -> void:
	var nose := r.pos + r.vel.normalized() * 15.0
	var t := nose.distance_to(pos) / SLUG_SPEED
	for i in 4:
		t = (pos + velocity() * t).distance_to(nose) / SLUG_SPEED
	var k := Slug.new()
	k.pos = nose
	k.vel = (pos + velocity() * t + _in_ball(3.5) - nose).normalized() * SLUG_SPEED
	slugs.append(k)
	events.append({t = "enemy_shot", pos = nose})

func _slug_hits_rock(k: Slug) -> bool:
	for r in rocks:
		if r.pos.distance_squared_to(k.pos) < (r.r + 2.0) * (r.r + 2.0):
			events.append({t = "spark" if r.kind == STEEL else "chip", pos = k.pos, r = r.r})
			return true
	return false

## Small rocks burst on a raider; big ones and steel end it.
func _raider_hits_rock(r: Raider) -> bool:
	for i in range(rocks.size() - 1, -1, -1):
		var k := rocks[i]
		var room := k.r + RAIDER_R * 0.6
		if k.pos.distance_squared_to(r.pos) > room * room:
			continue
		if k.kind == STEEL or k.r > 9.0 and r.wheel == Vector3.ZERO:
			_down(r, false)
			return true
		events.append({t = "boom", pos = k.pos, r = k.r, vel = k.vel, kind = k.kind, points = 0})
		rocks.remove_at(i)
	return false

## True if a raider stops the shot before a rock does.
func _bolt_hits_raider(from: Vector3, move: Vector3, before: float) -> bool:
	for r in raiders:
		var d := r.pos - from
		var k := clampf(d.dot(move) / move.length_squared(), 0.0, 1.0)
		if k < before and (d - move * k).length() < RAIDER_R + 1.0:
			r.hp -= 1
			r.flash = 1.0
			if r.hp > 0:
				events.append({t = "chip", pos = from + move * k, r = RAIDER_R})
			else:
				_down(r, true)
			return true
	return false

func _down(r: Raider, mine: bool) -> void:
	var worth := 0
	if mine:
		kills += 1
		raiders_down += 1
		chain += 2.0
		worth = 250 * multiplier()
		score += worth
		if rng.randf() < 0.5:
			_add_pickup(r.pos, REPAIR if hull < 80.0 else FUEL)
	events.append({t = "raider_down", pos = r.pos, vel = r.vel, points = worth})
	raiders.erase(r)

## Steel in the way: shots do nothing to it, so whoever only flies straight and
## shoots doesn't arrive.
func _lay_steel() -> void:
	var goal := planet_pos
	if station and station.along(pos) < -Station.MOUTH:
		goal = station.spot(-Station.MOUTH, Vector2.ZERO)
	var way := (goal - pos).normalized()
	if way.dot(forward()) < 0.4:
		_steel_in = 60.0         # not on the way at all: wait
		return
	_steel_in = lerpf(1100.0, 620.0, hardness()) * ([1.0, 0.8, 1.05, 0.85, 1.3, 1.2, 1.5, 1.15][mini(level, 8) - 1] as float) * rng.randf_range(0.8, 1.2)
	var right := way.cross(Vector3.UP).normalized()
	var up := right.cross(way)
	var k := rng.randf()
	steels += 1
	if steels <= 2 or k < 0.48:
		# One, dead ahead.
		var r := rng.randf_range(14.0, 18.0)
		_add_steel(way, first_seen(r, speed), goal, right * rng.randf_range(-0.4, 0.4) * r + up * rng.randf_range(-0.4, 0.4) * r, r)
	elif k < 0.70:
		# One that rolls in from the side and is in the way just in time.
		var r := rng.randf_range(12.0, 18.0)
		var far := first_seen(r, speed)
		var a := rng.randf_range(0.0, TAU)
		var from := right * cos(a) + up * sin(a)
		var pace := rng.randf_range(16.0, 30.0)
		_add_steel(way, far, goal, from * pace * far / maxf(speed, CRUISE), r, -from * pace)
	else:
		# A wall with one hole in it, never in the middle.
		var r := 13.0
		var far := first_seen(r * 1.6, speed)
		var hole := Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 1))
		if hole == Vector2i.ZERO:
			hole.x = -1 if rng.randf() < 0.5 else 1
		# Many turn like a wheel, and the hole with them.
		var wheel := way * rng.randf_range(0.28, 0.5) * (1.0 if rng.randf() < 0.5 else -1.0) if rng.randf() < 0.65 else Vector3.ZERO
		for x in range(-2, 3):
			for y in range(-1, 2):
				if Vector2i(x, y) != hole and not (absi(x) == 2 and y != 0):
					_add_steel(way, far, goal, right * x * 43.0 + up * y * 43.0, r, Vector3.ZERO, wheel)
		# Often with a can in front: shoot it, and the wall flies apart.
		if rocks[-1].kind == STEEL and rng.randf() < 0.6:
			_add_pickup(pos + way * (far - 30.0) + (right * (1.0 if rng.randf() < 0.5 else -1.0) + up * (1.0 if rng.randf() < 0.5 else -1.0)) * 21.5, FUEL)

## A machine of steel balls turns across the way: 0 long arms, 1 a wheel inside
## a wheel, 2 two bars that cut across each other like scissors. There is always
## room between the arms, but it moves.
func _lay_machine() -> void:
	var way := (planet_pos - pos).normalized()
	if way.dot(forward()) < 0.4:
		_machine_in = 60.0
		return
	_machine_in = lerpf(1500.0, 950.0, hardness()) * rng.randf_range(0.85, 1.15)
	var far := first_seen(20.0, speed)
	if gap() < far + 400.0:
		return
	machines += 1
	var kind := (machines - 1) % 3 if machines <= 3 else rng.randi() % 3
	var right := way.cross(Vector3.UP).normalized()
	var up := right.cross(way)
	var hub := right * rng.randf_range(-30.0, 30.0) + up * rng.randf_range(-20.0, 20.0)
	_build_machine(way, far, hub, right, up, kind)
	# Later they come in pairs, one close behind the other.
	if hardness() > 0.4 and rng.randf() < 0.45:
		_build_machine(way, far + 260.0, right * rng.randf_range(-60.0, 60.0) + up * rng.randf_range(-40.0, 40.0), right, up, (kind + 1 + rng.randi() % 2) % 3)
	if rng.randf() < 0.55:
		var a := rng.randf_range(0.0, TAU)
		_add_pickup(pos + way * (far - 45.0) + hub + (right * cos(a) + up * sin(a)) * 40.0, FUEL)

func _build_machine(way: Vector3, far: float, hub: Vector3, right: Vector3, up: Vector3, kind: int) -> void:
	var hand := 1.0 if rng.randf() < 0.5 else -1.0
	var start := rng.randf_range(0.0, TAU)
	# One ball at an angle and a distance from the hub.
	var ball := func(a: float, out: float, r: float, wheel: float, deep: float) -> void:
		_add_part(pos + way * (far + deep) + hub, (right * cos(a) + up * sin(a)) * out, r, way * wheel * hand)
	match kind:
		0:
			var arms := 3 + rng.randi() % 2
			var pace := rng.randf_range(0.42, 0.60)
			ball.call(0.0, 0.0, 22.0, pace, 0.0)
			for i in arms:
				for k in 8:
					ball.call(start + i * TAU / arms, 32.0 + k * 20.5, 14.0 if k == 7 else 10.5, pace, 0.0)
		1:
			# Each wheel has gaps; the two turn against each other.
			ball.call(0.0, 0.0, 16.0, 0.5, 0.0)
			for i in 30:
				if i % 10 < 7:
					ball.call(start + i * TAU / 30.0, 104.0, 10.8, 0.38, 0.0)
			for i in 14:
				if i % 7 < 5:
					ball.call(start + i * TAU / 14.0, 52.0, 11.5, -0.75, 0.0)
		2:
			for bar in 2:
				ball.call(0.0, 0.0, 17.0, 0.5, bar * 60.0)
				for i in 2:
					for k in 8:
						ball.call(start + bar * 1.3 + i * PI, 27.0 + k * 20.5, 14.0 if k == 7 else 10.5, 0.55 * (1.0 if bar == 0 else -1.0), bar * 60.0)

## The balls of a machine turn as one with it.
func _add_part(hub: Vector3, off: Vector3, r: float, wheel: Vector3) -> void:
	var k := _add_rock(hub + off, wheel.cross(off), r)
	k.kind = STEEL
	k.hub = hub
	k.wheel = wheel
	k.axis = wheel.normalized()
	k.spin = wheel.length()

func _turn(r: Rock, dt: float) -> void:
	r.pos = r.hub + (r.pos - r.hub).rotated(r.wheel.normalized(), r.wheel.length() * dt)
	r.vel = r.wheel.cross(r.pos - r.hub)      # so that hits and warnings know

func _add_steel(way: Vector3, far: float, goal: Vector3, off: Vector3, r: float, vel := Vector3.ZERO, wheel := Vector3.ZERO) -> void:
	var at := pos + way * far + off
	if goal.distance_to(pos) < far + (0.0 if goal == planet_pos else 250.0) + r or goal == planet_pos and gap() < far:
		return
	if station:
		var s := station.along(at)
		if s > -Station.MOUTH - 250.0 and s < Station.LONG + 150.0 and station.off(at).length() < 420.0:
			return
	var k := _add_rock(at, vel, r)
	k.kind = STEEL
	k.hub = pos + way * far
	k.wheel = wheel
	k.vel += wheel.cross(off)
	# Some tumble fast, the others only just turn.
	var a := rng.randf_range(0.0, TAU)
	k.axis = Vector3(cos(a), rng.randf_range(-0.4, 0.4), sin(a)).normalized()
	k.spin = (rng.randf_range(1.6, 3.6) if rng.randf() < 0.6 else 0.35) * (1.0 if rng.randf() < 0.5 else -1.0)

func _cross(count: int) -> void:
	var b := basis()
	var a := rng.randf_range(-0.5, 0.5) + (PI if rng.randf() < 0.5 else 0.0)
	var from := b.x * cos(a) + b.y * sin(a)
	var pace := rng.randf_range(75.0, 135.0)
	var soon := rng.randf_range(3.6, 4.4)
	# Where the ship will be. A lone rock often really is on course for it.
	var meet := pos + velocity() * soon
	for i in count:
		var miss := _in_ball(3.0) if count == 1 and rng.randf() < 0.45 else _in_ball(20.0 if count == 1 else 60.0)
		var at := meet + from * pace * soon + miss + (from * i * 14.0 if count > 1 else Vector3.ZERO)
		var r := _add_rock(at, -from * pace, rng.randf_range(3.0, 9.0) if count == 1 else rng.randf_range(2.4, 5.0))
		r.threat = true
		r.tail = true

func _ahead(far: float, right: float, up: float) -> Vector3:
	var b := basis()
	return pos - b.z * far + b.x * right + b.y * up

## How far off a rock has to start: a speck, and with time left to dodge it.
static func first_seen(r: float, pace: float) -> float:
	return maxf(FIELD_R, maxf(r * SPECK, pace * WARNING))

func _add_rock(at: Vector3, vel: Vector3, r: float) -> Rock:
	var k := Rock.new()
	_next_id += 1
	k.id = _next_id
	k.pos = at
	k.vel = vel
	k.r = r
	k.reach = maxf(maxf(FIELD_R, r * SPECK), at.distance_to(pos)) * 1.05
	k.hp = 1 if r < 5.0 else (2 if r < 10.0 else 5)
	k.shape = rng.randi()
	k.axis = _in_ball(1.0).normalized()
	k.spin = rng.randf_range(0.2, 1.4) * 5.0 / r
	if r > 4.0 and r < 11.0 and rng.randf() < 0.07:
		k.kind = FUEL_ROCK
	rocks.append(k)
	return k

## Moves a rock that was left behind to the edge of the field, mostly ahead.
func _recycle(r: Rock) -> void:
	var dir := _in_ball(1.0).normalized()
	if dir.dot(forward()) < 0.0 and rng.randf() < 0.8:
		dir = -dir
	var far := first_seen(r.r, speed) if dir.dot(forward()) > 0.5 else maxf(FIELD_R, r.r * SPECK)
	r.pos = pos + dir * far
	r.reach = far * 1.05
	r.vel = _in_ball(9.0)
	r.age = 0.0
	r.closing = false

func _add_pickup(at: Vector3, kind: int) -> void:
	var p := Pickup.new()
	p.pos = at
	p.kind = kind
	pickups.append(p)

func _size() -> float:
	var k := rng.randf()
	return lerpf(2.2, 6.0, k) if rng.randf() < 0.7 else lerpf(6.0, 19.0, k * k)

func _in_ball(r: float) -> Vector3:
	var v := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
	return v * r * pow(rng.randf(), 1.0 / 3.0)
