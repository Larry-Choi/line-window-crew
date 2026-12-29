extends PanelContainer
## 설정 창: 화면, 소리, 조작(키 바꾸기 포함), 게임.

const TABS := ["화면", "소리", "조작", "키 배치", "게임"]
const NOTE := Color(0.33, 0.40, 0.45)
var hud: Node
var body: VBoxContainer
var tabs: Array = []
var tab := 0
var closed := Callable()       # 시작 화면에서 열었을 때 닫기 단추가 할 일
var _wait := ""                # 새 키를 기다리는 동작
var _wait_b: Button

func _ready() -> void:
	add_theme_stylebox_override("panel", hud.card())
	for sd in ["left", "right", "top", "bottom"]:
		set("anchor_" + sd, 0.5)
		set("offset_" + sd, 0.0)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	custom_minimum_size = Vector2(760, 600)
	visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t: Label = hud._lab("설정", 26, hud.INK, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(hud.tie(hud.big_button("", _close), "닫기 (Esc)"))
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 6)
	v.add_child(th)
	for i in TABS.size():
		var b: Button = hud.big_button(TABS[i], func(): show_tab(i))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		th.add_child(b)
		tabs.append(b)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	sc.custom_minimum_size = Vector2(720, 440)
	v.add_child(sc)
	var mg := MarginContainer.new()   # 초점 테두리가 잘리지 않게
	mg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for sd in ["left", "right", "top", "bottom"]:
		mg.add_theme_constant_override("margin_" + sd, 6)
	sc.add_child(mg)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	mg.add_child(body)

func _close() -> void:
	if closed.is_valid():
		closed.call()
	else:
		hud.back()

func busy() -> bool:   # 새 키를 기다리는 중이면 Esc가 창을 닫지 않는다
	return _wait != ""

func open(on: bool) -> void:
	visible = on
	_wait = ""
	if on:
		show_tab(tab)

func show_tab(i: int) -> void:
	tab = i
	_wait = ""
	for k in tabs.size():
		tabs[k].add_theme_stylebox_override("normal", hud._btn_box(Color(1.0, 0.90, 0.85) if k == i else Color.WHITE, hud.HIVIS if k == i else hud.INK, 1))
	for c in body.get_children():
		body.remove_child(c)
		c.queue_free()
	match TABS[i]:
		"화면":
			_pick("창 모드", "window", ["창", "전체 화면", "전체 화면(독점)"])
			_row_pick("그래픽", ["가볍게", "높음"], func(): return Game.quality, func(k: int): Game.quality = k)
			_slide("해상도 배율", "scale", 0.5, 1.0, 0.05, func(x: float): return "%d%%" % int(round(x * 100.0)))
			_row_slide("시야각", 50.0, 95.0, 1.0, func(): return Game.fov, func(x: float): Game.fov = x, func(x: float): return "%d°" % int(x))
			_check("수직동기화", "vsync")
			_pick("프레임 제한", "fps", ["없음", "60", "120", "144"], [0, 60, 120, 144])
			_slide("글자·표시 크기", "ui", 0.8, 1.4, 0.05, func(x: float): return "%d%%" % int(round(x * 100.0)), true)
			_check("화면 흔들림", "shake", "걸음 흔들림과 취기. 멀미가 나면 끄세요")
		"소리":
			_slide("전체 음량", "master", 0.0, 1.0, 0.01, func(x: float): return "%d%%" % int(round(x * 100.0)))
			_row_slide("배경음악", 0.0, 1.0, 0.01, func(): return Game.vol_music, func(x: float): Game.vol_music = x, func(x: float): return "%d%%" % int(round(x * 100.0)))
			_row_slide("효과음", 0.0, 1.0, 0.01, func(): return Game.vol_fx, func(x: float): Game.vol_fx = x, func(x: float): return "%d%%" % int(round(x * 100.0)))
			_row_slide("라디오", 0.0, 1.0, 0.01, func(): return Game.vol_radio, func(x: float): Game.vol_radio = x, func(x: float): return "%d%%" % int(round(x * 100.0)))
			_row_pick("소리", ["끔", "켬"], func(): return int(Game.sound_on), func(k: int): Game.sound_on = k == 1)
			_row_pick("음악", ["끔", "켬"], func(): return int(Game.music_on), func(k: int): Game.music_on = k == 1)
			_check("다른 창을 볼 때 음소거", "mute_bg")
			_note("내 노래: 아래 폴더에 mp3·ogg·wav 파일을 넣으면 휴대용 라디오(U)에 '내 노래' 채널이 생깁니다. 나만 듣습니다. 지금 %d곡" % hud.world.radio.mine()["files"].size())
			body.add_child(hud.big_button("내 노래 폴더 열기", func(): hud.world.radio.open_folder()))
		"조작":
			_row_pick("마우스 방식", ["화면 고정", "커서로 조준"], func(): return int(Game.cursor_mode), func(k: int): Game.cursor_mode = k == 1, "원격 접속으로 하면 커서로 조준이 맞습니다")
			_slide("마우스 감도", "sens", 0.2, 3.0, 0.05, func(x: float): return "%.2f" % x)
			_check("마우스 상하 반전", "inv_y")
			_pick("닦기 버튼", "hold", ["한 번 눌러 켜고 끄기", "누르고 있는 동안"], [false, true])
			_slide("패드 시점 감도", "pad_sens", 0.2, 3.0, 0.05, func(x: float): return "%.2f" % x)
			_check("패드 상하 반전", "pad_inv")
			_check("패드 진동", "rumble")
			_note("패드: 왼쪽 스틱 이동, 오른쪽 스틱 시점, RT 닦기, LT 물결포, Ⓐ 점프, LB 달리기·하강, Ⓧ 상호작용, Ⓨ 흡착 부츠, Ⓑ 의뢰 수락, 십자 위·왼쪽·오른쪽·아래로 트럭·곤돌라·카트·비행선 부르기, 보기 버튼 지도, 메뉴 버튼 일시정지, RB 캡슐, RB+Ⓨ 포탑, RB+Ⓧ 깃발, RB+Ⓐ 도움말, RB+십자 위·오른쪽·왼쪽 휴대용 라디오 켜기·주파수·다음 곡")
		"키 배치":
			_note("바꿀 동작을 누르고 새 키를 누르세요. 이미 쓰는 키면 두 동작이 서로 바뀝니다. Esc는 취소")
			for a in Keys.ACTS:
				if not a[0] in Keys.FIXED:
					_key(a)
			body.add_child(hud.big_button("기본 키로 되돌리기", func():
				Keys.reset_binds()
				show_tab(tab)))
		"게임":
			_check("장면 보기", "cut", "초대형 장비를 쏠 때와 열차를 탈 때 장면을 보여 줍니다")
			_check("나침반", "compass")
			if closed.is_valid():
				_note("도입 영상은 게임 안에서 메뉴 → 설정으로 열면 다시 볼 수 있습니다")
			else:
				body.add_child(hud.big_button("도입 영상 다시 보기", func():
					hud.close_all()
					hud.world.replay_intro()))
	hud.focus_in.call_deferred(body)

