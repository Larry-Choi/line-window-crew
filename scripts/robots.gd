extends Node3D
## 눈앞에서 유리를 닦는 것들: 로봇 작업조, 살수 포탑, 물결포, 작업 깃발.
## 방장이 움직임을 계산해 진짜 먼지를 지우고(획 전송), 참가자 화면은 받은 위치를 따라 그린다.
## 작업조는 깃발(없으면 사람) 둘레의 더러운 섹터를 골라 뱀처럼 훑는다. 감당 못 하는 용량은 본대(game.gd)가 먼 곳에서 닦는다.

const FZ := 100.0
const L_NOREFL := 2
const SCL := [1.5, 1.3, 1.35, 1.6, 1.0, 1.0, 1.6]
const NAMES := ["Mk1", "Mk2", "창닦이", "드론", "레일", "비행선", "코팅반"]
const RISE := [4.0, 14.0, 23.0, 34.0, 0.0, 46.0, 26.0]     # 사람보다 얼마나 위에서 일하는가
const AWAY := [5.1, 7.0, 8.0, 10.0, 26.0, 24.0, 30.0]      # 사람과 두는 최소 거리
const REFILL := 150.0         # 드론이 이만큼 닦으면 트럭으로 물을 받으러 간다
const T_FLY := 0.7            # 포탑 물줄기가 닿는 시간

var world: Node
var units: Array = []
var guns: Array = []          # 세워진 포탑
var waves: Array = []
var _hash_t := -1
var _t_want := 0.0
var _t_tag := 0.0
var _last := {}               # 사람마다 마지막으로 바깥에 있던 자리
var _flag: Node3D
var _flag_tag: Label3D
var _foam_mat: StandardMaterial3D
var _halo_mat: StandardMaterial3D
var _jet_mat: StandardMaterial3D
var _net_u := PackedFloat32Array()
var _net_g := PackedFloat32Array()

func _ready() -> void:
	_foam_mat = StandardMaterial3D.new()
	_foam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_foam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_foam_mat.vertex_color_use_as_albedo = true
	_foam_mat.albedo_texture = _bubble_tex()
	_foam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_halo_mat = StandardMaterial3D.new()
	_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_mat.albedo_texture = world._soft_tex()
	_jet_mat = StandardMaterial3D.new()
	_jet_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_jet_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_jet_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flag = world.lk.flag()
	_flag.visible = false
	add_child(_flag)
	_flag_tag = world.marker(_flag, "작업 깃발", Vector3(0, 3.6, 0.4))
	_flag_tag.modulate = Color(0.60, 1.0, 0.62)

func _bubble_tex() -> ImageTexture:   # 거품 한 줌: 크고 작은 방울이 뭉친 모양
	var g := RandomNumberGenerator.new()
	g.seed = 21
	var im := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	im.fill(Color(1, 1, 1, 0))
	for i in 46:
		var a := g.randf() * TAU
		var d := sqrt(g.randf()) * 34.0
		var c := Vector2(48 + cos(a) * d, 48 + sin(a) * d)
		var r := g.randf_range(3.0, 10.0) * (1.15 - d / 60.0)
		for y in range(maxi(0, int(c.y - r)), mini(96, int(c.y + r) + 1)):
			for x in range(maxi(0, int(c.x - r)), mini(96, int(c.x + r) + 1)):
				var q := Vector2(x, y).distance_to(c) / r
				if q < 1.0:
					var al := clampf(0.40 + 0.6 * smoothstep(0.55, 0.92, q), 0.0, 1.0) * (1.0 - smoothstep(0.92, 1.0, q))
					var o := im.get_pixel(x, y)
					im.set_pixel(x, y, Color(1, 1, 1, maxf(o.a, al)))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

# 유리에 붙어 천천히 흘러내리는 거품 자국
func _foam(w: float, n: int) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = n
	p.lifetime = 2.6
	p.local_coords = false
	p.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(w * 0.75, w * 0.75, 0.01)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 20.0
	pm.initial_velocity_min = 0.02
	pm.initial_velocity_max = 0.22
	pm.gravity = Vector3(0, -0.22, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.25
	var ramp := GradientTexture1D.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.08, 0.45, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.65), Color(1, 1, 1, 0)])
	ramp.gradient = g
	pm.color_ramp = ramp
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2.ONE * clampf(w * 0.8, 0.5, 2.4)
	q.material = _foam_mat
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.layers = L_NOREFL
	p.visibility_aabb = AABB(Vector3(-40, -40, -6), Vector3(80, 80, 12))
	add_child(p)
	return p

# ── 작업조 꾸리기 ──
func _want() -> Array:
	var out: Array = []
	for i in Game.ROBOTS.size():
		if Game.robots[i] > 0:
			for n in (Game.CREW[i][0] if i == 3 else mini(Game.robots[i], Game.CREW[i][0])):
				out.append(i)
	return out

