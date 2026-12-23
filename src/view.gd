class_name View
extends Node3D
## Draws a Sim: space, rocks, ship, shots, explosions, and the camera behind.

const SUN := Vector3(-0.62, 0.38, 0.52)      # towards the sun, from anywhere
const HEAT := Color(1.0, 0.42, 0.14)
const GOLD := Color(1.0, 0.72, 0.15)
const GREEN := Color(0.2, 1.0, 0.5)
const DUST := 1100

var camera := Camera3D.new()
var ship := Node3D.new()
var shake := 0.0
var gentle := 1.0            # the setting: how much of the shaking is shown
var jolt := 0.0
var title := false
var zoom := 1.0              # below 1 brings the camera closer, for pictures

var _rocks: Array[MultiMesh] = []
var _steel := MultiMesh.new()
var _steel_mat: ShaderMaterial
var _bolts := MultiMesh.new()
var _tails := MultiMesh.new()
var _dust: ShaderMaterial
var _flame: MeshInstance3D
var _flame_mat: ShaderMaterial
var _core: MeshInstance3D
var _core_mat: ShaderMaterial
var _parts: Array[MeshInstance3D] = []     # of the ship: body, engine, wings
var _lamps: Array[ShaderMaterial] = []
var _smoke: GPUParticles3D
var _shorts: GPUParticles3D
var _burnt := 0.0
var _torn := -1.0            # seconds since the ship broke up
var _engine_light := OmniLight3D.new()
var _ship_mat: ShaderMaterial
var _muzzle: MeshInstance3D
var _muzzle_left := 0.0
var _blasts: Array[Blast] = []
var _pickups: Array[Node3D] = []
var _raiders: Array[Node3D] = []
var _stars: Array[MeshInstance3D] = []
var _trails: Array[Dictionary] = []      # of shots that curve round a star
var _trail_mesh := ImmediateMesh.new()
var _raider_mat: ShaderMaterial
var _slugs := MultiMesh.new()
var _waves: Array[MeshInstance3D] = []
var _later: Array[Dictionary] = []      # explosions still to come
var flash := 0.0
var _air_mat: ShaderMaterial
var _ring_mat: ShaderMaterial
var _ball: MeshInstance3D
var _ring: MeshInstance3D
var world: Worlds.World
var arriving := -1.0         # seconds since the planet was reached
var veil := 0.0              # how much bright air hides everything
var _plasma: MeshInstance3D
var _plasma_mat: ShaderMaterial
var _sway := Vector3.ZERO        # the ship is thrown first, the camera follows
var _roll := 0.0
var _roll_speed := 0.0
var _planet := Node3D.new()
var _cam_basis := Basis.IDENTITY
var _bank := 0.0
var _clock := 0.0
var _env: Environment
var _sun := DirectionalLight3D.new()
var _planet_mat: ShaderMaterial
var _station: StationView
var _indoors := 0.0
var orbit := 0.0             # for pictures: look at the ship from another side
var glare := 0.0             # how much of the sun shines into the lens
var sun_at := Vector2.ZERO   # where it is on the screen, 0-1
var _far: Far
var _back := 0.0             # how far the camera has pulled back from a crash

func _ready() -> void:
	_make_space()
	var rock_mat := _shader("rock")
	rock_mat.set_shader_parameter("stone", Boulder.stone())
	for kind: Array in Boulder.make_all():
		for mesh: ArrayMesh in kind:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = mesh
			mm.instance_count = 200
			mm.visible_instance_count = 0
			_rocks.append(mm)
			_place(mm, rock_mat)
	_steel_mat = _shader("steel")
	_steel.transform_format = MultiMesh.TRANSFORM_3D
	_steel.use_custom_data = true
	var round_ := SphereMesh.new()
	round_.radius = 1.0
	round_.height = 2.0
	round_.radial_segments = 48
	round_.rings = 24
	_steel.mesh = round_
	_steel.instance_count = 240
	_steel.visible_instance_count = 0
	_place(_steel, _steel_mat)
	_tails.transform_format = MultiMesh.TRANSFORM_3D
	_tails.use_custom_data = true
	_tails.mesh = Shapes.cone()
	_tails.instance_count = 48
	_tails.visible_instance_count = 0
	var dusty := _shader("flame")
	dusty.set_shader_parameter("color", Color(0.45, 0.6, 1.0))
	dusty.set_shader_parameter("power", 0.42)
	dusty.set_shader_parameter("instanced", true)
	_place(_tails, dusty)
	_make_ship()
	_bolts.transform_format = MultiMesh.TRANSFORM_3D
	var bolt := BoxMesh.new()
	bolt.size = Vector3(0.24, 0.24, 1.0)
	_bolts.mesh = bolt
	_bolts.instance_count = 64
	_bolts.visible_instance_count = 0
	_place(_bolts, _shader("bolt"))
	_slugs.transform_format = MultiMesh.TRANSFORM_3D
	var slug := SphereMesh.new()
	slug.radius = 1.7
	slug.height = 3.4
	slug.radial_segments = 16
	slug.rings = 8
	_slugs.mesh = slug
	_slugs.instance_count = 64
	_slugs.visible_instance_count = 0
	_place(_slugs, _shader("slug"))
	var ribbon := _mesh(_trail_mesh, _shader("trail"), self)
	ribbon.custom_aabb = AABB(Vector3.ONE * -40000.0, Vector3.ONE * 80000.0)
	(ribbon.material_override as ShaderMaterial).render_priority = 1
	_raider_mat = _shader("ship")
	_raider_mat.set_shader_parameter("trim", Color(1.0, 0.16, 0.06))
	_raider_mat.set_shader_parameter("heat", 1.0)
	_raider_mat.set_shader_parameter("power", 1.6)
	var shard := Shapes.rock(99, 8)
	var stone := _edges(Color(0.055, 0.05, 0.055), Color(1.0, 0.42, 0.10), 0.03, 0.5)
	stone.set_shader_parameter("cooling", true)
	shard.surface_set_material(0, stone)
	var clouds := FastNoiseLite.new()
	clouds.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	clouds.frequency = 0.018
	clouds.fractal_octaves = 4
	var img := clouds.get_seamless_image(256, 256)
	img.generate_mipmaps()
	var fire := _shader("fire")
	var clouds_map := ImageTexture.create_from_image(img)
	for m in [fire, _smoke.material_override, _plasma_mat]:
		(m as ShaderMaterial).set_shader_parameter("noise_map", clouds_map)
	var spark := _shader("spark")
	for i in 30:
		var b := Blast.new(shard, fire, spark)
		_blasts.append(b)
		add_child(b)
	add_child(camera)
	camera.far = 34000.0
	camera.near = 0.3
	camera.current = true

