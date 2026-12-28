shader_type spatial;
// 장벽 유리면. 먼지 낀 유리와 닦인 거울 유리.
// 남쪽 면(z = face_z)은 반사 카메라(refl)로 진짜 풍경을 비추고, 나머지 면은 하늘을 비춘다.
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D refl : filter_linear, repeat_disable;
uniform bool planar = false;
uniform bool refl_srgb = false;
uniform float face_s = 1.0;      // 1 남쪽 면, -1 북쪽 면
uniform bool use_mask = false;
uniform sampler2D mask : filter_linear, repeat_disable;
uniform vec2 clean_a = vec2(0.0);   // 로봇 본대가 닦은 x 범위
uniform vec2 clean_b = vec2(0.0);
uniform sampler2D smap : filter_nearest, repeat_disable;   // 끝낸 섹터 지도: 가로 1000열, 세로 (열/1000)*50 + 행
uniform bool use_smap = false;
uniform float flash = 0.0;
uniform float night = 0.0;
uniform vec3 dust_a : source_color = vec3(0.49, 0.41, 0.32);
uniform vec3 dust_b : source_color = vec3(0.76, 0.67, 0.54);

varying vec3 wpos;
varying vec3 wn;

float h1(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	bool front = wn.z * face_s > 0.9 && wpos.z * face_s > 0.0;
	bool side = abs(wn.z) > 0.9;
	vec2 p = side ? wpos.xy : wpos.zy;
	if (front) {   // 170 km짜리 상자의 보간 오차를 피하려고 시선과 벽의 교점을 직접 구한다
		vec3 rd = (INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz;
		float tt = (wpos.z - CAMERA_POSITION_WORLD.z) / rd.z;
		p = CAMERA_POSITION_WORLD.xy + rd.xy * tt;
	}
	float dist = length(VERTEX);
	float px = max(fwidth(p.x), fwidth(p.y));
	float n0 = texture(noise_tex, p * 0.013).r;
	float n1 = texture(noise_tex, p * 0.085).r;
	float n2 = texture(noise_tex, p * 0.47).g;
	float st = texture(noise_tex, p * vec2(0.115, 0.030)).b;

	// ── 먼지 양 ──
	float m = 1.0;
	float foam = 0.0;
	if (front && !use_mask) {
		float wob = (n0 - 0.5) * 7.0 + (n2 - 0.5) * 1.2 + sin(p.y * 0.045) * 2.0;
		float d1 = min(p.x - clean_a.x, clean_a.y - p.x) + wob * step(abs(clean_a.y - clean_a.x), 1e9) * step(0.01, clean_a.y - clean_a.x);
		float d2 = min(p.x - clean_b.x, clean_b.y - p.x) + wob * step(0.01, clean_b.y - clean_b.x);
		float dd = max(clean_a.y > clean_a.x ? d1 : -99.0, clean_b.y > clean_b.x ? d2 : -99.0);
		m = 1.0 - step(0.0, dd);
		foam = exp(-abs(dd) * 2.2) * step(dd, 0.35);
		if (use_smap) {
			int c = int(floor(p.x / 10.0)) + 8500;   // 서쪽 끝(x = -85000)부터 센다
			if (face_s < 0.0) { c = 33999 - c; }
			int r = int(floor(p.y / 10.0));
			if (c >= 0 && c < 34000 && r >= 0 && r < 50) {
				if (texelFetch(smap, ivec2(c % 1000, (c / 1000) * 50 + r), 0).r > 0.5) { m = 0.0; foam = 0.0; }
			}
		}
	}
	if (use_mask) {
		float o = 0.55 / 40.0;
		vec2 q = vec2(face_s > 0.0 ? UV.x : 1.0 - UV.x, 1.0 - UV.y);   // 마스크는 1이 닦임. 가로는 x, 세로는 높이
		m = 1.0 - (texture(mask, q).r * 0.28 + (texture(mask, q + vec2(o, o)).r + texture(mask, q + vec2(-o, o)).r + texture(mask, q + vec2(o, -o)).r + texture(mask, q + vec2(-o, -o)).r) * 0.18);
		float mm = m + (n2 - 0.5) * 0.26 * smoothstep(0.0, 0.25, m) * (1.0 - smoothstep(0.75, 1.0, m));
		foam = smoothstep(0.30, 0.44, mm) * (1.0 - smoothstep(0.46, 0.60, mm));
		m = smoothstep(0.42, 0.60, mm);
	}

	// ── 유리 판과 멀리언 ──
	vec2 id = floor(p / 2.5);
	vec2 f = fract(p / 2.5);
	vec2 e = min(f, 1.0 - f) * 2.5;
	vec2 id2 = floor(p / 10.0 + 0.5);
	vec2 e2 = abs(p - id2 * 10.0);
	float w1 = 0.045, w2 = 0.09;
	float line = 1.0 - smoothstep(w1, w1 + px * 1.4, min(e.x, e.y));
	line = max(line, 1.0 - smoothstep(w2, w2 + px * 1.4, min(e2.x, e2.y)));
	line *= clamp(0.30 / max(px, 0.0001), 0.12, 1.0);
	float ao = exp(-min(e.x, e.y) * 7.0) * clamp(0.2 / max(px, 0.0001), 0.0, 1.0);

	// ── 먼지 색: 창틀 아래쪽에 쌓이고 세로로 흘러내린다 ──
	float pile = exp(-f.y * 2.5 * 1.9);
	float dn = clamp(n1 * 0.42 + n2 * 0.30 + n0 * 0.28, 0.0, 1.0);
	vec3 dust = mix(dust_a, dust_b, dn);
	dust *= 0.82 + 0.30 * smoothstep(0.25, 0.8, st);
	dust = mix(dust, dust_b * 1.04, pile * 0.55);
	dust *= 0.965 + 0.07 * h1(id + 0.5);
	// 빗물이 흘러내린 가는 자국으로 유리가 조금씩 드러난다
	float drip = smoothstep(0.70, 0.96, texture(noise_tex, p * vec2(0.62, 0.021) + 0.3).b) * smoothstep(0.0, 0.5, f.y + n1 * 0.6);
	float smear = smoothstep(0.62, 1.0, n0 * 0.55 + n1 * 0.55);
	float cover = m * clamp(0.80 + 0.16 * n2 + 0.22 * pile - 0.26 * drip - 0.20 * smear, 0.0, 1.0);

	// ── 거울 ──
	vec3 V = normalize(VIEW);
	float ndv = clamp(dot(normalize(NORMAL), V), 0.0, 1.0);
	float F = 0.76 + 0.24 * pow(1.0 - ndv, 3.0);
	vec3 tint = vec3(0.86, 0.96, 1.0);
	vec3 glass_alb = vec3(0.012, 0.028, 0.040);
	vec3 mirror = vec3(0.0);
	float metal = 0.0;
	vec2 tilt = (vec2(h1(id + 3.1), h1(id + 9.7)) - 0.5) * 0.011;
	vec2 wav = (vec2(texture(noise_tex, p * 0.05 + 0.2).r, texture(noise_tex, p * 0.05 + 0.7).r) - 0.5) * 0.010;
	if (planar && front) {
		vec2 uv = vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y) + tilt + wav;
		vec3 r = texture(refl, clamp(uv, 0.002, 0.998)).rgb;
		if (refl_srgb) { r = pow(r, vec3(2.2)); }
		mirror = min(r, vec3(1.9)) * F * tint;
	} else {
		metal = 1.0;
		glass_alb = vec3(0.62, 0.78, 0.88);
	}
	float clean = 1.0 - cover;
	vec3 frame_c = vec3(0.045, 0.050, 0.055);
	vec3 col = mix(glass_alb, dust, cover);
	col = mix(col, vec3(0.90, 0.95, 0.96), foam * 0.38);
	col *= 1.0 - ao * 0.35 * m;
	col = mix(col, mix(frame_c, dust * 0.72, m * 0.62), line);
	ALBEDO = col;
	METALLIC = metal * clean * (1.0 - line) * (1.0 - foam);
	ROUGHNESS = mix(mix(0.05, 0.90, cover), 0.45, line * (1.0 - m * 0.8));
	SPECULAR = 0.5;
	// 완료된 섹터에 한 번 지나가는 광택
	float band = exp(-pow((p.x + p.y * 0.6) / 10.0 - floor((p.x + p.y * 0.6) / 10.0) - (1.0 - flash), 2.0) * 60.0) * step(0.001, flash);
	EMISSION = mirror * clean * (1.0 - line) * (1.0 - foam * 0.8) + vec3(1.0, 0.97, 0.88) * band * flash * 1.6;
	if (night > 0.001) {   // 밤: 유리 안쪽 방에 불이 켜진다. 먼지가 덮인 곳은 희미하게만 샌다
		vec2 rm = floor(p / vec2(5.0, 2.5));
		vec2 rf = fract(p / vec2(5.0, 2.5));
		float on = step(0.58, h1(rm + 21.0)) * (0.35 + 0.65 * h1(rm + 5.0));
		float block = smoothstep(0.30, 0.62, texture(noise_tex, rm * vec2(0.013, 0.021)).r);
		vec3 lampc = mix(vec3(1.0, 0.42, 0.11), vec3(1.0, 0.68, 0.34), h1(rm + 13.0));
		lampc = mix(lampc, vec3(0.45, 0.75, 1.0), step(0.93, h1(rm + 31.0)));
		float shape = (0.45 + 0.75 * smoothstep(0.1, 0.95, rf.y)) * (0.75 + 0.5 * exp(-pow((rf.x - 0.5) * 2.6, 2.0)));
		float seen = smoothstep(2.0, 7.0, px);
		float amt = mix(on * shape, 0.24, seen) * block;
		EMISSION += lampc * amt * night * (1.0 - line * (1.0 - seen)) * mix(0.34, 1.05, clean) * (1.0 - foam);
	}
	if (side) {
		vec3 nn = vec3((n2 - 0.5) * 0.30 * cover + tilt.x * 2.0 * clean, (texture(noise_tex, p * 0.47 + 0.5).g - 0.5) * 0.30 * cover + tilt.y * 2.0 * clean, 1.0);
		nn.xy += sign(f - 0.5) * vec2(step(e.x, e.y), step(e.y, e.x)) * line * -0.45;
		nn.z *= sign(wn.z);
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(nn), 0.0)).xyz);
	}
}