func _make_unit(k: int) -> Dictionary:
	var node: Node3D = world.lk.bot(k)
	node.scale = Vector3.ONE * SCL[k] * (Vector3(1.0, 1.087, 1.0) if k == 4 else Vector3.ONE)
	add_child(node)
	var w: float = Game.CREW[k][2] if k < 4 else 5.0
	var foam := _foam(w, [40, 48, 60, 70, 90, 90, 90][k])
	var fm: ParticleProcessMaterial = foam.process_material
	if k == 4:
		fm.emission_box_extents = Vector3(0.6, 24.0, 0.01)
	elif k >= 5:
		fm.emission_box_extents = Vector3(1.4, 4.8, 0.01)
	var spray: GPUParticles3D = world.make_spray()
	add_child(spray)
	var sm: ParticleProcessMaterial = spray.process_material
	sm.emission_sphere_radius = w * 0.8
	if k == 4:
		sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		sm.emission_box_extents = Vector3(0.3, 24.0, 0.1)
	var halo := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * w * 4.6 if k != 4 else Vector2(9.0, 62.0)
	halo.mesh = q
	halo.material_override = _halo_mat
	halo.layers = L_NOREFL
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)
	var jet: MeshInstance3D = null
	if k == 3 or k == 5:   # 공중에서 뿌리는 물부채
		jet = MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.10 if k == 3 else 0.5
		cm.bottom_radius = w * 0.92
		cm.height = 1.0
		cm.cap_top = false
		cm.cap_bottom = false
		cm.radial_segments = 24
		jet.mesh = cm
		jet.material_override = _jet_mat
		jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		jet.layers = L_NOREFL
		add_child(jet)
	var tag: Label3D = world.marker(node, "", Vector3(0, (1.7 if k < 4 else 3.0) , 0.9))
	tag.modulate = Color(0.62, 0.93, 1.0)
	tag.pixel_size = 0.00044
	tag.visible = false
	return {"k": k, "node": node, "foam": foam, "spray": spray, "halo": halo, "jet": jet, "tag": tag, "w": w,
		"p": Vector3(0, 0.5, 0), "side": 1, "st": 3, "path": PackedVector2Array(), "pi": 0, "keys": [], "credit": 0.0, "since": 0.0,
		"dry": 0.0, "tank": 0.0, "hold": 0.0, "idle": 0.0, "rate": 0.0, "new": true, "wet": false, "spin": 0.0, "show": Vector3.ZERO, "sside": 0, "from": Vector3.ZERO, "ft": 0.0}

func _drop_unit(u: Dictionary) -> void:
	for n in ["node", "foam", "spray", "halo", "jet"]:
		if u[n]:
			u[n].queue_free()

func _sync_units(want: Array) -> void:
	var have: Array = []
	for u in units:
		have.append(u["k"])
	if have == want:
		return
	var old := units
	units = []
	for k in want:
		var f := -1
		for i in old.size():
			if old[i]["k"] == k:
				f = i
				break
		if f >= 0:
			units.append(old[f])
			old.remove_at(f)
		else:
			units.append(_make_unit(k))
	for u in old:
		_drop_unit(u)

func rebuild() -> void:
	for u in units:
		_drop_unit(u)
	units.clear()
	for w in waves:
		_end_wave(w)
	waves.clear()
	_last.clear()
	_hash_t = -1
	_net_u = PackedFloat32Array()
	_net_g = PackedFloat32Array()

# ── 일할 자리 ──
func _people() -> Array:   # 바깥에 있는(있었던) 사람들의 자리 [Vector3(x, 높이, 벽)]
	var out: Array = []
	var p = world.player
	if p.mode != 3:
		var f: Vector3 = p.feet()
		_last[1] = Vector3(f.x, f.y, p.side)
	out.append(_last.get(1, Vector3(20.0, 0.0, 1)))
	for q in Net.others():
		if q.mode != 3:
			var g: Vector3 = q.feet()
			out.append(Vector3(g.x, g.y, q.side))
	return out

func _taken(key: int, me: Dictionary) -> bool:
	for u in units:
		if u != me and u["keys"].has(key):
			return true
	return false

