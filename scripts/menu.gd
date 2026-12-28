extends PanelContainer
## "함께하기" 창(P): 이름과 작업복, 방 만들기·찾기·참가, 음량.

const Rig := preload("res://scripts/rig.gd")
const INK := Color(0.07, 0.13, 0.17)
const HIVIS := Color(0.94, 0.31, 0.10)
var hud: Node
var name_e: LineEdit
var ip_e: LineEdit
var body: VBoxContainer
var suits: Array = []
var _built := ""

func _ready() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.96, 0.97, 0.98)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(18)
	sb.border_width_top = 8
	sb.border_color = HIVIS
	add_theme_stylebox_override("panel", sb)
	for sd in ["left", "right", "top", "bottom"]:
		set("anchor_" + sd, 0.5)
		set("offset_" + sd, 0.0)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	custom_minimum_size = Vector2(620, 0)
	visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t: Label = _lab("함께하기", 26, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(_btn("닫기 (P)", func(): hud.close_all()))
	# 나
	var me := HBoxContainer.new()
	me.add_theme_constant_override("separation", 10)
	v.add_child(me)
	me.add_child(_lab("이름", 16))
	name_e = _edit(Game.nick, "작업자", 12)
	name_e.custom_minimum_size.x = 170
	name_e.text_changed.connect(func(x: String):
		Game.nick = x.strip_edges()
		Game.save_settings())
	me.add_child(name_e)
	me.add_child(_lab("작업복", 16))
	for i in Rig.SUITS.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(58, 34)
		b.tooltip_text = Rig.SUIT_NAMES[i]
		b.pressed.connect(func():
			Game.suit = i
			Game.save_settings()
			if not Net.active:
				hud.world.player.rig.paint(i)
			_paint())
		me.add_child(b)
		suits.append(b)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	v.add_child(body)
	var sep := HSeparator.new()
	v.add_child(sep)
	for d in [["배경음악", "vol_music"], ["효과음", "vol_fx"]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		v.add_child(h)
		var l := _lab(d[0], 16)
		l.custom_minimum_size.x = 84
		h.add_child(l)
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.01
		s.value = Game.get(d[1])
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.custom_minimum_size.y = 26
		s.value_changed.connect(func(x: float):
			Game.set(d[1], x)
			Game.save_settings())
		h.add_child(s)
	ip_e = _edit(Game.last_ip, "방장이 알려 준 주소  예: 192.168.0.12", 60)
	ip_e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_e.text_submitted.connect(func(x: String): Net.join_game(x))
	Net.changed.connect(refresh)
	_paint()
	refresh()

func _lab(t: String, size: int, bold := false) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", INK)
	if bold:
		l.add_theme_font_override("font", hud.world.font_bold)
	return l

func _note(t: String) -> Label:
	var l := _lab(t, 15)
	l.add_theme_color_override("font_color", Color(0.33, 0.40, 0.45))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 580
	return l

func _btn(t: String, act: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_size_override("font_size", 16)
	b.focus_mode = Control.FOCUS_NONE
	hud._style_button(b)
	b.pressed.connect(act)
	return b

func _edit(t: String, hint: String, n: int) -> LineEdit:
	var e := LineEdit.new()
	e.text = t
	e.placeholder_text = hint
	e.max_length = n
	e.add_theme_font_size_override("font_size", 16)
	e.add_theme_color_override("font_color", INK)
	e.add_theme_color_override("caret_color", INK)
	e.add_theme_color_override("font_uneditable_color", Color(0.33, 0.40, 0.45))
	e.add_theme_color_override("font_placeholder_color", Color(0.55, 0.60, 0.64))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.WHITE
	sb.border_color = Color(0.70, 0.75, 0.79)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(9)
	e.add_theme_stylebox_override("normal", sb)
	var ro: StyleBoxFlat = sb.duplicate()
	ro.bg_color = Color(0.92, 0.93, 0.95)
	e.add_theme_stylebox_override("read_only", ro)
	var f: StyleBoxFlat = sb.duplicate()
	f.border_color = HIVIS
	f.set_border_width_all(2)
	e.add_theme_stylebox_override("focus", f)
	return e

func _paint() -> void:
	var cur: int = Net.my_suit()
	for i in suits.size():
		for st in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Rig.SUITS[i].lightened(0.12)
			sb.set_corner_radius_all(6)
			sb.set_border_width_all(4 if i == cur else 1)
			sb.border_color = HIVIS if i == cur else Color(1, 1, 1, 0.5)
			suits[i].add_theme_stylebox_override(st, sb)
		suits[i].add_theme_stylebox_override("focus", StyleBoxEmpty.new())

func open(on: bool) -> void:
	visible = on
	Net.listen(on and not Net.active)
	if on:
		refresh()
	else:
		for e in [name_e, ip_e]:
			if e.is_inside_tree() and e.has_focus():
				e.release_focus()

func refresh() -> void:
	_paint()
	name_e.editable = not Net.active
	if visible:
		Net.listen(not Net.active)
	if ip_e.get_parent():
		ip_e.get_parent().remove_child(ip_e)
	for c in body.get_children():
		c.queue_free()
	if Net.joining:
		body.add_child(_lab(Net.status, 18, true))
		body.add_child(_btn("취소", func(): Net.leave("참가를 취소했습니다")))
		return
	if Net.active:
		body.add_child(_lab(("내 방 (%d/%d명)" if not Net.client else Net.peers[1]["name"] + "의 방 (%d/%d명)") % [Net.peers.size(), Net.MAX], 18, true))
		var names: Array = []
		for id in Net.peers:
			names.append(Net.peers[id]["name"] + ("(방장)" if id == 1 else ""))
		body.add_child(_note(" · ".join(names)))
		if not Net.client:
			var ips: Array = Net.lan_ips()
			body.add_child(_note("같은 와이파이·공유기: 친구 화면의 방 목록에 바로 뜹니다. 안 뜨면 이 주소를 알려 주세요: %s" % ", ".join(ips.slice(0, 3))))
			if Net.public_ip != "":
				body.add_child(_note("인터넷 친구: %s (공유기에 문을 자동으로 열었습니다)" % Net.public_ip))
			else:
				body.add_child(_note("인터넷 친구: 공유기에서 UDP %d 포트를 이 컴퓨터로 넘겨 주거나, Tailscale 같은 VPN 주소로 들어오게 하세요" % Net.PORT))
			body.add_child(_btn("방 닫기", func(): Net.leave("방을 닫았습니다")))
		else:
			body.add_child(_note("진행은 방장의 저장에 남습니다. 나가면 내 작업장이 그대로 돌아옵니다"))
			body.add_child(_btn("나가기", func(): Net.leave("방에서 나왔습니다")))
		return
	if Net.status != "":
		var st := _note(Net.status)
		st.add_theme_color_override("font_color", HIVIS)
		body.add_child(st)
	body.add_child(_btn("지금 작업장으로 방 만들기 (최대 %d명)" % Net.MAX, func(): Net.host_game()))
	body.add_child(_lab("참가하기", 18, true))
	if Net.rooms.is_empty():
		body.add_child(_note("같은 네트워크에서 방을 찾는 중입니다"))
	for ip in Net.rooms:
		var r: Dictionary = Net.rooms[ip]
		body.add_child(_btn("%s의 방   %d/%d명   %s" % [r["name"], r["n"], Net.MAX, ip], func(): Net.join_game(ip)))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	body.add_child(h)
	h.add_child(ip_e)
	h.add_child(_btn("주소로 참가", func(): Net.join_game(ip_e.text)))
