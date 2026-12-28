extends Node3D
## 고양이: 이름 있는 24마리와 역·휴게소의 길고양이, 기지의 쉼터, 데리고 다니는 고양이.
## 쓰다듬으면(E) 골골송(콤보 유지, 손값 +10%)이 걸리고, 처음 만난 고양이는 도감에 올라 손값을 영구히 올린다.

const FZ := 100.0
const SHOW := 170.0
# 쉼터의 자리(기준점에서). 단계가 오르면 뒤쪽 자리가 열린다
const SEATS := [Vector3(-0.9, 0.02, -1.1), Vector3(0.9, 0.02, -1.2), Vector3(0.0, 0.02, -1.7), Vector3(-1.9, 0.02, -0.5), Vector3(1.9, 0.02, -0.7), Vector3(0.0, 0.42, 0.0),
	Vector3(-1.3, 1.02, 0.5), Vector3(1.3, 1.42, 0.5), Vector3(-1.3, 2.22, 0.5), Vector3(1.3, 2.62, 0.5), Vector3(0.0, 3.22, 0.5), Vector3(-2.9, 0.02, 0.4), Vector3(2.9, 0.02, 0.2), Vector3(0.0, 1.82, 0.5),
	Vector3(-3.6, 1.52, 1.4), Vector3(-2.4, 2.72, 1.4), Vector3(2.4, 2.72, 1.4), Vector3(3.6, 1.52, 1.4), Vector3(-3.6, 3.52, 1.4), Vector3(3.6, 3.52, 1.4), Vector3(-2.4, 4.52, 1.4), Vector3(2.4, 4.52, 1.4), Vector3(-0.8, 4.52, 1.4), Vector3(0.8, 4.52, 1.4)]
const STRAY := ["치즈", "나비", "까미", "양말", "두부", "호랑이", "먼지", "누룽지", "감자", "우유", "탄이", "코코"]

var world: Node
var lk: RefCounted
var all: Array = []             # [{i(-1 길고양이), node, pose, name, at, seed, seat}]
var home: Node3D
var _home_lv := -1
var _home_l: Label3D
var pals := {}                  # 1(나) 또는 동료 번호 → {node, coat, pos, yaw, v, ph}
var _hearts: Array = []
var _t := 0.0
var _gate := -99
var _rider: Node3D

func _ready() -> void:
	lk = world.lk
	for i in Game.CATS.size():
		var c: Dictionary = Game.CATS[i]
		var sd: float = c.get("side", 1)
		_add(i, c["coat"], c["pose"], c["name"], Vector3(c["x"], c["y"], sd * (FZ + c["z"])), _face(c, sd))
	for i in 6:
		_add(-1, (i * 3 + 1) % 8, ["sit", "loaf", "sleep", "stand", "loaf", "sit"][i], STRAY[i], Vector3(0, -50, 0), 0.0)
	home = Node3D.new()
	home.position = Game.CAT_HOME_POS
	add_child(home)
	_home_l = world.marker(self, "고양이 쉼터", Game.CAT_HOME_POS + Vector3(0, 6.2, 0))
	_rider = lk.cat(5, "loaf")
	_rider.visible = false
	add_child(_rider)
	Game.met_cat.connect(func(_i: int): _settle())
	_settle()

func _face(c: Dictionary, sd: float) -> float:   # 벽 턱의 고양이는 바깥을, 나머지는 길 쪽을 본다
	if c["z"] < 1.0 and c["z"] > -1.0:
		return PI if sd > 0.0 else 0.0
	return (0.0 if sd > 0.0 else PI) + sin(c["x"]) * 0.7

func _add(i: int, coat: int, pose: String, nm: String, at: Vector3, yaw: float) -> void:
	var n: Node3D = lk.cat(coat, pose)
	add_child(n)
	n.position = at
	n.rotation.y = yaw
	all.append({"i": i, "node": n, "pose": pose, "name": nm, "at": at, "yaw": yaw, "seed": all.size() * 1.37, "coat": coat, "seat": false})

func rebuild() -> void:
	_home_lv = -1
	_settle()

