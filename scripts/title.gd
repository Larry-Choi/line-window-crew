extends CanvasLayer
## 시작 화면: 이어하기, 새 게임(저장 칸 셋), 불러오기, 함께하기, 설정, 끝내기. 뒤에는 벽을 훑는 장면이 흐른다.

var world: Node
var root: Control
var left: VBoxContainer
var list: VBoxContainer
var sub: Label
var _page := "main"
var _sure := -1                # 덮어쓸지 한 번 더 물어본 칸

func _ready() -> void:
	layer = 5
	visible = false
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var g := GradientTexture2D.new()   # 왼쪽을 어둡게 눌러 글자가 읽히게
	g.gradient = Gradient.new()
	g.gradient.set_color(0, Color(0.02, 0.05, 0.08, 0.86))
	g.gradient.set_color(1, Color(0.02, 0.05, 0.08, 0.0))
	g.fill_to = Vector2(1, 0)
	var tr := TextureRect.new()
	tr.texture = g
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	tr.offset_right = 900
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tr)
	left = VBoxContainer.new()
	left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left.offset_left = 84
	left.offset_right = 560
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_theme_constant_override("separation", 10)
	root.add_child(left)
	left.add_child(world.hud._lab("더 라인", 76, Color.WHITE, true))
	left.add_child(world.hud._lab("유리창 닦이", 40, Color(1.0, 0.62, 0.36), true))
	sub = world.hud._lab("", 17, Color(0.80, 0.86, 0.90))
	left.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size.y = 20
	left.add_child(gap)
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	left.add_child(list)
	Net.changed.connect(_on_net)

func open() -> void:
	visible = true
	Game.idle = true
	_page = "main"
	world.cine.title()
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if Keys.pad else Input.MOUSE_MODE_VISIBLE
	refresh()

func close() -> void:   # 시작 화면을 걷고 게임으로
	if not visible:
		return
	_give_back()
	visible = false
	Game.idle = false
	world.cine.stop()
	world.player.capture(true)

func _b(t: String, act: Callable, note := "") -> Button:
	var b: Button = world.hud.big_button(t + ("\n" + note if note != "" else ""), func():
		Game.sound.emit("click")
		act.call())
	b.add_theme_font_size_override("font_size", 18)
	list.add_child(b)
	return b

func _info(i: int) -> String:
	var d: Dictionary = Game.slot_info(i)
	if d.is_empty():
		return "비어 있음"
	return "%.4f%% · %s m² · 작업 시간 %s%s" % [d["cleaned"] / Game.GOAL * 100.0, Game.fmt(floor(d["cleaned"])), Game.clock(d["play"]), " · 교대 %d" % (d["shift"] + 1) if d["shift"] > 0 else ""]

func refresh() -> void:
	_sure = -1
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	list.visible = _page in ["main", "new", "load"]
	left.visible = list.visible
	match _page:
		"main":
			sub.text = "170 km × 500 m 유리벽 두 장. 최대 4명"
			if not Game.slot_info(Game.slot).is_empty():
				_b("이어하기", func(): go(false), "저장 칸 %d · %s" % [Game.slot + 1, _info(Game.slot)])
			_b("새 게임", func(): _to("new"))
			var any := false
			for i in 3:
				any = any or (i != Game.slot and not Game.slot_info(i).is_empty())
			if any:
				_b("불러오기", func(): _to("load"))
			_b("함께하기", _menu)
			_b("설정", _settings)
			_b("게임 끝내기", func(): world.quit_game())
		"new":
			sub.text = "저장할 칸을 고르세요"
			for i in 3:
				var full: bool = not Game.slot_info(i).is_empty()
				var b: Button = _b("저장 칸 %d" % (i + 1), func(): pass, _info(i))
				b.pressed.connect(func():
					if full and _sure != i:
						_sure = i
						b.text = "저장 칸 %d을 지우고 새로 시작할까요?\n한 번 더 누르면 지웁니다" % (i + 1)
					else:
						fresh(i))
			_b("뒤로", func(): _to("main"))
		"load":
			sub.text = "불러올 칸을 고르세요"
			for i in 3:
				var b2: Button = _b("저장 칸 %d" % (i + 1), func(): load_slot(i), _info(i))
				b2.disabled = Game.slot_info(i).is_empty()
			_b("뒤로", func(): _to("main"))
	world.hud.focus_in.call_deferred(list)

func _to(p: String) -> void:
	_page = p
	refresh()

# 이어하기. first면 도입 영상부터
func go(first: bool) -> void:
	close()
	if first:
		world.cine.intro(func(): world.after_intro())
	else:
		world.hud.fade()
		world.hud.fade_in()
		Game.tell_away()

func fresh(i: int) -> void:   # 이 칸에서 새로 시작
	Game.use_slot(i)
	Game.reset_vars()
	world.rebuild()
	world.player.place(Game.START)
	Game.save_game()
	go(true)

func load_slot(i: int) -> void:
	world.mega.flush()
	Game.save_game()
	Game.use_slot(i)
	Game.reset_vars()
	Game.load_game()
	Game.mark_hubs_seen()
	world.rebuild()
	world.player.place(world.start_pos())
	go(false)

# ── 화면 표시 층에 있는 창을 빌려 온다 ──
func _borrow(p: Control) -> void:
	_page = "panel"
	list.visible = false
	left.visible = false
	p.reparent(root, false)
	p.set("closed", func():
		_give_back()
		_to("main"))
	p.open(true)
	world.hud.focus_in.call_deferred(p)

func _give_back() -> void:
	for p in [world.hud.menu, world.hud.settings]:
		if p.get_parent() == root:
			p.open(false)
			p.set("closed", Callable())
			p.reparent(world.hud.root, false)

func _menu() -> void:
	_borrow(world.hud.menu)

func _settings() -> void:
	_borrow(world.hud.settings)

func _on_net() -> void:   # 방이 열리거나 남의 방에 들어가면 바로 시작한다
	if visible and Net.active:
		var first: bool = Game.play_sec < 20.0 and Game.cleaned < 5.0
		go(first)

func _unhandled_input(e: InputEvent) -> void:
	if not visible:
		return
	if e.is_action_pressed("ui_cancel"):
		if _page == "panel":
			if not world.hud.settings.busy():
				_give_back()
				_to("main")
		elif _page != "main":
			_to("main")
		get_viewport().set_input_as_handled()
