extends CharacterBody3D
## 작업자(1인칭). 지상 걷기 → 카트 → 곤돌라 창닦이 → 흡착 부츠(벽 걷기), 그리고 창문 안 연구실.
## 겉모습은 rig.gd가 그린다. 1인칭에 보이는 팔과 유리에 비친 몸은 같은 모델이다(내 머리만 본 카메라에서 숨긴다).

enum Mode { GROUND, GONDOLA, WALL, INSIDE, CART, SHIP }
const FZ := 100.0
const EYE := 1.62
const Rig := preload("res://scripts/rig.gd")

var world: Node
var mode: Mode = Mode.GROUND
var cam: Camera3D
var rig: Node3D
var shape: CollisionShape3D
var yaw := 0.0            # 0이면 벽(-Z)을 본다
var pitch := 0.0          # +가 위
var look := 0.0           # 카트에서 고개를 돌린 각도
var _look_t := 0.0
var wall_pos := Vector2.ZERO     # 부츠로 걸을 때 벽 위 좌표(x, 높이)
var heading := 0.0
var room_id := ""
var _back_mode: Mode = Mode.GONDOLA
var prompt := ""
var wiping := false
var unloading := false
var _unload_sum := 0.0
var _unload_full := 1.0
var gliding := false
var shop_open := false
var ring_at := Vector3.ZERO
var ring_on := false
var cart_v := 0.0
var steer := 0.0
var rolling := false
var moving := 0.0         # 손 흔들림용 이동 속도
var held := false         # 왼쪽 버튼. 창이 포커스를 얻을 때 Godot이 눌림 상태를 지우므로 이벤트에 실린 값으로 직접 챙긴다
var _drag := false
var _drag_pos := Vector2.ZERO
var _last_hit := Vector3(0, 0, -1)
var _blend_from := Transform3D.IDENTITY
var _blend := 0.0
var _bob := 0.0
var _step := 0.0
var _dip := 0.0
var _was_floor := true
var _force_air := false    # 막 뛰어내린 첫 프레임: 지난번 바닥 판정을 무시한다
var _full_said := false
var wave := 0.0           # 손 흔들기 남은 시간
var side := 1             # 지금 어느 벽 쪽인가: 1 남쪽, -1 북쪽
var charge := 0.0         # 물결포를 모은 정도 0~1
var charging := false
var _sway := 0.0
var jet := false          # 제트팩으로 떠 있다(지상 모드의 공중 상태)
var thrust := 0.0         # 분사 세기 0~1(불꽃과 소리)
var ship_v := 0.0
var ship_vy := 0.0
var frozen := false       # 장면을 보는 중이라 조작을 받지 않는다
var look_down := 0.0      # 도입 영상 뒤: 올려다본 시선이 천천히 내려온다
var move_still := 0.0     # 가만히 있은 시간
var ride_side := 1        # 열차에서 내릴 쪽
var _ride_from := -1
var _rb := false          # 패드 RB를 누르고 있다(조합 버튼)
var _rb_used := false

func _ready() -> void:
	process_priority = -10     # 월드보다 먼저 움직여야 카메라와 탈것이 한 프레임 어긋나지 않는다
	shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)
	rig = Rig.new()
	rig.world = world
	rig.local = true
	rig.suit = Game.suit
	world.add_child(rig)
	cam = Camera3D.new()
	cam.far = 30000.0
	cam.near = 0.05
	cam.fov = Game.fov
	cam.cull_mask = 1 | 2 | 8   # 8 = 안내 이름표(장면 카메라에는 안 보인다)
	world.add_child.call_deferred(cam)
	(func(): if not frozen: cam.make_current()).call_deferred()   # 시작 화면이 먼저 떠 있으면 빼앗지 않는다
	Game.rode.connect(_arrive)
	Keys.changed.connect(func(): capture(not shop_open and not frozen))
	global_position = Game.START

func place(at: Vector3) -> void:   # 다른 작업장으로 옮겨 갈 때
	_set_mode(Mode.GROUND)
	global_position = at
	side = 1 if at.z >= 0.0 else -1
	yaw = face()
	pitch = 0.0
	cart_v = 0.0
	Game.combo = 1.0
	Game.rush = 0.0

func _arrive(k: int) -> void:   # 열차를 탔다: 객차 장면 뒤에 도착역 바깥으로 나온다
	world.hud.close_all()
	var from := station_here()
	if from >= 0 and from != k and Game.opt["cut"]:
		world.cine.ride(from, k, func(): _get_off(k))
	else:
		_get_off(k)

func _get_off(k: int) -> void:
	world.hud.fade()
	_set_mode(Mode.GROUND)
	side = ride_side
	global_position = Vector3(Game.st_x(k), 0.1, side * (FZ + 17.5))
	yaw = face()
	pitch = 0.12
	cart_v = 0.0
	world.city.place_colliders(global_position.x)
	Game.sound.emit("bell")
	Game.toast.emit("%s(%s)에 내렸습니다. 트럭·카트·곤돌라는 여기서도 부르면 옵니다" % [Game.st_name(k), "남벽" if side > 0 else "북벽"], false)

# 지금 서 있는 역(없으면 -1). 바깥 입구나 도시 안 승강장 어느 쪽이든 된다
func station_here() -> int:
	if mode != Mode.GROUND or global_position.y > 2.5:
		return -1
	return world.city.station_at(global_position)

func nearest_station() -> Array:   # [역, 거리]
	var f := feet()
	var g := Game.gate_at(f.x)
	var best := [g, 1.0e9]
	for k in [Game.BASE_ST, g, maxi(0, g - 1), mini(Game.GATE_N - 1, g + 1)]:
		var d := Vector2(f.x - Game.st_x(k), absf(f.z) - (FZ + world.city.ST_Z)).length()
		if d < best[1]:
			best = [k, d]
	return best

func face() -> float:         # 벽을 똑바로 보는 방향
	return 0.0 if side > 0 else PI

func in_city() -> bool:       # 두 벽 사이(통로 안 포함)에 있는가
	return mode != Mode.INSIDE and absf(global_position.z) < FZ and Game.end_dist(global_position.x) > -2.0 and global_position.y < 120.0

func off_wall() -> float:     # 유리에서 떨어진 거리(지상)
	return global_position.z * side - FZ

func capture(on: bool) -> void:
	if Keys.pad:   # 패드로 할 때는 커서를 감춘다. 창에서는 초점 테두리나 지도 커서로 고른다
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on and not Game.cursor_mode else Input.MOUSE_MODE_VISIBLE

func cursor_aim() -> bool:   # 커서가 가리키는 곳을 닦는가(아니면 화면 한가운데)
	return Game.cursor_mode and not Keys.pad

# ── 조준과 시점 ──
func can_aim() -> bool:   # 지금 마우스로 닦거나 조준할 수 있는 상태인가
	return not shop_open and not frozen and not world.hud.help.visible and (Game.cursor_mode or Keys.pad or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)

func aim_ray() -> Array:   # 커서 방식이면 커서가 가리키는 방향, 고정 방식이면 화면 한가운데
	if cursor_aim():
		var m := get_viewport().get_mouse_position()
		return [cam.project_ray_origin(m), cam.project_ray_normal(m)]
	return [cam.global_position, -cam.global_basis.z]

func wall_hit() -> Vector3:   # 조준선이 유리면과 만나는 점. 없으면 z가 -1
	var r := aim_ray()
	var o: Vector3 = r[0]
	var d: Vector3 = r[1]
	if d.z * side > -0.02 or o.z * side < FZ:
		return Vector3(0, 0, -1)
	var q := o + d * ((FZ * side - o.z) / d.z)
	return Vector3(q.x, q.y, 1.0)

func turn(dx: float, dy: float) -> void:   # 화면 픽셀 단위
	look_down = 0.0
	pitch = clampf(pitch - dy * 0.0033, -1.45, 1.45)
	match mode:
		Mode.WALL:
			heading -= dx * 0.0033 * side
		Mode.CART, Mode.SHIP:
			look = clampf(look - dx * 0.0033, -2.7, 2.7)
			_look_t = 1.6
		_:
			yaw = wrapf(yaw - dx * 0.0033, -PI, PI)

