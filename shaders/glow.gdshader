shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
// A soft ball or ring of light that always faces the camera.
uniform vec3 color : source_color = vec3(1.0);
uniform float power = 1.0;
uniform float ring = 0.0;
void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float ball = pow(max(0.0, 1.0 - r), 2.4);
	float hoop = exp(-pow((r - 0.90) * 30.0, 2.0)) * step(r, 1.0) + pow(clamp(r, 0.0, 1.0), 6.0) * 0.12 * step(r, 0.9);
	ALBEDO = color * power * mix(ball, hoop, ring);
}
