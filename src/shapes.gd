class_name Shapes
extends RefCounted
## Builds every model in the game from code. UV.x of each corner is its
## distance to the nearest edge, which the edge shader turns into light; UV.y is
## how bright that light is.

var st := SurfaceTool.new()
var paint := Color.WHITE    # what the next faces are made of (ship.gdshader)
var shine := 1.0             # how brightly the edges of the next faces glow

func _init() -> void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

func done() -> ArrayMesh:
	return st.commit()

## A flat face; `out` is any direction roughly away from the model's inside.
func face(p: PackedVector3Array, out: Vector3) -> void:
	var mid := Vector3.ZERO
	for v in p:
		mid += v
	mid /= p.size()
	var normal := Vector3.ZERO
	for i in p.size():
		normal += (p[i] - mid).cross(p[(i + 1) % p.size()] - mid)
	if normal.length_squared() < 1e-12:
		return
	normal = normal.normalized()
	var flip := normal.dot(out) < 0.0
	if flip:
		normal = -normal
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var side := b - a
		if side.length_squared() < 1e-10:
			continue
		var h := (mid - a).cross(side.normalized()).length()
		_corner(mid, normal, h)
		# Godot's front faces run clockwise.
		_corner(a if flip else b, normal, 0.0)
		_corner(b if flip else a, normal, 0.0)

func _corner(v: Vector3, normal: Vector3, edge: float) -> void:
	st.set_normal(normal)
	st.set_uv(Vector2(edge, shine))
	st.set_color(paint)
	st.add_vertex(v)

## Joins rings of points (all the same length) into a closed solid.
func loft(rings: Array) -> void:
	var mids: Array[Vector3] = []
	for r: PackedVector3Array in rings:
		var m := Vector3.ZERO
		for v in r:
			m += v
		mids.append(m / r.size())
	for i in rings.size() - 1:
		var a: PackedVector3Array = rings[i]
		var b: PackedVector3Array = rings[i + 1]
		var mid := (mids[i] + mids[i + 1]) * 0.5
		for k in a.size():
			var j := (k + 1) % a.size()
			var q := PackedVector3Array([a[k], a[j], b[j], b[k]])
			face(q, (q[0] + q[1] + q[2] + q[3]) * 0.25 - mid)
	face(rings[0], mids[0] - mids[1])
	face(rings[-1], mids[-1] - mids[-2])

## Like loft, but rounded: its facets don't show.
func skin(rings: Array) -> void:
	var n: int = rings[0].size()
	var mids: Array[Vector3] = []
	for r: PackedVector3Array in rings:
		var m := Vector3.ZERO
		for v in r:
			m += v
		mids.append(m / n)
	var flat: Array = []
	for i in rings.size() - 1:
		var row := PackedVector3Array()
		for k in n:
			var j := (k + 1) % n
			var u := ((rings[i + 1][k] - rings[i][j]) as Vector3).cross(rings[i + 1][j] - rings[i][k]).normalized()
			var c: Vector3 = (rings[i][k] + rings[i][j] + rings[i + 1][k] + rings[i + 1][j]) * 0.25
			row.append(-u if u.dot(c - (mids[i] + mids[i + 1]) * 0.5) < 0.0 else u)
		flat.append(row)
	var around := func(i: int, k: int) -> Vector3:
		var t := Vector3.ZERO
		for a: int in [maxi(0, i - 1), mini(flat.size() - 1, i)]:
			t += flat[a][k] + flat[a][(k + n - 1) % n]
		return t.normalized()
	for i in rings.size() - 1:
		for k in n:
			var j := (k + 1) % n
			var c := [[i, k], [i, j], [i + 1, j], [i, k], [i + 1, j], [i + 1, k]]
			var p: Array[Vector3] = []
			for v: Array in c:
				p.append(rings[v[0]][v[1]])
			# Godot's front faces run clockwise.
			var wrong := (p[1] - p[0]).cross(p[2] - p[0]).dot(flat[i][k]) > 0.0
			for q: int in ([0, 2, 1, 3, 5, 4] if wrong else [0, 1, 2, 3, 4, 5]):
				_corner(p[q], around.call(c[q][0], c[q][1]), 1.0)
	face(rings[0], mids[0] - mids[1])
	face(rings[-1], mids[-1] - mids[-2])