# 커서 방식으로 문지르다 화면 가장자리에 닿으면 시점이 따라간다
func _edge_turn(dt: float) -> void:
	if not cursor_aim() or not held or not ring_on or not can_aim():
		return
	var s := get_viewport().get_visible_rect().size
	var m := get_viewport().get_mouse_position() / s - Vector2(0.5, 0.5)
	var ex: float = clampf((abs(m.x) - 0.34) / 0.14, 0.0, 1.0) * sign(m.x)
	var ey: float = clampf((abs(m.y) - 0.34) / 0.14, 0.0, 1.0) * sign(m.y)
	if mode != Mode.WALL:
		var ry := wrapf(yaw - face(), -PI, PI)
		if ex * -ry > 0.0 and abs(ry) > 0.95:
			ex = 0.0
		if ey * -pitch > 0.0 and abs(pitch) > 0.85:
			ey = 0.0
	else:
		ey = 0.0
	turn(ex * 380.0 * dt, ey * 300.0 * dt)

func _input(e: InputEvent) -> void:   # 떼는 건 어디서 떼든 놓치지 않는다
	if frozen:
		held = false
		_drag = false
		return
	var latch: bool = not Game.opt["hold"]   # 한 번 눌러 켜고 다시 눌러 끄는 방식
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
		if not latch:
			held = false
	elif e is InputEventMouseMotion:
		if not (e.button_mask & MOUSE_BUTTON_MASK_LEFT) and not latch and not Keys.pad:
			held = false
		if _drag and not (e.button_mask & MOUSE_BUTTON_MASK_RIGHT):
			_drag = false

func _pad_input(e: InputEventJoypadButton) -> bool:   # RB 조합. 처리했으면 true
	if e.button_index == JOY_BUTTON_RIGHT_SHOULDER:
		if e.pressed:
			_rb = true
			_rb_used = false
		else:
			if _rb and not _rb_used and not shop_open:
				_throw_capsule()
			_rb = false
		return true
	if not _rb or not e.pressed:
		return false
	match e.button_index:
		JOY_BUTTON_Y:
			_rb_used = true
			if not shop_open:
				_place_turret()
			return true
		JOY_BUTTON_X:
			_rb_used = true
			if not shop_open:
				_plant_flag()
			return true
		JOY_BUTTON_A:
			_rb_used = true
			world.hud.help.visible = not world.hud.help.visible
			return true
		JOY_BUTTON_DPAD_UP:
			_rb_used = true
			world.radio.toggle()
			return true
		JOY_BUTTON_DPAD_RIGHT:
			_rb_used = true
			world.radio.next_ch()
			return true
		JOY_BUTTON_DPAD_LEFT:
			_rb_used = true
			world.radio.skip()
			return true
	return false

func _jump_hit() -> bool:   # 이번 프레임에 점프를 눌렀는가
	return Input.is_action_just_pressed("jump") and not shop_open and not _rb

func _unhandled_input(e: InputEvent) -> void:
	if frozen:
		return
	if e is InputEventJoypadButton and _pad_input(e):
		return
	if e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) and not shop_open and Game.opt["hold"]:
		held = true
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_RIGHT:
			_drag = e.pressed and Game.cursor_mode
			_drag_pos = e.position
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
			Game.fov = clampf(Game.fov - 2.0, 50.0, 95.0)
			Game.save_settings()
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			Game.fov = clampf(Game.fov + 2.0, 50.0, 95.0)
			Game.save_settings()
		elif e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			world.hud.help.visible = false
			if not shop_open:
				held = true if Game.opt["hold"] else not held
				capture(true)
	if e is InputEventMouseMotion:
		if _drag:   # 절대 좌표 차이로 돌린다. 원격 접속은 상대 이동값을 안 넘겨주는 경우가 많다
			var d: Vector2 = e.position - _drag_pos
			_drag_pos = e.position
			turn(d.x * 1.4 * Game.opt["sens"], d.y * 1.4 * Game.opt["sens"] * (-1.0 if Game.opt["inv_y"] else 1.0))
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			turn(e.relative.x * 0.8 * Game.opt["sens"], e.relative.y * 0.8 * Game.opt["sens"] * (-1.0 if Game.opt["inv_y"] else 1.0))
	if e.is_action_pressed("ui_cancel") or e.is_action_pressed("pause"):
		if shop_open:
			world.hud.back()
			get_viewport().set_input_as_handled()
			return
		elif world.hud.help.visible:
			world.hud.help.visible = false
			return
		elif e.is_action_pressed("pause"):
			world.hud.toggle_pause()
			get_viewport().set_input_as_handled()
			return
	if e.is_action_pressed("help"):
		world.hud.help.visible = not world.hud.help.visible
	if e.is_action_pressed("mouse_mode"):
		Game.cursor_mode = not Game.cursor_mode
		Game.save_settings()
		capture(not shop_open)
		Game.toast.emit("마우스 방식: " + ("커서로 조준, 방향키·오른쪽 버튼 끌기로 회전" if Game.cursor_mode else "화면 고정, 마우스로 바로 회전"), false)
	if e.is_action_pressed("quality"):
		Game.quality = 1 - Game.quality
		Game.save_settings()
		world.apply_quality()
		Game.toast.emit("그래픽: " + ("높음" if Game.quality > 0 else "가볍게"), false)
	if e.is_action_pressed("mute"):
		Game.sound_on = not Game.sound_on
		Game.save_settings()
		Game.toast.emit("소리: " + ("켬" if Game.sound_on else "끔"), false)
	if e.is_action_pressed("music"):
		Game.music_on = not Game.music_on
		Game.save_settings()
		Game.toast.emit("배경음악: " + ("켬" if Game.music_on else "끔"), false)
	if e.is_action_pressed("menu"):
		world.hud.toggle_menu()
		get_viewport().set_input_as_handled()
		return
	if e.is_action_pressed("map"):
		world.hud.toggle_map()
		get_viewport().set_input_as_handled()
		return
	if e.is_action_pressed("interact"):
		_interact()
	if shop_open:
		return
	if e.is_action_pressed("boots"):
		_toggle_boots()
	if e.is_action_pressed("truck"):
		_call_truck()
	if e.is_action_pressed("gondola"):
		_call_gondola()
	if e.is_action_pressed("cart"):
		_call_cart()
	if e.is_action_pressed("ship"):
		_call_ship()
	if e.is_action_pressed("capsule"):
		_throw_capsule()
	if e.is_action_pressed("turret"):
		_place_turret()
	if e.is_action_pressed("flag"):
		_plant_flag()
	if e.is_action_pressed("surge"):
		_start_charge()
	if e.is_action_pressed("accept"):
		world.events.accept()
	if e.is_action_pressed("radio"):
		world.radio.toggle()
	if e.is_action_pressed("radio_ch"):
		world.radio.next_ch()
	if e.is_action_pressed("radio_skip"):
		world.radio.skip()
	if e.is_action_pressed("wave") and mode == Mode.CART:
		world.plaza.honk()
	if e.is_action_pressed("wave") and mode != Mode.CART:
		wave = 2.6
		if Net.active:
			Net.act("ping", feet())
			Game.sound.emit("ping")
	if e.is_action_pressed("jump") and mode in [Mode.GONDOLA, Mode.WALL]:
		_leap()

func feet() -> Vector3:      # 지금 서 있는 곳의 바깥 좌표
	match mode:
		Mode.GONDOLA:
			return Vector3(Game.gondola_x, Game.gondola_y, side * (FZ + 1.0))
		Mode.WALL:
			return Vector3(wall_pos.x, wall_pos.y, side * FZ)
		_:
			return global_position

func _set_mode(m: Mode) -> void:
	_blend_from = cam.global_transform
	_blend = 1.0
	mode = m
	unloading = false
	gliding = false
	jet = false
	thrust = 0.0
	velocity = Vector3.ZERO
	var c := shape.shape as CapsuleShape3D
	c.radius = 0.95 if m == Mode.CART else 0.4
	c.height = 1.95 if m == Mode.CART else 1.8
	shape.position.y = 1.0 if m == Mode.CART else 0.9

# ── 부르기 ──
func _call_truck() -> void:
	if Game.auto_settle() or mode == Mode.INSIDE:
		return
	world.call_truck(feet().x, side)
	Game.sound.emit("horn")
	Game.toast.emit("정산 트럭이 이쪽으로 옵니다" if not in_city() else "트럭은 도시에 못 들어옵니다. %s 바깥 도로에서 기다립니다" % ("남벽" if side > 0 else "북벽"), false)

