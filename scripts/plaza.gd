extends Node3D
## 낭비 광장(기지 서쪽, Game.WASTE_POS): 성능에는 아무 도움이 안 되는 것만 판다.
## 만물상(경적, 바람 인형), 광장 라디오, 캡슐 뽑기와 진열장, 불꽃놀이, 소원 분수, 내 동상.
## 상태는 모두 Game에 있고 여기서는 값이 바뀐 것을 보고 다시 짓는다(멀티에서도 그대로 된다).

const DANCER := preload("res://shaders/dancer.gdshader")
const FZ := 100.0
const SHOW := 620.0
const GOLD := Color(1.0, 0.70, 0.22)
# 손이 닿는 자리 [이름, 위치, 반지름]
const SPOTS := [
	["junk", Vector3(-79.0, 0, 123.3), 3.0], ["gacha", Vector3(-87.5, 0, 123.8), 2.6], ["radio", Vector3(-97.5, 0, 123.6), 3.4],
	["fw", Vector3(-106.0, 0, 124.2), 2.6], ["wish", Vector3(-114.0, 0, 125.5), 4.6], ["statue", Vector3(-121.0, 0, 121.2), 2.4],
]
const DANCE_AT := [Vector3(-73.6, 0, 118.8), Vector3(-121.6, 0, 118.8), Vector3(-83.0, 0, 134.0), Vector3(-109.0, 0, 134.0), Vector3(-93.6, 0, 135.4), Vector3(-102.0, 0, 135.4), Vector3(-73.6, 0, 133.6), Vector3(-118.0, 0, 134.0)]
const DANCE_C := [[Color(0.92, 0.14, 0.06), Color(1.0, 0.80, 0.10)], [Color(0.05, 0.50, 0.85), Color(1.0, 0.95, 0.90)], [Color(1.0, 0.68, 0.05), Color(0.90, 0.15, 0.10)], [Color(0.12, 0.66, 0.30), Color(1.0, 0.90, 0.15)], [Color(0.92, 0.25, 0.55), Color(0.30, 0.85, 0.95)], [Color(0.48, 0.22, 0.80), Color(1.0, 0.75, 0.15)], [Color(0.95, 0.42, 0.08), Color(0.10, 0.35, 0.65)], [Color(0.93, 0.93, 0.90), Color(0.90, 0.20, 0.08)]]

var world: Node
var lk: RefCounted
var fw: Node3D
var near_n: Node3D            # 가까이 있을 때만 보이는 것
var _radio: Node3D
var _radio_lv := -1
var _cones: Array = []
var _bars: Array = []
var _st_l: Label3D
var _now_l: Label3D
var _statue: Node3D
var _statue_n := -1
var _statue_l: Label3D
var _dance: Array = []
var _shelf: Node3D
var _figs := []
var _fig_n := -1
var _shelf_l: Label3D
var _rank_l: Label3D
var _rank2_l: Label3D
var _keeper: AnimationPlayer
var _coins: Node3D
var _coin_n := -1
var _duck: Node3D
var _drops: Array = []        # 던진 동전 [노드, 어디서, 어디로, 시각]
var _notes: Array = []
var _note_t := 0.0
var _prize: Node3D
var _prize_t := 0.0
var _honk_t := 0.0
var _t := 0.0
var _body: StaticBody3D

func _ready() -> void:
	lk = world.lk
	near_n = Node3D.new()
	add_child(near_n)
	_build()
	fw = load("res://scripts/fireworks.gd").new()
	fw.world = world
	add_child(fw)
	Game.got_fig.connect(_got_fig)
	Game.wished.connect(_wished)

# ── 손대기 ──
func near() -> String:
	var p = world.player
	if p.mode != 0 or p.jet or p.global_position.y > 2.0 or absf(p.global_position.x + 97.0) > 40.0:
		return ""
	for s in SPOTS:
		if Vector2(p.global_position.x - s[1].x, p.global_position.z - s[1].z).length() < s[2]:
			return s[0]
	return ""

func prompt() -> String:
	match near():
		"junk":
			return "E: 만물상"
		"radio":
			return "E: 광장 라디오" if Game.radio_lv > 0 else "E: 라디오 들여놓기"
		"gacha":
			return "E: 캡슐 뽑기 (%s 리얄) · 모형 %d/%d" % [Game.fmt(Game.gacha_cost()), Game.fig_kinds(), Game.FIGS.size()]
		"fw":
			return "E: 불꽃놀이" if Game.fw_t <= 0.0 else "불꽃놀이 중"
		"wish":
			return "E: 동전 던지기 (%s 리얄)" % Game.fmt(Game.wish_cost())
		"statue":
			return "E: 동상 신청소"
	return ""

func use() -> bool:
	match near():
		"junk":
			world.hud.open_shop("junk", "만물상")
			Game.sound.emit("bell")
		"radio":
			world.hud.open_shop("radio", "광장 라디오")
			Game.sound.emit("click")
		"fw":
			world.hud.open_shop("fw", "불꽃놀이")
			Game.sound.emit("click")
		"statue":
			world.hud.open_shop("statue", "동상 신청소")
			Game.sound.emit("click")
		"gacha":
			if _prize_t > 1.6:   # 앞의 캡슐이 열리는 중
				return true
			if Game.money < Game.gacha_cost():
				Game.toast.emit("돈이 모자랍니다. 캡슐 하나에 %s 리얄" % Game.fmt(Game.gacha_cost()), false)
				Game.sound.emit("full")
			else:
				Game.order("gacha")
		"wish":
			if Game.money < Game.wish_cost():
				Game.toast.emit("던질 동전이 없습니다", false)
			else:
				Game.order("wish")
		_:
			return false
	return true

func honk() -> void:   # 카트에서 X
	if _honk_t > 0.0:
		return
	_honk_t = 0.45
	Game.sound.emit("honk%d" % Game.horn)
	_answer(Game.horn, world.player.feet())
	if Net.active:
		Net.act("honk", [Game.horn, world.player.feet()])

func honk_at(h: int, at: Vector3) -> void:   # 동료의 경적
	h = clampi(h, 0, Game.HORNS.size() - 1)
	world.sfx.play_at("honk%d" % h, at, 1.0, 30.0)
	_answer(h, at)

func _answer(h: int, at: Vector3) -> void:   # 냐옹 경적에는 고양이가 대답한다
	if h != 3:
		return
	for c in world.cats.all:
		if c["node"].visible and c["node"].global_position.distance_to(at) < 70.0:
			var q: Vector3 = c["node"].global_position
			get_tree().create_timer(randf_range(0.7, 1.4)).timeout.connect(func(): world.sfx.play_at("meow%d" % (1 + randi() % 3), q, randf_range(0.9, 1.15), 14.0))
			return

