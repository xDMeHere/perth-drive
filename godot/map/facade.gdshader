shader_type spatial;
// Building fronts drawn from a grid of bays and floors: window reveals, frames, blinds and rooms with real depth behind the glass.
// UV * 8 counts bays across and floors up. The picture is computed, so it stays sharp at any distance.
uniform vec2 cell = vec2(3.2, 3.7);      // metres: bay width, floor height
uniform vec2 solid = vec2(0.36, 0.38);   // part of each bay and floor that is wall
uniform vec3 wall : source_color = vec3(1.0);
uniform vec3 glass : source_color = vec3(0.35, 0.4, 0.44);
uniform bool tinted = true;              // wall colour comes from the mesh
uniform bool shop = false;
uniform float mirror = 0.25;             // how much the glass reflects the sky
uniform bool homes = false;
global uniform float night;
global uniform float wet;
varying vec3 wp;
float h1(vec2 p) { p = fract(p * vec2(0.1031, 0.1137)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.13); }
vec3 h3(vec2 p) { return vec3(h1(p), h1(p + 17.3), h1(p + 41.7)); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h1(i), h1(i + vec2(1, 0)), f.x), mix(h1(i + vec2(0, 1)), h1(i + vec2(1, 1)), f.x), f.y); }
// 1 inside [a, b], softened by the pixel size
float band(float x, float a, float b, float w) { return clamp((x - a) / w + 0.5, 0.0, 1.0) * clamp((b - x) / w + 0.5, 0.0, 1.0); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 g = UV * vec2(8.0, shop ? 1.0 : 8.0);
	vec2 px = max(fwidth(g), vec2(1e-5));
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec2 ux = dFdx(UV), uy = dFdy(UV);
	float det = ux.x * uy.y - ux.y * uy.x;
	det = abs(det) < 1e-14 ? 1e-14 : det;
	vec3 tg = normalize((dx * uy.y - dy * ux.y) / det + vec3(1e-9)), bt = normalize((dy * ux.x - dx * uy.x) / det + vec3(1e-9));
	// The two halves of the map store their pictures opposite ways up.
	float flip = dot(bt, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz) < 0.0 ? -1.0 : 1.0;
	g.y *= flip;
	bt *= flip;
	vec3 ray = vec3(dot(-VIEW, tg), dot(-VIEW, bt), max(dot(VIEW, NORMAL), 0.06)); // z goes into the building
	vec2 id = floor(g), f = fract(g);
	vec2 town = floor(wp.xz / 37.0);
	vec3 paint = tinted ? wall * COLOR.rgb : wall;
	// ---- wall
	float grime = vn(wp.xz * 0.4 + wp.y * vec2(0.13, 0.31)) * 0.5 + vn(vec2(wp.x + wp.z, wp.y) * 2.3) * 0.5;
	vec3 wl = paint * (0.86 + 0.2 * grime);
	wl *= 1.0 - 0.16 * band(f.y, 0.0, 0.018, px.y) * step(px.y, 0.3);                 // slab joint
	vec2 lo = shop ? vec2(0.03, 0.09) : solid, hi = shop ? vec2(0.97, 0.74) : vec2(1.0);
	if (!shop) { lo = solid * vec2(0.5, 0.72); hi = vec2(1.0 - solid.x * 0.5, 1.0 - solid.y * 0.28); }
	float streak = vn(vec2(g.x * 9.0, id.y * 3.1)) * smoothstep(lo.y * 0.2, lo.y, f.y) * step(f.y, lo.y);
	wl *= 1.0 - 0.14 * streak;
	float far = smoothstep(0.22, 0.75, max(px.x, px.y));
	float open = band(f.x, lo.x, hi.x, px.x) * band(f.y, lo.y, hi.y, px.y);
	// ---- glass, set back in the wall
	float back = shop ? 0.10 : 0.16;
	vec2 q = f + ray.xy / ray.z * back / cell;
	float pane = band(q.x, lo.x, hi.x, px.x) * band(q.y, lo.y, hi.y, px.y);
	vec2 win = (hi - lo) * cell;
	float across = max(1.0, round(win.x / (shop ? 1.9 : homes ? 1.1 : 1.45)));
	vec2 m = (q - lo) / (hi - lo);
	float bar = abs(fract(m.x * across + 0.5) - 0.5) * win.x / across;
	float fw = (shop ? 0.035 : 0.03), soft = px.x * cell.x;
	float frame = 1.0 - clamp((bar - fw) / soft + 0.5, 0.0, 1.0);
	float edge = min(min(m.x, 1.0 - m.x) * win.x, min(m.y, 1.0 - m.y) * win.y);
	frame = max(frame, 1.0 - clamp((edge - 0.05) / max(soft, px.y * cell.y) + 0.5, 0.0, 1.0));
	if (shop || win.y > 2.5) { float t = abs(m.y - (shop ? 0.8 : 0.3)) * win.y; frame = max(frame, 1.0 - clamp((t - 0.025) / (px.y * cell.y) + 0.5, 0.0, 1.0)); }
	// ---- the room: where does this ray hit its walls?
	float wide = (shop || cell.x < 2.5) ? 2.0 : 1.0;                                   // narrow bays share a room
	vec2 rid = vec2(floor((id.x + 0.01) / wide), id.y);
	vec3 rnd = h3(rid + town * 3.7);
	vec3 size = vec3(cell.x * wide, cell.y, shop ? 7.0 : 4.5 + 2.0 * rnd.x);
	vec3 o = vec3((g.x + (q.x - f.x) - rid.x * wide) * cell.x, q.y * cell.y, 0.0);
	vec3 tt = vec3((ray.x > 0.0 ? size.x - o.x : -o.x) / (abs(ray.x) < 1e-4 ? 1e-4 : ray.x), (ray.y > 0.0 ? size.y - o.y : -o.y) / (abs(ray.y) < 1e-4 ? 1e-4 : ray.y), size.z / ray.z);
	float t = min(tt.x, min(tt.y, tt.z));
	vec3 p = o + ray * t;
	vec3 room = mix(vec3(0.62, 0.6, 0.56), h3(rid + 5.1), homes ? 0.3 : 0.14);
	vec3 inside;
	float lamp = 0.0;
	if (t == tt.y) {
		if (ray.y > 0.0) {
			inside = vec3(0.7);
			lamp = step(0.72, fract(p.x / 1.8)) * step(0.25, fract(p.z / 2.4));
		} else inside = mix(vec3(0.2, 0.17, 0.14), vec3(0.3, 0.3, 0.32), rnd.y);
	} else if (t == tt.z) {
		float desk = step(p.y, 1.1 + 0.5 * h1(floor(p.xx * 1.1) + rid)) * step(0.3, h1(floor(p.xx * 0.8) + rid * 1.7));
		inside = mix(room, h3(floor(vec2(p.x * 1.3, 2.0)) + rid) * 0.5, desk * 0.8);
		if (shop) { vec2 s = floor(vec2(p.x * 3.0, p.y * 2.6)); inside = mix(room, mix(vec3(0.45), h3(s + rid), 0.3) * 0.8, step(p.y, 2.5) * 0.6); }
	} else inside = room * 0.8;
	inside *= mix(1.0, 0.35, clamp(p.z / size.z, 0.0, 1.0));
	// people leave different lights on and blinds down
	float on = shop ? 1.0 : step(homes ? 0.5 : 0.56, h1(rid * 1.31 + town * 9.1));
	float drop = shop ? 0.0 : max(0.0, h1(id + town * 5.3) * 1.5 - 0.62);
	float blind = step(1.0 - drop, m.y);
	vec3 slat = vec3(0.66, 0.64, 0.6) * (0.85 + 0.15 * step(0.5, fract(m.y * win.y * 9.0)) * (1.0 - smoothstep(0.1, 0.4, px.y * cell.y * 9.0)));
	vec3 bulb = homes ? vec3(1.0, 0.72, 0.42) : mix(vec3(1.0, 0.9, 0.74), vec3(0.88, 0.95, 1.0), rnd.z);
	vec3 seen = mix(inside, slat, blind);
	vec3 tint = mix(vec3(1.0), glass * 2.2, 0.55);
	vec3 pane_day = seen * tint * 0.34;
	vec3 pane_lit = (seen * (blind > 0.5 ? 0.45 : 1.0) + lamp * 2.2 * (1.0 - blind)) * bulb * on;
	// ---- far away the details average out
	float cover = (hi.x - lo.x) * (hi.y - lo.y);
	vec3 avg_day = glass * 0.42;
	pane_day = mix(pane_day, avg_day, max(far, smoothstep(40.0, 160.0, -VERTEX.z) * 0.6));
	pane_lit = mix(pane_lit, bulb * 0.34 * on, smoothstep(0.1, 0.5, px.x));
	pane_lit = mix(pane_lit, vec3(1.0, 0.86, 0.64) * 0.16, far);
	float see = mix(open * pane * (1.0 - frame), cover * 0.86, far);
	vec3 frame_col = shop ? vec3(0.06) : mix(vec3(0.16, 0.17, 0.18), paint * 0.7, step(0.6, h1(town)));
	vec3 reveal = wl * 0.42;
	vec3 outer = mix(reveal, frame_col, pane);
	vec3 col = mix(wl, outer, open * (1.0 - far));
	EMISSION = pane_lit * see * night * 0.75;
	if (shop) {
		// Fascia with a sign for every shop, two bays each.
		vec2 sid = vec2(floor(id.x / 2.0), 0.0) + town;
		float fas = band(f.y, 0.76, 0.985, px.y) * (1.0 - far);
		vec3 sc = mix(vec3(0.07, 0.08, 0.1), mix(vec3(0.34), h3(sid), 0.5) * 0.7, step(0.5, h1(sid + 3.0)));
		sc = mix(sc, vec3(0.75, 0.74, 0.7), step(0.8, h1(sid + 8.0)));
		col = mix(col, sc * 0.8, fas);
		EMISSION += sc * fas * night * 0.5;
		EMISSION += pane_lit * see * (1.0 - night) * 0.12;
		col = mix(col, paint * 0.45, band(f.y, 0.0, 0.085, px.y));
	}
	ALBEDO = mix(col, pane_day, see);
	float shine = see * mix(1.0, 0.35, blind * (1.0 - far));
	METALLIC = mirror * shine;
	ALBEDO = mix(ALBEDO, glass * 1.5, mirror * shine * 0.6);
	ROUGHNESS = mix(0.78, 0.06, shine);
	SPECULAR = mix(0.35, 0.75, shine);
}