func _pick(u: Dictionary, at: Vector3, people: Array) -> bool:
	var k: int = u["k"]
	var sd: int = int(at.z)
	var yd: float = clampf(at.y + RISE[k] + (0.0 if at.y < 6.0 else -3.0), 4.0, 480.0)
	if not Game.flag.is_empty():
		yd = clampf(at.y + (k % 4) * 3.0, 4.0, 480.0)
	var cx := int(floor(clampf(at.x, Game.X0, Game.X1 - 1.0) / 10.0))
	var ry := clampi(int(yd / 10.0), 0, 49)
	for ring in [[7, 2], [16, 4], [45, 9], [110, 49]]:
		var best := -1
		var bs := 1.0e9
		var bc := 0
		var br := 0
		var rows: Array = [0] if k == 4 else range(maxi(0, ry - ring[1]), mini(49, ry + ring[1]) + 1)
		for c in range(maxi(-Game.WCOLS / 2, cx - ring[0]), mini(Game.WCOLS / 2 - 1, cx + ring[0]) + 1):
			var col: int = c + Game.WCOLS / 2 if sd > 0 else Game.COLS - 1 - c - Game.WCOLS / 2
			if Game.in_front(col):
				continue
			for r in rows:
				if k == 5 and (r < 1 or r > 46):
					continue
				var key: int = col * 50 + r
				if k == 4:
					var left := 0
					for q in 5:
						if not Game.hand.has(key + q):
							left += 1
					if left < 2:
						continue
				elif Game.hand.has(key):
					continue
				if _taken(key, u):
					continue
				var x := c * 10.0 + 5.0
				var y: float = r * 10.0 + 5.0
				var dx: float = absf(x - at.x)
				var sc: float = dx + absf(y - yd) * 1.3 + (45.0 if dx < AWAY[k] else 0.0)
				for h in people:
					if int(h.z) == sd and absf(h.x - x) < 5.5 and absf(h.y + 2.0 - y) < 8.0:
						sc += 60.0
				if Game.partial_n.has(key):
					sc -= 6.0
				# 닦인 자리에 이어 붙여 닦으면 깨끗한 면이 자라는 게 보인다
				for nk in [key - 50, key + 50, key - 1, key + 1]:
					if Game.hand.has(nk) or Game.partial_n.has(nk):
						sc -= 3.0
				sc += Vector2(x - u["p"].x, y - u["p"].y).length() * 0.25
				if sc < bs:
					bs = sc
					best = key
					bc = c
					br = r
		if best >= 0:
			_plan(u, bc, br, best, sd)
			return true
	return false

func _plan(u: Dictionary, c: int, r: int, key: int, sd: int) -> void:
	var k: int = u["k"]
	var x0 := c * 10.0
	var y0 := r * 10.0
	var path := PackedVector2Array()
	var p: Vector3 = u["p"]
	var from_left: bool = p.x < x0 + 5.0
	u["keys"] = [key]
	if k == 4:
		u["keys"] = [key, key + 1, key + 2, key + 3, key + 4]
	if k >= 4:
		var y: float = 25.0 if k == 4 else y0 + 5.0
		path.append(Vector2(x0 if from_left else x0 + 10.0, y))
		path.append(Vector2(x0 + 10.0 if from_left else x0, y))
	else:
		var n := int(ceil(10.0 / (u["w"] * 1.72)))
		var up: bool = p.y < y0 + 5.0
		var inx: float = minf(1.0, u["w"] * 0.45)
		for i in n:
			var y2: float = y0 + ((i if up else n - 1 - i) + 0.5) * 10.0 / n
			var a := Vector2(x0 + inx, y2)
			var b := Vector2(x0 + 10.0 - inx, y2)
			if (i % 2 == 0) == from_left:
				path.append(a)
				path.append(b)
			else:
				path.append(b)
				path.append(a)
	if u["side"] != sd or absf(p.x - x0) > 260.0 or u["new"]:   # 처음 나오거나 벽이 바뀌면 벽 밑에서 올라온다
		var off: float = 14.0 if from_left else -14.0
		u["p"] = Vector3(clampf(x0 + 5.0 - off, Game.X0 + 1.0, Game.X1), path[0].y if k == 4 else (maxf(0.6, y0 - 22.0) if k < 3 else y0 + 14.0), 0.0 if k != 3 else 6.0)
		u["side"] = sd
		u["new"] = false
	u["path"] = path
	u["pi"] = 0
	u["st"] = 0
	u["since"] = 0.0

func _cancel(u: Dictionary) -> void:
	u["keys"] = []
	u["st"] = 3
	u["idle"] = 0.0