# ── 짓기 ──
func _build() -> void:
	var root := Node3D.new()
	near_n.add_child(root)
	var stone: StandardMaterial3D = lk.pbr(Color(0.62, 0.55, 0.46), 0.85)
	var stone2: StandardMaterial3D = lk.pbr(Color(0.66, 0.43, 0.31), 0.85)
	var ink: StandardMaterial3D = lk.pbr(lk.INK, 0.55)
	var hv: StandardMaterial3D = lk.pbr(lk.HIVIS, 0.5)
	var cream: StandardMaterial3D = lk.pbr(Color(0.93, 0.90, 0.82), 0.6)
	var steel: StandardMaterial3D = lk.pbr(lk.STEEL, 0.3, 0.85)
	var red: StandardMaterial3D = lk.pbr(Color(0.80, 0.08, 0.06), 0.3)
	var wood: StandardMaterial3D = lk.pbr(Color(0.46, 0.29, 0.15), 0.8)
	# 바닥: 두 색 포석
	for ix in 17:
		for iz in 6:
			lk.box(root, Vector3(2.94, 0.10, 2.94), Vector3(-121.5 + ix * 3.0, 0.0, 119.5 + iz * 3.0), stone if (ix + iz) % 2 == 0 else stone2, 0.03).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 문: 기지 쪽에서 걸어오면 보인다
	for z in [119.4, 132.6]:
		lk.box(root, Vector3(0.5, 5.4, 0.5), Vector3(-71.6, 2.7, z), ink, 0.05)
		lk.ball(root, 0.34, Vector3(-71.6, 5.7, z), lk.pbr(GOLD, 0.25, 1.0))
	lk.box(root, Vector3(0.36, 1.9, 13.6), Vector3(-71.6, 5.3, 126.0), hv, 0.08)
	world.sign_text(near_n, "낭비 광장", Vector3(-71.41, 5.55, 126.0), 90.0, 0.0085, Color(1.0, 0.96, 0.86))
	world.sign_text(near_n, "환불 없음 · 쓸모 없음 · 후회 없음", Vector3(-71.41, 4.72, 126.0), 90.0, 0.0030, Color(1.0, 0.86, 0.62))
	world.sign_text(near_n, "안녕히 가세요. 지갑은 두고", Vector3(-71.79, 5.30, 126.0), -90.0, 0.0040, Color(1.0, 0.96, 0.86))
	# 전구 줄
	var bulb := StandardMaterial3D.new()
	bulb.albedo_color = Color(1.0, 0.86, 0.62)
	bulb.emission_enabled = true
	bulb.emission = Color(1.0, 0.70, 0.36)
	world.day.bulbs.append(bulb)
	var posts := [Vector3(-71.6, 5.7, 132.6), Vector3(-84.0, 5.2, 135.8), Vector3(-97.5, 5.8, 136.4), Vector3(-111.0, 5.2, 135.8), Vector3(-123.0, 5.2, 133.0)]
	for i in range(1, posts.size()):
		var a: Vector3 = posts[i - 1]
		var b: Vector3 = posts[i]
		lk.rod(root, Vector3(b.x, 0, b.z), b, 0.07, ink)
		var pr := a
		for k in range(1, 13):
			var u := k / 12.0
			var q := a.lerp(b, u) - Vector3(0, 1.0 * 4.0 * u * (1.0 - u), 0)
			lk.rod(root, pr, q, 0.012, ink)
			if k < 12:
				lk.ball(root, 0.085, q - Vector3(0, 0.09, 0), bulb).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pr = q
	for q in [Vector3(-80.0, 6.6, 125.0), Vector3(-97.5, 7.2, 122.5), Vector3(-113.0, 6.6, 125.0)]:
		var lp := SpotLight3D.new()
		lp.position = q
		lp.rotation_degrees.x = -90.0
		lp.spot_range = 16.0
		lp.spot_angle = 68.0
		lp.spot_attenuation = 0.6
		lp.light_color = Color(1.0, 0.74, 0.44)
		lp.light_specular = 0.3
		near_n.add_child(lp)
		world.day.add_light(lp, 11.0)
	_build_kiosk(root, ink, hv, cream, wood, steel, red)
	_build_gacha(root, ink, cream, red, steel)
	# 불꽃놀이 발사대
	lk.box(root, Vector3(3.0, 0.22, 1.8), Vector3(-106.0, 0.11, 126.6), wood, 0.03)
	for i in 5:
		var x := -107.1 + i * 0.55
		lk.cyl(root, 0.19, 1.35, Vector3(x, 0.86, 126.8), [red, hv, steel, red, hv][i], Vector3((i - 2) * 0.10, 1.0, 0.12), 0.19, 20)
		lk.cyl(root, 0.155, 0.02, Vector3(x + (i - 2) * 0.068, 1.545, 126.88), ink, Vector3((i - 2) * 0.10, 1.0, 0.12), -1.0, 20)
	lk.box(root, Vector3(0.9, 0.7, 0.7), Vector3(-104.0, 0.35, 126.4), wood, 0.03)
	lk.box(root, Vector3(0.7, 0.55, 0.6), Vector3(-103.9, 0.97, 126.45), wood, 0.03)
	for i in 4:
		lk.rod(root, Vector3(-104.2 + i * 0.12, 1.2, 126.4), Vector3(-104.35 + i * 0.2, 2.2, 126.5), 0.025, [red, hv, cream, red][i])
	_board(root, Vector3(-108.6, 0, 125.2), "불꽃놀이", "하늘로 보내는 돈", ink)
	_build_fountain(root, stone, steel)
	# 동상 신청소
	lk.box(root, Vector3(1.2, 1.05, 0.8), Vector3(-121.0, 0.52, 122.6), cream, 0.05)
	lk.box(root, Vector3(1.3, 0.09, 0.9), Vector3(-121.0, 1.09, 122.6), wood, 0.02)
	lk.box(root, Vector3(0.42, 0.02, 0.30), Vector3(-121.1, 1.145, 122.5), lk.pbr(Color(0.95, 0.95, 0.93), 0.7), 0.005)
	_board(root, Vector3(-122.4, 0, 122.8), "동상 신청소", "크게 될 사람", ink)
	lk.bake(root)
	_body = StaticBody3D.new()
	add_child(_body)
	for q in [[Vector3(4.6, 3.0, 2.6), Vector3(-79.0, 1.5, 126.4)], [Vector3(1.4, 2.4, 1.2), Vector3(-87.5, 1.2, 126.0)], [Vector3(6.4, 4.4, 0.9), Vector3(-87.6, 2.2, 130.6)], [Vector3(5.0, 1.8, 2.4), Vector3(-97.5, 0.9, 127.0)], [Vector3(3.4, 1.6, 2.0), Vector3(-105.6, 0.8, 126.6)], [Vector3(1.3, 1.2, 0.9), Vector3(-121.0, 0.6, 122.6)], [Vector3(0.6, 5.4, 0.6), Vector3(-71.6, 2.7, 119.4)], [Vector3(0.6, 5.4, 0.6), Vector3(-71.6, 2.7, 132.6)]]:
		_solid(q[0], q[1])
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = 2.75
	cy.height = 1.0
	cs.shape = cy
	cs.position = Vector3(-114.0, 0.5, 126.6)
	_body.add_child(cs)
	world.marker(near_n, "낭비 광장", Game.WASTE_POS + Vector3(-11.0, 9.6, 5.0))
	_statue_l = world.sign_text(near_n, "", Vector3(-121.0, 0.62, 122.19), 180.0, 0.0016, lk.INK)

