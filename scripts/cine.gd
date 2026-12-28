extends Node3D
## 장면 연출: 도입 영상(멀리서 → 벽을 따라 질주 → 작업자 → 눈 속으로), 열차 타기, 초대형 장비 구경, 시작 화면 배경.
## 연출 중에는 world가 사람 대신 focus를 따라다닌다. Space·E·클릭·Ⓐ로 넘긴다.

const FZ := 100.0
var world: Node
var lk: RefCounted
var cam: Camera3D
var kind := ""                 # "" 이면 연출 중이 아니다
var t := 0.0
var focus := Vector3.ZERO
var fast := false              # 빠르게 지나가는 중: 도시와 창틀을 새로 채우지 않는다
var layer: CanvasLayer
var bars: Array = []
var veil: ColorRect
var streak: ColorRect
var big_l: Label
var sub_l: Label
var skip_l: Label
var _run := {}                 # 구경하는 초대형 장비
var _car: Node3D
var _ride := {}
var _end := Callable()
var _skip := false
var _said := -1
var slot := 0                   # 함께 시작할 때 몇 번째 사람인가

func _ready() -> void:
	lk = world.lk
	cam = Camera3D.new()
	cam.far = 170000.0
	cam.near = 0.05
	cam.cull_mask = 1 | 2
	add_child(cam)
	layer = CanvasLayer.new()
	layer.layer = 3
	layer.visible = false
	add_child(layer)
	streak = ColorRect.new()   # 속도선
	streak.set_anchors_preset(Control.PRESET_FULL_RECT)
	streak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = "shader_type canvas_item;\nuniform float k = 0.0; uniform vec2 c = vec2(0.5);\nfloat h(float p){ return fract(sin(p * 127.1) * 43758.5453); }\nvoid fragment(){ vec2 d = UV - c; d.x *= 1.78; float r = length(d); float a = atan(d.y, d.x); float u = a * 38.0; float id = floor(u); float s = step(0.74, h(id)) * smoothstep(0.5, 0.1, abs(fract(u) - 0.5) * (1.0 + 3.0 * h(id + 3.0))) * smoothstep(0.42, 1.05, r + 0.25 * sin(TIME * 21.0 + h(id + 7.0) * 40.0)); COLOR = vec4(1.0, 0.97, 0.90, s * k * 0.42); }"
	streak.material = sm
	layer.add_child(streak)
	for i in 2:
		var b := ColorRect.new()
		b.color = Color.BLACK
		b.set_anchors_preset(Control.PRESET_TOP_WIDE if i == 0 else Control.PRESET_BOTTOM_WIDE)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(b)
		bars.append(b)
	big_l = _lab(54)
	_dock(big_l, -262, -186)
	sub_l = _lab(22)
	_dock(sub_l, -182, -144)
	skip_l = _lab(15)
	_dock(skip_l, -46, -20)
	skip_l.offset_right = -30
	skip_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip_l.modulate.a = 0.7
	veil = ColorRect.new()
	veil.color = Color(0, 0, 0, 0)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(veil)

func _lab(sz: int) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", world.font_bold)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_constant_override("outline_size", 12)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	layer.add_child(l)
	return l

func _caps(high: bool) -> void:   # 글을 화면 위쪽에 둘지 아래쪽에 둘지(사람이 아래에 있으면 위로)
	var h: float = get_viewport().get_visible_rect().size.y
	_dock(big_l, -h * 0.80 if high else -262.0, -h * 0.80 + 76.0 if high else -186.0)
	_dock(sub_l, -h * 0.80 + 80.0 if high else -182.0, -h * 0.80 + 118.0 if high else -144.0)

func _dock(l: Label, a: float, b: float) -> void:   # 화면 아래쪽 가로 전체에 붙인다
	l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_left = 0
	l.offset_right = 0
	l.offset_top = a
	l.offset_bottom = b

func on() -> bool:
	return kind != ""

func _begin(k: String, skippable := true) -> void:
	kind = k
	t = 0.0
	_skip = false
	_said = -1
	layer.visible = true
	big_l.text = ""
	sub_l.text = ""
	skip_l.text = Keys.hint("Space: 건너뛰기") if skippable else ""
	_streak(0.0)
	_caps(false)
	cam.near = 0.05
	veil.color = Color(0, 0, 0, 0)
	cam.make_current()
	world.hud.close_all()
	world.hud.visible = false
	world.player.frozen = true
	world.player.rig.show_head(true)

