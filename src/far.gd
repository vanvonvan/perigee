class_name Far
extends Node3D
## Scenery far from the way: moons, and a freighter that didn't make it. None of
## it can be touched: it backs off before the ship gets near.

const NEAREST := 2600.0
var _things: Array[Dictionary] = []      # node, home, r, spin
var _ball := SphereMesh.new()
var _moon: Callable
var _hull: ShaderMaterial
var _wreck: Array[ArrayMesh] = []

func _init(shader: Callable, edges: Callable, noise: Texture3D, sun: Vector3) -> void:
	_ball.radius = 1.0
	_ball.height = 2.0
	_ball.radial_segments = 96
	_ball.rings = 48
	_moon = func(tint: Color, plains: Color, seed_: float) -> ShaderMaterial:
		var m: ShaderMaterial = shader.call("moon")
		m.set_shader_parameter("noise_map", noise)
		m.set_shader_parameter("sun", sun)
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("plains", plains)
		m.set_shader_parameter("seed", seed_)
		return m
	_hull = edges.call(Color(0.30, 0.29, 0.29), Color(0.25, 0.35, 0.55), 0.4, 0.0)
	_hull.set_shader_parameter("metal", 1.0)
	_hull.set_shader_parameter("windows", 0.5)
	_hull.set_shader_parameter("coarse", 9.0)
	_hull.set_shader_parameter("fade_from", 3000.0)
	_hull.set_shader_parameter("fade_to", 9000.0)
	for part in 3:
		_wreck.append(Shapes.wreck(part))

## `way` is the direction of the planet from the start.
func begin(w: Worlds.World, way: Vector3) -> void:
	for t in _things:
		t.node.queue_free()
	_things.clear()
	var right := way.cross(Vector3.UP).normalized()
	var axes := Basis(right, right.cross(way), way)
	for i in w.moons.size():
		var m: Array = w.moons[i]
		var n := _mesh(_ball, _moon.call(m[2], m[3], 1.7 + i * 5.1), self)
		n.scale = Vector3.ONE * m[1]
		n.rotation = Vector3(i * 1.3, i * 2.1, 0.4)
		_add(n, axes * (m[0] as Vector3), m[1], Vector3(0, 0.004, 0))
	if w.wreck != Vector3.ZERO:
		# Its two halves turn slowly apart, with loose plates between them.
		for part in 3:
			var n := _mesh(_wreck[part], _hull, self)
			n.basis = axes * Basis.from_euler(Vector3([0.25, -0.12, 0.1][part], [1.25, 0.95, 1.0][part], [0.5, 0.2, 0.0][part])) * Basis.from_scale(Vector3.ONE * 2.4)
			_add(n, axes * w.wreck, 1000.0, Vector3([0.010, -0.007, 0.004][part], 0.0, [0.006, 0.009, -0.012][part]))

func _add(n: Node3D, home: Vector3, r: float, spin: Vector3) -> void:
	n.position = home
	_things.append({node = n, home = home, r = r, spin = spin})

func step(dt: float, eye: Vector3) -> void:
	for t in _things:
		t.node.position = keep_away(t.home, t.r, eye)
		if t.spin != Vector3.ZERO:
			t.node.basis = Basis.from_euler(t.spin * dt) * t.node.basis

static func keep_away(home: Vector3, r: float, eye: Vector3) -> Vector3:
	var off := home - eye
	return eye + off.normalized() * maxf(off.length(), r + NEAREST)

func _mesh(mesh: Mesh, mat: Material, parent: Node) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m