func _shader(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % file)
	return m

func _edges(base: Color, edge: Color, width: float, power: float) -> ShaderMaterial:
	var m := _shader("edge")
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("edge", edge)
	m.set_shader_parameter("edge_width", width)
	m.set_shader_parameter("edge_power", power)
	return m

func _place(mm: MultiMesh, mat: Material) -> void:
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3.ONE * -40000.0, Vector3.ONE * 80000.0)
	add_child(n)

func _mesh(mesh: Mesh, mat: Material, parent: Node) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m

func _make_space() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = Sky.new()
	_env.sky.sky_material = _shader("sky")
	_env.sky.radiance_size = Sky.RADIANCE_SIZE_64
	_env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.25, 0.32, 0.6)
	_env.ambient_light_energy = 0.55
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.glow_enabled = true
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	_env.glow_intensity = 0.55
	_env.glow_bloom = 0.0
	_env.glow_hdr_threshold = 0.9
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	var sun := _sun
	sun.light_cull_mask = 1      # the tunnel is on layer 2
	sun.light_color = Color(1.0, 0.9, 0.78)
	sun.light_energy = 3.4
	sun.look_at_from_position(Vector3.ZERO, -SUN)
	add_child(sun)
	# The planet, its air and its rings.
	add_child(_planet)
	var ball := SphereMesh.new()
	ball.radial_segments = 256
	ball.rings = 128
	ball.radius = 1.0
	ball.height = 2.0
	var noise := Worlds.noise()
	_planet_mat = _shader("planet")
	_air_mat = _shader("air")
	_ring_mat = _shader("ring")
	for m: ShaderMaterial in [_planet_mat, _air_mat, _ring_mat]:
		m.set_shader_parameter("sun", SUN.normalized())
		m.set_shader_parameter("noise_map", noise)
	_ball = _mesh(ball, _planet_mat, _planet)
	_mesh(ball, _air_mat, _planet).scale = Vector3.ONE * 1.10
	_ring = _mesh(Shapes.ring(1.42, 2.35), _ring_mat, _planet)
	_ring.rotation = Vector3(0.36, 0, 0.42)
	_far = Far.new(_shader, _edges, noise, SUN.normalized())
	add_child(_far)
	# Dust.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var quad := QuadMesh.new()
	mm.mesh = quad
	mm.instance_count = DUST
	for i in DUST:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(randf(), randf(), randf(), pow(randf(), 2.0)))
	_dust = _shader("dust")
	_place(mm, _dust)

func _make_ship() -> void:
	add_child(ship)
	_ship_mat = _shader("ship")
	for i in 4:
		_parts.append(_mesh(Shapes.ship(i), _ship_mat, ship))
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.01, 0.03, 0.05)
	glass.roughness = 0.08
	glass.metallic = 0.6
	glass.rim_enabled = true
	glass.emission_enabled = true
	glass.emission = Color(0.02, 0.14, 0.20)
	_mesh(Shapes.canopy(), glass, _parts[0])
	# Wingtip lights, red and green as on any craft, and a white one on the tail.
	for k: Array in [[Vector3(-2.1, -0.12, 2.0), Color(1.0, 0.12, 0.10), 2], [Vector3(2.1, -0.12, 2.0), Color(0.15, 1.0, 0.35), 3], [Vector3(0, 0.88, 2.3), Color(0.9, 0.95, 1.0), 0]]:
		var lamp := _shader("glow")
		lamp.set_shader_parameter("color", k[1])
		var spot := _mesh(QuadMesh.new(), lamp, _parts[k[2]])
		spot.position = k[0]
		spot.scale = Vector3.ONE * (0.42 if k[2] else 0.9)
		_lamps.append(lamp)
	_smoke = _trail(30, 0.7, load("res://shaders/fire.gdshader"))
	_shorts = _trail(14, 0.35, load("res://shaders/spark.gdshader"))
	_plasma_mat = _shader("plasma")
	_plasma = _mesh(Shapes.bell(), _plasma_mat, ship)
	_plasma.position = Vector3(0, 0, -5.2)
	_plasma.scale = Vector3(3.6, 2.6, 11.0)
	_flame_mat = _shader("flame")
	_flame_mat.set_shader_parameter("knots", 1.0)
	_core_mat = _shader("flame")
	_core_mat.set_shader_parameter("knots", 1.0)
	_core_mat.set_shader_parameter("color", Color(0.55, 0.85, 1.0))
	var cone := Shapes.cone()
	_flame = _mesh(cone, _flame_mat, ship)
	_flame.position = Vector3(0, 0, 3.35)
	_core = _mesh(cone, _core_mat, ship)
	_core.position = Vector3(0, 0, 2.9)
	_engine_light.position = Vector3(0, 0.6, 3.6)
	_engine_light.light_color = Color(0.3, 0.8, 1.0)
	_engine_light.omni_range = 9.0
	ship.add_child(_engine_light)
	var g := _shader("glow")
	g.set_shader_parameter("color", Color(0.4, 0.9, 1.0))
	_muzzle = _mesh(QuadMesh.new(), g, self)

