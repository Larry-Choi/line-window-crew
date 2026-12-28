shader_type spatial;
// 저층 건물(KayKit): 원래 색표를 쓰고, 유리 칸에는 밤에 불을 켠다. INSTANCE_CUSTOM = (씨앗, 색조, -, -)
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform float night = 0.0;
varying vec3 op;
varying flat vec4 cs;
float h1(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void vertex() { op = VERTEX; cs = INSTANCE_CUSTOM; }
void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	float glass = step(UV.x, 0.25) * step(0.75, UV.y);
	vec2 id = floor(vec2(op.x + op.z, op.y) * vec2(2.6, 2.4));
	float r = h1(id + cs.x * 97.0);
	vec3 tint = mix(vec3(1.0), 0.72 + 0.36 * cos(6.2831 * (cs.y + vec3(0.0, 0.33, 0.67))), 0.42 * (1.0 - glass));
	vec3 lamp = mix(vec3(1.0, 0.60, 0.28), vec3(1.0, 0.86, 0.62), h1(id + 3.0));
	ALBEDO = c * tint;
	EMISSION = lamp * glass * step(0.45 - 0.2 * night, r) * (0.10 + 0.85 * night);
	ROUGHNESS = mix(0.8, 0.15, glass);
}