func _solid(size: Vector3, at: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = at
	_body.add_child(cs)

func _board(root: Node3D, at: Vector3, a: String, b: String, m: Material) -> void:   # 세워 둔 팻말(길 쪽을 본다)
	lk.rod(root, at, at + Vector3(0, 1.9, 0), 0.045, m)
	lk.box(root, Vector3(1.75, 0.78, 0.07), at + Vector3(0, 2.0, 0), m, 0.03)
	world.sign_text(near_n, a, at + Vector3(0, 2.13, -0.045), 180.0, 0.0031, Color(1.0, 0.88, 0.62))
	world.sign_text(near_n, b, at + Vector3(0, 1.83, -0.045), 180.0, 0.0017)

func _build_kiosk(root: Node3D, ink: Material, hv: Material, cream: Material, wood: Material, steel: Material, red: Material) -> void:
	var c := Vector3(-79.0, 0, 126.0)
	lk.box(root, Vector3(4.4, 1.05, 0.7), c + Vector3(0, 0.525, -0.8), cream, 0.05)
	lk.box(root, Vector3(4.6, 0.10, 0.95), c + Vector3(0, 1.10, -0.85), wood, 0.03)
	for i in 6:
		lk.box(root, Vector3(0.34, 0.80, 0.04), c + Vector3(-1.75 + i * 0.7, 0.52, -1.16), hv if i % 2 == 0 else lk.pbr(Color(0.05, 0.36, 0.54), 0.5), 0.02)
	lk.box(root, Vector3(4.4, 2.9, 0.12), c + Vector3(0, 1.45, 1.5), wood, 0.02)
	for x in [-2.15, 2.15]:
		lk.box(root, Vector3(0.12, 3.0, 0.12), c + Vector3(x, 1.5, -1.05), ink, 0.02)
		lk.box(root, Vector3(0.10, 2.9, 2.4), c + Vector3(x, 1.45, 0.3), wood, 0.02)
	for i in 9:   # 줄무늬 차양
		var s: Node3D = lk.box(root, Vector3(0.53, 0.07, 3.4), c + Vector3(-2.12 + i * 0.53, 3.10, -0.25), hv if i % 2 == 0 else cream, 0.02)
		s.rotation.x = -0.17
		var f: Node3D = lk.cyl(root, 0.265, 0.05, c + Vector3(-2.12 + i * 0.53, 2.80, -1.94), hv if i % 2 == 0 else cream, Vector3.BACK, -1.0, 20)
		f.scale.x = 1.0
	lk.box(root, Vector3(3.2, 0.82, 0.12), c + Vector3(0, 3.72, -1.35), ink, 0.04)
	world.sign_text(near_n, "만물상", c + Vector3(0, 3.82, -1.42), 180.0, 0.0044, Color(1.0, 0.86, 0.45))
	world.sign_text(near_n, "쓸모는 팔지 않습니다", c + Vector3(0, 3.46, -1.42), 180.0, 0.0017)
	# 선반의 잡동사니
	for y in [1.15, 1.95]:
		lk.box(root, Vector3(4.1, 0.06, 0.5), c + Vector3(0, y, 1.2), steel, 0.01)
	var g: Array = [lk.capsule(), lk.lost_box(), lk.hat(3), lk.flag(), lk.hat(5)]
	for i in g.size():
		_fit(g[i], 0.62)
		var h := Node3D.new()
		h.position = c + Vector3(-1.6 + i * 0.8, 1.98, 1.15)
		h.add_child(g[i])
		root.add_child(h)
	for i in 5:   # 나팔들
		var x := -1.65 + i * 0.82
		lk.cyl(root, 0.03, 0.34, c + Vector3(x, 1.34, 1.2), steel, Vector3(0, 0.25, 1), -1.0, 12)
		lk.cyl(root, 0.17, 0.24, c + Vector3(x, 1.40, 0.98), [red, hv, steel, lk.pbr(GOLD, 0.25, 1.0), red][i], Vector3(0, 0.1, -1), 0.035, 20)
		lk.ball(root, 0.085, c + Vector3(x, 1.28, 1.38), ink)
	lk.box(root, Vector3(0.5, 0.36, 0.4), c + Vector3(1.6, 1.33, -0.8), red, 0.05)   # 금전 등록기
	lk.box(root, Vector3(0.4, 0.16, 0.05), c + Vector3(1.6, 1.56, -0.85), lk.pbr(Color(0.2, 0.9, 0.5), 0.4, 0.0, 1.6), 0.02)
	# 주인
	var kp: Node3D = lk.model("worker/worker.glb", near_n, c + Vector3(0.1, 0.02, 0.15), 0.40, 180.0)
	_keeper = kp.find_child("AnimationPlayer", true, false)
	_keeper.get_animation("Dance").loop_mode = Animation.LOOP_LINEAR
	_keeper.get_animation("Idle").loop_mode = Animation.LOOP_LINEAR
	_keeper.play("Idle")
	for mi in kp.find_children("*", "MeshInstance3D", true, false):
		for j in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(j) as StandardMaterial3D
			if m and m.resource_name == "Main":
				var q := m.duplicate() as StandardMaterial3D
				q.albedo_color = Color(0.72, 0.05, 0.25)
				mi.set_surface_override_material(j, q)

func _build_gacha(root: Node3D, ink: Material, cream: Material, red: Material, steel: Material) -> void:
	var c := Vector3(-87.5, 0, 126.0)
	lk.box(root, Vector3(1.15, 1.05, 0.95), c + Vector3(0, 0.55, 0), red, 0.08)
	lk.box(root, Vector3(1.25, 0.10, 1.05), c + Vector3(0, 1.10, 0), cream, 0.03)
	lk.box(root, Vector3(0.42, 0.30, 0.05), c + Vector3(0.22, 0.34, -0.48), ink, 0.03)
	lk.cyl(root, 0.17, 0.06, c + Vector3(-0.26, 0.66, -0.49), steel, Vector3.BACK, -1.0, 24)
	lk.box(root, Vector3(0.30, 0.07, 0.06), c + Vector3(-0.26, 0.66, -0.54), ink, 0.02)
	lk.box(root, Vector3(0.05, 0.14, 0.03), c + Vector3(-0.26, 0.92, -0.49), steel, 0.01)
	var cols := [Color(0.95, 0.25, 0.15), Color(0.10, 0.60, 0.95), Color(1.0, 0.75, 0.10), Color(0.20, 0.75, 0.35), Color(0.95, 0.45, 0.75)]
	var r := RandomNumberGenerator.new()
	r.seed = 4
	for i in 74:   # 캡슐 더미
		var v := Vector3(r.randfn(), 0, r.randfn()).normalized() * sqrt(r.randf()) * 0.52
		var y := r.randf_range(-0.46, 0.05)
		if Vector3(v.x, y, v.z).length() > 0.56:
			continue
		lk.ball(root, 0.095, c + Vector3(0, 1.74, 0) + Vector3(v.x, y, v.z), lk.pbr(cols[i % 5], 0.25) if i % 3 else cream)
	var gl := StandardMaterial3D.new()
	gl.albedo_color = Color(0.75, 0.92, 1.0, 0.13)
	gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gl.roughness = 0.03
	gl.metallic_specular = 0.9
	lk.ball(near_n, 0.68, c + Vector3(0, 1.74, 0), gl).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lk.cyl(root, 0.40, 0.14, c + Vector3(0, 2.36, 0), red, Vector3.UP, 0.22, 28)
	lk.ball(root, 0.11, c + Vector3(0, 2.50, 0), lk.pbr(GOLD, 0.25, 1.0))
	world.sign_text(near_n, "캡슐 뽑기", c + Vector3(0, 0.98, -0.50), 180.0, 0.00135, Color(1.0, 0.94, 0.75))
	# 진열장
	var s := Vector3(-87.6, 0, 130.6)
	lk.box(root, Vector3(6.3, 4.3, 0.10), s + Vector3(0, 2.15, 0.42), lk.pbr(Color(0.07, 0.17, 0.22), 0.7), 0.02)
	for x in [-3.15, 3.15]:
		lk.box(root, Vector3(0.12, 4.4, 0.9), s + Vector3(x, 2.2, 0), ink, 0.02)
	for k in 5:
		lk.box(root, Vector3(6.3, 0.09, 0.9), s + Vector3(0, 0.42 + k * 0.98, 0), ink, 0.02)
		if k > 0:
			lk.box(root, Vector3(6.1, 0.03, 0.05), s + Vector3(0, 0.36 + k * 0.98, -0.40), lk.pbr(Color(1.0, 0.86, 0.62), 0.5, 0.0, 2.2), 0.005).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lk.box(root, Vector3(6.6, 1.25, 0.16), s + Vector3(0, 5.05, 0), ink, 0.05)
	_rank_l = world.sign_text(near_n, "", s + Vector3(0, 5.25, -0.09), 180.0, 0.0036, Color(1.0, 0.82, 0.36))
	_rank2_l = world.sign_text(near_n, "", s + Vector3(0, 4.76, -0.09), 180.0, 0.0021)
	_shelf_l = world.sign_text(near_n, "", s + Vector3(0, 0.20, -0.46), 180.0, 0.0017, Color(1.0, 0.86, 0.62))
	_shelf = Node3D.new()
	_shelf.position = s
	near_n.add_child(_shelf)
	_figs.resize(Game.FIGS.size())

func _build_fountain(root: Node3D, stone: Material, steel: Material) -> void:
	var c := Vector3(-114.0, 0, 126.6)
	var tile: StandardMaterial3D = lk.pbr(Color(0.05, 0.38, 0.48), 0.3)
	lk.cyl(root, 2.7, 0.55, c + Vector3(0, 0.27, 0), stone, Vector3.UP, 2.6, 48)
	lk.torus(root, 2.28, 2.74, c + Vector3(0, 0.58, 0), lk.pbr(Color(0.80, 0.74, 0.64), 0.7), Vector3.UP, Vector3(1, 0.7, 1))
	lk.cyl(root, 2.32, 0.03, c + Vector3(0, 0.555, 0), tile, Vector3.UP, -1.0, 48)
	lk.cyl(root, 0.26, 1.6, c + Vector3(0, 1.0, 0), stone, Vector3.UP, 0.18, 24)
	lk.cyl(root, 0.20, 0.34, c + Vector3(0, 1.75, 0), stone, Vector3.UP, 0.95, 36)
	lk.cyl(root, 0.10, 0.5, c + Vector3(0, 2.05, 0), steel, Vector3.UP, 0.05, 16)
	var w := StandardMaterial3D.new()
	w.albedo_color = Color(0.45, 0.80, 0.90, 0.38)
	w.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	w.roughness = 0.04
	w.metallic_specular = 0.9
	w.normal_enabled = true
	var nt := NoiseTexture2D.new()
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	nt.as_normal_map = true
	nt.bump_strength = 3.0
	var fnl := FastNoiseLite.new()
	fnl.frequency = 0.03
	nt.noise = fnl
	w.normal_texture = nt
	w.normal_scale = 0.35
	w.uv1_triplanar = true
	w.uv1_world_triplanar = true
	w.uv1_scale = Vector3.ONE * 0.4
	for q in [[2.30, 0.72], [0.90, 1.90]]:
		lk.cyl(near_n, q[0], 0.01, c + Vector3(0, q[1], 0), w, Vector3.UP, -1.0, 48).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 2:   # 위로 솟는 물과 그릇에서 넘치는 물
		var g := GPUParticles3D.new()
		g.amount = 130 if k == 0 else 260
		g.lifetime = 0.95 if k == 0 else 0.52
		g.visibility_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
		g.position = c + Vector3(0, 2.28 if k == 0 else 1.88, 0)
		var pm := ParticleProcessMaterial.new()
		pm.gravity = Vector3(0, -9.8, 0)
		if k == 0:
			pm.direction = Vector3.UP
			pm.spread = 9.0
			pm.initial_velocity_min = 3.4
			pm.initial_velocity_max = 4.4
		else:
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
			pm.emission_ring_axis = Vector3.UP
			pm.emission_ring_radius = 0.96
			pm.emission_ring_inner_radius = 0.92
			pm.emission_ring_height = 0.0
			pm.direction = Vector3.UP
			pm.spread = 180.0
			pm.initial_velocity_min = 0.0
			pm.initial_velocity_max = 0.35
		pm.scale_min = 0.6
		pm.scale_max = 1.5
		g.process_material = pm
		var qm := QuadMesh.new()
		qm.size = Vector2(0.09, 0.16)
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.86, 0.96, 1.0, 0.65)
		m.albedo_texture = world._soft_tex()
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.roughness = 0.3
		qm.material = m
		g.draw_pass_1 = qm
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		near_n.add_child(g)
	_coins = Node3D.new()
	_coins.position = c + Vector3(0, 0.58, 0)
	near_n.add_child(_coins)
	_duck = duck()
	_duck.visible = false
	near_n.add_child(_duck)
	_board(root, Vector3(-117.2, 0, 124.2), "소원 분수", "들어준다고는 안 했음", lk.pbr(lk.INK, 0.55))