## Smoke or sparks from a damaged hull, carried along with the ship.
func _trail(count: int, seconds: float, shader: Shader) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = count
	p.lifetime = seconds
	p.emitting = false
	p.local_coords = true
	p.fixed_fps = 0
	p.visibility_aabb = AABB(Vector3.ONE * -40.0, Vector3.ONE * 80.0)
	var m := ParticleProcessMaterial.new()
	m.gravity = Vector3.ZERO
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	p.process_material = m
	var mat := ShaderMaterial.new()
	mat.shader = shader
	p.material_override = mat
	p.position = Vector3(0.5, 0.6, 1.9)
	if shader.resource_path.contains("spark"):
		m.emission_sphere_radius = 0.5
		m.spread = 70.0
		m.direction = Vector3(0, 0.6, 1)
		m.initial_velocity_min = 6.0
		m.initial_velocity_max = 20.0
		m.particle_flag_align_y = true
		m.scale_min = 0.2
		m.scale_max = 0.45
		p.explosiveness = 0.8
		var box := BoxMesh.new()
		box.size = Vector3(0.09, 1.5, 0.09)
		p.draw_pass_1 = box
		mat.set_shader_parameter("close", 4.0)
	else:
		m.emission_sphere_radius = 0.2
		m.spread = 7.0
		m.direction = Vector3(0, 0.12, 1)
		m.initial_velocity_min = 9.0
		m.initial_velocity_max = 14.0
		m.scale_min = 0.5
		m.scale_max = 1.3
		mat.set_shader_parameter("cold", 0.75)
		p.draw_pass_1 = QuadMesh.new()
		mat.set_shader_parameter("close", 3.0)
	ship.add_child(p)
	return p

func _wear(w: Worlds.World) -> void:
	world = w
	for k: String in ["kind", "a", "b", "c", "d", "clouds"]:
		_planet_mat.set_shader_parameter(k, w.get(k))
	for m: ShaderMaterial in [_planet_mat, _air_mat]:
		m.set_shader_parameter("air", w.air)
		m.set_shader_parameter("thick", w.thick)
	_ring.visible = w.ring != Color.BLACK
	_ring_mat.set_shader_parameter("tint", w.ring)
	_plasma_mat.set_shader_parameter("color", w.air.lerp(Color(1.0, 0.45, 0.15), 0.6))
	var sky := _env.sky.sky_material as ShaderMaterial
	sky.set_shader_parameter("tint_a", w.sky_a)
	sky.set_shader_parameter("tint_b", w.sky_b)
	var plain := {where = Vector3.ZERO, grain = 2.1, gas = 1.0, threads = 0.0, band = 0.0, band_axis = Vector3.UP, band_tint = Color.WHITE, galaxy = Vector3.ZERO}
	for k: String in plain:
		sky.set_shader_parameter(k, w.sky.get(k, plain[k]))
	sky.set_shader_parameter("sun_tint", w.sun)
	_steel_mat.set_shader_parameter("sky_a", w.sky_a)
	_steel_mat.set_shader_parameter("sky_b", w.sky_b)
	_sun.light_color = w.sun.lerp(Color.WHITE, 0.3)
	_far.begin(w, _planet.position.normalized())