## A rock about 1 across the middle: a ball cut flat by random planes.
static func rock(seed_value: int, cuts := 17) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var ns: Array[Vector3] = []
	var ds: Array[float] = []
	var stretch := Vector3(rng.randf_range(0.85, 1.2), rng.randf_range(0.7, 1.0), rng.randf_range(0.85, 1.2))
	for i in cuts:
		# Spread evenly round the ball, then shaken.
		var y := 1.0 - 2.0 * (i + 0.5) / cuts
		var a := i * 2.399963
		var s := sqrt(1.0 - y * y)
		var n := Vector3(cos(a) * s, y, sin(a) * s) + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.2
		ns.append(n.normalized())
		ds.append(rng.randf_range(0.72, 0.96))
	var sh := Shapes.new()
	for i in cuts:
		var u := ns[i].cross(Vector3.UP if absf(ns[i].y) < 0.9 else Vector3.RIGHT).normalized()
		var v := ns[i].cross(u)
		var c := ns[i] * ds[i]
		var poly := PackedVector3Array([c + (u + v) * 4.0, c + (v - u) * 4.0, c - (u + v) * 4.0, c + (u - v) * 4.0])
		for j in cuts:
			if j != i and poly.size() > 2:
				poly = _cut(poly, ns[j], ds[j])
		if poly.size() > 2:
			for k in poly.size():
				poly[k] *= stretch
			sh.face(poly, ns[i])
	return sh.done()

