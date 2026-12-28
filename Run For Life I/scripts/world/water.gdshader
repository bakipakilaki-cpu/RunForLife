shader_type spatial;
render_mode cull_disabled, depth_draw_always;
// Dark still cave water with slow ripples and drip rings.

uniform sampler2D ripple : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture;
uniform vec3 deep : source_color = vec3(0.01, 0.03, 0.04);
uniform vec3 shallow : source_color = vec3(0.05, 0.12, 0.13);

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 uv1 = wp.xz * 0.35 + vec2(TIME * 0.012, TIME * 0.008);
	vec2 uv2 = wp.xz * 0.21 - vec2(TIME * 0.009, -TIME * 0.011);
	vec3 n1 = texture(ripple, uv1).xyz * 2.0 - 1.0;
	vec3 n2 = texture(ripple, uv2).xyz * 2.0 - 1.0;
	// drip rings
	vec2 cell = floor(wp.xz * 0.5);
	float h = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	vec2 c = (cell + 0.5 + vec2(h - 0.5, fract(h * 7.3) - 0.5) * 0.6) * 2.0;
	float d = length(wp.xz - c);
	float t = fract(TIME * 0.25 + h);
	float ring = sin((d - t * 1.6) * 40.0) * exp(-abs(d - t * 1.6) * 18.0) * (1.0 - t);
	vec2 rn = normalize(wp.xz - c + 1e-4) * ring * 0.35;
	NORMAL_MAP = normalize(vec3((n1.xy + n2.xy) * 0.18 + rn, 1.0)) * 0.5 + 0.5;
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 world = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float thick = clamp((VERTEX.z - world.z / world.w) * 0.8, 0.0, 1.0);
	vec3 below = texture(screen_tex, SCREEN_UV + (n1.xy + rn) * 0.01).rgb;
	ALBEDO = mix(below * shallow * 4.0, deep, thick);
	ROUGHNESS = 0.03;
	METALLIC = 0.0;
	SPECULAR = 0.7;
}
