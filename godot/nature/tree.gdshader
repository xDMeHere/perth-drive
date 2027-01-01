shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
// Leaves and bark. The mid-distance trees fold away near the camera, where the detailed set stands instead.
uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool leaves = true;
uniform float from = 0.0;
uniform float to = 100000.0;
global uniform vec3 tree_eye;
varying vec3 tint;
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float d = distance(root, tree_eye);
	if (d < from || d >= to) { VERTEX = vec3(0.0); }
	else {
		float h = length(MODEL_MATRIX[1].xyz);
		float w = VERTEX.y * VERTEX.y * 0.012;
		VERTEX.x += w * sin(TIME * 1.3 + root.x * 0.31 + VERTEX.y * 2.0);
		VERTEX.z += w * cos(TIME * 1.05 + root.z * 0.27);
		if (leaves) { VERTEX += 0.0025 * NORMAL * sin(TIME * 4.0 + dot(VERTEX, vec3(37.0, 23.0, 31.0))) * min(1.0, 8.0 / h); }
	}
	tint = COLOR.rgb;
}
void fragment() {
	vec4 t = texture(albedo_tex, UV);
	if (leaves) {
		ALPHA = t.a * (1.0 + clamp(length(VERTEX) * 0.012, 0.0, 1.2));
		ALPHA_SCISSOR_THRESHOLD = 0.42;
		// Leaves right in front of the camera thin out so they never hide the car.
		if (!IN_SHADOW_PASS) {
			float grain = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
			if (smoothstep(2.5, 6.5, length(VERTEX)) < grain) { discard; }
		}
		ALBEDO = t.rgb * tint * (FRONT_FACING ? 1.0 : 0.88);
		if (!FRONT_FACING) { NORMAL = -NORMAL; }
		BACKLIGHT = t.rgb * tint * 0.35;
		ROUGHNESS = 0.75; SPECULAR = 0.25;
	} else { ALBEDO = t.rgb * 0.8; ROUGHNESS = 0.95; SPECULAR = 0.1; }
}
