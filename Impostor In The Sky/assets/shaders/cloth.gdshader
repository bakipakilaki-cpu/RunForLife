shader_type spatial;
render_mode cull_disabled;
// Coats, scarves and awnings: any color, with the weave of a real cloth.
uniform sampler2D weave_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D weave_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 dye : source_color = vec3(1.0);
uniform vec3 dye2 : source_color = vec3(1.0);
uniform float stripes = 0.0;
uniform float scale = 1.0;
uniform float wool = 0.0;
uniform float wave = 0.0;
uniform float folds = 0.0;          // the long folds of a coat
varying vec3 own;
void vertex() {
	own = VERTEX;
	if (wave > 0.0) { VERTEX.y += wave * COLOR.a * (sin(TIME * 2.2 + VERTEX.x * 3.0) + 0.6 * sin(TIME * 3.7 + VERTEX.x * 7.0 + VERTEX.z * 2.0)); }
}
void fragment() {
	vec3 c = texture(weave_c, UV * scale).rgb;
	float l = dot(c, vec3(0.3, 0.6, 0.1));
	float m = dot(textureLod(weave_c, UV * scale, 9.0).rgb, vec3(0.3, 0.6, 0.1));
	float k = mix(1.0, clamp(l / m, 0.4, 1.7), mix(0.9, 0.35, wool));
	vec3 d = dye;
	if (stripes > 0.0) { d = mix(dye, dye2, smoothstep(0.48, 0.52, abs(fract(UV.x * stripes) * 2.0 - 1.0))); }
	ALBEDO = d * k * mix(0.55, 1.0, COLOR.b);
	NORMAL_MAP = texture(weave_n, UV * scale).rgb;
	if (folds > 0.0) {
		float t = atan(own.x, own.z);
		float low = smoothstep(1.02, 0.62, own.y) * folds;
		float w = t * 7.0 + 1.7 * sin(t * 2.0 + 0.6) + 0.5 * sin(own.y * 6.0 + t);
		NORMAL_MAP.x = clamp(NORMAL_MAP.x + 0.26 * low * cos(w) + 0.10 * low * cos(w * 2.3 + own.y * 5.0), 0.0, 1.0);
		ALBEDO *= 1.0 - 0.38 * low * smoothstep(0.1, -1.0, sin(w)) - 0.10 * smoothstep(0.62, 0.50, own.y);
	}
	NORMAL_MAP_DEPTH = 0.9;
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
	RIM = 0.12 * wool; RIM_TINT = 0.8;
}
