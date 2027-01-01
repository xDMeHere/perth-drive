shader_type spatial;
uniform sampler2D picture : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
varying float y;
void vertex() { y = VERTEX.y; }
void fragment() { ALBEDO = texture(picture, vec2(UV.x, 1.0 + UV.y)).rgb * 0.9; ROUGHNESS = 1.0; SPECULAR = 0.1; }
