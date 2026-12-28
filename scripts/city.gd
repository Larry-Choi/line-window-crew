extends Node3D
## 두 벽 사이의 도시. 170 km 전체에 이어진다.
## 건물·간판·주민·가로수는 종류별 멀티메시 하나씩이고, 사람 둘레(±SPAN)만 번호로 정해진 자리에 놓는다.
## 1 km마다 벽을 뚫은 통로가 있고, 통로 서쪽마다 같은 상점가(맥줏집, 모자 가게, 노점, 고속철역)가 있다. 벽 바깥엔 케그를 사는 휴게소.

const FZ := 100.0
const IN := 76.0
const ST_Z := 23.0           # 바깥 역 입구: 유리에서 이만큼 떨어져 있다
const SPAN := 800.0
const L_NOREFL := 2
const TOWER := preload("res://shaders/tower.gdshader")
const FRONT := preload("res://shaders/front.gdshader")
const NEON := preload("res://shaders/neon.gdshader")
const PEOPLE := preload("res://shaders/people.gdshader")
const KIT := preload("res://shaders/kit.gdshader")
const SLOT := 20.0           # 앞줄 건물 간격
const KINDS := [["A", 14.0], ["C", 14.0], ["B", 11.6], ["D", 11.6], ["E", 9.6], ["F", 9.6], ["G", 9.6], ["H", 9.6]]
const PEOPLE_N := 150
const CROWD := [[0.0, 0.55], [2.0, 0.22], [5.5, 0.16], [8.0, 0.52], [10.5, 0.30], [15.0, 0.26], [17.5, 0.66], [20.0, 1.0], [22.5, 0.90], [24.0, 0.55]]   # 시각마다 거리에 나온 주민 비율. 한낮은 더워서 한산하고 저녁에 붐빈다
const PEOPLE_SPAN := 340.0

var world: Node
var lk
var far_root: Node3D          # 도시 전체(안 보일 때 끈다)
var gates: Node3D             # 통로(바깥에서도 보인다)
var arcade: Node3D            # 상점가 한 벌
var stands: Array = []        # 휴게소 셋 {node, gate, i, price}
var shops: Array = []         # {data, pos(상점가 기준), label}
var multi := {}               # 이름 → MultiMeshInstance3D
var people: MultiMeshInstance3D
var _people_mat: ShaderMaterial
var _cx := -1.0e9
var _px := -1.0e9
var _gate := -1
var _body: StaticBody3D       # 건물 줄과 수로 난간의 충돌체
var _rails: StaticBody3D
var _lamps: Array = []
var _gate_signs: Array = []
var _km: Array = []
var _spit: Node3D
var train: Node3D
var _tx := -1500.0
var _whoosh := false
var _beacon: Node3D
var _mats: Array = []
var entries: Array = []       # 바깥 역 입구 넷 {node, k(역 번호), side, name, label}

func _ready() -> void:
	lk = world.lk
	far_root = Node3D.new()
	add_child(far_root)
	gates = Node3D.new()
	add_child(gates)
	_build_multis()
	_build_people()
	_build_train()
	_build_west_gate(false)
	_build_west_gate(true)
	_build_arcade()
	_build_stands()
	_build_entries()
	_build_colliders()
	for i in 8:
		var o := OmniLight3D.new()
		o.light_color = Color(1.0, 0.80, 0.56)
		o.omni_range = 19.0
		o.omni_attenuation = 1.3
		o.shadow_enabled = false
		far_root.add_child(o)
		_lamps.append(o)
	lk.set_layer(far_root, L_NOREFL)
	lk.set_layer(gates, L_NOREFL)

# 번호와 용도에서 언제나 같은 난수 0~1
static func rd(i: int, s: int) -> float:
	var h := (i * 73856093) ^ (s * 19349663) ^ 0x5bd1e995
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFFF) / 1048575.0

func _shader(sh: Shader) -> ShaderMaterial:
	var m: ShaderMaterial = world.shader_mat(sh)
	world.day.glows.append([m, "night"])
	return m

func _mm(id: String, mesh: Mesh, m: Material, parent: Node3D, custom := true) -> void:
	var mi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = custom
	mm.mesh = mesh
	mi.multimesh = mm
	if m:
		mi.material_override = m
	mi.layers = L_NOREFL
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	multi[id] = mi

func _fill(id: String, list: Array) -> void:   # list = [[Transform3D, Color], …]
	var mm: MultiMesh = multi[id].multimesh
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i][0])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, list[i][1])

func _at(size: Vector3, pos: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(size), pos)

func _model_mesh(path: String) -> Array:   # [메시, 색표]
	var n: Node = load("res://assets/models/" + path).instantiate()
	var mi: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
	var out := [mi.mesh, (mi.mesh.surface_get_material(0) as StandardMaterial3D)]
	n.free()
	return out

func _build_multis() -> void:
	var unit := BoxMesh.new()
	var tower := _shader(TOWER)
	_mm("tower", unit, tower, far_root)
	_mm("front", unit, _shader(FRONT), far_root)
	_mm("neon", unit, _shader(NEON), far_root)
	var kit := _shader(KIT)
	for k in KINDS:
		var q := _model_mesh("town/building_%s_withoutBase.gltf" % k[0])
		kit.set_shader_parameter("albedo_tex", q[1].albedo_texture)
		_mm("b" + k[0], q[0], kit, far_root)
	var bridge: ShaderMaterial = world.shader_mat(world.CITY)
	world.day.glows.append([bridge, "night"])
	_mm("sky", unit, bridge, far_root, false)
	_mm("deck", unit, lk.pbr(Color(0.50, 0.47, 0.43), 0.8), far_root, false)
	_mm("white", unit, lk.pbr(Color(0.78, 0.78, 0.76), 0.45), far_root, false)
	_mm("steel", unit, lk.pbr(lk.STEEL, 0.35, 0.8), far_root, false)
	var strip: StandardMaterial3D = lk.pbr(Color(1.0, 0.78, 0.50), 0.4, 0.0, 2.6)
	_mm("strip", unit, strip, far_root, false)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.55, 0.78, 0.82, 0.22)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08
	_mm("rail", unit, glass, far_root, false)
	var cy := CylinderMesh.new()
	cy.top_radius = 0.5
	cy.bottom_radius = 0.5
	cy.height = 1.0
	cy.radial_segments = 14
	_mm("pylon", cy, lk.pbr(Color(0.62, 0.61, 0.58), 0.6), far_root, false)
	for f in [["lamp", "town/streetlight.gltf"], ["bench", "town/bench.gltf"], ["bush", "town/bush.gltf"], ["tank", "town/watertower.gltf"]]:
		var q2 := _model_mesh(f[1])
		_mm(f[0], q2[0], null, far_root, false)
	for v in 3:   # 야자수 세 그루의 메시를 돌려 쓴다
		var holder := Node3D.new()
		var pn: Node3D = lk.palm(holder, Vector3.ZERO, 8.0 + v * 1.2, 40 + v)
		for j in 2:
			var mi: MeshInstance3D = pn.get_child(j)
			_mm("palm%d%d" % [v, j], mi.mesh, mi.material_override, far_root, false)
		holder.free()
	# 통로
	_mm("g_wall", unit, lk.pbr(Color(0.44, 0.42, 0.39), 0.85), gates, false)
	_mm("g_frame", unit, lk.pbr(Color(0.90, 0.22, 0.04), 0.4), gates, false)
	_mm("g_light", unit, strip, gates, false)
	for i in 4:   # 0·1 바깥(남·북), 2·3 안쪽(남·북)
		var sd := 1.0 if i % 2 == 0 else -1.0
		var root := Node3D.new()
		gates.add_child(root)
		var out := i < 2
		var z := sd * (FZ + 0.55) if out else sd * (IN - 0.55)
		var yaw := (0.0 if sd > 0.0 else 180.0) if out else (180.0 if sd > 0.0 else 0.0)
		lk.box(root, Vector3(8.6, 1.5, 0.25), Vector3(0, 11.5, z), lk.pbr(lk.INK, 0.5), 0.05)
		var fz := z + (0.14 * sd if out else -0.14 * sd)
		world.sign_text(root, ("도시 · 북벽" if sd > 0.0 else "도시 · 남벽") if out else ("남벽 작업로" if sd > 0.0 else "북벽 작업로"), Vector3(0, 11.72, fz), yaw, 0.0056)
		_km.append(world.sign_text(root, "", Vector3(0, 11.05, fz), yaw, 0.0026, Color(1.0, 0.78, 0.4)))
		_gate_signs.append(root)

