class_name Worlds
extends RefCounted
## What each planet looks like. The colours a-d mean something else for each
## kind; see planet.gdshader.

enum { OCEAN, DESERT, GAS, ICE, LAVA, STORM }

class World:
	var name: String
	var kind: int
	var a: Color
	var b: Color
	var c: Color
	var d: Color
	var air: Color
	var thick: float         # of the air
	var clouds: float        # 0 none, 1 covered
	var ring: Color          # black for none
	var sky_a: Color
	var sky_b: Color
	var turn := 0.0          # which part of it the arrival flies over
	var tip := 0.0

static func of(level: int) -> World:
	var w := _look(level)
	if w.kind == OCEAN:
		w.turn = 4.2             # along a green coast
		w.tip = 4.2
	if w.kind == LAVA:
		w.turn = 1.0
		w.tip = 1.0
	return w

static func _look(level: int) -> World:
	match level:
		1: return _new("MARELLA", OCEAN, [Color(0.006, 0.035, 0.11), Color(0.02, 0.24, 0.30), Color(0.17, 0.33, 0.12), Color(0.52, 0.42, 0.27)], Color(0.28, 0.62, 1.0), 1.0, 0.55, Color.BLACK, Color(0.34, 0.09, 0.46), Color(0.03, 0.27, 0.42))
		2: return _new("OCHRE", DESERT, [Color(0.17, 0.045, 0.025), Color(0.48, 0.17, 0.065), Color(0.74, 0.42, 0.20), Color(0.92, 0.80, 0.66)], Color(1.0, 0.52, 0.26), 0.8, 0.18, Color(0.85, 0.62, 0.45), Color(0.07, 0.16, 0.48), Color(0.03, 0.36, 0.34))
		3: return _new("BRONTE", GAS, [Color(0.20, 0.10, 0.06), Color(0.55, 0.34, 0.18), Color(0.86, 0.72, 0.52), Color(0.62, 0.14, 0.05)], Color(1.0, 0.80, 0.52), 1.2, 0.0, Color(0.80, 0.76, 0.68), Color(0.36, 0.14, 0.08), Color(0.10, 0.12, 0.36))
		4: return _new("VESPER", ICE, [Color(0.06, 0.20, 0.32), Color(0.38, 0.60, 0.72), Color(0.82, 0.90, 0.95), Color(0.30, 0.12, 0.10)], Color(0.55, 0.88, 1.0), 0.6, 0.12, Color(0.70, 0.85, 1.0), Color(0.04, 0.30, 0.30), Color(0.10, 0.10, 0.42))
		5: return _new("CINDER", LAVA, [Color(0.018, 0.014, 0.016), Color(0.085, 0.060, 0.055), Color(1.0, 0.20, 0.02), Color(1.0, 0.72, 0.25)], Color(1.0, 0.30, 0.12), 0.7, 0.10, Color.BLACK, Color(0.46, 0.06, 0.08), Color(0.22, 0.06, 0.30))
		6: return _new("NYX", GAS, [Color(0.03, 0.02, 0.10), Color(0.16, 0.10, 0.42), Color(0.56, 0.42, 0.86), Color(0.10, 0.50, 0.72)], Color(0.62, 0.45, 1.0), 1.2, 0.0, Color(0.60, 0.55, 0.95), Color(0.05, 0.10, 0.44), Color(0.36, 0.05, 0.34))
	return _new("VIRIDIAN", STORM, [Color(0.02, 0.08, 0.04), Color(0.16, 0.36, 0.10), Color(0.62, 0.74, 0.32), Color(0.75, 0.95, 1.0)], Color(0.52, 1.0, 0.42), 1.5, 0.0, Color.BLACK, Color(0.05, 0.32, 0.16), Color(0.24, 0.22, 0.05))

static func _new(name_: String, kind: int, colors: Array, air: Color, thick: float, clouds: float, ring: Color, sky_a: Color, sky_b: Color) -> World:
	var w := World.new()
	w.name = name_; w.kind = kind
	w.a = colors[0]; w.b = colors[1]; w.c = colors[2]; w.d = colors[3]
	w.air = air; w.thick = thick; w.clouds = clouds; w.ring = ring
	w.sky_a = sky_a; w.sky_b = sky_b
	return w

## A block of noise that repeats without seams, for the planets' surfaces.
static func noise() -> ImageTexture3D:
	var n := 64
	var f := FastNoiseLite.new()
	f.seed = 11
	f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	f.frequency = 0.05
	f.fractal_octaves = 3
	f.fractal_gain = 0.5
	var layers := f.get_seamless_image_3d(n, n, n)
	var t := ImageTexture3D.new()
	t.create(layers[0].get_format(), n, n, n, false, layers)
	return t