# 만난 고양이는 쉼터에 자리가 있으면 그리로 옮겨 온다
func _settle() -> void:
	if _home_lv != Game.cat_home:
		_home_lv = Game.cat_home
		_build_home()
	var cap: int = 0 if Game.cat_home == 0 else Game.CAT_HOME[Game.cat_home - 1][2]
	var k := 0
	for c in all:
		if c["i"] < 0:
			continue
		var q: Dictionary = Game.CATS[c["i"]]
		var sd: float = q.get("side", 1)
		c["seat"] = Game.cats.has(c["i"]) and k < cap and Game.pal != c["i"]
		if c["seat"]:
			c["at"] = Game.CAT_HOME_POS + SEATS[k]
			c["yaw"] = sin(k * 2.1) * 0.8
			k += 1
		else:
			c["at"] = Vector3(q["x"], q["y"], sd * (FZ + q["z"]))
			c["yaw"] = _face(q, sd)
		c["node"].position = c["at"]
		c["node"].rotation.y = c["yaw"]

func _build_home() -> void:
	for c in home.get_children():
		c.queue_free()
	var box: StandardMaterial3D = lk.pbr(Color(0.60, 0.44, 0.27), 0.9)
	var rug: StandardMaterial3D = lk.pbr(Color(0.72, 0.22, 0.10), 0.95)
	var plush: StandardMaterial3D = lk.pbr(Color(0.86, 0.80, 0.68), 0.98)
	var rope: StandardMaterial3D = lk.pbr(Color(0.66, 0.50, 0.30), 0.95)
	var ink: StandardMaterial3D = lk.pbr(lk.INK, 0.6)
	var lv: int = Game.cat_home
	lk.cyl(home, 2.6, 0.03, Vector3(0, 0.015, -0.6), rug, Vector3.UP, -1.0, 40)
	# 밥그릇과 팻말은 처음부터 있다
	for x in [-0.35, 0.35]:
		lk.cyl(home, 0.16, 0.09, Vector3(x, 0.07, -2.3), lk.pbr(Color(0.10, 0.42, 0.62), 0.3), Vector3.UP, 0.20, 20)
		lk.cyl(home, 0.14, 0.03, Vector3(x, 0.11, -2.3), lk.pbr(Color(0.45, 0.24, 0.12), 0.9) if x < 0.0 else lk.pbr(Color(0.55, 0.80, 0.90), 0.05), Vector3.UP, -1.0, 20)
	var sg := Node3D.new()
	sg.position = Vector3(3.6, 0, -1.8)
	home.add_child(sg)
	lk.rod(sg, Vector3.ZERO, Vector3(0, 1.5, 0), 0.04, ink)
	lk.box(sg, Vector3(1.7, 0.7, 0.07), Vector3(0, 1.6, 0), ink, 0.03)
	world.sign_text(sg, "고양이 쉼터", Vector3(0, 1.72, -0.045), 180.0, 0.0030, Color(1.0, 0.85, 0.6))
	world.sign_text(sg, "만지기 전에 인사", Vector3(0, 1.45, -0.045), 180.0, 0.0017)
	if lv >= 1:   # 골판지 상자
		for q in [[Vector3(0, 0, 0), 0.0, 1.0]]:
			var b := Node3D.new()
			b.position = q[0]
			home.add_child(b)
			for w in [[Vector3(1.0, 0.40, 0.05), Vector3(0, 0.20, 0.36)], [Vector3(1.0, 0.22, 0.05), Vector3(0, 0.11, -0.36)], [Vector3(0.05, 0.40, 0.72), Vector3(-0.5, 0.20, 0)], [Vector3(0.05, 0.40, 0.72), Vector3(0.5, 0.20, 0)], [Vector3(1.0, 0.40, 0.72), Vector3(0, 0.20, 0.0)]]:
				lk.box(b, w[0], w[1], box, 0.01)
			lk.box(b, Vector3(0.9, 0.03, 0.62), Vector3(0, 0.405, 0), plush, 0.01)
	if lv >= 2:   # 캣타워
		for x in [-1.3, 1.3, 0.0]:
			lk.cyl(home, 0.11, 4.6 if x == 0.0 else 3.2, Vector3(x, 2.3 if x == 0.0 else 1.6, 0.8), rope)
		for s in [6, 7, 8, 9, 10, 13]:
			var p: Vector3 = SEATS[s]
			lk.box(home, Vector3(0.86, 0.10, 0.80), p + Vector3(0, -0.06, 0.05), plush, 0.05)
			lk.rod(home, p + Vector3(0, -0.10, 0.1), Vector3(p.x, p.y - 0.10, 0.8), 0.03, ink)
	if lv >= 3:   # 호텔: 칸칸이 불 켜진 선반
		var wall: StandardMaterial3D = lk.pbr(Color(0.16, 0.36, 0.40), 0.7)
		var glow: StandardMaterial3D = lk.pbr(Color(1.0, 0.80, 0.52), 0.6, 0.0, 0.9)
		lk.box(home, Vector3(8.6, 5.8, 0.2), Vector3(0, 2.9, 2.1), wall, 0.05)
		lk.box(home, Vector3(9.0, 0.3, 1.9), Vector3(0, 5.85, 1.4), lk.pbr(lk.HIVIS, 0.5), 0.08)
		for s in range(14, 24):
			var p2: Vector3 = SEATS[s]
			lk.box(home, Vector3(1.05, 0.08, 1.2), p2 + Vector3(0, -0.05, 0.1), plush, 0.03)
			lk.box(home, Vector3(0.95, 0.80, 0.05), p2 + Vector3(0, 0.44, 0.60), glow, 0.02)
	lk.bake(home, [sg])
	world.collider(home, Vector3(8.6 if lv >= 3 else 3.0, 4.0, 0.6), Vector3(0, 2.0, 2.0 if lv >= 3 else 0.9)) if lv >= 2 else null