func stop() -> void:
	if kind == "":
		return
	kind = ""
	fast = false
	layer.visible = false
	_run = {}
	if _car:
		_car.visible = false
	world.fog_k = 1.0
	world.player.frozen = false
	world.player.rig.show_head(false)
	world.player.cam.make_current()
	world.hud.visible = true
	var e := _end
	_end = Callable()
	if e.is_valid():
		e.call()

func _unhandled_input(e: InputEvent) -> void:
	if kind == "" or kind == "title" or t < 0.4:
		return
	if kind == "intro" and t > INTRO[4]:
		return
	if (e is InputEventMouseButton and e.pressed) or e.is_action_pressed("jump") or e.is_action_pressed("interact") or e.is_action_pressed("ui_accept") or e.is_action_pressed("ui_cancel"):
		_skip = true
		get_viewport().set_input_as_handled()

func _streak(k: float) -> void:
	streak.visible = k > 0.01
	(streak.material as ShaderMaterial).set_shader_parameter("k", k)

func _bars(k: float) -> void:
	var h: float = get_viewport().get_visible_rect().size.y * 0.105 * k
	bars[0].offset_bottom = h
	bars[1].offset_top = -h

func _say(i: int, a: String, b := "") -> void:
	if _said != i:
		_said = i
		big_l.text = a
		sub_l.text = b

func _look(p: Vector3, q: Vector3, fov: float, roll := 0.0) -> void:
	var b := Basis.looking_at(q - p, Vector3.UP)
	cam.global_transform = Transform3D(b * Basis(Vector3.BACK, roll), p)
	cam.fov = fov

static func _io(k: float) -> float:   # 천천히 → 빠르게 → 천천히
	k = clampf(k, 0.0, 1.0)
	return k * k * k * (k * (k * 6.0 - 15.0) + 10.0)

# ── 시작 화면 배경: 기지 위 하늘에서 벽을 천천히 훑는다 ──
func title() -> void:
	_begin("title", false)

# ── 도입 영상 ──
const INTRO := [3.6, 9.4, 12.0, 14.1, 16.0, 17.0]   # 바다 위 / 질주 끝 / 거대한 벽 아래 / 등 뒤로 / 손짓 / 눈 속으로
func intro(done := Callable()) -> void:
	_begin("intro")
	_end = done
	var p = world.player
	p._set_mode(0)
	p.global_position = Game.START + Vector3(slot * 1.7, 0, 0)
	p.side = 1
	p.yaw = 0.0
	p.pitch = 0.0
	_sun(8.6)
	Game.sound.emit("intro")

func _sun(h: float) -> void:   # 장면에 맞춰 하루를 빨리 돌린다(방장이나 혼자일 때만)
	if not Net.client:
		Game.tod = fposmod(h, 24.0)
	world.day.apply()

