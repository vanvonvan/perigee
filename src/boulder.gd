class_name Boulder
extends RefCounted
## Makes the rocks: a ball pushed into lumps, chipped flat in places and hit by
## craters. Each comes in three finenesses, for near and far.

const KINDS := 8
const FINE := [4, 3, 2]      # how often the ball's triangles are split, near to far

static var _ball: Array = [] # [directions, [triangles of each fineness]]

## All rocks: one array of meshes, near to far, for each kind.
static func make_all() -> Array:
	_make_ball()
	var out: Array = []
	out.resize(KINDS)
	var task := WorkerThreadPool.add_group_task(func(i: int): out[i] = _make(i), KINDS)
	WorkerThreadPool.wait_for_group_task_completion(task)
	return out

static func _make_ball() -> void:
	if not _ball.is_empty():
		return
	var g := (1.0 + sqrt(5.0)) * 0.5
	var v := PackedVector3Array()
	for p: Vector3 in [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0), Vector3(0, -1, g), Vector3(0, 1, g), Vector3(0, -1, -g), Vector3(0, 1, -g), Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]:
		v.append(p.normalized())
	# Clockwise from outside, as Godot wants.
	var t := PackedInt32Array([0, 5, 11, 0, 1, 5, 0, 7, 1, 0, 10, 7, 0, 11, 10, 1, 9, 5, 5, 4, 11, 11, 2, 10, 10, 6, 7, 7, 8, 1, 3, 4, 9, 3, 2, 4, 3, 6, 2, 3, 8, 6, 3, 9, 8, 4, 5, 9, 2, 11, 4, 6, 10, 2, 8, 7, 6, 9, 1, 8])
	var levels: Array = [t]
	for level in FINE[0]:
		var half := {}
		var finer := PackedInt32Array()
		for i in range(0, t.size(), 3):
			var m := PackedInt32Array()
			for k in 3:
				var a := t[i + k]
				var b := t[i + (k + 1) % 3]
				var key := mini(a, b) * 100000 + maxi(a, b)
				if not half.has(key):
					half[key] = v.size()
					v.append((v[a] + v[b]).normalized())
				m.append(half[key])
			finer.append_array([t[i], m[0], m[2], t[i + 1], m[1], m[0], t[i + 2], m[2], m[1], m[0], m[1], m[2]])
		t = finer
		levels.append(t)
	_ball = [v, levels]

static func _make(kind: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + kind * 7
	var lumps := FastNoiseLite.new()
	lumps.seed = kind + 1
	lumps.frequency = 0.9
	lumps.fractal_octaves = 4
	lumps.fractal_gain = 0.42
	var aim := func() -> Vector3: return Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
	# A few kinds: potatoes, slabs, long ones, one with a waist.
	var stretch: Vector3 = [Vector3(1.1, 0.88, 1.0), Vector3(1.15, 0.70, 1.0), Vector3(0.85, 1.22, 0.88), Vector3(1.0, 1.0, 1.0), Vector3(1.0, 1.25, 0.95), Vector3(0.95, 0.80, 1.15), Vector3(1.12, 0.95, 0.80), Vector3(1.0, 0.92, 1.08)][kind]
	var waist := 0.26 if kind == 4 else 0.0
	var chips: Array = []
	for i in [5, 8, 7, 3, 3, 9, 6, 4][kind]:
		chips.append([aim.call(), rng.randf_range(0.74, 0.92)])
	var craters: Array = []
	for i in [5, 2, 3, 9, 4, 2, 4, 7][kind]:
		var size := rng.randf_range(0.42, 0.62) if i == 0 else rng.randf_range(0.14, 0.36)
		craters.append([aim.call(), size, size * rng.randf_range(0.28, 0.42)])
	var dirs: PackedVector3Array = _ball[0]
	var at := PackedVector3Array()
	var tint := PackedVector2Array()
	at.resize(dirs.size())
	tint.resize(dirs.size())
	var total := 0.0
	for i in dirs.size():
		var n := dirs[i]
		var bump := lumps.get_noise_3dv(n)
		var h := 1.0 + bump * 0.42 - waist * exp(-pow(n.y / 0.32, 2.0))
		for c: Array in chips:
			var d := n.dot(c[0])
			if d > 0.35:
				# Cut flat, with the edge a little worn.
				var flat: float = c[1] / d + 0.03 * bump
				var k := clampf(0.5 + (flat - h) / 0.10, 0.0, 1.0)
				h = lerpf(flat, h, k) - 0.10 * k * (1.0 - k) * 0.5
		var deep := 0.0
		for c: Array in craters:
			var x := acos(clampf(n.dot(c[0]), -1.0, 1.0)) / (c[1] as float)
			if x < 1.7:
				var bowl := (minf(x * x, 1.0) - 1.0) * (c[2] as float)
				h += bowl * 0.8 + exp(-pow((x - 1.0) / 0.22, 2.0)) * (c[2] as float) * 0.28
				deep = maxf(deep, clampf(1.0 - x, 0.0, 1.0))
		at[i] = n * h * stretch
		tint[i] = Vector2(deep, clampf(0.5 + bump, 0.0, 1.0))
		total += at[i].length()
	# As big on average as the ball the rules use.
	var fit := 0.92 * dirs.size() / total
	for i in at.size():
		at[i] *= fit
		if at[i].length() > 1.16:
			at[i] = at[i].normalized() * (1.16 + (at[i].length() - 1.16) * 0.25)
	var out: Array = []
	for f: int in FINE:
		var tris: PackedInt32Array = _ball[1][f]
		var count := 10 * int(pow(4, f)) + 2
		var normals := PackedVector3Array()
		normals.resize(count)
		for i in range(0, tris.size(), 3):
			var a := at[tris[i]]
			var u := (at[tris[i + 2]] - a).cross(at[tris[i + 1]] - a)
			for k in 3:
				normals[tris[i + k]] += u
		for i in count:
			normals[i] = normals[i].normalized()
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = at.slice(0, count)
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = tint.slice(0, count)
		arrays[Mesh.ARRAY_INDEX] = tris
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.append(mesh)
	return out

## The stone itself. Red and green: which way the surface leans; blue: how far
## from a crack; alpha: height.
static func stone() -> ImageTexture:
	var n := 256
	var rough := FastNoiseLite.new()
	rough.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	rough.frequency = 0.022
	rough.fractal_octaves = 5
	rough.fractal_gain = 0.6
	var cells := FastNoiseLite.new()
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	cells.frequency = 0.016
	cells.fractal_type = FastNoiseLite.FRACTAL_NONE
	cells.domain_warp_enabled = true
	cells.domain_warp_amplitude = 26.0
	cells.domain_warp_frequency = 0.02
	var height := rough.get_seamless_image(n, n)
	height.convert(Image.FORMAT_L8)
	var crack := cells.get_seamless_image(n, n)
	crack.convert(Image.FORMAT_L8)
	var h := height.get_data()
	var c := crack.get_data()
	var d := PackedByteArray()
	d.resize(n * n * 4)
	for y in n:
		for x in n:
			var i := y * n + x
			d[i * 4] = clampi(128 + (h[i] - h[y * n + (x + 1) % n]) * 5, 0, 255)
			d[i * 4 + 1] = clampi(128 + (h[i] - h[((y + 1) % n) * n + x]) * 5, 0, 255)
			d[i * 4 + 2] = c[i]
			d[i * 4 + 3] = h[i]
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, d)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
