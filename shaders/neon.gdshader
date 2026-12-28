shader_type spatial;
// 세로 간판과 대형 광고판. INSTANCE_CUSTOM = (씨앗, 색, 가로 글자 수/16, 세로 글자 수/16)
uniform float night = 0.0;
varying vec3 lp;
varying vec3 ln;
varying flat vec4 cs;
float h1(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec3 hue(float t) { return 0.50 + 0.50 * cos(6.2831 * (t + vec3(0.0, 0.33, 0.67))); }
void vertex() { lp = VERTEX; ln = NORMAL; cs = INSTANCE_CUSTOM; }
float glyph(vec2 u, float s) {
	if (u.x < 0.12 || u.x > 0.88 || u.y < 0.10 || u.y > 0.90) return 0.0;
	vec2 g = floor((u - vec2(0.12, 0.10)) / vec2(0.76, 0.80) * vec2(5.0, 6.0));
	float v = 0.0;
	if (mod(g.y, 2.0) < 0.5) v = step(0.30, h1(vec2(g.y, s)));
	if (mod(g.x, 2.0) < 0.5) v = max(v, step(0.52, h1(vec2(g.x + 11.0, s + floor(g.y / 2.0)))));
	return v;
}
void fragment() {
	vec3 key = hue(cs.y);
	vec3 bg = mix(vec3(0.035, 0.04, 0.05), key * 0.28, step(0.6, fract(cs.x * 7.3)));
	vec3 c = vec3(0.08);
	vec3 em = vec3(0.0);
	vec2 u = abs(ln.x) > 0.5 ? vec2(lp.z * -sign(ln.x), lp.y) : (abs(ln.z) > 0.5 ? vec2(lp.x * sign(ln.z), lp.y) : vec2(9.0));
	if (u.x < 1.0) {
		u += 0.5;
		vec2 n = floor(cs.zw * 16.0 + 0.5);
		vec2 e = min(u, 1.0 - u) * n;
		float edge = step(min(e.x, e.y), 0.10) * step(0.035, min(e.x, e.y));
		vec2 g = u * n;
		float t = glyph(fract(g), h1(floor(g) + cs.x * 77.0) * 50.0);
		float px = max(fwidth(g.x), fwidth(g.y));
		t = mix(t, 0.42, smoothstep(0.25, 0.9, px));
		vec3 ink = mix(key * 1.25, vec3(1.0, 0.96, 0.88), step(0.7, fract(cs.x * 3.1)));
		float flick = step(0.06, fract(sin(floor(TIME * 9.0) + cs.x * 100.0) * 43.7) + step(fract(cs.x * 5.7), 0.92));
		c = bg * 0.6;
		em = (ink * t + key * edge) * (0.65 + 2.1 * night) * flick + bg * 0.35;
	}
	ALBEDO = c;
	EMISSION = em;
	ROUGHNESS = 0.5;
}
