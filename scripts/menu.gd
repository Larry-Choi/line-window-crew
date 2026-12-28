extends PanelContainer
## "함께하기" 창(P): 이름과 작업복, 스팀 방·초대, 직접 연결, 음량.

const Rig := preload("res://scripts/rig.gd")
const INK := Color(0.07, 0.13, 0.17)
const HIVIS := Color(0.94, 0.31, 0.10)
var hud: Node
var name_e: LineEdit
var ip_e: LineEdit
var body: VBoxContainer
var suits: Array = []
var _built := ""
var direct := false           # 직접 연결 칸을 펼쳤다
var closed := Callable()      # 시작 화면에서 열었을 때 닫기 단추가 할 일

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
	head.add_child(hud.tie(_btn("", func(): closed.call() if closed.is_valid() else hud.close_all()), "닫기 (P)"))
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
		s.add_theme_stylebox_override("focus", hud.focus_sb)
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
		Net.steam.watch = false
		for e in [name_e, ip_e]:
			if e.is_inside_tree() and e.has_focus():
				e.release_focus()

func refresh() -> void:
	_paint()
	name_e.editable = not Net.active
	if not name_e.has_focus() and name_e.text != Game.nick:   # 스팀 이름을 받아 왔을 때
		name_e.text = Game.nick
	var typing: bool = ip_e.is_inside_tree() and ip_e.has_focus()
	if visible:
		Net.listen(not Net.active)
	if ip_e.get_parent():
		ip_e.get_parent().remove_child(ip_e)
	for c in body.get_children():
		c.queue_free()
	Net.steam.watch = visible and Net.steam.ok
	if Net.joining:
		body.add_child(_lab(Net.status, 18, true))
		body.add_child(_btn("취소", func(): Net.leave("참가를 취소했습니다")))
		return
	if Net.active:
		_in_room()
		return
	if Net.status != "":
		var st := _note(Net.status)
		st.add_theme_color_override("font_color", HIVIS)
		body.add_child(st)
	# 스팀: 친구 초대, 공유기 설정 필요 없음
	body.add_child(_lab("스팀 친구와", 18, true))
	if Net.steam.ok:
		for q in Net.steam.invites:
			body.add_child(_btn("%s 님의 초대 수락" % q["name"], func(): Net.steam.join(q["lobby"])))
		body.add_child(_btn("스팀으로 방 만들기 (최대 %d명)" % Net.MAX, func(): Net.steam.host()))
		var any := false
		for f in Net.steam.friends:
			if f["lobby"] > 0:
				any = true
				body.add_child(_btn("%s의 방에 참가" % f["name"], func(): Net.steam.join(f["lobby"])))
		if not any:
			body.add_child(_note("친구가 방을 만들면 여기에 뜹니다. 초대를 받아도 됩니다"))
	else:
		body.add_child(_note(Net.steam.why))
		body.add_child(_btn("스팀 다시 확인", func(): Net.steam.start()))
	body.add_child(_btn("직접 연결 %s" % ("접기" if direct else "(같은 공유기, 주소 입력)"), func():
		direct = not direct
		refresh()))
	if not direct:
		return
	body.add_child(_btn("직접 연결로 방 만들기", func(): Net.host_game()))
	if Net.rooms.is_empty():
		body.add_child(_note("같은 네트워크에서 방을 찾는 중입니다"))
	for ip in Net.rooms:
		var r: Dictionary = Net.rooms[ip]
		body.add_child(_btn("%s의 방   %d/%d명   %s" % [r["name"], r["n"], Net.MAX, ip], func(): Net.join_game(ip)))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	body.add_child(h)
	h.add_child(ip_e)
	if typing:
		ip_e.grab_focus.call_deferred()
	h.add_child(_btn("주소로 참가", func(): Net.join_game(ip_e.text)))

func _in_room() -> void:
	body.add_child(_lab(("내 방 (%d/%d명)" if not Net.client else Net.peers[1]["name"] + "의 방 (%d/%d명)") % [Net.peers.size(), Net.MAX], 18, true))
	var names: Array = []
	for id in Net.peers:
		names.append(Net.peers[id]["name"] + ("(방장)" if id == 1 else ""))
	body.add_child(_note(" · ".join(names)))
	if Net.client:
		body.add_child(_note("진행은 방장의 저장에 남습니다. 나가면 내 작업장이 그대로 돌아오고, 닦은 만큼 품삯을 받습니다"))
		body.add_child(_btn("나가기", func(): Net.leave("방에서 나왔습니다")))
		return
	if Net.via_steam:
		if Net.peers.size() < Net.MAX:
			body.add_child(_note("친구도 스팀과 이 게임을 켜 둔 상태에서 초대하세요"))
			var sc := ScrollContainer.new()
			sc.custom_minimum_size = Vector2(580, minf(230.0, 46.0 * maxi(1, Net.steam.friends.size())))
			sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			body.add_child(sc)
			var v := VBoxContainer.new()
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			v.add_theme_constant_override("separation", 5)
			sc.add_child(v)
			if Net.steam.friends.is_empty():
				v.add_child(_note("접속 중인 스팀 친구가 없습니다"))
			for f in Net.steam.friends:
				var sent: bool = Net.steam.invited.has(f["id"])
				v.add_child(_btn("%s   %s" % [f["name"], "초대 보냄 · 다시 보내기" if sent else ("게임 켜 둠 · 초대" if f["playing"] else "초대")], func(): Net.steam.invite(f["id"])))
			body.add_child(_btn("스팀 창에서 초대", func(): Net.steam.overlay()))
	else:
		var ips: Array = Net.lan_ips()
		body.add_child(_note("같은 와이파이·공유기: 친구 화면의 방 목록에 바로 뜹니다. 안 뜨면 이 주소를 알려 주세요: %s" % ", ".join(ips.slice(0, 3))))
		if Net.public_ip != "":
			body.add_child(_note("인터넷 친구: %s (공유기에 문을 자동으로 열었습니다)" % Net.public_ip))
		else:
			body.add_child(_note("인터넷 친구는 스팀 방을 쓰는 게 쉽습니다. 직접 연결로 하려면 공유기에서 UDP %d 포트를 이 컴퓨터로 넘겨 주세요" % Net.PORT))
	body.add_child(_btn("방 닫기", func(): Net.leave("방을 닫았습니다")))