## Reaching the planet: first the ship dives into the air, then, hidden by its
## glare, the picture cuts to a glide low over the ground at sunrise.
const CUT := 1.7
func _show_arrival(s: Sim, real: float) -> void:
	arriving += real
	var t := arriving
	if t < CUT:
		veil = pow(smoothstep(0.35, CUT - 0.1, t), 2.0)
		shake = maxf(shake, 0.25 + 0.55 * smoothstep(0.0, CUT, t))
		_plasma_mat.set_shader_parameter("power", smoothstep(0.0, 0.8, t))
		return
	t -= CUT
	veil = 1.0 - smoothstep(0.0, 1.5, t)
	_plasma_mat.set_shader_parameter("power", 0.7 * (1.0 - smoothstep(0.3, 2.2, t)))
	shake = maxf(shake, 0.30 * (1.0 - smoothstep(0.0, 2.0, t)))
	# Up is away from the planet; the sun comes up over the edge ahead.
	var r := s.planet_r
	var high := r * 0.0085
	var sun := SUN.normalized()
	var side := sun.cross(Vector3.UP).normalized()
	var w := side.cross(sun)
	var dip := acos(r / (r + high))
	var climb := 1.0 - exp(-t / 7.0)
	var a := -dip + deg_to_rad(1.0 + 26.0 * climb)
	var up := sun * sin(a) + w * cos(a)
	var ahead := sun * cos(a) - w * sin(a)
	var level := Basis(-side if ahead.cross(up).dot(-side) > 0.0 else side, up, -ahead)
	var at := s.planet_pos + up * (r + high)
	ship.transform = Transform3D(level * Basis.from_euler(Vector3(-0.03, 0.30, 0.16 * sin(t * 0.5) - 0.10)), at)
	# The ground slides by underneath.
	_planet.rotation = Vector3.ZERO
	_planet.rotate(w, world.turn)      # the part worth seeing
	# The ground turns along under the ship, or it would race past.
	_planet.rotate(w.cross(sun), world.tip + deg_to_rad(26.0 * climb) * 0.8)
	camera.fov = 58.0
	var ease_ := 1.0 - exp(-t / 4.0)
	var off := Vector3(5.0, 1.6, 9.0).lerp(Vector3(9.0, 5.0, 21.0), ease_)
	var wob := Vector3(sin(_clock * 41.0), sin(_clock * 53.0 + 1.0), 0) * shake * shake * gentle * 0.6
	camera.position = at + level * (off + wob)
	camera.basis = level * Basis.from_euler(Vector3(-0.17, 0.26, 0.0))

## Starts showing a new flight.
func begin(s: Sim) -> void:
	_cam_basis = s.basis()
	_bank = 0.0
	shake = 0.0
	ship.visible = true
	_torn = -1.0
	_burnt = 0.0
	for p in _parts:
		p.transform = Transform3D.IDENTITY
	_planet.position = s.planet_pos
	_planet.scale = Vector3.ONE * s.planet_r
	_wear(Worlds.of(s.world))
	arriving = -1.0
	veil = 0.0
	_planet.rotation = Vector3.ZERO
	_ball.rotation = Vector3(0.25, 0.0, 0.2)
	if _station:
		_station.queue_free()
		_station = null
	_indoors = 0.0
	_back = 0.0
	if s.station:
		_station = StationView.new(s.station, _edges, _shader)
		add_child(_station)
	for p in _pickups:
		p.queue_free()
	_pickups.clear()
	_later.clear()
	_trails.clear()
	_sway = Vector3.ZERO
	_roll = 0.0
	_roll_speed = 0.0
	flash = 0.0

func show_events(s: Sim) -> void:
	for e in s.events:
		match e.t:
			"shot":
				_muzzle_left = 0.05
				_muzzle.position = e.pos
				shake = maxf(shake, 0.10)
			"chip":
				_blast(e.pos, 0.9, Vector3.ZERO, HEAT)
			"jump":
				begin(s)
				flash = 1.3
				shake = 1.0
			"swing":
				flash = maxf(flash, 0.35 + 0.3 * e.close)
				shake = maxf(shake, 0.6)
			"raider_down":
				_blast(e.pos, 10.0, e.vel * 0.5, HEAT)
				for i in 4:
					_later.append({in_ = 0.06 + i * 0.09, pos = e.pos + e.vel * 0.05 * i + Vector3(randfn(0, 5), randfn(0, 5), randfn(0, 5)), r = randf_range(3.0, 5.5), vel = e.vel * 0.6})
				shake = maxf(shake, clampf(90.0 / maxf(60.0, e.pos.distance_to(s.pos)), 0.1, 0.9))
			"flyby":
				shake = maxf(shake, 0.35)
			"spark":
				_blast(e.pos, 1.2, Vector3.ZERO, Color(1.0, 0.85, 0.55))
			"boom":
				_blast(e.pos, e.r, e.vel, GOLD if e.kind == Sim.FUEL_ROCK else HEAT)
				shake = maxf(shake, clampf(e.r * 9.0 / maxf(20.0, e.pos.distance_to(s.pos)), 0.0, 0.7))
			"fuel_boom":
				# One huge fireball, then smaller ones thrown out of it.
				_blast(e.pos, 17.0, Vector3.ZERO, GOLD)
				_blast(e.pos, 9.0, Vector3.ZERO, Color(1.0, 0.95, 0.8))
				for i in 9:
					var out := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized()
					_later.append({in_ = 0.05 + i * 0.055, pos = e.pos + out * randf_range(12.0, 24.0 + i * 5.0), r = randf_range(3.5, 7.5), vel = out * 30.0})
				var near := clampf(300.0 / maxf(60.0, e.pos.distance_to(s.pos)), 0.35, 1.3)
				shake = maxf(shake, near)
				flash = maxf(flash, minf(1.0, near))
			"shoved":
				shake = maxf(shake, 0.35 + e.force * 0.8)
				_roll_speed -= signf(e.side) * e.force * 13.0
			"scrape":
				_blast(e.pos, 0.5, s.velocity() * 0.5, GOLD)
			"door":
				_blast(e.pos, 9.0, Vector3.ZERO, Color(1.0, 0.3, 0.3))
				shake = maxf(shake, 0.4)
			"through":
				flash = 1.0
				shake = maxf(shake, 0.5)
			"arrived":
				arriving = 0.0
			"near":
				shake = maxf(shake, 0.28)
			"hit":
				shake = 1.0
				jolt = -signf(e.side) * 0.22
				_blast(e.pos, 1.6, s.velocity() * 0.9, Color(0.5, 0.9, 1.0))
			"pickup":
				_blast(e.pos, 1.3, s.velocity(), GOLD if e.kind == Sim.FUEL else GREEN)
			"lost":
				if s.hull <= 0.0:
					ship.visible = true
					_torn = 0.0
					# Against a gate, blow up on this side of it.
					var at: Vector3 = e.pos - s.forward() * (12.0 if s.crashed >= 0 else 0.0)
					for i in 4:
						_blast(at + Vector3(randfn(0, 2), randfn(0, 2), randfn(0, 2)), 3.0 + i * 2.0, s.velocity() * (0.25 if s.crashed < 0 else -0.05), HEAT)
					shake = 1.4