# ── 만지기 ──
func near() -> Dictionary:   # 손이 닿는 고양이
	var p = world.player
	if p.mode in [3, 4, 5]:
		return {}
	var f: Vector3 = p.feet() + Vector3(0, 0.3, 0)
	if p.mode != 0:
		f = p.cam.global_position + Vector3(0, -0.8, 0)
	var best := {}
	var bd: float = 2.3 if p.mode == 0 and not p.jet else 3.6
	for c in all:
		if not c["node"].visible:
			continue
		var d: float = f.distance_to(c["node"].global_position)
		if d < bd:
			bd = d
			best = c
	return best

func near_pal() -> Dictionary:   # 데리고 다니는 고양이가 발치에 있는가
	var p = world.player
	if pals.has(1) and p.mode == 0 and not p.jet and p.move_still > 0.4 and pals[1]["node"].visible and p.feet().distance_to(pals[1]["node"].global_position) < 1.9:
		return {"i": Game.pal, "node": pals[1]["node"], "name": Game.CATS[Game.pal]["name"], "pose": "stand"}
	return {}

func title(c: Dictionary) -> String:   # 아직 못 만난 고양이는 이름을 모른다
	return c["name"] if c["i"] < 0 or Game.cats.has(c["i"]) else "처음 보는 고양이"

func at_sign() -> bool:
	var p = world.player
	return p.mode == 0 and p.side > 0 and p.global_position.y < 2.0 and Vector2(p.global_position.x - Game.CAT_HOME_POS.x - 3.6, p.global_position.z - Game.CAT_HOME_POS.z + 1.8).length() < 1.9

func at_home() -> bool:
	var p = world.player
	return p.mode == 0 and p.side > 0 and Vector2(p.global_position.x - Game.CAT_HOME_POS.x, p.global_position.z - Game.CAT_HOME_POS.z).length() < 4.6

func pet(c: Dictionary) -> void:
	Game.cat_t = Game.CAT_BUFF
	Game.sound.emit("meow%d" % (1 + randi() % 3))
	Game.sound.emit("purr")
	Keys.rumble(0.25, 0.05, 0.9)
	_heart(c["node"].global_position + Vector3(0, 0.75, 0))
	if c["i"] >= 0 and not Game.cats.has(c["i"]):
		Game.order("cat", c["i"])
	else:
		Game.toast.emit("%s: %s" % [c["name"], ["골골골", "눈을 천천히 깜빡인다", "발라당 누울까 고민한다", "손에 이마를 박는다", "배는 함정이다", "간식은 없냐고 묻는다"][randi() % 6]] + " · 골골송 %d초" % int(Game.CAT_BUFF), false)

func _heart(at: Vector3) -> void:
	for i in 5:
		var l := Label3D.new()
		l.text = "♥"
		l.font = world.font_bold
		l.font_size = 96
		l.pixel_size = 0.0026
		l.modulate = Color(1.0, 0.36, 0.42)
		l.outline_size = 16
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.position = at + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
		add_child(l)
		_hearts.append([l, -i * 0.13, randf_range(-0.4, 0.4)])

