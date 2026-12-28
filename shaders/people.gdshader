shader_type spatial;
render_mode cull_disabled;
// 거리를 걷는 주민. 한 메시를 여러 번 그리고 걷는 자리와 다리 움직임은 여기서 계산한다.
// INSTANCE_CUSTOM = (씨앗, 속도 부호 포함, 걷는 줄 z, 옷 색)
uniform float cx = 0.0;        // 이 묶음이 놓인 월드 x
uniform float span = 320.0;
uniform float crowd = 0.5;      // 지금 거리에 나온 비율(시간대)
uniform float east = 170000.0;  // 도시가 끝나는 x
varying vec3 col;
vec3 hue(float t) { return 0.50 + 0.42 * cos(6.2831 * (t + vec3(0.0, 0.33, 0.67))); }
void vertex() {
	vec4 k = INSTANCE_CUSTOM;
	float dir = sign(k.y);
	float at = mod(k.x * span + TIME * k.y - cx, span) - span * 0.5;
	float ph = TIME * abs(k.y) * 4.4 + k.x * 40.0;
	float zone = UV.x;   // COLOR는 OpenGL에서 묶음 색과 곱해져 0이 된다
	vec3 v = VERTEX;
	float big = 0.90 + 0.20 * fract(k.x * 17.3);
	// 다리·팔 흔들기: UV2.x = 부호, UV2.y = 축 높이
	if (abs(UV2.x) > 0.5) {
		float a = sin(ph) * 0.55 * UV2.x;
		float dy = v.y - UV2.y;
		v.z += dy * -sin(a);
		v.y = UV2.y + dy * cos(a);
	}
	v.y += abs(cos(ph)) * 0.035;
	v *= big;
	// 앞이 -Z인 메시를 걷는 쪽(±x)으로 돌린다
	VERTEX = vec3(-v.z * dir + at, v.y, v.x * dir + k.z + sin(k.x * 60.0) * 0.5);
	NORMAL = vec3(-NORMAL.z * dir, NORMAL.y, NORMAL.x * dir);
	// 도시 밖(서쪽 바다와 모래밭, 동쪽 끝)과 지금 집에 있는 사람은 그리지 않는다
	float wx = at + cx;
	if (wx < 5.0 || wx > east - 5.0 || fract(k.x * 57.3 + k.w * 11.9) > crowd) { VERTEX = vec3(0.0); }
	vec3 shirt = mix(hue(k.w), vec3(0.90, 0.88, 0.83), step(0.62, fract(k.w * 9.1)));
	vec3 pants = mix(vec3(0.10, 0.12, 0.17), vec3(0.45, 0.38, 0.30), step(0.5, fract(k.w * 5.3)));
	if (fract(k.w * 9.1) > 0.80) { pants = shirt * 0.95; }     // 긴 흰 옷
	vec3 skin = mix(vec3(0.42, 0.25, 0.16), vec3(0.86, 0.66, 0.50), fract(k.x * 23.7));
	vec3 hat = mix(vec3(0.07, 0.05, 0.04), hue(k.w + 0.4), step(0.6, fract(k.x * 31.1)));
	col = zone < 0.15 ? pants : (zone < 0.35 ? shirt : (zone < 0.55 ? skin : hat));
}
void fragment() {
	ALBEDO = pow(col, vec3(1.7));
	ROUGHNESS = 0.8;
}
