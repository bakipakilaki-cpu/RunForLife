shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
// The endless storm under the town: real hills of cloud that roll, with lightning inside. Far away it turns into the sky.
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D heaps : filter_linear_mipmap, repeat_enable;
uniform sampler2D sky : filter_linear, repeat_enable;
uniform float sky_light = 1.0;
uniform vec3 dark : source_color = vec3(0.27, 0.31, 0.38);
uniform vec3 light : source_color = vec3(0.90, 0.89, 0.88);
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.4);
uniform float tall = 26.0;
uniform float fine = 1.0;           // 0 on weak computers
uniform float deep = 0.74;
uniform float gloom = 0.0;          // 1 while a storm is over the town
uniform vec3 gloom_color : source_color = vec3(0.224, 0.251, 0.31);
varying vec3 at;
float puffs(vec2 p, float d) {          // 0..1, round heaps with deep folds between them
	vec2 w = vec2(TIME * 0.9, TIME * 0.6);
	float a = textureLod(noise, (p + w) * 0.0011, 1.0).r;
	vec2 q = p + 30.0 * vec2(a, 0.5 - a);
	float h = a * 0.55 + textureLod(heaps, (q + w * 1.5) * 0.0024, d > 0.5 ? 0.0 : 3.0).r * 0.62;
	if (d > 0.5) { h += textureLod(heaps, (q - w * 1.2) * 0.0113, 0.0).r * 0.16 + textureLod(heaps, (q + w * 2.0) * 0.047, 1.0).r * 0.045; }
	return h;
}
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += (puffs(w.xz, 0.0) - 0.7) * tall;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = at.xz;
	float far = length(p - CAMERA_POSITION_WORLD.xz);
	float e = 1.1 + far * 0.012;
	float h = puffs(p, fine);
	vec3 n = normalize(vec3((h - puffs(p + vec2(e, 0.0), fine)) * tall, e, (h - puffs(p + vec2(0.0, e), fine)) * tall));
	n = normalize(n + vec3(0.0, 0.9, 0.0));
	float sun = clamp(dot(n, normalize(sun_dir)) * 0.9 + 0.1, 0.0, 1.0);
	float open = smoothstep(0.55, 1.20, h);
	vec3 c = mix(dark, light, sun * sun * mix(0.15, 1.0, open)) * mix(0.62, 1.0, open);
	float cell = floor(TIME * 0.7); float r = fract(sin(cell * 91.7) * 4375.5);
	vec2 b = (vec2(fract(sin(cell * 12.9) * 4358.5), fract(sin(cell * 78.2) * 2345.6)) - 0.5) * 420.0;
	float f = step(0.62, r) * exp(-fract(TIME * 0.7) * 9.0) * step(0.3, fract(TIME * 13.0));
	c += vec3(0.75, 0.85, 1.25) * f * exp(-length(p - b) * 0.022) * (1.2 - open);
	vec3 d = normalize(at - CAMERA_POSITION_WORLD);
	vec2 uv = vec2(atan(d.x, -d.z) / TAU, acos(0.03) / PI);
	vec3 s = textureLod(sky, uv, 3.0).rgb * sky_light;
	ALBEDO = mix(c * deep, s, clamp(1.0 - exp(-far * 0.0021), 0.0, 1.0) * smoothstep(1500.0, 500.0, far) + smoothstep(500.0, 1500.0, far));
	ALBEDO = mix(ALBEDO, gloom_color, gloom * 0.97);
}
