shader_type spatial;
// The clothes under the belt stay as they are; the upper part becomes a coat in the color of the player.
uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D spec_map : filter_linear_mipmap;
uniform sampler2D weave_c : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 dye : source_color = vec3(1.0);
uniform vec3 skin : source_color = vec3(1.0);
void fragment() {
	vec3 c = texture(color_map, UV).rgb;
	vec3 lw = vec3(0.3, 0.6, 0.1);
	float k = clamp(dot(c, lw) / max(dot(textureLod(color_map, UV, 5.0).rgb, lw), 0.004), 0.35, 1.6);
	float w = dot(texture(weave_c, UV * 7.0).rgb, lw) / max(dot(textureLod(weave_c, UV, 9.0).rgb, lw), 0.01);
	float red = smoothstep(0.02, 0.09, c.r - c.b) * step(0.16, c.r);
	ALBEDO = mix(c * mix(vec3(1.0), skin, red), dye * mix(1.0, k, 0.75) * mix(1.0, w, 0.7), COLOR.r);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	ROUGHNESS = mix(0.86 - 0.35 * texture(spec_map, UV).r, 0.92, COLOR.r);
	SPECULAR = 0.3;
}
