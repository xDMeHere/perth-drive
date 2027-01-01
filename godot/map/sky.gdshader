shader_type sky;
// Blue sky with drifting clouds, sunset colours, a moon and stars. world.gd sets everything here.
uniform vec3 top : source_color = vec3(0.16, 0.36, 0.68);
uniform vec3 horizon : source_color = vec3(0.62, 0.74, 0.85);
uniform vec3 glow : source_color = vec3(1.0, 0.5, 0.2);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float dusk = 0.0;
uniform float dark = 0.0;
uniform float cover = 0.35;
uniform vec2 drift = vec2(0.0);
float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p, int o) { float s = 0.0, a = 0.5; for (int i = 0; i < o; i++) { s += a * n(p); p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p; a *= 0.5; } return s; }
void sky() {
	float y = EYEDIR.y;
	float up = clamp(y, 0.0, 1.0);
	vec3 c = mix(horizon, top, pow(up, 0.55));
	float s = dot(EYEDIR, sun_dir);
	c = mix(c, glow, dusk * pow(max(s * 0.5 + 0.5, 0.0), 5.0) * exp(-up * 3.5) * 0.85);
	if (!AT_CUBEMAP_PASS) {
		float day = 1.0 - dark;
		c += day * vec3(1.0, 0.9, 0.7) * (smoothstep(0.99985, 0.99996, s) * 12.0 + pow(max(s, 0.0), 900.0) * 0.5) * (1.0 - cover * 0.9);
		float m = dot(EYEDIR, normalize(vec3(0.45, 0.62, -0.5)));
		c += dark * vec3(0.8, 0.85, 1.0) * (smoothstep(0.99988, 0.99993, m) * 1.6 + pow(max(m, 0.0), 1500.0) * 0.1);
		vec2 g = EYEDIR.xz / (abs(y) + 0.6) * 260.0;
		float st = h(floor(g));
		c += dark * step(0.9965, st) * smoothstep(0.45, 0.0, length(fract(g) - 0.5)) * smoothstep(0.02, 0.3, y) * (1.0 - cover);
	}
	if (y > 0.01) {
		vec2 p = EYEDIR.xz / (y + 0.12) * 1.1 + drift;
		int o = AT_CUBEMAP_PASS ? 3 : 6;
		float f = fbm(p, o);
		float edge = mix(0.68, 0.22, cover);
		float a = smoothstep(edge, edge + 0.24, f) * smoothstep(0.01, 0.16, y);
		float lit = clamp((f - fbm(p + sun_dir.xz * 0.16, AT_CUBEMAP_PASS ? 2 : 4)) * 2.4 + 0.62, 0.0, 1.0);
		vec3 white = mix(mix(vec3(0.62, 0.66, 0.72), vec3(1.02, 1.0, 0.97), lit), glow * 1.1, dusk * 0.6);
		white *= mix(1.0, 0.5, smoothstep(0.6, 1.0, cover)) * mix(1.0, 0.045, dark);
		c = mix(c, white, a * 0.93);
	}
	COLOR = mix(c, horizon * 0.5, smoothstep(0.0, -0.25, y));
}