func _blast(at: Vector3, r: float, drift: Vector3, tint: Color) -> void:
	var pick := _blasts[0]
	for b in _blasts:
		if b.busy() > pick.busy():
			pick = b
	# A few lights are enough; every one more costs time in a chain of blasts.
	var lit := _blasts.filter(func(b): return b.shines()).size() < 5
	pick.fire(at, r, drift, tint, r > 1.5 and (tint == HEAT or tint == GOLD), lit)

## `dt` is game time (it slows on big hits), `real` is the clock on the wall.
func step(s: Sim, dt: float, real: float) -> void:
	_clock += dt
	_show_rocks(s)
	_show_pickups(s)
	_show_bolts(s)
	_show_raiders(s)
	flash = maxf(0.0, flash - real * 2.6)
	for i in range(_later.size() - 1, -1, -1):
		var l := _later[i]
		l.in_ -= dt
		if l.in_ <= 0.0:
			_blast(l.pos, l.r, l.vel, HEAT if i % 2 else GOLD)
			_later.remove_at(i)
	_show_waves(s)
	for b in _blasts:
		b.step(dt)
	_show_ship(s, dt)
	_show_camera(s, dt, real)
	_show_stars(s)
	_show_trails(s, dt)
	_planet_mat.set_shader_parameter("turned", _clock * 0.004)
	if arriving >= 0.0:
		_show_arrival(s, real)
	_plasma.visible = arriving >= 0.0 and arriving < CUT + 2.2
	_far.step(dt, camera.position)
	_show_glare(s, real)
	if _station:
		_station.step(s, dt, camera.position)
	# The sun doesn't shine through the station's walls.
	_indoors = move_toward(_indoors, 1.0 if s.inside else 0.0, dt * 3.0)
	_sun.light_energy = 3.4 * (1.0 - _indoors)
	_env.ambient_light_energy = lerpf(0.55, 0.40, _indoors)

## The sun dazzles only while nothing is in front of it.
func _show_glare(s: Sim, real: float) -> void:
	var to := SUN.normalized()
	var want := 0.0
	if to.dot(-camera.global_basis.z) > 0.1 and not s.inside:
		sun_at = camera.unproject_position(camera.position + to * 1000.0) / get_viewport().get_visible_rect().size
		want = sun_seen(camera.position, to, s, arriving >= CUT)
		# Fades as it leaves the picture.
		var out := maxf(absf(sun_at.x - 0.5), absf(sun_at.y - 0.5)) - 0.5
		want *= 1.0 - smoothstep(0.0, 0.22, out)
		if arriving >= CUT:
			want *= 0.6      # the air is bright enough already
	glare = lerpf(glare, want, 1.0 - exp(-real * 16.0))

static func sun_seen(eye: Vector3, to: Vector3, s: Sim, landed: bool) -> float:
	var seen := _past(eye, to, s.planet_pos, s.planet_r)
	if not landed:
		for r in s.rocks:
			if seen > 0.0:
				seen = minf(seen, _past(eye, to, r.pos, r.r))
	return seen

## 1 when a ball leaves the sun free, 0 when it covers it.
static func _past(eye: Vector3, to: Vector3, at: Vector3, r: float) -> float:
	var off := at - eye
	var far := off.length()
	if off.dot(to) <= 0.0 or far <= r:
		return 1.0
	return smoothstep(-0.018, 0.018, off.angle_to(to) - asin(r / far))

## In the tunnel only the rocks beyond its ends can be seen.
static func hidden_by_walls(s: Sim, r: Sim.Rock) -> bool:
	if not s.inside:
		return false
	var at := s.station.along(r.pos)
	return at > -Station.MOUTH and at < Station.LONG

