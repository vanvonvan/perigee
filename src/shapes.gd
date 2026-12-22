class_name Shapes
extends RefCounted
## Builds every model in the game from code. UV.x of each corner is its
## distance to the nearest edge, which the edge shader turns into light; UV.y is
## how bright that light is.

var st := SurfaceTool.new()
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

## The player's ship: a long dart with short wings, a gun on each tip and one
## big engine in its tail. It points along -Z. Most of it is plain metal; only
## the edges that show its shape glow.
static func ship() -> ArrayMesh:
	var s := Shapes.new()
	s.shine = 0.16
	s.loft([_oval(-5.4, 0.05, 0.04, 0, -0.16), _oval(-3.9, 0.30, 0.18, 0, -0.10), _oval(-1.9, 0.66, 0.42, 0, -0.02), _oval(0.4, 0.92, 0.64), _oval(1.7, 0.90, 0.70), _oval(2.4, 0.76, 0.70)])
	s.shine = 0.9
	s.loft([_oval(2.4, 0.84, 0.78, 0, 0, 12), _oval(2.85, 0.84, 0.78, 0, 0, 12), _oval(3.4, 0.62, 0.58, 0, 0, 12)])
	s.shine = 0.16
	s.loft([_oval(-2.4, 0.16, 0.08, 0, -0.42), _oval(-1.3, 0.42, 0.20, 0, -0.56), _oval(1.2, 0.46, 0.22, 0, -0.66), _oval(2.2, 0.22, 0.10, 0, -0.60)])
	for side: float in [-1.0, 1.0]:
		# Air scoops, flush with the body.
		s.shine = 0.3
		s.loft([_oval(-1.1, 0.20, 0.26, side * 0.86, 0.02), _oval(-0.9, 0.27, 0.32, side * 0.88, 0.02), _oval(0.8, 0.26, 0.30, side * 0.90, 0.0), _oval(2.0, 0.08, 0.12, side * 0.84, 0.0)])
		s.shine = 0.75
		s.loft([_blade(side * 0.8, -0.08, -0.8, 2.1, 0.16), _blade(side * 2.05, -0.30, 0.7, 2.2, 0.06)])
		s.shine = 0.3
		s.loft([_oval(-1.3, 0.05, 0.05, side * 2.1, -0.30, 6), _oval(0.2, 0.06, 0.06, side * 2.1, -0.30, 6), _oval(0.3, 0.15, 0.14, side * 2.1, -0.30, 6), _oval(2.2, 0.15, 0.14, side * 2.1, -0.30, 6), _oval(2.6, 0.07, 0.06, side * 2.1, -0.30, 6)])
		s.shine = 0.75
		var fin: Array = []
		for k: Array in [[0.42, 0.55, 0.7, 2.3, 0.06], [0.95, 1.40, 1.9, 2.8, 0.02]]:
			var x: float = side * k[0]
			var m: float = lerpf(k[2], k[3], 0.4)
			fin.append(PackedVector3Array([Vector3(x, k[1], k[2]), Vector3(x + k[4], k[1], m), Vector3(x, k[1], k[3]), Vector3(x - k[4], k[1], m)]))
		s.loft(fin)
	return s.done()

static func canopy() -> ArrayMesh:
	var s := Shapes.new()
	s.shine = 0.45
	s.loft([_oval(-3.0, 0.08, 0.04, 0, 0.12), _oval(-2.0, 0.28, 0.24, 0, 0.26), _oval(-0.9, 0.32, 0.26, 0, 0.40), _oval(0.5, 0.12, 0.08, 0, 0.50)])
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
