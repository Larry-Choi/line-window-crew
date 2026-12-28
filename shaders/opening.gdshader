shader_type spatial;
render_mode unshaded;
// 열린 창문: 한 장짜리 면에서 안쪽 방을 시선 방향으로 계산해 깊이를 만든다(인테리어 매핑).
uniform vec3 room = vec3(3.0, 4.0, 5.0);
varying vec3 lp;
varying vec3 lv;
void vertex() {
	lp = VERTEX;
	lv = VERTEX - (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}
void fragment() {
	vec3 d = normalize(lv);
	vec3 o = vec3(lp.xy, 0.0);
	vec3 hs = vec3(room.xy * 0.5, room.z);
	vec3 td = vec3((sign(d.x) * hs.x - o.x) / d.x, (sign(d.y) * hs.y - o.y) / d.y, -hs.z / d.z);
	float t = min(td.x, min(td.y, td.z));
	vec3 q = o + d * t;
	vec3 lamp = vec3(0.0, hs.y - 0.4, -hs.z * 0.55);
	vec3 c;
	if (t == td.z) {
		c = vec3(0.62, 0.60, 0.56);
		vec2 u = q.xy;
		float door = step(abs(u.x), 0.62) * step(u.y, 0.35);
		c = mix(c, vec3(0.10, 0.36, 0.44), door);
		c = mix(c, vec3(0.95, 0.30, 0.08), step(abs(u.y + 0.9), 0.05) * (1.0 - door));
	} else if (t == td.y) {
		c = d.y < 0.0 ? vec3(0.22, 0.24, 0.26) * (0.8 + 0.2 * step(0.5, fract(q.z))) : vec3(0.70, 0.68, 0.64);
	} else {
		c = vec3(0.56, 0.54, 0.50) * (0.85 + 0.15 * step(0.06, fract(q.z / 1.25)));
	}
	float l = 1.0 / (0.45 + dot(q - lamp, q - lamp) * 0.30);
	vec3 col = c * (vec3(1.0, 0.72, 0.42) * l * 1.15 + 0.07);
	float bulb = (1.0 - smoothstep(0.30, 0.36, length(cross(d, lamp - o))));
	col += vec3(1.0, 0.85, 0.6) * bulb * 0.9;
	ALBEDO = col;
}
