extends Node3D
## 초대형 장비: 지도에서 고른 구간을 서쪽 끝에서 동쪽으로 한 번에 훑는다. 0 인공 강우, 1 세척 열차, 2 궤도 물대포, 3 홍해 해일.
## 닦는 일은 모두의 컴퓨터가 같은 열 순서로 되풀이하고(Game.wash_col), 돈은 방장만 센다.

const FZ := 100.0
const WATER := preload("res://shaders/water.gdshader")
var world: Node
var lk: RefCounted
var runs: Array = []            # [{dev, side, a, b, at, t, sec, node, m2, won}]
var mine := false:              # 방금 내가 쏘았다(장면을 보여 준다)
	set(v):
		mine = v
		_mine_t = 3.0
var _mine_t := 0.0

func _ready() -> void:
	lk = world.lk
	Game.fired.connect(start)

func start(dev: int, side: int, a: int, b: int, at := -1, t := -0.6) -> void:
	if dev < 0 or dev >= Game.MEGA.size() or a < 0 or b > Game.WCOLS or b <= a:
		return
	var sec: float = Game.MEGA[dev]["sec"]
	var r := {"dev": dev, "side": side, "a": a, "b": b, "at": a if at < 0 else at, "t": t, "sec": sec, "m2": 0.0, "won": 0.0, "node": _make(dev, side, (b - a) * Game.SEC)}
	add_child(r["node"])
	runs.append(r)
	_place(r, 0.0)
	Game.sound.emit(["storm_in", "mega_train", "beam", "tide"][dev])
	if mine:
		mine = false
		if Game.opt["cut"]:
			world.cine.watch(r)

func x_of(r: Dictionary) -> float:   # 지금 훑는 자리
	var k := clampf(r["t"] / r["sec"], 0.0, 1.0)
	return Game.X0 + lerpf(r["a"], r["b"], k) * Game.SEC

func _process(raw: float) -> void:
	var dt := minf(raw, 0.1)
	if mine:
		_mine_t -= dt
		if _mine_t < 0.0:
			mine = false
	for i in range(runs.size() - 1, -1, -1):
		var r: Dictionary = runs[i]
		r["t"] += dt
		var k := clampf(r["t"] / r["sec"], 0.0, 1.0)
		var to := int(lerpf(r["a"], r["b"], k))
		var n := 0
		while r["at"] < to and n < 900:   # 한 프레임에 너무 많이 몰리지 않게 끊는다
			n += 1
			_step(r)
		_place(r, dt)
		if r["t"] > r["sec"] + 1.6 and r["at"] >= r["b"]:
			_report(r)
			r["node"].queue_free()
			runs.remove_at(i)

func _step(r: Dictionary) -> void:   # 열 하나
	for sd in ([1, -1] if Game.MEGA[r["dev"]]["both"] else [r["side"]]):
		var got: float = Game.wash_col(r["at"] if sd > 0 else Game.COLS - 1 - r["at"])
		if got > 0.0:
			r["m2"] += got
			if not Net.client:
				r["won"] += Game.add_mega(got)
	r["at"] += 1

func _report(r: Dictionary) -> void:
	if not Net.client:
		Net.say("%s: %s m² 닦고 +%s 리얄" % [Game.MEGA[r["dev"]]["name"], Game.fmt(floor(r["m2"])), Game.fmt(floor(r["won"]))], true)

func flush() -> void:   # 남은 구간을 바로 닦는다(저장하고 끝낼 때)
	for r in runs:
		while r["at"] < r["b"]:
			_step(r)
	finish_all()

func finish_all() -> void:   # 장면만 지운다(다른 작업장으로 바뀌었을 때)
	for r in runs:
		r["node"].queue_free()
	runs.clear()

# 뒤늦게 들어온 사람에게 줄, 지금 훑고 있는 구간들
func net_state() -> Array:
	var out: Array = []
	for r in runs:
		out.append([r["dev"], r["side"], r["a"], r["b"], r["at"], r["t"]])
	return out