# ── 둘레를 다시 채운다 ──
func _clear_of(x: float, side: float) -> bool:   # 통로 네거리와 상점 자리는 비운다
	var g := Game.gate_at(x)
	var d := x - Game.gate_x(g)
	if absf(d) < 19.0:
		return false
	return not ((side < 0.0 and absf(d + 175.0) < 21.0) or (side > 0.0 and absf(d + 130.0) < 19.0))

func refill(cx: float, half: float) -> void:
	_cx = cx
	var x0 := maxf(Game.X0, cx - half)
	var x1 := minf(Game.X1, cx + half)
	var b := {}
	for k in multi:
		if not k.begins_with("g_"):
			b[k] = []
	var c0 := Color(0, 0, 0, 0)
	# 앞줄 건물, 1층 상가, 세로 간판
	for i in range(int(floor(x0 / SLOT)), int(floor(x1 / SLOT))):
		for s in 2:
			var sd := 1.0 if s == 0 else -1.0
			var x := i * SLOT + 12.0 + (4.0 if s == 1 else 0.0)
			if Game.end_dist(x) < 8.0:
				continue
			var id := i * 2 + s
			if not _clear_of(x, sd):
				continue
			var k: Array = KINDS[int(rd(id, 1) * 7.99)]
			var sc: float = k[1]
			var yaw := PI if sd > 0.0 else 0.0
			b["b" + k[0]].append([Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(sc, sc * (0.92 + 0.5 * rd(id, 2)), sc)), Vector3(x, -0.1 * sc, sd * (27.0 + 0.65 * sc))), Color(rd(id, 3), rd(id, 4), 0, 0)])
			b["front"].append([_at(Vector3(19.6, 4.2, 1.5), Vector3(x, 2.1, sd * 26.3)), Color(rd(id, 5), 0, 0, 0)])
			for j in 3:
				if rd(id, 10 + j) < 0.80:
					var n := 3 + int(rd(id, 20 + j) * 4.0)
					var h := n * 1.25
					b["neon"].append([_at(Vector3(0.22, h, 1.25), Vector3(x - 7.6 + j * 6.4 + rd(id, 30 + j) * 2.0, 5.2 + h * 0.5 + rd(id, 40 + j) * 5.0, sd * 24.75)), Color(rd(id, 50 + j), rd(id, 60 + j), 1.0 / 16.0, n / 16.0)])
	# 뒷줄 고층: 벽까지 빈틈없이, 높이는 들쭉날쭉
	for i in range(int(floor(x0 / 15.0)), int(floor(x1 / 15.0))):
		for s in 2:
			var sd := 1.0 if s == 0 else -1.0
			var x := i * 15.0 + 9.0 + (5.0 if s == 1 else 0.0)
			if Game.end_dist(x) < 8.0:
				continue
			var id := i * 2 + s + 500000
			if absf(x - Game.gate_x(Game.gate_at(x))) < 17.0:
				continue
			var w := 12.0 + 2.8 * rd(id, 1)
			var h := 34.0 + pow(rd(id, 2), 1.7) * 200.0
			var dp := 24.0 + 5.0 * rd(id, 3)
			var cu := Color(rd(id, 4), rd(id, 5), rd(id, 6), rd(id, 7))
			b["tower"].append([_at(Vector3(w, h, dp), Vector3(x, h * 0.5, sd * (75.6 - dp * 0.5))), cu])
			if rd(id, 8) < 0.55:   # 위로 갈수록 좁아지는 단
				var h2 := h * (0.25 + 0.4 * rd(id, 9))
				b["tower"].append([_at(Vector3(w * 0.66, h2, dp * 0.6), Vector3(x + (rd(id, 11) - 0.5) * 2.0, h + h2 * 0.5, sd * (75.6 - dp * 0.32))), cu])
				h += h2
			if rd(id, 12) < 0.42:
				var bh := 9.0 + 9.0 * rd(id, 13)
				var bw := 7.0 + 4.0 * rd(id, 14)
				b["neon"].append([_at(Vector3(bw, bh, 0.5), Vector3(x, minf(h - bh * 0.6, 40.0 + 60.0 * rd(id, 15)), sd * (75.6 - dp - 0.3))), Color(rd(id, 16), rd(id, 17), 3.0 / 16.0, 3.0 / 16.0)])
			if rd(id, 18) < 0.30 and h < 120.0:
				b["tank"].append([Transform3D(Basis.from_scale(Vector3.ONE * 11.0), Vector3(x, h, sd * 62.0)), c0])
	# 두 벽을 잇는 구름다리
	for i in range(int(floor(x0 / 31.0)), int(floor(x1 / 31.0))):
		var id := i + 900000
		var bx := i * 31.0 + 14.0 + rd(id, 1) * 14.0
		var by := 62.0 + rd(id, 2) * 400.0
		var th := 8.0 if rd(id, 3) < 0.66 else 16.0
		var wd := 12.0 + rd(id, 4) * 16.0
		b["sky"].append([_at(Vector3(wd, th, 151.0), Vector3(bx, by, 0.0)), c0])
		b["deck"].append([_at(Vector3(wd + 2.0, 0.8, 151.0), Vector3(bx, by + th * 0.5 + 0.4, 0.0)), c0])
	# 고가 철길: 50 m 마디와 기둥
	for i in range(int(floor(x0 / 50.0)), int(floor(x1 / 50.0)) + 1):
		var x := i * 50.0 + 25.0
		b["white"].append([_at(Vector3(50.0, 1.1, 5.4), Vector3(x, 12.4, 0.0)), c0])
		for z in [-2.55, 2.55]:
			b["white"].append([_at(Vector3(50.0, 0.9, 0.25), Vector3(x, 13.2, z)), c0])
			b["strip"].append([_at(Vector3(46.0, 0.10, 0.10), Vector3(x, 11.80, z * 0.86)), c0])
		b["pylon"].append([_at(Vector3(1.7, 12.0, 1.7), Vector3(i * 50.0 + 10.0, 6.0, 0.0)), c0])
		b["white"].append([_at(Vector3(1.4, 0.9, 5.0), Vector3(i * 50.0 + 10.0, 11.6, 0.0)), c0])
	# 수로 난간과 다리(100 m마다)
	for i in range(int(floor(x0 / 100.0)) - 1, int(floor(x1 / 100.0)) + 1):
		var m := i * 100.0 + 85.0
		var a := maxf(m - 45.0, Game.X0 + 1.0)
		var e := minf(m + 45.0, Game.X1 - 1.0)
		if e <= a:
			continue
		for z in [-5.25, 5.25]:
			b["rail"].append([_at(Vector3(e - a, 0.95, 0.05), Vector3((a + e) * 0.5, 0.50, z)), c0])
			b["steel"].append([_at(Vector3(e - a, 0.07, 0.11), Vector3((a + e) * 0.5, 1.02, z)), c0])
			b["strip"].append([_at(Vector3(e - a, 0.05, 0.05), Vector3((a + e) * 0.5, 0.06, z * 0.985)), c0])
	# 가로수, 벤치, 가로등, 화분
	for i in range(int(floor(x0 / 14.0)), int(floor(x1 / 14.0))):
		for s in 2:
			var sd := 1.0 if s == 0 else -1.0
			var x := i * 14.0 + 7.0 + 0.0
			var gd := absf(x - Game.gate_x(Game.gate_at(x)))
			var id := i * 2 + s + 1300000
			var clear := gd > 8.0 and not _near_shop(x, sd * 9.4, 6.5)
			if clear:
				var v := int(rd(id, 1) * 2.99)
				var tf := Transform3D(Basis(Vector3.UP, rd(id, 2) * TAU) * Basis.from_scale(Vector3.ONE * (0.85 + 0.35 * rd(id, 3))), Vector3(x + 5.0, 0.0, sd * 9.4))
				if absf(tf.origin.x - Game.gate_x(Game.gate_at(tf.origin.x))) > 7.0:
					b["palm%d0" % v].append([tf, c0])
					b["palm%d1" % v].append([tf, c0])
				b["bench"].append([Transform3D(Basis(Vector3.UP, 0.0 if sd < 0.0 else PI) * Basis.from_scale(Vector3.ONE * 5.0), Vector3(x - 1.2, 0.0, sd * 9.3)), c0])
				b["bush"].append([Transform3D(Basis(Vector3.UP, rd(id, 5) * 6.0) * Basis.from_scale(Vector3.ONE * (2.2 + 1.2 * rd(id, 6))), Vector3(x + 2.6, 0.0, sd * 9.5)), c0])
				b["bush"].append([Transform3D(Basis(Vector3.UP, rd(id, 7) * 6.0) * Basis.from_scale(Vector3.ONE * (2.0 + 1.4 * rd(id, 8))), Vector3(x + 6.6, 0.0, sd * 9.2)), c0])
			if i % 2 == s and gd > 11.0:
				b["lamp"].append([Transform3D(Basis(Vector3.UP, -PI * 0.5 * sd) * Basis.from_scale(Vector3.ONE * 6.4), Vector3(x, 0.0, sd * 22.7)), c0])
	for k in b:
		_fill(k, b[k])

