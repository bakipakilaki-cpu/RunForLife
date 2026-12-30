shader_type spatial;
// The street: COLOR.r stones, COLOR.g flat stones, COLOR.b grass; earth where nothing else is.
uniform sampler2D stone_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D flat_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D flat_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = at.xz;
	float big = texture(noise, p * 0.037).r;
	float mid = texture(noise, p * 0.17 + 0.3).r;
	vec3 arm = texture(stone_a, p / 2.9).rgb;
	float gap = 1.0 - smoothstep(0.35, 0.85, arm.r);
	float s = smoothstep(0.35, 0.65, COLOR.r + (mid - 0.5) * 0.7 - gap * 0.25);
	float f = smoothstep(0.45, 0.55, COLOR.g + (mid - 0.5) * 0.1);
	float g = smoothstep(0.35, 0.65, COLOR.b + (mid - 0.5) * 0.9);
	vec3 c = texture(earth_c, p / 2.7).rgb * vec3(0.78, 0.72, 0.62);
	vec3 n = texture(earth_n, p / 2.7).rgb;
	float r = 0.95;
	c = mix(c, texture(grass_c, p / 3.1).rgb * vec3(0.52, 0.60, 0.34), g);
	n = mix(n, texture(grass_n, p / 3.1).rgb, g);
	vec3 st = texture(stone_c, p / 2.9).rgb * mix(vec3(0.80, 0.76, 0.70), vec3(1.05, 1.0, 0.93), mid);
	c = mix(c, st, s);
	n = mix(n, texture(stone_n, p / 2.9).rgb, s);
	r = mix(r, arm.g * mix(0.72, 1.0, big), s);
	c = mix(c, texture(flat_c, p / 3.4).rgb * vec3(0.88, 0.84, 0.78), f);
	n = mix(n, texture(flat_n, p / 3.4).rgb, f);
	r = mix(r, 0.68, f);
	ALBEDO = c * (0.78 + 0.44 * big);
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = 1.25;
	AO = mix(1.0, arm.r, s);
	AO_LIGHT_AFFECT = 0.5;
	ROUGHNESS = r;
	SPECULAR = 0.4;
}
