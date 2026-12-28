shader_type spatial;
// 홍해. 두 겹 물결 법선, 얕은 곳은 청록, 물가에는 거품.
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wpos;
float h1(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), u.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), u.x), u.y); }
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wpos.xz;
	float s = p.x + 85000.0 + (vn(p / 34.0) - 0.5) * 14.0;
	float off = -57.0 - s;
	vec2 a = vec2(texture(noise_tex, p * 0.030 + TIME * vec2(0.010, 0.004)).g, texture(noise_tex, p * 0.030 + 0.5 + TIME * vec2(0.010, 0.004)).g) - 0.5;
	vec2 b = vec2(texture(noise_tex, p * 0.0071 - TIME * vec2(0.003, 0.002)).r, texture(noise_tex, p * 0.0071 + 0.4 - TIME * vec2(0.003, 0.002)).r) - 0.5;
	float dist = length(VERTEX);
	a *= exp(-dist / 700.0);
	b *= exp(-dist / 3200.0);
	vec3 n = normalize(vec3(a.x * 0.16 + b.x * 0.10, 1.0, a.y * 0.16 + b.y * 0.10));
	vec3 c = mix(vec3(0.05, 0.42, 0.42), vec3(0.004, 0.075, 0.16), smoothstep(2.0, 90.0, off));
	c *= 0.82 + 0.36 * vn(p / 2300.0 + vn(p / 900.0) * 1.5);
	float wave = off * 0.55 + sin(TIME * 0.7 + p.y * 0.05) * 1.6;
	float foam = smoothstep(0.55, 0.95, texture(noise_tex, p * 0.11).g + 0.55 * exp(-abs(wave - 1.5) * 1.1) - 0.15) * (1.0 - smoothstep(2.0, 12.0, off));
	ALBEDO = mix(c, vec3(0.92), foam);
	ROUGHNESS = mix(0.10, 0.8, foam);
	SPECULAR = 0.6;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