static func _cut(poly: PackedVector3Array, n: Vector3, d: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var da := a.dot(n) - d
		var db := b.dot(n) - d
		if da <= 0.0:
			out.append(a)
		if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
			out.append(a.lerp(b, da / (da - db)))
	return out

static func _oval(z: float, w: float, h: float, x := 0.0, y := 0.0, sides := 8) -> PackedVector3Array:
	var p := PackedVector3Array()
	for i in sides:
		var a := TAU * (i + 0.5) / sides
		p.append(Vector3(x + cos(a) * w, y + sin(a) * h, z))
	return p

static func _blade(x: float, y: float, z0: float, z1: float, thick: float) -> PackedVector3Array:
	var m := lerpf(z0, z1, 0.4)
	return PackedVector3Array([Vector3(x, y, z0), Vector3(x, y + thick, m), Vector3(x, y, z1), Vector3(x, y - thick, m)])

## A box with its corners cut off.
static func _box(z: float, w: float, h: float, x := 0.0, y := 0.0) -> PackedVector3Array:
	var p := PackedVector3Array()
	for c: Vector2 in [Vector2(1, 0.45), Vector2(0.55, 1), Vector2(-0.55, 1), Vector2(-1, 0.45), Vector2(-1, -0.45), Vector2(-0.55, -1), Vector2(0.55, -1), Vector2(1, -0.45)]:
		p.append(Vector3(x + c.x * w, y + c.y * h, z))
	return p

const HULL := Color(1.0, 0, 0, 1)
const DARK := Color(0.0, 0, 0, 1)
const METAL := Color(0.22, 0, 0, 0.0)
const LAMP := Color(0.0, 1, 0, 0)
const GLOW := Color(1.0, 0, 1, 0)

## The player's ship: a long dart with short wings, a gun on each tip and one
## big engine in its tail. It points along -Z. It comes in four parts, which fly
## apart when it is lost: 0 body, 1 engine, 2 left wing, 3 right wing.
static func ship(part: int) -> ArrayMesh:
	var s := Shapes.new()
	match part:
		0:
			s._ship_body()
		1:
			s._ship_engine()
		2:
			s._ship_wing(-1.0)
		3:
			s._ship_wing(1.0)
	return s.done()

func _ship_body() -> void:
	shine = 0.0
	paint = HULL
	# A short, rounded nose.
	skin([_oval(-3.80, 0.10, 0.07, 0, -0.10, 20), _oval(-3.75, 0.25, 0.18, 0, -0.10, 20), _oval(-3.60, 0.39, 0.28, 0, -0.095, 20), _oval(-3.30, 0.51, 0.36, 0, -0.085, 20), _oval(-2.8, 0.61, 0.42, 0, -0.06, 20), _oval(-2.0, 0.71, 0.48, 0, -0.03, 20), _oval(-0.3, 0.80, 0.56, 0, 0, 20), _oval(1.2, 0.85, 0.64, 0, 0, 20), _oval(2.2, 0.80, 0.70, 0, 0, 20)])
	# A spine from the cockpit to the engine.
	paint = DARK
	shine = 0.35
	loft([_box(-0.4, 0.10, 0.06, 0, 0.50), _box(0.2, 0.24, 0.17, 0, 0.60), _box(1.7, 0.26, 0.17, 0, 0.68), _box(2.35, 0.18, 0.10, 0, 0.70)])
	paint = LAMP
	shine = 0.0
	loft([_box(0.5, 0.035, 0.02, 0, 0.79), _box(1.6, 0.035, 0.02, 0, 0.86)])
	# Belly.
	paint = DARK
	skin([_oval(-2.4, 0.16, 0.08, 0, -0.42, 12), _oval(-1.3, 0.42, 0.20, 0, -0.52, 12), _oval(1.2, 0.46, 0.22, 0, -0.62, 12), _oval(2.2, 0.22, 0.10, 0, -0.60, 12)])
	for side: float in [-1.0, 1.0]:
		# Air intakes, black inside.
		paint = HULL
		shine = 0.4
		loft([_box(-1.45, 0.24, 0.30, side * 0.93, 0.02), _box(-1.1, 0.29, 0.34, side * 0.94, 0.02), _box(0.9, 0.27, 0.31, side * 0.90, 0.02), _box(2.15, 0.12, 0.20, side * 0.80, 0.02)])
		paint = Color(0.0, 0, 0, 0)
		shine = 0.0
		loft([_box(-1.47, 0.17, 0.22, side * 0.93, 0.02), _box(-1.40, 0.17, 0.22, side * 0.93, 0.02)])
		# Cooling vents beside the spine: they glow with the engine.
		for i in 4:
			var z := 0.75 + i * 0.30
			paint = DARK
			loft([_box(z - 0.02, 0.17, 0.035, side * 0.45, 0.585 + i * 0.012), _box(z + 0.20, 0.17, 0.035, side * 0.45, 0.60 + i * 0.012)])
			paint = Color(0.0, 0, 0.55, 0)
			loft([_box(z + 0.05, 0.13, 0.035, side * 0.45, 0.60 + i * 0.012), _box(z + 0.13, 0.13, 0.035, side * 0.45, 0.605 + i * 0.012)])
		# Tail fins, leaning out.
		paint = HULL
		shine = 0.55
		var fin: Array = []
		for k: Array in [[0.42, 0.52, 0.5, 2.35, 0.06], [0.74, 1.05, 1.35, 2.62, 0.045], [0.98, 1.45, 2.0, 2.85, 0.03]]:
			var m: float = lerpf(k[2], k[3], 0.4)
			fin.append(PackedVector3Array([Vector3(side * k[0], k[1], k[2]), Vector3(side * k[0] + k[4], k[1], m), Vector3(side * k[0], k[1], k[3]), Vector3(side * k[0] - k[4], k[1], m)]))
		loft(fin)
		paint = LAMP
		shine = 0.0
		var tip := Vector3(side * 0.98, 1.45, 0)
		loft([PackedVector3Array([tip + Vector3(-0.035, 0, 2.0), tip + Vector3(0.035, 0, 2.0), tip + Vector3(0.035, 0, 2.86), tip + Vector3(-0.035, 0, 2.86)]), PackedVector3Array([tip + Vector3(-0.02, 0.05, 2.06), tip + Vector3(0.02, 0.05, 2.06), tip + Vector3(0.02, 0.05, 2.88), tip + Vector3(-0.02, 0.05, 2.88)])])

func _ship_engine() -> void:
	shine = 0.0
	paint = METAL
	skin([_oval(2.1, 0.78, 0.70, 0, 0, 24), _oval(2.25, 0.88, 0.82, 0, 0, 24), _oval(2.65, 0.88, 0.82, 0, 0, 24), _oval(2.72, 0.80, 0.75, 0, 0, 24)])
	paint = LAMP
	skin([_oval(2.42, 0.89, 0.83, 0, 0, 24), _oval(2.48, 0.89, 0.83, 0, 0, 24)])
	# The nozzle: overlapping plates, and a glowing throat inside.
	var n := 14
	for i in n:
		var a := TAU * i / n
		var u := Vector3(cos(a), sin(a) * 0.94, 0)
		var v := Vector3(-sin(a), cos(a) * 0.94, 0)
		paint = METAL if i % 2 else DARK
		shine = 0.30
		var rings: Array = []
		for k: Array in [[2.62, 0.82, 0.175], [3.05, 0.84, 0.180], [3.60, 0.66, 0.138]]:
			var c: Vector3 = u * k[1] + Vector3(0, 0, k[0])
			rings.append(PackedVector3Array([c + v * k[2], c + u * 0.045, c - v * k[2], c - u * 0.05]))
		loft(rings)
	shine = 0.0
	var hot := [Color(1, 0, 0.14, 0), Color(1, 0, 0.4, 0), Color(1, 0, 0.8, 0)]
	var throat := [[3.56, 0.62], [3.2, 0.66], [2.8, 0.52], [2.5, 0.40]]
	for k in 3:
		paint = hot[k]
		var a := _oval(throat[k][0], throat[k][1], throat[k][1] * 0.94, 0, 0, 24)
		var b := _oval(throat[k + 1][0], throat[k + 1][1], throat[k + 1][1] * 0.94, 0, 0, 24)
		for i in 24:
			var q := PackedVector3Array([a[i], a[(i + 1) % 24], b[(i + 1) % 24], b[i]])
			face(q, -Vector3(q[0].x, q[0].y, 0))
	paint = GLOW
	face(_oval(2.5, 0.42, 0.40, 0, 0, 24), Vector3.BACK)

func _ship_wing(side: float) -> void:
	paint = HULL
	shine = 0.6
	loft([_blade(side * 0.75, -0.06, -1.0, 2.05, 0.15), _blade(side * 1.45, -0.17, 0.15, 2.05, 0.10), _blade(side * 2.08, -0.29, 0.75, 2.2, 0.055)])
	# A flap of darker metal and a line of light along the back.
	paint = DARK
	shine = 0.35
	loft([_blade(side * 0.95, -0.09, 1.45, 2.18, 0.085), _blade(side * 1.95, -0.265, 1.60, 2.24, 0.055)])
	paint = LAMP
	shine = 0.0
	loft([_blade(side * 1.0, -0.10, 2.17, 2.23, 0.02), _blade(side * 1.9, -0.257, 2.23, 2.29, 0.02)])
	# The gun.
	paint = DARK
	skin([_oval(-0.2, 0.09, 0.09, side * 2.1, -0.30, 12), _oval(0.0, 0.15, 0.15, side * 2.1, -0.30, 12), _oval(2.0, 0.15, 0.15, side * 2.1, -0.30, 12), _oval(2.6, 0.06, 0.06, side * 2.1, -0.30, 12)])
	paint = METAL
	skin([_oval(-1.4, 0.045, 0.045, side * 2.1, -0.30, 10), _oval(-0.1, 0.055, 0.055, side * 2.1, -0.30, 10)])
	skin([_oval(-1.45, 0.075, 0.075, side * 2.1, -0.30, 10), _oval(-1.15, 0.075, 0.075, side * 2.1, -0.30, 10)])
	paint = LAMP
	skin([_oval(0.35, 0.156, 0.156, side * 2.1, -0.30, 12), _oval(0.43, 0.156, 0.156, side * 2.1, -0.30, 12)])

## A raider: a flat dark body between two claws that reach forward.
static func raider() -> ArrayMesh:
	var s := Shapes.new()
	s.shine = 0.4
	s.paint = DARK
	s.skin([_oval(-2.6, 0.08, 0.05, 0, 0, 14), _oval(-2.1, 0.30, 0.16, 0, 0, 14), _oval(-0.8, 0.62, 0.34, 0, 0.02, 14), _oval(0.8, 0.86, 0.46, 0, 0.02, 14), _oval(2.0, 0.62, 0.36, 0, 0, 14)])
	s.loft([_box(-0.6, 0.16, 0.10, 0, 0.36), _box(0.3, 0.26, 0.26, 0, 0.50), _box(1.9, 0.10, 0.70, 0, 0.74)])
	for side: float in [-1.0, 1.0]:
		s.paint = HULL
		s.shine = 0.6
		s.loft([_blade(side * 0.6, 0.02, -0.5, 1.9, 0.20), _blade(side * 1.5, 0.22, -0.7, 1.3, 0.14), _blade(side * 2.3, 0.10, -1.5, 0.4, 0.10), _blade(side * 2.62, -0.32, -3.3, -0.9, 0.05)])
		s.paint = LAMP
		s.shine = 0.0
		s.loft([_blade(side * 0.8, 0.08, 1.70, 1.82, 0.05), _blade(side * 1.5, 0.23, 1.28, 1.40, 0.05), _blade(side * 2.3, 0.10, 0.38, 0.50, 0.04)])
		s.loft([_box(-1.6, 0.05, 0.03, side * 0.30, 0.17), _box(-0.9, 0.05, 0.03, side * 0.40, 0.29)])
		s.paint = METAL
		s.skin([_oval(1.7, 0.30, 0.26, side * 0.42, 0, 12), _oval(2.5, 0.24, 0.21, side * 0.42, 0, 12)])
		s.paint = GLOW
		s.face(_oval(2.51, 0.20, 0.17, side * 0.42, 0, 12), Vector3.BACK)
	return s.done()

static func canopy() -> ArrayMesh:
	var s := Shapes.new()
	s.shine = 0.0
	s.skin([_oval(-3.0, 0.06, 0.03, 0, 0.12, 16), _oval(-2.4, 0.22, 0.17, 0, 0.20, 16), _oval(-1.6, 0.32, 0.28, 0, 0.32, 16), _oval(-0.8, 0.31, 0.27, 0, 0.40, 16), _oval(0.2, 0.16, 0.12, 0, 0.50, 16)])
	return s.done()

## A supply can: a six-sided drum with collars.
static func can() -> ArrayMesh:
	var s := Shapes.new()
	s.loft([_oval(-2.2, 0.9, 0.9, 0, 0, 6), _oval(-1.7, 1.3, 1.3, 0, 0, 6), _oval(-1.2, 1.3, 1.3, 0, 0, 6), _oval(-1.0, 1.0, 1.0, 0, 0, 6), _oval(1.0, 1.0, 1.0, 0, 0, 6), _oval(1.2, 1.3, 1.3, 0, 0, 6), _oval(1.7, 1.3, 1.3, 0, 0, 6), _oval(2.2, 0.9, 0.9, 0, 0, 6)])
	return s.done()

## An open cone for engine flames, one unit long towards +Z.
static func cone() -> ArrayMesh:
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 14:
		var p: Array[Vector3] = []
		for k in 2:
			var a := TAU * (i + k) / 14.0
			p.append(Vector3(cos(a), sin(a), 0.0))
		for v: Array in [[p[0], 0.0], [p[1], 0.0], [p[1] * 0.06 + Vector3(0, 0, 1), 1.0], [p[0], 0.0], [p[1] * 0.06 + Vector3(0, 0, 1), 1.0], [p[0] * 0.06 + Vector3(0, 0, 1), 1.0]]:
			t.set_normal(Vector3(v[0].x, v[0].y, 0.0).normalized())
			t.set_uv(Vector2(0.0, v[1]))
			t.add_vertex(v[0])
	return t.commit()

## A freighter broken in two, about 700 long: 0 the front, 1 the back, 2 loose
## plates. It lies along Z with the break in the middle.
static func wreck(part: int) -> ArrayMesh:
	var m := Shapes.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5 + part
	var slab := func(at: Vector3, size: Vector3, turn: Basis) -> void:
		var rings: Array = []
		for z: float in [-1.0, 1.0]:
			var ring_ := PackedVector3Array()
			for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				ring_.append(at + turn * (Vector3(c.x, c.y, z) * size * 0.5))
			rings.append(ring_)
		m.loft(rings)
	m.shine = 0.5
	if part == 2:
		for i in 46:
			var far := rng.randf_range(20.0, 190.0)
			var at := Vector3(rng.randfn(), rng.randfn(), rng.randfn() * 0.7).normalized() * far
			var big := rng.randf_range(3.0, 20.0)
			slab.call(at, Vector3(big, big * rng.randf_range(0.05, 0.4), big * rng.randf_range(0.5, 1.8)), Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU))
		return m.done()
	var d := -1.0 if part == 0 else 1.0
	# The spine, its frames bare where it tore.
	m.loft([_box(d * 78.0, 34.0, 30.0), _box(d * 200.0, 38.0, 34.0), _box(d * 330.0, 36.0, 34.0)] if d > 0.0 else [_box(-330.0, 34.0, 30.0), _box(-200.0, 38.0, 34.0), _box(-70.0, 34.0, 30.0)])
	for i in 7:
		var x := cos(TAU * i / 7.0) * 14.0
		var y := sin(TAU * i / 7.0) * 12.0
		var long := rng.randf_range(20.0, 62.0)
		slab.call(Vector3(x, y, d * (76.0 - long * 0.5)), Vector3(2.4, 2.4, long), Basis.from_euler(Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.12, 0.12), 0)))
	# Cargo in rows along both sides, with gaps where some are gone.
	for row in 5:
		for side: float in [-1.0, 1.0]:
			for level in 2:
				if rng.randf() < 0.24:
					continue
				var tilt := Basis.from_euler(Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.08, 0.08), 0)) if row == 0 else Basis.IDENTITY
				slab.call(Vector3(side * 36.0, -13.0 + level * 27.0, d * (108.0 + row * 43.0)), Vector3(34.0, 24.0, 39.0), tilt)
	if part == 0:
		# The bridge.
		m.loft([_box(-420.0, 14.0, 10.0, 0.0, 4.0), _box(-385.0, 44.0, 30.0), _box(-330.0, 60.0, 44.0)])
		slab.call(Vector3(0, 33.0, -352.0), Vector3(38.0, 20.0, 26.0), Basis.IDENTITY)
		slab.call(Vector3(0, 60.0, -345.0), Vector3(1.6, 40.0, 1.6), Basis.IDENTITY)
	else:
		# Engines, one of them gone.
		m.loft([_box(330.0, 80.0, 60.0), _box(400.0, 88.0, 66.0), _box(415.0, 70.0, 50.0)])
		for at: Vector2 in [Vector2(-24, 16), Vector2(24, 16), Vector2(-24, -16)]:
			m.loft([_oval(412.0, 11.0, 11.0, at.x, at.y, 12), _oval(450.0, 17.0, 17.0, at.x, at.y, 12)])
		slab.call(Vector3(0, 52.0, 372.0), Vector3(3.0, 50.0, 46.0), Basis.IDENTITY)
	return m.done()