func net_apply(a: Array) -> void:
	for q in a:
		start(q[0], q[1], q[2], q[3], q[4], q[5])

# ── 모양 ──
func _mat(kind: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = WATER
	m.set_shader_parameter("noise_tex", world.noise)
	m.set_shader_parameter("kind", kind)
	return m

func _quad(p: Node3D, size: Vector2, pos: Vector3, m: Material, yaw := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = m
	mi.position = pos
	mi.rotation.y = yaw
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(mi)
	return mi

# 물안개·구름: 늘 카메라를 보는 부드러운 덩어리들. pts = [[자리, 지름], …]
func _mist(p: Node3D, pts: Array, col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = world._soft_tex()
	m.albedo_color = col
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_receive_shadows = true
	m.set_meta("c", col)
	var q := QuadMesh.new()
	for e in pts:
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = m
		mi.position = e[0]
		mi.scale = Vector3.ONE * e[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.add_child(mi)
	m.billboard_keep_scale = true
	var ms: Array = p.get_meta("mist", [])
	ms.append(m)
	p.set_meta("mist", ms)
	return m

func _make(dev: int, side: int, ln: float) -> Node3D:
	var n := Node3D.new()
	n.set_meta("len", ln)
	match dev:
		0:
			var rng := RandomNumberGenerator.new()
			rng.seed = 5
			var pts: Array = []
			var top: Array = []
			for i in 46:
				pts.append([Vector3(rng.randf_range(-250.0, 250.0), 590.0 + rng.randf_range(-24.0, 50.0), side * (FZ + rng.randf_range(-40.0, 130.0))), rng.randf_range(150.0, 290.0)])
			for i in 26:
				top.append([Vector3(rng.randf_range(-210.0, 210.0), 650.0 + rng.randf_range(0.0, 50.0), side * (FZ + rng.randf_range(-30.0, 110.0))), rng.randf_range(130.0, 230.0)])
			_mist(n, pts, Color(0.30, 0.34, 0.41, 0.85))
			_mist(n, top, Color(0.74, 0.78, 0.84, 0.7))
			var low: Array = []
			for i in 14:
				low.append([Vector3(-190.0 + i * 29.0, 12.0 + 8.0 * (i % 3), side * (FZ + 14.0 + 16.0 * (i % 4))), 60.0 + 20.0 * (i % 3)])
			_mist(n, low, Color(0.86, 0.93, 0.97, 0.45))
			var rm := _mat(0)
			for z in [6.0, 26.0, 60.0]:
				_quad(n, Vector2(430.0, 640.0), Vector3(0, 300.0, side * (FZ + z)), rm)
			n.set_meta("mats", [rm])
		1:
			var hv: StandardMaterial3D = lk.pbr(lk.HIVIS, 0.45)
			var al: StandardMaterial3D = lk.pbr(lk.STEEL, 0.35, 0.8)
			var br: StandardMaterial3D = lk.pbr(Color(0.07, 0.34, 0.56), 0.95)
			var wt: StandardMaterial3D = lk.pbr(Color(0.90, 0.92, 0.92), 0.8)
			var g := Node3D.new()
			g.scale.z = side
			n.add_child(g)
			for x in [-16.0, 16.0]:   # 두 기둥과 가로대
				lk.box(g, Vector3(5.0, 506.0, 5.0), Vector3(x, 253.0, FZ + 26.0), hv, 0.4)
				for y in range(0, 10):
					lk.box(g, Vector3(3.0, 3.0, 26.0), Vector3(x, 25.0 + y * 50.0, FZ + 13.0), al, 0.3)
			for y in range(0, 21):
				lk.box(g, Vector3(34.0, 2.4, 3.0), Vector3(0, 4.0 + y * 25.0, FZ + 26.0), al, 0.3)
			var spins: Array = []
			for x in [-9.0, 9.0]:
				var sp := Node3D.new()
				sp.position = Vector3(x, 250.0, FZ + 8.0)
				g.add_child(sp)
				lk.cyl(sp, 7.6, 498.0, Vector3.ZERO, br, Vector3.UP, -1.0, 18)
				for i in 8:
					var a := TAU * i / 8.0
					var f: MeshInstance3D = lk.box(sp, Vector3(1.6, 498.0, 1.2), Vector3(cos(a), 0, sin(a)) * 7.6, wt, 0.0)
					f.rotation.y = -a
				lk.bake(sp)
				spins.append(sp)
			for i in 6:   # 기관차와 물탱크
				var x2 := -26.0 - i * 21.0
				lk.box(g, Vector3(19.0, 8.5, 7.5), Vector3(x2, 6.4, FZ + 26.0), hv if i == 0 else wt, 0.8)
				lk.box(g, Vector3(19.4, 0.9, 7.8), Vector3(x2, 6.0, FZ + 26.0), hv, 0.1)
				for w in 4:
					lk.cyl(g, 1.2, 8.0, Vector3(x2 - 7.0 + w * 4.6, 1.4, FZ + 26.0), lk.pbr(lk.INK, 0.6), Vector3.BACK)
			lk.bake(g, spins)
			n.set_meta("spins", spins)
			var fm := _mat(0)
			_quad(n, Vector2(90.0, 500.0), Vector3(-34, 250.0, side * (FZ + 1.2)), fm)
			var sp2: Array = []
			for y in 13:
				sp2.append([Vector3(-22.0 - 6.0 * (y % 3), 12.0 + y * 38.0, side * (FZ + 9.0)), 46.0 + 12.0 * (y % 4)])
			_mist(n, sp2, Color(0.90, 0.96, 1.0, 0.42))
			n.set_meta("mats", [fm])
		2:
			var bm := _mat(1)
			var c: MeshInstance3D = lk.cyl(n, 46.0, 9000.0, Vector3.ZERO, bm, Vector3.UP, 20.0, 40)
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var dir := Vector3(0.10, 1.0, side * 0.42).normalized()
			c.transform = Transform3D(lk._basis_y(dir), Vector3(0, 250.0, side * FZ) + dir * 4500.0)
			var sm := _mat(0)
			for z in [3.0, 30.0]:
				_quad(n, Vector2(560.0, 540.0), Vector3(-90, 255.0, side * (FZ + z)), sm)
			var hit: Array = [[Vector3(0, 250.0, side * (FZ + 60.0)), 420.0], [Vector3(-20, 250.0, side * (FZ + 40.0)), 260.0]]
			for i in 22:   # 부딪힌 자리에서 사방으로 튀는 물보라
				var a2 := TAU * i / 22.0
				var rr := 95.0 + 70.0 * (i % 3)
				hit.append([Vector3(cos(a2) * rr * 1.1 - 30.0, clampf(250.0 + sin(a2) * rr * 1.25, 14.0, 480.0), side * (FZ + 26.0 + 14.0 * (i % 4))), 95.0 + 32.0 * (i % 4)])
			for i in 9:
				hit.append([Vector3(-190.0 + i * 42.0, 16.0, side * (FZ + 30.0)), 90.0 + 16.0 * (i % 3)])
			_mist(n, hit, Color(0.88, 0.96, 1.0, 0.55))
			var o := OmniLight3D.new()
			o.position = Vector3(0, 260.0, side * (FZ + 90.0))
			o.omni_range = 700.0
			o.light_energy = 14.0
			o.light_color = Color(0.60, 0.86, 1.0)
			n.add_child(o)
			n.set_meta("mats", [bm, sm])
		3:
			var fr := _mat(2)
			var bk := _mat(3)
			for sd in [1.0, -1.0]:   # 휘어 오르는 앞면과 뒤로 이어지는 물
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				var prof: Array = []
				for i in 15:
					var u := i / 14.0
					prof.append(Vector2(130.0 * pow(1.0 - u, 2.2) + 95.0 * smoothstep(0.72, 1.0, u), 470.0 * u))
				var zs := [FZ + 0.5, FZ + 120.0, FZ + 320.0, FZ + 700.0, FZ + 1300.0]
				var hs := [1.0, 0.98, 0.90, 0.72, 0.30]
				for j in 4:
					for i in 14:
						var q: Array = []
						for e in [[i, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]:
							q.append([Vector3(prof[e[0]].x * hs[e[1]] - e[1] * e[1] * 22.0, prof[e[0]].y * hs[e[1]], sd * zs[e[1]]), Vector2(e[1] / 4.0, e[0] / 14.0)])
						for t in [0, 1, 2, 0, 2, 3]:
							st.set_uv(q[t][1])
							st.add_vertex(q[t][0])
				st.generate_normals()
				var mi := MeshInstance3D.new()
				mi.mesh = st.commit()
				mi.material_override = fr
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				n.add_child(mi)
				var st2 := SurfaceTool.new()
				st2.begin(Mesh.PRIMITIVE_TRIANGLES)
				for j in 4:
					for i in 8:
						var q2: Array = []
						for e in [[i, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]:
							var back: float = e[0] / 8.0
							q2.append([Vector3(90.0 * hs[e[1]] - e[1] * e[1] * 22.0 - back * 3200.0, 470.0 * hs[e[1]] * pow(1.0 - back, 1.5) - 2.0, sd * zs[e[1]]), Vector2(e[1] / 4.0, 1.0 - back)])
						for t in [0, 2, 1, 0, 3, 2]:
							st2.set_uv(q2[t][1])
							st2.add_vertex(q2[t][0])
				st2.generate_normals()
				var m2 := MeshInstance3D.new()
				m2.mesh = st2.commit()
				m2.material_override = bk
				m2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				n.add_child(m2)
			n.set_meta("mats", [fr, bk])
			var fo: Array = []
			var rn := RandomNumberGenerator.new()
			rn.seed = 9
			for sd in [1.0, -1.0]:   # 물마루의 포말과 발치의 물보라
				for i in 34:
					var z := pow(i / 33.0, 1.7) * 980.0
					var hh: float = lerpf(1.0, 0.42, z / 1000.0)
					fo.append([Vector3(96.0 * hh - z * z * 0.00012 + rn.randf_range(-16.0, 30.0), 462.0 * hh + rn.randf_range(-22.0, 26.0), sd * (FZ + 6.0 + z)), rn.randf_range(70.0, 130.0) * (1.0 + z / 900.0)])
					fo.append([Vector3(150.0 * hh - z * z * 0.00012 + rn.randf_range(-20.0, 36.0), 18.0 + rn.randf_range(0.0, 30.0), sd * (FZ + 6.0 + z)), rn.randf_range(80.0, 150.0) * (1.0 + z / 900.0)])
			_mist(n, fo, Color(0.93, 0.98, 1.0, 0.62))
	lk.set_layer(n, 1)
	return n

func _place(r: Dictionary, dt: float) -> void:
	var n: Node3D = r["node"]
	n.position.x = x_of(r)
	var k := smoothstep(-0.6, 0.2, r["t"]) * (1.0 - smoothstep(r["sec"] + 0.4, r["sec"] + 1.6, r["t"]))
	for m in n.get_meta("mats", []):
		m.set_shader_parameter("fade", k)
	for m in n.get_meta("mist", []):
		var c: Color = m.get_meta("c")
		var lit: float = lerpf(1.0, 0.24, world.night)
		m.albedo_color = Color(c.r * lit, c.g * lit, c.b * lit, c.a * k)
	for s in n.get_meta("spins", []):
		s.rotate_y(dt * 7.0)
	match r["dev"]:
		0:
			n.position.y = lerpf(260.0, 0.0, smoothstep(-0.6, 0.6, r["t"])) + 200.0 * smoothstep(r["sec"] + 0.2, r["sec"] + 1.6, r["t"])
		3:
			n.scale.y = maxf(0.01, smoothstep(-0.6, 0.8, r["t"]) * (1.0 - smoothstep(r["sec"] - 0.2, r["sec"] + 1.6, r["t"])))