func _intro(dt: float) -> void:
	var me: Vector3 = world.player.global_position
	var head := me + Vector3(0, 1.5, 0)
	var X0: float = Game.X0
	_bars(minf(1.0, t * 1.2) * (1.0 - smoothstep(INTRO[4], INTRO[5], t)))
	veil.color = Color(0, 0, 0, 1.0 - smoothstep(0.0, 1.0, t))
	cam.near = 2.0 if t < INTRO[1] else 0.05
	_caps(t >= INTRO[1])
	var a0 := Vector3(X0 + 6100.0, 2700.0, 3500.0)
	var a1 := Vector3(X0 + 5200.0, 2150.0, 2900.0)
	var qa := Vector3(X0 + 900.0, 0.0, -300.0)
	var c0 := Vector3(me.x - 74.0, 7.0, FZ + 196.0)   # 거대한 벽 아래: 사람은 점 하나
	var c1 := Vector3(me.x - 34.0, 4.2, FZ + 92.0)
	var up_a := me + Vector3(0, 58.0, 0)              # 벽 위쪽을 봐야 화면이 유리로 가득 찬다
	var up_b := me + Vector3(0, 21.0, 0)
	if t < INTRO[0]:
		var k: float = t / INTRO[0]
		world.fog_k = 0.10
		_sun(8.6 + 0.5 * k)
		_look(a0.lerp(a1, k), qa + Vector3(500.0 * k, 0, 0), 52.0)
		fast = true
		focus = Vector3(cam.global_position.x, 0.0, 200.0)
		if t > 0.7:
			_say(0, "더 라인", "길이 170 km · 높이 500 m · 유리 1억 7천만 m²")
	elif t < INTRO[1]:   # 벽을 따라 85 km를 질주한다. 그 사이 하루가 지나 새벽이 된다
		var k: float = (t - INTRO[0]) / (INTRO[1] - INTRO[0])
		var e := pow(_io(k), 1.25)
		var x := lerpf(a1.x, c0.x, e)
		var d := smoothstep(0.0, 0.36, k)
		var up := smoothstep(0.78, 1.0, k)
		var y := lerpf(lerpf(a1.y, 250.0, d), c0.y, up)
		var z := lerpf(lerpf(a1.z, 330.0, d), c0.z, up)
		var p := Vector3(x, y, z)
		var q := qa.lerp(p + Vector3(900.0, -60.0, -350.0), smoothstep(0.0, 0.30, k)).lerp(up_a, smoothstep(0.82, 1.0, k))
		var v := sin(PI * k)
		world.fog_k = lerpf(0.10, 0.75, d)
		_sun(lerpf(9.1, 24.0 + 5.75, smoothstep(0.18, 0.92, k)))
		_look(p, q, 52.0 + 34.0 * v, -0.10 * v)
		_streak(smoothstep(0.35, 0.85, v))
		fast = k < 0.93
		focus = Vector3(x, 0.0, 200.0)
		_said = 1
		big_l.text = "%.1f km" % Game.km(x)
		sub_l.text = "서쪽 끝에서" if Game.km(x) < 60.0 else "작업 구역까지"
	elif t < INTRO[2]:   # 해 뜨기 직전, 화면을 다 채운 검은 벽과 사람 하나
		var k: float = (t - INTRO[1]) / (INTRO[2] - INTRO[1])
		_streak(0.0)
		fast = false
		focus = me
		world.fog_k = 0.75
		_sun(lerpf(5.75, 6.15, k))
		_look(c0.lerp(c1, k * k * (3.0 - 2.0 * k)), up_a.lerp(up_b, k), lerpf(52.0, 46.0, k), 0.03)
		var n: int = Net.peers.size() if Net.active else 1
		_say(2, "작업 인원 %d명" % n, "준비물: 걸레 %d장" % n)
	elif t < INTRO[3]:   # 해가 벽을 훑고 올라오는 동안 등 뒤까지 파고든다
		var k := _io((t - INTRO[2]) / (INTRO[3] - INTRO[2]))
		focus = me
		world.fog_k = lerpf(0.75, 1.0, k)
		_sun(lerpf(6.15, 7.5, k))
		_look(c1.lerp(me + Vector3(1.5, 1.35, 4.6), k), up_b.lerp(head + Vector3(0, 0.25, 0), minf(1.0, k * 1.25)), lerpf(46.0, 52.0, k), 0.03 * (1.0 - k))
		_streak(0.6 * sin(PI * clampf(k, 0.0, 1.0)))
		if k > 0.4:
			_say(3, "")
	elif t < INTRO[4]:
		var k: float = (t - INTRO[3]) / (INTRO[4] - INTRO[3])
		focus = me
		_streak(0.0)
		world.fog_k = 1.0
		_sun(7.5)
		world.player.wave = 0.4
		var an := lerpf(0.31, -0.10, _io(k))
		_look(me + Vector3(sin(an) * 4.84, lerpf(1.35, 1.15, k), cos(an) * 4.84), head + Vector3(0, lerpf(0.25, 0.7, k), 0), 52.0)
		_say(4, "", "신입, 여기부터입니다")
	elif t < INTRO[5]:   # 머리 뒤에서 눈 속으로
		var k := _io((t - INTRO[4]) / (INTRO[5] - INTRO[4]))
		focus = me
		_say(5, "")
		world.player.pitch = 0.62
		var e: Transform3D = world.player.view()
		var from := me + Vector3(sin(-0.10) * 4.84, 1.15, cos(-0.10) * 4.84)
		var fb := Basis.looking_at(head + Vector3(0, 0.7, 0) - from, Vector3.UP)
		cam.global_transform = Transform3D(Basis(fb.get_rotation_quaternion().slerp(e.basis.get_rotation_quaternion(), k)), from.lerp(e.origin, k))
		cam.fov = lerpf(52.0, Game.fov, k)
		world.player.rig.show_head(k < 0.80)
	else:
		_finish_intro()
		return
	if _skip:
		_finish_intro()

func _finish_intro() -> void:
	var p = world.player
	_streak(0.0)
	_sun(7.5)
	p.wave = 0.0
	p.pitch = 0.62
	p.look_down = 1.0   # 벽을 올려다본 채로 시작해 천천히 눈높이로 내려온다
	stop()
	world.hud.fade_in()

