shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add, fog_disabled;
// Job marker: a tube of light that fades upwards.
uniform vec4 colour : source_color = vec4(1.0, 0.7, 0.2, 0.4);
void fragment() {
	float h = clamp(UV.y * 2.0, 0.0, 1.0);
	float wave = 0.8 + 0.2 * sin(h * 26.0 + TIME * 4.0);
	ALBEDO = colour.rgb;
	ALPHA = colour.a * pow(h, 1.7) * wave;
}