func _near_shop(x: float, z: float, r: float) -> bool:
	var g := Game.gate_x(Game.gate_at(x))
	for s in Game.CITY_SHOPS:
		if absf(x - g - s["dx"]) < r + 3.0 and absf(z - s["z"]) < 8.0:
			return true
	return false

func _fill_gates(g0: int) -> void:   # 통로는 가까운 것 다섯
	var w: Array = []
	var f: Array = []
	var l: Array = []
	var c0 := Color()
	for g in range(maxi(0, g0 - 2), mini(Game.GATE_N - 1, g0 + 2) + 1):
		var x := Game.gate_x(g)
		for sd in [1.0, -1.0]:
			var cz: float = sd * (FZ + IN) * 0.5
			for dx in [-5.15, 5.15]:
				w.append([_at(Vector3(0.5, 10.2, FZ - IN), Vector3(x + dx, 5.0, cz)), c0])
				l.append([_at(Vector3(0.12, 0.16, FZ - IN - 2.0), Vector3(x + dx * 0.945, 3.1, cz)), c0])
			w.append([_at(Vector3(10.4, 0.5, FZ - IN), Vector3(x, 10.1, cz)), c0])
			for dx in [-2.4, 2.4]:
				l.append([_at(Vector3(0.35, 0.10, FZ - IN - 3.0), Vector3(x + dx, 9.8, cz)), c0])
			for z in [sd * (FZ + 0.20), sd * (IN - 0.20)]:   # 안팎의 문틀
				for dx in [-5.45, 5.45]:
					f.append([_at(Vector3(0.9, 10.8, 0.7), Vector3(x + dx, 5.3, z)), c0])
				f.append([_at(Vector3(11.8, 0.9, 0.7), Vector3(x, 10.45, z)), c0])
	_fill("g_wall", w)
	_fill("g_frame", f)
	_fill("g_light", l)

# ── 주민: 다리·팔이 흔들리는 작은 사람 메시 하나 ──
func _build_people() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add := func(mesh: PrimitiveMesh, tf: Transform3D, zone: float, uv2: Vector2) -> void:
		var a := mesh.get_mesh_arrays()
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for q in a[Mesh.ARRAY_INDEX]:
			st.set_uv(Vector2(zone, 0.0))
			st.set_uv2(uv2)
			st.set_normal((tf.basis * ns[q]).normalized())
			st.add_vertex(tf * vs[q])
	var cap := func(r: float, h: float) -> CapsuleMesh:
		var c := CapsuleMesh.new()
		c.radius = r
		c.height = h
		c.radial_segments = 10
		c.rings = 3
		return c
	for s in [-1.0, 1.0]:
		add.call(cap.call(0.085, 0.86), Transform3D(Basis.IDENTITY, Vector3(0.10 * s, 0.42, 0)), 0.1, Vector2(s, 0.82))
		add.call(cap.call(0.055, 0.60), Transform3D(Basis(Vector3.BACK, 0.10 * s), Vector3(0.25 * s, 1.08, 0)), 0.3, Vector2(-s, 1.34))
		var sh := SphereMesh.new()
		sh.radius = 0.055
		sh.height = 0.11
		sh.radial_segments = 8
		sh.rings = 4
		add.call(sh, Transform3D(Basis.IDENTITY, Vector3(0.28 * s, 0.77, 0)), 0.5, Vector2(-s, 1.34))
	add.call(cap.call(0.17, 0.72), Transform3D(Basis.from_scale(Vector3(1.12, 1.0, 0.78)), Vector3(0, 1.10, 0)), 0.3, Vector2.ZERO)
	var hd := SphereMesh.new()
	hd.radius = 0.135
	hd.height = 0.29
	hd.radial_segments = 14
	hd.rings = 8
	add.call(hd, Transform3D(Basis.IDENTITY, Vector3(0, 1.62, 0)), 0.5, Vector2.ZERO)
	add.call(hd, Transform3D(Basis.from_scale(Vector3(1.09, 0.80, 1.12)), Vector3(0, 1.69, 0.025)), 0.7, Vector2.ZERO)
	var mi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = PEOPLE_N
	var rows := [6.6, 11.6, 23.4, 24.6]
	for i in PEOPLE_N:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		var sd := 1.0 if i % 2 == 0 else -1.0
		mm.set_instance_custom_data(i, Color(rd(i, 1), (0.75 + 0.75 * rd(i, 2)) * (1.0 if rd(i, 3) < 0.5 else -1.0), sd * rows[int(rd(i, 4) * 3.99)], rd(i, 5)))
	mi.multimesh = mm
	_people_mat = ShaderMaterial.new()
	_people_mat.shader = PEOPLE
	_people_mat.set_shader_parameter("span", PEOPLE_SPAN)
	mi.material_override = _people_mat
	mi.custom_aabb = AABB(Vector3(-PEOPLE_SPAN * 0.5, -1.0, -30.0), Vector3(PEOPLE_SPAN, 4.0, 60.0))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	far_root.add_child(mi)
	people = mi

# ── 고속철 ──
func _build_train() -> void:
	train = Node3D.new()
	far_root.add_child(train)
	var body: StandardMaterial3D = lk.pbr(Color(0.90, 0.91, 0.92), 0.18, 0.2)
	var dark: StandardMaterial3D = lk.pbr(Color(0.05, 0.07, 0.09), 0.08, 0.3)
	var win: StandardMaterial3D = lk.pbr(Color(1.0, 0.86, 0.62), 0.3, 0.0, 1.3)
	var red: StandardMaterial3D = lk.pbr(lk.HIVIS, 0.35)
	for i in 7:
		var x := (i - 3) * 23.0
		lk.box(train, Vector3(22.4, 2.9, 3.1), Vector3(x, 1.9, 0), body, 0.35)
		for z in [-1.56, 1.56]:
			lk.box(train, Vector3(19.0, 0.85, 0.05), Vector3(x, 2.35, z), dark, 0.01)
			for k in 8:
				lk.box(train, Vector3(1.55, 0.55, 0.06), Vector3(x - 7.9 + k * 2.26, 2.35, z), win, 0.01)
			lk.box(train, Vector3(22.0, 0.16, 0.05), Vector3(x, 1.25, z), red, 0.01)
		lk.box(train, Vector3(21.0, 0.7, 2.4), Vector3(x, 0.35, 0), dark, 0.05)
	for s in [-1.0, 1.0]:   # 뾰족한 앞머리
		var nose: MeshInstance3D = lk.ball(train, 1.0, Vector3(s * 80.2, 1.75, 0), body, Vector3(6.4, 1.42, 1.52))
		nose.name = "Nose"
		lk.ball(train, 1.0, Vector3(s * 81.6, 2.25, 0), dark, Vector3(3.3, 0.95, 1.30))
		lk.ball(train, 0.22, Vector3(s * 85.7, 1.35, 0.55), lk.pbr(Color(1.0, 0.97, 0.88), 0.2, 0.0, 6.0))
		lk.ball(train, 0.22, Vector3(s * 85.7, 1.35, -0.55), lk.pbr(Color(1.0, 0.97, 0.88), 0.2, 0.0, 6.0))
	train.position = Vector3(-3000.0, 13.0, 0.0)

