shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
// Sparks: thin, brightest at the head, white to gold to dull orange. They fade
// near the camera, where they would look like shots.
uniform float close = 14.0;
varying float life;
varying float near;
void vertex() {
	life = INSTANCE_CUSTOM.y;
	near = smoothstep(close, close * 4.0, length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz));
	// Shorter as they slow down.
	VERTEX.y *= mix(1.0, 0.25, life);
	VERTEX.xz *= 0.35 + 0.65 * smoothstep(-0.75, 0.75, VERTEX.y);
}
void fragment() {
	vec3 c = mix(vec3(1.0, 0.92, 0.72) * 5.0, vec3(1.0, 0.60, 0.16) * 3.0, smoothstep(0.0, 0.25, life));
	c = mix(c, vec3(0.75, 0.33, 0.06), smoothstep(0.25, 0.8, life));
	ALBEDO = c * (1.0 - smoothstep(0.6, 1.0, life)) * near;
}