func _call_gondola() -> void:
	if not Game.has_gondola:
		Game.toast.emit("곤돌라가 아직 없습니다. 장비 정비소에서 삽니다", false)
	elif mode == Mode.GROUND or mode == Mode.CART:
		if Game.end_dist(feet().x) < 2.0 or in_city():
			Game.toast.emit("벽 앞에서 불러야 곤돌라가 내려올 수 있습니다", false)
			return
		world.call_gondola(feet().x, 0.0, side)
		Game.sound.emit("click")
		Game.toast.emit("곤돌라가 내 앞으로 내려옵니다", false)
	elif mode == Mode.WALL:
		world.call_gondola(wall_pos.x, clampf(wall_pos.y - 1.2, 0.0, Game.max_height()), side)
		Game.sound.emit("click")
		Game.toast.emit("곤돌라가 이쪽으로 옵니다" if wall_pos.y - 1.2 <= Game.max_height() else "곤돌라가 케이블이 닿는 %d m까지만 옵니다" % int(Game.max_height()), false)

func _call_cart() -> void:
	if Game.cart_lv < 1:
		Game.toast.emit("카트가 아직 없습니다. 장비 정비소에서 삽니다", false)
	elif mode != Mode.CART and mode != Mode.INSIDE:
		var p := feet()
		if in_city():
			world.call_cart(Vector2(p.x + 2.6, side * 15.6))
		else:
			world.call_cart(Vector2(p.x + 2.6, side * clampf(absf(p.z), FZ + 5.0, FZ + 60.0)))
		Game.sound.emit("horn")
		Game.toast.emit("카트가 이쪽으로 옵니다", false)

func _call_ship() -> void:
	if Game.ship_lv < 1:
		Game.toast.emit("비행선이 아직 없습니다. 350 m 지점 비행 격납고에서 삽니다", false)
	elif mode == Mode.INSIDE or mode == Mode.SHIP:
		return
	elif in_city():
		Game.toast.emit("비행선은 두 벽 사이에 못 들어옵니다. 벽 바깥에서 부르세요", false)
	else:
		var p := feet()
		var to: Vector3
		if p.y > 3.0:   # 곤돌라나 벽, 공중: 그 높이로 온다
			to = Vector3(p.x + 1.0, p.y, side * (FZ + Game.SHIP_R + 1.0))
		else:
			to = Vector3(p.x + 3.4, 0.6, side * clampf(absf(p.z), FZ + 9.0, FZ + 60.0))
			for h in Game.HUBS:   # 건물 옆이면 길 쪽으로
				if h.get("side", 1) == side and absf(to.x - h["x"]) < 16.0 and absf(to.z) > FZ + 17.0:
					to.z = side * (FZ + 17.0)
		world.call_ship(to)
		Game.sound.emit("horn")
		Game.toast.emit("비행선이 이쪽으로 옵니다. 다가오면 E로 탑니다", false)

func _throw_capsule() -> void:
	if not Game.has_caps:
		Game.toast.emit("정산 캡슐이 없습니다. 장비 정비소에서 삽니다", false)
	elif Game.carried < 0.5 or mode == Mode.INSIDE:
		Game.toast.emit("통이 비어 있습니다" if mode != Mode.INSIDE else "밖에서만 던질 수 있습니다", false)
	elif Game.caps_cd > 0.0:
		Game.toast.emit("캡슐을 접는 중입니다. %d초 남았습니다" % int(ceil(Game.caps_cd)), false)
	elif cam.global_position.distance_to(world.truck.global_position) > Game.CAPS_RANGE:
		Game.toast.emit("트럭이 너무 멉니다. T로 먼저 부르세요", false)
	else:
		world.throw_capsule(cam.global_position + cam.global_basis * Vector3(0.25, -0.2, -0.6))
		Game.caps_cd = Game.CAPS_CD
		Game.sound.emit("whoosh")

# ── 살수 포탑과 작업 깃발 ──
func _place_turret() -> void:
	if Game.turret_n < 1:
		Game.toast.emit("살수 포탑이 아직 없습니다. 장비 정비소에서 삽니다", false)
		return
	if mode != Mode.GROUND:
		Game.toast.emit("포탑은 땅에 내려서 설치합니다", false)
		return
	var near: int = world.crew.turret_at(global_position)
	if near >= 0:
		Game.place_turret(Vector3(Game.GONE, near, 0.0))
		return
	if Game.turrets.size() >= Game.turret_n:
		Game.toast.emit("남은 포탑이 없습니다. 세워 둔 포탑 옆에서 Y를 누르면 거둡니다", false)
		return
	if Game.end_dist(global_position.x) < 4.0 or off_wall() < 0.0 or off_wall() > 14.0:
		Game.toast.emit("벽 앞 보도에 세워야 물이 유리에 닿습니다", false)
		return
	Game.place_turret(Vector3(global_position.x - sin(yaw) * 1.2, 0.0, side * (FZ + clampf(off_wall() - cos(yaw - face()) * 1.2, 4.0, 8.0))))

func _plant_flag() -> void:
	if Game.robots.max() < 1:
		Game.toast.emit("깃발은 로봇에게 일할 자리를 알려 줍니다. 로봇 공방에서 로봇을 먼저 사세요", false)
		return
	if mode == Mode.INSIDE or in_city():
		return
	var h := wall_hit()
	var at := Vector2(feet().x, maxf(1.0, feet().y))
	if h.z > 0.0 and absf(h.x) < Game.X1 and Vector2(h.x, h.y).distance_to(at) < 250.0:
		at = Vector2(h.x, clampf(h.y, 1.0, Game.WALL_H - 1.0))
	if not Game.flag.is_empty() and int(Game.flag["side"]) == side and Vector2(Game.flag["x"], Game.flag["y"]).distance_to(at) < 8.0:
		Game.set_flag(Vector3(Game.GONE, 0.0, 0.0))
	else:
		Game.set_flag(Vector3(maxf(1.0, at.x), at.y, side))

# ── 물결포: 누르고 있으면 모이고 놓으면 나간다 ──
func _start_charge() -> void:
	if not Game.has_wave:
		Game.toast.emit("물결포가 없습니다. T바 와이드 스퀴지를 산 뒤 공구상에서 삽니다", false)
	elif Game.wave_cd > 0.0:
		Game.toast.emit("물을 채우는 중입니다. %d초 남았습니다" % int(ceil(Game.wave_cd)), false)
	elif mode in [Mode.INSIDE, Mode.CART, Mode.SHIP] or gliding or jet:
		Game.toast.emit("서 있을 때만 쏠 수 있습니다", false)
	else:
		charging = true
		charge = 0.0
		Game.sound.emit("charge")

func _charge(dt: float) -> void:
	if not charging:
		charge = maxf(0.0, charge - dt * 4.0)
		return
	if mode == Mode.INSIDE or mode == Mode.CART or shop_open:
		charging = false
		return
	if Input.is_action_pressed("surge"):
		charge = minf(1.0, charge + dt / 1.3)
		prompt = "물결포 %d%%   놓으면 유리를 타고 오릅니다" % int(charge * 100.0)
		return
	charging = false
	var h := wall_hit()
	var x: float = feet().x
	var y: float = 0.0
	if mode == Mode.GROUND:
		if off_wall() > 14.0 or off_wall() < 0.0 or Game.end_dist(x) < 1.0:
			Game.toast.emit("벽에 더 가까이 가서 쏘세요", false)
			return
		if h.z > 0.0 and absf(h.x - x) < 14.0:
			x = h.x
	else:
		y = maxf(0.0, feet().y - 0.5)
	Game.wave_cd = Game.WAVE_CD * (0.6 if Game.hat_on(5) else 1.0)
	world.crew.launch(x, y, side, maxf(0.25, charge), true)