func duck() -> Node3D:   # 금색 오리
	var g := Node3D.new()
	var au: StandardMaterial3D = lk.pbr(GOLD, 0.22, 0.95, 0.06)
	lk.ball(g, 0.30, Vector3(0, 0.20, 0.02), au, Vector3(0.85, 0.72, 1.12))
	lk.ball(g, 0.17, Vector3(0, 0.52, -0.20), au)
	lk.cyl(g, 0.12, 0.22, Vector3(0, 0.38, -0.16), au, Vector3(0, 1, -0.15), 0.16, 20)
	lk.ball(g, 0.10, Vector3(0, 0.49, -0.38), lk.pbr(Color(0.95, 0.35, 0.05), 0.35), Vector3(1.0, 0.36, 1.1))
	lk.cyl(g, 0.11, 0.24, Vector3(0, 0.32, 0.34), au, Vector3(0, 0.75, 1.0), 0.01, 16)
	for s in [-1.0, 1.0]:
		lk.ball(g, 0.17, Vector3(0.22 * s, 0.24, 0.06), au, Vector3(0.45, 0.62, 1.05))
		lk.ball(g, 0.030, Vector3(0.095 * s, 0.57, -0.325), lk.pbr(Color(0.01, 0.01, 0.01), 0.1))
	lk.bake(g)
	return g

