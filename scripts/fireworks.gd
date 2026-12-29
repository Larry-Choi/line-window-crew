extends Node3D
## 불꽃놀이. 방장이 정한 난수 씨앗으로 모두 같은 불꽃을 본다.

const SPARK := preload("res://shaders/spark.gdshader")
const FZ := 100.0
const COLS := [[Color(1.0, 0.62, 0.20), Color(1.0, 0.20, 0.05)], [Color(0.35, 0.80, 1.0), Color(0.10, 0.25, 1.0)], [Color(1.0, 0.45, 0.65), Color(0.85, 0.08, 0.40)], [Color(0.55, 1.0, 0.50), Color(0.05, 0.60, 0.25)], [Color(1.0, 0.90, 0.60), Color(1.0, 0.60, 0.15)], [Color(0.80, 0.60, 1.0), Color(0.40, 0.12, 0.95)]]
const FROM := Vector3(-106.0, 1.6, 126.8)
var world: Node
var _mesh := {}                # 모양 → MultiMesh
var _q: Array = []             # 쏠 것 [시각, 모양, 색, 자리, 크기, 어디서]
var _live: Array = []          # 날고 있는 것
var _t := 0.0
var _flash: OmniLight3D

func _ready() -> void:
	Game.fw_shot.connect(start)
	_flash = OmniLight3D.new()
	_flash.omni_range = 260.0
	_flash.omni_attenuation = 0.6
	_flash.light_energy = 0.0
	_flash.shadow_enabled = false
	_flash.light_specular = 0.6
	add_child(_flash)

func busy() -> bool:
	return not _q.is_empty() or not _live.is_empty()