# ── 방장: 로봇 한 대를 움직인다 ──
func _drive(u: Dictionary, dt: float, at: Vector3, people: Array) -> void:
	var k: int = u["k"]
	var rate: float = u["rate"]
	u["wet"] = false
	u["credit"] = minf(u["credit"] + rate * dt, rate * 14.0)
	var p: Vector3 = u["p"]
	var v0: float = rate / (u["w"] * 1.8) if k < 4 else rate / (50.0 if k == 4 else 10.0)
	match u["st"]:
		3:
			u["idle"] -= dt
			if u["idle"] <= 0.0:
				u["idle"] = 2.0
				_pick(u, at, people)
		0:   # 자리로 가기
			var goal: Vector2 = u["path"][0]
			var to := goal - Vector2(p.x, p.y)
			var sp: float = maxf(2.2 + k * 1.3, v0 * 2.2) + maxf(0.0, to.length() - 25.0) * 0.8
			var np := Vector2(p.x, p.y).move_toward(goal, sp * dt)
			u["p"] = Vector3(np.x, np.y, lerpf(p.z, 0.0 if to.length() < 6.0 else (1.6 if k == 3 else 0.0), minf(1.0, dt * 3.0)))
			if np.distance_to(goal) < 0.02:
				u["st"] = 1
				u["pi"] = 1
		1:   # 닦기
			var done := true
			for key in u["keys"]:
				if not Game.is_clean(key):
					done = false
			if done or u["pi"] >= u["path"].size():
				if u["pi"] >= u["path"].size() and not done:
					_finish(u)
				u["keys"] = []
				u["st"] = 3
				u["idle"] = 0.0
				if not _pick(u, at, people):
					u["idle"] = 2.0
				return
			if absf(p.x - at.x) > (150.0 if k < 4 else 320.0) or int(at.z) != u["side"]:
				_cancel(u)
				return
			var want: float = v0 * clampf(1.0 + u["credit"] / maxf(0.1, rate * (5.0 if k < 5 else 1.5)), 0.5, 2.2 if k < 5 else 3.2)
			if u["dry"] > 0.0:   # 이미 닦인 자리는 빨리 지나간다
				want = maxf(want, v0 * 2.2 + 1.5)
			var left: float = want * dt
			var step: float = 0.5 if k >= 4 else maxf(0.25, u["w"] * 0.28)
			while left > 0.0 and u["pi"] < u["path"].size():
				var g: Vector2 = u["path"][u["pi"]]
				var cur := Vector2(u["p"].x, u["p"].y)
				var d := cur.distance_to(g)
				var mv: float = minf(minf(left, step - u["since"]), d)
				cur = cur.move_toward(g, mv)
				u["p"] = Vector3(cur.x, cur.y, lerpf(u["p"].z, 0.0, minf(1.0, dt * 4.0)))
				left -= maxf(mv, 0.001)
				u["since"] += mv
				if u["since"] >= step - 0.001 or cur.distance_to(g) < 0.001:
					u["since"] = 0.0
					var got := _wipe(u, cur)
					u["dry"] = 0.35 if got <= 0.0 else 0.0
					u["credit"] -= got
					u["tank"] += got
				if cur.distance_to(g) < 0.001:
					u["pi"] += 1
			u["wet"] = true
			if k == 3 and u["tank"] > REFILL and world.truck.visible and world.truck.position.z * u["side"] > 0.0 and absf(world.truck.position.x - p.x) < 130.0:
				u["tank"] = 0.0
				u["st"] = 2
				u["hold"] = 1.4
				u["from"] = u["p"]
				u["ft"] = 0.0
		2:   # 드론: 트럭에서 물을 받아 돌아온다
			var home: Vector3 = u["from"]
			var tk := Vector3(world.truck.position.x, 5.2, absf(world.truck.position.z) - FZ - 2.4)
			var span: float = maxf(0.6, home.distance_to(tk) / 17.0)
			if u["ft"] < 1.0 or u["hold"] <= 0.0:
				u["ft"] += dt / span
			else:
				u["hold"] -= dt
			var tt: float = u["ft"]
			var q: float = smoothstep(0.0, 1.0, tt) if tt <= 1.0 else smoothstep(0.0, 1.0, 2.0 - tt)
			u["p"] = home.lerp(tk, q) + Vector3(0, 0, sin(q * PI) * 3.0)
			if tt >= 2.0:
				u["p"] = home
				u["st"] = 1

func _wipe(u: Dictionary, at: Vector2) -> float:
	var x := roundi(at.x * 100.0) / 100.0
	var y := roundi(at.y * 100.0) / 100.0
	var got := 0.0
	if u["k"] < 4:
		var w := roundi(u["w"] * 100.0) / 100.0
		got = world.mark(x, y, w, u["side"], true)
		if got > 0.0:
			Net.stroke(x, y, w, w, u["side"], 4)
	else:
		var hy := 25.0 if u["k"] == 4 else 5.0
		got = world.mark_rect(x, y, 0.5, hy, u["side"], true)
		if got > 0.0:
			Net.stroke(x, y, 0.5, hy, u["side"], 6)
	if got > 0.0:
		Game.add_robot(got, Game.ROBOT_PAY)
	return got

# 한 바퀴 돌고도 모서리가 남았으면 마저 닦고 끝낸다
func _finish(u: Dictionary) -> void:
	for key in u["keys"]:
		if Game.is_clean(key):
			continue
		var c: int = key / 50
		var x: float = Game.col_x(c) + 5.0
		var y: float = (key % 50) * 10.0 + 5.0
		var got: float = world.mark_rect(x, y, 5.0, 5.0, u["side"], true)
		if got > 0.0:
			Net.stroke(x, y, 5.0, 5.0, u["side"], 6)
			Game.add_robot(got, Game.ROBOT_PAY)
			u["credit"] -= got

# ── 살수 포탑 ──
func turret_at(p: Vector3) -> int:
	for i in Game.turrets.size():
		if Vector2(p.x - Game.turrets[i]["x"], p.z - Game.turrets[i]["z"]).length() < 2.6:
			return i
	return -1

