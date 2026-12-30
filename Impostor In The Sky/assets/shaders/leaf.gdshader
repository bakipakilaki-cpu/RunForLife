shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
// Leaves and grass: they move in the wind and let the sun shine through.
uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(1.0);
uniform float sway = 0.05;
uniform bool cut = true;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * 1.6;
	VERTEX.x += sway * COLOR.a * (sin(t + w.x * 0.7 + w.z * 0.5) + 0.5 * sin(t * 2.7 + w.z * 2.1));
	VERTEX.z += sway * COLOR.a * 0.7 * cos(t * 1.3 + w.x * 0.9);
}
void fragment() {
	vec4 c = cut ? texture(color_map, UV) : vec4(1.0);
	ALBEDO = c.rgb * tint * COLOR.rgb;
	if (cut) { ALPHA = c.a; ALPHA_SCISSOR_THRESHOLD = 0.45; }
	NORMAL = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	ROUGHNESS = 0.62;
	SPECULAR = 0.25;
	BACKLIGHT = c.rgb * tint * 0.55;
}
