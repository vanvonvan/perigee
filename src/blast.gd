class_name Blast
extends Node3D
## One explosion, kept and used again: a flash, a ring, sparks, wreckage, light.

var _flash: MeshInstance3D
var _ring: MeshInstance3D
var _sparks: GPUParticles3D
var _bits: GPUParticles3D
var _light: OmniLight3D
var _age := 99.0
var _size := 1.0
var _drift := Vector3.ZERO

func _init(shard: Mesh) -> void:
	_flash = _glow(0.0)
	_ring = _glow(1.0)
	_light = OmniLight3D.new()
	_light.omni_attenuation = 1.2
	add_child(_light)
	_sparks = _burst(70, 0.75)
	var sm := _sparks.process_material as ParticleProcessMaterial
	sm.particle_flag_align_y = true
	var streak := BoxMesh.new()
	streak.size = Vector3(0.08, 1.5, 0.08)
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.vertex_color_use_as_albedo = true
	hot.albedo_color = Color(4, 4, 4)
	hot.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	streak.material = hot
	_sparks.draw_pass_1 = streak
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 0.95, 0.8))
	ramp.add_point(0.25, Color(1, 0.55, 0.15))
	ramp.add_point(0.7, Color(0.85, 0.32, 0.05))
	ramp.set_color(ramp.get_point_count() - 1, Color(0, 0, 0))
	var tex := GradientTexture1D.new()
	tex.gradient = ramp
	sm.color_ramp = tex
	_bits = _burst(26, 1.5)
	_bits.draw_pass_1 = shard
	var bm := _bits.process_material as ParticleProcessMaterial
	bm.use_rotation_3d = true
	bm.rotation_3d_min = Vector3(-180, -180, -180)
	bm.rotation_3d_max = Vector3(180, 180, 180)
	var shrink := CurveTexture.new()
	shrink.curve = Curve.new()
	shrink.curve.add_point(Vector2(0, 1))
	shrink.curve.add_point(Vector2(0.6, 0.8))
	shrink.curve.add_point(Vector2(1, 0))
	bm.scale_curve = shrink
	visible = false

func _glow(ring: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/glow.gdshader")
	mat.set_shader_parameter("ring", ring)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m

func _burst(count: int, seconds: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = count
	p.lifetime = seconds
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = false
	p.fixed_fps = 0
	p.local_coords = true
	p.visibility_aabb = AABB(Vector3.ONE * -300.0, Vector3.ONE * 600.0)
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 180.0
	m.gravity = Vector3.ZERO
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	p.process_material = m
	add_child(p)
	return p

func busy() -> float:
	return _age

func fire(at: Vector3, r: float, drift: Vector3, tint: Color) -> void:
	position = at
	_size = r
	_drift = drift
	_age = 0.0
	visible = true
	for part: GPUParticles3D in [_sparks, _bits]:
		var m := part.process_material as ParticleProcessMaterial
		var quick := part == _sparks
		m.emission_sphere_radius = r * 0.5
		m.initial_velocity_min = (8.0 if quick else 3.0) + r * (3.0 if quick else 1.5)
		m.initial_velocity_max = (30.0 if quick else 9.0) + r * (9.0 if quick else 3.6)
		m.damping_min = 10.0 if quick else 0.0
		m.damping_max = 40.0 if quick else 2.0
		m.scale_min = (0.5 + r * 0.06) if quick else r * 0.05
		m.scale_max = (0.9 + r * 0.12) if quick else r * 0.17
		part.restart()
	(_flash.material_override as ShaderMaterial).set_shader_parameter("color", tint.lerp(Color.WHITE, 0.35))
	(_ring.material_override as ShaderMaterial).set_shader_parameter("color", tint)
	_light.light_color = tint
	_light.omni_range = 30.0 + r * 12.0

func step(dt: float) -> void:
	if not visible:
		return
	_age += dt
	position += _drift * dt
	var f := maxf(0.0, 1.0 - _age / 0.28)
	_flash.scale = Vector3.ONE * _size * (3.0 + 5.0 * minf(1.0, _age / 0.09))
	(_flash.material_override as ShaderMaterial).set_shader_parameter("power", f * f * 4.5)
	var k := minf(1.0, _age / 0.55)
	_ring.scale = Vector3.ONE * _size * (2.0 + 9.0 * (1.0 - pow(1.0 - k, 3.0)))
	(_ring.material_override as ShaderMaterial).set_shader_parameter("power", pow(1.0 - k, 2.0) * 1.5)
	_light.light_energy = f * f * (4.0 + _size)
	if _age > 1.6:
		visible = false
