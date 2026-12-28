shader_type sky;
// 하루를 도는 사막 하늘. 색은 daynight.gd가 시간마다 넣는다. 해, 달, 별, 은하수, 권운.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 top = vec3(0.030, 0.125, 0.40);
uniform vec3 mid = vec3(0.17, 0.42, 0.78);
uniform vec3 hor = vec3(0.86, 0.76, 0.62);
uniform vec3 warm = vec3(1.0, 0.78, 0.50);
uniform vec3 cloud = vec3(1.0, 0.95, 0.88);
uniform vec3 sun_dir = vec3(0.5, 0.56, 0.65);
uniform vec3 moon_dir = vec3(0.0, 0.7, 0.7);
uniform float stars = 0.0;
uniform float spin = 0.0;

float h31(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }

void sky() {
	vec3 d = EYEDIR;
	float y = d.y;
	float t = clamp(y, 0.0, 1.0);
	float s = max(dot(d, sun_dir), 0.0);
	// 해가 낮으면 해 쪽 지평선만 달아오른다
	float side = pow(clamp(dot(normalize(d.xz + vec2(1e-4)), normalize(sun_dir.xz + vec2(1e-4))) * 0.5 + 0.5, 0.0, 1.0), 2.0);
	float low = 1.0 - smoothstep(0.10, 0.45, sun_dir.y);
	vec3 hz = mix(hor, mix(mid, hor, 0.35), low * (1.0 - side) * 0.85);
	vec3 c = mix(hz, mid, 1.0 - exp(-t * mix(7.0, 5.0, low)));
	c = mix(c, top, smoothstep(0.12, 0.95, t));
	c += warm * (pow(s, 6.0) * 0.16 + pow(s, 48.0) * 0.30 + pow(s, 700.0) * 1.6);
	float cl = 0.0;
	if (y > 0.015) {
		vec2 uv = d.xz / (y + 0.14) * 0.055 + vec2(spin * 0.35, 0.0);
		float a = texture(noise_tex, uv * vec2(0.8, 2.0)).r;
		float b = texture(noise_tex, uv * vec2(2.2, 5.0) + 0.37).g;
		cl = smoothstep(0.52, 0.95, a * 0.75 + b * 0.35) * smoothstep(0.015, 0.22, y) * (1.0 - 0.93 * stars);
	}
	if (stars > 0.001 && y > 0.0) {
		// 별자리는 천천히 돈다
		float cs = cos(spin), sn = sin(spin);
		vec3 q = vec3(d.x * cs - d.y * sn, d.x * sn + d.y * cs, d.z);
		float haze = smoothstep(0.02, 0.30, y) * (1.0 - cl * 0.8);
		float band = exp(-pow(dot(q, normalize(vec3(0.55, 0.30, -0.78))), 2.0) * 34.0);
		float mw = band * (0.30 + 0.35 * texture(noise_tex, q.xz * 0.35 + q.y * 0.2).r);
		c += vec3(0.055, 0.060, 0.085) * mw * stars * haze;
		if (!AT_CUBEMAP_PASS) {
			vec3 g = q * 190.0;
			vec3 id = floor(g);
			float r = h31(id);
			float star = smoothstep(0.42, 0.0, length(fract(g) - 0.5)) * step(0.9935 - band * 0.006, r);
			float r2 = fract(r * 7919.0);
			c += mix(vec3(0.75, 0.85, 1.2), vec3(1.25, 1.0, 0.75), r2) * star * (0.25 + 2.2 * pow(r2, 5.0)) * stars * haze;
			vec3 g2 = q * 420.0;
			c += vec3(0.8, 0.9, 1.1) * smoothstep(0.45, 0.0, length(fract(g2) - 0.5)) * step(0.992, h31(floor(g2) + 7.0)) * 0.16 * stars * haze;
		}
		float m = dot(d, moon_dir);
		c += vec3(0.30, 0.38, 0.55) * (pow(max(m, 0.0), 60.0) * 0.10 + pow(max(m, 0.0), 900.0) * 0.35) * stars;
		if (!AT_CUBEMAP_PASS && m > 0.9994) {
			vec3 mx = normalize(cross(vec3(0.0, 1.0, 0.0), moon_dir));
			vec3 my = cross(moon_dir, mx);
			vec2 mp = vec2(dot(d, mx), dot(d, my)) / 0.0300;
			float mr = length(mp);
			float crater = texture(noise_tex, mp * 0.22 + 0.4).r * 0.5 + texture(noise_tex, mp * 0.6 + 0.1).g * 0.3;
			float shade = smoothstep(-0.55, 0.75, dot(vec3(mp, sqrt(max(0.0, 1.0 - mr * mr))), normalize(vec3(0.6, 0.35, 0.7))));
			c = mix(c, vec3(1.05, 1.02, 0.92) * (0.72 + 0.42 * crater) * mix(0.10, 1.25, shade), smoothstep(1.0, 0.95, mr) * stars);
		}
	}
	c = mix(c, cloud * (0.95 + 0.5 * pow(s, 8.0)), cl * 0.62);
	if (y < 0.0) {
		c = mix(hz, hor * vec3(0.49, 0.41, 0.32), (1.0 - smoothstep(-0.25, 0.0, y)));
	}
	if (!AT_CUBEMAP_PASS && y > -0.01) {
		c += mix(vec3(1.0, 0.50, 0.18), vec3(1.0, 0.93, 0.80), smoothstep(0.0, 0.35, sun_dir.y)) * smoothstep(0.99972, 0.99986, s) * mix(9.0, 24.0, smoothstep(0.0, 0.4, sun_dir.y));
	}
	COLOR = c;
}