## A bell round something flying towards -Z, for burning air. UV.y runs back.
static func bell() -> ArrayMesh:
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(i: int, k: int) -> Array:
		var a := TAU * i / 32.0
		var b := k / 8.0
		return [Vector3(cos(a) * sqrt(b), sin(a) * sqrt(b), b), b]
	for i in 32:
		for k in 8:
			for v: Array in [at.call(i, k), at.call(i + 1, k), at.call(i + 1, k + 1), at.call(i, k), at.call(i + 1, k + 1), at.call(i, k + 1)]:
				t.set_normal(Vector3(v[0].x, v[0].y, -0.4).normalized())
				t.set_uv(Vector2(0.0, v[1]))
				t.add_vertex(v[0])
	return t.commit()

static func ring(inner: float, outer: float, parts := 160) -> ArrayMesh:
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in parts:
		var a := Vector3(cos(TAU * i / parts), 0, sin(TAU * i / parts))
		var b := Vector3(cos(TAU * (i + 1) / parts), 0, sin(TAU * (i + 1) / parts))
		for v: Array in [[a * inner, 0.0], [b * inner, 0.0], [b * outer, 1.0], [a * inner, 0.0], [b * outer, 1.0], [a * outer, 1.0]]:
			t.set_normal(Vector3.UP)
			t.set_uv(Vector2(v[1], 0.0))
			t.add_vertex(v[0])
	return t.commit()

