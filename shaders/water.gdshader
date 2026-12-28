shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// 초대형 장비의 물: 빗줄기 커튼(kind 0), 물기둥(1), 해일의 앞면(2), 해일 뒤의 물(3)
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform int kind = 0;
uniform float fade = 1.0;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 uv = UV;
	vec3 c = vec3(0.75, 0.88, 0.95);
	float a = 0.0;
	float r = 0.25;
	vec3 em = vec3(0.0);
	if (kind == 0) {
		float s = texture(noise_tex, vec2(wpos.x * 0.055, wpos.y * 0.0040 + TIME * 1.35)).g;
		float s2 = texture(noise_tex, vec2(wpos.x * 0.16 + 0.3, wpos.y * 0.010 + TIME * 2.1)).b;
		a = smoothstep(0.42, 0.85, s * 0.6 + s2 * 0.5) * 0.75;
		float s3 = texture(noise_tex, vec2(wpos.x * 0.011 + 0.7, wpos.y * 0.0016 + TIME * 0.5)).r;
		a = max(a, 0.20) * (0.55 + 0.75 * s3);
		float edge = 0.5 - abs(uv.x - 0.5) + (s3 - 0.5) * 0.10;   // 가장자리와 위아래는 흩어진다
		a *= smoothstep(0.02, 0.26, edge) * smoothstep(0.0, 0.10, uv.y) * smoothstep(1.0, 0.93, uv.y);
	} else if (kind == 1) {
		float s = texture(noise_tex, vec2(uv.x * 5.0, wpos.y * 0.0016 + TIME * 1.7)).g;
		float s2 = texture(noise_tex, vec2(uv.x * 11.0, wpos.y * 0.005 + TIME * 3.1)).r;
		float rim = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
		c = mix(vec3(0.35, 0.75, 1.0), vec3(1.0), smoothstep(0.35, 0.8, s * 0.6 + s2 * 0.45));
		a = clamp(0.55 + 0.45 * s2 - rim * 0.45, 0.0, 1.0);
		em = c * (0.55 + 0.5 * s2);
	} else {
		float n = texture(noise_tex, wpos.xz * 0.006 + vec2(0.0, TIME * 0.05)).g;
		float up = texture(noise_tex, vec2(uv.x * 9.0 + wpos.z * 0.004, uv.y * 1.6 + TIME * (kind == 2 ? 0.9 : 0.15))).g;
		vec3 deep = vec3(0.01, 0.16, 0.24), mid = vec3(0.03, 0.42, 0.48);
		c = mix(deep, mid, clamp(uv.y * 0.9 + n * 0.4 - 0.2, 0.0, 1.0));
		float foam = kind == 2 ? smoothstep(0.62, 0.86, up * 0.55 + uv.y * uv.y * 0.72) : smoothstep(0.66, 0.90, n * 0.5 + texture(noise_tex, wpos.xz * 0.021 - TIME * 0.03).r * 0.55);
		c = mix(c, vec3(0.92, 0.97, 0.98), foam);
		a = 1.0;
		r = mix(0.12, 0.8, foam);
		em = c * 0.30;
		vec2 g = vec2(up - 0.5, n - 0.5) * 0.5;
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(g.x, 0.0, g.y, 0.0)).xyz);
	}
	ALBEDO = c;
	EMISSION = em * fade;
	ROUGHNESS = r;
	SPECULAR = 0.6;
	ALPHA = a * fade;
}
