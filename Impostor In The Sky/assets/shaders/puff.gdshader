shader_type spatial;
render_mode cull_back, depth_draw_never, shadows_disabled;
// The little cloud that stays where somebody was caught.
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; VERTEX += NORMAL * 0.05 * sin(TIME * 1.3 + at.x * 5.0 + at.z * 3.0); }
void fragment() {
	float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float n = texture(noise, at.xy * 0.45 + at.z * 0.3 + TIME * 0.02).r;
	ALBEDO = vec3(0.80, 0.82, 0.85);
	ALPHA = smoothstep(0.15, 0.95, f * (0.55 + 0.9 * n)) * 0.62;
	ROUGHNESS = 1.0; SPECULAR = 0.0;
	BACKLIGHT = vec3(0.35);
}