func _leap() -> void:
	var fly: bool = Game.jet_lv > 0 and Game.fuel > 0.1
	if not Game.has_glide and not fly:
		if feet().y > 1.5:
			Game.toast.emit("날개 없이 뛰면 청소할 사람이 없어집니다. 활공 날개는 장비 정비소에 있습니다", false)
		return
	var p := cam.global_position
	var up_wall := mode == Mode.WALL
	var h := heading
	_set_mode(Mode.GROUND)
	if up_wall:
		yaw = face() + PI if abs(cos(h)) < 0.7 else (-PI * 0.5 if cos(h) > 0.0 else PI * 0.5)
	elif abs(wrapf(yaw - face(), -PI, PI)) < 1.2:   # 벽을 보고 있었으면 뛰어내리는 쪽을 보게 한다
		yaw = face() + PI
	pitch = -0.15
	global_position = Vector3(p.x, maxf(0.1, p.y - EYE), side * (FZ + 3.2))
	velocity = Vector3(0.0, 4.0, (3.0 if fly else 7.0) * side)
	jet = fly and global_position.y > 2.5
	gliding = not jet and global_position.y > 2.5
	if jet:   # 벽을 보고 떠 있어야 바로 닦는다
		yaw = face()
		pitch = 0.0
	_force_air = true
	Game.sound.emit("whoosh")

# ── 상호작용 ──
func _interact() -> void:
	if shop_open:
		world.hud.close_all()
		return
	match mode:
		Mode.GROUND:
			var jw := _jet_window()
			if not jw.is_empty():
				_enter_room(jw)
			elif _near_truck() and Game.carried > 0.0:
				_start_unload()
			elif _near_ship():
				_board()
			elif _pet_or_home():
				pass
			elif station_here() >= 0:
				world.hud.toggle_map()
			elif not _my_stand().is_empty():
				world.hud.open_shop("stand", "작업자 휴게소")
				Game.sound.emit("bell")
			elif world.plaza.use():
				pass
			elif _near_gondola():
				world.gondola_call = null
				_set_mode(Mode.GONDOLA)
				side = Game.gondola_side
				yaw = face()
				pitch = 0.0
				Game.sound.emit("click")
			elif _near_cart():
				if Game.drunk > 0:
					Game.toast.emit("음주 감지기가 시동을 막았습니다. 술이 깨거나 해장국을 먹어야 몰 수 있습니다", false)
					Game.sound.emit("full")
					return
				world.cart_call = null
				_set_mode(Mode.CART)
				look = 0.0
				pitch = -0.10
				cart_v = 0.0
				Game.sound.emit("click")
			else:
				var h: Dictionary = world.near_hub(global_position)
				if not h.is_empty():
					if Game.hub_open(h["id"]):
						world.hud.open_shop(h.get("shop", h["id"]), h["name"])
						Game.sound.emit("click")
					else:
						Game.toast.emit("%s: 아직 준비 중입니다" % h["name"], false)
					return
				var cs: Dictionary = world.city.near_shop(global_position)
				if not cs.is_empty():
					world.hud.open_shop(cs["id"], cs["name"])
					Game.sound.emit("bell")
				elif not world.cats.near_pal().is_empty():
					world.cats.pet(world.cats.near_pal())
		Mode.CART:
			var st: Dictionary = world.city.near_stand(Game.cart_pos) if Game.keg_n > 0 else {}
			if _near_truck() and Game.carried > 0.0:
				_start_unload()
			elif not st.is_empty():
				sell_kegs(st)
			else:
				_leave_cart()
		Mode.GONDOLA:
			var w: Dictionary = world.near_window(Game.gondola_x, Game.gondola_y, side)
			if not w.is_empty():
				_enter_room(w)
			elif _near_ship():
				_board()
			elif not world.cats.near().is_empty():
				world.cats.pet(world.cats.near())
			elif Game.gondola_y < 0.7:
				_set_mode(Mode.GROUND)
				global_position = Vector3(Game.gondola_x, 0.1, side * (FZ + world.gondola_off() + 1.5))
				Game.sound.emit("click")
			else:
				Game.toast.emit("바닥까지 내려가야 내릴 수 있습니다" + (" (Space: 뛰어내리기)" if Game.has_glide or Game.jet_lv > 0 else ""), false)
		Mode.WALL:
			var w2: Dictionary = world.near_window(wall_pos.x, wall_pos.y, side)
			if not w2.is_empty():
				_enter_room(w2)
			elif not world.cats.near().is_empty():
				world.cats.pet(world.cats.near())
			elif _near_ship():
				_board()
		Mode.SHIP:
			if _near_truck() and Game.carried > 0.0:
				_start_unload()
			else:
				_leave_ship()
		Mode.INSIDE:
			var rm: Dictionary = world.rooms[room_id]
			if global_position.distance_to(rm["kiosk"]) < 3.2:
				var title := ""
				for w3 in Game.WINDOWS:
					if w3["id"] == room_id:
						title = w3["name"]
				world.hud.open_shop(room_id, title)
				Game.sound.emit("click")
			elif global_position.distance_to(rm["exit"]) < 3.0:
				_set_mode(_back_mode)
				if mode == Mode.GROUND:   # 제트팩으로 들어왔으면 창밖에 다시 뜬다
					for w4 in Game.WINDOWS:
						if w4["id"] == room_id:
							global_position = Vector3(w4["x"], w4["y"], side * (FZ + 2.6))
					jet = true
					_force_air = true
				yaw = face()
				pitch = 0.0 if mode != Mode.WALL else -0.3

func _pet_or_home() -> bool:   # 고양이 쉼터의 팻말이면 상점, 고양이가 있으면 쓰다듬는다
	var c: Dictionary = world.cats.near()
	if world.cats.at_sign() or (c.is_empty() and world.cats.at_home()):
		world.hud.open_shop("cathome", "고양이 쉼터")
		Game.sound.emit("bell")
		return true
	if c.is_empty():
		return false
	world.cats.pet(c)
	return true

func _enter_room(w: Dictionary) -> void:
	_back_mode = mode
	_set_mode(Mode.INSIDE)
	room_id = w["id"]
	global_position = world.rooms[room_id]["spawn"]
	yaw = 0.0
	pitch = -0.05
	if room_id == "ctrl" and not Game.ctrl_visited:
		Game.ctrl_visited = true
		Game.toast.emit("관제실 접속. 대형 로봇을 주문할 수 있습니다", true)

func _jet_window() -> Dictionary:   # 떠 있는 채로 열린 창문 앞에 있는가
	if not jet or off_wall() < 0.0 or off_wall() > 6.0:
		return {}
	return world.near_window(global_position.x, global_position.y, side)

func _my_stand() -> Dictionary:   # 걸어서 닿는 휴게소
	return {} if global_position.y > 2.5 or in_city() else world.city.near_stand(Vector2(global_position.x, global_position.z), 6.0)

func sell_kegs(st: Dictionary) -> void:
	var n := Game.keg_n
	var got := Game.sell_kegs(st["gate"], st["i"])
	world.hud.float_text(st["node"].position + Vector3(0, 4.0, 0), "케그 %d통 +%s 리얄" % [n, Game.fmt(got)])
	Game.toast.emit("케그 %d통을 %s 리얄에 넘겼습니다" % [n, Game.fmt(got)], true)
	Game.sound.emit("cash")

func _near_ship() -> bool:
	if Game.ship_lv < 1 or mode == Mode.SHIP or Game.ship_pos.z * side < 0.0:
		return false
	return feet().distance_to(Game.ship_pos) < (4.4 if mode == Mode.GROUND and not jet else (7.0 if jet else 13.0))

func _board() -> void:
	world.ship_call = null
	_set_mode(Mode.SHIP)
	look = 0.0
	pitch = -0.08
	ship_v = 0.0
	ship_vy = 0.0
	steer = 0.0
	Game.sound.emit("click")

func _leave_ship() -> void:
	var p := Game.ship_pos
	var low := p.y < 2.4
	if low and absf(ship_v) > 5.0:
		Game.toast.emit("멈춘 다음 내리세요", false)
		return
	var fly: bool = Game.jet_lv > 0 and Game.fuel > 0.1
	if not low and not fly and not Game.has_glide:
		Game.toast.emit("Shift로 땅까지 내려가야 내릴 수 있습니다", false)
		return
	var sd := Basis(Vector3.UP, Game.ship_yaw) * Vector3(-2.3 if low else -3.4, 0.0, 0.4)
	if absf(p.z + sd.z) < absf(p.z):   # 벽 반대쪽으로 내린다
		sd = -sd
	yaw = wrapf(Game.ship_yaw + look, -PI, PI)
	_set_mode(Mode.GROUND)
	global_position = p + sd
	if low:
		global_position.y = 0.1
	else:
		_force_air = true
		jet = fly
		gliding = not fly
		Game.sound.emit("whoosh")
	ship_v = 0.0
	ship_vy = 0.0
	Game.sound.emit("click")