# ── 모형 ──
func fig(i: int) -> Node3D:
	var g := Node3D.new()
	match i:
		0:
			lk.cart(g)
		1:
			lk.gondola(g)
		2:
			g.add_child(lk.bot(0))
		3:
			g.add_child(lk.bot(3))
		4:
			lk.turret(g)
		5:
			lk.palm(g, Vector3.ZERO, 7.0, 3)
		6:
			lk.keg(g, Vector3.ZERO)
		7:
			g.add_child(lk.capsule())
		8:
			g.add_child(lk.lost_box())
		9:
			g.add_child(lk.jetpack())
		10, 11, 12:
			g.add_child(lk.hat([2, 4, 6][i - 10]))
		13, 14, 15, 16:
			g.add_child(lk.cat([0, 2, 1, 6][i - 13], ["sit", "loaf", "sit", "loaf"][i - 13]))
		17:   # 더 라인
			var ml: StandardMaterial3D = lk.pbr(Color(0.42, 0.52, 0.60), 0.12, 0.9)
			lk.box(g, Vector3(2.0, 0.08, 1.1), Vector3(0, 0.04, 0), lk.pbr(Color(0.80, 0.62, 0.38), 0.95), 0.02)
			for z in [-0.22, 0.22]:
				lk.box(g, Vector3(1.9, 0.95, 0.05), Vector3(0, 0.55, z), ml, 0.004)
			for k in 13:
				lk.box(g, Vector3(0.09, 0.12 + 0.24 * absf(sin(k * 2.3)), 0.2), Vector3(-0.84 + k * 0.14, 0.2, 0), lk.pbr(Color(0.25, 0.62, 0.42) if k % 3 else Color(0.9, 0.86, 0.78), 0.7), 0.01)
		18:
			var w: Node3D = lk.model("worker/worker.glb", g, Vector3.ZERO, 0.145)
			var a: AnimationPlayer = w.find_child("AnimationPlayer", true, false)
			a.play("ThumbsUp")
			a.seek(0.55, true)
			a.pause()
			return g
		19:
			g.add_child(duck())
	_fit(g, 0.66)
	return g

func _fit(n: Node3D, h: float) -> void:   # 높이 h, 폭 h*1.5 안에 들도록 줄이고 바닥에 놓는다
	for c in n.find_children("*", "", true, false):
		if c is Light3D or c is GPUParticles3D or c is Label3D:
			c.get_parent().remove_child(c)
			c.queue_free()
	var bbs: Array = []   # 람다는 밖의 값 변수를 못 바꾼다. 배열에 모은다
	var walk := func(self_: Callable, q: Node, t: Transform3D) -> void:
		for c in q.get_children():
			if not (c is Node3D):
				continue
			var t2: Transform3D = t * (c as Node3D).transform
			if c is MeshInstance3D and c.mesh and c.visible:
				bbs.append(t2 * c.mesh.get_aabb())
			self_.call(self_, c, t2)
	walk.call(walk, n, Transform3D.IDENTITY)
	if bbs.is_empty():
		return
	var bb: AABB = bbs[0]
	for b in bbs:
		bb = bb.merge(b)
	var k: float = minf(h / bb.size.y, h * 1.55 / maxf(bb.size.x, bb.size.z))
	n.scale = Vector3.ONE * k
	var c0 := bb.get_center()
	n.position = Vector3(-c0.x * k, -bb.position.y * k, -c0.z * k)

func _fill_shelf() -> void:
	_fig_n = Game.fig_kinds()
	for i in Game.FIGS.size():
		var have: bool = Game.figs[i] > 0
		var tag := "%d" % (1 if have else 0)
		if _figs[i] != null and _figs[i].get_meta("have") == tag:
			continue
		if _figs[i] != null:
			_figs[i].queue_free()
		var h := Node3D.new()
		h.set_meta("have", tag)
		h.position = Vector3(2.44 - (i % 5) * 1.22, 0.47 + (3 - i / 5) * 0.98, 0.0)
		_shelf.add_child(h)
		_figs[i] = h
		if have:
			var turn := Node3D.new()
			turn.rotation.y = 0.35 if i in [13, 14, 15, 16, 19] else PI + 0.5   # 길 쪽을 비스듬히 본다
			turn.add_child(fig(i))
			h.add_child(turn)
			for m in h.find_children("*", "GeometryInstance3D", true, false):
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				m.visibility_range_end = 60.0
			world.sign_text(h, Game.FIGS[i][0], Vector3(0, -0.045, -0.455), 180.0, 0.00082, Color(0.9, 0.93, 0.95))
		else:
			world.sign_text(h, "?", Vector3(0, 0.36, 0.30), 180.0, 0.0034, Color(0.16, 0.28, 0.34))
	_shelf_l.text = "모형 도감 %d / %d" % [_fig_n, Game.FIGS.size()]

func _got_fig(i: int, fresh: bool) -> void:
	Game.sound.emit("gacha")
	Game.toast.emit(("새 모형: %s (%d/%d)" if fresh else "%s, 이미 있는 모형입니다 (%d/%d)") % [Game.FIGS[i][0], maxi(Game.fig_kinds(), 1), Game.FIGS.size()], fresh)
	if fresh:
		get_tree().create_timer(0.45).timeout.connect(func(): Game.sound.emit("find"))
	if _prize:
		_prize.queue_free()
	_prize = Node3D.new()
	_prize.position = Vector3(-87.5, 1.35, 124.95)
	_prize.add_child(fig(i))
	near_n.add_child(_prize)
	_prize_t = 2.4

