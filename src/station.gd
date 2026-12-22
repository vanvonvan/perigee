class_name Station
extends RefCounted
## The shape of a space station: a winding tunnel with gates in it. Only
## geometry and gates; Sim decides what touching them does.
##
## Places are given as `s`, how far along the station (0 at the entrance), and
## `q`, how far off the middle of the tunnel there.

enum { BEAM, HALF, HOLE, DOOR }

const LONG := 2700.0
const INNER := 42.0
const OUTER := 64.0
const MOUTH := 110.0         # the funnel in front of the entrance
const MOUTH_R := 96.0
const RING_R := 215.0        # the big wheels round it
const RING_THICK := 17.0
const RINGS := [820.0, 1950.0]
const CORE_R := 9.0

class Gate:
	var s: float
	var kind: int
	var angle := 0.0         # which way it lies; a beam's normal, a half's blocked side
	var spin := 0.0
	var wide := 0.0          # beam: half its width; half: where it begins; hole: its radius
	var at := Vector2.ZERO   # hole: where its middle is
	var hp := 3
	var open := false        # a door whose core was shot
	var broken := false      # the ship crashed through
	var open_age := 0.0

class Hoop:
	var pos: Vector3
	var taken := false

class Can:
	var s: float
	var q: Vector2
	var kind: int            # Sim.FUEL or Sim.REPAIR
	var out := false

var place: Transform3D       # its -Z runs from the entrance to the exit
var gates: Array[Gate] = []
var hoops: Array[Hoop] = []
var cans: Array[Can] = []

func _init(at: Vector3, towards: Vector3) -> void:
	place = Transform3D(Basis.looking_at(towards), at)
	_gate(330, HALF, 0.0, -4.0)
	_gate(560, HALF, PI, -4.0)
	_gate(780, BEAM, PI * 0.5, 9.0)
	_gate(1000, DOOR)
	_gate(1220, HOLE, 0.0, 19.0, 0.0, Vector2(15, -9))
	_gate(1430, BEAM, 0.0, 7.5, 0.9)
	_gate(1640, HALF, PI * 0.5, -6.0)
	_gate(1840, DOOR)
	_gate(2040, BEAM, 1.0, 7.5, -1.3)
	_gate(2240, HOLE, 0.0, 17.0, 0.0, Vector2(-14, 10))
	_gate(2450, BEAM, 0.0, 8.0, 1.5)
	for i in 6:
		var h := Hoop.new()
		h.pos = place * Vector3(0, 0, 1150.0 - i * 180.0)
		hoops.append(h)
	for c: Array in [[450, Vector2(18, 0), 0], [1110, Vector2(0, 0), 1], [1740, Vector2(-10, -12), 0], [2340, Vector2(8, 8), 0]]:
		var k := Can.new()
		k.s = c[0]; k.q = c[1]; k.kind = c[2]
		cans.append(k)

func _gate(s: float, kind: int, angle := 0.0, wide := 0.0, spin := 0.0, at := Vector2.ZERO) -> void:
	var g := Gate.new()
	g.s = s; g.kind = kind; g.angle = angle; g.wide = wide; g.spin = spin; g.at = at
	gates.append(g)

## The middle of the tunnel, off the straight line, `s` along.
static func bend(s: float) -> Vector2:
	var ends := smoothstep(60.0, 420.0, s) * (1.0 - smoothstep(LONG - 420.0, LONG - 60.0, s))
	return Vector2(sin(s * TAU / 1350.0) * 46.0, sin(s * TAU / 940.0 + 0.6) * 28.0) * ends

static func slope(s: float) -> Vector2:
	return (bend(s + 2.0) - bend(s - 2.0)) / 4.0

static func inner(s: float) -> float:
	if s < 0.0:
		return lerpf(INNER, MOUTH_R, clampf(-s / MOUTH, 0.0, 1.0))
	return INNER

static func outer(s: float) -> float:
	if s < 0.0:
		return lerpf(OUTER, MOUTH_R + 9.0, clampf(-s / MOUTH, 0.0, 1.0))
	return OUTER

func along(p: Vector3) -> float:
	return -(place.affine_inverse() * p).z

func off(p: Vector3) -> Vector2:
	var l := place.affine_inverse() * p
	return Vector2(l.x, l.y) - bend(-l.z)

func spot(s: float, q: Vector2) -> Vector3:
	var b := bend(s) + q
	return place * Vector3(b.x, b.y, -s)

func gate_spot(g: Gate) -> Vector3:
	return spot(g.s, Vector2.ZERO)

## Space left between `q` and the solid part of a gate; below 0 is a crash.
static func room(g: Gate, q: Vector2, time: float) -> float:
	if g.open or g.broken:
		return 99.0
	var n := Vector2.from_angle(g.angle + g.spin * time)
	match g.kind:
		BEAM:
			return absf(q.dot(n)) - g.wide
		HALF:
			return g.wide - q.dot(n)
		HOLE:
			return g.wide - q.distance_to(g.at)
	return -5.0

## Is this place inside the tunnel, funnel included?
func holds(p: Vector3) -> bool:
	var s := along(p)
	return s > -MOUTH and s < LONG and off(p).length() < inner(s) + 2.0
