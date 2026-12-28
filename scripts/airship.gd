extends Node3D
## 비행선과 하늘에 떠 있는 것들. 탈 수 있는 비행선의 모양(make)과 배치(place),
## 벽 바깥 하늘을 오가는 광고 비행선 셋, 멀리 뜬 열기구들. 하늘에 뜬 것은 장식이라 사람마다 따로 움직인다(동기화하지 않는다).

const FZ := 100.0
const SUITS := preload("res://scripts/rig.gd").SUITS
const HULL_Y := 7.6            # 선실 바닥에서 기구 중심까지
const HULL_R := 4.4
const HULL_L := 27.0
const FLEET := [[0, 7.0, 215.0, 120.0, 0.35], [1, -5.5, 185.0, 235.0, 0.78], [2, 9.0, -205.0, 165.0, 0.15], [0, -6.5, -240.0, 95.0, 0.6], [2, 5.0, 260.0, 300.0, 0.05]]   # [광고, 속도, z, 높이, 처음 자리]
const ADS := [
	["두 벽 사이 호프", "생맥주 한 잔에 손이 가볍다", Color(0.93, 0.89, 0.80), Color(0.62, 0.13, 0.06)],
	["유리창 닦이 모집", "경력 170 km 이상 우대", Color(0.10, 0.32, 0.50), Color(0.94, 0.94, 0.92)],
	["더 라인 고속철", "끝에서 끝까지 직선", Color(0.90, 0.56, 0.08), Color(0.13, 0.16, 0.20)],
]
var world: Node
var lk: RefCounted
var fleet: Array = []          # [{node, props, speed, z, y, ph}]
var balloons: Array = []

func _ready() -> void:
	lk = world.lk
	for q in FLEET:
		var i: int = q[0]
		var n := Node3D.new()
		add_child(n)
		var d := {"node": n, "props": hull(n, ADS[i][2], ADS[i][3]), "speed": q[1], "z": q[2], "y": q[3], "ph": q[4]}
		for sx in [-1.0, 1.0]:
			var board := Node3D.new()
			board.position = Vector3(sx * (HULL_R + 0.12), HULL_Y - 0.2, 0.0)
			board.rotation.y = PI * 0.5 * sx
			n.add_child(board)
			lk.box(board, Vector3(13.5, 3.6, 0.12), Vector3.ZERO, lk.pbr(lk.INK, 0.5), 0.05)
			world.sign_text(board, ADS[i][0], Vector3(0, 0.5, 0.10), 0.0, 0.021, Color(1.0, 0.92, 0.72))
			world.sign_text(board, ADS[i][1], Vector3(0, -1.05, 0.10), 0.0, 0.0085, Color(0.75, 0.88, 0.95))
		lk.bake(n, d["props"])
		for p in d["props"]:
			lk.bake(p)
		n.scale = Vector3.ONE * 1.5
		fleet.append(d)
	var cols := [[Color(0.80, 0.18, 0.08), Color(0.94, 0.86, 0.70)], [Color(0.10, 0.42, 0.50), Color(0.95, 0.72, 0.20)], [Color(0.46, 0.16, 0.42), Color(0.92, 0.56, 0.30)], [Color(0.90, 0.60, 0.10), Color(0.92, 0.90, 0.84)]]
	for i in 6:
		var b := Node3D.new()
		add_child(b)
		_balloon(b, cols[i % 4][0], cols[i % 4][1])
		lk.bake(b)
		balloons.append({"node": b, "x": [-120.0, 260.0, 520.0, -340.0, 120.0, 640.0][i], "z": [430.0, 560.0, 380.0, 620.0, -480.0, -390.0][i], "y": [90.0, 170.0, 60.0, 210.0, 120.0, 75.0][i], "ph": i * 1.7})