func turret_hint(p: Vector3) -> String:
	if Game.turret_n < 1:
		return ""
	var i := turret_at(p)
	if i >= 0:
		return "Y: 포탑 거두기" + ("   (닿는 유리는 다 닦았습니다)" if i < guns.size() and guns[i]["idle"] else "")
	var off: float = absf(p.z) - FZ
	if Game.turrets.size() < Game.turret_n and off > 2.0 and off < 14.0 and Game.end_dist(p.x) > 4.0:
		return "Y: 살수 포탑 세우기 (남은 %d대)" % (Game.turret_n - Game.turrets.size())
	return ""

func gun_r() -> float:
	return 0.95 * pow(1.2, Game.press)

func _sync_guns() -> void:
	var h := hash(Game.turrets)
	if h == _hash_t:
		return
	_hash_t = h
	for g in guns:
		for n in ["node", "stream", "spray", "foam"]:
			g[n].queue_free()
	guns.clear()
	for t in Game.turrets:
		var node := Node3D.new()
		node.position = Vector3(t["x"], 0.0, t["z"])
		add_child(node)
		var parts: Dictionary = world.lk.turret(node)
		world.collider(node, Vector3(0.7, 1.4, 0.7), Vector3(0, 0.7, 0))
		var st: GPUParticles3D = world.make_stream()
		add_child(st)
		st.amount = 210
		st.lifetime = T_FLY
		var pm: ParticleProcessMaterial = st.process_material
		pm.gravity = Vector3(0, -9.8, 0)
		pm.spread = 0.9
		pm.scale_min = 1.2
		pm.scale_max = 3.0
		(st.draw_pass_1 as SphereMesh).material = world.lk.pbr(Color(0.62, 0.86, 1.0), 0.1, 0.0, 0.9)
		st.visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 80, 60))
		var sp: GPUParticles3D = world.make_spray()
		add_child(sp)
		var tag: Label3D = world.marker(node, "", Vector3(0, 2.3, 0))
		tag.modulate = Color(0.62, 0.93, 1.0)
		guns.append({"node": node, "parts": parts, "stream": st, "spray": sp, "foam": _foam(1.2, 46), "tag": tag, "side": 1 if t["z"] >= 0.0 else -1,
			"x": float(t["x"]), "cur": Vector2(t["x"], 1.0), "show": Vector2(t["x"], 1.0), "lane": 0, "dir": 1.0, "since": 0.0, "dry": 0, "idle": false, "wait": 0.0, "wet": false, "credit": 0.0})

func gun_half() -> float:
	return 6.0 + 1.5 * Game.press

# 닿는 범위를 줄줄이 훑는다. 이미 닦인 자리는 건너뛴다
func _shoot(g: Dictionary, dt: float) -> float:
	g["wet"] = false
	if g["idle"]:
		g["wait"] -= dt
		if g["wait"] > 0.0:   # 가끔 다시 훑어 새로 더러워진 데가 있는지 본다
			return 0.0
	var r := gun_r()
	var rate: float = Game.turret_each()
	var hw := gun_half()
	var top: float = Game.turret_top()
	var lanes := maxi(1, int(ceil(top / (r * 1.7))))
	var step := r * 0.3
	var x0: float = maxf(Game.X0, g["x"] - hw)
	var x1: float = g["x"] + hw
	var sum := 0.0
	g["credit"] = minf(g["credit"] + rate * dt, rate * 1.5)
	var guard := 0
	var full := int(lanes * (x1 - x0) / step) + lanes + 4
	while g["credit"] > 0.0 and guard < 90:
		guard += 1
		var c: Vector2 = g["cur"]
		c.x += step * g["dir"]
		if c.x > x1 or c.x < x0:
			c.x = clampf(c.x, x0, x1)
			g["dir"] = -g["dir"]
			g["lane"] = (g["lane"] + 1) % lanes
		c.y = (g["lane"] + 0.5) * top / lanes
		c = Vector2(roundi(c.x * 100.0) / 100.0, roundi(c.y * 100.0) / 100.0)
		g["cur"] = c
		var rr := roundi(r * 100.0) / 100.0
		var got: float = world.mark(c.x, c.y, rr, g["side"], true)
		if got > 0.0:
			Net.stroke(c.x, c.y, rr, rr, g["side"], 4)
			Game.add_robot(got, 1.0)
			g["credit"] -= got
			g["dry"] = 0
			g["idle"] = false
			sum += got
		else:
			g["dry"] += 1
			if g["dry"] > full:
				g["idle"] = true
				g["dry"] = 0
				g["wait"] = 4.0
				return sum
	g["wet"] = not g["idle"]
	return sum

