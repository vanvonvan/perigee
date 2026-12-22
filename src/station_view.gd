class_name StationView
extends Node3D
## Draws a Station: hull, wheels, tunnel, gates, lights and the guiding hoops.

var st: Station
var _wheels: Array[Node3D] = []
var _gates: Array[Node3D] = []
var _hoops: Array[MeshInstance3D] = []
var _lamps: Array[OmniLight3D] = []

func _init(station: Station, edges: Callable, shader: Callable) -> void:
	st = station
	transform = st.place
	var wall: ShaderMaterial = edges.call(Color(0.13, 0.15, 0.20), Color(0.16, 0.55, 0.9), 0.16, 0.75)
	_far(wall)
	_mesh(Shapes.tunnel(st), wall, self).layers = 2
	_mesh(Shapes.tunnel_lights(st), shader.call("strip"), self)
	var shell: ShaderMaterial = edges.call(Color(0.24, 0.27, 0.34), Color(0.25, 0.6, 1.0), 0.35, 0.8)
	_far(shell)
	shell.set_shader_parameter("windows", 2.2)
	_mesh(Shapes.hull(st), shell, self)
	for s: float in Station.RINGS:
		var b := Station.bend(s)
		var w := _mesh(Shapes.wheel(), shell, self)
		w.position = Vector3(b.x, b.y, -s)
		_wheels.append(w)
	for g in st.gates:
		var n := Node3D.new()
		var b := Station.bend(g.s)
		n.position = Vector3(b.x, b.y, -g.s)
		add_child(n)
		var mat: ShaderMaterial = edges.call(Color(0.20, 0.17, 0.16), Color(1.0, 0.42, 0.08), 0.5, 1.5)
		_far(mat)
		mat.set_shader_parameter("stripes", 1.0)
		var body := Shapes.gate(g)
		_mesh(body, mat, n)
		if g.kind == Station.DOOR:
			_mesh(body, mat, n).rotation.z = PI
			var core := _mesh(Shapes.rock(7, 8), edges.call(Color(0.5, 0.02, 0.04), Color(1.0, 0.15, 0.2), 0.08, 5.0), n)
			core.scale = Vector3.ONE * Station.CORE_R * 0.8
			core.position.z = 6.0
			var glow: ShaderMaterial = shader.call("glow")
			glow.set_shader_parameter("color", Color(1.0, 0.12, 0.16))
			var q := QuadMesh.new()
			q.size = Vector2.ONE * 60.0
			_mesh(q, glow, n).position.z = 9.0
		_gates.append(n)
	for h in st.hoops:
		var t := TorusMesh.new()
		t.inner_radius = 31.0
		t.outer_radius = 32.4
		t.rings = 48
		t.ring_segments = 6
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.3, 1.8, 2.4)
		var m := _mesh(t, mat, self)
		m.position = st.place.affine_inverse() * h.pos
		m.rotation.x = PI * 0.5
		_hoops.append(m)
	# A few real lights that stay near the ship.
	for i in 4:
		var l := OmniLight3D.new()
		l.omni_range = 95.0
		l.omni_attenuation = 1.0
		add_child(l)
		_lamps.append(l)

func _far(m: ShaderMaterial) -> void:
	m.set_shader_parameter("metal", 1.0)
	m.set_shader_parameter("fade_from", 1500.0)
	m.set_shader_parameter("fade_to", 7000.0)

func _mesh(mesh: Mesh, mat: Material, parent: Node) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m

func step(s: Sim, dt: float, eye: Vector3) -> void:
	for i in _wheels.size():
		_wheels[i].rotation.z += dt * (0.10 if i == 0 else -0.13)
	var here := st.along(s.pos)
	var lens := st.along(eye)
	for i in _gates.size():
		var g := st.gates[i]
		var n := _gates[i]
		if g.open:
			g.open_age += dt
		# The camera follows through: don't let it fly into a gate.
		var hit := absf(lens - g.s) < 9.0 and here > g.s and Station.room(g, st.off(eye), s.time) < 4.0
		n.visible = not g.broken and not hit
		if g.kind == Station.DOOR:
			var wide := smoothstep(0.0, 0.22, g.open_age) * (Station.INNER + 3.0)
			(n.get_child(0) as Node3D).position.x = wide
			(n.get_child(1) as Node3D).position.x = -wide
			for k: int in [2, 3]:
				(n.get_child(k) as Node3D).visible = not g.open
			(n.get_child(2) as Node3D).rotation = Vector3(s.time * 1.3, s.time * 1.9, 0)
			((n.get_child(3) as MeshInstance3D).material_override as ShaderMaterial).set_shader_parameter("power", 0.8 + 0.4 * sin(s.time * 9.0))
		else:
			n.rotation.z = g.angle + g.spin * s.time if g.kind != Station.HOLE else 0.0
	for i in _hoops.size():
		_hoops[i].visible = not st.hoops[i].taken
		(_hoops[i].material_override as StandardMaterial3D).albedo_color = Color(0.3, 1.8, 2.4) * (0.6 + 0.7 * pow(0.5 + 0.5 * sin(s.time * 7.0 - i * 1.1), 3.0))
	for i in _lamps.size():
		var at := (floorf(clampf(here, -200.0, Station.LONG) / 180.0) + i - 1) * 180.0
		var on := at > -100.0 and at < Station.LONG and here > -700.0 and here < Station.LONG + 300.0
		_lamps[i].visible = on
		if on:
			var b := Station.bend(at)
			_lamps[i].position = Vector3(b.x, b.y + 18.0, -at)
			_lamps[i].light_color = Color(0.4, 0.85, 1.0).lerp(Color(1.0, 0.4, 0.75), clampf(at / Station.LONG, 0.0, 1.0))
			_lamps[i].light_energy = 5.0