func _near_truck() -> bool:
	if mode == Mode.SHIP:   # 비행선에서는 호스를 내려 붓는다
		return not Game.auto_settle() and Game.ship_pos.y < 32.0 and Vector2(Game.ship_pos.x - world.truck.position.x, Game.ship_pos.z - world.truck.position.z).length() < 17.0
	return not Game.auto_settle() and global_position.y < 2.5 and abs(global_position.x - world.truck.position.x) < 6.6 and abs(global_position.z - world.truck.position.z) < 4.2

func _near_gondola() -> bool:
	return Game.has_gondola and Game.gondola_y < 1.0 and abs(global_position.x - Game.gondola_x) < 3.4 and Game.gondola_side == side and absf(global_position.z) < FZ + world.gondola_off() + 3.2

func _near_cart() -> bool:
	return Game.cart_lv > 0 and Vector2(global_position.x, global_position.z).distance_to(Game.cart_pos) < 3.0

func _at_wall() -> bool:
	return global_position.y < 2.0 and off_wall() > 0.0 and off_wall() < 5.0 and Game.end_dist(global_position.x) > 0.5

func _leave_cart() -> void:
	if abs(cart_v) > 9.0:
		Game.toast.emit("멈춘 다음 내리세요", false)
		return
	var c := Game.cart_pos
	var sd := Basis(Vector3.UP, Game.cart_yaw) * Vector3(-1.75, 0.0, 0.1)
	if not Game.free_at(c.x + sd.x, c.y + sd.z, 0.5):
		sd = -sd
	yaw = wrapf(Game.cart_yaw + look, -PI, PI)
	_set_mode(Mode.GROUND)
	global_position = Vector3(c.x + sd.x, 0.1, c.y + sd.z)
	cart_v = 0.0
	Game.sound.emit("click")

func _toggle_boots() -> void:
	if not Game.has_boots:
		Game.toast.emit("흡착 부츠가 없습니다. 62 m 창문 안 부츠 연구실에서 삽니다", false)
		return
	match mode:
		Mode.GROUND:
			if _at_wall() or (jet and off_wall() > 0.0 and off_wall() < 7.0 and Game.end_dist(global_position.x) > 0.5):
				var x := global_position.x
				var y0 := clampf(global_position.y + 1.0, 1.5, Game.WALL_H - 1.0)
				_set_mode(Mode.WALL)
				wall_pos = Vector2(x, y0)
				heading = PI * 0.5
				pitch = -0.30
				Game.sound.emit("thud")
			else:
				Game.toast.emit("벽에 더 가까이 붙으세요", false)
		Mode.GONDOLA:
			_set_mode(Mode.WALL)
			wall_pos = Vector2(Game.gondola_x, Game.gondola_y + 1.2)
			heading = PI * 0.5
			pitch = -0.30
			Game.sound.emit("thud")
		Mode.WALL:
			_set_mode(Mode.GROUND)
			yaw = face()
			pitch = 0.0
			global_position = Vector3(wall_pos.x, 0.1, side * (FZ + 3.0))
			Game.toast.emit("로프를 타고 지상으로 내려왔습니다", false)

# ── 트럭에 통 비우기 ──
func _start_unload() -> void:
	if world.truck_moving():
		Game.toast.emit("트럭이 멈춘 다음 비우세요", false)
		return
	unloading = true
	_unload_sum = 0.0
	_unload_full = maxf(0.01, Game.carried)
	Game.sound.emit("hatch")

func _unload(dt: float) -> void:
	if not unloading:
		return
	if not _near_truck() or world.truck_moving():
		unloading = false
	else:
		_unload_sum += Game.settle(maxf(18.0, _unload_full / 1.4) * dt)
		prompt = "비우는 중 %d%%   +%s 리얄" % [int(100.0 * (1.0 - Game.carried / _unload_full)), Game.fmt(floor(_unload_sum))]
		if Game.carried <= 0.0:
			unloading = false
	if not unloading and _unload_sum > 0.0:
		world.hud.float_text(world.truck.global_position + Vector3(0.0, 3.0, -1.6 * side), "+%s 리얄" % Game.fmt(floor(_unload_sum)))
		Game.sound.emit("cash")
		_full_said = false

# ── 매 프레임 ──
func _process(raw_dt: float) -> void:
	if cam == null or not cam.is_inside_tree():
		return
	var dt: float = min(raw_dt, 0.1)
	wiping = false
	ring_on = false
	rolling = false
	prompt = ""
	move_still = 0.0 if moving > 0.1 else move_still + dt
	moving = 0.0
	if frozen:   # 장면을 보는 동안: 자세만 유지한다
		held = false
		charging = false
		cart_v = 0.0
		ship_v = move_toward(ship_v, 0.0, dt * 30.0)
		wave = maxf(0.0, wave - dt)
		_fill()
		cam.global_transform = view()
		cam.fov = Game.fov
		_blend = 0.0
		world.show_ring(ring_at, 0.3, false)
		return
	if Keys.pad:
		held = Input.get_action_strength("wipe_pad") > 0.25 and not shop_open
	if not shop_open:
		var lk := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		if lk != Vector2.ZERO:
			if Keys.pad:   # 살짝 밀면 천천히, 끝까지 밀면 빠르게
				var c: float = lk.length() * lk.length() * Game.opt["pad_sens"]
				turn(lk.normalized().x * c * 980.0 * dt, lk.normalized().y * c * 640.0 * dt * (-1.0 if Game.opt["pad_inv"] else 1.0))
			else:
				turn(lk.x * 560.0 * dt, lk.y * 440.0 * dt)
	if look_down > 0.0:
		look_down = maxf(0.0, look_down - dt / 2.6)
		pitch = 0.62 * smoothstep(0.0, 1.0, look_down) + 0.02
	thrust = 0.0
	if mode == Mode.GROUND or mode == Mode.CART or mode == Mode.SHIP:
		side = 1 if global_position.z >= 0.0 else -1
	var mv := Vector2.ZERO
	if not shop_open:
		mv = Vector2(Input.get_axis("left", "right"), Input.get_axis("back", "fwd"))
	match mode:
		Mode.GROUND, Mode.INSIDE:
			_walk(dt, mv)
		Mode.GONDOLA:
			_gondola(dt, mv)
		Mode.WALL:
			_wall(dt, mv)
		Mode.CART:
			_cart(dt, mv)
		Mode.SHIP:
			_ship(dt, mv)
	if Game.jet_lv > 0 and not jet and not (mode == Mode.GROUND and not is_on_floor()):   # 발을 디디고 있으면 연료가 찬다
		Game.fuel = minf(1.0, Game.fuel + dt / 4.0)
	_edge_turn(dt)
	_unload(dt)
	_bucket_hint()
	Keys.purr(0.10 + 0.05 * Game.tool if wiping else 0.0, dt)
	Game.keep_combo(dt, wiping, unloading or mode == Mode.CART or mode == Mode.SHIP or shop_open)
	_last_hit = Vector3(ring_at.x, ring_at.y, 1.0) if wiping else Vector3(0, 0, -1)
	_charge(dt)
	wave = maxf(0.0, wave - dt)
	_fill()
	_camera(dt)
	world.show_ring(ring_at, Game.brush_r() * (1.2 if mode == Mode.WALL else 1.0), ring_on and can_aim())

func _bucket_hint() -> void:
	if Game.auto_settle() or mode == Mode.INSIDE or unloading:
		return
	var full: bool = Game.carried >= Game.cap() - 0.001
	if full and not _full_said:
		_full_said = true
		Game.sound.emit("full")
	elif not full and Game.carried < Game.cap() * 0.5:
		_full_said = false
	if _near_truck() and Game.carried > 0.0 and mode in [Mode.GROUND, Mode.CART, Mode.SHIP] and not rolling:
		prompt = "E: 트럭에 통 비우기 (%s 리얄)" % Game.fmt(floor(Game.carried_v * Game.pay())) if not world.truck_moving() else "트럭이 오는 중"
	elif full and prompt.begins_with("E:"):
		prompt += "   (통 가득 참)"
	elif full:
		prompt = "통이 가득 찼습니다 · T: 트럭 부르기, 트럭 옆에서 E" + (" · Q: 캡슐로 던지기" if Game.has_caps else "")

