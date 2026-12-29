shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// 불꽃 한 발. 인스턴스 하나가 불티 하나: INSTANCE_CUSTOM = (방향과 세기 xyz, 난수), COLOR.r = 꼬리에서 몇 번째인가(0 머리, 1 끝)
uniform float t = 0.0;
uniform float life = 2.4;
uniform float reach = 40.0;
uniform float size = 1.0;
uniform vec3 c1 : source_color = vec3(1.0, 0.6, 0.2);
uniform vec3 c2 : source_color = vec3(1.0, 0.2, 0.1);
uniform float hang = 1.0;      // 1 = 떨어진다, 0 = 모양을 지킨다
varying float k;
varying float rnd;
varying float tail;
void vertex() {
	rnd = INSTANCE_CUSTOM.w;
	tail = COLOR.r;
	float l = life * (0.72 + 0.28 * rnd);
	k = clamp(t / l, 0.0, 1.0);
	float q = max(t - tail * (0.10 + 0.30 * hang) * (0.5 + 0.5 * k), 0.0);   // 꼬리는 조금 전에 지나간 자리
	vec3 c = INSTANCE_CUSTOM.xyz * reach * (1.0 - exp(-3.4 * q)) / (1.0 - exp(-3.4 * 1.2));
	c.y -= (1.6 + 7.0 * hang) * q * q * 0.5;
	vec3 r = INV_VIEW_MATRIX[0].xyz;
	vec3 u = INV_VIEW_MATRIX[1].xyz;
	float s = size * (1.0 - 0.70 * k) * (1.0 - 0.55 * tail);
	VERTEX = c + (r * VERTEX.x + u * VERTEX.y) * s;
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = exp(-d * d * 5.0) - 0.0067;
	float tw = mix(1.0, step(0.45, fract(rnd * 31.0 + TIME * (6.0 + rnd * 5.0))), smoothstep(0.45, 0.8, k));
	vec3 c = mix(mix(vec3(1.0), c1, smoothstep(0.0, 0.10, k)), c2, smoothstep(0.35, 0.8, k));
	ALBEDO = c * max(a, 0.0) * 4.6 * tw * (1.0 - 0.80 * tail) * (1.0 - smoothstep(0.65, 1.0, k));
}
