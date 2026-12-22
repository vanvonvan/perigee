shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never;
// The planet's air above its edge, on a bigger ball seen from inside: how close
// each line of sight comes to the ground decides how bright it is.
uniform vec3 sun = vec3(0.0, 0.0, 1.0);
uniform vec3 air : source_color = vec3(0.2, 0.75, 1.0);
uniform float thick = 1.0;
varying vec3 far_point;
varying vec3 eye;
varying vec3 sun_l;
void vertex() {
	mat3 back = inverse(mat3(MODEL_MATRIX));
	// In this ball's space the planet's radius is 1 / SHELL.
	far_point = VERTEX * 1.10;
	eye = back * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) * 1.10;
	sun_l = normalize(back * sun);
}
void fragment() {
	vec3 dir = normalize(far_point - eye);
	float t = max(0.0, -dot(eye, dir));
	vec3 p = eye + dir * t;
	float low = max(0.0, length(p) - 1.0);
	vec3 s = normalize(sun_l);
	float day = dot(normalize(p), s);
	float lit = smoothstep(-0.30, 0.25, day);
	float toward = max(0.0, dot(dir, s));
	// Near the ground the light is redder at sunset, above it the air's own colour.
	float edge = exp(-pow(day / 0.22, 2.0));
	vec3 warm = mix(air, vec3(1.0, 0.42, 0.14), edge * exp(-low / 0.010) * 0.8);
	float body = exp(-low / (0.013 * (0.6 + 0.4 * thick))) * 1.1 + exp(-low / 0.035) * 0.16;
	float shell = 1.0 - smoothstep(0.075, 0.098, low);
	// From down in the air it would fill the sky: thinner there.
	body *= mix(0.62, 1.0, smoothstep(0.01, 0.08, length(eye) - 1.0));
	ALBEDO = warm * body * shell * thick * lit * (1.0 + pow(toward, 24.0) * 2.0);
}
