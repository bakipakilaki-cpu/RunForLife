shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, shadows_disabled;
uniform vec3 dye : source_color = vec3(1.0);
void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	ALBEDO = mix(dye, vec3(0.85, 0.95, 1.0), 0.6);
	EMISSION = vec3(0.45, 0.65, 0.8) * edge * 0.7;
	ALPHA = 0.16 + 0.55 * edge;
	ROUGHNESS = 0.6;
}
