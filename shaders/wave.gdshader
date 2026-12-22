shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// The shell of burning fuel that races out from a can that was shot.
uniform float power = 1.0;
varying vec3 local;
void vertex() { local = normalize(VERTEX); }
void fragment() {
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 2.6);
	float a = sin(local.x * 9.0 + TIME * 5.0) + sin(local.y * 11.0 - TIME * 4.0) + sin(local.z * 10.0 + local.x * 6.0 + TIME * 3.0);
	float fire = smoothstep(-0.6, 2.2, a);
	ALBEDO = (vec3(1.0, 0.55, 0.12) * rim * 2.6 + vec3(1.0, 0.25, 0.04) * fire * rim * 3.0 + vec3(0.5, 0.2, 0.05) * 0.10) * power;
}
