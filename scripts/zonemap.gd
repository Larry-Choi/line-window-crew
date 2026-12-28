extends PanelContainer
## 구역 지도(Tab): 두 벽을 10 km 구역 17곳씩으로 나눠 얼마나 닦였는지, 얼마나 남았는지 보여 준다.
## 구역을 누르면 아래에 100 m 판 500칸이 펼쳐진다. 여기서 열차를 타고, 초대형 장비를 사서 쏜다.

const INK := Color(0.07, 0.13, 0.17)
const HIVIS := Color(0.94, 0.31, 0.10)
const SAND := Color(0.50, 0.39, 0.28)
const CLEAN := Color(0.40, 0.80, 0.95)
const GOLD := Color(1.0, 0.80, 0.25)

var hud: CanvasLayer
var canvas: Control
var over: Control               # 패드 커서
var total_l: Label
var name_l: Label
var pct_l: Label
var bar: ProgressBar
var info_l: Label
var tip_l: Label
var ride_b: Button
var home_b: Button
var pass_b: Button
var devs: Array = []            # [{buy, aim, l}]
var sel := 8                    # 고른 구역
var sel_x := 0.0                # 고른 자리(x)
var hover := {}                 # {side, x, y(판일 때), panel}
var aim := -1                   # 겨누는 장비
var cur := Vector2(800, 450)
var _part := {}                 # 판 → 닦는 중인 섹터들의 면적
var _t := 0.0
var _btns: Array = []

func _sb(c: Color, r := 8, m := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.set_content_margin_all(m)
	return s

func _ready() -> void:
	add_theme_stylebox_override("panel", _sb(Color(INK, 0.97), 12, 20))
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 44
	offset_right = -44
	offset_top = 34
	offset_bottom = -34
	visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	v.add_child(head)
	head.add_child(hud._lab("구역 지도", 28, Color.WHITE, true))
	total_l = hud._lab("", 17, Color(1.0, 0.85, 0.66))
	total_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	total_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(total_l)
	head.add_child(hud.tie(_btn("", func(): hud.close_all()), "닫기 (Tab)"))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	canvas = Control.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.custom_minimum_size = Vector2(900, 560)
	canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.draw.connect(_draw_map)
	canvas.gui_input.connect(_on_canvas)
	canvas.mouse_exited.connect(func(): hover = {})
	h.add_child(canvas)
	var r := VBoxContainer.new()
	r.custom_minimum_size = Vector2(430, 0)
	r.add_theme_constant_override("separation", 6)
	h.add_child(r)
	name_l = hud._lab("", 24, Color.WHITE, true)
	r.add_child(name_l)
	pct_l = hud._lab("", 17, CLEAN, true)
	r.add_child(pct_l)
	bar = hud._bar(CLEAN, 12)
	r.add_child(bar)
	info_l = hud._lab("", 15, Color(0.86, 0.90, 0.92))
	info_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_l.custom_minimum_size = Vector2(430, 0)
	r.add_child(info_l)
	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 6)
	r.add_child(rh)
	ride_b = _btn("", _ride)
	ride_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rh.add_child(ride_b)
	home_b = _btn("기지로", func(): _go(Game.BASE_ST, 1))
	rh.add_child(home_b)
	pass_b = _btn("", func(): Game.order("pass"))
	r.add_child(pass_b)
	var sp := HSeparator.new()
	sp.modulate = Color(1, 1, 1, 0.25)
	r.add_child(sp)
	r.add_child(hud._lab("초대형 장비", 19, Color.WHITE, true))
	for i in Game.MEGA.size():
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		r.add_child(box)
		var l: Label = hud._lab("", 14, Color(0.86, 0.90, 0.92))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(430, 0)
		box.add_child(l)
		var bh := HBoxContainer.new()
		bh.add_theme_constant_override("separation", 6)
		box.add_child(bh)
		var a := _btn("", func(): _aim(i))
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var b := _btn("", func(): Game.order("mega", i))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bh.add_child(a)
		bh.add_child(b)
		devs.append({"l": l, "aim": a, "buy": b})
	tip_l = hud._lab("", 15, Color(1.0, 0.85, 0.66))
	v.add_child(tip_l)
	over = Control.new()
	over.set_anchors_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.top_level = true
	over.draw.connect(func():
		if Keys.pad:
			var c := cur
			over.draw_arc(c, 15.0, 0.0, TAU, 28, INK, 6.0, true)
			over.draw_arc(c, 15.0, 0.0, TAU, 28, Color.WHITE, 2.5, true)
			over.draw_circle(c, 3.0, HIVIS))
	add_child(over)