# ---- the station ----

static func _circle(st: Station, s: float, r: float, sides: int, turn := 0.0) -> PackedVector3Array:
	var b := Station.bend(s)
	var p := PackedVector3Array()
	for i in sides:
		var a := TAU * (i + 0.5) / sides + turn
		p.append(Vector3(b.x + cos(a) * r, b.y + sin(a) * r, -s))
	return p

## A pipe wall along the station; `inward` faces are seen from inside.
func _pipe(a: PackedVector3Array, b: PackedVector3Array, mid: Vector3, inward: bool) -> void:
	for k in a.size():
		var j := (k + 1) % a.size()
		var q := PackedVector3Array([a[k], a[j], b[j], b[k]])
		var out := (q[0] + q[1] + q[2] + q[3]) * 0.25 - mid
		out.z = 0.0
		face(q, -out if inward else out)

static func _mid(s: float) -> Vector3:
	var b := Station.bend(s)
	return Vector3(b.x, b.y, -s)

## Everything solid you see from inside: walls, ribs and pipes.
static func tunnel(st: Station) -> ArrayMesh:
	var m := Shapes.new()
	var step := 45.0
	var n := int(Station.LONG / step)
	for i in n:
		var s := i * step
		var e := s + step
		m.shine = 0.35
		m._pipe(_circle(st, s, Station.INNER + 3.0, 12), _circle(st, e, Station.INNER + 3.0, 12), _mid(s + step * 0.5), true)
		# A rib at each joint.
		m.shine = 1.0 if i % 4 == 0 else 0.45
		var w := 5.0 if i % 4 == 0 else 2.2
		var r := Station.INNER + (0.0 if i % 4 == 0 else 1.4)
		m._pipe(_circle(st, s, r, 12), _circle(st, s + w, r, 12), _mid(s), true)
		for z: float in [s, s + w]:
			var a := _circle(st, z, r, 12)
			var b := _circle(st, z, Station.INNER + 3.2, 12)
			for k in 12:
				var j := (k + 1) % 12
				m.face(PackedVector3Array([a[k], a[j], b[j], b[k]]), Vector3(0, 0, 1 if z == s else -1))
		# Raised boxes on some of the walls.
		m.shine = 0.5
		for k in 12:
			if (i * 7 + k * 5) % 11 < 3:
				var a0 := TAU * k / 12.0
				var rings: Array = []
				for z: float in [s + 11.0, s + 37.0]:
					var c := _mid(z)
					var u := Vector3(cos(a0), sin(a0), 0)
					var v := Vector3(-sin(a0), cos(a0), 0)
					var ring := PackedVector3Array()
					for o: Vector2 in [Vector2(-6, 3), Vector2(6, 3), Vector2(5, -1.6), Vector2(-5, -1.6)]:
						ring.append(c + v * o.x + u * (Station.INNER * 0.985 + o.y))
					rings.append(ring)
				m.loft(rings)
	# The funnel in front.
	m.shine = 1.0
	for i in 4:
		var s0 := -Station.MOUTH * (i + 1) / 4.0
		var s1 := -Station.MOUTH * i / 4.0
		m._pipe(_circle(st, s0, Station.inner(s0), 12), _circle(st, s1, Station.inner(s1) + (3.0 if i == 0 else 0.0), 12), _mid(s0), true)
	return m.done()