# ── 물결포 ──
func launch(x: float, y: float, sd: int, power: float, mine: bool, hw := -1.0, h := -1.0) -> void:
	var r: float = Game.brush_r()
	if hw < 0.0:
		hw = maxf(1.2, r * 1.5) * (0.55 + 0.45 * power)
		h = (10.0 + 6.0 * r) * power
	var node: Node3D = world.lk.wave(hw)
	node.position = Vector3(x, y, sd * FZ)
	node.rotation.y = 0.0 if sd > 0 else PI
	add_child(node)
	var foam := _foam(hw * 1.1, 110)
	(foam.process_material as ParticleProcessMaterial).emission_box_extents = Vector3(hw, 0.7, 0.01)
	foam.emitting = true
	var spray: GPUParticles3D = world.make_spray()
	spray.amount = 160
	add_child(spray)
	var sm: ParticleProcessMaterial = spray.process_material
	sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sm.emission_box_extents = Vector3(hw, 0.4, 0.4)
	sm.initial_velocity_max = 5.0
	sm.direction = Vector3(0, 1.0, 0.8)
	spray.emitting = true
	waves.append({"node": node, "foam": foam, "spray": spray, "x": roundi(x * 100.0) / 100.0, "y": y, "y0": y, "at": y, "top": minf(Game.WALL_H, y + h), "hw": roundi(hw * 100.0) / 100.0, "side": sd, "mine": mine, "sum": 0.0, "v": 9.0 + h * 0.45, "t": 0.0})
	if mine:
		Net.act("surge", PackedFloat32Array([x, y, sd, power, hw, h]))
		world.player._dip = 0.22
	Game.sound.emit("surge")

func _run_wave(w: Dictionary, dt: float) -> bool:
	w["t"] += dt
	var k: float = clampf((w["top"] - w["y"]) / maxf(1.0, w["top"] - w["y0"]), 0.0, 1.0)
	w["y"] = minf(w["top"], w["y"] + w["v"] * (0.25 + 0.95 * sqrt(k)) * dt)
	while w["mine"] and w["at"] < w["y"] - 0.001:
		var a: float = w["at"]
		w["at"] = minf(a + 0.5, w["top"])
		var y: float = roundi((a + 0.25) * 100.0) / 100.0
		var got: float = world.mark_rect(w["x"], y, w["hw"], 0.25, w["side"])
		if got > 0.0:
			w["sum"] += Game.add_wave(got, y, w["side"])
			Net.claim(got)
			Net.stroke(w["x"], y, w["hw"], 0.25, w["side"], 2)
		world.events.on_wipe(w["x"], y, w["hw"], got, true, w["side"])
	var n: Node3D = w["node"]
	n.position.y = w["y"]
	n.scale = Vector3(1.0, 0.55 + 0.6 * k, 0.5 + 0.7 * k) * (1.0 + 0.05 * sin(w["t"] * 23.0))
	for e in ["foam", "spray"]:
		w[e].position = Vector3(w["x"], w["y"] - 0.4, w["side"] * (FZ + (0.08 if e == "foam" else 0.6)))
		w[e].rotation.y = 0.0 if w["side"] > 0 else PI
	return w["y"] >= w["top"] - 0.05

func _end_wave(w: Dictionary) -> void:
	w["node"].queue_free()
	for e in ["foam", "spray"]:
		var g: GPUParticles3D = w[e]
		g.emitting = false
		var tw := g.create_tween()
		tw.tween_interval(3.0)
		tw.tween_callback(g.queue_free)

# ── 매 프레임 ──
func _process(raw: float) -> void:
	var dt: float = minf(raw, 0.1)
	var nt: float = world.night
	var c: float = lerpf(1.0, 0.50, nt)
	_foam_mat.albedo_color = Color(c, c, c * 1.03, 1.0)
	_halo_mat.albedo_color = Color(0.10, 0.52, 0.70, 0.10 + 0.55 * nt)
	_jet_mat.albedo_color = Color(0.80 * c, 0.93 * c, c, 0.40)
	_sync_guns()
	if Net.client:
		_follow(dt)
	else:
		_simulate(dt)
	for u in units:
		_draw_unit(u, dt)
	for g in guns:
		_draw_gun(g, dt)
	for i in range(waves.size() - 1, -1, -1):
		if _run_wave(waves[i], dt):
			var w: Dictionary = waves[i]
			if w["mine"] and w["sum"] > 0.0:
				world.hud.float_text(Vector3(w["x"], minf(w["top"], w["y0"] + 6.0), w["side"] * (FZ + 0.5)), "물결포 +%s 리얄" % Game.fmt(floor(w["sum"])))
				Game.sound.emit("cash")
			_end_wave(w)
			waves.remove_at(i)
	_flag.visible = not Game.flag.is_empty()
	if _flag.visible:
		_flag.position = Vector3(Game.flag["x"], Game.flag["y"], int(Game.flag["side"]) * FZ)
		_flag.rotation.y = 0.0 if int(Game.flag["side"]) > 0 else PI
		_flag_tag.visible = world.player.mode != 3 and world.side == int(Game.flag["side"])
	_tags(dt)