# ── 서문: 도시가 시작되는 곳 ──
func _build_west_gate(east: bool) -> void:
	var g := Node3D.new()
	g.position.x = Game.X1 if east else Game.X0
	g.rotation.y = PI if east else 0.0
	add_child(g)
	var st: StandardMaterial3D = lk.pbr(Color(0.80, 0.76, 0.68), 0.7)
	var au: StandardMaterial3D = lk.pbr(Color(1.0, 0.70, 0.22), 0.3, 0.8)
	for z in [-24.6, -10.4, 10.4, 24.6]:
		lk.box(g, Vector3(2.0, 15.0, 2.0), Vector3(-0.4, 7.5, z), st, 0.12)
		lk.box(g, Vector3(2.5, 0.5, 2.5), Vector3(-0.4, 15.2, z), au, 0.06)
		lk.box(g, Vector3(0.10, 13.0, 0.35), Vector3(-1.45, 7.0, z), lk.pbr(Color(1.0, 0.74, 0.42), 0.4, 0.0, 3.0), 0.02)
	lk.box(g, Vector3(1.6, 3.4, 53.0), Vector3(-0.4, 17.2, 0), st, 0.12)
	lk.box(g, Vector3(2.0, 0.35, 54.0), Vector3(-0.4, 19.1, 0), au, 0.05)
	world.sign_text(g, "더 라인 동문" if east else "더 라인 서문", Vector3(-1.24, 17.5, 0), -90.0, 0.018)
	world.sign_text(g, "직진 170 km", Vector3(-1.24, 16.15, 0), -90.0, 0.0056, Color(1.0, 0.78, 0.4))
	world.sign_text(g, "작업로 · 사막" if east else "작업로 · 바다", Vector3(0.44, 17.3, 0), 90.0, 0.012)
	for z in [-9.0, 9.0]:   # 산책로 입구의 낮은 기둥
		for k in 3:
			lk.cyl(g, 0.16, 0.9, Vector3(-0.4, 0.45, z - signf(z) * (0.6 + k * 1.3)), lk.pbr(lk.STEEL, 0.3, 0.85))
	lk.set_layer(g, L_NOREFL)

# ── 상점가 ──
func _label(parent: Node3D, text: String, pos: Vector3) -> Label3D:
	return world.marker(parent, text, pos)

func _table(p: Node3D, at: Vector3, cloth: Color) -> void:
	var wood: StandardMaterial3D = lk.pbr(Color(0.42, 0.27, 0.15), 0.7)
	lk.cyl(p, 0.62, 0.05, at + Vector3(0, 0.98, 0), wood, Vector3.UP, -1.0, 26)
	lk.cyl(p, 0.05, 0.98, at + Vector3(0, 0.49, 0), lk.pbr(lk.INK, 0.4, 0.5))
	lk.cyl(p, 0.34, 0.04, at + Vector3(0, 0.02, 0), lk.pbr(lk.INK, 0.4, 0.5))
	lk.rod(p, at + Vector3(0, 0.98, 0), at + Vector3(0, 2.7, 0), 0.03, lk.pbr(lk.STEEL, 0.3, 0.8))
	lk.cyl(p, 1.55, 0.42, at + Vector3(0, 2.78, 0), lk.pbr(cloth, 0.85), Vector3.UP, 0.05, 8)
	for a in 3:
		var o := Vector3(cos(a * 2.1 + 0.4), 0, sin(a * 2.1 + 0.4))
		lk.cyl(p, 0.19, 0.06, at + o * 1.02 + Vector3(0, 0.68, 0), wood)
		lk.cyl(p, 0.035, 0.66, at + o * 1.02 + Vector3(0, 0.33, 0), lk.pbr(lk.INK, 0.4, 0.5))
	_mug(p, at + Vector3(0.22, 1.0, 0.1), 0.085)
	_mug(p, at + Vector3(-0.2, 1.0, -0.18), 0.085)

func _mug(p: Node3D, at: Vector3, r: float) -> Node3D:   # 거품 넘치는 맥주잔
	var g := Node3D.new()
	g.position = at
	p.add_child(g)
	var foam: StandardMaterial3D = lk.pbr(Color(0.99, 0.97, 0.91), 0.75, 0.0, 0.12)
	var gl: StandardMaterial3D = lk.pbr(Color(0.88, 0.93, 0.95), 0.08, 0.1)
	lk.cyl(g, r, r * 2.1, Vector3(0, r * 1.15, 0), lk.beer_mat(), Vector3.UP, r * 1.04, 28)
	lk.cyl(g, r * 1.07, r * 0.22, Vector3(0, r * 0.11, 0), gl, Vector3.UP, -1.0, 28)
	for k in 8:
		var a := TAU * k / 8.0
		lk.box(g, Vector3(r * 0.10, r * 1.9, r * 0.06), Vector3(cos(a) * r * 1.03, r * 1.1, sin(a) * r * 1.03), gl, r * 0.02).rotation.y = -a + PI * 0.5
	lk.torus(g, r * 0.42, r * 0.66, Vector3(r * 1.34, r * 1.12, 0), gl, Vector3.BACK, Vector3(1.0, 1.0, 1.25))
	for k in 9:
		var a2 := TAU * k / 9.0
		lk.ball(g, r * 0.36, Vector3(cos(a2) * r * 0.74, r * 2.26, sin(a2) * r * 0.74), foam)
	lk.ball(g, r * 0.80, Vector3(0, r * 2.34, 0), foam, Vector3(1.0, 0.62, 1.0))
	lk.ball(g, r * 0.24, Vector3(r * 0.95, r * 1.92, r * 0.42), foam, Vector3(1.0, 1.7, 1.0))
	return g

func _string_lights(p: Node3D, a: Vector3, b: Vector3, n: int, sag: float) -> void:
	var last := a
	var m: StandardMaterial3D = lk.pbr(Color(1.0, 0.78, 0.42), 0.4, 0.0, 4.5)
	for i in range(1, n + 1):
		var t := float(i) / n
		var q := a.lerp(b, t) - Vector3(0, sin(t * PI) * sag, 0)
		lk.rod(p, last, q, 0.012, lk.pbr(lk.INK, 0.6))
		if i < n:
			lk.ball(p, 0.075, q - Vector3(0, 0.09, 0), m)
		last = q

func _build_arcade() -> void:
	arcade = Node3D.new()
	add_child(arcade)
	for d in Game.CITY_SHOPS:
		var root := Node3D.new()
		root.position = Vector3(d["dx"], 0.0, 0.0)
		arcade.add_child(root)
		match d["id"]:
			"pub":
				_pub(root)
			"hats":
				_hat_shop(root)
			"stall":
				_stall(root, d["z"])
			"train":
				_station(root)
		var lb := _label(arcade, d["name"], Vector3(d["dx"], 7.4 if d["id"] != "pub" else 9.0, d["z"]))
		lb.modulate = Color(1.0, 0.86, 0.62)
		shops.append({"data": d, "label": lb})
	lk.set_layer(arcade, L_NOREFL)

