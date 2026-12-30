shader_type spatial;
// All the hard things of the town: photo color, bumps, shine, and dirt where rain and feet leave it.
uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float bump = 1.0;
uniform float shine = 1.0;
uniform float grime = 0.0;
uniform float gray = 0.0;
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 c = texture(color_map, UV).rgb;
	c = mix(c, vec3(dot(c, vec3(0.3, 0.6, 0.1))), gray) * tint * COLOR.rgb;
	vec3 arm = texture(arm_map, UV).rgb;
	float big = texture(noise, (at.xz + at.yy * 0.7) * 0.043).r;
	float small = texture(noise, vec2(at.x + at.z, at.y * 0.35) * 0.21).r;
	c *= 0.84 + 0.32 * big;
	float low = smoothstep(1.3, 0.0, at.y - small * 0.7) * step(-0.5, at.y);
	c = mix(c, c * vec3(0.50, 0.46, 0.38), clamp(low * 0.75 + smoothstep(0.5, 0.75, small) * 0.35, 0.0, 1.0) * grime);
	ALBEDO = c;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = bump;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = clamp(arm.g * shine, 0.06, 1.0);
	METALLIC = arm.b;
}