# ── 길고양이: 가까운 통로의 역 입구, 휴게소, 도시 거리 ──
func _place_strays(g: int) -> void:
	_gate = g
	var gx := Game.gate_x(g)
	var spots := [Vector3(gx - 12.6, 0, FZ + 24.5), Vector3(gx - 13.2, 0, -FZ - 24.5), Vector3(gx + 62.5, 0, FZ + 21.4), Vector3(gx + 21.0, 0, 11.4), Vector3(gx - 24.0, 0, -11.2), Vector3(gx + 44.0, 0, -24.0)]
	var k := 0
	for c in all:
		if c["i"] >= 0:
			continue
		var h := absi(g * 7919 + k * 104729)
		c["on"] = h % 10 < 6
		c["at"] = spots[k]
		c["yaw"] = (h % 628) / 100.0
		c["name"] = STRAY[(h / 10) % STRAY.size()]
		c["node"].position = c["at"]
		c["node"].rotation.y = c["yaw"]
		k += 1

# ── 데리고 다니는 고양이 ──
func _pal(id: int, coat: int, q, dt: float, local: bool) -> void:
	if coat < 0:
		if pals.has(id):
			pals[id]["node"].queue_free()
			pals.erase(id)
		return
	if pals.has(id) and pals[id]["coat"] != coat:
		pals[id]["node"].queue_free()
		pals.erase(id)
	if not pals.has(id):
		var n: Node3D = lk.cat(Game.CATS[coat]["coat"], "stand")
		add_child(n)
		pals[id] = {"node": n, "coat": coat, "pos": q.feet() + Vector3(1.2, 0, 1.0), "yaw": 0.0, "v": 0.0, "ph": 0.0}
	var a: Dictionary = pals[id]
	var n: Node3D = a["node"]
	var ride := true
	match q.mode:
		4:
			var cb := Basis(Vector3.UP, q.cart_yaw)
			a["pos"] = Vector3(q.cart.x, 0, q.cart.y) + cb * Vector3(-0.38, 1.03, -1.12)
			a["yaw"] = q.cart_yaw
		5:
			a["pos"] = q.ship + Basis(Vector3.UP, q.ship_yaw) * Vector3(0.75, 0.03, -1.6)
			a["yaw"] = q.ship_yaw + 0.35
		1:
			a["pos"] = Vector3(q.gond.x + 1.35, q.gond.y + 0.16, q.side * (FZ + q.goff))
			a["yaw"] = 0.4 if q.side > 0 else PI - 0.4
		3:
			a["pos"] = q.pos + Vector3(0.9, 0, 0.6)
		_:
			if q.mode == 2 or q.jet or q.gliding or q.pos.y > 1.2:   # 어깨에 올라탄다
				a["pos"] = q.feet() + (Vector3(0, 0, q.side * 1.75) if q.mode == 2 else Basis(Vector3.UP, q.yaw) * Vector3(0.30, 1.50, 0.16))
				a["yaw"] = q.yaw
			else:
				ride = false
	n.visible = not (local and ride and q.mode in [0, 2])   # 내 어깨의 고양이는 내 눈앞을 가린다
	if not ride:
		var want: Vector3 = q.pos + Basis(Vector3.UP, q.yaw) * Vector3(1.25, 0, 0.7)
		var to: Vector3 = want - a["pos"]
		to.y = 0.0
		var d := to.length()
		if d > 30.0:
			a["pos"] = want
		a["v"] = move_toward(a["v"], clampf((d - 0.5) * 2.6, 0.0, 12.0) if d > (0.9 if a["v"] < 0.1 else 0.5) else 0.0, dt * 16.0)
		if a["v"] > 0.05 and d > 0.05:
			a["pos"] += to / d * minf(a["v"] * dt, d)
			a["yaw"] = lerp_angle(a["yaw"], atan2(-to.x, -to.z), minf(1.0, dt * 9.0))
		a["pos"].y = 0.0
	else:
		a["v"] = 0.0
	a["ph"] += dt * a["v"] * 4.6
	n.position = a["pos"]
	n.rotation.y = a["yaw"]
	var sw: float = clampf(a["v"] / 3.0, 0.0, 1.0) * 0.62
	for i in 4:
		n.get_node("Leg%d" % i).rotation.x = sin(a["ph"] + (PI if i == 0 or i == 3 else 0.0)) * sw
	n.position.y += absf(sin(a["ph"])) * 0.03 * sw
	n.get_node("Tail").rotation = Vector3(-0.25 + 0.12 * sin(_t * 1.7), 0, 0.22 * sin(_t * 2.3 + id))
	_blink(n, _t + id)

