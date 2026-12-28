shader_type spatial;
// 장벽 안쪽 면과 구름다리: 층층이 테라스, 녹지, 불 켜진 창.
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 cell = vec2(4.0, 4.0);
uniform float night = 0.0;
varying vec3 wpos;
varying vec3 wn;
float h1(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz; }
void fragment() {
	bool horiz = abs(wn.y) > 0.5;
	vec2 p = abs(wn.z) > 0.5 ? wpos.xy : (horiz ? wpos.xz : wpos.zy);
	vec2 id = floor(p / cell), f = fract(p / cell);
	float px = max(fwidth(p.x), fwidth(p.y));
	float far = smoothstep(0.5, 2.6, px);
	float r = h1(id), r2 = h1(id + 17.0);
	float n = texture(noise_tex, p * 0.17).g;
	float ns = texture(noise_tex, vec2(p.x * 0.045, id.y * 0.37)).r;
	float block = h1(floor(id / vec2(9.0, 11.0)) + 4.0);
	vec3 wall = mix(vec3(0.47, 0.42, 0.36), vec3(0.63, 0.58, 0.51), block);
	// 층마다 튀어나온 슬래브, 그 아래로 들어간 테라스 유리
	float slab = step(0.80, f.y);
	float post = 1.0 - step(0.06, f.x) * step(f.x, 0.94);
	float depth = mix(0.30, 1.0, 1.0 - smoothstep(0.30, 0.80, f.y));
	vec3 glass = vec3(0.045, 0.065, 0.075);
	float lit = step(0.72, r);
	vec3 em = mix(vec3(1.0, 0.58, 0.24), vec3(1.0, 0.80, 0.52), r2) * lit * (0.10 + 0.26 * r2);
	vec3 c = mix(glass, wall * 0.62, step(r, 0.20)) * depth;
	c = mix(c, wall * 0.55 * depth, post);
	em *= (1.0 - post) * (1.0 - slab) * step(0.20, r);
	float rail = step(f.y, 0.26) * step(0.04, f.y);
	c = mix(c, mix(wall * 0.9, vec3(0.20, 0.26, 0.27), step(0.45, block)), rail * 0.85);
	em *= 1.0 - rail * 0.7;
	c = mix(c, wall, slab);
	// 슬래브에서 늘어지는 식물
	float garden = smoothstep(0.40, 0.62, ns);
	float hang = garden * smoothstep(0.0, 0.10, n * 0.62 + (f.y - 0.72) * 1.7 - 0.12) * step(f.y, 0.93);
	float top = garden * step(f.y, 0.34) * smoothstep(0.42, 0.60, n + (0.20 - f.y) * 0.9);
	float leaf = max(hang, top);
	c = mix(c, mix(vec3(0.035, 0.085, 0.022), vec3(0.17, 0.27, 0.07), n) * (0.75 + 0.35 * f.y), leaf);
	em *= 1.0 - leaf;
	vec3 avg = mix(wall * 0.52, vec3(0.13, 0.17, 0.07), garden * 0.45);
	c = mix(c, avg, far);
	em *= 1.0 - far * 0.8;
	if (horiz) { c = mix(wall * 0.8, vec3(0.10, 0.17, 0.05), smoothstep(0.45, 0.6, n)); em = vec3(0.0); }
	c *= mix(0.55, 1.0, smoothstep(0.0, 60.0, wpos.y));
	ALBEDO = c;
	EMISSION = em * (1.0 + 2.4 * night) + mix(vec3(1.0, 0.62, 0.30), vec3(1.0, 0.8, 0.55), block) * 0.05 * night * far;
	ROUGHNESS = mix(mix(0.85, 0.16, (1.0 - slab) * (1.0 - post) * (1.0 - leaf) * (1.0 - rail) * step(0.20, r)), 0.8, far);
}