func start(size: int, seed_v: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var f: Array = Game.FW[size]
	Game.fw_t = maxf(Game.fw_t, f[3])
	if not busy():
		_t = 0.0
	for i in int(f[2]):
		var at: float = _t + f[3] * pow(float(i) / f[2], 0.85 if size > 0 else 1.0) * 0.92 + r.randf() * 0.2
		var sh := "ball"
		var d := r.randf()
		if size > 0:
			sh = "ring" if d < 0.16 else ("heart" if d < 0.26 else ("cat" if d < 0.40 else ("willow" if d < 0.55 else "ball")))
		if i == int(f[2]) - 1:
			sh = "cat"   # 마지막은 언제나 고양이
		var x := FROM.x + r.randf_range(-34.0, 34.0)
		var y := r.randf_range(60.0, 120.0)
		var z := FROM.z + r.randf_range(20.0, 60.0)
		var big := r.randf_range(26.0, 40.0)
		var src := Vector3(FROM.x + r.randf_range(-2.0, 2.0), FROM.y, FROM.z)
		if size == 1:
			x = FROM.x + r.randf_range(-130.0, 130.0)
			y = r.randf_range(80.0, 230.0)
			z = FROM.z + r.randf_range(50.0, 140.0)
			big = r.randf_range(34.0, 66.0)
		elif size == 2:   # 벽을 따라: 사람이 어디에 있든 양쪽으로 이어진다
			x = clampf(world.player.feet().x, Game.X0, Game.X1) + r.randf_range(-1.0, 1.0) * (300.0 if i % 3 == 0 else 1700.0)
			y = r.randf_range(140.0, 620.0)
			var sd := 1.0 if i % 4 < 3 else -1.0
			z = sd * (FZ + r.randf_range(110.0, 330.0))
			big = r.randf_range(60.0, 130.0)
			src = Vector3(x + r.randf_range(-20.0, 20.0), 0.0, z)
		if sh == "cat":
			big *= 1.15
			y = maxf(y, big + 26.0)
		_q.append([at, sh, r.randi() % COLS.size(), Vector3(x, y, z), big, src])
	_q.sort_custom(func(a, b): return a[0] < b[0])

func _pts(sh: String) -> Array:   # 모양을 이루는 점들. 평면 모양은 xy에 그린다
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var a: Array = []
	var line := func(p: Vector2, q: Vector2, n: int):
		for i in n:
			var v := p.lerp(q, float(i) / n)
			a.append(Vector3(v.x, v.y, 0.0))
	match sh:
		"ring":
			var b := Basis(Vector3.RIGHT, 0.5) * Basis(Vector3.BACK, 0.4)
			for i in 90:
				a.append(b * Vector3(cos(TAU * i / 90.0), 0.0, sin(TAU * i / 90.0)))
			for i in 60:
				a.append(Vector3(r.randfn(), r.randfn(), r.randfn()).normalized() * 0.45)
		"heart":
			for i in 110:
				var u := TAU * i / 110.0
				a.append(Vector3(pow(sin(u), 3.0), (13.0 * cos(u) - 5.0 * cos(2.0 * u) - 2.0 * cos(3.0 * u) - cos(4.0 * u)) / 16.0, 0.0))
		"cat":
			for i in 84:   # 얼굴 둘레(귀 자리는 비운다)
				var u := TAU * i / 84.0
				var v := Vector2(cos(u), sin(u) * 0.86)
				if not (v.y > 0.52 and absf(v.x) > 0.30 and absf(v.x) < 0.86):
					a.append(Vector3(v.x, v.y, 0.0))
			for sx in [-1.0, 1.0]:
				line.call(Vector2(sx * 0.86, 0.44), Vector2(sx * 0.80, 1.18), 14)
				line.call(Vector2(sx * 0.80, 1.18), Vector2(sx * 0.30, 0.82), 12)
				for i in 12:
					a.append(Vector3(sx * 0.38 + 0.10 * cos(TAU * i / 12.0), 0.16 + 0.15 * sin(TAU * i / 12.0), 0.0))
				for w in 3:
					line.call(Vector2(sx * 0.52, -0.18 - w * 0.10), Vector2(sx * 1.24, -0.04 - w * 0.20), 9)
				for i in 8:
					var u2 := PI + PI * i / 8.0
					a.append(Vector3(sx * 0.13 + 0.13 * cos(u2), -0.28 + 0.12 * sin(u2), 0.0))
			line.call(Vector2(-0.07, -0.14), Vector2(0.07, -0.14), 4)
			line.call(Vector2(0.0, -0.16), Vector2(0.0, -0.28), 4)
		_:
			for i in 230 if sh == "ball" else 170:
				a.append(Vector3(r.randfn(), r.randfn(), r.randfn()).normalized() * (r.randf_range(0.86, 1.0) if i % 4 else r.randf_range(0.3, 0.7)))
	return a

func _mm(sh: String) -> MultiMesh:
	if not _mesh.has(sh):
		var p := _pts(sh)
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_custom_data = true
		m.use_colors = true
		m.mesh = QuadMesh.new()
		var tl := 3 if sh in ["cat", "heart"] else 7   # 꼬리 마디 수
		m.instance_count = p.size() * tl
		m.custom_aabb = AABB(Vector3(-1.6, -2.4, -1.6), Vector3(3.2, 4.4, 3.2))
		for i in p.size():
			for j in tl:
				m.set_instance_transform(i * tl + j, Transform3D.IDENTITY)
				m.set_instance_color(i * tl + j, Color(float(j) / tl, 0, 0))
				m.set_instance_custom_data(i * tl + j, Color(p[i].x, p[i].y, p[i].z, fmod(i * 0.618, 1.0)))
		_mesh[sh] = m
	return _mesh[sh]

func _burst(e: Array) -> void:
	var n := MultiMeshInstance3D.new()
	n.multimesh = _mm(e[1])
	n.position = e[3]
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.extra_cull_margin = e[4] * 3.0
	var flat: bool = e[1] in ["cat", "heart"]
	if flat:   # 보는 사람 쪽을 향한다
		var to: Vector3 = world.player.cam.global_position - e[3]
		n.rotation.y = atan2(to.x, to.z)
	var m := ShaderMaterial.new()
	m.shader = SPARK
	m.set_shader_parameter("c1", COLS[e[2]][0])
	m.set_shader_parameter("c2", COLS[e[2]][1])
	m.set_shader_parameter("reach", e[4])
	m.set_shader_parameter("size", e[4] * (0.085 if flat else 0.060))
	m.set_shader_parameter("hang", 0.0 if flat else (2.2 if e[1] == "willow" else 1.0))
	var life := 3.4 if flat or e[1] == "willow" else 2.5
	m.set_shader_parameter("life", life)
	n.material_override = m
	add_child(n)
	_live.append({"n": n, "m": m, "t": 0.0, "life": life})
	_flash.position = e[3]
	_flash.light_color = COLS[e[2]][0]
	_flash.light_energy = 2.6 * (0.15 + 0.85 * world.night)
	var d: float = world.player.cam.global_position.distance_to(e[3])
	if d < 1500.0:   # 소리는 늦게 온다
		get_tree().create_timer(minf(2.5, d / 340.0)).timeout.connect(func():
			world.sfx.play_at("fw_boom", e[3], randf_range(0.8, 1.2) * (0.85 if e[4] > 60.0 else 1.1), 60.0)
			if e[2] % 2 == 0:
				world.sfx.play_at("fw_crack", e[3], randf_range(0.9, 1.1), 40.0))

func _process(raw: float) -> void:
	var dt := minf(raw, 0.1)
	_flash.light_energy = maxf(0.0, _flash.light_energy - dt * 4.5)
	_flash.visible = _flash.light_energy > 0.01
	if not busy():
		return
	_t += dt
	while not _q.is_empty() and _t >= _q[0][0]:
		var e: Array = _q.pop_front()
		var s := MeshInstance3D.new()   # 올라가는 불씨
		var q := QuadMesh.new()
		q.size = Vector2(0.7, 7.0) * (e[4] / 34.0)
		s.mesh = q
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = world._soft_tex()
		m.albedo_color = Color(1.0, 0.80, 0.45)
		m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		s.material_override = m
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.position = e[5]
		add_child(s)
		_live.append({"n": s, "up": e, "t": 0.0, "life": 1.15})
		if world.player.cam.global_position.distance_to(e[5]) < 160.0 and _live.size() < 9:
			world.sfx.play_at("fw_up", e[5], randf_range(0.9, 1.2), 14.0)
	for i in range(_live.size() - 1, -1, -1):
		var l: Dictionary = _live[i]
		l["t"] += dt
		if l.has("up"):
			var k: float = clampf(l["t"] / l["life"], 0.0, 1.0)
			l["n"].position = (l["up"][5] as Vector3).lerp(l["up"][3], 1.0 - pow(1.0 - k, 1.7))
		else:
			l["m"].set_shader_parameter("t", l["t"])
		if l["t"] >= l["life"]:
			l["n"].queue_free()
			_live.remove_at(i)
			if l.has("up"):
				_burst(l["up"])