func _btn(t: String, act: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 15)
	hud._style_button(b)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var s: StyleBoxFlat = b.get_theme_stylebox(st).duplicate()
		s.set_content_margin_all(7)
		b.add_theme_stylebox_override(st, s)
	b.pressed.connect(func():
		Game.sound.emit("click")
		act.call()
		_refresh())
	_btns.append(b)
	return b

func open(on: bool) -> void:
	visible = on
	aim = -1
	hover = {}
	if on:
		var p = hud.player
		var x: float = p.feet().x if p.mode != 3 else Game.truck_x
		sel = Game.zone_of(x, p.side)
		sel_x = clampf(x, Game.X0, Game.X1)
		cur = get_viewport_rect().size * Vector2(0.4, 0.5)
		_scan()
		_refresh()

# ── 자리 계산 ──
func _band(side: int) -> Rect2:   # 위쪽 줄: 북벽, 남벽
	var w := canvas.size.x
	return Rect2(0.0, 24.0 if side < 0 else 194.0, w, 112.0)

func _grid() -> Rect2:
	var h := canvas.size.y
	return Rect2(0.0, 356.0, canvas.size.x, maxf(120.0, h - 356.0 - 30.0))

func _side() -> int:
	return 1 if sel < 17 else -1

func _zone_x() -> float:
	return Game.X0 + (sel % 17) * 10000.0

func _at(q: Vector2) -> Dictionary:
	for sd in [-1, 1]:
		var b := _band(sd)
		if b.has_point(q):
			return {"side": sd, "x": Game.X0 + (q.x - b.position.x) / b.size.x * Game.LINE_LEN}
	var g := _grid()
	if g.has_point(q):
		var x := _zone_x() + (q.x - g.position.x) / g.size.x * 10000.0
		var y := (1.0 - (q.y - g.position.y) / g.size.y) * 500.0
		return {"side": _side(), "x": x, "y": y, "panel": Game.panel_of(x, y, _side())}
	return {}