func _show_rocks(s: Sim) -> void:
	var used := PackedInt32Array()
	used.resize(_rocks.size())
	var tails := 0
	var steels := 0
	for r in (s.rocks if arriving < CUT else ([] as Array[Sim.Rock])):
		# How big it looks decides how fine it is drawn.
		var looks := r.pos.distance_to(camera.position) / r.r
		var set_ := (r.shape % Boulder.KINDS) * 3 + (0 if looks < 16.0 else (1 if looks < 45.0 else 2))
		var n := steels if r.kind == Sim.STEEL else used[set_]
		# Never let a rock swallow the camera.
		# It turns see-through as it gets close, so it never blinks out or in.
		var clear := near_fade(r.pos.distance_to(camera.position), r.r)
		if clear <= 0.0:
			continue
		if n >= (240 if r.kind == Sim.STEEL else 200) or hidden_by_walls(s, r):
			continue
		# New rocks fade in at their full size. Growing would look like rushing
		# closer, and the end of it like braking.
		var seen := smoothstep(0.0, 1.0, r.age / 1.1 + (1.0 if r.piece or r.age >= s.time - 0.02 else 0.0))
		if r.kind == Sim.STEEL:
			steels += 1
			_steel.set_instance_transform(n, Transform3D(Basis(r.axis, r.turned).scaled(Vector3.ONE * r.r), r.pos))
			_steel.set_instance_custom_data(n, Color(r.heat, 0.0, fmod(r.id * 0.618, 1.0), seen if clear >= 1.0 else -clear))
			continue
		used[set_] = n + 1
		if r.tail and tails < 48:
			var along := Basis.looking_at(r.vel, Vector3.UP if absf(r.vel.normalized().y) < 0.99 else Vector3.RIGHT)
			_tails.set_instance_transform(tails, Transform3D(along, r.pos).scaled_local(Vector3(r.r * 0.85, r.r * 0.85, 14.0 + r.r * 9.0)))
			_tails.set_instance_custom_data(tails, Color(seen, 0, 0, 0))
			tails += 1
		_rocks[set_].set_instance_transform(n, rock_place(r, s.time))
		_rocks[set_].set_instance_custom_data(n, Color(r.heat, r.flash, (1.0 if r.kind == Sim.FUEL_ROCK else 0.0) + fmod(r.id * 0.618, 1.0) * 0.98, seen if clear >= 1.0 else -clear))
	for i in _rocks.size():
		_rocks[i].visible_instance_count = used[i]
	_tails.visible_instance_count = tails
	_steel.visible_instance_count = steels

## 0 when the camera would be inside a rock, 1 when it is well clear of it.
static func near_fade(far: float, r: float) -> float:
	return smoothstep(r * 1.2 + 1.0, r * 1.2 + 1.0 + maxf(9.0, r * 0.6), far)

static func rock_place(r: Sim.Rock, time: float) -> Transform3D:
	return Transform3D(Basis(r.axis, r.spin * time).scaled(Vector3.ONE * r.r * 1.12), r.pos)

func _show_pickups(s: Sim) -> void:
	while _pickups.size() < s.pickups.size():
		var n := Node3D.new()
		add_child(n)
		var body := _mesh(Shapes.can(), _edges(Color(0.08, 0.07, 0.05), GOLD, 0.06, 2.4), n)
		(body.material_override as ShaderMaterial).set_shader_parameter("fade_to", 1500.0)
		var g := _shader("glow")
		var q := QuadMesh.new()
		q.size = Vector2.ONE * 22.0
		_mesh(q, g, n)
		_pickups.append(n)
	for i in _pickups.size():
		var n := _pickups[i]
		n.visible = i < s.pickups.size()
		if not n.visible:
			continue
		var p := s.pickups[i]
		var tint := GOLD if p.kind == Sim.FUEL else GREEN
		n.position = p.pos
		var body := n.get_child(0) as MeshInstance3D
		body.rotation = Vector3(p.age * 1.1, p.age * 1.7, 0)
		body.scale = Vector3.ONE * 1.5
		(body.material_override as ShaderMaterial).set_shader_parameter("edge", tint)
		var glow := (n.get_child(1) as MeshInstance3D).material_override as ShaderMaterial
		glow.set_shader_parameter("color", tint)
		glow.set_shader_parameter("power", (0.75 + 0.35 * sin(p.age * 6.0)) * minf(1.0, p.age))

func _show_waves(s: Sim) -> void:
	while _waves.size() < s.waves.size():
		var ball := SphereMesh.new()
		ball.radius = 1.0
		ball.height = 2.0
		_waves.append(_mesh(ball, _shader("wave"), self))
	for i in _waves.size():
		_waves[i].visible = i < s.waves.size()
		if _waves[i].visible:
			var w := s.waves[i]
			_waves[i].position = w.pos
			_waves[i].scale = Vector3.ONE * maxf(0.1, w.r)
			(_waves[i].material_override as ShaderMaterial).set_shader_parameter("power", pow(maxf(0.0, 1.0 - w.r / Sim.WAVE_R), 0.8) * 1.6 + 0.16 * (1.0 - w.r / Sim.PUSH_R))

func _show_stars(s: Sim) -> void:
	while _stars.size() < s.stars.size():
		var q := QuadMesh.new()
		q.size = Vector2.ONE * 12.0      # as WIDE in the shader
		_stars.append(_mesh(q, _shader("star"), self))
	for i in _stars.size():
		var n := _stars[i]
		n.visible = i < s.stars.size() and arriving < CUT
		if not n.visible:
			continue
		var k := s.stars[i]
		n.transform = Transform3D(camera.basis.scaled(Vector3.ONE * k.r), k.pos)
		var a := camera.basis.inverse() * k.axis
		var m := n.material_override as ShaderMaterial
		m.set_shader_parameter("roll", atan2(a.x, a.y))
		m.set_shader_parameter("tilt", a.z)
		m.set_shader_parameter("there", smoothstep(0.0, 1.2, k.age))
	if not s.over():
		shake = maxf(shake, s.near_star * s.near_star * 0.62)

