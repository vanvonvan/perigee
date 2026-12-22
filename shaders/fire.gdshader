shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
// One puff of a fireball: white-hot, then orange, then torn smoke. Drawn as
// particles; INSTANCE_CUSTOM.y runs from 0 to 1 over a puff's life.
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform vec3 mid : source_color = vec3(1.0, 0.40, 0.06);
uniform float close = 6.0;    // fades out nearer to the camera than about this
uniform float cold = 0.0;     // more smoke, less flame
varying float life;
varying vec2 shift;
varying float near;
void vertex() {
	life = INSTANCE_CUSTOM.y;
	shift = fract(vec2(float(INSTANCE_ID) * 0.379, float(INSTANCE_ID) * 0.617));
	float s = length(MODEL_MATRIX[0].xyz);
	float a = float(INSTANCE_ID) * 2.4 + life * (mod(float(INSTANCE_ID), 2.0) - 0.5) * 1.2;
	vec3 x = INV_VIEW_MATRIX[0].xyz * cos(a) + INV_VIEW_MATRIX[1].xyz * sin(a);
	vec3 y = INV_VIEW_MATRIX[1].xyz * cos(a) - INV_VIEW_MATRIX[0].xyz * sin(a);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(x * s, 0.0), vec4(y * s, 0.0), INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
	// Never a wall of fire right in front of the camera.
	near = smoothstep(close, close * 4.3, -(MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z);
}
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float a = texture(noise_map, UV * 0.55 + shift + vec2(0.0, life * 0.10)).r;
	float b = texture(noise_map, UV * 1.5 - shift * 1.7 - vec2(life * 0.16, 0.0)).r;
	float n = a * 0.65 + b * 0.35;
	float body = 1.0 - r + (n - 0.5) * 1.5 * smoothstep(0.0, 0.5, r + 0.25);
	float eaten = mix(0.02, 0.85, pow(life, 1.3));
	float cover = smoothstep(eaten, eaten + 0.22, body) * smoothstep(1.0, 0.86, r);
	float hot = body * 1.1 + 0.75 - cold - life * 2.5 + (n - 0.5) * 1.1;
	vec3 c = mix(vec3(0.022, 0.018, 0.022), mid * vec3(0.75, 0.40, 0.4), smoothstep(-0.05, 0.35, hot));
	c = mix(c, mid * 2.6, smoothstep(0.30, 0.75, hot));
	c = mix(c, vec3(1.0, 0.78, 0.38) * 4.0, smoothstep(0.75, 1.25, hot));
	c = mix(c, vec3(1.0, 0.95, 0.85) * 6.0, smoothstep(1.25, 1.75, hot));
	ALBEDO = c;
	ALPHA = clamp(cover * near * (1.0 - smoothstep(0.55, 1.0, life)) * mix(1.0, 0.75, life), 0.0, 1.0);
}