## The strips of light along the tunnel and on its ribs. UV.x is how far along.
static func tunnel_lights(st: Station) -> ArrayMesh:
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(p: Array, s0: float, s1: float, kind: float) -> void:
		for v: Array in [[p[0], s0], [p[1], s0], [p[2], s1], [p[0], s0], [p[2], s1], [p[3], s1]]:
			t.set_uv(Vector2(v[1], kind))
			t.add_vertex(v[0])
	for i in int(Station.LONG / 15.0):
		var s0 := i * 15.0
		var s1 := s0 + 15.0
		for k: int in [1, 5, 9]:
			var a := TAU * k / 12.0 + PI / 12.0
			var u := Vector3(cos(a), sin(a), 0) * (Station.INNER * 0.985)
			var v := Vector3(-sin(a), cos(a), 0) * 0.55
			quad.call([_mid(s0) + u - v, _mid(s0) + u + v, _mid(s1) + u + v, _mid(s1) + u - v], s0, s1, 0.0)
	for i in range(0, int(Station.LONG / 45.0), 4):
		var s := i * 45.0
		var a := _circle(st, s + 1.6, Station.INNER - 0.25, 12)
		var b := _circle(st, s + 3.4, Station.INNER - 0.25, 12)
		for k in 12:
			var j := (k + 1) % 12
			quad.call([a[k], a[j], b[j], b[k]], s, s, 1.0)
	# The lip of the mouth, and the exit.
	for z: Array in [[-Station.MOUTH, Station.MOUTH_R + 1.0], [Station.LONG, Station.INNER + 2.0]]:
		var a := _circle(st, z[0] - 1.5, z[1], 12)
		var b := _circle(st, z[0] - 1.5, z[1] + 5.0, 12)
		for k in 12:
			var j := (k + 1) % 12
			quad.call([a[k], a[j], b[j], b[k]], z[0], z[0], 2.0)
	return t.commit()