func _wished(n: int) -> void:
	var p = world.player
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.06
	cm.bottom_radius = 0.06
	cm.height = 0.014
	m.mesh = cm
	m.material_override = lk.pbr(GOLD, 0.25, 1.0)
	near_n.add_child(m)
	var a := randf() * TAU
	_drops.append([m, p.cam.global_position + p.cam.global_basis * Vector3(0.2, -0.25, -0.4), Vector3(-114.0 + cos(a) * randf_range(0.6, 1.9), 0.72, 126.6 + sin(a) * randf_range(0.6, 1.9)), 0.0])
	Game.sound.emit("plop")
	var t: String = Game.WISHES[randi() % Game.WISHES.size()]
	if n == Game.WISH_DUCK:
		t = "분수에서 금색 오리가 떠올랐습니다. 아무 능력도 없습니다"
		get_tree().create_timer(0.7).timeout.connect(func(): Game.sound.emit("find"))
	Game.toast.emit(t, n == Game.WISH_DUCK)

# ── 라디오 ──
func _build_radio() -> void:
	_radio_lv = Game.radio_lv
	if _radio:
		_radio.queue_free()
	_cones.clear()
	_bars.clear()
	_radio = Node3D.new()
	_radio.position = Vector3(-97.5, 0, 127.0)
	near_n.add_child(_radio)
	var g := Node3D.new()
	_radio.add_child(g)
	var au: StandardMaterial3D = lk.pbr(GOLD, 0.22, 1.0, 0.04)
	var gold: bool = _radio_lv >= 3
	var ink: StandardMaterial3D = lk.pbr(lk.INK, 0.45)
	var wood: StandardMaterial3D = au if gold else lk.pbr(Color(0.40, 0.21, 0.09), 0.45)
	var cream: StandardMaterial3D = lk.pbr(Color(0.92, 0.86, 0.72), 0.5)
	var cab: StandardMaterial3D = au if gold else lk.pbr(Color(0.09, 0.10, 0.11), 0.6)
	lk.box(g, Vector3(4.8, 0.9, 2.2), Vector3(0, 0.45, 0), lk.pbr(Color(0.62, 0.55, 0.46), 0.85), 0.08)
	lk.box(g, Vector3(4.4, 0.12, 1.9), Vector3(0, 0.96, 0), lk.pbr(Color(0.74, 0.40, 0.24), 0.8), 0.03)
	if _radio_lv == 0:
		lk.box(g, Vector3(1.7, 0.62, 0.06), Vector3(0, 1.45, 0), ink, 0.02)
		lk.rod(g, Vector3(0, 1.0, 0.05), Vector3(0, 1.4, 0.05), 0.04, ink)
		world.sign_text(_radio, "라디오 놓을 자리", Vector3(0, 1.45, -0.04), 180.0, 0.0022, Color(1.0, 0.88, 0.62))
		lk.bake(g)
		return
	# 몸통. 앞(-Z)이 길 쪽
	var y := 1.02
	lk.box(g, Vector3(2.3, 1.35, 0.85), Vector3(0, y + 0.68, 0), wood, 0.12)
	lk.box(g, Vector3(2.08, 1.13, 0.05), Vector3(0, y + 0.68, -0.42), cream, 0.05)
	lk.torus(g, 0.40, 0.48, Vector3(0.52, y + 0.62, -0.45), au, Vector3.BACK)
	lk.cyl(g, 0.42, 0.04, Vector3(0.52, y + 0.62, -0.44), ink, Vector3.BACK, -1.0, 32)
	for i in 6:
		lk.box(g, Vector3(sqrt(maxf(0.01, 0.17 - pow(-0.33 + i * 0.13, 2.0))) * 2.0, 0.028, 0.03), Vector3(0.52, y + 0.29 + i * 0.13, -0.47), au, 0.005)
	lk.box(g, Vector3(0.96, 0.34, 0.04), Vector3(-0.50, y + 0.94, -0.45), lk.pbr(Color(1.0, 0.72, 0.30), 0.4, 0.0, 1.5), 0.02)
	lk.box(g, Vector3(0.02, 0.30, 0.03), Vector3(-0.40, y + 0.94, -0.48), lk.pbr(Color(0.9, 0.05, 0.02), 0.4), 0.004)
	for i in 9:
		lk.box(g, Vector3(0.012, 0.10 if i % 2 else 0.16, 0.02), Vector3(-0.90 + i * 0.10, y + 0.85, -0.475), ink, 0.002)
	for x in [-0.78, -0.24]:
		lk.cyl(g, 0.15, 0.12, Vector3(x, y + 0.42, -0.49), au, Vector3.BACK, 0.13, 28)
		lk.box(g, Vector3(0.03, 0.13, 0.03), Vector3(x, y + 0.47, -0.56), ink, 0.005)
	for x in [-0.8, 0.8]:
		lk.rod(g, Vector3(x, y + 1.3, 0), Vector3(x, y + 1.62, 0), 0.05, au)
	lk.rod(g, Vector3(-0.8, y + 1.62, 0), Vector3(0.8, y + 1.62, 0), 0.06, ink)
	lk.rod(g, Vector3(-0.95, y + 1.3, 0.2), Vector3(-1.75, y + 3.4, 0.3), 0.022, lk.pbr(lk.STEEL, 0.2, 1.0))
	lk.ball(g, 0.05, Vector3(-1.75, y + 3.4, 0.3), au)
	if _radio_lv >= 2:   # 스피커 벽
		for s in [-1.0, 1.0]:
			for k in 3:
				var q := Vector3(2.15 * s, y - 0.0 + k * 1.52 + 0.75, 0.10)
				lk.box(g, Vector3(1.55, 1.46, 1.15), q, cab, 0.07)
				var big: float = 0.52 if k < 2 else 0.30
				for d in ([Vector3.ZERO] if k < 2 else [Vector3(-0.34, 0, 0), Vector3(0.34, 0, 0)]):
					lk.torus(g, big * 0.92, big * 1.16, q + d + Vector3(0, 0, -0.58), au if gold else lk.pbr(lk.STEEL, 0.3, 0.9), Vector3.BACK)
					var cn := Node3D.new()
					cn.position = q + d + Vector3(0, 0, -0.56)
					_radio.add_child(cn)
					lk.cyl(cn, big * 0.42, 0.10, Vector3(0, 0, 0), lk.pbr(Color(0.16, 0.17, 0.18), 0.7), Vector3.BACK, big * 0.96, 28)
					lk.ball(cn, big * 0.40, Vector3(0, 0, 0.02), au if gold else ink, Vector3(1, 1, 0.5))
					_cones.append(cn)
	for i in 12:   # 소리 막대
		var b: Node3D = lk.box(_radio, Vector3(0.075, 0.20, 0.03), Vector3(-0.92 + i * 0.082, y + 1.18, -0.46), lk.pbr(Color(0.15, 0.95, 0.55), 0.4, 0.0, 2.0) if i < 8 else lk.pbr(Color(1.0, 0.45, 0.10), 0.4, 0.0, 2.0), 0.004)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bars.append(b)
	lk.box(g, Vector3(4.2, 0.60, 0.06), Vector3(0, 0.46, -1.12), ink, 0.03)
	_st_l = world.sign_text(_radio, "", Vector3(0, 0.58, -1.16), 180.0, 0.0023, Color(1.0, 0.80, 0.42))
	_now_l = world.sign_text(_radio, "", Vector3(0, 0.30, -1.16), 180.0, 0.00155, Color(0.75, 0.95, 1.0))
	_now_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_now_l.line_spacing = -24.0
	lk.bake(g)

