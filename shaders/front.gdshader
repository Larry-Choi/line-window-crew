shader_type spatial;
// 1층 상가 띠: 상자 하나에 가게 셋. 간판 글자, 차양, 불 켜진 진열창. INSTANCE_CUSTOM = (씨앗, -, -, -)
uniform vec3 size = vec3(19.6, 4.2, 1.5);
uniform float night = 0.0;
varying vec3 lp;
varying vec3 ln;
varying vec3 lv;
varying flat float seed;
float h1(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void vertex() {
	lp = VERTEX * size;
	ln = NORMAL;
	seed = INSTANCE_CUSTOM.x;
	lv = VERTEX * size - (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz * size;
}
vec3 hue(float t) { return 0.52 + 0.48 * cos(6.2831 * (t + vec3(0.0, 0.33, 0.67))); }
// 획이 이어진 네모난 글자 하나
float glyph(vec2 u, float s) {
	if (u.x < 0.12 || u.x > 0.88 || u.y < 0.10 || u.y > 0.90) return 0.0;
	vec2 g = floor((u - vec2(0.12, 0.10)) / vec2(0.76, 0.80) * vec2(5.0, 6.0));
	float v = 0.0;
	if (mod(g.y, 2.0) < 0.5) v = step(0.30, h1(vec2(g.y, s)));
	if (mod(g.x, 2.0) < 0.5) v = max(v, step(0.52, h1(vec2(g.x + 11.0, s + floor(g.y / 2.0)))));
	return v;
}
void fragment() {
	vec3 c = vec3(0.34, 0.32, 0.30);
	vec3 em = vec3(0.0);
	float rough = 0.8;
	if (abs(ln.z) > 0.5) {
		float x = lp.x * sign(ln.z) + size.x * 0.5;
		float y = lp.y + size.y * 0.5;
		float w = size.x / 3.0;
		float id = floor(x / w);
		float u = fract(x / w) * w;         // 0 ~ w 미터
		float s = seed * 100.0 + id * 7.0;
		vec3 key = hue(h1(vec2(s, 1.0)));
		float post = step(u, 0.22) + step(w - 0.22, u);
		if (y > 3.05) {                     // 간판
			vec3 bg = mix(key * 0.32, vec3(0.05, 0.06, 0.07), step(0.5, h1(vec2(s, 2.0))));
			float n = 4.0 + floor(h1(vec2(s, 3.0)) * 4.0);
			float gw = 0.78;
			float gx = (u - (w - n * gw) * 0.5) / gw;
			float t = 0.0;
			if (gx > 0.0 && gx < n) t = glyph(vec2(fract(gx), (y - 3.18) / 0.82), floor(gx) + s * 3.0);
			vec3 ink = mix(vec3(1.0, 0.95, 0.85), key * 1.3, step(0.55, h1(vec2(s, 4.0))));
			c = mix(bg, ink * 0.6, t);
			em = ink * t * (0.55 + 1.7 * night) + bg * 0.25 * night;
		} else if (y > 2.55) {              // 차양
			float k = step(0.5, fract(u / 0.62));
			c = mix(vec3(0.86, 0.84, 0.80), key * 0.72, k) * (0.72 + 0.5 * (y - 2.55));
		} else if (post > 0.5 || y < 0.30) {
			c = vec3(0.22, 0.21, 0.20);
		} else {
			float door = step(abs(u - w * 0.80), 0.55);
			float mull = step(0.04, abs(fract(u / 1.45) - 0.5)) * step(0.05, abs(y - 2.05));
			// 진열창 안: 시선 방향으로 뒷벽까지 들어가 선반을 그린다
			vec3 d = normalize(lv);
			float dep = 2.2;
			vec3 o = vec3(lp.xy, 0.0) + d * (dep / max(abs(d.z), 0.08));
			vec2 b = vec2(o.x * sign(ln.z) + size.x * 0.5, o.y + size.y * 0.5);
			float shelf = step(0.88, fract(b.y / 0.62));
			float item = step(0.30, h1(vec2(floor(b.x / 0.24), floor(b.y / 0.62) + s))) * step(fract(b.y / 0.62), 0.30 + 0.5 * h1(vec2(floor(b.x / 0.24) + 3.0, floor(b.y / 0.62))));
			vec3 in_c = mix(vec3(0.80, 0.66, 0.46), hue(h1(vec2(floor(b.x / 0.24), floor(b.y / 0.62) + s + 5.0))) * 0.7, item);
			in_c = mix(in_c, vec3(0.34, 0.24, 0.16), shelf);
			float open = step(0.16, h1(vec2(s, 9.0)));
			c = in_c * 0.10;
			em = in_c * vec3(1.0, 0.86, 0.66) * mix(0.03, 0.30 + 0.55 * night, open);
			c = mix(c, vec3(0.12, 0.13, 0.14), (1.0 - mull) * 0.95);
			em *= mull;
			if (door > 0.5) {
				float fr = step(0.47, abs(u - w * 0.80)) + step(2.30, y);
				c = mix(c, vec3(0.16, 0.10, 0.06), clamp(fr, 0.0, 1.0));
				em *= 1.0 - clamp(fr, 0.0, 1.0);
			}
			rough = 0.12;
		}
	}
	ALBEDO = c;
	EMISSION = em;
	ROUGHNESS = rough;
}