func _pub(root: Node3D) -> void:   # 북쪽 줄. 앞면이 +z
	var wall: StandardMaterial3D = lk.pbr(Color(0.33, 0.13, 0.08), 0.8)
	var wood: StandardMaterial3D = lk.pbr(Color(0.36, 0.21, 0.10), 0.65)
	var dark: StandardMaterial3D = lk.pbr(Color(0.09, 0.06, 0.045), 0.6)
	var glow: StandardMaterial3D = lk.pbr(Color(0.95, 0.55, 0.22), 0.5, 0.0, 0.50)
	var h := Node3D.new()
	h.position = Vector3(0, 0, -27.0)
	root.add_child(h)
	lk.box(h, Vector3(26.0, 9.5, 15.0), Vector3(0, 4.75, -8.0), wall, 0.15)
	lk.box(h, Vector3(27.0, 0.6, 16.0), Vector3(0, 9.7, -8.0), wood, 0.1)
	for i in 9:   # 목조 골조
		lk.box(h, Vector3(0.32, 9.4, 0.3), Vector3(-12.8 + i * 3.2, 4.7, -0.42), dark, 0.04)
	for y in [4.5, 9.2]:
		lk.box(h, Vector3(26.0, 0.34, 0.34), Vector3(0, y, -0.40), dark, 0.04)
	for i in 8:   # 위층 창
		lk.box(h, Vector3(1.9, 2.3, 0.12), Vector3(-11.2 + i * 3.2, 6.9, -0.48), glow, 0.03)
		lk.box(h, Vector3(0.10, 2.3, 0.16), Vector3(-11.2 + i * 3.2, 6.9, -0.44), dark, 0.02)
		lk.box(h, Vector3(1.9, 0.10, 0.16), Vector3(-11.2 + i * 3.2, 6.9, -0.44), dark, 0.02)
	# 1층: 활짝 열린 바
	lk.box(h, Vector3(21.0, 3.7, 0.2), Vector3(0, 2.05, -0.36), glow, 0.03)
	lk.box(h, Vector3(20.0, 1.15, 0.7), Vector3(0, 0.60, 0.35), wood, 0.05)
	lk.box(h, Vector3(20.6, 0.10, 1.05), Vector3(0, 1.22, 0.40), dark, 0.03)
	for i in 22:   # 뒷벽의 술병
		lk.cyl(h, 0.10, 0.52, Vector3(-9.6 + i * 0.91, 2.75, -0.16), lk.pbr([Color(0.10, 0.35, 0.12), Color(0.45, 0.20, 0.05), Color(0.65, 0.55, 0.20), Color(0.12, 0.22, 0.40)][i % 4], 0.12, 0.0, 0.15), Vector3.UP, 0.05, 10)
	lk.box(h, Vector3(20.4, 0.08, 0.35), Vector3(0, 2.46, -0.16), dark, 0.02)
	for i in 6:   # 탭
		var x := -7.5 + i * 3.0
		lk.cyl(h, 0.05, 0.62, Vector3(x, 1.56, 0.32), lk.pbr(Color(0.95, 0.75, 0.30), 0.2, 0.9))
		lk.rod(h, Vector3(x, 1.80, 0.32), Vector3(x, 1.80, 0.56), 0.035, lk.pbr(Color(0.95, 0.75, 0.30), 0.2, 0.9))
		lk.cyl(h, 0.045, 0.26, Vector3(x, 2.00, 0.32), lk.pbr(lk.HIVIS, 0.4), Vector3.UP, 0.06)
		if i % 2 == 0:
			_mug(h, Vector3(x + 0.9, 1.28, 0.5), 0.11)
	for i in 13:   # 줄무늬 차양
		lk.box(h, Vector3(1.66, 0.09, 2.3), Vector3(-9.96 + i * 1.66, 4.10, 0.75), lk.pbr(Color(0.80, 0.48, 0.05) if i % 2 else Color(0.93, 0.90, 0.83), 0.85), 0.02).rotation.x = 0.30
	# 지붕의 대형 맥주잔
	var mug := _mug(h, Vector3(-6.2, 10.0, -5.0), 2.3)
	mug.name = "Mug"
	lk.box(h, Vector3(13.4, 3.4, 0.4), Vector3(4.6, 12.1, -2.6), dark, 0.08)
	for y in [10.5, 13.7]:
		lk.box(h, Vector3(13.6, 0.12, 0.5), Vector3(4.6, y, -2.6), lk.pbr(Color(1.0, 0.62, 0.12), 0.4, 0.0, 4.0), 0.03)
	world.sign_text(h, "두 벽 사이 호프", Vector3(4.6, 12.5, -2.38), 0.0, 0.0126, Color(1.0, 0.80, 0.36))
	world.sign_text(h, "생맥주 · 케그 도매", Vector3(4.6, 11.05, -2.38), 0.0, 0.0050)
	for q in [[-10.6, 1.9, Color(0.75, 0.12, 0.08)], [10.4, 1.7, Color(0.10, 0.36, 0.30)], [-7.2, 2.6, Color(0.85, 0.52, 0.08)]]:
		_table(h, Vector3(q[0], 0, q[1] + 0.6), q[2])
	for i in 7:
		lk.keg(h, Vector3(11.9 - (i % 4) * 0.46, 0.52 * (i / 4), 2.7), 1.0)
	_string_lights(h, Vector3(-13, 5.2, 0.2), Vector3(-6, 4.7, 4.4), 9, 0.7)
	_string_lights(h, Vector3(-6, 4.7, 4.4), Vector3(6, 4.7, 4.4), 13, 0.8)
	_string_lights(h, Vector3(6, 4.7, 4.4), Vector3(13, 5.2, 0.2), 9, 0.7)
	for x in [-6.0, 6.0]:
		lk.rod(h, Vector3(x, 0, 4.4), Vector3(x, 4.8, 4.4), 0.05, dark)
	for x in [-7.0, 0.0, 7.0]:
		var o := OmniLight3D.new()
		o.position = Vector3(x, 3.4, 2.2)
		o.light_color = Color(1.0, 0.66, 0.34)
		o.light_energy = 1.1
		o.omni_range = 9.0
		h.add_child(o)
	world.collider(root, Vector3(26.0, 9.0, 3.0), Vector3(0, 4.5, -26.4))

func _hat_shop(root: Node3D) -> void:   # 남쪽 줄. 앞면이 -z
	var h := Node3D.new()
	h.position = Vector3(0, 0, 27.0)
	h.rotation.y = PI
	root.add_child(h)
	var wall: StandardMaterial3D = lk.pbr(Color(0.20, 0.52, 0.50), 0.7)
	var cream: StandardMaterial3D = lk.pbr(Color(0.93, 0.88, 0.76), 0.7)
	var glow: StandardMaterial3D = lk.pbr(Color(1.0, 0.80, 0.55), 0.5, 0.0, 0.75)
	lk.box(h, Vector3(22.0, 8.0, 14.0), Vector3(0, 4.0, -7.6), wall, 0.4)
	lk.box(h, Vector3(22.8, 0.5, 14.8), Vector3(0, 8.1, -7.6), cream, 0.15)
	for x in [-7.2, 0.0, 7.2]:   # 둥근 진열창
		lk.box(h, Vector3(6.0, 3.6, 0.3), Vector3(x, 2.4, -0.62), cream, 0.12)
		lk.box(h, Vector3(5.4, 3.0, 0.2), Vector3(x, 2.4, -0.48), glow if x != 0.0 else lk.pbr(Color(0.30, 0.17, 0.09), 0.6), 0.05)
	lk.box(h, Vector3(2.0, 3.0, 0.22), Vector3(0, 1.9, -0.42), lk.pbr(Color(0.75, 0.93, 0.95), 0.1, 0.0, 0.25), 0.04)
	for i in 6:   # 진열된 모자
		var x := (-9.0 + (i % 3) * 1.8) if i < 3 else (5.4 + (i % 3) * 1.8)
		lk.cyl(h, 0.07, 1.5, Vector3(x, 1.65, -0.10), lk.pbr(lk.STEEL, 0.3, 0.8))
		lk.ball(h, 0.27, Vector3(x, 2.45, -0.10), cream, Vector3(1.0, 1.12, 1.0))
		var ht: Node3D = lk.hat(i + 1)
		ht.position = Vector3(x, 2.68, -0.10)
		h.add_child(ht)
	var big: Node3D = lk.hat(3)   # 지붕의 큰 모자
	big.position = Vector3(-5.2, 9.7, -4.4)
	big.scale = Vector3.ONE * 7.0
	big.rotation = Vector3(0.12, 0.5, 0.10)
	h.add_child(big)
	lk.box(h, Vector3(11.0, 2.5, 0.35), Vector3(4.6, 10.0, -2.0), lk.pbr(lk.INK, 0.5), 0.08)
	lk.box(h, Vector3(11.2, 0.12, 0.42), Vector3(4.6, 8.85, -2.0), lk.pbr(Color(0.15, 0.85, 0.80), 0.4, 0.0, 4.0), 0.03)
	world.sign_text(h, "모자 사막", Vector3(4.6, 10.1, -1.80), 0.0, 0.0126, Color(0.70, 1.0, 0.96))
	for i in 12:
		lk.box(h, Vector3(1.80, 0.09, 1.8), Vector3(-9.9 + i * 1.8, 4.75, 0.30), lk.pbr(Color(0.90, 0.36, 0.20) if i % 2 else Color(0.95, 0.92, 0.85), 0.85), 0.02).rotation.x = 0.28
	for x in [-6.0, 6.0]:
		var o := OmniLight3D.new()
		o.position = Vector3(x, 3.6, 2.2)
		o.light_color = Color(1.0, 0.84, 0.62)
		o.light_energy = 1.8
		o.omni_range = 8.0
		h.add_child(o)