# ── 바람 인형 ──
func _dancer(i: int) -> Node3D:
	var g := Node3D.new()
	g.position = DANCE_AT[i]
	g.rotation.y = sin(i * 1.7) * 0.4
	near_n.add_child(g)
	var ink: StandardMaterial3D = lk.pbr(lk.INK, 0.5)
	lk.box(g, Vector3(1.0, 0.5, 1.0), Vector3(0, 0.25, 0), ink, 0.06)
	lk.cyl(g, 0.42, 0.14, Vector3(0, 0.55, 0), lk.pbr(lk.HIVIS, 0.5), Vector3.UP, -1.0, 24)
	var mi := MeshInstance3D.new()
	mi.mesh = _dancer_mesh()
	mi.position.y = 0.55
	mi.extra_cull_margin = 6.0
	var m := ShaderMaterial.new()
	m.shader = DANCER
	m.set_shader_parameter("base", DANCE_C[i][0])
	m.set_shader_parameter("trim", DANCE_C[i][1])
	m.set_shader_parameter("seed", i * 1.9 + 0.4)
	m.set_shader_parameter("tall", 6.4)
	mi.material_override = m
	g.add_child(mi)
	g.set_meta("m", m)
	return g

var _dm: ArrayMesh
func _dancer_mesh() -> ArrayMesh:
	if _dm:
		return _dm
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 18
	var v := func(p: Vector3, nm: Vector3, uv: Vector2, c: Color, u2: Vector2):
		st.set_normal(nm)
		st.set_uv(uv)
		st.set_color(c)
		st.set_uv2(u2)
		st.add_vertex(p)
	var ring := func(a: Array, b: Array):   # 두 고리를 잇는다
		for i in n:
			for q in [a[i], b[i], b[i + 1], a[i], b[i + 1], a[i + 1]]:
				v.callv(q)
	var tall := 6.4
	var pr: Array = []
	for k in 33:
		var y := tall * k / 32.0
		var r := 0.36 + 0.05 * sin(y * 1.2) + (0.07 if y > tall * 0.78 else 0.0)
		var rr: Array = []
		for i in n + 1:
			var a := TAU * i / n
			var o := Vector3(sin(a), 0, cos(a))
			rr.append([o * r + Vector3(0, y, 0), o, Vector2(float(i) / n, y / tall), Color(0, 0, 0), Vector2.ZERO])
		if k > 0:
			ring.call(pr, rr)
		pr = rr
	for s in [-1.0, 1.0]:   # 팔
		pr = []
		for k in 13:
			var u := k / 12.0
			var r := lerpf(0.19, 0.13, u)
			var rr: Array = []
			for i in n + 1:
				var a := TAU * i / n
				var o := Vector3(0, cos(a), sin(a))
				rr.append([Vector3(s * (0.24 + u * 2.0), 0, 0) + o * r, o, Vector2(0, -1), Color(1, 0, 0), Vector2(u, s)])
			if k > 0:
				ring.call(pr, rr)
			pr = rr
		for j in 5:   # 손가락 술
			var a := -0.7 + j * 0.35
			var o := Vector3(0, sin(a), cos(a)) * 0.05
			var b0 := Vector3(s * 2.24, 0, 0)
			for q in [[b0 + Vector3(0, 0.10, 0) + o, 1.0], [b0 + Vector3(0, -0.10, 0) + o, 1.0], [b0 + Vector3(s * 0.55, sin(a) * 0.35, sin(a * 2.0) * 0.25), 1.28]]:
				v.call(q[0], Vector3(0, 0, -1), Vector2(0, -1), Color(1, 1, 0), Vector2(q[1], s))
	for j in 9:   # 머리 술
		var a := TAU * j / 9.0
		var o := Vector3(sin(a), 0, cos(a))
		var t := Vector3(cos(a), 0, -sin(a)) * 0.13
		for q in [o * 0.38 + t + Vector3(0, tall - 0.02, 0), o * 0.38 - t + Vector3(0, tall - 0.02, 0), o * 0.50 + Vector3(0, tall + 0.95, 0)]:
			v.call(q, o, Vector2(0, 1), Color(0, 1, 0), Vector2.ZERO)
	_dm = st.commit()
	return _dm

# ── 동상 ──
func _build_statue(grow: bool) -> void:
	var was: float = Game.STATUE_H[_statue_n - 1] if _statue_n > 0 else 0.2
	_statue_n = Game.statue
	if _statue:
		_statue.queue_free()
		_statue = null
	_statue_l.text = "지금 높이 %s m" % Game.num(Game.STATUE_H[_statue_n - 1]) if _statue_n > 0 else "첫 삽을 기다립니다"
	if _statue_n < 1:
		return
	var h: float = Game.STATUE_H[_statue_n - 1]
	var au: StandardMaterial3D = lk.pbr(Color(0.96, 0.68, 0.20), 0.58, 0.62)   # 이만한 크기에서 번쩍이면 눈이 부시다
	_statue = Node3D.new()
	_statue.position = statue_pos(h)
	_statue.rotation.y = PI + clampf(h / 600.0, 0.0, 1.0) * -0.5   # 벽과 기지를 바라본다
	add_child(_statue)
	var s := h / 1.8
	var pl := Node3D.new()
	_statue.add_child(pl)
	lk.box(pl, Vector3(1.5, 0.10, 1.4) * s, Vector3(0, 0.02 * s, 0), lk.pbr(Color(0.62, 0.55, 0.46), 0.8), 0.02 * s)
	lk.box(pl, Vector3(1.2, 0.16, 1.1) * s, Vector3(0, 0.12 * s, 0), lk.pbr(Color(0.20, 0.16, 0.14), 0.35), 0.02 * s)
	lk.box(pl, Vector3(0.62, 0.09, 0.02) * s, Vector3(0, 0.125 * s, 0.553 * s), au, 0.005 * s)
	world.sign_text(pl, "이 구역의 유리창 닦이", Vector3(0, 0.125, 0.5655) * s, 0.0, 0.00038 * s, Color(0.10, 0.07, 0.03))
	var bd: Node3D = lk.model("worker/worker.glb", _statue, Vector3(0, 0.20 * s, 0), 0.40 * s)
	for m in bd.find_children("*", "MeshInstance3D", true, false):
		m.material_override = au
	var an: AnimationPlayer = bd.find_child("AnimationPlayer", true, false)
	an.play("ThumbsUp")
	an.seek(0.55, true)
	an.pause()
	var cs := StaticBody3D.new()
	var sh := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(1.5, 0.24, 1.4) * s
	sh.shape = bx
	sh.position.y = 0.09 * s
	cs.add_child(sh)
	_statue.add_child(cs)
	if grow:
		_statue.scale = Vector3.ONE * maxf(0.02, was / h)
		var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_statue, "scale", Vector3.ONE, 2.2)
		if world.player.feet().distance_to(_statue.position) < 900.0:
			Game.sound.emit("thud")
			Game.sound.emit("open")

