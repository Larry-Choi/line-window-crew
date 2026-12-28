shader_type spatial;
// 땅 전체를 한 셰이더로: 모래 언덕, 벽 앞 콘크리트 보도, 작업 도로, 건물 터, 두 장벽 사이 도시 바닥.
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool displaced = true;
uniform vec2 center = vec2(0.0);
uniform vec3 pads[8];
uniform vec3 sand_lo : source_color = vec3(0.68, 0.52, 0.36);
uniform vec3 sand_hi : source_color = vec3(0.87, 0.73, 0.55);
uniform vec3 concrete : source_color = vec3(0.60, 0.57, 0.53);
uniform vec3 asphalt : source_color = vec3(0.21, 0.21, 0.22);

varying vec3 wpos;

float h1(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(h1(i), h1(i + vec2(1.0, 0.0)), u.x), mix(h1(i + vec2(0.0, 1.0)), h1(i + vec2(1.0, 1.0)), u.x), u.y);
}
float shore(vec2 p) { return p.x + (vn(p / 34.0) - 0.5) * 14.0; }
float height(vec2 p) {
	float area = smoothstep(168.0, 460.0, abs(p.y));
	float near_c = 1.0 - smoothstep(900.0, 1350.0, distance(p, center));
	vec2 q = p + vec2(vn(p / 260.0), vn(p / 260.0 + 7.3)) * 130.0;
	float a = 1.0 - abs(2.0 * vn(vec2(q.x / 520.0, q.y / 165.0)) - 1.0);
	float b = 1.0 - abs(2.0 * vn(vec2(q.x / 180.0 + 3.0, q.y / 66.0)) - 1.0);
	float h = (a * a * 24.0 + b * b * 5.0 + vn(p / 42.0) * 0.9) * area * near_c * smoothstep(-40.0, 120.0, p.x);
	h -= 3.4 * (1.0 - smoothstep(-82.0, -52.0, shore(p)));
	return h;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (displaced) {
		VERTEX.y += height(w.xz);
		w.y += height(w.xz);
	}
	wpos = w;
}