func _blink(n: Node3D, t: float) -> void:
	var k := fmod(t, 4.3)
	var s: float = 0.12 if k < 0.13 else 1.0
	n.get_node("Head/Eye0").scale.y = s
	n.get_node("Head/Eye1").scale.y = s

func _process(raw: float) -> void:
	var dt := minf(raw, 0.1)
	_t += dt
	var p = world.player
	var f: Vector3 = world.focus()
	var inside: bool = p.mode == 3
	var g := Game.gate_at(f.x)
	if g != _gate:
		_place_strays(g)
	var eye: Vector3 = p.cam.global_position
	for c in all:
		var n: Node3D = c["node"]
		var d: float = f.distance_to(c["at"])
		n.visible = not inside and d < SHOW and c.get("on", true) and (c["i"] < 0 or c["i"] != Game.pal or not Game.cats.has(c["i"]))
		if not n.visible or d > 60.0:
			continue
		var t2: float = _t + c["seed"]
		n.get_node("Body").scale = Vector3(1.0, 1.0 + 0.016 * sin(t2 * (1.5 if c["pose"] == "sleep" else 2.3)), 1.0)
		if c["pose"] == "sleep":
			continue
		_blink(n, t2)
		# 가까이 오면 쳐다본다
		var hd: Node3D = n.get_node("Head")
		var l: Vector3 = n.global_transform.affine_inverse() * eye - hd.position
		var want := Vector3(clampf(atan2(l.y, Vector2(l.x, l.z).length()), -0.35, 0.6), clampf(atan2(-l.x, -l.z), -1.15, 1.15), 0.0) if d < 14.0 and absf(atan2(-l.x, -l.z)) < 2.2 else Vector3(0.05 * sin(t2 * 0.7), 0.5 * sin(t2 * 0.31), 0.0)
		hd.rotation = hd.rotation.lerp(want, minf(1.0, dt * 3.5))
		if c["pose"] == "stand":
			n.get_node("Tail").rotation = Vector3(-0.15, 0, 0.25 * sin(t2 * 2.0))
	# 쉼터 이름표
	var hd2: float = Vector2(f.x - Game.CAT_HOME_POS.x, f.z - Game.CAT_HOME_POS.z).length()
	home.visible = hd2 < 400.0
	_home_l.visible = not inside and f.z > FZ and hd2 > 12.0 and hd2 < 90.0 and not world.cine.on()
	_home_l.text = "고양이 쉼터 %d m" % int(hd2)
	if _home_lv != Game.cat_home:
		_settle()
	# 로봇 청소기를 타고 다니는 고양이
	_rider.visible = false
	for u in world.crew.units:
		if u["k"] == 0 and not inside:
			_rider.visible = true
			_rider.position = Vector3(u["p"].x, u["p"].y + 0.42, u["side"] * (FZ + 0.42))
			_rider.rotation.y = PI if u["side"] > 0 else 0.0
			_blink(_rider, _t)
			break
	# 데리고 다니는 고양이(나와 동료)
	_pal(1, Game.pal if Game.pal >= 0 and Game.cats.has(Game.pal) and Game.cats.size() >= Game.CAT_PAL_NEED else -1, p.rig.s, dt, true)
	for id in pals.keys():
		if id != 1 and not Net.avatars.has(id):
			_pal(id, -1, null, dt, false)
	for id in Net.avatars:
		if Net.avatars[id].fresh:
			_pal(id, Net.avatars[id].rig.s.pal, Net.avatars[id].rig.s, dt, false)
	for i in range(_hearts.size() - 1, -1, -1):
		var h: Array = _hearts[i]
		h[1] += dt
		h[0].visible = h[1] > 0.0
		h[0].position += Vector3(sin(h[1] * 5.0 + h[2] * 9.0) * 0.25, 0.75, 0.0) * dt
		h[0].modulate.a = clampf(1.5 - h[1], 0.0, 1.0)
		if h[1] > 1.5:
			h[0].queue_free()
			_hearts.remove_at(i)