# ── 열차: 도시 위 고가 철길을 달린다. 먼 거리는 터널 빛으로 건너뛴다 ──
func ride(from: int, to: int, done: Callable) -> void:
	_begin("ride")
	_end = done
	var x0: float = clampf(Game.st_x(from), Game.X0 + 400.0, Game.X1 - 400.0)
	var x1: float = clampf(Game.st_x(to), Game.X0 + 400.0, Game.X1 - 400.0)
	_ride = {"a": x0, "b": x1, "dir": signf(x1 - x0), "to": to, "km": absf(x1 - x0) / 1000.0}
	if _car == null:
		_build_car()
	_car.visible = true
	Game.sound.emit("train")

func _build_car() -> void:
	_car = Node3D.new()
	add_child(_car)
	var wh: StandardMaterial3D = lk.pbr(Color(0.86, 0.87, 0.86), 0.45)
	var gy: StandardMaterial3D = lk.pbr(Color(0.24, 0.27, 0.30), 0.7)
	var seat: StandardMaterial3D = lk.pbr(Color(0.10, 0.34, 0.50), 0.85)
	var hv: StandardMaterial3D = lk.pbr(lk.HIVIS, 0.5)
	var lt: StandardMaterial3D = lk.pbr(Color(1.0, 0.93, 0.80), 0.4, 0.0, 2.0)
	lk.box(_car, Vector3(24.0, 0.12, 3.0), Vector3(0, 0, 0), gy, 0.02)
	lk.box(_car, Vector3(24.0, 0.12, 3.0), Vector3(0, 2.62, 0), wh, 0.02)
	for z in [-1.15, 1.15]:
		lk.box(_car, Vector3(23.6, 0.05, 0.12), Vector3(0, 2.53, z * 0.5), lt, 0.01)
	for s in [-1.0, 1.0]:
		lk.box(_car, Vector3(24.0, 0.92, 0.10), Vector3(0, 0.46, s * 1.46), wh, 0.02)
		lk.box(_car, Vector3(24.0, 0.42, 0.10), Vector3(0, 2.40, s * 1.46), wh, 0.02)
		lk.box(_car, Vector3(24.0, 0.05, 0.14), Vector3(0, 0.94, s * 1.44), hv, 0.01)
		for i in 9:
			lk.box(_car, Vector3(0.20, 1.35, 0.12), Vector3(-12.0 + i * 3.0, 1.55, s * 1.46), wh, 0.03)
		for i in 12:
			var x := -11.0 + i * 2.0
			if i % 4 == 3 or (s > 0.0 and i in [4, 5]):   # 창가 탁자 자리
				continue
			lk.box(_car, Vector3(0.62, 0.16, 0.95), Vector3(x, 0.52, s * 0.88), seat, 0.06)
			lk.box(_car, Vector3(0.16, 0.86, 0.95), Vector3(x - 0.36, 0.98, s * 0.88), seat, 0.07)
			lk.box(_car, Vector3(0.18, 0.20, 0.55), Vector3(x - 0.36, 1.50, s * 0.88), wh, 0.05)
		lk.rod(_car, Vector3(-12.0, 2.16, s * 0.42), Vector3(12.0, 2.16, s * 0.42), 0.02, lk.pbr(lk.STEEL, 0.3, 0.9))
	for e in [-1.0, 1.0]:
		lk.box(_car, Vector3(0.12, 2.6, 3.0), Vector3(e * 12.0, 1.3, 0), wh, 0.02)
	var cat: Node3D = lk.cat(5, "loaf") if lk.has_method("cat") else null
	if cat:   # 창가의 승객
		cat.position = Vector3(-1.85, 0.955, 1.20)
		cat.rotation.y = PI - 0.5
		lk.box(_car, Vector3(0.9, 0.05, 0.62), Vector3(-1.85, 0.93, 1.18), wh, 0.02)
		_car.add_child(cat)
	lk.bake(_car, [cat] if cat else [])
	var o := OmniLight3D.new()
	o.position = Vector3(0, 2.2, 0)
	o.omni_range = 7.0
	o.light_energy = 0.7
	o.light_color = Color(1.0, 0.92, 0.80)
	_car.add_child(o)

