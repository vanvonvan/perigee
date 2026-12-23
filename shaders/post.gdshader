shader_type canvas_item;
// Last touch over the 3D picture: split colours at speed or when hit, and a
// coloured edge for damage (red) and an empty tank (dark).
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform float split = 0.0;
uniform float hurt = 0.0;
uniform float hurt_side = 0.0;
uniform float dim = 0.0;
uniform float flash = 0.0;
uniform float veil = 0.0;
uniform float glare = 0.0;
uniform vec2 sun_at = vec2(0.5);
uniform float wide = 1.78;
uniform vec3 sun_tint : source_color = vec3(1.0, 0.86, 0.68);
// Sunlight in the lens: a halo, rays, a long streak and ghosts across the middle.
vec3 dazzle(vec2 uv) {
	vec2 k = vec2(wide, 1.0);
	vec2 p = (uv - sun_at) * k;
	float r = length(p);
	float a = atan(p.y, p.x);
	float rays = 0.5 + 0.5 * sin(a * 7.0 + 1.0) * sin(a * 11.0 + 2.0);
	vec3 c = sun_tint * (exp(-r * 7.0) * 0.30 + exp(-r * 2.2) * 0.07 + rays * exp(-r * 5.0) * 0.12);
	c += mix(sun_tint, vec3(0.4, 0.65, 1.0), 0.6) * exp(-abs(p.y) * 130.0) * exp(-abs(p.x) * 2.4) * 0.30;
	vec2 across = vec2(0.5) - sun_at;
	for (int i = 0; i < 5; i++) {
		float f = float(i);
		vec2 at = sun_at + across * (0.55 + f * 0.38 + (i == 3 ? 0.2 : 0.0));
		float size = 0.030 + 0.030 * fract(f * 0.618 + 0.2) + (i == 4 ? 0.07 : 0.0);
		float d = length((uv - at) * k) / size;
		vec3 t = 0.5 + 0.5 * cos(6.283 * (f * 0.21 + vec3(0.0, 0.33, 0.67)));
		c += mix(sun_tint, t, 0.6) * (smoothstep(1.0, 0.85, d) * 0.018 + exp(-pow((d - 0.93) / 0.07, 2.0)) * 0.022);
	}
	return c;
}
uniform vec3 veil_color : source_color = vec3(1.0);
void fragment() {
	vec2 d = SCREEN_UV - 0.5;
	float r2 = dot(d, d);
	vec2 o = d * r2 * split;
	vec3 c = vec3(texture(screen, SCREEN_UV - o).r, texture(screen, SCREEN_UV).g, texture(screen, SCREEN_UV + o).b);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	c = pow(max(c, vec3(0.0)), vec3(0.72));       // OpenGL loses the dark tones
#endif
	c *= 1.0 - r2 * (0.55 + dim * 1.6);
	c *= 1.0 - dim * 0.25;
	float side = 1.0 + hurt_side * d.x * 2.4;
	c += vec3(1.0, 0.05, 0.10) * hurt * (smoothstep(0.05, 0.5, r2) * 1.4 + 0.06) * side;
	c = mix(c, c * 1.5 + vec3(1.0, 0.72, 0.35) * 0.22, flash);
	if (glare > 0.003) c += dazzle(SCREEN_UV) * glare;
	c = mix(c, veil_color, veil);
	COLOR = vec4(c, 1.0);
}