func _simulate(dt: float) -> void:
	_t_want -= dt
	if _t_want <= 0.0:
		_t_want = 0.4
		_sync_units(_want())
	var people := _people()
	var wx: float = Game.robot_weather()
	var n := {}
	for u in units:
		n[u["k"]] = n.get(u["k"], 0) + 1
	var sum := 0.0
	for i in units.size():
		var u: Dictionary = units[i]
		var k: int = u["k"]
		u["rate"] = minf(Game.robots[k] * Game.robot_each(k) / n[k], Game.CREW[k][1]) * wx
		var at: Vector3 = people[i % people.size()]
		if not Game.flag.is_empty():
			at = Vector3(Game.flag["x"], Game.flag["y"], Game.flag["side"])
		_drive(u, dt, at, people)
		if u["st"] != 3:
			sum += u["rate"]
	Game.crew_rate = sum
	var tr := 0.0
	for g in guns:
		tr += _shoot(g, dt)
	Game.turret_rate = lerpf(Game.turret_rate, tr / maxf(dt, 0.0001), minf(1.0, dt * 1.5))

func _draw_unit(u: Dictionary, dt: float) -> void:
	var k: int = u["k"]
	var sd: int = u["side"]
	var on: bool = not u["new"]
	if u["sside"] != sd or u["show"].distance_to(u["p"]) > 40.0:
		u["show"] = u["p"]
		u["sside"] = sd
	var old: Vector3 = u["show"]
	u["show"] = old.lerp(u["p"], minf(1.0, dt * (14.0 if not Net.client else 9.0)))
	var p: Vector3 = u["show"]
	var tt := Time.get_ticks_msec() * 0.001
	var y: float = p.y + (8.0 if k == 5 else 0.0)
	var node: Node3D = u["node"]
	var wet: bool = u["wet"] and on
	var bob := 0.0
	if k == 3:
		bob = sin(tt * 2.1 + node.get_index()) * 0.10
	node.visible = on
	node.position = Vector3(p.x, y + bob, sd * (FZ + 0.12 + p.z))
	node.rotation.y = 0.0 if sd > 0 else PI
	var vel := (Vector2(p.x, p.y) - Vector2(old.x, old.y)) / maxf(dt, 0.001)
	if k < 2:
		u["spin"] = wrapf(u["spin"] + dt * (4.5 if wet else 0.8), 0.0, TAU)
		node.rotation.z = u["spin"]
	elif k == 2 and vel.length() > 0.3:
		node.rotation.z = lerp_angle(node.rotation.z, atan2(vel.y, vel.x * sd) - PI * 0.5, minf(1.0, dt * 5.0))
	elif k == 3:
		node.rotation.z = lerpf(node.rotation.z, clampf(-vel.x * sd * 0.03, -0.35, 0.35), minf(1.0, dt * 4.0))
	var at := Vector3(p.x, p.y, sd * (FZ + 0.09))
	for e in ["foam", "spray"]:
		u[e].position = at if e == "foam" else at + Vector3(0, 0, sd * 0.2)
		u[e].rotation.y = node.rotation.y
		u[e].emitting = wet
	u["halo"].visible = on and p.z < 3.0
	u["halo"].position = Vector3(p.x, p.y, sd * (FZ + 0.06))
	u["halo"].rotation.y = node.rotation.y
	if u["jet"]:
		u["jet"].visible = wet
		var a: Vector3 = node.global_transform * (Vector3(0, -0.12, 1.2) if k == 3 else Vector3(0, -5.8, 15.5))
		var mid := (a + at) * 0.5
		var wob: float = 1.0 + 0.06 * sin(tt * 31.0)
		u["jet"].global_transform = Transform3D(world.lk._basis_y(a - at) * Basis.from_scale(Vector3(wob, a.distance_to(at), wob)), mid)

func _draw_gun(g: Dictionary, dt: float) -> void:
	g["show"] = g["show"].lerp(g["cur"], minf(1.0, dt * 9.0))
	var sd: int = g["side"]
	var to := Vector3(g["show"].x, g["show"].y, sd * FZ)
	var parts: Dictionary = g["parts"]
	var nz: Vector3 = parts["nozzle"].global_position
	var v: Vector3 = (to - nz) / T_FLY + Vector3(0, 9.8 * 0.5 * T_FLY, 0)
	var yaw := atan2(-v.x, -v.z)
	parts["yaw"].rotation.y = lerp_angle(parts["yaw"].rotation.y, yaw, minf(1.0, dt * 10.0))
	parts["pitch"].rotation.x = lerpf(parts["pitch"].rotation.x, atan2(v.y, Vector2(v.x, v.z).length()), minf(1.0, dt * 10.0))
	var st: GPUParticles3D = g["stream"]
	st.emitting = g["wet"]
	st.position = nz
	var pm: ParticleProcessMaterial = st.process_material
	pm.direction = v.normalized()
	pm.initial_velocity_min = v.length() * 0.985
	pm.initial_velocity_max = v.length() * 1.015
	g["foam"].emitting = g["wet"]
	g["foam"].position = to + Vector3(0, 0, sd * 0.09)
	g["foam"].rotation.y = 0.0 if sd > 0 else PI
	g["spray"].emitting = g["wet"]
	g["spray"].position = to + Vector3(0, 0, sd * 0.25)
	g["spray"].rotation.y = g["foam"].rotation.y
	parts["lamp"].material_override = parts["amber"] if g["idle"] else parts["cyan"]