func _on_canvas(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		hover = _at(e.position)
		canvas.queue_redraw()
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_LEFT:
			_click(_at(e.position))
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			aim = -1
			_refresh()

func _click(h: Dictionary) -> void:
	if h.is_empty():
		return
	if aim >= 0:
		var xi := clampi(int((h["x"] - Game.X0) / Game.SEC), 0, Game.WCOLS - 1)
		hud.world.mega.mine = true
		Game.order("fire", aim + (10 if h["side"] < 0 else 0) + 100 * xi)
		aim = -1
		hud.close_all()
		return
	Game.sound.emit("click")
	sel = Game.zone_of(h["x"], h["side"])
	sel_x = h["x"]
	_scan()
	_refresh()

func _aim(i: int) -> void:
	aim = -1 if aim == i else i

# ── 철도 ──
func _dest() -> int:
	return Game.BASE_ST if absf(sel_x) < 120.0 else Game.gate_at(sel_x)

func _ride() -> void:
	_go(_dest(), _side())

func _go(to: int, side: int) -> void:
	var from: int = hud.player.station_here()
	if from < 0 or from == to:
		return
	if Game.money + 1e-6 < Game.fare(to, from):
		return
	hud.player.ride_side = side
	hud.close_all()
	Game.order("train", to * 1000 + from)

# ── 새로 고침 ──
func _scan() -> void:   # 닦는 중인 섹터의 면적을 판별로 모은다
	_part.clear()
	for k in Game.partial_n:
		var c: int = k / Game.SROWS
		var p: int = Game._west(c) * 5 + (k % Game.SROWS) / 10
		_part[p] = _part.get(p, 0.0) + Game.partial_n[k] * Game.CELL_AREA

func _panel_k(p: int) -> float:
	return Game.panel_k(p, _part.get(p, 0.0))

func _pc(k: float) -> String:
	var v := k * 100.0
	return "100%" if v >= 99.9999 else (("%.1f%%" % v) if v >= 1.0 else (("%.2f%%" % v) if v >= 0.01 else (("%.4f%%" % v) if v > 0.0 else "0%")))

func _refresh() -> void:
	var done := Game.area_done()
	var eta := Game.dur((Game.GOAL - done) / Game.rate_ema) if Game.rate_ema > 0.01 else ""
	total_l.text = "전체 %s · %s m² 닦음 · 남벽 %s · 북벽 %s%s" % [_pc(done / Game.GOAL), Game.fmt(floor(done)), _pc(Game.side_done(1)), _pc(Game.side_done(-1)), " · 이 속도면 %s" % eta if eta != "" else ""]
	var z: Array = Game.ZONES[sel]
	var kd: Array = Game.ZONE_KIND[z[1]]
	var a := Game.zone_area(sel)
	var left := maxf(0.0, Game.ZONE_AREA - a)
	var full: bool = Game.zones.has(sel)
	name_l.text = "%s %s" % ["남벽" if sel < 17 else "북벽", z[0]]
	pct_l.text = "%s 닦음 · %d~%d km 지점" % [_pc(a / Game.ZONE_AREA), (sel % 17) * 10, (sel % 17) * 10 + 10]
	bar.value = a / Game.ZONE_AREA
	var worth: float = left * Game.pay() * 2.25 * (1.0 if sel < 17 else Game.NORTH_PAY)
	var t := "남은 유리 %s m² (섹터 %s칸)" % [Game.fmt(floor(left)), Game.fmt(Game.ZONE_SECS - Game.zone_n[sel])]
	if left > 0.0:
		t += "\n손으로 다 닦으면 약 %s 리얄" % Game.fmt(floor(worth))
		if Game.auto_rate() > 0.5:
			t += " · 로봇만으로 %s" % Game.dur(left / (Game.auto_rate() * Game.robot_weather()))
	t += "\n%s: %s +%d%% (두 벽 전체)" % ["완료 보너스 적용 중" if full else "다 닦으면", kd[0], int(round(kd[1] * 100.0))]
	info_l.text = t
	# 열차
	var from: int = hud.player.station_here()
	var to := _dest()
	var f := Game.fare(to, maxi(from, 0)) if from >= 0 else 0.0
	if from < 0:
		var nr: Array = hud.player.nearest_station()
		ride_b.text = "열차: 역 입구에서 탑니다 (가장 가까운 역 %d m)" % int(nr[1])
	elif from == to:
		ride_b.text = "지금 %s에 있습니다" % Game.st_name(to)
	else:
		ride_b.text = "열차 타기 → %s %s   %s" % [Game.st_name(to), "" if to == Game.BASE_ST else ("남벽" if _side() > 0 else "북벽"), "정기권" if Game.rail_pass else "%s 리얄" % Game.fmt(f)]
	ride_b.disabled = from < 0 or from == to or Game.money < f
	home_b.disabled = from < 0 or from == Game.BASE_ST or Game.money < Game.fare(Game.BASE_ST, maxi(from, 0))
	pass_b.visible = not Game.rail_pass
	pass_b.text = "철도 정기권   %s 리얄 (그 뒤로 요금 없음)" % Game.fmt(Game.PASS_COST)
	pass_b.disabled = Game.money < Game.PASS_COST
	# 초대형 장비
	var open_: bool = Game.mega_open()
	for i in devs.size():
		var m: Dictionary = Game.MEGA[i]
		var lv: int = Game.mega_lv[i]
		var d: Dictionary = devs[i]
		if not open_:
			d["l"].text = "%s: 손으로 %s m²를 닦으면 개통합니다 (지금 %s)" % [m["name"], Game.fmt(Game.MEGA_NEED), Game.fmt(floor(Game.hand_cleaned))]
		else:
			d["l"].text = "%s%s · %s. 한 번에 %s%s, 재장전 %d초" % [m["name"], " %d단계" % lv if lv > 0 else "", m["note"], _len(Game.mega_len(i, maxi(1, lv))), " × 두 벽" if m["both"] else "", int(Game.mega_wait(i))]
		d["aim"].disabled = lv < 1 or Game.mega_cd[i] > 0.0
		d["aim"].text = "아직 없음" if lv < 1 else ("재장전 %d초" % int(ceil(Game.mega_cd[i])) if Game.mega_cd[i] > 0.0 else ("지도에서 자리를 고르세요" if aim == i else "겨누기"))
		var mx: bool = lv >= Game.MEGA_MAX
		d["buy"].text = "최대" if mx else ("%s %s 리얄" % ["구입" if lv == 0 else "%d단계 (%s)" % [lv + 1, _len(Game.mega_len(i, lv + 1))], Game.fmt(Game.mega_cost(i))])
		d["buy"].disabled = mx or not open_ or Game.money < Game.mega_cost(i)
	tip_l.text = Keys.hint(_tip())
	canvas.queue_redraw()

func _len(m: float) -> String:
	return "%.1f km" % (m / 1000.0) if m >= 1000.0 else "%d m" % int(m)

func _tip() -> String:
	if aim >= 0:
		return "%s: 닦을 자리를 누르면 발사합니다. 오른쪽 버튼으로 취소" % Game.MEGA[aim]["name"]
	if hover.has("panel"):
		var p: int = hover["panel"]
		var k := _panel_k(p)
		var row := p % 5
		var x: float = (hover["x"] - Game.X0) / 1000.0
		var worth: float = (1.0 - k) * 10000.0 * Game.pay() * Game.height_mult(row * 100.0 + 50.0) * (1.0 if hover["side"] > 0 else Game.NORTH_PAY)
		return "%.1f km 지점, 높이 %d~%d m · %s 닦음 · 남은 유리 %s m² · 손으로 닦으면 약 %s 리얄" % [floor(x * 10.0) / 10.0, row * 100, row * 100 + 100, _pc(k), Game.fmt(floor((1.0 - k) * 10000.0)), Game.fmt(floor(worth))]
	if hover.has("x"):
		var z := Game.zone_of(hover["x"], hover["side"])
		return "%s %s · %s · 누르면 자세히" % ["남벽" if z < 17 else "북벽", Game.ZONES[z][0], _pc(Game.zone_area(z) / Game.ZONE_AREA)]
	return "위는 두 벽 전체, 아래는 고른 구역의 100 m 판입니다. 누르면 그 구역을 봅니다"

func _process(dt: float) -> void:
	if not visible:
		return
	if Keys.pad:
		var mv := Input.get_vector("left", "right", "fwd", "back")
		cur = (cur + mv * mv.length() * 900.0 * dt).clamp(Vector2.ZERO, get_viewport_rect().size)
		hover = _at(cur - canvas.global_position)
		if Input.is_action_just_pressed("ui_accept"):
			_pad_click()
		canvas.queue_redraw()
	over.queue_redraw()
	_t += dt
	if _t > 0.25:
		_t = 0.0
		_scan()
		_refresh()

func _pad_click() -> void:
	for b in _btns:
		if b.is_visible_in_tree() and b.get_global_rect().has_point(cur):
			if not b.disabled:
				b.pressed.emit()
			return
	_click(_at(cur - canvas.global_position))

# ── 그리기 ──
func _text(p: Vector2, t: String, sz: int, c: Color, w := -1.0, al := HORIZONTAL_ALIGNMENT_LEFT, bold := false) -> void:
	canvas.draw_string(hud.world.font_bold if bold else hud.world.font, p, t, al, w, sz, c)

func _draw_map() -> void:
	var w := canvas.size.x
	var cw := w / 17.0
	for sd in [-1, 1]:
		var b := _band(sd)
		_text(Vector2(0, b.position.y - 8), "북벽 (그늘, 단가 1.5배)" if sd < 0 else "남벽", 15, Color.WHITE, -1.0, HORIZONTAL_ALIGNMENT_LEFT, true)
		if sd < 0:
			var lx := w
			for q in [["기지", HIVIS], ["로봇 본대", Color(1.0, 0.62, 0.20)], ["나", Color.WHITE]]:
				var tw: float = hud.world.font.get_string_size(q[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
				lx -= tw
				_text(Vector2(lx, b.position.y - 8), q[0], 13, Color(0.80, 0.86, 0.90))
				lx -= 12.0
				canvas.draw_colored_polygon(PackedVector2Array([Vector2(lx, b.position.y - 18), Vector2(lx + 5, b.position.y - 9), Vector2(lx - 5, b.position.y - 9)]), q[1])
				lx -= 16.0
		for i in 17:
			var z: int = i + (0 if sd > 0 else 17)
			var r := Rect2(b.position.x + i * cw + 1.5, b.position.y, cw - 3.0, b.size.y)
			var k: float = Game.zone_area(z) / Game.ZONE_AREA
			canvas.draw_rect(r, SAND)
			for g in 4:
				canvas.draw_line(Vector2(r.position.x, r.position.y + r.size.y * (g + 1) / 5.0), Vector2(r.end.x, r.position.y + r.size.y * (g + 1) / 5.0), Color(0, 0, 0, 0.12))
			if k > 0.0:
				var fh := maxf(2.0, r.size.y * k)
				canvas.draw_rect(Rect2(r.position.x, r.end.y - fh, r.size.x, fh), CLEAN)
			var full: bool = Game.zones.has(z)
			if full:
				canvas.draw_rect(r.grow(-1.5), GOLD, false, 3.0)
			if z == sel:
				canvas.draw_rect(r.grow(1.5), Color.WHITE, false, 3.0)
			var tc := Color.WHITE if k < 0.55 else INK
			_text(Vector2(r.position.x, r.position.y + 21), "★" if full else "%d" % (i + 1), 15, tc if not full else INK, r.size.x, HORIZONTAL_ALIGNMENT_CENTER, true)
			_text(Vector2(r.position.x, r.position.y + r.size.y * 0.62), _pc(k), 15 if k >= 0.01 or k == 0.0 else 13, tc, r.size.x, HORIZONTAL_ALIGNMENT_CENTER, true)
		# 눈금과 이름
	for i in 18:
		_text(Vector2(clampf(i * cw - 24.0, 0.0, w - 48.0), 158.0), "%d km" % (i * 10), 12, Color(0.66, 0.73, 0.77), 48.0, HORIZONTAL_ALIGNMENT_CENTER if i > 0 and i < 17 else (HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT))
	# 표시: 기지, 로봇 본대, 동료, 나
	var mark := func(x: float, sd: int, c: Color, rad: float) -> void:
		var b := _band(sd)
		var q := Vector2((x - Game.X0) / Game.LINE_LEN * w, b.end.y + 5.0)
		canvas.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -rad), q + Vector2(rad, rad), q + Vector2(-rad, rad)]), c)
	mark.call(0.0, 1, HIVIS, 5.0)
	if Game.auto_rate() * Game.robot_weather() - Game.crew_rate > 1.0 and Game.front_n < Game.COLS:
		var fa: Array = Game.front_at()
		mark.call(fa[0], fa[1], Color(1.0, 0.62, 0.20), 6.0)
	for id in Net.avatars:
		if Net.avatars[id].fresh:
			mark.call(Net.avatars[id].rig.s.feet().x, Net.avatars[id].rig.s.side, Net.avatars[id].tag.modulate, 7.0)
	var pl = hud.player
	if pl.mode != 3:
		mark.call(pl.feet().x, pl.side, Color.WHITE, 7.0)
	# 겨누는 범위
	if aim >= 0 and hover.has("x"):
		var xi := clampi(int((hover["x"] - Game.X0) / Game.SEC), 0, Game.WCOLS - 1)
		var rg := Game.mega_cols(aim, xi)
		for sd in [-1, 1]:
			if sd == hover["side"] or Game.MEGA[aim]["both"]:
				var b := _band(sd)
				var x0 := rg.x / float(Game.WCOLS) * w
				var x1 := maxf(x0 + 3.0, rg.y / float(Game.WCOLS) * w)
				canvas.draw_rect(Rect2(x0, b.position.y - 4.0, x1 - x0, b.size.y + 8.0), Color(1.0, 0.45, 0.12, 0.45))
				canvas.draw_rect(Rect2(x0, b.position.y - 4.0, x1 - x0, b.size.y + 8.0), HIVIS, false, 2.0)
	# 고른 구역의 판
	var g := _grid()
	var zx := _zone_x()
	_text(Vector2(0, g.position.y - 12), "%s %s · 한 칸 = 100 m × 100 m 판" % ["남벽" if sel < 17 else "북벽", Game.ZONES[sel][0]], 15, Color.WHITE, -1.0, HORIZONTAL_ALIGNMENT_LEFT, true)
	var pw := g.size.x / 100.0
	var ph := g.size.y / 5.0
	var q0: int = (sel % 17) * 100 + (0 if sel < 17 else 1700)
	for i in 100:
		for row in 5:
			var p := (q0 + i) * 5 + row
			var k := _panel_k(p)
			var r := Rect2(g.position.x + i * pw + 0.6, g.end.y - (row + 1) * ph + 0.8, pw - 1.2, ph - 1.6)
			canvas.draw_rect(r, SAND if k <= 0.0 else SAND.lerp(CLEAN, 0.25 + 0.75 * k))
			if Game.panel_n[p] >= 100:
				canvas.draw_rect(r, CLEAN)
			elif k > 0.0:   # 닦은 만큼 차오르는 막대
				canvas.draw_rect(Rect2(r.position.x, r.end.y - 5.0, r.size.x * k, 5.0), Color.WHITE)
	for i in 11:
		_text(Vector2(clampf(i * g.size.x / 10.0 - 30.0, 0.0, w - 60.0), g.end.y + 18.0), "%d km" % ((sel % 17) * 10 + i), 12, Color(0.66, 0.73, 0.77), 60.0, HORIZONTAL_ALIGNMENT_CENTER if i > 0 and i < 10 else (HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT))
	if hover.has("panel"):
		var hp: int = hover["panel"]
		var hi := hp / 5 - q0
		canvas.draw_rect(Rect2(g.position.x + hi * pw, g.end.y - (hp % 5 + 1) * ph, pw, ph), Color.WHITE, false, 2.0)
	if pl.mode != 3 and Game.zone_of(pl.feet().x, pl.side) == sel:
		var f: Vector3 = pl.feet()
		var me := Vector2((f.x - zx) / 10000.0 * g.size.x, g.end.y - clampf(f.y, 0.0, 500.0) / 500.0 * g.size.y)
		canvas.draw_circle(me, 7.0, INK)
		canvas.draw_circle(me, 5.0, Color.WHITE)
	if aim >= 0 and hover.has("x"):
		var xi2 := clampi(int((hover["x"] - Game.X0) / Game.SEC), 0, Game.WCOLS - 1)
		var rg2 := Game.mega_cols(aim, xi2)
		if hover["side"] == _side() or Game.MEGA[aim]["both"]:
			var a := clampf((Game.X0 + rg2.x * 10.0 - zx) / 10000.0, 0.0, 1.0) * g.size.x
			var e := clampf((Game.X0 + rg2.y * 10.0 - zx) / 10000.0, 0.0, 1.0) * g.size.x
			if e > a:
				canvas.draw_rect(Rect2(a, g.position.y, e - a, g.size.y), Color(1.0, 0.45, 0.12, 0.40))
				canvas.draw_rect(Rect2(a, g.position.y, e - a, g.size.y), HIVIS, false, 2.0)
