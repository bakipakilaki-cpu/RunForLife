shader_type spatial;
uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D spec_map : filter_linear_mipmap;
uniform vec3 skin : source_color = vec3(1.0);
void fragment() {
	vec3 c = texture(color_map, UV).rgb;
	float red = smoothstep(0.03, 0.12, c.r - c.b);
	ALBEDO = c * mix(vec3(1.0), skin, red);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	ROUGHNESS = clamp(0.78 - 0.45 * texture(spec_map, UV).r, 0.3, 1.0);
	SPECULAR = 0.35;
	BACKLIGHT = vec3(0.10, 0.03, 0.02) * red;
}