func _stall(root: Node3D, z: float) -> void:   # 산책로 위 노점. 앞면이 +z(차도 쪽)
	var h := Node3D.new()
	h.position = Vector3(0, 0, z)
	root.add_child(h)
	var red: StandardMaterial3D = lk.pbr(Color(0.74, 0.13, 0.07), 0.55)
	var cream: StandardMaterial3D = lk.pbr(Color(0.94, 0.89, 0.78), 0.7)
	lk.box(h, Vector3(4.6, 1.15, 2.0), Vector3(0, 0.62, 0), red, 0.08)
	lk.box(h, Vector3(4.9, 0.10, 2.4), Vector3(0, 1.24, 0.05), cream, 0.03)
	for x in [-2.2, 2.2]:
		for q in [-0.95, 0.95]:
			lk.rod(h, Vector3(x, 1.2, q), Vector3(x, 3.1, q), 0.05, lk.pbr(lk.STEEL, 0.3, 0.8))
	for i in 8:
		var b: MeshInstance3D = lk.box(h, Vector3(0.68, 0.08, 3.0), Vector3(-2.38 + i * 0.68, 3.22, 0.0), red if i % 2 else cream, 0.02)
		b.rotation.x = 0.10
	_spit = Node3D.new()   # 돌아가는 고기 기둥
	_spit.position = Vector3(-1.35, 1.32, -0.1)
	h.add_child(_spit)
	lk.cyl(_spit, 0.26, 1.15, Vector3(0, 0.72, 0), lk.pbr(Color(0.52, 0.25, 0.10), 0.55), Vector3.UP, 0.42, 9)
	lk.cyl(_spit, 0.025, 1.75, Vector3(0, 0.80, 0), lk.pbr(lk.STEEL, 0.3, 0.9))
	for k in 7:
		lk.torus(_spit, 0.23 + k * 0.024, 0.30 + k * 0.024, Vector3(0.012 * (k % 3), 0.22 + k * 0.16, 0), lk.pbr(Color(0.40, 0.17, 0.06), 0.6))
	lk.box(h, Vector3(0.12, 1.3, 0.7), Vector3(-2.02, 2.0, -0.1), lk.pbr(Color(1.0, 0.32, 0.06), 0.5, 0.0, 3.0), 0.02)
	for i in 4:
		lk.cyl(h, 0.13, 0.20, Vector3(0.2 + i * 0.42, 1.40, 0.35), lk.pbr([Color(0.20, 0.50, 0.14), Color(0.80, 0.20, 0.10), Color(0.92, 0.88, 0.76), Color(0.55, 0.36, 0.10)][i], 0.7), Vector3.UP, 0.15)
	lk.box(h, Vector3(4.4, 0.85, 0.12), Vector3(0, 3.85, 1.2), lk.pbr(lk.INK, 0.5), 0.04)
	world.sign_text(h, "낙타네 샤와르마", Vector3(0, 3.86, 1.28), 0.0, 0.0044, Color(1.0, 0.72, 0.36))
	world.sign_text(h, "낙타네 샤와르마", Vector3(0, 3.86, 1.12), 180.0, 0.0044, Color(1.0, 0.72, 0.36))
	var o := OmniLight3D.new()
	o.position = Vector3(0, 2.8, 0.4)
	o.light_color = Color(1.0, 0.72, 0.44)
	o.light_energy = 1.6
	o.omni_range = 6.5
	h.add_child(o)
	world.collider(h, Vector3(4.8, 2.4, 2.2), Vector3(0, 1.2, 0))

func _station(root: Node3D) -> void:   # 철길 북쪽에 붙은 승강장과 승강기 탑
	var wh: StandardMaterial3D = lk.pbr(Color(0.86, 0.87, 0.87), 0.35)
	var gl := StandardMaterial3D.new()
	gl.albedo_color = Color(0.45, 0.72, 0.80, 0.30)
	gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gl.roughness = 0.06
	lk.box(root, Vector3(60.0, 0.7, 4.0), Vector3(0, 12.9, -5.0), wh, 0.08)
	lk.box(root, Vector3(58.0, 0.3, 7.6), Vector3(0, 18.4, -3.2), wh, 0.12)
	lk.box(root, Vector3(57.0, 0.12, 0.2), Vector3(0, 18.18, -6.6), lk.pbr(Color(0.30, 0.80, 1.0), 0.4, 0.0, 3.5), 0.03)
	for i in 7:
		lk.rod(root, Vector3(-27.0 + i * 9.0, 13.2, -6.6), Vector3(-27.0 + i * 9.0, 18.3, -5.4), 0.10, wh)
	lk.box(root, Vector3(4.4, 17.5, 3.6), Vector3(0, 8.75, -9.2), gl, 0.05)
	for x in [-2.2, 2.2]:
		for z in [-7.4, -11.0]:
			lk.rod(root, Vector3(x, 0, z), Vector3(x, 17.6, z), 0.13, wh)
	lk.box(root, Vector3(3.2, 2.8, 2.6), Vector3(0, 1.5, -9.2), lk.pbr(Color(1.0, 0.90, 0.72), 0.4, 0.0, 0.55), 0.05)
	lk.box(root, Vector3(5.4, 0.4, 4.6), Vector3(0, 3.6, -9.2), wh, 0.08)
	lk.box(root, Vector3(6.4, 1.7, 0.3), Vector3(0, 5.1, -11.5), lk.pbr(Color(0.03, 0.20, 0.42), 0.5), 0.05)
	_km.append(world.sign_text(root, "", Vector3(0, 5.42, -11.68), 180.0, 0.0062))
	world.sign_text(root, "더 라인 고속철", Vector3(0, 4.68, -11.68), 180.0, 0.0031, Color(0.7, 0.9, 1.0))
	world.collider(root, Vector3(4.6, 6.0, 3.0), Vector3(0, 3.0, -8.6))

# ── 휴게소: 케그를 사 준다 ──
func _build_stands() -> void:
	for k in 3:
		var n := Node3D.new()
		add_child(n)
		var wood: StandardMaterial3D = lk.pbr(Color(0.46, 0.30, 0.16), 0.75)
		lk.box(n, Vector3(6.0, 1.1, 0.8), Vector3(0, 0.57, -1.6), wood, 0.05)
		lk.box(n, Vector3(6.4, 0.10, 1.15), Vector3(0, 1.18, -1.6), lk.pbr(Color(0.20, 0.13, 0.08), 0.5), 0.03)
		for x in [-3.4, 3.4]:
			for z in [-2.4, 2.4]:
				lk.rod(n, Vector3(x, 0, z), Vector3(x, 3.3, z), 0.06, lk.pbr(lk.STEEL, 0.3, 0.8))
		var top: MeshInstance3D = lk.cyl(n, 5.3, 1.5, Vector3(0, 4.0, 0), lk.pbr(Color(0.86, 0.50, 0.07), 0.85), Vector3.UP, 0.1, 4)
		top.rotation.y = PI * 0.25
		top.scale = Vector3(1.0, 1.0, 0.78)
		lk.box(n, Vector3(6.2, 1.25, 0.16), Vector3(0, 2.72, -2.52), lk.pbr(lk.INK, 0.5), 0.04)
		world.sign_text(n, "작업자 휴게소", Vector3(0, 2.92, -2.62), 180.0, 0.0050, Color(1.0, 0.82, 0.45))
		var p: Label3D = world.sign_text(n, "맥주 삽니다", Vector3(0, 2.42, -2.62), 180.0, 0.0032)
		for i in 3:
			_mug(n, Vector3(-2.0 + i * 1.9, 1.24, -1.7), 0.12)
		for i in 5:
			lk.keg(n, Vector3(2.0 + (i % 3) * 0.45, 0.52 * (i / 3), 1.6))
		for i in 4:
			var x2 := -2.4 + i * 1.6
			lk.cyl(n, 0.20, 0.07, Vector3(x2, 0.72, -2.75), wood)
			lk.cyl(n, 0.035, 0.70, Vector3(x2, 0.35, -2.75), lk.pbr(lk.INK, 0.4, 0.5))
		var o := OmniLight3D.new()
		o.position = Vector3(0, 2.9, 0)
		o.light_color = Color(1.0, 0.74, 0.44)
		o.light_energy = 1.8
		o.omni_range = 9.0
		n.add_child(o)
		var lb := _label(n, "", Vector3(0, 5.8, 0))
		lb.modulate = Color(1.0, 0.78, 0.36)
		world.collider(n, Vector3(6.2, 1.3, 1.0), Vector3(0, 0.65, -1.6))
		stands.append({"node": n, "gate": -1, "i": 0, "price": p, "label": lb})