func _ride_step(_dt: float) -> void:
	var a: float = _ride["a"]
	var b: float = _ride["b"]
	var d: float = _ride["dir"]
	var far: bool = absf(b - a) > 900.0
	var half := 3.1
	var total := half * 2.0
	var x: float
	if far:   # 출발 → 빛 → 도착
		if t < half:
			x = a + d * 26.0 * t * t * (1.0 + t * 0.25)
		else:
			var u := maxf(0.0, total - t)
			x = b - d * 26.0 * u * u * (1.0 + u * 0.25)
	else:
		x = lerpf(a, b, _io(t / total))
	fast = false
	focus = Vector3(x, 14.0, 0.0)
	_car.global_position = Vector3(x, 13.35, 0.0)
	_car.rotation.y = 0.0 if d > 0.0 else PI
	var sway := Vector3(0, sin(t * 17.0) * 0.004, sin(t * 6.0) * 0.012)
	var cb: Basis = _car.global_basis
	var o: Vector3 = _car.global_transform * (Vector3(-2.95, 1.50, 0.30) + sway)
	var look := cb * Vector3(0.80, -0.16, lerpf(0.95, 0.80, smoothstep(0.0, 3.0, t)))
	cam.global_transform = Transform3D(Basis.looking_at(look, Vector3.UP), o)
	cam.fov = 68.0
	_bars(0.55)
	var w := smoothstep(half - 0.75, half - 0.10, t) * (1.0 - smoothstep(half + 0.10, half + 0.75, t)) if far else 0.0
	veil.color = Color(1.0, 0.97, 0.90, w)
	if w < 0.5:
		veil.color = veil.color.lerp(Color(0, 0, 0, 1), maxf(1.0 - smoothstep(0.0, 0.45, t), smoothstep(total - 0.35, total, t)))
	big_l.text = "%.1f km" % Game.km(lerpf(a, b, smoothstep(half - 0.7, half + 0.7, t)) if far else x)
	sub_l.text = "다음 역: %s" % Game.st_name(_ride["to"])
	if t >= total or _skip:
		stop()

# ── 초대형 장비 구경 ──
func watch(r: Dictionary) -> void:
	_begin("watch")
	_run = r

func _watch(_dt: float) -> void:
	var r := _run
	if r.is_empty() or _skip or r["t"] > r["sec"] + 1.2:
		stop()
		return
	var x: float = world.mega.x_of(r)
	var s: float = r["side"]
	var ln: float = (r["b"] - r["a"]) * Game.SEC
	var mid: float = Game.X0 + (r["a"] + r["b"]) * 0.5 * Game.SEC
	var k: float = clampf(r["t"] / r["sec"], 0.0, 1.0)
	_bars(1.0)
	fast = false
	match r["dev"]:
		0:
			_look(Vector3(mid - 420.0 + 260.0 * k, 60.0 + 60.0 * k, s * (FZ + 760.0)), Vector3(lerpf(mid, x, 0.6), 330.0, s * FZ), 62.0)
		1:
			_look(Vector3(x + 290.0 - 130.0 * k, 34.0 + 120.0 * k, s * (FZ + 210.0 + 60.0 * k)), Vector3(x - 40.0, 190.0, s * FZ), 66.0, 0.04 * s)
			_streak(0.35)
		2:
			_look(Vector3(x - 900.0 + 500.0 * k, 420.0 + 260.0 * k, s * (FZ + 1050.0)), Vector3(x + 60.0, 330.0, s * FZ), 64.0)
		3:
			_look(Vector3(x + 900.0 - 260.0 * k, 90.0 + 520.0 * smoothstep(0.35, 1.0, k), FZ + 520.0 - 160.0 * k), Vector3(x + 60.0, 235.0, FZ + 60.0), 68.0, 0.05)
			_streak(0.5)
	fast = ln / r["sec"] > 260.0
	focus = Vector3(cam.global_position.x, 0.0, s * 200.0)
	big_l.text = Game.MEGA[r["dev"]]["name"]
	sub_l.text = "%s m² 닦는 중" % Game.fmt(floor(r["m2"]))
	veil.color = Color(0, 0, 0, 1.0 - smoothstep(-0.6, -0.2, r["t"]))

# ── 매 프레임(world가 부른다) ──
func update(dt: float) -> void:
	if kind == "":
		return
	t += dt
	match kind:
		"title":
			var x := 30.0 + sin(t * 0.035) * 420.0
			var p := Vector3(x - 380.0, 120.0 + sin(t * 0.05) * 46.0, FZ + 330.0)
			_look(p, Vector3(x + 260.0, 170.0, FZ), 60.0)
			focus = Vector3(p.x, 0.0, 200.0)
			fast = false
			_bars(0.0)
		"intro":
			_intro(dt)
		"ride":
			_ride_step(dt)
		"watch":
			_watch(dt)