## The outside: hull, wheels with spokes, wings of solar panels, masts.
static func hull(st: Station) -> ArrayMesh:
	var m := Shapes.new()
	var at := [-Station.MOUTH, -60.0, 0.0]
	var s := 0.0
	var k := 0
	while s < Station.LONG:
		s = minf(Station.LONG, s + [120.0, 14.0, 60.0, 14.0][k % 4])
		at.append(s)
		k += 1
	m.shine = 0.5
	for i in at.size() - 1:
		var r0: float = Station.outer(at[i])
		var r1: float = Station.outer(at[i + 1])
		var bulge := 0.0
		if i > 2 and i % 4 == 0:
			bulge = 5.0
		m._pipe(_circle(st, at[i], r0 + bulge, 16), _circle(st, at[i + 1], r1 + bulge, 16), _mid((at[i] + at[i + 1]) * 0.5), false)
		if bulge > 0.0:
			for e: Array in [[at[i], 1], [at[i + 1], -1]]:
				var a := _circle(st, e[0], r0 - 1.0, 16)
				var b := _circle(st, e[0], r0 + bulge, 16)
				for j in 16:
					m.face(PackedVector3Array([a[j], a[(j + 1) % 16], b[(j + 1) % 16], b[j]]), Vector3(0, 0, e[1]))
	# Both ends: from the inner wall to the outer.
	for z: Array in [[-Station.MOUTH, 1.0], [Station.LONG, -1.0]]:
		var a := _circle(st, z[0], Station.inner(z[0]), 48)
		var b := _circle(st, z[0], Station.outer(z[0]), 48)
		for j in 48:
			m.shine = 0.0
			m.face(PackedVector3Array([a[j], a[(j + 1) % 48], b[(j + 1) % 48], b[j]]), Vector3(0, 0, z[1]))
	# Solar wings.
	m.shine = 1.0
	for z: float in [360.0, 1385.0, 2380.0]:
		for side: float in [-1.0, 1.0]:
			for part in 3:
				var c := _mid(z) + Vector3(side * (110.0 + part * 78.0), 0, 0)
				var rings: Array = []
				for x: float in [-36.0, 36.0]:
					rings.append(PackedVector3Array([c + Vector3(x, 1.2, -70), c + Vector3(x, 1.2, 70), c + Vector3(x, -1.2, 70), c + Vector3(x, -1.2, -70)]))
				m.loft(rings)
	return m.done()