# ── 바깥 역 입구: 유리 정자 안에 개찰구와 지하 승강장으로 내려가는 에스컬레이터 ──
func _build_entries() -> void:
	var wh: StandardMaterial3D = lk.pbr(Color(0.88, 0.89, 0.88), 0.4)
	var blue: StandardMaterial3D = lk.pbr(Color(0.03, 0.22, 0.46), 0.45)
	var dark: StandardMaterial3D = lk.pbr(Color(0.03, 0.035, 0.04), 0.7)
	var lit: StandardMaterial3D = lk.pbr(Color(1.0, 0.90, 0.72), 0.6, 0.0, 0.45)
	var cy: StandardMaterial3D = lk.pbr(Color(0.30, 0.80, 1.0), 0.4, 0.0, 3.0)
	var al: StandardMaterial3D = lk.pbr(lk.STEEL, 0.32, 0.85)
	var gl := StandardMaterial3D.new()
	gl.albedo_color = Color(0.55, 0.80, 0.88, 0.22)
	gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gl.roughness = 0.05
	for j in 4:
		var n := Node3D.new()   # 앞(벽 쪽)이 -z
		add_child(n)
		lk.box(n, Vector3(9.0, 0.14, 7.4), Vector3(0, 0.07, 0.2), lk.pbr(Color(0.58, 0.56, 0.52), 0.8), 0.03)
		for x in [-4.0, 4.0]:
			for z in [-2.9, 3.3]:
				lk.box(n, Vector3(0.26, 3.9, 0.26), Vector3(x, 1.95, z), wh, 0.05)
			lk.box(n, Vector3(0.05, 3.0, 5.9), Vector3(x, 1.7, 0.2), gl, 0.0)
		for i in 9:   # 휘어진 지붕
			var a := lerpf(-0.62, 0.62, i / 8.0)
			var p: MeshInstance3D = lk.box(n, Vector3(1.24, 0.16, 7.9), Vector3(sin(a) * 7.6, 3.95 + (cos(a) - cos(0.62)) * 7.6 * 0.55, 0.2), wh, 0.03)
			p.rotation.z = -a * 0.62
		lk.box(n, Vector3(9.3, 0.12, 0.14), Vector3(0, 3.92, -3.75), cy, 0.03)
		lk.box(n, Vector3(8.0, 3.3, 0.2), Vector3(0, 1.75, 3.4), blue, 0.04)
		lk.box(n, Vector3(5.6, 1.5, 0.08), Vector3(0, 2.15, 3.26), lit, 0.03)
		for i in 9:   # 노선도
			lk.cyl(n, 0.09, 0.04, Vector3(-2.4 + i * 0.6, 2.15, 3.20), blue if i != 4 else lk.pbr(lk.HIVIS, 0.4, 0.0, 1.0), Vector3.BACK, -1.0, 14)
		lk.box(n, Vector3(5.0, 0.05, 0.05), Vector3(0, 2.15, 3.21), blue, 0.0)
		# 내려가는 구멍과 에스컬레이터
		lk.box(n, Vector3(3.4, 0.05, 3.5), Vector3(0, 0.15, 1.0), dark, 0.0)
		for i in 7:
			lk.box(n, Vector3(1.4, 0.04, 0.42), Vector3(-0.8, 0.185, -0.5 + i * 0.5), al, 0.0)
			lk.box(n, Vector3(1.4, 0.04, 0.42), Vector3(0.8, 0.185, -0.5 + i * 0.5), al, 0.0)
		for x in [-1.62, 0.0, 1.62]:
			lk.box(n, Vector3(0.10, 0.9, 3.6), Vector3(x, 0.60, 1.0), gl, 0.0)
			lk.box(n, Vector3(0.16, 0.07, 3.7), Vector3(x, 1.06, 1.0), dark, 0.03)
		for i in 4:   # 개찰구
			var gx := -2.7 + i * 1.8
			lk.box(n, Vector3(0.24, 1.0, 1.1), Vector3(gx, 0.62, -1.9), wh, 0.08)
			lk.box(n, Vector3(0.20, 0.04, 0.34), Vector3(gx, 1.14, -2.1), cy, 0.02)
			if i < 3:
				lk.box(n, Vector3(0.62, 0.55, 0.05), Vector3(gx + 0.45, 0.82, -1.9), lk.pbr(lk.HIVIS, 0.4), 0.02)
				lk.box(n, Vector3(0.62, 0.55, 0.05), Vector3(gx + 1.35, 0.82, -1.9), lk.pbr(lk.HIVIS, 0.4), 0.02)
		lk.box(n, Vector3(8.4, 1.15, 0.22), Vector3(0, 4.95, -3.6), blue, 0.05)
		for x in [-3.2, 3.2]:
			lk.rod(n, Vector3(x, 3.9, -3.5), Vector3(x, 4.5, -3.6), 0.06, al)
		lk.bake(n)
		var nm: Label3D = world.sign_text(n, "", Vector3(0, 5.12, -3.73), 180.0, 0.0050)
		world.sign_text(n, "더 라인 고속철 · 열차 타는 곳", Vector3(0, 4.62, -3.73), 180.0, 0.0024, Color(0.7, 0.9, 1.0))
		var o := OmniLight3D.new()
		o.position = Vector3(0, 3.2, 0.4)
		o.light_color = Color(0.80, 0.93, 1.0)
		o.light_energy = 1.3
		o.omni_range = 7.5
		n.add_child(o)
		var lb := _label(n, "", Vector3(0, 6.8, 0))
		lb.modulate = Color(0.62, 0.88, 1.0)
		world.collider(n, Vector3(8.2, 3.6, 0.5), Vector3(0, 1.8, 3.4))
		for x in [-4.0, 4.0]:
			world.collider(n, Vector3(0.3, 3.6, 6.0), Vector3(x, 1.8, 0.2))
		world.collider(n, Vector3(3.5, 1.1, 3.6), Vector3(0, 0.6, 1.1))
		entries.append({"node": n, "k": -1, "side": 1 if j < 2 else -1, "name": nm, "label": lb})

func _place_entries(f: Vector3) -> void:   # 벽마다 가까운 역 둘
	var c: Array = [Game.BASE_ST]
	for g in range(maxi(0, _gate - 1), mini(Game.GATE_N - 1, _gate + 1) + 1):
		c.append(g)
	c.sort_custom(func(a, b): return absf(Game.st_x(a) - f.x) < absf(Game.st_x(b) - f.x))
	for j in 4:
		var e: Dictionary = entries[j]
		var k: int = c[j % 2]
		if e["k"] == k:
			continue
		e["k"] = k
		e["node"].position = Vector3(Game.st_x(k), 0.0, e["side"] * (FZ + ST_Z))
		e["node"].rotation.y = 0.0 if e["side"] > 0 else PI
		e["name"].text = Game.st_name(k)

func station_at(p: Vector3) -> int:   # 서 있는 자리의 역 번호. 아니면 -1
	for e in entries:
		var q: Vector3 = e["node"].position
		if e["k"] >= 0 and absf(p.x - q.x) < 4.6 and absf(p.z - q.z) < 6.6:
			return e["k"]
	var s := near_shop(p)
	return Game.gate_at(p.x) if not s.is_empty() and s["id"] == "train" else -1

func near_stand(at: Vector2, r := 16.0) -> Dictionary:
	for s in stands:
		if s["gate"] >= 0 and Vector2(s["node"].position.x - at.x, s["node"].position.z - at.y).length() < r:
			return s
	return {}

func near_shop(p: Vector3) -> Dictionary:
	if p.y > 3.0 or absf(p.z) > 40.0:
		return {}
	var g := Game.gate_x(Game.gate_at(p.x))
	for d in Game.CITY_SHOPS:
		var dx: float = absf(p.x - g - d["dx"])
		if dx < d["r"] + (4.0 if d["id"] == "pub" else 0.0) and absf(p.z - d["z"]) < minf(d["r"], 5.0):
			return d
	return {}

