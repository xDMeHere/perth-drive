shader_type spatial;
// City ground between the roads: pavers, asphalt yards and concrete, with worn edges.
uniform sampler2D pavers : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tar : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D concrete : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
global uniform float wet;
varying vec3 wp;
varying vec3 wn;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; }
void fragment() {
	vec2 p = wp.xz;
	float big = noise(p * 0.021) * 0.7 + noise(p * 0.06) * 0.3;
	vec3 c = texture(pavers, p * 0.125).rgb;
	c = mix(c, texture(concrete, p * 0.16).rgb * 0.62, smoothstep(0.40, 0.43, big));
	c = mix(c, texture(tar, p * 0.19).rgb * 1.25, smoothstep(0.52, 0.535, big));
	c *= 0.86 + 0.26 * noise(p * 0.5) * noise(p * 0.11);
	ALBEDO = c * (1.0 - 0.3 * wet);
	ROUGHNESS = mix(0.92, 0.3, wet * smoothstep(0.75, 0.95, wn.y));
	SPECULAR = 0.35;
}
