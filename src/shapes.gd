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
