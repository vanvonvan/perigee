shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
// The curved trail of a shot near a dead star. UV.y runs across it.
void fragment() {
	float across = 1.0 - abs(UV.y * 2.0 - 1.0);
	ALBEDO = COLOR.rgb * COLOR.a * (0.35 * across + 1.6 * pow(across, 4.0));
}