## Near a dead star shots leave a glowing trail, so that the curve can be seen.
func _show_trails(s: Sim, dt: float) -> void:
	_trail_mesh.clear_surfaces()
	if s.stars.is_empty() and _trails.is_empty():
		return
	var known := {}
	for t in _trails:
		known[t.shot] = t
		t.left -= dt
	for shot: RefCounted in (s.bolts as Array) + (s.slugs as Array):
		var at: Vector3 = shot.pos
		if not s.stars.any(func(k: Sim.Star) -> bool: return k.pos.distance_squared_to(at) < 230400.0):
			continue
		if not known.has(shot):
			known[shot] = {shot = shot, points = PackedVector3Array(), left = 0.0, hue = Color(0.25, 0.8, 1.0) if shot is Sim.Bolt else Color(1.0, 0.15, 0.05)}
			_trails.append(known[shot])
		var points: PackedVector3Array = known[shot].points
		points.append(at)
		if points.size() > 34:
			points.remove_at(0)
		known[shot].points = points
		known[shot].left = 0.45
	_trails = _trails.filter(func(t: Dictionary) -> bool: return t.left > 0.0)
	for t in _trails:
		var points: PackedVector3Array = t.points
		if points.size() < 2:
			continue
		_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in points.size():
			var along := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
			var to := points[i] - camera.position
			var side := along.cross(to).normalized() * clampf(to.length() * 0.0045, 0.3, 4.0)
			var a: float = float(i) / points.size() * minf(1.0, t.left / 0.4)
			# The hole hides what is behind it.
			for k in s.stars:
				var d := k.pos - camera.position
				if to.length() > d.length() and to.angle_to(d) < asin(minf(1.0, k.r * 1.05 / d.length())):
					a = 0.0
			for y in 2:
				_trail_mesh.surface_set_color(Color(t.hue, a))
				_trail_mesh.surface_set_uv(Vector2(0, y))
				_trail_mesh.surface_add_vertex(points[i] + side * (y * 2.0 - 1.0))
		_trail_mesh.surface_end()

func _show_raiders(s: Sim) -> void:
	while _raiders.size() < s.raiders.size():
		var n := Node3D.new()
		add_child(n)
		_mesh(Shapes.raider(), _raider_mat, n)
		var flame := _shader("flame")
		flame.set_shader_parameter("color", Color(1.0, 0.28, 0.08))
		for side: float in [-1.0, 1.0]:
			var f := _mesh(Shapes.cone(), flame, n)
			f.position = Vector3(side * 0.42, 0, 2.45)
			f.scale = Vector3(0.26, 0.24, 5.0)
		var g := _shader("glow")
		g.set_shader_parameter("color", Color(1.0, 0.35, 0.10))
		_mesh(QuadMesh.new(), g, n).position = Vector3(0, 0, -3.4)
		_raiders.append(n)
	for i in _raiders.size():
		var n := _raiders[i]
		n.visible = i < s.raiders.size() and arriving < CUT
		if not n.visible:
			continue
		var r := s.raiders[i]
		# Leans into its curve, and rolls a little on the way past.
		var way := r.vel.normalized()
		var up := (camera.basis.y + r.bend * 0.10).normalized()
		var b := Basis.looking_at(way, up if absf(way.dot(up)) < 0.98 else camera.basis.x) * Basis(Vector3.BACK, sin(r.age * 0.9 + r.id) * 0.35)
		n.transform = Transform3D(b.scaled(Vector3.ONE * 4.6 * smoothstep(0.0, 0.3, r.age)), r.pos)
		var glow := n.get_child(3) as MeshInstance3D
		var c := maxf(r.charge, 1.0 if r.left > 0 else 0.0)
		glow.visible = c > 0.0
		glow.scale = Vector3.ONE * (1.0 + 5.0 * c + randf_range(0.0, 0.8))
	var n := mini(s.slugs.size(), 64)
	for i in n:
		var k := s.slugs[i]
		var t := Transform3D(Basis.looking_at(k.vel, Vector3.UP if absf(k.vel.normalized().y) < 0.99 else Vector3.RIGHT), k.pos)
		# Thinner close by, or one passing the camera would fill the picture.
		var near := clampf(k.pos.distance_to(camera.position) / 160.0, 0.12, 1.0)
		_slugs.set_instance_transform(i, t.scaled_local(Vector3(near, near, 1.0 + 3.0 * near)))
	_slugs.visible_instance_count = n if arriving < CUT else 0

func _show_bolts(s: Sim) -> void:
	var n := mini(s.bolts.size(), 64)
	for i in n:
		var b := s.bolts[i]
		var far := minf(1.0, (Sim.BOLT_LIFE - b.life) * 22.0)
		var t := Transform3D(Basis.looking_at(b.vel, Vector3.UP if absf(b.vel.normalized().y) < 0.99 else Vector3.RIGHT), b.pos)
		_bolts.set_instance_transform(i, t.scaled_local(Vector3(1, 1, 3.0 + 13.0 * far)))
	_bolts.visible_instance_count = n
	_muzzle_left = maxf(0.0, _muzzle_left - 0.016)
	_muzzle.visible = _muzzle_left > 0.0 and ship.visible
	_muzzle.scale = Vector3.ONE * randf_range(2.0, 3.2)