func _wipe(x: float, y: float, r: float) -> bool:   # 지난 프레임 자리에서 지금 자리까지 이어서 닦는다
	if _last_hit.z > 0.0 and Vector2(x - _last_hit.x, y - _last_hit.y).length() < 6.0:
		return world.clean_swath(_last_hit.x, _last_hit.y, x, y, r, side) > 0.0
	return world.clean_brush(x, y, r, side) > 0.0

func _walk(dt: float, mv: Vector2) -> void:
	var f := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var rt := Vector3(cos(yaw), 0.0, -sin(yaw))
	if Game.drunk > 1 and mv != Vector2.ZERO:   # 취하면 똑바로 못 걷는다
		mv = mv.rotated(sin(Time.get_ticks_msec() * 0.0013) * 0.13 * (Game.drunk - 1))
	var dir := (f * mv.y + rt * mv.x).limit_length(1.0)
	var run := Input.is_action_pressed("run")
	var sp: float = (7.8 if run else 4.8) * Game.speed_mult()
	var floor_now := is_on_floor() and not _force_air
	_force_air = false
	var hop: bool = _jump_hit() and not _was_floor and mode == Mode.GROUND
	if floor_now:
		gliding = false
		jet = false
		velocity.x = dir.x * sp
		velocity.z = dir.z * sp
		velocity.y = 6.0 if _jump_hit() else -0.5
	elif jet:
		_fly(dt, dir)
	else:
		if hop and Game.jet_lv > 0 and Game.fuel > 0.05:
			jet = true
			gliding = false
			Game.sound.emit("whoosh")
		elif hop and Game.has_glide and global_position.y > 2.0:
			gliding = not gliding
		var want := dir * (17.0 if gliding else sp)
		var k: float = min(1.0, dt * (1.6 if gliding else 3.0))
		velocity.x = lerpf(velocity.x, want.x, k)
		velocity.z = lerpf(velocity.z, want.z, k)
		if gliding and velocity.y < -2.4:
			velocity.y = lerpf(velocity.y, -2.4, min(1.0, dt * 5.0))
		else:
			velocity.y = maxf(velocity.y - 18.0 * dt, -48.0)
	var fall := -velocity.y
	_was_floor = floor_now
	var before := global_position
	move_and_slide()
	if mode == Mode.GROUND and (jet or gliding or global_position.y > 8.0):
		_keep_out(before)
	if is_on_floor() and not floor_now and fall > 5.0:
		_dip = clampf(fall * 0.02, 0.08, 0.35)
		Game.sound.emit("thud")
		Keys.rumble(0.3, minf(1.0, fall / 30.0), 0.25)
		if fall > 40.0:
			Game.toast.emit("바닥이 먼저 물러섰습니다. 보험은 없습니다", false)
	global_position.x = clampf(global_position.x, Game.X0 - 60.0, Game.X1 + 90.0) if mode == Mode.GROUND else global_position.x
	if mode == Mode.GROUND:
		global_position.z = clampf(global_position.z, -FZ - 400.0, FZ + 400.0)
	if dir.length() > 0.1 and is_on_floor():
		moving = sp
	if mode == Mode.INSIDE:
		var rm: Dictionary = world.rooms[room_id]
		if global_position.distance_to(rm["kiosk"]) < 3.2:
			prompt = "E: 단말 열기"
		elif global_position.distance_to(rm["exit"]) < 3.0:
			prompt = "E: 창문으로 나가기"
		return
	if gliding:
		prompt = "활공 중 · WASD: 방향 · Space: " + ("제트팩" if Game.jet_lv > 0 and Game.fuel > 0.05 else "날개 접기")
		return
	# 지상에서는 도구가 닿는 높이까지만 닦을 수 있다
	var r: float = Game.brush_r()
	var top: float = 3.0 + r * 0.6
	var lo := 0.1
	if jet:   # 떠 있으면 내 높이 둘레가 손 닿는 곳이다
		lo = maxf(0.1, global_position.y - 0.8 - r * 0.6)
		top = global_position.y + 3.0 + r * 0.8
	if can_aim() and (jet or global_position.y < 2.0) and off_wall() > 0.0 and off_wall() < (5.0 if jet else 3.4) + r * 1.3:
		var hit := wall_hit()
		var wide: float = 3.0 + r
		if hit.z > 0.0 and absf(hit.x) < Game.X1 and hit.y > lo - (6.0 if jet else 1.1) and hit.y < top + (8.0 if jet else 2.5) and abs(hit.x - global_position.x) < wide + 2.0:
			hit.y = clampf(hit.y, lo, top)
			hit.x = clampf(hit.x, global_position.x - wide, global_position.x + wide)
			ring_at = Vector3(hit.x, hit.y, side * (FZ + 0.12))
			ring_on = true
			if held:
				wiping = _wipe(hit.x, hit.y, r)
			if Game.cleaned < 1.0:
				prompt = "마우스 왼쪽을 누른 채 유리를 문지르세요"
		elif hit.z > 0.0 and hit.y >= top + 2.5 and held:
			prompt = "손이 닿지 않습니다. 높은 유리는 곤돌라로 닦습니다"
	if jet:
		var jw := _jet_window()
		if not jw.is_empty():
			prompt = "E: %s 들어가기" % jw["name"]
		elif _near_ship():
			prompt = "E: 비행선 타기"
		elif not world.cats.near().is_empty():
			prompt = "E: %s 쓰다듬기" % world.cats.title(world.cats.near())
		else:
			prompt = "제트팩 · Space: 상승 · Shift: 하강 · 벽 앞에서 왼쪽 버튼: 닦기" + (" · F: 벽에 붙기" if Game.has_boots and off_wall() > 0.0 and off_wall() < 7.0 else "")
		return
	var ct: Dictionary = world.cats.near()
	if _near_ship():
		prompt = "E: 비행선 타기"
	elif world.cats.at_sign() or (ct.is_empty() and world.cats.at_home()):
		prompt = "E: 고양이 쉼터"
	elif not ct.is_empty():
		prompt = "E: %s 쓰다듬기" % world.cats.title(ct)
	elif station_here() >= 0:
		prompt = "E: %s에서 열차 타기" % Game.st_name(station_here())
	elif not _my_stand().is_empty():
		prompt = "E: 작업자 휴게소"
	elif world.plaza.near() != "":
		prompt = world.plaza.prompt()
	elif _near_gondola():
		prompt = "E: 곤돌라 타기"
	elif _near_cart():
		prompt = "E: 카트 타기"
	else:
		var h: Dictionary = world.near_hub(global_position)
		if not h.is_empty():
			prompt = ("E: %s 들어가기" % h["name"]) if Game.hub_open(h["id"]) else "%s: 아직 준비 중" % h["name"]
		elif in_city():
			var cs: Dictionary = world.city.near_shop(global_position)
			if not cs.is_empty():
				prompt = "E: %s" % cs["name"]
		elif prompt == "" and world.crew.turret_hint(global_position) != "":
			prompt = world.crew.turret_hint(global_position)
		elif Game.has_boots and _at_wall() and prompt == "":
			prompt = "F: 흡착 부츠로 벽 오르기"
		elif prompt == "" and not world.cats.near_pal().is_empty():
			prompt = "E: %s 쓰다듬기" % world.cats.title(world.cats.near_pal())

func _fly(dt: float, dir: Vector3) -> void:   # 제트팩
	var up := 0.0
	if not shop_open:
		up = Input.get_action_strength("jump") - Input.get_action_strength("run")
	var sp: float = 11.0 * Game.speed_mult()
	var k: float = minf(1.0, dt * 3.4)
	velocity.x = lerpf(velocity.x, dir.x * sp, k)
	velocity.z = lerpf(velocity.z, dir.z * sp, k)
	velocity.y = lerpf(velocity.y, up * (11.0 if up > 0.0 else 17.0), minf(1.0, dt * 4.2))
	thrust = 1.0 if up > 0.0 else (0.25 if up < 0.0 else 0.6)
	Game.fuel -= dt / Game.jet_sec() * (1.0 if up > 0.0 else (0.2 if up < 0.0 else 0.6))
	if Game.fuel <= 0.0:
		Game.fuel = 0.0
		jet = false
		gliding = Game.has_glide and global_position.y > 2.5
		Game.sound.emit("full")
		Game.toast.emit("연료가 떨어졌습니다. %s 발을 디디면 다시 찹니다" % ("날개를 펼칩니다." if gliding else "떨어집니다."), false)

