shader_type spatial;
render_mode cull_back, depth_draw_opaque;
// World-space triplanar rock: walls and floor use different scanned textures.

uniform sampler2D wall_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_arm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float wall_scale = 0.22;
uniform float floor_scale = 0.35;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 floor_tint : source_color = vec3(1.0);
uniform float wet = 0.0;
uniform float normal_strength = 1.2;
uniform float floor_start = 0.55;
uniform vec3 glow_color : source_color = vec3(0.0);
uniform float glow_amount = 0.0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 tri_w(vec3 n) {
	vec3 w = pow(abs(n), vec3(5.0));
	return w / (w.x + w.y + w.z + 1e-5);
}

vec4 tri(sampler2D t, vec3 p, vec3 w, float s) {
	return texture(t, p.zy * s) * w.x + texture(t, p.xz * s) * w.y + texture(t, p.xy * s) * w.z;
}

vec3 unpack_n(vec4 c) {
	vec2 xy = c.xy * 2.0 - 1.0;
	xy *= normal_strength;
	return vec3(xy, sqrt(max(0.0, 1.0 - dot(xy, xy))));
}

vec3 tri_n(sampler2D t, vec3 p, vec3 n, vec3 w, float s) {
	vec3 tx = unpack_n(texture(t, p.zy * s));
	vec3 ty = unpack_n(texture(t, p.xz * s));
	vec3 tz = unpack_n(texture(t, p.xy * s));
	tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
	ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
	tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
	return normalize(tx.zyx * w.x + ty.xzy * w.y + tz.xyz * w.z);
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 w = tri_w(n);
	float macro = texture(macro_noise, wpos.xz * 0.021 + wpos.y * 0.013).r;
	float fl = smoothstep(floor_start, floor_start + 0.25, n.y + (macro - 0.5) * 0.3);
	vec3 wa = tri(wall_albedo, wpos, w, wall_scale).rgb * tint;
	vec3 fa = tri(floor_albedo, wpos, w, floor_scale).rgb * floor_tint;
	vec3 warm = tri(wall_arm, wpos, w, wall_scale).rgb;
	vec3 farm = tri(floor_arm, wpos, w, floor_scale).rgb;
	vec3 alb = mix(wa, fa, fl) * mix(0.72, 1.18, macro);
	vec3 arm = mix(warm, farm, fl);
	float wetness = clamp(wet * (0.6 + 0.6 * (1.0 - macro)) + fl * wet * 0.4, 0.0, 1.0);
	ALBEDO = alb * (1.0 - wetness * 0.38);
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.6;
	ROUGHNESS = clamp(arm.g * (1.0 - wetness * 0.75), 0.05, 1.0);
	METALLIC = 0.0;
	SPECULAR = 0.5 + wetness * 0.3;
	vec3 wn = normalize(mix(tri_n(wall_normal, wpos, n, w, wall_scale), tri_n(floor_normal, wpos, n, w, floor_scale), fl));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	EMISSION = glow_color * glow_amount * smoothstep(0.62, 0.9, macro) * (1.0 - fl);
}
