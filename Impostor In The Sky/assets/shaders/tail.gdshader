shader_type spatial;
render_mode cull_disabled;
// The long end of the scarf. It hangs down, and it flies behind a player who runs.
uniform sampler2D weave_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D weave_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 dye : source_color = vec3(1.0);
uniform float fly = 0.0;
void vertex() {
	float k = UV.y; float side = VERTEX.x; float len = 0.92 * k;
	float up = mix(0.10, 1.18, fly); float wind = mix(0.35, 1.0, fly);
	float w = TIME * mix(1.8, 9.0, fly) - k * 5.5;
	float bend = up + 0.22 * wind * sin(w) * k;
	vec3 p = vec3(side + 0.10 * k * wind * sin(w * 0.63 + 1.0), -cos(bend) * len, -sin(bend) * len - 0.02 - 0.05 * sin(k * 3.14));
	p.z += side * 0.35 * sin(w * 0.8 + 2.0) * wind;
	VERTEX = p;
	NORMAL = normalize(vec3(-0.35 * cos(w * 0.8), sin(bend) , -cos(bend)));
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = normalize(vec3(0.0, -cos(bend), -sin(bend)));
}
void fragment() {
	vec2 q = UV * vec2(0.6, 3.2);
	float l = dot(texture(weave_c, q).rgb, vec3(0.3, 0.6, 0.1));
	float m = dot(textureLod(weave_c, q, 9.0).rgb, vec3(0.3, 0.6, 0.1));
	float band = step(0.80, UV.y) * step(fract(UV.y * 14.0), 0.5);
	ALBEDO = dye * mix(1.0, clamp(l / m, 0.4, 1.7), 0.35) * mix(1.0, 0.55, band);
	NORMAL_MAP = texture(weave_n, q).rgb;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = 0.95; SPECULAR = 0.15; RIM = 0.12; RIM_TINT = 0.8;
}
