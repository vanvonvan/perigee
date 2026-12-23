extends SceneTree
## Cuts the icon out of a square picture of the game: IN.png OUT.png
## Apple's grid: a rounded square of 824 in 1024, with a soft shadow.
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var pic := Image.load_from_file(a[0])
	pic.convert(Image.FORMAT_RGBA8)
	pic.resize(824, 824, Image.INTERPOLATE_LANCZOS)
	var out := Image.create_empty(1024, 1024, false, Image.FORMAT_RGBA8)
	for y in 1024:
		for x in 1024:
			var in_ := clampf(0.5 - _far(Vector2(x + 0.5, y + 0.5) - Vector2(512, 512)), 0.0, 1.0)
			var shade := 0.45 * pow(clampf(1.0 - _far(Vector2(x + 0.5, y + 0.5) - Vector2(512, 524)) / 38.0, 0.0, 1.0), 2.0)
			var c := Color(0, 0, 0, shade)
			if in_ > 0.0:
				var p := pic.get_pixel(clampi(x - 100, 0, 823), clampi(y - 100, 0, 823))
				# A thin bright edge at the top, as if lit.
				p = p.lerp(Color(0.8, 0.95, 1.0), 0.35 * clampf(1.0 + (_far(Vector2(x + 0.5, y + 0.5) - Vector2(512, 512))) / 5.0, 0.0, 1.0) * clampf(1.0 - (y - 100) / 500.0, 0.0, 1.0))
				c = c.lerp(Color(p, 1.0), in_)
			out.set_pixel(x, y, c)
	out.save_png(a[1])
	quit()

## How far outside the rounded square; negative inside.
func _far(p: Vector2) -> float:
	var q := p.abs() - Vector2.ONE * (412.0 - 185.0)
	return Vector2(maxf(q.x, 0), maxf(q.y, 0)).length() + minf(maxf(q.x, q.y), 0.0) - 185.0