func _done() -> void:
	Game.save_settings()
	hud.world.apply_opts()

# ── 줄 만들기 ──
func _line(name_: String, note := "") -> HBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	body.add_child(box)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.custom_minimum_size.y = 40
	box.add_child(h)
	var l: Label = hud._lab(name_, 17, hud.INK)
	l.custom_minimum_size.x = 210
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	if note != "":
		var n: Label = hud._lab(note, 14, NOTE)
		box.add_child(n)
	return h

func _note(t: String) -> void:
	var l: Label = hud._lab(t, 15, NOTE)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 690
	body.add_child(l)

func _row_pick(name_: String, names: Array, get_: Callable, set_: Callable, note := "") -> void:   # 단추를 나란히 놓고 고른다
	var h := _line(name_, note)
	var bs: Array = []
	var paint := func():
		for k in bs.size():
			var on: bool = k == get_.call()
			for st in ["normal", "hover"]:
				bs[k].add_theme_stylebox_override(st, hud._btn_box(Color(1.0, 0.90, 0.85) if on else Color.WHITE, hud.HIVIS if on else Color(0.70, 0.75, 0.79), 1))
	for k in names.size():
		var b: Button = hud.big_button(names[k], func():
			set_.call(k)
			_done()
			paint.call())
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(b)
		bs.append(b)
	paint.call()

func _pick(name_: String, key: String, names: Array, vals: Array = []) -> void:
	if vals.is_empty():
		vals = range(names.size())
	_row_pick(name_, names, func(): return vals.find(Game.opt[key]), func(k: int): Game.opt[key] = vals[k])

func _check(name_: String, key: String, note := "") -> void:
	_row_pick(name_, ["끔", "켬"], func(): return int(Game.opt[key]), func(k: int): Game.opt[key] = k == 1, note)

func _row_slide(name_: String, a: float, b: float, step: float, get_: Callable, set_: Callable, show_: Callable, late := false) -> void:
	var h := _line(name_)
	var s := HSlider.new()
	s.min_value = a
	s.max_value = b
	s.step = step
	s.value = get_.call()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size.y = 28
	s.add_theme_stylebox_override("focus", hud.focus_sb)
	h.add_child(s)
	var l: Label = hud._lab(show_.call(s.value), 16, hud.INK, true)
	l.custom_minimum_size.x = 70
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(l)
	s.value_changed.connect(func(x: float):
		l.text = show_.call(x)
		if not late or Keys.pad:
			set_.call(x)
			_done())
	if late:   # 창 크기가 함께 바뀌는 값은 손을 뗀 다음에 적용한다
		s.drag_ended.connect(func(_c):
			set_.call(s.value)
			_done())

func _slide(name_: String, key: String, a: float, b: float, step: float, show_: Callable, late := false) -> void:
	_row_slide(name_, a, b, step, func(): return Game.opt[key], func(x: float): Game.opt[key] = x, show_, late)

func _key(a: Array) -> void:
	var h := _line(a[1])
	var b: Button = hud.big_button(Keys.key_name(Keys.bind[a[0]]), func(): pass)
	b.custom_minimum_size.x = 210
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.pressed.connect(func():
		_unwait()
		_wait = a[0]
		_wait_b = b
		b.text = "새 키를 누르세요")
	h.add_child(b)
	var l: Label = hud._lab("패드 %s" % a[4] if a[4] != "" else "", 15, NOTE)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)

func _unwait() -> void:
	if _wait != "" and is_instance_valid(_wait_b):
		_wait_b.text = Keys.key_name(Keys.bind[_wait])
	_wait = ""

func _input(e: InputEvent) -> void:
	if _wait == "" or not visible:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		get_viewport().set_input_as_handled()
		var k: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
		if k == KEY_ESCAPE:
			_unwait()
			return
		if k in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_META, KEY_CTRL, KEY_ALT, 0]:   # 시점 키와 시스템 키는 받지 않는다
			return
		var act := _wait
		_wait = ""
		Keys.rebind(act, k)
		show_tab(tab)
	elif e is InputEventJoypadButton and e.pressed:
		get_viewport().set_input_as_handled()
		_unwait()
