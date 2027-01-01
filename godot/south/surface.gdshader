shader_type spatial;
// Walls, roads, roofs and paving in the suburbs. Tangents are worked out per pixel, which keeps the tiles small.
// With glass on, albedo alpha marks window panes: shiny by day, some lit at night.
uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D night_tex : source_color, repeat_enable, filter_linear_mipmap, hint_default_black;
uniform float bump = 1.0;
uniform float rough = 0.85;
uniform bool glass = false;
uniform vec2 bays = vec2(4.0, 2.0);
global uniform float night;
global uniform float wet;
varying vec3 wp;
varying vec3 wn;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = mat3(MODEL_MATRIX) * NORMAL; }
void fragment() {
	vec4 t = texture(albedo_tex, UV);
	// Large soft variation so repeats do not show.
	float patchy = 0.94 + 0.06 * sin(wp.x * 0.071 + wp.y * 0.3) * sin(wp.z * 0.083);
	ALBEDO = t.rgb * COLOR.rgb * patchy;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
	if (bump > 0.0) {
		vec3 n = texture(normal_tex, UV).xyz * 2.0 - 1.0;
		n.xy *= bump;
		n.z = sqrt(max(0.05, 1.0 - dot(n.xy, n.xy)));
		vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
		vec2 ux = dFdx(UV), uy = dFdy(UV);
		float hand = dot(cross(dx, dy), NORMAL) < 0.0 ? -1.0 : 1.0;
		vec3 a = cross(dy, NORMAL) * hand, b = cross(NORMAL, dx) * hand;
		vec3 tg = a * ux.x + b * uy.x, bt = a * ux.y + b * uy.y;
		float m = max(dot(tg, tg), dot(bt, bt));
		if (m > 1e-14) { float k = inversesqrt(m); NORMAL = normalize(tg * k * n.x - bt * k * n.y + NORMAL * n.z); }
	}
	float soak = wet * smoothstep(0.75, 0.95, wn.y);
	ALBEDO *= 1.0 - 0.32 * soak;
	ROUGHNESS = mix(ROUGHNESS, 0.22, soak * 0.85);
	if (glass) {
		float pane = 1.0 - smoothstep(0.2, 0.8, t.a);
		ROUGHNESS = mix(rough, 0.08, pane);
		SPECULAR = mix(0.4, 0.7, pane);
		vec2 bay = floor(UV * bays);
		float r = fract(sin(dot(bay + floor(wp.xz / 23.0), vec2(12.9898, 78.233))) * 43758.5453);
		EMISSION = pane * step(0.55, r) * mix(vec3(1.0, 0.52, 0.2), vec3(0.9, 0.72, 0.5), fract(r * 7.0)) * (0.35 + t.rgb) * night * 0.42;
	} else { EMISSION = texture(night_tex, UV).rgb * night * 0.55; }
}
