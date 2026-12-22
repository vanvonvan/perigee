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
uniform vec3 veil_color : source_color = vec3(1.0);
void fragment() {
	vec2 d = SCREEN_UV - 0.5;
	float r2 = dot(d, d);
	vec2 o = d * r2 * split;
	vec3 c = vec3(texture(screen, SCREEN_UV - o).r, texture(screen, SCREEN_UV).g, texture(screen, SCREEN_UV + o).b);
	c *= 1.0 - r2 * (0.55 + dim * 1.6);
	c *= 1.0 - dim * 0.25;
	float side = 1.0 + hurt_side * d.x * 2.4;
	c += vec3(1.0, 0.05, 0.10) * hurt * (smoothstep(0.05, 0.5, r2) * 1.4 + 0.06) * side;
	c = mix(c, c * 1.5 + vec3(1.0, 0.72, 0.35) * 0.22, flash);
	c = mix(c, veil_color, veil);
	COLOR = vec4(c, 1.0);
}