func _tags(dt: float) -> void:
	_t_tag -= dt
	if _t_tag > 0.0:
		return
	_t_tag = 0.3
	var me: Vector3 = world.player.feet()
	var near := {}
	var inside: bool = world.player.mode == 3
	for u in units:
		u["tag"].visible = false
		var d: float = u["node"].position.distance_to(me)
		if not inside and not u["new"] and u["side"] == world.side and d < 170.0 and (not near.has(u["k"]) or d < near[u["k"]][0]):
			near[u["k"]] = [d, u]
	var ks: Array = near.keys()
	ks.sort_custom(func(a, b): return near[a][0] < near[b][0])
	var cam: Camera3D = world.player.cam
	var used: Array = []
	for k in ks:
		var u: Dictionary = near[k][1]
		var tag: Label3D = u["tag"]
		var on: bool = near[k][0] > 7.0 and near[k][0] < (90.0 if k < 4 else 170.0) and not cam.is_position_behind(tag.global_position)
		if on:   # 화면에서 겹치면 가까운 것만
			var at: Vector2 = cam.unproject_position(tag.global_position)
			for q in used:
				if absf(q.x - at.x) < 170.0 and absf(q.y - at.y) < 26.0:
					on = false
			if on:
				used.append(at)
		tag.visible = on
		if not on:
			continue
		var s := 0.0
		for q in units:
			if q["k"] == k:
				s += q["rate"]
		var act := "물 받는 중" if u["st"] == 2 else ("%s m²/초" % Game.fmt(s) if u["st"] == 1 else ("이동 중" if u["st"] == 0 else "대기"))
		tag.text = "%s · %s" % [NAMES[k], act]
	for g in guns:
		var d2: float = g["node"].position.distance_to(me)
		g["tag"].visible = not inside and d2 > 6.0 and d2 < 120.0
		g["tag"].text = "포탑: 다 닦음, 옮겨 주세요" if g["idle"] else "포탑"

func nearest() -> Vector3:   # 나침반용: 가장 가까운 로봇
	var me: Vector3 = world.player.feet()
	var best := Vector3.INF
	for u in units:
		if not u["new"] and u["side"] == world.side and u["node"].position.distance_to(me) < best.distance_to(me):
			best = u["node"].position
	return best

# 가까운 로봇 작업 소리의 크기 0~1
func noise() -> float:
	var me: Vector3 = world.player.feet()
	var s := 0.0
	for u in units:
		if u["wet"]:
			s = maxf(s, 1.0 - u["node"].position.distance_to(me) / 55.0)
	for g in guns:
		if g["wet"]:
			s = maxf(s, 1.0 - g["node"].position.distance_to(me) / 40.0)
	return clampf(s, 0.0, 1.0)

# ── 함께하기 ──
func net_units() -> PackedFloat32Array:
	var a := PackedFloat32Array()
	for u in units:
		a.append_array([u["k"], u["p"].x, u["p"].y, u["p"].z, u["side"], u["st"] if not u["new"] else 9, 1.0 if u["wet"] else 0.0, u["rate"]])
	return a

func net_guns() -> PackedFloat32Array:
	var a := PackedFloat32Array()
	for g in guns:
		a.append_array([g["cur"].x, g["cur"].y, (1.0 if g["wet"] else 0.0) + (2.0 if g["idle"] else 0.0)])
	return a

func net_feed(a: PackedFloat32Array, b: PackedFloat32Array) -> void:
	_net_u = a
	_net_g = b

func _follow(_dt: float) -> void:
	var want: Array = []
	for i in range(0, _net_u.size() - 7, 8):
		want.append(clampi(int(_net_u[i]), 0, 6))
	_sync_units(want)
	for i in units.size():
		var u: Dictionary = units[i]
		var o := i * 8
		u["p"] = Vector3(_net_u[o + 1], _net_u[o + 2], _net_u[o + 3])
		u["side"] = 1 if _net_u[o + 4] > 0.0 else -1
		u["st"] = int(_net_u[o + 5])
		u["new"] = u["st"] == 9
		u["wet"] = _net_u[o + 6] > 0.5
		u["rate"] = _net_u[o + 7]
	for i in mini(guns.size(), _net_g.size() / 3):
		guns[i]["cur"] = Vector2(_net_g[i * 3], _net_g[i * 3 + 1])
		var f := int(_net_g[i * 3 + 2])
		guns[i]["wet"] = f & 1 != 0
		guns[i]["idle"] = f & 2 != 0