void fragment() {
	vec2 p = wpos.xz;
	float dist = length(VERTEX);
	vec3 n = vec3(0.0, 1.0, 0.0);
	if (displaced) {
		float e = clamp(dist * 0.01, 0.6, 6.0);
		float hx = height(p + vec2(e, 0.0)) - height(p - vec2(e, 0.0));
		float hz = height(p + vec2(0.0, e)) - height(p - vec2(0.0, e));
		n = normalize(vec3(-hx, 2.0 * e, -hz));
	}
	float n0 = texture(noise_tex, p * 0.006).r;
	float n1 = texture(noise_tex, p * 0.045).r;
	float n2 = texture(noise_tex, p * 0.31).g;
	// 모래: 바람 물결
	float warp = texture(noise_tex, p * 0.012).r * 9.0 + n1 * 2.2;
	float ph = dot(p, vec2(0.35, 1.0)) * 5.2 + warp * 6.0;
	float fade = exp(-dist * 0.035);
	float rip = cos(ph);
	vec3 sn = normalize(n + vec3(0.35, 0.0, 1.0) * rip * 0.20 * fade + vec3(n2 - 0.5, 0.0, texture(noise_tex, p * 0.31 + 0.5).g - 0.5) * 0.22 * exp(-dist * 0.012));
	vec3 sand = mix(sand_lo, sand_hi, clamp(n0 * 0.45 + n1 * 0.30 + n2 * 0.25, 0.0, 1.0));
	sand *= 0.93 + 0.07 * sin(ph) * fade;
	float wet = 1.0 - smoothstep(-58.0, -46.0, shore(p));
	sand = mix(sand, sand * vec3(0.52, 0.50, 0.50), wet);
	vec3 col = sand;
	float rough = mix(0.96, 0.35, wet);
	vec3 nn = sn;
	// 모래가 쓸려 와 덮인 정도
	float drift = clamp(n1 * 0.75 + n2 * 0.45, 0.0, 1.0);

	// 벽 앞 보도 (z 100~108)
	float az = abs(p.y);
	float ap = step(99.0, az) * (1.0 - smoothstep(107.7, 108.0, az)) * step(-4.0, p.x);
	// 건물 터
	float pad = 0.0, ring = 0.0;
	for (int i = 0; i < 8; i++) {
		float r = distance(p, pads[i].xy);
		pad = max(pad, 1.0 - smoothstep(pads[i].z - 0.1, pads[i].z + 0.1, r));
		ring = max(ring, 1.0 - smoothstep(0.10, 0.16, abs(r - pads[i].z + 0.9)));
	}
	float paved = max(ap, pad);
	if (paved > 0.0) {
		vec2 cell = p / 2.5;
		vec2 g = abs(fract(cell + 0.5) - 0.5) * 2.5;
		float px = max(fwidth(p.x), fwidth(p.y));
		float joint = (1.0 - smoothstep(0.015, 0.03 + px, min(g.x, g.y))) * clamp(0.12 / max(px, 0.0001), 0.0, 1.0);
		vec3 cc = concrete * (0.80 + 0.18 * h1(floor(cell + 0.5)) + 0.22 * (n2 - 0.5));
		cc = mix(cc, vec3(0.80, 0.16, 0.03), ring * 0.85);
		cc *= 1.0 - joint * 0.6;
		float cover = smoothstep(0.62, 0.95, drift + smoothstep(106.0, 108.0, az) * ap * 0.4);
		float k = paved * (1.0 - cover * 0.85);
		col = mix(col, cc, k);
		rough = mix(rough, 0.72, k);
		nn = normalize(mix(nn, vec3(0.0, 1.0, 0.0) + vec3(n2 - 0.5, 0.0, 0.5 - n2) * 0.06, k));
	}
	// 작업 도로 (|z| 109~117). 서쪽 끝을 돌아 두 벽을 잇는다
	vec2 bq = vec2(-21.0 - p.x, az - 113.0) + 16.0;
	float rz = length(max(bq, 0.0)) + min(max(bq.x, bq.y), 0.0) - 16.0;
	float along = (bq.x > 0.0 && az < 97.0) ? p.y : p.x;
	float road = 1.0 - smoothstep(3.9, 4.15, abs(rz));
	if (road > 0.0) {
		vec3 rc = asphalt * (0.72 + 0.55 * n2);
		float edge = 1.0 - smoothstep(0.05, 0.08 + fwidth(rz), abs(abs(rz) - 3.45));
		float dash = (1.0 - smoothstep(0.06, 0.09 + fwidth(rz), abs(rz))) * step(fract(along / 9.0), 0.45);
		rc = mix(rc, vec3(0.78), edge * 0.8 * step(0.18, n2));
		rc = mix(rc, vec3(0.86, 0.55, 0.08), dash * 0.9 * step(0.15, n2));
		float track = 2.0 - smoothstep(0.0, 0.5, abs(abs(rz - 1.7) - 0.75)) - smoothstep(0.0, 0.5, abs(abs(rz + 1.7) - 0.75));
		float cover = smoothstep(0.55, 1.05, drift + smoothstep(2.6, 4.1, abs(rz)) * 0.55 - track * 0.22);
		float k = road * (1.0 - cover * 0.9);
		col = mix(col, rc, k);
		rough = mix(rough, 0.80, k);
		nn = normalize(mix(nn, vec3(0.0, 1.0, 0.0) + vec3(n2 - 0.5, 0.0, 0.5 - n2) * 0.10, k));
	}
	// 두 장벽 사이 도시 바닥: 가운데 수로, 녹지, 보행로
	if (abs(p.y) < 77.0 && p.x > -2.0) {
		vec2 g = abs(fract(p / 3.0 + 0.5) - 0.5) * 3.0;
		vec3 c2 = vec3(0.50, 0.47, 0.42) * (0.85 + 0.2 * h1(floor(p / 3.0 + 0.5)));
		c2 *= 1.0 - 0.45 * (1.0 - smoothstep(0.02, 0.06, min(g.x, g.y)));
		float green = step(9.0, abs(p.y)) * step(abs(p.y), 17.0) * step(0.12, abs(fract(p.x / 40.0) - 0.5) * 2.0);
		c2 = mix(c2, mix(vec3(0.05, 0.16, 0.035), vec3(0.13, 0.28, 0.06), n2), green);
		float canal = 1.0 - step(6.0, abs(p.y));
		c2 = mix(c2, vec3(0.01, 0.09, 0.12), canal);
		col = c2;
		rough = mix(0.8, 0.06, canal);
		nn = normalize(vec3((n2 - 0.5) * 0.05 * canal, 1.0, (n1 - 0.5) * 0.05 * canal));
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
}