# 회전체: 축을 따라 반지름 표를 돌려 만든다. 색은 쪽마다 번갈아 칠한다
func lathe(prof: Array, seg: int, ca: Color, cb: Color, panels: int, along_z: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pt := func(i: int, a: float) -> Vector3:
		var r: float = prof[i].x
		return Vector3(cos(a) * r, sin(a) * r, prof[i].y) if along_z else Vector3(cos(a) * r, prof[i].y, sin(a) * r)
	var nm := func(i: int, a: float) -> Vector3:
		var p0: Vector2 = prof[maxi(0, i - 1)]
		var p1: Vector2 = prof[mini(prof.size() - 1, i + 1)]
		var t := (p1 - p0).normalized()
		var n := Vector2(t.y, -t.x)
		if n.x < 0.0:
			n = -n
		return (Vector3(cos(a) * n.x, sin(a) * n.x, n.y) if along_z else Vector3(cos(a) * n.x, n.y, sin(a) * n.x)).normalized()
	for i in prof.size() - 1:
		for j in seg:
			var a0 := TAU * j / seg
			var a1 := TAU * (j + 1) / seg
			st.set_color(ca if (j * panels / seg) % 2 == 0 else cb)
			var q := [[i, a0], [i, a1], [i + 1, a1], [i + 1, a0]]
			var order := [0, 1, 2, 0, 2, 3]
			# 바깥을 보는 면이 되도록 감는 방향을 고른다
			var v0: Vector3 = pt.call(i, a0)
			var v1: Vector3 = pt.call(i, a1)
			var v2: Vector3 = pt.call(i + 1, a1)
			var v3: Vector3 = pt.call(i + 1, a0)
			if ((v2 - v0).cross(v3 - v1)).dot(nm.call(i, (a0 + a1) * 0.5)) > 0.0:
				order = [0, 2, 1, 0, 3, 2]
			for o in order:
				st.set_normal(nm.call(q[o][0], q[o][1]))
				st.add_vertex(pt.call(q[o][0], q[o][1]))
	return st.commit()

func _cloth() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = false
	m.roughness = 0.48
	return m

# 기구, 꼬리날개, 엔진. 프로펠러들을 돌려준다. 앞이 -Z, 원점은 선실 바닥 가운데
func hull(root: Node3D, ca: Color, cb: Color) -> Array:
	var prof: Array = []
	for i in 25:
		var t := i / 24.0
		var r := HULL_R * pow(sin(PI * pow(t, 0.82)), 0.62) if i > 0 and i < 24 else 0.0
		prof.append(Vector2(r, lerpf(-HULL_L * 0.5, HULL_L * 0.5, t)))
	var mi := MeshInstance3D.new()
	mi.mesh = lathe(prof, 32, ca, cb, 8, true)
	mi.material_override = _cloth()
	mi.position.y = HULL_Y
	root.add_child(mi)
	var fin: StandardMaterial3D = lk.pbr(cb, 0.5)
	var al: StandardMaterial3D = lk.pbr(lk.STEEL, 0.32, 0.8)
	lk.ball(root, 0.55, Vector3(0, HULL_Y, -HULL_L * 0.5 + 0.1), al)
	for a in 4:
		var f := Node3D.new()
		f.position = Vector3(0, HULL_Y, HULL_L * 0.5 - 3.6)
		f.rotation.z = a * PI * 0.5
		root.add_child(f)
		var w: MeshInstance3D = lk.box(f, Vector3(0.22, 4.2, 3.6), Vector3(0, 4.0, 0.4), fin, 0.08)
		w.rotation.x = -0.22
		lk.box(f, Vector3(0.14, 3.6, 1.1), Vector3(0, 4.1, 2.7), lk.pbr(ca, 0.5), 0.05)
	var props: Array = []
	for sx in [-1.0, 1.0]:
		var pod := Vector3(sx * 4.3, HULL_Y - 3.3, 2.6)
		lk.rod(root, Vector3(sx * 2.7, HULL_Y - 2.9, 2.6), pod, 0.12, al)
		lk.cyl(root, 0.42, 1.7, pod, lk.pbr(lk.INK, 0.4, 0.4), Vector3.BACK, 0.30, 18)
		var pr := Node3D.new()
		pr.position = pod + Vector3(0, 0, 1.0)
		root.add_child(pr)
		for k in 3:
			var bl: MeshInstance3D = lk.box(pr, Vector3(0.16, 1.5, 0.05), Vector3.ZERO, lk.pbr(Color(0.86, 0.84, 0.78), 0.5), 0.02)
			bl.transform = Transform3D(Basis(Vector3.BACK, TAU * k / 3.0) * Basis(Vector3.UP, 0.35), Basis(Vector3.BACK, TAU * k / 3.0) * Vector3(0, 0.75, 0))
		props.append(pr)
	return props

func _balloon(root: Node3D, ca: Color, cb: Color) -> void:
	var prof: Array = []
	for i in 17:
		var t := i / 16.0
		prof.append(Vector2(maxf(0.0, 8.6 * sin(PI * pow(t, 0.72)) * (1.0 if t > 0.25 else lerpf(0.62, 1.0, t * 4.0)) + (1.1 if i == 0 else 0.0)), 4.6 + 17.5 * t))
	prof[16].x = 0.0
	var mi := MeshInstance3D.new()
	mi.mesh = lathe(prof, 32, ca, cb, 16, false)
	mi.material_override = _cloth()
	root.add_child(mi)
	lk.box(root, Vector3(1.9, 1.3, 1.9), Vector3(0, 0.65, 0), lk.pbr(Color(0.42, 0.27, 0.13), 0.9), 0.08)
	for x in [-0.85, 0.85]:
		for z in [-0.85, 0.85]:
			lk.rod(root, Vector3(x, 1.2, z), Vector3(x * 1.2, 4.8, z * 1.2), 0.04, lk.pbr(lk.INK, 0.6))
	lk.ball(root, 0.45, Vector3(0, 3.4, 0), lk.pbr(Color(1.0, 0.52, 0.12), 0.5, 0.0, 6.0), Vector3(0.7, 1.4, 0.7))

# ── 탈 수 있는 비행선 ──
func make(suit := 0) -> Dictionary:
	var n := Node3D.new()
	var ca := Color(0.90, 0.90, 0.87)
	var cb: Color = SUITS[suit % SUITS.size()].lightened(0.10)
	var d := {"node": n, "props": hull(n, ca, cb)}
	var hv: StandardMaterial3D = lk.pbr(lk.HIVIS, 0.42)
	var dk: StandardMaterial3D = lk.pbr(lk.INK, 0.5, 0.3)
	var al: StandardMaterial3D = lk.pbr(lk.STEEL, 0.32, 0.85)
	var deck: StandardMaterial3D = lk.pbr(Color(0.40, 0.25, 0.13), 0.7)
	# 선실: 바닥, 허리 난간, 지붕. 앞과 옆이 트여 있다
	lk.box(n, Vector3(2.7, 0.18, 5.4), Vector3(0, -0.09, 0.2), dk, 0.06)
	for i in 6:
		lk.box(n, Vector3(0.40, 0.03, 5.1), Vector3(-1.08 + i * 0.43, 0.015, 0.2), deck, 0.01)
	for sx in [-1.0, 1.0]:
		lk.box(n, Vector3(0.10, 0.62, 5.2), Vector3(sx * 1.30, 0.34, 0.2), hv, 0.04)
		lk.rod(n, Vector3(sx * 1.30, 1.02, -2.4), Vector3(sx * 1.30, 1.02, 2.8), 0.045, al)
		for z in [-2.4, 0.2, 2.8]:
			lk.rod(n, Vector3(sx * 1.30, 0.0, z), Vector3(sx * 1.05, 2.72, z), 0.055, al)
		for z in [-2.0, 2.4]:   # 기구에 매단 줄
			lk.rod(n, Vector3(sx * 1.05, 2.7, z), Vector3(sx * 1.9, HULL_Y - 3.6, z * 1.6), 0.035, dk)
	lk.box(n, Vector3(2.7, 0.55, 0.10), Vector3(0, 0.30, -2.42), hv, 0.04)
	lk.box(n, Vector3(2.7, 0.62, 0.10), Vector3(0, 0.34, 2.82), hv, 0.04)
	lk.box(n, Vector3(2.5, 0.14, 5.5), Vector3(0, 2.78, 0.2), lk.pbr(ca, 0.5), 0.05)
	# 운전대와 계기판
	lk.box(n, Vector3(1.5, 0.95, 0.34), Vector3(0, 0.48, -2.0), dk, 0.06)
	lk.box(n, Vector3(1.5, 0.05, 0.50), Vector3(0, 0.98, -1.95), al, 0.02)
	for i in 3:
		lk.cyl(n, 0.09, 0.03, Vector3(-0.46 + i * 0.46, 1.02, -2.02), lk.pbr([Color(0.2, 0.8, 1.0), Color(1.0, 0.7, 0.2), Color(0.3, 0.9, 0.4)][i], 0.3, 0.0, 0.35))
	var pv := Node3D.new()
	pv.position = Vector3(0, 1.16, -1.62)
	pv.rotation.x = 1.12
	n.add_child(pv)
	lk.rod(n, Vector3(0, 0.95, -1.85), pv.position, 0.05, al)
	var wh := Node3D.new()
	pv.add_child(wh)
	lk.torus(wh, 0.235, 0.285, Vector3.ZERO, deck)
	for i in 6:
		var a := TAU * i / 6.0
		lk.rod(wh, Vector3.ZERO, Vector3(cos(a), 0, sin(a)) * 0.36, 0.016, deck)
		lk.ball(wh, 0.026, Vector3(cos(a), 0, sin(a)) * 0.37, deck)
	lk.cyl(wh, 0.06, 0.06, Vector3.ZERO, lk.pbr(lk.HIVIS, 0.4))
	d["wheel"] = wh
	d["alt"] = world.sign_text(n, "", Vector3(0, 1.012, -1.80), 0.0, 0.0011, Color(0.75, 0.97, 1.0))
	d["alt"].rotation = Vector3(-PI * 0.5, 0, 0)
	# 아래 착륙 바퀴와 불
	for sx in [-0.8, 0.8]:
		for z in [-1.4, 1.8]:
			lk.cyl(n, 0.26, 0.18, Vector3(sx, -0.34, z), dk, Vector3.RIGHT)
	var sp := SpotLight3D.new()
	sp.position = Vector3(0, -0.1, -2.6)
	sp.rotation_degrees.x = -16.0
	sp.spot_range = 70.0
	sp.spot_angle = 34.0
	sp.light_color = Color(1.0, 0.92, 0.78)
	n.add_child(sp)
	world.day.add_light(sp, 9.0)
	var om := OmniLight3D.new()
	om.position = Vector3(0, 2.4, 0.4)
	om.omni_range = 5.0
	om.light_color = Color(1.0, 0.80, 0.55)
	n.add_child(om)
	world.day.add_light(om, 1.1)
	# 세척 붐: 유리에 대는 긴 세로 롤러와 두 팔. 비행선과 따로 월드에 놓는다
	var bm := Node3D.new()
	d["boom"] = bm
	d["spin"] = lk.cyl(bm, 0.42, 1.0, Vector3(0, 0, 0.46), lk.pbr(Color(0.08, 0.32, 0.50), 0.95), Vector3.UP, -1.0, 18)
	d["fins"] = []
	for i in 6:
		var a2 := TAU * i / 6.0
		var fn: MeshInstance3D = lk.box(d["spin"], Vector3(0.05, 1.0, 0.07), Vector3(cos(a2), 0, sin(a2)) * 0.42, lk.pbr(Color(0.85, 0.9, 0.92), 0.9), 0.0)
		fn.rotation.y = -a2
	d["frame"] = lk.cyl(bm, 0.07, 1.0, Vector3(0, 0, 1.0), al, Vector3.UP, -1.0, 10)
	d["arms"] = []
	for i in 2:
		d["arms"].append(lk.cyl(bm, 0.09, 1.0, Vector3.ZERO, hv, Vector3.UP, -1.0, 12))
	bm.visible = false
	lk.bake(n, d["props"] + [pv])
	lk.bake(wh)
	for p in d["props"]:
		lk.bake(p)
	return d

func place(d: Dictionary, p: Vector3, yaw: float, steer: float, v: float, dt: float) -> void:
	d["node"].position = p
	d["node"].rotation = Vector3(0.0, yaw, steer * 0.05)
	d["wheel"].rotation.y = -steer * 1.3
	for k in d["props"].size():
		d["props"][k].rotate_z(dt * (4.0 + absf(v) * 1.4) * (1.0 if k == 0 else -1.0))

static func boom_x(p: Vector3, yaw: float) -> float:   # 붐은 조종사가 볼 수 있게 뱃머리 쪽에 있다
	return p.x - sin(yaw) * 16.0

func place_boom(d: Dictionary, on: bool, p: Vector3, yaw: float, side: int, dt: float) -> void:
	var bm: Node3D = d["boom"]
	bm.visible = on
	if not on:
		return
	var h: float = Game.boom_h()
	bm.position = Vector3(boom_x(p, yaw), p.y + 1.0, side * FZ)
	bm.rotation.y = 0.0 if side > 0 else PI
	d["spin"].scale = Vector3(1.0, h * 2.0, 1.0)
	d["spin"].rotate_y(dt * 9.0)
	d["frame"].scale.y = h * 2.0
	var z: float = absf(p.z) - FZ
	for i in 2:
		var a := Vector3((p.x - sin(yaw) * 2.6 - bm.position.x) * side, [1.6, -1.1][i], z - cos(yaw) * 2.6 * side)
		var b := Vector3(0, [h * 0.7, -h * 0.7][i], 1.0)
		d["arms"][i].transform = Transform3D(lk._basis_y(b - a) * Basis.from_scale(Vector3(1.0, a.distance_to(b), 1.0)), (a + b) * 0.5)

# ── 하늘 ──
func update(f: Vector3, dt: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var out: bool = world.player.mode != 3
	for d in fleet:
		var n: Node3D = d["node"]
		n.visible = out
		var x: float = fposmod(d["ph"] * 1800.0 + t * d["speed"] - f.x, 1800.0) - 900.0
		n.position = Vector3(f.x + x, d["y"] + sin(t * 0.13 + d["ph"] * 9.0) * 6.0, d["z"])
		n.rotation.y = (-PI * 0.5 if d["speed"] > 0.0 else PI * 0.5) + sin(t * 0.07) * 0.05
		for p in d["props"]:
			p.rotate_z(dt * 11.0)
	# 열기구는 바람 없는 아침과 저녁에 뜨고, 한낮과 밤에는 내려가 있다
	var h: float = Game.tod
	var up: float = clampf(1.0 - absf(h - 8.0) / 3.5, 0.0, 1.0) + clampf(1.0 - absf(h - 18.0) / 3.0, 0.0, 1.0)
	up = smoothstep(0.0, 0.35, up) * (1.0 - clampf(world.events.storm_level() * 2.0, 0.0, 1.0))
	for b in balloons:
		var n2: Node3D = b["node"]
		n2.visible = out and up > 0.01
		var bx: float = fposmod(b["x"] - f.x + 900.0, 1800.0) - 900.0
		n2.position = Vector3(f.x + bx, lerpf(-24.0, b["y"] + sin(t * 0.21 + b["ph"]) * 7.0, up), b["z"])
		n2.rotation.y = t * 0.05 + b["ph"]
