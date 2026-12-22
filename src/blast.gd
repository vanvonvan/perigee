class_name Blast
extends Node3D
## One explosion, kept and used again: a flash, a
## fireball, a ring, sparks, wreckage, light.

var _flash: MeshInstance3D
var _ring: MeshInstance3D
var _fire: GPUParticles3D       # rolling puffs of flame that end as smoke
var _sparks: GPUParticles3D
var _bits: GPUParticles3D
var _light: OmniLight3D
var _age := 99.0
var _size := 1.0
var _drift := Vector3.ZERO

func _init(shard: Mesh, fire: Material, spark: Material) -> void:
	_flash = _glow(0.0)
	_ring = _glow(1.0)
	_light = OmniLight3D.new()
	_light.omni_attenuation = 1.2
	add_child(_light)
	_fire = _burst(16, 0.95)
	_fire.draw_pass_1 = QuadMesh.new()
	_fire.material_override = fire
	var fm := _fire.process_material as ParticleProcessMaterial
	var swell := CurveTexture.new()
	swell.curve = Curve.new()
	swell.curve.add_point(Vector2(0, 0.35))
	swell.curve.add_point(Vector2(0.18, 0.8))
	swell.curve.add_point(Vector2(1, 1))
	fm.scale_curve = swell
	_sparks = _burst(64, 0.8)
	var sm := _sparks.process_material as ParticleProcessMaterial
	sm.particle_flag_align_y = true
	var streak := BoxMesh.new()
	streak.size = Vector3(0.09, 1.5, 0.09)
	_sparks.draw_pass_1 = streak
	_sparks.material_override = spark
	_bits = _burst(22, 1.7)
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

func shines() -> bool:
	return visible and _light.visible and _age < 0.28

func busy() -> float:
	return _age

## `burns`: with flames and smoke, not only light and sparks.
func fire(at: Vector3, r: float, drift: Vector3, tint: Color, burns := true, lit := true) -> void:
	position = at
	_size = r
	_drift = drift
	_age = 0.0
	visible = true
	var m := _sparks.process_material as ParticleProcessMaterial
	m.emission_sphere_radius = r * 0.4
	m.initial_velocity_min = 8.0 + r * 3.0
	m.initial_velocity_max = 32.0 + r * 10.0
	m.damping_min = 10.0
	m.damping_max = 45.0
	m.scale_min = 0.35 + r * 0.03
	m.scale_max = 0.7 + r * 0.08
	_sparks.restart()
	m = _bits.process_material as ParticleProcessMaterial
	m.emission_sphere_radius = r * 0.5
	m.initial_velocity_min = 3.0 + r * 1.5
	m.initial_velocity_max = 9.0 + r * 3.8
	m.scale_min = minf(r, 7.0) * 0.025
	m.scale_max = minf(r, 7.0) * 0.11
	_bits.restart()
	_fire.visible = burns
	if burns:
		m = _fire.process_material as ParticleProcessMaterial
		m.emission_sphere_radius = r * 0.55
		m.initial_velocity_min = r * 0.8
		m.initial_velocity_max = r * 4.0
		m.damping_min = r * 1.0
		m.damping_max = r * 3.0
		m.scale_min = r * 2.2
		m.scale_max = r * 4.2
		_fire.restart()
	(_flash.material_override as ShaderMaterial).set_shader_parameter("color", tint.lerp(Color.WHITE, 0.35))
	(_ring.material_override as ShaderMaterial).set_shader_parameter("color", tint)
	_light.visible = lit
	_light.light_color = tint
	_light.omni_range = 30.0 + r * 12.0

func step(dt: float) -> void:
	if not visible:
		return
	_age += dt
	position += _drift * dt
	var f := maxf(0.0, 1.0 - _age / 0.28)
	_flash.scale = Vector3.ONE * _size * (3.0 + 6.0 * minf(1.0, _age / 0.09))
	(_flash.material_override as ShaderMaterial).set_shader_parameter("power", f * f * 4.5)
	var k := minf(1.0, _age / 0.55)
	_ring.scale = Vector3.ONE * _size * (2.0 + 9.0 * (1.0 - pow(1.0 - k, 3.0)))
	(_ring.material_override as ShaderMaterial).set_shader_parameter("power", pow(1.0 - k, 2.5) * 0.7)
	_light.visible = _light.visible and f > 0.0
	_light.light_energy = f * f * (4.0 + _size)
	if _age > 1.75:
		visible = false