func _show_ship(s: Sim, dt: float) -> void:
	_bank = lerpf(_bank, -s.turn.x * 0.62, 1.0 - exp(-dt * 8.0))
	# After a shove the ship rocks from side to side until it steadies.
	_roll_speed += (-_roll * 42.0 - _roll_speed * 3.6) * dt
	_roll += _roll_speed * dt
	_sway = _sway.lerp(s.push * 0.075, 1.0 - exp(-dt * 9.0))
	jolt = lerpf(jolt, 0.0, 1.0 - exp(-dt * 5.0))
	var b := s.basis() * Basis.from_euler(Vector3(s.turn.y * 0.12, -s.turn.x * 0.10, _bank + jolt * 3.0 + _roll))
	ship.transform = Transform3D(b, s.pos)
	# Blink while a hit can't hurt.
	if not s.over():
		ship.visible = s.safe <= 0.0 or fmod(s.time, 0.12) < 0.08
	var dry := s.state == Sim.DRIFTING or (s.state == Sim.LOST and s.fuel <= 0.0)
	var sputter := 1.0
	if s.fuel < 12.0 and randf() < 0.25:
		sputter = 0.2
	var push := 0.0 if dry else remap(s.speed, Sim.BRAKE, Sim.BOOST, 0.55, 2.3) * sputter
	if _torn >= 0.0:
		push = 0.0
	_flame.scale = Vector3(0.56, 0.53, maxf(0.01, push * 5.2 + sin(_clock * 71.0) * 0.15))
	_flame.visible = push > 0.0
	_flame_mat.set_shader_parameter("power", 0.55 + push * 0.4)
	_core.scale = Vector3(0.30, 0.28, maxf(0.01, push * 2.4 + sin(_clock * 57.0) * 0.12))
	_core.visible = push > 0.0
	_core_mat.set_shader_parameter("power", 0.5 + push * 0.4)
	_ship_mat.set_shader_parameter("heat", push * 0.75)
	_burnt = lerpf(_burnt, 1.0 - s.hull / 100.0, 1.0 - exp(-dt * 5.0))
	_ship_mat.set_shader_parameter("damage", _burnt)
	var beat := fmod(_clock, 1.2)
	_lamps[0].set_shader_parameter("power", 1.6)
	_lamps[1].set_shader_parameter("power", 1.6)
	_lamps[2].set_shader_parameter("power", 5.0 if beat < 0.06 or (beat > 0.18 and beat < 0.24) else 0.0)
	_smoke.emitting = s.hull < 55.0 and _torn < 0.0
	_shorts.emitting = s.hull < 35.0 and _torn < 0.0 and fmod(_clock, 0.9) < 0.4
	if _torn >= 0.0:
		_tear(s, dt)
	_engine_light.light_energy = push * 1.4
	_ship_mat.set_shader_parameter("power", 0.2 if dry else 1.0)

## The ship's parts fly apart, spinning.
func _tear(s: Sim, dt: float) -> void:
	_torn += dt
	# Against a gate they bounce back; in space they keep some of their speed.
	var along := 16.0 if s.crashed >= 0 else -30.0
	for i in 4:
		var way: Vector3 = [Vector3(0.5, 3.0, -4.0), Vector3(-1.0, -2.0, 6.0), Vector3(-10.0, 1.5, 0.0), Vector3(10.0, 3.5, 1.0)][i]
		var spin: Vector3 = [Vector3(1.1, 0.5, 2.0), Vector3(-1.6, 0.9, 0.7), Vector3(0.8, -1.4, 4.2), Vector3(-0.6, 1.2, -4.8)][i]
		_parts[i].position = (way + Vector3(0, 0, along)) * _torn
		_parts[i].rotation = spin * _torn

func _show_camera(s: Sim, dt: float, real: float) -> void:
	_cam_basis = _cam_basis.orthonormalized().slerp(s.basis(), 1.0 - exp(-dt * 6.5))
	var rush := clampf((s.speed - Sim.CRUISE) / (Sim.BOOST - Sim.CRUISE), -0.35, 1.0)
	camera.fov = 66.0 + 20.0 * rush + 16.0 * s.near_star * s.near_star
	var b := _cam_basis * Basis(Vector3.BACK, _bank * 0.22)
	shake = maxf(0.0, shake - real * 1.9)
	var k := shake * shake * gentle
	var t := _clock * 38.0
	var wob := Vector3(sin(t * 1.1) + sin(t * 2.3), sin(t * 1.7 + 1.0) + sin(t * 2.9), sin(t * 1.3 + 2.0)) * k
	b = b * Basis.from_euler(Vector3(wob.x * 0.013, wob.y * 0.013, wob.z * 0.022))
	camera.transform = Transform3D(b, s.pos - _sway + _cam_basis * (Vector3(0, 3.6, 15.0 + rush * 2.5) * zoom if not title else Vector3(sin(_clock * 0.21) * 9.0, 4.5, 24.0)) + b * wob * 0.22)
	_back = lerpf(_back, 34.0 if s.crashed >= 0 else 0.0, 1.0 - exp(-real * 7.0))
	camera.position += _cam_basis.z * _back
	if s.inside:
		# Keep the camera within the walls.
		var at := s.station.along(camera.position)
		var q := s.station.off(camera.position)
		var most := Station.inner(at) - 5.0
		if at > -Station.MOUTH and at < Station.LONG and q.length() > most:
			camera.position = s.station.spot(at, q.limit_length(most))
	if orbit != 0.0:
		camera.look_at_from_position(s.pos + s.basis() * Vector3(0, 0.35, 1).normalized().rotated(Vector3.UP, orbit) * 11.0, s.pos)
	_dust.set_shader_parameter("eye", camera.position)
	_dust.set_shader_parameter("velocity", s.velocity())
	_dust.set_shader_parameter("strength", 0.75 + 0.9 * maxf(0.0, rush) if arriving < CUT else 0.0)

## The point in the world under a place on the screen.
func aim_at(screen: Vector2) -> Vector3:
	return camera.project_ray_origin(screen) + camera.project_ray_normal(screen) * 420.0
