shader_type spatial;
// 고양이 털. 꼭짓점 색 = (흰 부분, 줄무늬, 얼룩, 분홍) 가중치. 털색은 아래 값으로 정한다.
uniform vec3 base : source_color = vec3(0.90, 0.52, 0.20);
uniform vec3 stripe : source_color = vec3(0.70, 0.32, 0.08);
uniform vec3 patch_c : source_color = vec3(0.10, 0.08, 0.07);
uniform vec3 white : source_color = vec3(0.95, 0.93, 0.89);
uniform vec3 pink : source_color = vec3(0.90, 0.55, 0.52);
uniform float k_white = 1.0;
uniform float k_stripe = 1.0;
uniform float k_patch = 0.0;
varying vec4 vc;
varying vec3 op;
float h1(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
void vertex() { vc = COLOR; op = VERTEX; }
void fragment() {
	float f = h1(floor(op * vec3(420.0, 170.0, 420.0)));
	vec3 c = mix(base, stripe, vc.g * k_stripe * 0.85);
	c = mix(c, patch_c, smoothstep(0.35, 0.65, vc.b) * k_patch);
	c = mix(c, white, smoothstep(0.30, 0.70, vc.r + (f - 0.5) * 0.18) * k_white);
	c = mix(c, pink, smoothstep(0.4, 0.7, vc.a));
	c *= 0.90 + 0.16 * f;
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = c;
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
	EMISSION = c * rim * 0.10;
}
