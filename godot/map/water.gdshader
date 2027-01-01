shader_type spatial;
render_mode cull_disabled;
// Swan River: two drifting ripple layers over a dark blue-green base.
uniform sampler2D ripples : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 colour : source_color = vec3(0.05, 0.16, 0.2);
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 a = wp.xz / 11.0 + TIME * vec2(0.012, 0.02);
	vec2 b = wp.zx / 37.0 - TIME * vec2(0.009, 0.006);
	vec2 n = (texture(ripples, a).xy + texture(ripples, b).xy - 1.0);
	float fade = clamp(220.0 / max(length(VERTEX), 1.0), 0.12, 1.0);
	vec3 wn = normalize(vec3(n.x * 0.35 * fade, 1.0, n.y * 0.35 * fade));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ALBEDO = colour;
	ROUGHNESS = mix(0.28, 0.08, fade);
	SPECULAR = 0.5;
}