func shop_pos(i: int) -> Vector3:
	var d: Dictionary = Game.CITY_SHOPS[i]
	return Vector3(Game.gate_x(Game.gate_at(world.player.global_position.x)) + d["dx"], 0.0, d["z"])

# 카트가 맥줏집 앞에 서 있는가(케그는 카트에 싣는다)
func cart_at_pub() -> bool:
	var g := Game.gate_x(Game.gate_at(world.player.global_position.x))
	return Game.cart_lv > 0 and Vector2(Game.cart_pos.x - g - Game.CITY_SHOPS[0]["dx"], Game.cart_pos.y - Game.CITY_SHOPS[0]["z"]).length() < 26.0

# ── 충돌체: 건물 줄은 통로 네거리에서 끊기고, 수로 난간은 100 m 마디 ──
func _build_colliders() -> void:
	_body = StaticBody3D.new()
	_rails = StaticBody3D.new()
	add_child(_body)
	add_child(_rails)
	for i in 6:
		var cs := CollisionShape3D.new()
		cs.shape = BoxShape3D.new()
		_body.add_child(cs)
	for i in 14:
		var cs2 := CollisionShape3D.new()
		cs2.shape = BoxShape3D.new()
		_rails.add_child(cs2)
	place_colliders(8.0)

func place_colliders(x: float) -> void:
	_px = x
	var g := Game.gate_at(x)
	for i in 3:
		var a := Game.gate_x(g - 1 + i) - 1000.0 + 8.0
		var e := a + 984.0
		if i == 2 and g == Game.GATE_N - 1:
			e = Game.X1
		a = maxf(a, Game.X0 + 1.0)
		for s in 2:
			var cs: CollisionShape3D = _body.get_child(i * 2 + s)
			cs.disabled = e <= a
			(cs.shape as BoxShape3D).size = Vector3(maxf(0.1, e - a), 60.0, 50.0)
			cs.position = Vector3((a + e) * 0.5, 30.0, (26.0 + 25.0) * (1.0 if s == 0 else -1.0))
	var j0 := int(floor((x - 85.0) / 100.0)) - 2
	for i in 7:
		var m := (j0 + i) * 100.0 + 85.0
		var a := maxf(m - 45.0, Game.X0 + 1.0)
		var e := minf(m + 45.0, Game.X1 - 1.0)
		for s in 2:
			var cs: CollisionShape3D = _rails.get_child(i * 2 + s)
			cs.disabled = e <= a
			(cs.shape as BoxShape3D).size = Vector3(maxf(0.1, e - a), 1.6, 0.3)
			cs.position = Vector3((a + e) * 0.5, 0.8, 5.25 * (1.0 if s == 0 else -1.0))

# ── 매 프레임 ──
func update(f: Vector3, dt: float) -> void:
	var show_: bool = world.cine.on()
	var inside: bool = world.player.mode == 3 and not show_
	var az := absf(f.z)
	var in_city: bool = az < FZ and Game.end_dist(f.x) > -2.0 and not inside
	var g := Game.gate_at(f.x)
	var gd := absf(f.x - Game.gate_x(g))
	# 도시는 보일 때만: 안에 있을 때, 서쪽 끝에서 들여다볼 때, 통로 앞, 지붕 높이
	var half := SPAN if in_city or Game.end_dist(f.x) < 40.0 or f.y > 440.0 else (260.0 if gd < 60.0 and f.y < 60.0 else 0.0)
	far_root.visible = half > 0.0 and not inside
	if far_root.visible and (absf(f.x - _cx) > (420.0 if show_ and in_city else 90.0) or (half > 700.0) != multi["tower"].get_meta("wide", false)):
		multi["tower"].set_meta("wide", half > 700.0)
		refill(snappedf(f.x, 60.0), half)
	if absf(f.x - _px) > 60.0 and not show_:
		place_colliders(f.x)
	if g != _gate:
		_gate = g
		_fill_gates(g)
		arcade.position.x = Game.gate_x(g)
		for r in _gate_signs:
			r.position.x = Game.gate_x(g)
		for i in 4:
			_km[i].text = "%d km 통로" % g
		_km[4].text = "기지역" if g == Game.BASE_GATE else "%d km역" % g
		_place_stands(f)
		_place_entries(f)
	arcade.visible = far_root.visible and absf(f.x - arcade.position.x + 100.0) < 620.0
	# 주민
	if far_root.visible:
		var px := snappedf(f.x, 40.0)
		if people.position.x != px:
			people.position.x = px
			_people_mat.set_shader_parameter("cx", px)
		_people_mat.set_shader_parameter("crowd", crowd())
		var nt: float = world.night
		for i in _lamps.size():
			var lx := snappedf(f.x, 28.0) + (i / 2 - 1.5) * 28.0 + (7.0 if i % 2 == 0 else 21.0)
			_lamps[i].position = Vector3(lx, 5.6, 19.6 if i % 2 == 0 else -19.6)
			_lamps[i].visible = nt > 0.03 and Game.end_dist(lx) > 0.0
			_lamps[i].light_energy = 2.6 * nt
		if _spit:
			_spit.rotate_y(dt * 0.9)
	# 고속철: 동쪽으로, 다음엔 서쪽으로
	_tx += dt * 105.0
	if _tx > 2600.0:
		_tx = -2600.0
		_whoosh = false
		train.set_meta("dir", -train.get_meta("dir", 1.0))
	var dir: float = train.get_meta("dir", 1.0)
	train.position.x = f.x + _tx * dir
	train.visible = Game.end_dist(train.position.x) > 90.0 and not (show_ and in_city)   # 내가 탄 열차와 겹치지 않게
	if not _whoosh and _tx > -190.0:
		_whoosh = true
		if in_city and train.visible:
			Game.sound.emit("train")
	# 이름표
	var cam: Camera3D = world.player.cam
	for s in shops:
		var lb: Label3D = s["label"]
		var d: float = Vector2(f.x - lb.global_position.x, f.z - lb.global_position.z).length()
		lb.visible = in_city and not show_ and arcade.visible and d > 42.0 and d < 260.0 and cam != null
		lb.text = "%s %d m" % [s["data"]["name"], int(d)]
	for e in entries:
		var de: float = Vector2(f.x - e["node"].position.x, f.z - e["node"].position.z).length()
		e["label"].visible = not inside and not in_city and not show_ and e["side"] * f.z > 0.0 and de > 13.0 and de < 240.0
		e["label"].text = "철도역 %d m" % int(de)
	if Engine.get_process_frames() % 20 == 0:
		_place_stands(f)
		_place_entries(f)
		for s in stands:
			if s["gate"] < 0:
				continue
			var pr := Game.stand_price(s["gate"], s["i"])
			s["price"].text = "맥주 삽니다 · 시세 ×%.2f" % pr
			var d2: float = s["node"].position.distance_to(f)
			s["label"].visible = Game.keg_n > 0 and not inside and not in_city and s["node"].position.z * f.z > 0.0 and d2 > 12.0 and d2 < 700.0
			s["label"].text = "휴게소 ×%.2f · %d m" % [pr, int(d2)]

func crowd() -> float:
	for i in CROWD.size() - 1:
		if Game.tod <= CROWD[i + 1][0]:
			return lerpf(CROWD[i][1], CROWD[i + 1][1], (Game.tod - CROWD[i][0]) / (CROWD[i + 1][0] - CROWD[i][0]))
	return CROWD[0][1]

func _place_stands(f: Vector3) -> void:   # 가까운 휴게소 셋
	var c: Array = []
	for g in range(maxi(0, _gate - 1), mini(Game.GATE_N - 1, _gate + 1) + 1):
		for i in Game.STANDS.size():
			var d: Dictionary = Game.STANDS[i]
			var x: float = Game.gate_x(g) + d["dx"]
			if x < Game.X1 - 20.0:
				c.append([absf(x - f.x), g, i, x, d["side"]])
	c.sort_custom(func(a, b): return a[0] < b[0])
	for k in mini(3, c.size()):
		var s: Dictionary = stands[k]
		s["gate"] = c[k][1]
		s["i"] = c[k][2]
		s["node"].position = Vector3(c[k][3], 0.0, c[k][4] * (FZ + 25.0))
		s["node"].rotation.y = 0.0 if c[k][4] > 0 else PI