static func statue_pos(h: float) -> Vector3:   # 클수록 벽과 광장에서 멀리
	return Vector3(-125.5 - h * 0.42, 0.0, 126.0 + h * 0.62)

# ── 매 프레임 ──
func _process(raw: float) -> void:
	var dt := minf(raw, 0.1)
	_t += dt
	_honk_t = maxf(0.0, _honk_t - dt)
	if Game.statue != _statue_n:
		_build_statue(_statue_n >= 0 and Game.statue > _statue_n and not Game.idle)
	var f: Vector3 = world.focus()
	var d := Vector2(f.x - Game.WASTE_POS.x, f.z - Game.WASTE_POS.z).length()
	near_n.visible = d < SHOW
	if not near_n.visible:
		return
	if Game.radio_lv != _radio_lv:
		_build_radio()
	if Game.fig_kinds() != _fig_n:
		_fill_shelf()
	while _dance.size() < Game.dancers:
		_dance.append(_dancer(_dance.size()))
	while _dance.size() > Game.dancers:
		_dance.pop_back().queue_free()
	var rd = world.radio
	var on: bool = rd.tower["on"]
	var bt: float = rd.beat if on else 0.0
	for g in _dance:
		(g.get_meta("m") as ShaderMaterial).set_shader_parameter("beat", bt)
	for i in _cones.size():
		_cones[i].scale = Vector3.ONE * (1.0 + 0.10 * bt)
	for i in _bars.size():
		_bars[i].scale.y = lerpf(_bars[i].scale.y, 0.12 + (bt * (0.6 + 0.9 * absf(sin(_t * (5.0 + i * 1.7) + i))) if on else 0.0), minf(1.0, dt * 16.0))
	if _radio_lv > 0:
		var s: Dictionary = rd._cur(rd.tower)
		_st_l.text = s["name"] if not s.is_empty() else "꺼짐"
		_now_l.text = rd.tower.get("now", "") if not s.is_empty() else "꺼져 있습니다"
		_now_l.pixel_size = 0.00155 if _now_l.text.length() < 20 else 0.00108   # 진행자 말은 길다
		_now_l.width = 3.95 / _now_l.pixel_size
	_rank_l.text = Game.WASTE_RANK[Game.waste_rank()][1]
	_rank2_l.text = "지금까지 낭비한 돈 %s 리얄" % Game.fmt(floor(Game.wasted))
	var k := "Dance" if on else "Idle"
	if _keeper.current_animation != k:
		_keeper.play(k, 0.3)
	# 분수
	if _coin_n != mini(Game.wishes, 60):
		_coin_n = mini(Game.wishes, 60)
		for i in range(_coins.get_child_count(), _coin_n):
			var a := i * 2.39996
			lk.cyl(_coins, 0.06, 0.014, Vector3(cos(a), 0, sin(a)) * (0.45 + 1.7 * sqrt(i / 60.0)), lk.pbr(GOLD, 0.25, 1.0), Vector3(sin(i) * 0.2, 1, cos(i) * 0.2), -1.0, 12).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in range(_coin_n, _coins.get_child_count()):
			_coins.get_child(i).queue_free()
	_duck.visible = Game.wishes >= Game.WISH_DUCK
	if _duck.visible:
		var a := _t * 0.32
		_duck.position = Vector3(-114.0 + cos(a) * 1.55, 0.66 + 0.02 * sin(_t * 2.2), 126.6 + sin(a) * 1.55)
		_duck.rotation = Vector3(0.05 * sin(_t * 2.2), -a + PI, 0.05 * sin(_t * 1.7))
	for i in range(_drops.size() - 1, -1, -1):
		var q: Array = _drops[i]
		q[3] += dt / 0.45
		q[0].global_position = (q[1] as Vector3).lerp(q[2], q[3]) + Vector3(0, 1.1 * 4.0 * q[3] * (1.0 - q[3]), 0)
		q[0].rotation = Vector3(q[3] * 14.0, 0, q[3] * 9.0)
		if q[3] >= 1.0:
			q[0].queue_free()
			_drops.remove_at(i)
	# 뽑은 모형을 잠깐 보여 준다
	if _prize_t > 0.0:
		_prize_t -= dt
		var u := 2.4 - _prize_t
		_prize.rotation.y += dt * 3.2
		_prize.position.y = 1.05 + 0.35 * smoothstep(0.0, 0.5, u)
		_prize.scale = Vector3.ONE * (0.9 * smoothstep(0.0, 0.35, u) * smoothstep(0.0, 0.3, _prize_t) + 0.001)
		if _prize_t <= 0.0:
			_prize.queue_free()
			_prize = null
	_note(dt, on, rd)

func _note(dt: float, on: bool, rd) -> void:   # 음표: 광장 라디오와 라디오를 켠 동료 위로
	_note_t -= dt
	if _note_t <= 0.0:
		_note_t = 0.42
		var src: Array = []
		if on and rd.tower["p"].playing:
			src.append(Vector3(-97.5 + randf_range(-1.2, 1.2), 2.6, 126.2))
		if not src.is_empty() and _notes.size() < 24:
			var l := Label3D.new()
			l.text = "♪"
			l.font = world.font_bold
			l.font_size = 96
			l.pixel_size = 0.0042
			l.modulate = [Color(1.0, 0.78, 0.25), Color(0.40, 0.90, 1.0), Color(1.0, 0.50, 0.62)][randi() % 3]
			l.outline_size = 14
			l.outline_modulate = Color(lk.INK, 0.8)
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.position = src[randi() % src.size()]
			near_n.add_child(l)
			_notes.append([l, 0.0, randf_range(-0.6, 0.6)])
	for i in range(_notes.size() - 1, -1, -1):
		var q: Array = _notes[i]
		q[1] += dt / 2.2
		q[0].position += Vector3(sin(q[1] * 7.0 + q[2] * 9.0) * 0.5 + q[2] * 0.5, 0.95, -0.25) * dt
		q[0].modulate.a = smoothstep(1.0, 0.6, q[1])
		q[0].outline_modulate.a = 0.8 * q[0].modulate.a
		if q[1] >= 1.0:
			q[0].queue_free()
			_notes.remove_at(i)
