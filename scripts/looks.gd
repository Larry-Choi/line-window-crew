extends RefCounted
## 모양 만들기 도우미: 재질, 모따기 상자, 봉, 모델 배치, 야자수, 곤돌라, 로봇, 도구.

const INK := Color(0.055, 0.075, 0.09)
const HIVIS := Color(0.90, 0.22, 0.04)
const STEEL := Color(0.52, 0.54, 0.56)
const YELLOW := Color(0.95, 0.62, 0.06)

var _mats := {}
var _boxes := {}

func pbr(c: Color, rough := 0.6, metal := 0.0, emit := 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%.2f" % [c.to_html(), rough, metal, emit]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	_mats[key] = m
	return m

# ── 모따기한 상자: 모서리가 빛을 받아 장난감 같은 느낌이 준다 ──
func bevel_mesh(size: Vector3, b: float) -> ArrayMesh:
	b = min(b, min(size.x, min(size.y, size.z)) * 0.45)
	var key := "%s|%.3f" % [size.snapped(Vector3.ONE * 0.001), b]
	if _boxes.has(key):
		return _boxes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := size * 0.5
	var at := func(s: Vector3, ax: int) -> Vector3:
		var p := Vector3(s.x * (h.x - b), s.y * (h.y - b), s.z * (h.z - b))
		p[ax] = s[ax] * h[ax]
		return p
	for ax in 3:
		var u := (ax + 1) % 3
		var v := (ax + 2) % 3
		for s in [-1.0, 1.0]:
			var q: Array = []
			for c in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
				var sg := Vector3.ZERO
				sg[ax] = s
				sg[u] = c[0]
				sg[v] = c[1]
				q.append(at.call(sg, ax))
			_quad(st, q)
		# ax 방향으로 뻗은 모서리 네 개
		for su in [-1.0, 1.0]:
			for sv in [-1.0, 1.0]:
				var a := Vector3.ZERO
				a[ax] = -1.0
				a[u] = su
				a[v] = sv
				var c2 := a
				c2[ax] = 1.0
				_quad(st, [at.call(a, u), at.call(c2, u), at.call(c2, v), at.call(a, v)])
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var s3 := Vector3(sx, sy, sz)
				_tri(st, at.call(s3, 0), at.call(s3, 1), at.call(s3, 2))
	var m := st.commit()
	_boxes[key] = m
	return m

func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	var flip := n.dot((a + b + c) / 3.0) > 0.0
	if not flip:
		n = -n
	for p in ([a, c, b] if flip else [a, b, c]):
		st.set_normal(n)
		st.set_uv(Vector2(p.x + p.z, p.y))
		st.add_vertex(p)

func _quad(st: SurfaceTool, q: Array) -> void:
	_tri(st, q[0], q[1], q[2])
	_tri(st, q[0], q[2], q[3])

func box(parent: Node, size: Vector3, pos: Vector3, m: Material, bevel := 0.02) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = bevel_mesh(size, bevel)
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi

func cyl(parent: Node, r: float, h: float, pos: Vector3, m: Material, axis := Vector3.UP, r2 := -1.0, seg := 20) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = r
	cm.top_radius = r if r2 < 0.0 else r2
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.transform = Transform3D(_basis_y(axis), pos)
	parent.add_child(mi)
	return mi

func _basis_y(axis: Vector3) -> Basis:
	var y := axis.normalized()
	var x := y.cross(Vector3.FORWARD if abs(y.z) < 0.9 else Vector3.RIGHT).normalized()
	return Basis(x, y, x.cross(y))

func rod(parent: Node, a: Vector3, b: Vector3, r: float, m: Material) -> MeshInstance3D:
	return cyl(parent, r, a.distance_to(b), (a + b) * 0.5, m, b - a, -1.0, 10)

func ball(parent: Node, r: float, pos: Vector3, m: Material, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 28
	sm.rings = 14
	mi.mesh = sm
	mi.material_override = m
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi

func model(path: String, parent: Node, pos: Vector3, scl: float, yaw_deg := 0.0) -> Node3D:
	var n: Node3D = load("res://assets/models/" + path).instantiate()
	n.position = pos
	n.scale = Vector3.ONE * scl
	n.rotation_degrees.y = yaw_deg
	parent.add_child(n)
	return n

# 움직이지 않는 조각들을 재질별로 한 메시로 합친다. 그리기 횟수가 조각 수가 아니라 재질 수만큼만 든다
# 순서표가 있는 메시와 없는 메시를 섞어 합치면 없는 쪽이 사라진다. 합치기 전에 모두 순서표를 붙인다
var _idx := {}
func _indexed(m: Mesh) -> Mesh:
	if not (m is ArrayMesh) or (m as ArrayMesh).surface_get_array_index_len(0) > 0:
		return m
	if not _idx.has(m):
		var st := SurfaceTool.new()
		st.create_from(m, 0)
		st.index()
		_idx[m] = st.commit()
	return _idx[m]

func bake(root: Node3D, keep: Array = []) -> void:
	var groups := {}
	var gone: Array = []
	var walk := func(self_: Callable, n: Node, t: Transform3D) -> void:
		for c in n.get_children():
			if c in keep or not (c is Node3D) or not c.visible:
				continue
			var t2: Transform3D = t * c.transform
			if c is MeshInstance3D and c.material_override != null and c.mesh.get_surface_count() == 1:
				var key := "%d|%d|%d" % [c.material_override.get_instance_id(), c.layers, c.cast_shadow]
				if not groups.has(key):
					groups[key] = [c, SurfaceTool.new()]
					groups[key][1].begin(Mesh.PRIMITIVE_TRIANGLES)
				(groups[key][1] as SurfaceTool).append_from(_indexed(c.mesh), 0, t2)
				gone.append(c)
			self_.call(self_, c, t2)
	walk.call(walk, root, Transform3D.IDENTITY)
	for k in groups:
		var src: MeshInstance3D = groups[k][0]
		var mi := MeshInstance3D.new()
		mi.mesh = (groups[k][1] as SurfaceTool).commit()
		mi.material_override = src.material_override
		mi.layers = src.layers
		mi.cast_shadow = src.cast_shadow
		root.add_child(mi)
	for g in gone:
		if g.get_child_count() == 0:
			g.free()
		else:
			g.mesh = null

func set_layer(n: Node, bits: int) -> void:
	if n is VisualInstance3D and not (n is Label3D and n.fixed_size):   # 안내 이름표는 제 층(8)을 지킨다
		n.layers = bits
	for c in n.get_children():
		set_layer(c, bits)

# ── 야자수 ──
func palm(parent: Node, pos: Vector3, h: float, seed_v: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rng.randf() * TAU
	parent.add_child(root)
	var bark := pbr(Color(0.36, 0.25, 0.16), 0.95)
	var bend := rng.randf_range(0.05, 0.16) * h
	var last := Vector3.ZERO
	var n := 9
	var tb := SurfaceTool.new()   # 줄기 마디를 한 메시로 합쳐 그리기 호출을 줄인다
	for i in range(1, n + 1):
		var t := float(i) / n
		var p := Vector3(bend * t * t, h * t, 0.0)
		var r := lerpf(0.27, 0.15, t) * (h / 9.0)
		var cm := CylinderMesh.new()
		cm.bottom_radius = r
		cm.top_radius = r * 1.16
		cm.height = last.distance_to(p) + 0.05
		cm.radial_segments = 9
		cm.rings = 1
		tb.append_from(cm, 0, Transform3D(_basis_y(p - last), (last + p) * 0.5))
		last = p
	var trunk := MeshInstance3D.new()
	trunk.mesh = tb.commit()
	trunk.material_override = bark
	root.add_child(trunk)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fronds := 15
	for k in fronds:
		var a := TAU * k / fronds + rng.randf() * 0.3
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-sin(a), 0.0, cos(a))
		var ln := h * rng.randf_range(0.36, 0.46)
		var lift := rng.randf_range(0.05, 0.62)
		var segs := 9
		var pts: Array = []
		for j in segs + 1:
			var u := float(j) / segs
			pts.append(last + out * ln * u * (1.0 - 0.22 * u) + Vector3.UP * (ln * (lift * u - (0.55 + lift * 0.6) * u * u)))
		for j in segs:
			for sgn in [-1.0, 1.0]:
				var u0 := float(j) / segs
				var w: float = ln * 0.25 * sin(PI * clampf(u0 * 0.86 + 0.13, 0.0, 1.0))
				var p0: Vector3 = pts[j]
				var p1: Vector3 = pts[j + 1]
				var mid := p0.lerp(p1, 0.42)
				var tip: Vector3 = p0 + side * sgn * w + (p1 - p0) * 1.0 + Vector3.DOWN * w * 0.42
				for tri in [[p0, mid, tip], [mid, p1, tip + (p1 - p0) * 0.35]]:
					var nn: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
					if nn.y < 0.0:
						nn = -nn
					nn = (nn + Vector3.UP * 0.6 + out * 0.3).normalized()
					for q in tri:
						st.set_normal(nn)
						st.add_vertex(q)
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(0.21, 0.36, 0.10).lerp(Color(0.33, 0.40, 0.13), rng.randf())
	lm.roughness = 0.75
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	lm.backlight_enabled = true
	lm.backlight = Color(0.20, 0.30, 0.05)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = lm
	root.add_child(mi)
	for i in 5:
		ball(root, 0.14 * h / 9.0, last + Vector3(cos(i * 1.3), -1.6, sin(i * 1.3)) * 0.2 * h / 9.0, pbr(Color(0.42, 0.20, 0.06), 0.6))
	return root

# ── 곤돌라 ──
func gondola(root: Node3D) -> Array:
	var al := pbr(Color(0.72, 0.74, 0.76), 0.34, 0.85)
	var dk := pbr(INK, 0.45, 0.5)
	var hv := pbr(HIVIS, 0.42)
	var ye := pbr(YELLOW, 0.42)
	var rub := pbr(Color(0.03, 0.03, 0.03), 0.85)
	var L := 3.6
	var W := 1.2
	box(root, Vector3(L, 0.07, W), Vector3(0, 0, 0), dk, 0.01)
	for i in 17:
		box(root, Vector3(0.05, 0.025, W - 0.12), Vector3(-L * 0.5 + 0.2 + i * 0.2, 0.045, 0), al, 0.004)
	for z in [-W * 0.5, W * 0.5]:
		rod(root, Vector3(-L * 0.5, 1.08, z), Vector3(L * 0.5, 1.08, z), 0.03, hv)
		rod(root, Vector3(-L * 0.5, 0.60, z), Vector3(L * 0.5, 0.60, z), 0.02, al)
		box(root, Vector3(L, 0.16, 0.025), Vector3(0, 0.11, z), hv, 0.006)
		for i in 7:
			var x := -L * 0.5 + i * L / 6.0
			rod(root, Vector3(x, 0.0, z), Vector3(x, 1.08, z), 0.02, al)
		for i in 9:   # 위험 표시 사선
			var s := box(root, Vector3(0.09, 0.158, 0.028), Vector3(-L * 0.5 + 0.22 + i * 0.395, 0.11, z), dk, 0.002)
			s.rotation.z = -0.5
			s.scale.y = 0.9
	for sx in [-1.0, 1.0]:
		var x: float = sx * L * 0.5
		for y in [0.60, 1.08]:
			rod(root, Vector3(x, y, -W * 0.5), Vector3(x, y, W * 0.5), 0.025, hv if y > 1.0 else al)
		# 윈치: 드럼, 모터, 제어함
		var wx: float = sx * (L * 0.5 - 0.17)
		box(root, Vector3(0.26, 0.40, 0.36), Vector3(wx, 0.27, -0.33), ye, 0.03)
		cyl(root, 0.15, 0.22, Vector3(wx, 0.60, -0.33), dk, Vector3.RIGHT)
		cyl(root, 0.165, 0.03, Vector3(wx - 0.11, 0.60, -0.33), al, Vector3.RIGHT)
		cyl(root, 0.165, 0.03, Vector3(wx + 0.11, 0.60, -0.33), al, Vector3.RIGHT)
		rod(root, Vector3(wx, 0.7, -0.33), Vector3(wx, 2.15, -0.33), 0.03, al)
		rod(root, Vector3(wx, 1.08, -W * 0.5), Vector3(wx, 1.95, -0.33), 0.02, al)
		cyl(root, 0.08, 0.06, Vector3(wx, 2.15, -0.33), dk, Vector3.RIGHT)
		# 벽에 닿는 고무 바퀴
		rod(root, Vector3(sx * 1.45, 0.05, -W * 0.5), Vector3(sx * 1.45, 0.05, -W * 0.5 - 0.24), 0.025, al)
		cyl(root, 0.11, 0.09, Vector3(sx * 1.45, 0.05, -W * 0.5 - 0.27), rub, Vector3.RIGHT)
		# 경광등
		cyl(root, 0.045, 0.07, Vector3(x, 1.15, W * 0.5), pbr(Color(1.0, 0.45, 0.05), 0.3, 0.0, 3.0))
	# 물통과 걸레
	cyl(root, 0.15, 0.30, Vector3(1.05, 0.22, 0.32), pbr(Color(0.10, 0.36, 0.62), 0.4), Vector3.UP, 0.18)
	cyl(root, 0.165, 0.01, Vector3(1.05, 0.34, 0.32), pbr(Color(0.75, 0.90, 0.95), 0.1))
	box(root, Vector3(0.34, 0.2, 0.24), Vector3(-1.05, 0.15, 0.34), pbr(Color(0.82, 0.83, 0.80), 0.7), 0.02)
	var cables: Array = []
	for sx in [-1.0, 1.0]:
		var c := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.018
		cm.bottom_radius = 0.018
		cm.height = 1.0
		cm.radial_segments = 8
		c.mesh = cm
		c.material_override = pbr(Color(0.20, 0.20, 0.21), 0.35, 0.9)
		c.position = Vector3(sx * (L * 0.5 - 0.17), 2.15, -0.33)
		root.add_child(c)
		cables.append(c)
	return cables

# ── 전선의 로봇 일곱 종류 ──
func bot(kind: int) -> Node3D:
	var g := Node3D.new()
	var wt := pbr(Color(0.90, 0.91, 0.90), 0.35)
	var dk := pbr(INK, 0.4, 0.4)
	var hv := pbr(HIVIS, 0.4)
	var al := pbr(STEEL, 0.3, 0.9)
	var cy := pbr(Color(0.10, 0.75, 0.95), 0.3, 0.0, 3.5)
	var br := pbr(Color(0.08, 0.32, 0.50), 0.95)
	match kind:
		0, 1:
			var s := 0.9 + kind * 0.6
			cyl(g, 0.62 * s, 0.24 * s, Vector3(0, 0, 0.2 * s), wt if kind == 0 else hv, Vector3.BACK)
			cyl(g, 0.66 * s, 0.10 * s, Vector3(0, 0, 0.12 * s), dk, Vector3.BACK)
			cyl(g, 0.22 * s, 0.10 * s, Vector3(0, 0, 0.36 * s), dk, Vector3.BACK)
			cyl(g, 0.12 * s, 0.05 * s, Vector3(0, 0, 0.42 * s), cy, Vector3.BACK)
			for a in 3:
				var an := a * TAU / 3.0
				rod(g, Vector3(cos(an), sin(an), 0.1) * 0.55 * s, Vector3(cos(an), sin(an), 0.02) * 0.95 * s, 0.03, br)
		2:
			box(g, Vector3(1.5, 1.0, 0.5), Vector3(0, 0, 0.55), wt, 0.10)
			box(g, Vector3(1.1, 0.34, 0.12), Vector3(0, 0.18, 0.82), dk, 0.04)
			for x in [-0.28, 0.28]:
				ball(g, 0.09, Vector3(x, 0.18, 0.88), cy)
			cyl(g, 0.20, 1.9, Vector3(0, -0.72, 0.24), br, Vector3.RIGHT)
			for sx in [-1.0, 1.0]:
				for y in [-0.42, 0.0, 0.42]:
					rod(g, Vector3(sx * 0.7, y, 0.55), Vector3(sx * 1.15, y * 1.5, 0.45), 0.05, al)
					rod(g, Vector3(sx * 1.15, y * 1.5, 0.45), Vector3(sx * 1.15, y * 1.5, 0.08), 0.05, hv)
					cyl(g, 0.15, 0.06, Vector3(sx * 1.15, y * 1.5, 0.05), dk, Vector3.BACK)
		3:
			ball(g, 0.42, Vector3(0, 0, 1.6), wt, Vector3(1.2, 0.7, 1.0))
			ball(g, 0.16, Vector3(0, -0.12, 1.22), cy)
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var e := Vector3(sx * 1.0, 0.12, 1.6 + sz * 0.8)
					rod(g, Vector3(0, 0.05, 1.6), e, 0.045, dk)
					cyl(g, 0.07, 0.16, e, hv)
					var disc := StandardMaterial3D.new()
					disc.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					disc.albedo_color = Color(0.8, 0.85, 0.9, 0.28)
					cyl(g, 0.52, 0.012, e + Vector3.UP * 0.1, disc)
			rod(g, Vector3(0, -0.15, 1.2), Vector3(0, -0.15, 0.3), 0.04, al)
		4:
			box(g, Vector3(0.7, 46.0, 0.35), Vector3(0, 0, 0.35), al, 0.05)
			cyl(g, 0.28, 45.0, Vector3(0.75, 0, 0.3), br)
			for y in [-20.0, 0.0, 20.0]:
				box(g, Vector3(1.8, 2.2, 1.0), Vector3(0, y, 0.8), hv, 0.12)
		5:
			ball(g, 4.6, Vector3(0, 0, 17.0), wt, Vector3(2.7, 1.0, 1.0))
			ball(g, 4.66, Vector3(0, 0, 17.0), hv, Vector3(2.66, 0.22, 1.0))
			box(g, Vector3(5.0, 1.5, 1.8), Vector3(0, -5.2, 17.0), dk, 0.3)
			for sy in [-1.0, 1.0]:
				box(g, Vector3(3.0, 3.2, 0.2), Vector3(-10.8, sy * 2.6, 17.0), hv, 0.08)
			for i in 5:
				rod(g, Vector3(-2.0 + i, -5.6, 16.2), Vector3(-2.0 + i, -8.0, 1.0), 0.03, pbr(Color(0.7, 0.9, 1.0), 0.1))
		_:
			box(g, Vector3(9.0, 6.0, 1.6), Vector3(0, 0, 1.2), wt, 0.25)
			box(g, Vector3(8.2, 0.5, 0.2), Vector3(0, 1.6, 2.05), cy, 0.05)
			box(g, Vector3(9.2, 0.6, 1.7), Vector3(0, -2.6, 1.2), hv, 0.1)
			for x in [-3.0, 0.0, 3.0]:
				cyl(g, 0.7, 1.0, Vector3(x, -0.4, 2.3), al, Vector3.BACK)
	return g

# ── 손 도구의 머리 부분. +Z가 벽 바깥쪽, 원점이 유리에 닿는 자리 ──
func tool_head(kind: int, r: float) -> Node3D:
	var g := Node3D.new()
	var al := pbr(STEEL, 0.3, 0.9)
	var rub := pbr(Color(0.03, 0.03, 0.03), 0.8)
	var hv := pbr(HIVIS, 0.45)
	var cloth := pbr(Color(0.16, 0.45, 0.78), 1.0)
	match kind:
		0:
			box(g, Vector3(r * 1.5, r * 0.9, 0.07), Vector3(0, 0, 0.05), cloth, 0.03)
			box(g, Vector3(r * 1.1, r * 0.4, 0.05), Vector3(0, 0, 0.10), hv, 0.02)
		1, 2:
			box(g, Vector3(r * 1.9, 0.035, 0.06), Vector3(0, 0, 0.03), rub, 0.008)
			box(g, Vector3(r * 1.94, 0.06, 0.06), Vector3(0, -0.02, 0.09), al, 0.012)
			box(g, Vector3(0.10, 0.16, 0.08), Vector3(0, -0.06, 0.12), hv, 0.02)
			if kind == 2:
				box(g, Vector3(r * 1.8, 0.14, 0.06), Vector3(0, -0.14, 0.05), cloth, 0.03)
		3:
			rod(g, Vector3(0, 0, 0.9), Vector3(0, 0, 0.6), 0.03, al)
			var cone := StandardMaterial3D.new()
			cone.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			cone.albedo_color = Color(0.85, 0.95, 1.0, 0.20)
			cone.cull_mode = BaseMaterial3D.CULL_DISABLED
			cone.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			cyl(g, 0.04, 0.6, Vector3(0, 0, 0.32), cone, Vector3.FORWARD, r * 0.9).name = "Spray"
		_:
			var n := 2 if kind == 4 else 4
			for i in n:
				var x := (i - (n - 1) * 0.5) * (r * 1.9 / n)
				var c := cyl(g, r / n * 0.92, 0.16, Vector3(x, 0, 0.09), cloth, Vector3.BACK)
				c.name = "Spin%d" % i
				for a in 4:
					box(c, Vector3(r / n * 1.7, 0.03, 0.05), Vector3(0, 0.09, 0), pbr(Color(0.85, 0.9, 0.92), 0.9), 0.01).rotation.y = a * PI / 4.0
			box(g, Vector3(r * 1.9, 0.12, 0.10), Vector3(0, 0, 0.26), hv, 0.03)
	return g

# ── 전동 카트. 앞은 -Z ──
func cart(root: Node3D) -> Dictionary:
	var al := pbr(STEEL, 0.32, 0.85)
	var dk := pbr(INK, 0.45, 0.4)
	var hv := pbr(HIVIS, 0.36)
	var wt := pbr(Color(0.88, 0.89, 0.88), 0.38)
	var rub := pbr(Color(0.03, 0.03, 0.03), 0.85)
	var seat := pbr(Color(0.10, 0.12, 0.14), 0.75)
	box(root, Vector3(1.16, 0.16, 2.9), Vector3(0, 0.42, 0), dk, 0.03)
	box(root, Vector3(1.10, 0.03, 1.2), Vector3(0, 0.515, -0.25), pbr(Color(0.16, 0.17, 0.18), 0.9), 0.005)
	# 앞코와 범퍼
	box(root, Vector3(1.22, 0.40, 0.62), Vector3(0, 0.68, -1.16), hv, 0.14)
	box(root, Vector3(1.06, 0.10, 0.50), Vector3(0, 0.90, -1.14), wt, 0.05)
	box(root, Vector3(1.40, 0.13, 0.12), Vector3(0, 0.42, -1.52), al, 0.04)
	for sx in [-1.0, 1.0]:
		cyl(root, 0.105, 0.06, Vector3(sx * 0.42, 0.70, -1.46), dk, Vector3.BACK)
		cyl(root, 0.082, 0.07, Vector3(sx * 0.42, 0.70, -1.475), pbr(Color(1.0, 0.90, 0.70), 0.2, 0.0, 3.0), Vector3.BACK)
		box(root, Vector3(0.16, 0.07, 0.03), Vector3(sx * 0.46, 0.62, 1.47), pbr(Color(0.9, 0.06, 0.03), 0.3, 0.0, 2.2), 0.01)
	# 계기판과 운전대
	box(root, Vector3(1.14, 0.30, 0.16), Vector3(0, 0.98, -0.86), dk, 0.05)
	var scr := box(root, Vector3(0.30, 0.15, 0.02), Vector3(0.32, 1.09, -0.775), pbr(Color(0.02, 0.13, 0.18), 0.3, 0.0, 1.0), 0.008)
	scr.rotation.x = -0.35
	for i in 3:
		cyl(root, 0.018, 0.02, Vector3(-0.42 + i * 0.07, 1.06, -0.775), pbr([HIVIS, YELLOW, Color(0.2, 0.8, 0.4)][i], 0.3, 0.0, 1.2), Vector3.BACK)
	var column := Node3D.new()
	column.position = Vector3(0, 1.10, -0.60)
	column.rotation.x = 0.95
	root.add_child(column)
	rod(column, Vector3(0, 0, 0), Vector3(0, -0.28, 0), 0.028, al)
	var wheel := Node3D.new()
	column.add_child(wheel)
	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.165
	tm.outer_radius = 0.198
	tm.rings = 40
	tm.ring_segments = 12
	rim.mesh = tm
	rim.material_override = seat
	wheel.add_child(rim)
	cyl(wheel, 0.045, 0.035, Vector3.ZERO, hv)
	for a in 3:
		var an := a * TAU / 3.0 + PI * 0.5
		rod(wheel, Vector3.ZERO, Vector3(cos(an), 0, sin(an)) * 0.17, 0.013, al)
	# 좌석
	box(root, Vector3(0.62, 0.16, 0.54), Vector3(0, 0.66, 0.22), seat, 0.06)
	box(root, Vector3(0.62, 0.62, 0.14), Vector3(0, 0.98, 0.55), seat, 0.06).rotation.x = 0.14
	# 지붕틀
	for sx in [-1.0, 1.0]:
		rod(root, Vector3(sx * 0.56, 0.95, -0.92), Vector3(sx * 0.56, 2.02, -0.52), 0.024, al)
		rod(root, Vector3(sx * 0.56, 0.50, 0.68), Vector3(sx * 0.56, 2.02, 0.62), 0.024, al)
		rod(root, Vector3(sx * 0.56, 2.02, -0.52), Vector3(sx * 0.56, 2.02, 0.62), 0.024, al)
	box(root, Vector3(1.30, 0.05, 1.42), Vector3(0, 2.07, 0.05), wt, 0.02)
	box(root, Vector3(1.32, 0.07, 0.06), Vector3(0, 2.07, -0.67), hv, 0.02)
	cyl(root, 0.06, 0.09, Vector3(0, 2.15, 0.45), pbr(Color(1.0, 0.45, 0.05), 0.3, 0.0, 3.0))
	# 짐칸
	box(root, Vector3(1.24, 0.06, 0.86), Vector3(0, 0.56, 1.06), al, 0.01)
	for sx in [-1.0, 1.0]:
		box(root, Vector3(0.05, 0.26, 0.86), Vector3(sx * 0.60, 0.70, 1.06), hv, 0.015)
	box(root, Vector3(1.24, 0.26, 0.05), Vector3(0, 0.70, 1.47), hv, 0.015)
	var tank := Node3D.new()
	root.add_child(tank)
	cyl(tank, 0.32, 1.08, Vector3(0, 0.95, 1.06), pbr(Color(0.10, 0.36, 0.62), 0.35), Vector3.RIGHT, -1.0, 28)
	for x in [-0.34, 0.34]:
		cyl(tank, 0.33, 0.05, Vector3(x, 0.95, 1.06), al, Vector3.RIGHT, -1.0, 28)
	cyl(tank, 0.08, 0.10, Vector3(0, 1.29, 1.06), dk)
	# 터보 배기관
	var turbo := Node3D.new()
	root.add_child(turbo)
	for sx in [-1.0, 1.0]:
		cyl(turbo, 0.085, 0.62, Vector3(sx * 0.44, 0.50, 1.44), al, Vector3.BACK)
		cyl(turbo, 0.060, 0.02, Vector3(sx * 0.44, 0.50, 1.76), pbr(Color(0.15, 0.65, 1.0), 0.3, 0.0, 4.0), Vector3.BACK)
	# 바퀴
	var wheels: Array = []
	for sz in [-1.0, 1.0]:
		for sx in [-1.0, 1.0]:
			var pv := Node3D.new()
			pv.position = Vector3(sx * 0.70, 0.31, sz * 0.98)
			root.add_child(pv)
			var spin := Node3D.new()
			pv.add_child(spin)
			cyl(spin, 0.31, 0.21, Vector3.ZERO, rub, Vector3.RIGHT, -1.0, 24)
			cyl(spin, 0.175, 0.225, Vector3.ZERO, al, Vector3.RIGHT, -1.0, 18)
			for a in 5:
				var an2 := a * TAU / 5.0
				box(spin, Vector3(0.235, 0.05, 0.05), Vector3(0, cos(an2), sin(an2)) * 0.10, dk, 0.01)
			box(root, Vector3(0.27, 0.07, 0.72), Vector3(sx * 0.70, 0.68, sz * 0.98), hv, 0.03)
			wheels.append({"pivot": pv, "spin": spin, "front": sz < 0.0})
	return {"wheel": wheel, "wheels": wheels, "tank": tank, "turbo": turbo}

func headlights(root: Node3D) -> Array:
	var out: Array = []
	for sx in [-0.42, 0.42]:
		var l := SpotLight3D.new()
		l.position = Vector3(sx, 0.72, -1.62)
		l.rotation_degrees.x = -4.0
		l.spot_range = 60.0
		l.spot_angle = 30.0
		l.spot_attenuation = 0.8
		l.light_color = Color(1.0, 0.93, 0.80)
		root.add_child(l)
		out.append(l)
	return out

# 카트 옆에서 벽을 문지르는 세로 롤러(원점이 벽 바닥, +Z가 벽 바깥)
func roller(root: Node3D) -> Node3D:
	var br := pbr(Color(0.08, 0.32, 0.50), 0.95)
	var al := pbr(STEEL, 0.3, 0.9)
	var spin := Node3D.new()
	spin.position = Vector3(0, 2.6, 0.34)
	root.add_child(spin)
	cyl(spin, 0.30, 4.8, Vector3.ZERO, br, Vector3.UP, -1.0, 18)
	for a in 6:
		var an := a * TAU / 6.0
		box(spin, Vector3(0.05, 4.8, 0.05), Vector3(cos(an), 0, sin(an)) * 0.30, pbr(Color(0.85, 0.9, 0.92), 0.9), 0.01)
	for y in [0.12, 5.08]:
		box(root, Vector3(0.5, 0.12, 0.6), Vector3(0, y, 0.42), pbr(HIVIS, 0.4), 0.03)
	rod(root, Vector3(0, 0.12, 0.72), Vector3(0, 5.08, 0.72), 0.05, al)
	return spin

# ── 1인칭 손: 고무장갑 낀 주먹. 잡은 봉이 로컬 Y축을 지난다 ──
func glove(side: float) -> Node3D:
	var g := Node3D.new()
	var ye := pbr(Color(0.78, 0.47, 0.04), 0.55)
	var ye2 := pbr(Color(0.66, 0.37, 0.03), 0.6)
	var navy := pbr(Color(0.02, 0.19, 0.31), 0.75)
	var fist := Node3D.new()
	g.add_child(fist)
	ball(fist, 0.044, Vector3(0, 0, 0.030), ye, Vector3(0.95, 1.12, 0.80))
	for i in 4:   # 손가락: 마디 둘
		var y := 0.036 - i * 0.0235
		var s: float = [0.96, 1.0, 0.98, 0.88][i]
		rod(fist, Vector3(side * 0.034, y, 0.022), Vector3(side * 0.030, y, -0.020 * s), 0.0115, ye)
		rod(fist, Vector3(side * 0.030, y, -0.020 * s), Vector3(-side * 0.018, y, -0.030 * s), 0.0112, ye if i % 2 == 0 else ye2)
		ball(fist, 0.0125, Vector3(side * 0.030, y, -0.020 * s), ye)
		ball(fist, 0.0112, Vector3(-side * 0.018, y, -0.030 * s), ye)
	rod(fist, Vector3(-side * 0.026, 0.020, 0.028), Vector3(-side * 0.030, 0.052, -0.004), 0.0135, ye)
	ball(fist, 0.0135, Vector3(-side * 0.030, 0.052, -0.004), ye)
	# 팔: 로컬 -Y가 어깨 쪽
	var arm := Node3D.new()
	arm.name = "Arm"
	g.add_child(arm)
	cyl(arm, 0.043, 0.13, Vector3(0, -0.075, 0), ye, Vector3.UP, 0.034, 22)
	cyl(arm, 0.049, 0.022, Vector3(0, -0.142, 0), ye2, Vector3.UP, -1.0, 22)
	cyl(arm, 0.066, 0.75, Vector3(0, -0.50, 0), navy, Vector3.UP, 0.042, 22)
	cyl(arm, 0.052, 0.014, Vector3(0, -0.215, 0), pbr(HIVIS, 0.5), Vector3.UP, -1.0, 22)
	return g

# ── 정산 캡슐 ──
func capsule() -> Node3D:
	var g := Node3D.new()
	var hv := pbr(HIVIS, 0.35)
	var wt := pbr(Color(0.90, 0.91, 0.90), 0.3)
	cyl(g, 0.20, 0.34, Vector3.ZERO, wt)
	ball(g, 0.20, Vector3(0, 0.17, 0), hv)
	ball(g, 0.20, Vector3(0, -0.17, 0), hv)
	cyl(g, 0.21, 0.05, Vector3.ZERO, pbr(Color(0.10, 0.75, 0.95), 0.3, 0.0, 3.0))
	return g

# ── 활공 날개: 머리 위에 펼쳐진다 ──
func glider() -> Node3D:
	var g := Node3D.new()
	var hv := pbr(HIVIS, 0.6)
	var wt := pbr(Color(0.90, 0.90, 0.88), 0.6)
	var al := pbr(STEEL, 0.3, 0.9)
	for sx in [-1.0, 1.0]:
		for i in 4:
			var w := box(g, Vector3(0.62, 0.03, 1.30 - i * 0.18), Vector3(sx * (0.31 + i * 0.60), 1.05 - i * i * 0.035, 0.04 * i), hv if i % 2 == 0 else wt, 0.012)
			w.rotation.z = -sx * 0.10 * i
		rod(g, Vector3(sx * 0.42, -0.24, -0.72), Vector3(sx * 0.75, 1.0, -0.30), 0.014, al)
	rod(g, Vector3(-0.46, -0.24, -0.72), Vector3(0.46, -0.24, -0.72), 0.016, al)
	return g

# ── 제트팩: 연료통 둘과 노즐, 불꽃(F0, F1) ──
func jetpack() -> Node3D:
	var g := Node3D.new()
	var hv := pbr(HIVIS, 0.35)
	var wt := pbr(Color(0.88, 0.89, 0.88), 0.35)
	var al := pbr(STEEL, 0.3, 0.9)
	var dk := pbr(INK, 0.5, 0.3)
	box(g, Vector3(0.30, 0.40, 0.10), Vector3(0, 0, 0.02), dk, 0.03)
	var hot := pbr(Color(1.0, 0.46, 0.10), 0.5, 0.0, 7.0)
	var core := pbr(Color(0.75, 0.90, 1.0), 0.5, 0.0, 8.0)
	for i in 2:
		var x := -0.13 + i * 0.26
		cyl(g, 0.095, 0.40, Vector3(x, 0.02, -0.08), wt, Vector3.UP, -1.0, 20)
		ball(g, 0.095, Vector3(x, 0.22, -0.08), hv)
		cyl(g, 0.099, 0.05, Vector3(x, 0.08, -0.08), hv, Vector3.UP, -1.0, 20)
		cyl(g, 0.085, 0.12, Vector3(x, -0.25, -0.08), al, Vector3.UP, 0.05, 18)
		var f := Node3D.new()
		f.name = "F%d" % i
		f.position = Vector3(x, -0.31, -0.08)
		g.add_child(f)
		for q in [[0.070, 0.62, hot], [0.038, 0.34, core]]:
			var c := cyl(f, 0.004, q[1], Vector3(0, -q[1] * 0.5, 0), q[2], Vector3.UP, q[0], 14)
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.visible = false
	return g

# ── 고양이: 자세별 몸(assets/models/cat, tools/models/cat.py로 만든다)에 머리·꼬리·다리를 붙인다. 앞은 -Z ──
const CAT := preload("res://shaders/cat.gdshader")
const COATS := [   # [바탕, 줄, 얼룩, 흰 정도, 줄 정도, 얼룩 정도, 눈]
	[Color(0.88, 0.50, 0.19), Color(0.66, 0.29, 0.07), Color(0.1, 0.1, 0.1), 0.9, 1.0, 0.0, Color(0.45, 0.62, 0.12)],
	[Color(0.075, 0.075, 0.085), Color(0.05, 0.05, 0.06), Color(0.1, 0.1, 0.1), 1.0, 0.0, 0.0, Color(0.78, 0.66, 0.10)],
	[Color(0.94, 0.91, 0.86), Color(0.94, 0.91, 0.86), Color(0.10, 0.08, 0.07), 0.6, 0.0, 1.0, Color(0.38, 0.62, 0.22)],
	[Color(0.050, 0.050, 0.060), Color(0.04, 0.04, 0.05), Color(0.1, 0.1, 0.1), 0.0, 0.0, 0.0, Color(0.92, 0.72, 0.10)],
	[Color(0.95, 0.94, 0.91), Color(0.95, 0.94, 0.91), Color(0.9, 0.9, 0.9), 1.0, 0.0, 0.0, Color(0.20, 0.52, 0.86)],
	[Color(0.47, 0.43, 0.38), Color(0.14, 0.12, 0.11), Color(0.1, 0.1, 0.1), 0.75, 1.0, 0.0, Color(0.52, 0.66, 0.16)],
	[Color(0.86, 0.77, 0.64), Color(0.80, 0.70, 0.56), Color(0.20, 0.13, 0.10), 0.0, 0.3, 0.0, Color(0.16, 0.50, 0.90)],
	[Color(0.36, 0.39, 0.44), Color(0.30, 0.33, 0.38), Color(0.1, 0.1, 0.1), 0.0, 0.5, 0.0, Color(0.86, 0.60, 0.12)],
]
const CAT_NECK := {"sit": Vector3(0, 0.262, -0.078), "loaf": Vector3(0, 0.150, -0.140), "sleep": Vector3(0.082, 0.066, -0.100), "stand": Vector3(0, 0.247, -0.172)}
var _cat_mesh := {}

func _cat_part(n: String) -> Mesh:
	if not _cat_mesh.has(n):
		var s: Node = load("res://assets/models/cat/%s.glb" % n).instantiate()
		_cat_mesh[n] = (s.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		s.free()
	return _cat_mesh[n]

func cat(coat: int, pose: String) -> Node3D:
	var g := Node3D.new()
	g.scale = Vector3.ONE * 1.35
	var q: Array = COATS[coat % COATS.size()]
	var m := ShaderMaterial.new()
	m.shader = CAT
	m.set_shader_parameter("base", q[0])
	m.set_shader_parameter("stripe", q[1])
	m.set_shader_parameter("patch_c", q[2])
	m.set_shader_parameter("k_white", q[3])
	m.set_shader_parameter("k_stripe", q[4])
	m.set_shader_parameter("k_patch", q[5])
	var add := func(p: Node3D, n: String, at: Vector3, mt: Material) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = _cat_part(n)
		mi.material_override = mt
		mi.position = at
		p.add_child(mi)
		return mi
	var body: MeshInstance3D = add.call(g, pose, Vector3.ZERO, m)
	body.name = "Body"
	if coat == 6:   # 샴: 얼굴·다리·꼬리만 짙다
		m = m.duplicate()
		m.set_shader_parameter("base", Color(0.24, 0.16, 0.12))
		m.set_shader_parameter("stripe", Color(0.18, 0.12, 0.09))
	var hd := Node3D.new()
	hd.name = "Head"
	hd.position = CAT_NECK[pose]
	g.add_child(hd)
	add.call(hd, "head", Vector3.ZERO, m)
	var shut: bool = pose == "sleep"
	var ey := pbr(q[6], 0.08, 0.0, 0.25)
	var bk := pbr(Color(0.01, 0.01, 0.012), 0.05)
	for sx in [-1.0, 1.0]:
		var e := Node3D.new()
		e.name = "Eye%d" % (0 if sx < 0.0 else 1)
		e.position = Vector3(sx * 0.0315, 0.0655, -0.0905)
		e.rotation = Vector3(-0.10, -sx * 0.30, 0.0)
		hd.add_child(e)
		ball(e, 0.0165, Vector3.ZERO, ey, Vector3(1.0, 1.0, 0.62))
		ball(e, 0.0105, Vector3(0, 0, -0.0062), bk, Vector3(0.66, 1.12, 0.55))
		ball(e, 0.0026, Vector3(0.004, 0.0055, -0.0122), pbr(Color.WHITE, 0.2, 0.0, 1.5))
		if shut:
			e.scale = Vector3(1.05, 0.10, 0.9)
		for i in 3:   # 수염
			var w := rod(hd, Vector3(sx * 0.026, 0.034 - i * 0.004, -0.106), Vector3(sx * 0.098, 0.046 - i * 0.017, -0.098 + i * 0.004), 0.0007, pbr(Color(0.93, 0.93, 0.92), 0.5))
			w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			w.set_meta("whisker", true)
		for q2 in e.get_children():
			q2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			q2.visibility_range_end = 45.0
	var keep: Array = []
	for c in hd.get_children():
		if not c.has_meta("whisker"):
			keep.append(c)
	bake(hd, keep)   # 수염은 한 메시로
	hd.get_child(hd.get_child_count() - 1).visibility_range_end = 30.0
	if shut:
		hd.rotation = Vector3(-0.10, 0.95, 0.30)
	if pose == "stand":
		for i in 4:
			var l: MeshInstance3D = add.call(g, "leg", Vector3(-0.036 if i % 2 == 0 else 0.036, 0.180, -0.110 if i < 2 else 0.128), m)
			l.name = "Leg%d" % i
		var t: MeshInstance3D = add.call(g, "tail", Vector3(0, 0.225, 0.165), m)
		t.name = "Tail"
	return g

# ── 분실물 상자 ──
func lost_box() -> Node3D:
	var g := Node3D.new()
	box(g, Vector3(0.62, 0.46, 0.50), Vector3.ZERO, pbr(Color(0.16, 0.42, 0.72), 0.45), 0.06)
	box(g, Vector3(0.66, 0.12, 0.54), Vector3(0, 0.22, 0), pbr(YELLOW, 0.4), 0.04)
	box(g, Vector3(0.12, 0.50, 0.54), Vector3.ZERO, pbr(YELLOW, 0.4), 0.02)
	return g

# ── 살수 포탑: 세 다리, 돌아가는 머리, 물통. 총구가 -Z를 본다 ──
func turret(root: Node3D) -> Dictionary:
	var hv := pbr(HIVIS, 0.4)
	var dk := pbr(INK, 0.45, 0.4)
	var al := pbr(STEEL, 0.3, 0.9)
	var wt := pbr(Color(0.90, 0.91, 0.90), 0.35)
	for a in 3:
		var an := a * TAU / 3.0 + 0.5
		rod(root, Vector3(cos(an) * 0.10, 0.72, sin(an) * 0.10), Vector3(cos(an) * 0.62, 0.03, sin(an) * 0.62), 0.035, al)
		cyl(root, 0.09, 0.04, Vector3(cos(an) * 0.62, 0.02, sin(an) * 0.62), dk)
	cyl(root, 0.15, 0.30, Vector3(0, 0.74, 0), dk)
	cyl(root, 0.20, 0.06, Vector3(0, 0.91, 0), hv)
	var yaw := Node3D.new()
	yaw.position.y = 0.95
	root.add_child(yaw)
	for sx in [-0.21, 0.21]:
		box(yaw, Vector3(0.06, 0.40, 0.22), Vector3(sx, 0.20, 0.0), hv, 0.02)
	cyl(yaw, 0.17, 0.52, Vector3(0, 0.22, 0.42), wt, Vector3.UP, -1.0, 22)
	ball(yaw, 0.17, Vector3(0, 0.48, 0.42), wt)
	cyl(yaw, 0.175, 0.05, Vector3(0, 0.22, 0.42), hv, Vector3.UP, -1.0, 22)
	var pitch := Node3D.new()
	pitch.position.y = 0.28
	yaw.add_child(pitch)
	cyl(pitch, 0.13, 0.40, Vector3(0, 0, 0.02), dk, Vector3.BACK, -1.0, 20)
	cyl(pitch, 0.065, 0.62, Vector3(0, 0, -0.45), al, Vector3.BACK, -1.0, 16)
	cyl(pitch, 0.095, 0.12, Vector3(0, 0, -0.76), hv, Vector3.BACK, -1.0, 18)
	var cyan := pbr(Color(0.10, 0.75, 0.95), 0.3, 0.0, 3.5)
	var amber := pbr(Color(1.0, 0.55, 0.08), 0.3, 0.0, 3.5)
	var lamp := ball(yaw, 0.07, Vector3(0, 0.50, 0.0), cyan)
	var nozzle := Node3D.new()
	nozzle.position = Vector3(0, 0, -0.84)
	pitch.add_child(nozzle)
	return {"yaw": yaw, "pitch": pitch, "nozzle": nozzle, "lamp": lamp, "cyan": cyan, "amber": amber}

# ── 작업 깃발: 유리에 붙은 흡착판에서 바깥으로 뻗은 깃대. 원점이 유리 ──
func flag() -> Node3D:
	var g := Node3D.new()
	var al := pbr(STEEL, 0.3, 0.9)
	var gr := pbr(Color(0.10, 0.62, 0.20), 0.6, 0.0, 0.5)
	cyl(g, 0.26, 0.10, Vector3(0, 0, 0.06), pbr(INK, 0.5), Vector3.BACK)
	rod(g, Vector3(0, 0, 0.08), Vector3(0, 2.6, 0.9), 0.04, al)
	ball(g, 0.09, Vector3(0, 2.66, 0.92), pbr(YELLOW, 0.3))
	for i in 4:
		var b := box(g, Vector3(0.42, 0.86 - i * 0.17, 0.035), Vector3(0.24 + i * 0.40, 2.08, 0.78 + 0.05 * (i % 2)), gr, 0.012)
		b.rotation.y = 0.22 if i % 2 else -0.22
	return g

# ── 물결: 유리를 타고 오르는 거품 마루. 원점이 물결 앞머리, 폭은 ±hw ──
func wave(hw: float) -> Node3D:
	var g := Node3D.new()
	var foam := pbr(Color(0.92, 0.97, 1.0), 0.8, 0.0, 0.25)
	var wat := StandardMaterial3D.new()
	wat.albedo_color = Color(0.30, 0.68, 0.86, 0.55)
	wat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wat.roughness = 0.05
	wat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var n := int(clampf(hw * 5.0, 9.0, 40.0))
	for i in n:   # 마루의 거품 덩이
		var u := (i + 0.5) / n * 2.0 - 1.0
		var r := rng.randf_range(0.24, 0.46) * (0.7 + 0.12 * minf(hw, 5.0))
		var b := ball(g, r, Vector3(u * hw, rng.randf_range(-0.25, 0.15) - 0.35 * u * u, 0.30 + rng.randf() * 0.35), foam, Vector3(1.25, 0.85, 1.0))
		b.name = "Foam%d" % i
	ball(g, 1.0, Vector3(0, -0.95, 0.10), wat, Vector3(hw * 1.04, 1.25, 0.42))   # 뒤따라오는 물 두께
	for i in n / 2:   # 물 위에 풀린 거품 줄
		var u2 := rng.randf_range(-0.95, 0.95)
		ball(g, rng.randf_range(0.08, 0.16), Vector3(u2 * hw, rng.randf_range(-1.9, -0.5), 0.34), foam, Vector3(1.8, 0.6, 0.5))
	return g

# ── 모자. 원점이 정수리, 머리 반지름 약 0.30 m에 맞춘 크기 ──
func torus(parent: Node, r_in: float, r_out: float, pos: Vector3, m: Material, axis := Vector3.UP, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r_in
	tm.outer_radius = r_out
	tm.rings = 32
	tm.ring_segments = 14
	mi.mesh = tm
	mi.material_override = m
	mi.transform = Transform3D(_basis_y(axis) * Basis.from_scale(scl), pos)
	parent.add_child(mi)
	return mi

func beer_mat() -> StandardMaterial3D:
	return pbr(Color(0.95, 0.52, 0.06), 0.12, 0.0, 0.55)

func hat(i: int) -> Node3D:
	var g := Node3D.new()
	match i:
		1:   # 안전모
			var y := pbr(Color(0.98, 0.72, 0.05), 0.28)
			ball(g, 0.36, Vector3(0, -0.04, 0), y, Vector3(1.0, 0.80, 1.08))
			cyl(g, 0.43, 0.035, Vector3(0, -0.08, 0.05), y, Vector3.UP, 0.40, 36)
			for x in [-0.11, 0.0, 0.11]:
				box(g, Vector3(0.05, 0.05, 0.56), Vector3(x, 0.225 - absf(x) * 0.18, 0.0), y, 0.02)
			box(g, Vector3(0.18, 0.10, 0.03), Vector3(0, 0.05, 0.385), pbr(HIVIS, 0.4), 0.01)
		2:   # 맥주 모자: 양옆 잔과 빨대
			var r := pbr(Color(0.78, 0.09, 0.06), 0.35)
			ball(g, 0.35, Vector3(0, -0.04, 0), r, Vector3(1.0, 0.72, 1.05))
			cyl(g, 0.41, 0.03, Vector3(0, -0.07, 0.04), r, Vector3.UP, 0.39, 36)
			for s in [-1.0, 1.0]:
				cyl(g, 0.105, 0.24, Vector3(0.43 * s, 0.10, 0.0), beer_mat(), Vector3.UP, 0.115, 20)
				cyl(g, 0.118, 0.05, Vector3(0.43 * s, 0.235, 0.0), pbr(Color(0.98, 0.97, 0.93), 0.7))
				torus(g, 0.045, 0.072, Vector3(0.43 * s, 0.10, 0.12), pbr(Color(0.85, 0.90, 0.92), 0.1), Vector3.RIGHT)
				rod(g, Vector3(0.43 * s, 0.28, 0.02), Vector3(0.30 * s, 0.30, 0.26), 0.014, pbr(Color(0.95, 0.95, 0.95), 0.4))
				rod(g, Vector3(0.30 * s, 0.30, 0.26), Vector3(0.10 * s, -0.24, 0.40), 0.014, pbr(Color(0.95, 0.95, 0.95), 0.4))
		3:   # 카우보이모자
			var b := pbr(Color(0.42, 0.24, 0.11), 0.85)
			cyl(g, 0.31, 0.30, Vector3(0, 0.08, 0), b, Vector3.UP, 0.25, 32)
			ball(g, 0.25, Vector3(0, 0.23, 0), b, Vector3(1.0, 0.36, 1.05))
			torus(g, 0.27, 0.335, Vector3(0, -0.03, 0), pbr(Color(0.12, 0.08, 0.05), 0.6), Vector3.UP, Vector3(1, 1.0, 1))
			ball(g, 0.60, Vector3(0, -0.075, 0), b, Vector3(1.0, 0.045, 0.86))
			for s in [-1.0, 1.0]:
				var w := ball(g, 0.30, Vector3(0.50 * s, 0.02, 0), b, Vector3(0.34, 0.10, 1.35))
				w.rotation.z = 0.75 * s
		4:   # 선인장
			var gr := pbr(Color(0.16, 0.42, 0.16), 0.7)
			cyl(g, 0.24, 0.14, Vector3(0, 0.02, 0), pbr(Color(0.70, 0.32, 0.16), 0.8), Vector3.UP, 0.29, 28)
			cyl(g, 0.105, 0.42, Vector3(0, 0.28, 0), gr, Vector3.UP, 0.10, 18)
			ball(g, 0.10, Vector3(0, 0.49, 0), gr)
			for s in [-1.0, 1.0]:
				rod(g, Vector3(0, 0.24 + 0.06 * s, 0), Vector3(0.20 * s, 0.26 + 0.06 * s, 0), 0.055, gr)
				rod(g, Vector3(0.20 * s, 0.25 + 0.06 * s, 0), Vector3(0.20 * s, 0.42 + 0.05 * s, 0), 0.055, gr)
				ball(g, 0.055, Vector3(0.20 * s, 0.42 + 0.05 * s, 0), gr)
			ball(g, 0.05, Vector3(0.03, 0.59, 0), pbr(Color(0.95, 0.25, 0.50), 0.5, 0.0, 0.3))
		5:   # 어항
			var gl := StandardMaterial3D.new()
			gl.albedo_color = Color(0.55, 0.85, 0.95, 0.20)
			gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			gl.roughness = 0.03
			gl.metallic_specular = 0.9
			ball(g, 0.55, Vector3(0, -0.20, 0), gl)
			torus(g, 0.30, 0.38, Vector3(0, -0.66, 0), pbr(STEEL, 0.25, 0.9))
			var f := pbr(Color(1.0, 0.42, 0.05), 0.4, 0.0, 0.4)
			ball(g, 0.07, Vector3(0.34, 0.06, 0.18), f, Vector3(1.5, 0.9, 0.55))
			ball(g, 0.05, Vector3(0.23, 0.06, 0.20), f, Vector3(0.6, 1.2, 0.3))
			ball(g, 0.055, Vector3(-0.34, -0.12, 0.20), f, Vector3(1.5, 0.9, 0.55))
			for q in [Vector3(-0.2, 0.18, 0.2), Vector3(-0.17, 0.25, 0.17), Vector3(0.1, 0.27, 0.12)]:
				ball(g, 0.022, q, pbr(Color(0.9, 0.97, 1.0), 0.1, 0.0, 0.5))
		6:   # 왕관
			var au := pbr(Color(1.0, 0.72, 0.16), 0.18, 0.95, 0.10)
			cyl(g, 0.305, 0.16, Vector3(0, 0.02, 0), au, Vector3.UP, 0.33, 40)
			for k in 8:
				var a := TAU * k / 8.0
				var o := Vector3(sin(a), 0, cos(a))
				var sp := cyl(g, 0.075, 0.20, o * 0.325 + Vector3(0, 0.18, 0), au, Vector3(0, 1, 0) + o * 0.12, 0.0, 10)
				sp.scale.z = 0.5
				ball(g, 0.034, o * 0.345 + Vector3(0, 0.29, 0), pbr([Color(0.9, 0.05, 0.12), Color(0.05, 0.55, 0.95), Color(0.1, 0.8, 0.35)][k % 3], 0.1, 0.0, 0.9))
			ball(g, 0.27, Vector3(0, 0.06, 0), pbr(Color(0.45, 0.04, 0.10), 0.9), Vector3(1.0, 0.62, 1.0))
	return g

# ── 휴대용 라디오. 앞(-Z)이 스피커 ──
func hand_radio() -> Node3D:
	var g := Node3D.new()
	var r := pbr(Color(0.80, 0.10, 0.06), 0.35)
	var dk := pbr(INK, 0.5)
	var al := pbr(STEEL, 0.25, 0.9)
	box(g, Vector3(0.24, 0.15, 0.07), Vector3.ZERO, r, 0.018)
	cyl(g, 0.052, 0.012, Vector3(0.055, -0.008, -0.037), dk, Vector3.BACK, -1.0, 20)
	torus(g, 0.045, 0.057, Vector3(0.055, -0.008, -0.042), al, Vector3.BACK)
	box(g, Vector3(0.095, 0.034, 0.008), Vector3(-0.055, 0.036, -0.037), pbr(Color(1.0, 0.78, 0.40), 0.4, 0.0, 1.4), 0.003)
	for x in [-0.082, -0.032]:
		cyl(g, 0.014, 0.014, Vector3(x, -0.022, -0.040), al, Vector3.BACK, -1.0, 14)
	for x in [-0.09, 0.09]:
		rod(g, Vector3(x, 0.07, 0), Vector3(x, 0.115, 0), 0.007, al)
	rod(g, Vector3(-0.09, 0.115, 0), Vector3(0.09, 0.115, 0), 0.009, dk)
	rod(g, Vector3(0.10, 0.07, 0.02), Vector3(0.17, 0.36, 0.03), 0.0035, al)
	bake(g)
	return g

# ── 케그: 스테인리스 맥주통 ──
func keg(parent: Node, pos: Vector3, s := 1.0) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	g.scale = Vector3.ONE * s
	parent.add_child(g)
	var al := pbr(Color(0.74, 0.75, 0.76), 0.22, 0.9)
	cyl(g, 0.19, 0.44, Vector3(0, 0.25, 0), al, Vector3.UP, 0.19, 26)
	for y in [0.03, 0.17, 0.33, 0.47]:
		torus(g, 0.165, 0.205, Vector3(0, y, 0), al if y in [0.17, 0.33] else pbr(HIVIS, 0.4))
	cyl(g, 0.05, 0.05, Vector3(0, 0.49, 0), pbr(INK, 0.4))
	return g