func _keep_out(old: Vector3) -> void:   # 공중에서 벽이나 건물 속으로 들어가지 않게 한다
	var p := global_position
	var az := absf(p.z)
	if Game.end_dist(p.x) < -1.7 or Game.end_dist(old.x) < -1.7:   # 벽 끝 바깥은 트여 있다
		if Game.end_dist(p.x) > -1.7 and az < FZ + 0.5 and (az > 25.0 or p.y > 45.0):
			p.x = signf(p.x) * (Game.X1 + 1.75)
	elif absf(old.z) >= FZ + 0.4:   # 바깥에서 날 때
		if az < FZ + 0.5 and p.y > 7.8:
			p.z = signf(old.z) * (FZ + 0.5)
	else:   # 도시 안에서 날 때
		p.y = minf(p.y, 45.0)
		if az > Game.IN_Z - 1.0:
			p.y = minf(p.y, 7.8)
		if not Game.free_at(p.x, p.z, 0.4):
			p.x = old.x
			p.z = old.z
	if p.y > Game.WALL_H + 60.0:
		p.y = Game.WALL_H + 60.0
	global_position = p

func ship_top() -> float:
	return (43.0 if Game.ship_lv >= 3 else 24.0) * (1.0 + 0.3 * (Game.speed_mult() - 1.0))

func _ship(dt: float, mv: Vector2) -> void:   # 비행선: W/S 가감속, A/D 방향, Space/Shift 높이
	var old := Game.ship_pos
	var yaw0 := Game.ship_yaw
	var top := ship_top()
	var room: bool = Game.auto_settle() or Game.carried < Game.cap() - 0.001
	var off := absf(old.z) - FZ
	var near: bool = Game.ship_lv >= 2 and off < Game.SHIP_REACH and off > 0.0 and Game.end_dist(old.x) > 1.0 and old.y < Game.WALL_H - 2.0
	rolling = near and can_aim() and held and room
	if rolling:
		top = minf(top, 15.0 * Game.speed_mult())
	var want: float = mv.y * top * (1.0 if mv.y > 0.0 else 0.4)
	ship_v = move_toward(ship_v, want, (12.0 if absf(want) < absf(ship_v) else (11.0 if Game.ship_lv >= 3 else 7.0)) * dt)
	steer = lerpf(steer, mv.x, minf(1.0, dt * 2.6))
	Game.ship_yaw = wrapf(Game.ship_yaw - steer * dt * 0.75, -PI, PI)
	var up := 0.0
	if not shop_open:
		up = Input.get_action_strength("jump") - Input.get_action_strength("run")
	ship_vy = lerpf(ship_vy, up * (15.0 if Game.ship_lv >= 3 else 9.0), minf(1.0, dt * 1.8))
	var p := old + Basis(Vector3.UP, Game.ship_yaw) * Vector3(0, 0, -ship_v) * dt + Vector3(0, ship_vy * dt, 0)
	p = Game.ship_fit(p, old)
	Game.ship_pos = p
	global_position = p
	var real: float = Vector2(p.x - old.x, p.z - old.z).length() / maxf(dt, 0.0001)
	if absf(ship_v) > 6.0 and real < absf(ship_v) * 0.35:   # 벽에 정면으로 닿았다
		ship_v *= 0.4
		Game.sound.emit("thud")
	_look_t -= dt
	if _look_t < 0.0 and not _drag and absf(ship_v) > 2.0:
		look = lerpf(look, 0.0, minf(1.0, dt * 1.2))
	if rolling:
		var bx0: float = world.sky.boom_x(old, yaw0)
		var bx1: float = world.sky.boom_x(p, Game.ship_yaw)
		wiping = world.clean_rect((bx0 + bx1) * 0.5, (old.y + p.y) * 0.5 + 1.0, absf(bx1 - bx0) * 0.5 + 0.6, Game.boom_h() + absf(p.y - old.y) * 0.5, side) > 0.0
	if prompt == "":
		if p.y < 2.4 and absf(ship_v) < 2.0:
			prompt = "E: 내리기 · W/S 가속·후진 · A/D 방향 · Space 상승 · Shift 하강"
		elif near and not held:
			prompt = "왼쪽 버튼을 누르고 있으면 세척 붐이 유리를 닦습니다 (높이 %d m)" % int(p.y)
		elif not near and Game.ship_lv >= 2 and off < 60.0 and p.y < Game.WALL_H:
			prompt = "세척 붐은 벽에서 %d m 안에서 닿습니다 (지금 %d m)" % [int(Game.SHIP_REACH), int(off)]

func _gondola(dt: float, mv: Vector2) -> void:
	var wm: float = Game.winch_mult() * (1.5 if Input.is_action_pressed("run") else 1.0)
	var flip: float = 1.0 if cos(yaw) >= 0.0 else -1.0
	Game.gondola_x = clamp(Game.gondola_x + mv.x * flip * 3.4 * wm * dt, Game.X0 + 2.0, Game.X1 - 2.0)
	var top: float = Game.max_height()
	Game.gondola_y = clamp(Game.gondola_y + mv.y * (2.4 if mv.y > 0.0 else 4.2) * wm * dt, 0.0, top)
	moving = mv.length() * 1.5
	var r: float = Game.brush_r()
	var gz: float = side * (FZ + world.gondola_off())
	if can_aim():
		var hit := wall_hit()
		if hit.z > 0.0 and abs(hit.x - Game.gondola_x) < 9.0 + r * 2.0 and abs(hit.y - Game.gondola_y) < 9.0 + r * 2.0:
			var bx: float = clamp(hit.x, Game.gondola_x - 2.1 - r, Game.gondola_x + 2.1 + r)
			var by: float = clamp(hit.y, max(0.05, Game.gondola_y - 0.6 - r * 0.5), Game.gondola_y + 3.6 + r * 0.8)
			ring_at = Vector3(bx, by, side * (FZ + 0.12))
			ring_on = true
			if held:
				wiping = _wipe(bx, by, r)
	global_position = Vector3(Game.gondola_x, Game.gondola_y + 0.2, gz + 0.1 * side)
	var w: Dictionary = world.near_window(Game.gondola_x, Game.gondola_y, side)
	if not w.is_empty():
		prompt = "E: %s 들어가기" % w["name"]
	elif Game.gondola_y >= top - 0.05 and mv.y > 0.0:
		prompt = "케이블이 %d m까지입니다. 정비소에서 늘릴 수 있습니다" % int(top)
	elif _near_ship():
		prompt = "E: 비행선 타기"
	elif not world.cats.near().is_empty():
		prompt = "E: %s 쓰다듬기" % world.cats.title(world.cats.near())
	elif Game.gondola_y < 0.7:
		prompt = "E: 내리기 · W/S 승강 · A/D 좌우 · 높이 오를수록 단가가 오릅니다"

func _wall(dt: float, mv: Vector2) -> void:
	if can_aim() and held:   # 누르고 있으면 커서 쪽으로 걷는다
		var hit := wall_hit()
		var to := Vector2(hit.x, hit.y) - wall_pos
		if hit.z > 0.0 and to.length() > 0.8 and cursor_aim():
			heading = lerp_angle(heading, to.angle(), min(1.0, dt * 2.0))
		mv.y = 1.0
	var f := Vector2(cos(heading), sin(heading))
	var rt := Vector2(sin(heading), -cos(heading)) * side
	var sp: float = (9.0 if Input.is_action_pressed("run") else 6.0) * Game.speed_mult()
	var old := wall_pos
	wall_pos += (f * mv.y + rt * mv.x).limit_length(1.0) * sp * dt
	wall_pos.x = clampf(wall_pos.x, Game.X0 + 1.0, Game.X1 - 1.0)
	wall_pos.y = clamp(wall_pos.y, 0.6, Game.WALL_H - 0.6)
	var r: float = Game.brush_r() * 1.2
	var ahead: float = 1.5 + r * 0.6
	ring_at = Vector3(wall_pos.x + f.x * ahead, wall_pos.y + f.y * ahead, side * (FZ + 0.12))
	ring_on = true
	if old.distance_to(wall_pos) > 0.001:
		moving = sp
		wiping = world.clean_swath(old.x + f.x * ahead, old.y + f.y * ahead, ring_at.x, ring_at.y, r, side) > 0.0
	global_position = Vector3(wall_pos.x, wall_pos.y, side * (FZ + 1.0))
	var w: Dictionary = world.near_window(wall_pos.x, wall_pos.y, side)
	var wc: Dictionary = world.cats.near()
	prompt = ("E: %s 들어가기" % w["name"]) if not w.is_empty() else ("E: %s 쓰다듬기" % world.cats.title(wc) if not wc.is_empty() else ("E: 비행선 타기" if _near_ship() else "F: 지상으로 내려가기" + (" · Space: 뛰어내려 제트팩" if Game.jet_lv > 0 else (" · Space: 뛰어내려 활공" if Game.has_glide else ""))))

