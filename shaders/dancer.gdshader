shader_type spatial;
render_mode cull_disabled;
// 바람 인형. 몸통은 y, 두 팔은 COLOR.r(1)과 UV2.x(팔을 따라 0~1), 머리 술은 COLOR.g(1)
uniform vec3 base : source_color = vec3(0.9, 0.2, 0.1);
uniform vec3 trim : source_color = vec3(1.0, 0.8, 0.1);
uniform float seed = 0.0;
uniform float beat = 0.0;
uniform float tall = 6.4;
varying vec2 vuv;
varying float part;
float n1(float x) { return sin(x) * 0.6 + sin(x * 2.3 + 1.7) * 0.4; }
// 높이 h까지 휘어 올라간 자리와 그곳의 기울기
void spine(float h, float t, out vec3 p, out vec3 dir) {
	p = vec3(0.0);
	dir = vec3(0.0, 1.0, 0.0);
	float puff = 0.80 + 0.20 * n1(t * 1.3 + seed) + 0.25 * beat;
	for (int i = 0; i < 10; i++) {
		float f = (float(i) + 0.5) / 10.0 * h / tall;
		float a = f * f * 1.5 * n1(t * 2.6 - f * 3.2 + seed) / max(puff, 0.5) + f * 0.35 * sin(t * 6.1 - f * 7.0);
		float b = f * f * 1.1 * n1(t * 2.1 - f * 2.6 + seed * 1.9 + 2.0) / max(puff, 0.5);
		dir = normalize(vec3(sin(a), cos(a) * cos(b), sin(b)));
		p += dir * h / 10.0;
	}
}
void vertex() {
	float t = TIME * 1.15 + seed * 7.0;
	vec3 p;
	vec3 d;
	part = COLOR.g;
	vuv = UV;
	float h = COLOR.r > 0.5 ? tall * 0.60 : min(VERTEX.y, tall);
	spine(h, t, p, d);
	vec3 r = normalize(cross(d, vec3(0.0, 0.0, 1.0)));
	vec3 f = cross(r, d);
	vec3 v = VERTEX;
	if (COLOR.r > 0.5) {
		float s = UV2.x;
		float sg = sign(UV2.y);
		float up = 1.1 * s * s * (1.0 + 0.8 * n1(t * 4.3 - s * 3.0 + sg * 1.3 + seed) + 1.2 * beat);
		VERTEX = p + r * v.x + d * (v.y + up) + f * (v.z + s * s * 0.8 * n1(t * 3.1 + sg + seed));
		NORMAL = normalize(r * NORMAL.x + d * NORMAL.y + f * NORMAL.z);
	} else {
		float over = max(VERTEX.y - tall, 0.0);
		vec2 out_ = COLOR.g > 0.5 ? v.xz * (1.0 + over * (0.9 + 0.7 * sin(t * 9.0 + v.x * 9.0))) : v.xz;
		VERTEX = p + r * out_.x + f * out_.y + d * over * (0.8 + 0.3 * sin(t * 8.0 + v.z * 7.0));
		NORMAL = normalize(r * NORMAL.x + d * 0.15 + f * NORMAL.z);
	}
}
void fragment() {
	vec3 c = base;
	if (part > 0.5) {
		c = trim;
	} else if (vuv.y > -0.5) {   // 얼굴: 앞(-Z)
		vec2 q = vec2((fract(vuv.x) - 0.5) * 7.0, (vuv.y - 0.855) * 22.0);
		float e = min(length((q - vec2(0.42, 0.45)) * vec2(1.0, 0.8)), length((q - vec2(-0.42, 0.45)) * vec2(1.0, 0.8)));
		c = mix(c, vec3(1.0), 1.0 - smoothstep(0.26, 0.29, e));
		float e2 = min(length(q - vec2(0.38, 0.40)), length(q - vec2(-0.46, 0.40)));
		c = mix(c, vec3(0.02), 1.0 - smoothstep(0.10, 0.13, e2));
		float m = length((q - vec2(0.0, -0.30)) * vec2(0.85, 1.0));
		float smile = (1.0 - smoothstep(0.50, 0.53, m)) * step(q.y, -0.30);
		c = mix(c, vec3(0.03), smile);
		c = mix(c, trim, smoothstep(0.985, 0.99, vuv.y));
		c *= 0.93 + 0.07 * sin(vuv.y * 120.0);
	}
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ALBEDO = c;
	ROUGHNESS = 0.62;
	SPECULAR = 0.35;
	EMISSION = c * 0.10;
	BACKLIGHT = c * 0.45;
}
