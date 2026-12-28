shader_type spatial;
// 도시의 고층 건물. 상자 하나를 늘려 쓰고, 겉면은 월드 좌표로 그린다. INSTANCE_CUSTOM = (양식, 색, 씨앗, 옥상)
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float night = 0.0;
varying vec3 wpos;
varying vec3 wn;
varying flat vec4 cs;
float h1(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
	cs = INSTANCE_CUSTOM;
}
vec3 pal(float t) {
	t *= 7.0;
	if (t < 1.0) return vec3(0.66, 0.60, 0.52);
	if (t < 2.0) return vec3(0.72, 0.52, 0.40);
	if (t < 3.0) return vec3(0.50, 0.55, 0.57);
	if (t < 4.0) return vec3(0.78, 0.74, 0.66);
	if (t < 5.0) return vec3(0.36, 0.46, 0.45);
	if (t < 6.0) return vec3(0.70, 0.62, 0.38);
	return vec3(0.58, 0.40, 0.38);
}
void fragment() {
	bool top = abs(wn.y) > 0.5;
	vec2 p = abs(wn.x) > 0.5 ? wpos.zy : wpos.xy;
	float px = max(fwidth(p.x), fwidth(p.y));
	float far = smoothstep(0.5, 2.4, px);
	float n = texture(noise_tex, p * 0.13).g;
	vec3 wall = pal(cs.y);
	int st = int(cs.x * 4.0);
	vec2 cell = st == 0 ? vec2(1.7, 3.4) : (st == 1 ? vec2(3.1, 3.4) : (st == 2 ? vec2(4.4, 3.4) : vec2(2.2, 3.4)));
	vec2 q = p / cell + vec2(cs.z * 37.0, 0.0);
	vec2 id = floor(q), f = fract(q);
	float r = h1(id + cs.z * 91.0), r2 = h1(id + 13.0 + cs.z * 57.0);
	float win;
	if (st == 0) { win = step(0.05, f.x) * step(f.x, 0.95) * step(0.16, f.y); }                                     // 유리 커튼월
	else if (st == 1) { win = step(0.22, f.x) * step(f.x, 0.78) * step(0.28, f.y) * step(f.y, 0.82); }               // 뚫린 창
	else if (st == 2) { win = step(0.06, f.x) * step(f.x, 0.94) * step(0.34, f.y) * step(f.y, 0.90); }               // 발코니
	else { win = step(0.30, f.x) * step(0.10, f.y); }                                                               // 세로 핀
	float lit = step(0.62 - 0.22 * night, r);
	vec3 lamp = mix(vec3(1.0, 0.62, 0.30), mix(vec3(1.0, 0.84, 0.62), vec3(0.62, 0.86, 1.0), step(0.75, r2)), r2);
	vec3 glass = mix(vec3(0.05, 0.075, 0.09), vec3(0.10, 0.16, 0.19), r2);
	vec3 c = wall * (0.82 + 0.26 * n);
	c = mix(c, glass, win);
	if (st == 2) {   // 발코니 난간과 화분
		float rail = step(f.y, 0.30) * step(0.05, f.y);
		c = mix(c, wall * 0.62, rail);
		float leaf = step(0.55, h1(id + 5.0)) * smoothstep(0.42, 0.55, n) * step(f.y, 0.40);
		c = mix(c, vec3(0.08, 0.20, 0.05) + n * 0.10, leaf);
		win *= 1.0 - leaf;
	}
	if (st == 3) { c = mix(c, wall * 1.12, (1.0 - step(0.30, f.x)) * 0.8); }
	float curtain = 0.55 + 0.45 * step(0.35, h1(id + vec2(floor(f.x * 3.0), 3.0)));
	vec3 em = lamp * win * lit * curtain * (0.16 + 0.30 * r2) * (1.0 + 2.6 * night);
	vec3 avg = mix(wall * 0.72, glass, 0.45);
	c = mix(c, avg, far);
	em = mix(em, lamp * 0.05 * (1.0 + 2.6 * night), far);
	// 층 사이 띠 조명
	float band = step(0.5, cs.w) * step(fract(p.y / 27.2 + cs.z), 0.012);
	em += mix(vec3(0.10, 0.75, 0.95), vec3(1.0, 0.35, 0.10), step(0.5, cs.y)) * band * (0.5 + 2.2 * night);
	if (top) {
		float g = smoothstep(0.42, 0.56, texture(noise_tex, wpos.xz * 0.05 + cs.z).r);
		c = mix(vec3(0.40, 0.38, 0.35), mix(vec3(0.06, 0.13, 0.03), vec3(0.16, 0.26, 0.07), n), g * step(0.35, cs.w));
		em = vec3(0.0);
		win = 0.0;
	}
	c *= mix(0.62, 1.0, smoothstep(0.0, 50.0, wpos.y));
	ALBEDO = c;
	EMISSION = em;
	ROUGHNESS = mix(0.85, 0.14, win * (1.0 - far));
	METALLIC = 0.0;
	SPECULAR = 0.5;
}
