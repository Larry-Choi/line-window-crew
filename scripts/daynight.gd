extends Node
## 하루 주기. Game.tod(0~24시)를 읽어 해·달·하늘·안개·주변광·밤 조명을 맞춘다.

const RISE := 6.0
const SET := 18.5
# 해 높이에 따른 팔레트: [높이, 하늘 꼭대기, 중간, 지평선, 해 둘레, 구름, 주변광 색, 주변광 세기, 안개, 노출]
const PAL := [
	[-0.30, Color(0.003, 0.007, 0.022), Color(0.009, 0.020, 0.056), Color(0.030, 0.045, 0.090), Color(0, 0, 0), Color(0.020, 0.026, 0.046), Color(0.24, 0.34, 0.62), 0.46, Color(0.028, 0.040, 0.078), 1.42],
	[-0.09, Color(0.016, 0.034, 0.125), Color(0.110, 0.110, 0.280), Color(0.620, 0.260, 0.190), Color(0.70, 0.24, 0.14), Color(0.34, 0.17, 0.22), Color(0.48, 0.44, 0.64), 0.50, Color(0.300, 0.200, 0.250), 1.28],
	[0.10, Color(0.055, 0.125, 0.340), Color(0.400, 0.400, 0.550), Color(1.050, 0.580, 0.300), Color(1.25, 0.56, 0.22), Color(1.10, 0.66, 0.46), Color(0.95, 0.74, 0.60), 0.62, Color(0.900, 0.560, 0.360), 1.14],
	[0.42, Color(0.030, 0.125, 0.400), Color(0.170, 0.420, 0.780), Color(0.860, 0.760, 0.620), Color(1.00, 0.78, 0.50), Color(1.00, 0.95, 0.88), Color(0.95, 0.84, 0.72), 0.75, Color(0.800, 0.660, 0.500), 1.10],
]
var world: Node
var sky_mat: ShaderMaterial
var lights: Array = []        # [조명, 밤 세기]
var glows: Array = []         # [셰이더 재질, 매개변수 이름]
var panes: Array = []         # 방에서 바깥을 보는 창
var bulbs: Array = []         # 밤에 켜지는 전구 재질
var fog := Color(0.80, 0.66, 0.50)
var sun_e := 1.75
var ambient_e := 0.75
var _t := 1.0
var _was := -1

func add_light(l: Light3D, e: float) -> void:
	lights.append([l, e])
	l.light_energy = 0.0
	l.visible = false

func _process(dt: float) -> void:
	_t += dt
	var ph: int = Game.phase()
	if ph != _was:
		if _was >= 0 and not world.cine.on():
			Game.toast.emit("%s · %s" % [Game.PHASES[ph]["name"], Game.PHASES[ph]["note"]], false)
			Game.sound.emit("phase")
		_was = ph
	if _t < 0.2:   # 하늘 반사맵을 다시 굽는 일이라 초당 다섯 번이면 넉넉하다
		return
	_t = 0.0
	apply()

func sun_vec(t: float) -> Vector3:
	var a := (t - RISE) / (SET - RISE) * PI
	if t < RISE or t > SET:   # 밤: 땅 밑으로 돌아간다
		var u := fposmod(t - SET, 24.0) / (24.0 - (SET - RISE))
		a = PI + u * PI
	return Vector3(cos(a), sin(a) * 0.86, 0.35 + maxf(0.0, sin(a)) * 0.42).normalized()

func moon_vec(t: float) -> Vector3:
	var u := fposmod(t - SET + 0.8, 24.0) / (24.0 - (SET - RISE) + 1.6)
	var a := clampf(u, 0.0, 1.0) * PI
	return Vector3(cos(a) * 0.72, sin(a) * 0.66 + 0.04, 0.62).normalized()

func apply() -> void:
	var t: float = Game.tod
	var sv := sun_vec(t)
	var mv := moon_vec(t)
	var h := sv.y
	var p: Array = PAL[0].duplicate()
	for i in range(1, PAL.size()):
		if h > PAL[i - 1][0]:
			var k: float = clampf((h - PAL[i - 1][0]) / (PAL[i][0] - PAL[i - 1][0]), 0.0, 1.0)
			for j in range(1, 10):
				p[j] = lerp(PAL[i - 1][j], PAL[i][j], k)
	var night: float = 1.0 - smoothstep(-0.10, 0.12, h)
	world.night = night
	for u in [["top", 1], ["mid", 2], ["hor", 3], ["warm", 4], ["cloud", 5]]:
		var c: Color = p[u[1]]
		sky_mat.set_shader_parameter(u[0], Vector3(c.r, c.g, c.b))
	sky_mat.set_shader_parameter("sun_dir", sv)
	sky_mat.set_shader_parameter("moon_dir", mv)
	sky_mat.set_shader_parameter("stars", smoothstep(0.45, 1.0, night))
	sky_mat.set_shader_parameter("spin", t * 0.06)
	# 조명 하나가 낮에는 해, 밤에는 달 노릇을 한다. 바꿔 드는 순간은 둘 다 어둡다
	var se := 1.75 * smoothstep(-0.01, 0.16, h)
	var me := 0.34 * smoothstep(0.10, 0.30, mv.y) * (1.0 - smoothstep(-0.10, -0.02, h))
	var dir := sv if se > 0.0 else mv
	world.sun.look_at_from_position(Vector3.ZERO, -dir, Vector3.UP)
	sun_e = se if se > 0.0 else me
	var low := smoothstep(0.02, 0.45, h)
	world.sun.light_color = Color(1.0, 0.57, 0.33).lerp(Color(1.0, 0.86, 0.68), low) if se > 0.0 else Color(0.56, 0.70, 1.0)
	fog = p[8]
	ambient_e = p[7]
	for e in [world.env, world.mirror_cam.environment]:
		e.ambient_light_color = p[6]
		e.ambient_light_energy = ambient_e
		e.ambient_light_sky_contribution = lerpf(0.55, 0.30, night)
		e.fog_light_color = fog
		e.fog_light_energy = 0.95
	world.env.tonemap_exposure = p[9]
	if world.compat:   # OpenGL 쪽은 톤 처리가 달라 밤이 새까매진다. 그만큼 올려 준다
		world.env.tonemap_exposure = p[9] * lerpf(1.0, 1.9, night)
		world.env.adjustment_contrast = lerpf(1.16, 1.0, night)
		ambient_e = p[7] * lerpf(1.0, 1.25, night)
	for i in range(lights.size() - 1, -1, -1):   # 나간 동료의 조명은 버린다
		if not is_instance_valid(lights[i][0]):
			lights.remove_at(i)
	for l in lights:
		l[0].visible = night > 0.02
		l[0].light_energy = l[1] * night
	for g in glows:
		g[0].set_shader_parameter("night", night)
	for b in bulbs:
		b.emission_energy_multiplier = 0.05 + 5.0 * night
	for v in panes:
		var c2 := Color(1.35, 1.35, 1.35).lerp(Color(0.07, 0.11, 0.24), night)
		v.albedo_color = c2.lerp(Color(1.3, 0.75, 0.50), 0.55 * (1.0 - absf(clampf((h - 0.06) / 0.16, -1.0, 1.0))))