func cart_top() -> float:
	return (45.0 if Game.cart_lv >= 3 else 20.0) * Game.speed_mult() * (1.2 if Game.hat_on(3) else 1.0)

func _cart(dt: float, mv: Vector2) -> void:
	var top := cart_top()
	var near_wall: bool = absf(Game.cart_pos.y) < FZ + 9.0 and Game.end_dist(Game.cart_pos.x) > 1.0
	rolling = Game.cart_lv >= 4 and near_wall and can_aim() and held
	if rolling:
		top = min(top, 11.0 * Game.speed_mult())
	var want: float = mv.y * top * (1.0 if mv.y > 0.0 else 0.35)
	var acc: float = 14.0 if abs(want) > abs(cart_v) and want * cart_v >= 0.0 else (34.0 if mv.y * cart_v < 0.0 or abs(cart_v) > top else 11.0)
	cart_v = move_toward(cart_v, want, acc * dt)
	steer = lerpf(steer, mv.x, min(1.0, dt * 7.0))
	var a: float = abs(cart_v)
	Game.cart_yaw = wrapf(Game.cart_yaw - steer * dt * clampf(a / 5.0, 0.0, 1.0) * lerpf(1.8, 0.50, clampf(a / 45.0, 0.0, 1.0)) * (1.0 if cart_v >= 0.0 else -1.0), -PI, PI)
	var b := Basis(Vector3.UP, Game.cart_yaw)
	var old := Game.cart_pos
	velocity = b * Vector3(0, 0, -cart_v)
	velocity.y = -1.0
	global_position = Vector3(old.x, 0.05, old.y)
	move_and_slide()
	var p := global_position
	p.x = clampf(p.x, Game.X0 - 36.0, Game.X1 + 36.0)
	p.z = clampf(p.z, -FZ - 64.0, FZ + 64.0)
	# 벽·건물은 충돌체가 막는다. 혹시 뚫고 들어갔으면 제자리로 돌린다
	if not Game.free_at(p.x, p.z, 0.7) and Game.free_at(old.x, old.y, 0.7):
		p.x = old.x
		p.z = old.y
	Game.cart_pos = Vector2(p.x, p.z)
	global_position = Vector3(p.x, 0.0, p.z)
	var real: float = Game.cart_pos.distance_to(old) / maxf(dt, 0.0001)
	if a > 4.0 and real < a * 0.45:
		cart_v *= 0.35
		_dip = 0.10
		Game.sound.emit("thud")
	moving = min(6.0, real * 0.3)
	_look_t -= dt
	if _look_t < 0.0 and not _drag and a > 2.0:
		look = lerpf(look, 0.0, min(1.0, dt * 3.0))
		pitch = lerpf(pitch, -0.10, min(1.0, dt * 2.0))
	if rolling and real > 0.2:
		wiping = world.clean_swath(old.x, 2.6, Game.cart_pos.x, 2.6, 2.6, side) > 0.0
	if prompt == "":
		if Game.keg_n > 0 and not world.city.near_stand(Game.cart_pos).is_empty():
			var st: Dictionary = world.city.near_stand(Game.cart_pos)
			prompt = "E: 케그 %d통 팔기 (%s 리얄)" % [Game.keg_n, Game.fmt(floor(Game.keg_v * Game.stand_price(st["gate"], st["i"])))]
		elif a < 1.0:
			prompt = "E: 내리기 · W/S 가속·후진 · A/D 방향" + (" · 벽 옆에서 왼쪽 버튼: 롤러" if Game.cart_lv >= 4 else "")
			if not world.city.near_stand(Game.cart_pos).is_empty():
				prompt = "휴게소입니다. 내려서 E로 들르고, 케그를 싣고 오면 여기서 바로 팝니다"

# ── 카메라 ──
func view() -> Transform3D:
	return Rig.eye(rig.s)

# 자세 값을 채운다. 리그와 네트워크가 이 값을 쓴다
func _fill() -> void:
	var q = rig.s
	q.mode = mode
	q.pos = global_position
	q.yaw = yaw
	q.pitch = pitch
	q.look = look
	q.heading = heading
	q.wall = wall_pos
	q.cart = Game.cart_pos
	q.cart_yaw = Game.cart_yaw
	q.steer = steer if mode in [Mode.CART, Mode.SHIP] else 0.0
	q.gond = Vector2(Game.gondola_x, Game.gondola_y)
	q.goff = world.gondola_off()
	q.ring = ring_at
	q.touch = ring_on and can_aim()
	q.wiping = wiping
	q.gliding = gliding
	q.jet = jet
	q.thrust = thrust
	q.pack = Game.jet_lv > 0
	q.radio = Game.my_radio and Game.radio_lv > 0
	q.ship = Game.ship_pos
	q.ship_yaw = Game.ship_yaw
	q.unloading = unloading
	q.rolling = rolling
	q.wave = wave > 0.0
	q.move = moving if is_on_floor() or mode != Mode.GROUND else 0.0
	q.r = Game.brush_r()
	q.tool = Game.tool
	q.bob = _bob
	q.side = side
	q.pal = Game.pal if Game.cats.has(Game.pal) and Game.cats.size() >= Game.CAT_PAL_NEED else -1
	q.hat = Game.hat if Game.hat_on(Game.hat) else 0
	q.kegs = Game.keg_n
	q.drunk = Game.drunk
	q.gside = Game.gondola_side

func _camera(dt: float) -> void:
	var v := view()
	# 걸음에 맞춘 작은 흔들림
	_dip = move_toward(_dip, 0.0, dt * 0.9)
	if moving > 2.0 and mode != Mode.CART:
		_bob += dt * moving * 1.55
		_step += dt * moving
		if _step > 2.3:
			_step = 0.0
			Game.sound.emit("step")
	if Game.opt["shake"]:
		v.origin += v.basis.y * (sin(_bob) * 0.022 - _dip)
	_sway = lerpf(_sway, float(Game.drunk) * (1.0 if Game.opt["shake"] else 0.3), minf(1.0, dt * 1.5))
	if _sway > 0.02:   # 취기: 화면이 천천히 기울고 시선이 흐른다
		var tt := Time.get_ticks_msec() * 0.001
		v.basis = v.basis * Basis(Vector3.BACK, sin(tt * 0.83) * 0.020 * _sway) * Basis(Vector3.UP, sin(tt * 0.61 + 1.0) * 0.016 * _sway) * Basis(Vector3.RIGHT, sin(tt * 0.97) * 0.011 * _sway)
	if mode == Mode.CART and Game.opt["shake"]:
		v.origin.y += sin(Time.get_ticks_msec() * 0.045) * 0.0035 * clampf(abs(cart_v) / 20.0, 0.0, 1.5)
	if _blend > 0.0:
		_blend = max(0.0, _blend - dt / 0.45)
		if v.origin.distance_to(_blend_from.origin) > 25.0:
			_blend = 0.0
			world.hud.fade()
		else:
			var k: float = smoothstep(0.0, 1.0, 1.0 - _blend)
			v = Transform3D(Basis(_blend_from.basis.get_rotation_quaternion().slerp(v.basis.get_rotation_quaternion(), k)), _blend_from.origin.lerp(v.origin, k))
	cam.global_transform = v
	var fv: float = Game.fov + (10.0 * clampf(abs(cart_v) / 45.0, 0.0, 1.0) if mode == Mode.CART else (6.0 if gliding or jet else (8.0 * clampf(absf(ship_v) / 43.0, 0.0, 1.0) if mode == Mode.SHIP else 0.0)))
	fv += sin(Time.get_ticks_msec() * 0.0009) * 1.6 * _sway
	cam.fov = lerpf(cam.fov, fv, min(1.0, dt * 5.0))

func unload_progress() -> float:
	return clampf(1.0 - Game.carried / _unload_full, 0.0, 1.0) if unloading else 0.0
