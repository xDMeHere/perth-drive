shader_type spatial;
// Suburban ground: verge and garden by default, with lawn, paving, sand and bushland where the survey has them.
uniform sampler2D mask : repeat_disable, filter_linear_mipmap;
uniform sampler2D verge : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D lawn : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D paved : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sand : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bush : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
global uniform float wet;
varying vec3 wp;
varying vec3 wn;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
vec3 two(sampler2D t, vec2 p) { return mix(texture(t, p * 0.31).rgb, texture(t, p.yx * 0.047 + 0.37).rgb, 0.45); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = NORMAL; }
void fragment() {
	vec4 m = texture(mask, UV);
	float n = noise(wp.xz * 0.35) * 0.3 - 0.15;
	float gardens = smoothstep(0.35, 0.62, noise(wp.xz * 0.06) * 0.6 + noise(wp.xz * 0.21) * 0.4);
	vec3 c = mix(two(verge, wp.xz), two(lawn, wp.xz) * 0.95, gardens);
	c = mix(c, two(bush, wp.xz), smoothstep(0.35, 0.65, m.a + n));
	c = mix(c, two(lawn, wp.xz), smoothstep(0.35, 0.65, m.r + n * 0.5));
	c = mix(c, two(paved, wp.xz), smoothstep(0.45, 0.55, m.g));
	c = mix(c, two(sand, wp.xz), smoothstep(0.35, 0.65, m.b + n));
	// Beach and wet sand by the river.
	float shore = 1.0 - smoothstep(0.5, 1.15, wp.y + n);
	c = mix(c, two(sand, wp.xz), shore);
	c *= mix(1.0, 0.55, 1.0 - smoothstep(-0.05, 0.3, wp.y));
	ALBEDO = c * (0.88 + 0.24 * noise(wp.xz * 0.013));
	ALBEDO *= 1.0 - 0.22 * wet;
	ROUGHNESS = mix(0.95, 0.7, wet);
	SPECULAR = 0.2;
}