## A big wheel round the station, turning on four spokes.
static func wheel() -> ArrayMesh:
	var m := Shapes.new()
	m.shine = 0.7
	var parts := 40
	for i in parts:
		var rings: Array = []
		for k in 2:
			var a := TAU * (i + k) / parts
			var u := Vector3(cos(a), sin(a), 0)
			var ring := PackedVector3Array()
			for j in 6:
				var b := TAU * (j + 0.5) / 6.0
				ring.append(u * (Station.RING_R + cos(b) * Station.RING_THICK) + Vector3(0, 0, sin(b) * Station.RING_THICK))
			rings.append(ring)
		var mid: Vector3 = Vector3(cos(TAU * (i + 0.5) / parts), sin(TAU * (i + 0.5) / parts), 0) * Station.RING_R
		for j in 6:
			var jj := (j + 1) % 6
			var q := PackedVector3Array([rings[0][j], rings[0][jj], rings[1][jj], rings[1][j]])
			m.face(q, (q[0] + q[1] + q[2] + q[3]) * 0.25 - mid)
	for i in 4:
		var u := Vector3(cos(TAU * i / 4.0), sin(TAU * i / 4.0), 0)
		var v := Vector3(-u.y, u.x, 0)
		var rings: Array = []
		for r: float in [Station.OUTER, Station.RING_R - Station.RING_THICK]:
			rings.append(PackedVector3Array([u * r + v * 4 + Vector3(0, 0, 4), u * r - v * 4 + Vector3(0, 0, 4), u * r - v * 4 - Vector3(0, 0, 4), u * r + v * 4 - Vector3(0, 0, 4)]))
		m.loft(rings)
	return m.done()

## The solid part of a gate, round (0, 0). A door gives one of its two leaves.
static func gate(g: Station.Gate) -> ArrayMesh:
	var m := Shapes.new()
	var r := Station.INNER + 2.0
	match g.kind:
		Station.BEAM:
			var rings: Array = []
			for y: float in [-r, r]:
				rings.append(PackedVector3Array([Vector3(-g.wide, y, 3), Vector3(g.wide, y, 3), Vector3(g.wide, y, -3), Vector3(-g.wide, y, -3)]))
			m.loft(rings)
		Station.HALF, Station.DOOR:
			# The part of the circle beyond a line, as a thick plate.
			var from := g.wide if g.kind == Station.HALF else 0.0
			var half := acos(clampf(from / r, -1.0, 1.0))
			var front := PackedVector3Array()
			for i in 13:
				var a := lerpf(-half, half, i / 12.0)
				front.append(Vector3(cos(a) * r, sin(a) * r, 3))
			var back := PackedVector3Array()
			for v in front:
				back.append(v - Vector3(0, 0, 6))
			m.loft([front, back])
		Station.HOLE:
			var n := 24
			for z: float in [3.0, -3.0]:
				for i in n:
					var a := TAU * i / n
					var b := TAU * (i + 1) / n
					var c := Vector3(g.at.x, g.at.y, z)
					var o := Vector3(0, 0, z)
					m.shine = 0.0
					m.face(PackedVector3Array([c + Vector3(cos(a), sin(a), 0) * g.wide, c + Vector3(cos(b), sin(b), 0) * g.wide, o + Vector3(cos(b), sin(b), 0) * r, o + Vector3(cos(a), sin(a), 0) * r]), Vector3(0, 0, z))
			m.shine = 1.0
			for i in n:
				var a := Vector3(cos(TAU * i / n), sin(TAU * i / n), 0) * g.wide + Vector3(g.at.x, g.at.y, 0)
				var b := Vector3(cos(TAU * (i + 1) / n), sin(TAU * (i + 1) / n), 0) * g.wide + Vector3(g.at.x, g.at.y, 0)
				var z := Vector3(0, 0, 3)
				m.face(PackedVector3Array([a + z, b + z, b - z, a - z]), Vector3(g.at.x, g.at.y, 0) - a)
	return m.done()
