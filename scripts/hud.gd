extends CanvasLayer
## 화면 표시와 상점 창.

const INK := Color(0.07, 0.13, 0.17)
const HIVIS := Color(0.94, 0.31, 0.10)
const MUTE := Color(0.66, 0.73, 0.77)

var world: Node
var player: Node
var root: Control
var money_l: Label
var bucket_bar: ProgressBar
var fuel_l: Label
var fuel_bar: ProgressBar
var bucket_l: Label
var stat_l: Label
var prog_l: Label
var prog_sub: Label
var prompt_l: Label
var prompt_box: PanelContainer
var cross: Label
var toasts: VBoxContainer
var shop: PanelContainer
var shop_title: Label
var shop_list: VBoxContainer
var shop_id := ""
var _rows: Array = []
var _floats: Array = []
var help: PanelContainer
var mode_l: Label
var _t := 0.0
var combo_l: Label
var goal_box: VBoxContainer
var _goals: Array = []        # [{l, bar}]
var job_box: PanelContainer
var job_l: Label
var job_sub: Label
var job_bar: ProgressBar
var medal_l: Label
var compass: Control
var fade_r: ColorRect
var rush_edge: Panel
var unload_bar: ProgressBar
var clock_l: Label
var menu: PanelContainer
var team_box: PanelContainer
var team_l: Array = []
var tr: PanelContainer
var map_box: Control
var _map_img: Image
var _map_tex: ImageTexture
var _map_t := 0.0
var _map_c0 := 0
var _map_r0 := 0
var _map_l: Label
const MAP_C := 60          # 지도에 보이는 열과 행(한 칸 = 10 m 섹터)
const MAP_R := 20

func _panel(alpha := 0.88, pad := 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(INK, alpha)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(pad)
	return sb

func _lab(text: String, size: int, col := Color.WHITE, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if bold:
		l.add_theme_font_override("font", world.font_bold)
	return l

func _ready() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# 왼쪽 위: 잔고와 통
	var tl := PanelContainer.new()
	tl.add_theme_stylebox_override("panel", _panel())
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left := VBoxContainer.new()
	left.position = Vector2(16, 16)
	left.add_theme_constant_override("separation", 8)
	root.add_child(left)
	left.add_child(tl)
	team_box = PanelContainer.new()
	team_box.add_theme_stylebox_override("panel", _panel(0.80, 10))
	left.add_child(team_box)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 1)
	team_box.add_child(tv)
	for i in 3:
		var a := _lab("", 15, Color.WHITE, true)
		var b2 := _lab("", 13, MUTE)
		tv.add_child(a)
		tv.add_child(b2)
		team_l.append([a, b2])
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	tl.add_child(v)
	v.add_child(_lab("잔고", 13, MUTE))
	money_l = _lab("0 리얄", 34, Color.WHITE, true)
	v.add_child(money_l)
	bucket_l = _lab("통 0 / 25 m²", 15, Color.WHITE, true)
	v.add_child(bucket_l)
	bucket_bar = ProgressBar.new()
	bucket_bar.custom_minimum_size = Vector2(230, 12)
	bucket_bar.show_percentage = false
	bucket_bar.max_value = 1.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.2, 0.27, 0.31)
	bg.set_corner_radius_all(3)
	bucket_bar.add_theme_stylebox_override("background", bg)
	v.add_child(bucket_bar)
	fuel_l = _lab("", 13, MUTE)
	v.add_child(fuel_l)
	fuel_bar = ProgressBar.new()
	fuel_bar.custom_minimum_size = Vector2(230, 7)
	fuel_bar.show_percentage = false
	fuel_bar.max_value = 1.0
	fuel_bar.add_theme_stylebox_override("background", bg)
	var ff := StyleBoxFlat.new()
	ff.bg_color = Color(1.0, 0.62, 0.18)
	ff.set_corner_radius_all(3)
	fuel_bar.add_theme_stylebox_override("fill", ff)
	v.add_child(fuel_bar)
	combo_l = _lab("", 17, Color(1.0, 0.83, 0.3), true)
	v.add_child(combo_l)
	stat_l = _lab("", 13, MUTE)
	v.add_child(stat_l)
	medal_l = _lab("", 13, Color(0.55, 0.92, 1.0))
	v.add_child(medal_l)
	var sepr := HSeparator.new()
	sepr.modulate = Color(1, 1, 1, 0.25)
	v.add_child(sepr)
	goal_box = VBoxContainer.new()
	goal_box.add_theme_constant_override("separation", 1)
	v.add_child(goal_box)
	goal_box.add_child(_lab("다음 목표", 13, MUTE))
	for i in 2:
		var gl := _lab("", 14)
		var gb := _bar(Color(0.25, 0.78, 0.42) if i == 0 else Color(0.95, 0.60, 0.15), 7)
		goal_box.add_child(gl)
		goal_box.add_child(gb)
		_goals.append({"l": gl, "bar": gb})
	# 오른쪽 위: 전체 진행도
	tr = PanelContainer.new()
	tr.add_theme_stylebox_override("panel", _panel())
	tr.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tr.position = Vector2(-16, 16)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tr)
	var v2 := VBoxContainer.new()
	v2.add_theme_constant_override("separation", 0)
	tr.add_child(v2)
	v2.add_child(_lab("더 라인 170 km × 500 m × 두 장벽", 13, MUTE))
	prog_l = _lab("0.000000 %", 30, Color.WHITE, true)
	v2.add_child(prog_l)
	prog_sub = _lab("", 13, Color(1.0, 0.85, 0.66))
	v2.add_child(prog_sub)
	_build_map(v2)
	# 그 아래: 의뢰
	job_box = PanelContainer.new()
	var jb := _panel(0.90)
	jb.border_width_left = 5
	jb.border_color = Color(0.25, 0.80, 1.0)
	job_box.add_theme_stylebox_override("panel", jb)
	job_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	job_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	job_box.position = Vector2(-16, 250)
	job_box.visible = false
	root.add_child(job_box)
	var v3 := VBoxContainer.new()
	v3.add_theme_constant_override("separation", 3)
	job_box.add_child(v3)
	job_l = _lab("", 18, Color.WHITE, true)
	v3.add_child(job_l)
	job_bar = _bar(Color(0.25, 0.80, 1.0), 9)
	job_bar.custom_minimum_size.x = 290
	v3.add_child(job_bar)
	job_sub = _lab("", 13, MUTE)
	v3.add_child(job_sub)
	# 위 가운데: 나침반
	compass = Control.new()
	compass.set_anchors_preset(Control.PRESET_CENTER_TOP)
	compass.custom_minimum_size = Vector2(560, 46)
	compass.size = Vector2(560, 46)
	root.add_child(compass)
	compass.offset_left = -280
	compass.offset_right = 280
	compass.offset_top = 14
	compass.offset_bottom = 60
	compass.draw.connect(_draw_compass)
	clock_l = _lab("", 14, Color(1.0, 0.95, 0.84), true)
	clock_l.add_theme_constant_override("outline_size", 6)
	clock_l.add_theme_color_override("font_outline_color", Color(INK, 0.85))
	clock_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_l.set_anchors_preset(Control.PRESET_CENTER_TOP)
	clock_l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	root.add_child(clock_l)
	clock_l.offset_top = 64
	# 러시 테두리와 통 비우기 막대
	rush_edge = Panel.new()
	rush_edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	var re := StyleBoxFlat.new()
	re.draw_center = false
	re.border_color = Color(1.0, 0.72, 0.16, 0.85)
	re.set_border_width_all(10)
	re.border_blend = true
	rush_edge.add_theme_stylebox_override("panel", re)
	rush_edge.visible = false
	root.add_child(rush_edge)
	unload_bar = _bar(Color(1.0, 0.75, 0.20), 16)
	unload_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	unload_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	unload_bar.custom_minimum_size.x = 340
	unload_bar.offset_top = -124
	unload_bar.offset_bottom = -108
	root.add_child(unload_bar)
	# 가운데: 조준점, 아래: 안내
	cross = _lab("+", 22, Color(1, 1, 1, 0.85), true)
	cross.add_theme_constant_override("outline_size", 5)
	cross.add_theme_color_override("font_outline_color", Color(INK, 0.7))
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.position -= Vector2(6, 16)
	root.add_child(cross)
	prompt_box = PanelContainer.new()
	prompt_box.add_theme_stylebox_override("panel", _panel(0.88, 8))
	prompt_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	prompt_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	prompt_box.position.y = -56
	prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(prompt_box)
	prompt_l = _lab("", 17, Color.WHITE, true)
	prompt_box.add_child(prompt_l)
	toasts = VBoxContainer.new()
	toasts.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	toasts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toasts.position = Vector2(16, -16)
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toasts)
	mode_l = _lab("", 13, Color(1, 1, 1, 0.8))
	mode_l.add_theme_constant_override("outline_size", 5)
	mode_l.add_theme_color_override("font_outline_color", Color(INK, 0.8))
	mode_l.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	mode_l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	mode_l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(mode_l)
	mode_l.offset_right = -16
	mode_l.offset_bottom = -12
	_build_shop()
	_build_help()
	menu = load("res://scripts/menu.gd").new()
	menu.hud = self
	root.add_child(menu)
	fade_r = ColorRect.new()
	fade_r.color = Color(0.02, 0.03, 0.04, 0.0)
	fade_r.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(fade_r)
	for c in root.get_children():
		if c != shop and c != menu:
			_ignore_mouse(c)
	Game.toast.connect(show_toast)

# 벽 지도: 내 둘레 600 × 200 m를 섹터 칸으로 펼친 그림. 닦인 섹터가 밝다
func _build_map(v: VBoxContainer) -> void:
	map_box = VBoxContainer.new()
	map_box.add_theme_constant_override("separation", 2)
	v.add_child(map_box)
	_map_l = _lab("벽 지도 (Tab)", 12, MUTE)
	map_box.add_child(_map_l)
	_map_img = Image.create(MAP_C, MAP_R, false, Image.FORMAT_L8)
	_map_tex = ImageTexture.create_from_image(_map_img)
	var t := TextureRect.new()
	t.name = "T"
	t.texture = _map_tex
	t.custom_minimum_size = Vector2(300, 100)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment(){ float k=texture(TEXTURE,UV).r; vec2 g=abs(fract(UV*vec2(60.0,20.0))-0.5); float line=step(0.42,max(g.x,g.y))*0.10; COLOR=vec4(mix(vec3(0.40,0.32,0.23),vec3(0.42,0.80,0.95),k)-line,1.0); }"
	var m := ShaderMaterial.new()
	m.shader = sh
	t.material = m
	map_box.add_child(t)
	var o := Control.new()
	o.name = "O"
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.draw.connect(_draw_map.bind(o))
	t.add_child(o)

func _refresh_map() -> void:
	var p: Vector3 = player.feet() if player.mode != 3 else Vector3(world.crew._last.get(1, Vector3.ZERO).x, 0, 0)
	var sd: int = player.side
	var c: int = Game.col_of(clampf(p.x, 0.0, Game.LINE_LEN - 1.0), sd)
	var lo: int = 0 if sd > 0 else Game.WCOLS
	_map_c0 = clampi(c - MAP_C / 2, lo, lo + Game.WCOLS - MAP_C)
	_map_r0 = clampi(int(maxf(0.0, p.y) / 10.0) - MAP_R / 3, 0, 50 - MAP_R)
	_map_l.text = "벽 지도 (Tab)   폭 600 m · 높이 %d~%d m" % [_map_r0 * 10, (_map_r0 + MAP_R) * 10]
	_map_img.fill(Color.BLACK)
	var a := _map_c0
	while a < _map_c0 + MAP_C:
		var n: int = mini(1000 - a % 1000, _map_c0 + MAP_C - a)
		_map_img.blit_rect(world.smap_img, Rect2i(a % 1000, (a / 1000) * 50 + _map_r0, n, MAP_R), Vector2i(a - _map_c0, 0))
		a += n
	for k in Game.partial_n:
		var q: int = k / 50 - _map_c0
		var rr: int = k % 50 - _map_r0
		if q >= 0 and q < MAP_C and rr >= 0 and rr < MAP_R:
			var f: float = float(Game.partial_n[k]) / Game.SEC_CELLS
			_map_img.set_pixel(q, rr, Color(f, f, f))
	for q in MAP_C:
		if Game.in_front(_map_c0 + q):
			_map_img.fill_rect(Rect2i(q, 0, 1, MAP_R), Color.WHITE)
	_map_img.flip_y()
	_map_tex.update(_map_img)

func _draw_map(o: Control) -> void:
	var sz := o.size
	var sd: int = player.side
	var pt := func(x: float, y: float) -> Vector2:
		var cx: float = x / 10.0 if sd > 0 else Game.COLS - x / 10.0
		return Vector2((cx - _map_c0) / MAP_C * sz.x, (1.0 - (y / 10.0 - _map_r0) / MAP_R) * sz.y)
	var rc := Rect2(Vector2.ZERO, sz).grow(1.0)
	for u in world.crew.units:
		if u["side"] == sd and not u["new"]:
			var q: Vector2 = pt.call(u["p"].x, u["p"].y)
			if rc.has_point(q):
				if u["k"] == 4:
					o.draw_line(pt.call(u["p"].x, _map_r0 * 10.0), pt.call(u["p"].x, maxf(_map_r0 * 10.0, 50.0)), Color(1.0, 0.45, 0.10), 2.0)
				else:
					o.draw_circle(q, 2.4, Color(1.0, 0.45, 0.10))
	for g in world.crew.guns:
		if g["side"] == sd:
			var q2: Vector2 = pt.call(g["x"], 2.0)
			if rc.has_point(q2):
				o.draw_rect(Rect2(q2 - Vector2(2, 4), Vector2(4, 4)), Color(0.25, 0.9, 1.0) if not g["idle"] else Color(1.0, 0.7, 0.1))
	if not Game.flag.is_empty() and int(Game.flag["side"]) == sd:
		var q3: Vector2 = pt.call(Game.flag["x"], Game.flag["y"])
		if rc.has_point(q3):
			o.draw_colored_polygon(PackedVector2Array([q3 + Vector2(0, -9), q3 + Vector2(8, -6), q3 + Vector2(0, -3)]), Color(0.3, 1.0, 0.35))
			o.draw_line(q3, q3 + Vector2(0, -9), Color(0.3, 1.0, 0.35), 1.5)
	for id in Net.avatars:
		var av = Net.avatars[id]
		if av.fresh and av.rig.s.side == sd:
			var q4: Vector2 = pt.call(av.rig.s.feet().x, av.rig.s.feet().y)
			if rc.has_point(q4):
				o.draw_circle(q4, 3.4, av.tag.modulate)
	var f: Vector3 = player.feet()
	if player.mode != 3:
		var me: Vector2 = pt.call(f.x, f.y + 1.0).clamp(Vector2.ZERO, sz)
		o.draw_circle(me, 4.2, Color.BLACK)
		o.draw_circle(me, 3.0, Color.WHITE)

func _bar(col: Color, h: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(230, h)
	b.show_percentage = false
	b.max_value = 1.0
	b.step = 0.0
	for st in [["background", Color(0.2, 0.27, 0.31)], ["fill", col]]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = st[1]
		sb.set_corner_radius_all(3)
		b.add_theme_stylebox_override(st[0], sb)
	return b

func fade() -> void:   # 멀리 옮겨 갈 때 화면을 잠깐 덮는다
	fade_r.color.a = 1.0
	create_tween().tween_property(fade_r, "color:a", 0.0, 0.45)

# 나침반: 보는 방향 기준으로 탈것·의뢰·건물이 어느 쪽인지
func _draw_compass() -> void:
	var w := compass.size.x
	var cam := get_viewport().get_camera_3d()
	if cam == null or player.mode == 3 or player.mode == 2:
		return
	compass.draw_style_box(_panel(0.62, 0), Rect2(0, 0, w, 44))
	var fw := -cam.global_basis.z
	var me := atan2(fw.x, -fw.z)
	var o := cam.global_position
	var f: Font = world.font_bold
	var its: Array = []
	for d in [["북", 0.0], ["동", PI * 0.5], ["남", PI], ["서", -PI * 0.5]]:
		its.append([d[0], d[1], Color(1, 1, 1, 0.45), 13, ""])
	var add := func(n: String, p: Vector3, c: Color):
		var v := p - o
		its.append([n, atan2(v.x, -v.z), c, 14, "%d m" % int(Vector2(v.x, v.z).length())])
	var gx := Game.gate_x(Game.gate_at(o.x))
	if player.in_city():
		add.call("남벽", Vector3(gx, 0.0, 88.0), Color(0.75, 0.78, 1.0))
		add.call("북벽", Vector3(gx, 0.0, -88.0), Color(0.75, 0.78, 1.0))
		for i in Game.CITY_SHOPS.size():
			add.call(Game.CITY_SHOPS[i]["short"], world.city.shop_pos(i), Color(1.0, 0.82, 0.55))
	else:
		add.call("도시 통로", Vector3(gx, 0.0, player.side * 100.0), Color(0.75, 0.78, 1.0))
		if Game.keg_n > 0:
			for s in world.city.stands:
				if s["gate"] >= 0 and s["node"].position.z * player.side > 0.0:
					add.call("휴게소", s["node"].position, Color(1.0, 0.76, 0.35))
	for h in world.hub_nodes:
		if not player.in_city() and h["data"].get("side", 1) == player.side and Game.hub_open(h["data"]["id"]) and Vector2(h["pos"].x - o.x, h["pos"].z - o.z).length() < 260.0:
			add.call(h["data"]["short"], h["pos"], Color(0.80, 0.86, 0.90))
	var over := func(s: float) -> String: return "" if s * player.side > 0.0 else ("북벽 " if s < 0.0 else "남벽 ")
	var rb: Vector3 = world.crew.nearest()
	if rb.is_finite():
		add.call("작업 로봇", rb, Color(0.62, 0.93, 1.0))
	if Game.cart_lv > 0 and player.mode != 4:
		add.call(over.call(Game.cart_pos.y) + "카트", world.cart.position, Color(0.55, 0.92, 0.55))
	if Game.ship_lv > 0 and player.mode != 5:
		add.call(over.call(Game.ship_pos.z) + "비행선", Game.ship_pos, Color(0.80, 0.72, 1.0))
	if Game.has_gondola and player.mode != 1:
		add.call(over.call(Game.gondola_side) + "곤돌라", world.gondola.position, Color(1.0, 0.62, 0.40))
	if not Game.auto_settle():
		add.call(over.call(Game.truck_side) + "트럭", world.truck.position, Color(1.0, 0.80, 0.30))
	var ev = world.events
	if not ev.job.is_empty() and ev.job.has("pos"):
		add.call("의뢰", ev.job["pos"], Color(0.35, 0.90, 1.0))
	for id in Net.avatars:
		if Net.avatars[id].fresh:
			add.call(Net.avatars[id].title, Net.avatars[id].rig.s.feet(), Net.avatars[id].tag.modulate)
	if ev.gold.visible:
		add.call("황금 얼룩", ev.gold.position, Color(1.0, 0.85, 0.2))
	var used: Array = []
	for i in range(its.size() - 1, -1, -1):   # 뒤에 넣은 것일수록 중요하다. 겹치면 덜 중요한 쪽을 뺀다
		var it: Array = its[i]
		var a := wrapf(it[1] - me, -PI, PI)
		if abs(a) > 1.75:
			if i < 4:
				continue
			a = 1.75 * signf(a)
		var x: float = w * 0.5 + a / 1.75 * (w * 0.5 - 34.0)
		var clash := false
		for u in used:
			if abs(u - x) < 48.0:
				clash = true
		if clash:
			continue
		used.append(x)
		var sz := f.get_string_size(it[0], HORIZONTAL_ALIGNMENT_LEFT, -1, it[3])
		compass.draw_string(f, Vector2(x - sz.x * 0.5, 19 if it[4] != "" else 27), it[0], HORIZONTAL_ALIGNMENT_LEFT, -1, it[3], it[2])
		if it[4] != "":
			var s2 := f.get_string_size(it[4], HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
			compass.draw_string(f, Vector2(x - s2.x * 0.5, 35), it[4], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(it[2], 0.75))
	compass.draw_line(Vector2(w * 0.5, 40), Vector2(w * 0.5, 47), Color.WHITE, 2.0)

func _build_shop() -> void:
	shop = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.96, 0.97, 0.98)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(16)
	sb.border_width_top = 8
	sb.border_color = HIVIS
	shop.add_theme_stylebox_override("panel", sb)
	shop.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	shop.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	shop.grow_vertical = Control.GROW_DIRECTION_BOTH
	shop.position.x = -24
	shop.custom_minimum_size = Vector2(560, 0)
	shop.visible = false
	root.add_child(shop)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	shop.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	shop_title = _lab("", 24, INK, true)
	shop_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(shop_title)
	var x := Button.new()
	x.text = "닫기 (E)"
	_style_button(x)
	x.pressed.connect(close_shop)
	head.add_child(x)
	shop_list = VBoxContainer.new()
	shop_list.add_theme_constant_override("separation", 6)
	v.add_child(shop_list)

# 화면 표시는 클릭을 가로채지 않는다
func _ignore_mouse(n: Node) -> void:
	if n is Control:
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		_ignore_mouse(c)

func _build_help() -> void:
	help = PanelContainer.new()
	help.add_theme_stylebox_override("panel", _panel(0.92, 20))
	help.set_anchors_preset(Control.PRESET_CENTER)
	help.grow_horizontal = Control.GROW_DIRECTION_BOTH
	help.grow_vertical = Control.GROW_DIRECTION_BOTH
	help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(help)
	var v := VBoxContainer.new()
	help.add_child(v)
	v.add_child(_lab("더 라인 유리창 닦이", 28, Color.WHITE, true))
	v.add_child(_lab("걸레 한 장으로 시작합니다. 두 장벽의 바깥 유리 1억 7천만 m².", 16, MUTE))
	for t in [
		"WASD 이동 · Shift 달리기 · 마우스 왼쪽을 누른 채 유리를 문지르면 닦입니다",
		"시점: 방향키, 또는 마우스 오른쪽 버튼을 누른 채 끌기 · 휠: 시야각",
		"통이 차면 T로 트럭을 부르고, 트럭 옆에서 E를 눌러 비웁니다. 비워야 돈이 됩니다",
		"쉬지 않고 닦으면 콤보, 높이 올라갈수록 단가가 오릅니다. 황금 얼룩을 닦으면 러시",
		"E: 건물·곤돌라·카트·창문 드나들기 · R: 곤돌라 부르기 · C: 카트 부르기",
		"V: 의뢰 수락 · Q: 정산 캡슐 던지기 · F: 흡착 부츠 · Space: 점프, 높은 곳에서 활공",
		"Y: 살수 포탑 세우기·거두기 · Z: 물결포(누르고 있다가 놓기) · J: 로봇 작업 깃발",
		"벽을 뚫은 통로(235 m 지점부터 1 km마다)로 도시와 건너편 북벽에 갑니다. 카트도 지나갑니다",
		"북벽은 때가 굳어 단가가 1.5배 · 도시에는 맥줏집, 모자 가게, 노점, 고속철역",
		"350 m 지점 비행 격납고(손으로 3,000 m²): 제트팩(공중에서 Space), 비행선(K로 부르기)",
		"M: 마우스 방식(원격 접속이면 커서, 직접 앉아서 하면 고정이 편합니다)",
		"P: 함께하기(멀티)와 음량 · X: 손 흔들기, 함께할 때는 동료에게 위치 신호",
		"G: 그래픽 · N: 소리 · B: 배경음악 · Tab: 벽 지도 · H: 이 안내 여닫기",
	]:
		v.add_child(_lab("·  " + t, 16))
	v.add_child(_lab("클릭하거나 H를 눌러 시작", 15, Color(1.0, 0.85, 0.66), true))

func _btn_box(bg: Color, border: Color, left := 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.border_width_left = left
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	return sb

func _style_button(b: Button) -> void:
	b.add_theme_stylebox_override("normal", _btn_box(Color.WHITE, INK, 5))
	b.add_theme_stylebox_override("hover", _btn_box(Color(1.0, 0.95, 0.92), HIVIS, 5))
	b.add_theme_stylebox_override("pressed", _btn_box(Color(1.0, 0.88, 0.82), HIVIS, 5))
	b.add_theme_stylebox_override("disabled", _btn_box(Color(0.93, 0.94, 0.95), Color(0.78, 0.81, 0.84)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(st, INK)
	b.add_theme_color_override("font_disabled_color", Color(0.42, 0.48, 0.52))

func show_toast(text: String, gold := false) -> void:
	var p := PanelContainer.new()
	var sb := _panel(0.92, 8)
	sb.border_width_left = 5
	sb.border_color = Color(1.0, 0.76, 0.1) if gold else HIVIS
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(_lab(text, 16))
	toasts.add_child(p)
	if toasts.get_child_count() > 3:
		toasts.get_child(0).queue_free()
	var tw := p.create_tween()
	tw.tween_interval(4.2)
	tw.tween_callback(p.queue_free)

func float_text(pos: Vector3, text: String) -> void:
	var l := _lab(text, 22, Color(1.0, 0.83, 0.3), true)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", INK)
	root.add_child(l)
	_floats.append({"l": l, "pos": pos, "t": 0.0})

# ── 상점 ──
func open_shop(id: String, title: String) -> void:
	shop_id = id
	shop_title.text = title
	for c in shop_list.get_children():
		c.queue_free()
	_rows.clear()
	var items := _items()
	for it in items:
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 56)
		b.add_theme_font_size_override("font_size", 16)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_style_button(b)
		var idx := _rows.size()
		b.pressed.connect(func(): _press(idx))
		shop_list.add_child(b)
		_rows.append(b)
	shop.visible = true
	player.shop_open = true
	player.capture(false)
	_refresh_shop()

func toggle_menu() -> void:
	var on: bool = not menu.visible
	close_all()
	help.visible = false
	if on:
		menu.open(true)
		player.shop_open = true
		player.capture(false)

func close_all() -> void:
	if menu.visible:
		menu.open(false)
	close_shop()

func close_shop() -> void:
	shop.visible = false
	shop_id = ""
	player.shop_open = false
	player.capture(true)

func _press(idx: int) -> void:
	var items := _items()
	if idx < items.size() and items[idx]["can"]:
		items[idx]["act"].call()
		Game.sound.emit("buy")
		_refresh_shop()

func _refresh_shop() -> void:
	if shop_id == "":
		return
	var items := _items()
	for i in _rows.size():
		if i >= items.size():
			_rows[i].visible = false
			continue
		var it: Dictionary = items[i]
		_rows[i].text = "%s\n%s" % [it["title"], it["note"]]
		_rows[i].disabled = not it["can"]

func _row(title: String, note: String, can: bool, act: Callable) -> Dictionary:
	return {"title": title, "note": note, "can": can, "act": act}

func _items() -> Array:
	var out: Array = []
	var m := Game.money
	match shop_id:
		"stand":
			var st: Dictionary = player._my_stand()
			if st.is_empty():
				st = world.city.near_stand(Vector2(player.global_position.x, player.global_position.z))
			if st.is_empty():
				return out
			var pr := Game.stand_price(st["gate"], st["i"])
			var by_cart: bool = world.city.near_stand(Game.cart_pos, 18.0) == st and Game.cart_lv > 0
			if Game.keg_n > 0:
				out.append(_row("케그 %d통 팔기   +%s 리얄" % [Game.keg_n, Game.fmt(floor(Game.keg_v * pr))], "지금 시세 ×%.2f" % pr if by_cart else "카트를 휴게소 앞에 세워야 판다. C로 부른다", by_cart, func(): player.sell_kegs(st)))
			else:
				out.append(_row("케그 삽니다   한 통 %s 리얄" % Game.fmt(floor(Game.BREW[Game.brew][2] * pr)), "도시의 맥줏집에서 %s 케그를 카트에 싣고 오면 지금 시세 ×%.2f에 산다" % [Game.BREW[Game.brew][0], pr], false, func(): pass))
			out.append(_row("캔맥주   %s 리얄" % Game.fmt(Game.beer_cost()), "취기 한 단계: 손으로 닦은 값 +%d%%. 깰 때까지 카트 시동이 안 걸린다" % int(Game.DRUNK_PAY * 100.0), m >= Game.beer_cost() and Game.drunk < Game.DRUNK_MAX, func(): Game.order("beer")))
			out.append(_row("해장 라면   %s 리얄" % Game.fmt(Game.soup_cost()), "바로 술이 깬다" if Game.drunk > 0 else "멀쩡하면 필요 없다", Game.drunk > 0 and m >= Game.soup_cost(), func(): Game.order("soup")))
			var names: Array = []
			for i in Game.STANDS.size():
				var sd: Dictionary = Game.STANDS[i]
				names.append("%s 통로에서 %d m: ×%.2f%s" % ["남벽" if sd["side"] > 0 else "북벽", int(sd["dx"]), Game.stand_price(st["gate"], i), "(여기)" if i == st["i"] else ""])
			out.append(_row("오늘의 시세판", " · ".join(names), false, func(): pass))
		"hangar":
			if Game.jet_lv < Game.JET.size():
				var jt: Array = Game.JET[Game.jet_lv]
				out.append(_row("%s   %s 리얄" % [jt[0], Game.fmt(jt[1])], "공중에서 Space를 한 번 더 누르면 떠오른다. 떠 있는 채로 닦고, 창문에도 들어간다. 연료 %d초, 발을 디디면 찬다" % int(jt[2]) if Game.jet_lv == 0 else "연료 %d초 → %d초" % [int(Game.jet_sec()), int(jt[2])], m >= jt[1], func(): Game.order("jet")))
			else:
				out.append(_row("제트팩   모든 부품 장착", "연료 %d초" % int(Game.jet_sec()), false, func(): pass))
			for i in Game.SHIP.size():
				var sp2: Dictionary = Game.SHIP[i]
				if Game.ship_lv > i:
					out.append(_row("%s   보유" % sp2["name"], sp2["note"], false, func(): pass))
				else:
					out.append(_row("%s   %s 리얄" % [sp2["name"], Game.fmt(sp2["cost"])], sp2["note"], Game.ship_lv == i and m >= sp2["cost"], func(): Game.order("ship")))
		"pub":
			var bc := Game.beer_cost()
			var d1: int = mini(Game.DRUNK_MAX, Game.drunk + 1)
			out.append(_row("생맥주 한 잔   %s 리얄" % Game.fmt(bc), "취기 %d단계 → %d단계: 손으로 닦은 값 +%d%%. 화면이 흔들리고, 깰 때까지 카트 시동이 안 걸린다" % [Game.drunk, d1, int(Game.DRUNK_PAY * 100.0 * d1)], m >= bc, func(): Game.order("beer")))
			out.append(_row("해장국   %s 리얄" % Game.fmt(Game.soup_cost()), "바로 술이 깬다. 카트를 몰아야 할 때" if Game.drunk > 0 else "멀쩡하면 필요 없다", Game.drunk > 0 and m >= Game.soup_cost(), func(): Game.order("soup")))
			var bw: Array = Game.BREW[Game.brew]
			var room: int = Game.keg_cap() - Game.keg_n
			var note := "벽 바깥 휴게소에 팔면 한 통에 %s 리얄 안팎. 먼 휴게소일수록, 밤일수록 비싸게 산다" % Game.fmt(bw[2])
			if Game.cart_lv < 1:
				note = "카트가 있어야 나를 수 있다. 장비 정비소에서 산다"
			elif not world.city.cart_at_pub():
				note = "카트를 가게 앞에 세워야 싣는다. C로 부른다"
			var can: bool = room > 0 and world.city.cart_at_pub()
			out.append(_row("%s 케그 싣기 %d/%d   %s 리얄" % [bw[0], Game.keg_n, Game.keg_cap(), Game.fmt(bw[1])], note, can and m >= bw[1], func(): Game.order("keg")))
			var fill: int = mini(room, int(m / bw[1]))
			out.append(_row("케그 가득 싣기   %s 리얄" % Game.fmt(bw[1] * maxi(fill, 0)), "%d통을 한 번에" % maxi(fill, 0), can and fill > 0, func():
				for i in fill:
					Game.order("keg")))
			if Game.brew < Game.BREW.size() - 1:
				var nb: Array = Game.BREW[Game.brew + 1]
				out.append(_row("양조 설비: %s   %s 리얄" % [nb[0], Game.fmt(nb[3])], "더 비싼 술을 도매로 받는다. 한 통 %s에 사서 %s 안팎에 판다" % [Game.fmt(nb[1]), Game.fmt(nb[2])], m >= nb[3], func(): Game.order("brew")))
			else:
				out.append(_row("양조 설비   최대", "이 도시에 더 진한 술은 없다", false, func(): pass))
		"hats":
			for i in Game.HATS.size():
				var ht: Dictionary = Game.HATS[i]
				var own2: bool = Game.hats & (1 << i) != 0
				if own2:
					out.append(_row("%s   %s" % [ht["name"], "쓰고 있음" if Game.hat == i else "쓰기"], ht["note"], Game.hat != i, func(): Game.grant("hat", i)))
				else:
					out.append(_row("%s   %s 리얄" % [ht["name"], Game.fmt(ht["cost"])], ht["note"], m >= ht["cost"], func(): Game.order("hat", i)))
		"stall":
			var fc2 := Game.food_cost()
			out.append(_row("먹은 것: %s" % (Game.FOODS[Game.food]["name"] if Game.food > 0 else "없음"), "%s · %d초 남음" % [Game.FOODS[Game.food]["note"], int(Game.food_t)] if Game.food > 0 else "하나를 먹으면 3분 간다. 새로 먹으면 바뀐다", false, func(): pass))
			for i in range(1, Game.FOODS.size()):
				out.append(_row("%s   %s 리얄" % [Game.FOODS[i]["name"], Game.fmt(fc2)], "3분 동안 " + Game.FOODS[i]["note"], m >= fc2, func(): Game.order("food", i)))
		"train":
			var here := Game.gate_at(player.global_position.x)
			for k in Game.STATIONS:
				var nm: String = "%d km역" % k if k > 0 else "서문역"
				if k == here:
					out.append(_row("%s   지금 여기" % nm, "", false, func(): pass))
				else:
					var fa2 := Game.fare(k, here)
					out.append(_row("%s   %s 리얄" % [nm, Game.fmt(fa2)], "가 본 역" if Game.stations.has(k) else "처음 도착하면 훈장 1개", m >= fa2, func(): Game.order("train", k * 1000 + here)))
		"tools":
			for i in Game.TOOLS.size():
				var t: Dictionary = Game.TOOLS[i]
				var own := i <= Game.tool
				var head := "%s   %s" % [t["name"], ("사용 중" if i == Game.tool else "교체함") if own else Game.fmt(t["cost"]) + " 리얄"]
				out.append(_row(head, "%s · 반경 %.2f m · 통 %s m²" % [t["note"], t["r"], Game.fmt(t["cap"])], not own and m >= t["cost"], func(): Game.order("tool", i)))
			if Game.has_wave:
				out.append(_row("물결포   보유", "Z를 누르고 있다가 놓으면 물결이 유리를 타고 오른다. 재사용 %d초" % int(Game.WAVE_CD), false, func(): pass))
			else:
				out.append(_row("물결포   %s 리얄" % Game.fmt(Game.WAVE_COST), "Z로 모았다 놓으면 물결이 유리를 타고 올라 넓은 띠를 한 번에 닦고 바로 정산한다. %s부터" % Game.TOOLS[2]["name"], Game.tool >= 2 and m >= Game.WAVE_COST, func(): Game.order("wave")))
		"garage":
			if not Game.has_gondola:
				out.append(_row("곤돌라   %s 리얄" % Game.fmt(Game.GONDOLA_COST), "지붕에서 내려온 작업대. 벽을 타고 %d m까지 오른다" % int(Game.CABLE[0]), m >= Game.GONDOLA_COST, func(): Game.order("gondola")))
			if Game.cable < Game.CABLE.size() - 1:
				var c: float = Game.CABLE_COST[Game.cable]
				out.append(_row("케이블 연장 Lv.%d   %s 리얄" % [Game.cable + 1, Game.fmt(c)], "오를 수 있는 높이 %d m → %d m" % [int(Game.CABLE[Game.cable]), int(Game.CABLE[Game.cable + 1])], Game.has_gondola and m >= c, func(): Game.order("cable")))
			else:
				out.append(_row("케이블 연장   최대", "지붕 500 m까지 닿는다", false, func(): pass))
			if Game.winch < 3:
				var w: float = Game.WINCH_COST[Game.winch]
				out.append(_row("윈치 모터 Lv.%d   %s 리얄" % [Game.winch + 1, Game.fmt(w)], "곤돌라 승강·주행 속도 +50%", Game.has_gondola and m >= w, func(): Game.order("winch")))
			else:
				out.append(_row("윈치 모터   최대", "승강·주행 속도 3.4배", false, func(): pass))
			if Game.cart_lv < Game.CART.size():
				var ct: Dictionary = Game.CART[Game.cart_lv]
				out.append(_row("%s   %s 리얄" % [ct["name"], Game.fmt(ct["cost"])], ct["note"], m >= ct["cost"], func(): Game.order("cart")))
			else:
				out.append(_row("카트   모든 부품 장착", "C로 부르고 E로 탄다", false, func(): pass))
			if Game.turret_n < Game.TURRET_MAX:
				out.append(_row("살수 포탑 %d/%d   %s 리얄" % [Game.turret_n, Game.TURRET_MAX, Game.fmt(Game.turret_cost())], "벽 앞에서 Y로 세우면 앞쪽 유리를 높이 %d m까지 알아서 닦는다. 한 대 %s m²/초, 제값 정산" % [int(Game.turret_top()), Game.fmt(Game.turret_each())], m >= Game.turret_cost(), func(): Game.order("turret")))
			else:
				out.append(_row("살수 포탑 %d/%d" % [Game.turret_n, Game.TURRET_MAX], "Y로 세우고 거둔다", false, func(): pass))
			if Game.press < Game.PRESS_MAX:
				out.append(_row("포탑 수압 Lv.%d   %s 리얄" % [Game.press + 1, Game.fmt(Game.press_cost())], "속도 1.6배, 닿는 높이 %d m → %d m, 폭도 넓어진다" % [int(Game.turret_top()), int(Game.turret_top()) + 4], Game.turret_n > 0 and m >= Game.press_cost(), func(): Game.order("press")))
			if not Game.has_caps:
				out.append(_row("정산 캡슐   %s 리얄" % Game.fmt(Game.CAPS_COST), "Q로 통을 던지면 %d m 안의 트럭이 받아 정산한다. 재사용 %d초" % [int(Game.CAPS_RANGE), int(Game.CAPS_CD)], m >= Game.CAPS_COST, func(): Game.order("caps")))
			if not Game.has_glide:
				out.append(_row("활공 날개   %s 리얄" % Game.fmt(Game.GLIDE_COST), "곤돌라나 벽에서 Space로 뛰어내려 지상까지 난다", m >= Game.GLIDE_COST, func(): Game.order("glide")))
		"glass":
			out.append(_row("모래 창고   %s / %s m²분" % [Game.fmt(floor(Game.stock)), Game.fmt(Game.furn_cap())], "정산한 모래가 쌓이고, 용해로가 구워 %.1f배 값의 유리로 판다. 지금 +%s 리얄/초" % [Game.glass_mult(), Game.fmt(Game.furn_flow * Game.pay() * (Game.glass_mult() - 1.0))], false, func(): pass))
			if Game.furn < Game.FURN_MAX:
				var fc := Game.furn_cost()
				out.append(_row("용해로 Lv.%d   %s 리얄" % [Game.furn + 1, Game.fmt(fc)], "초당 굽는 모래 %s → %s m²분, 창고도 함께 커진다" % [Game.fmt(Game.furn_rate()), Game.fmt(Game.FURN_RATE * pow(Game.FURN_RATE_G, Game.furn))], m >= fc, func(): Game.order("furn")))
			else:
				out.append(_row("용해로   최대", "", false, func(): pass))
			if Game.kiln:
				out.append(_row("공예 유리 가마   보유", "유리 값이 모래의 5배", false, func(): pass))
			else:
				out.append(_row("공예 유리 가마   %s 리얄" % Game.fmt(Game.KILN_COST), "유리 값 2.5배 → 5배", Game.furn > 0 and m >= Game.KILN_COST, func(): Game.order("kiln")))
		"office":
			out.append(_row("훈장 %d개   끝낸 의뢰 %d건" % [Game.medals, Game.contracts_done], "의뢰는 화면 오른쪽 위에 뜬다. V로 수락하고, 끝내면 돈과 훈장을 받는다", false, func(): pass))
			if Game.won:
				out.append(_row("새 교대+ 시작", "유리가 다시 더러워진다. 도구·탈것·포탑·특성은 그대로, 돈과 로봇은 처음부터, 단가는 %.1f배" % (1.0 + 0.5 * (Game.shift + 1)), not Net.client, func(): Game.order("shift")))
			for pi in Game.PERKS.size():
				var pk: Dictionary = Game.PERKS[pi]
				var lv2: int = Game.perks[pk["id"]]
				if lv2 >= pk["max"]:
					out.append(_row("%s %d/%d   완료" % [pk["name"], lv2, pk["max"]], pk["note"], false, func(): pass))
				else:
					var pc := Game.perk_cost(pk)
					out.append(_row("%s %d/%d   훈장 %d개" % [pk["name"], lv2, pk["max"], pc], pk["note"], Game.medals >= pc, func(): Game.order("perk", pi)))
		"robots", "ctrl":
			for i in Game.ROBOTS.size():
				var r: Dictionary = Game.ROBOTS[i]
				if (shop_id == "ctrl") != bool(r["ctrl"]):
					continue
				var c2 := Game.robot_cost(i)
				out.append(_row("%s ×%d   %s 리얄" % [r["name"], Game.robots[i], Game.fmt(c2)], "%s · 한 대 %s m²/초" % [r["note"], Game.fmt(Game.robot_each(i))], m >= c2, func(): Game.order("robot", i)))
			if shop_id == "robots":
				out.append(_row("작업 깃발", "벽을 보고 J를 누르면 그 둘레부터 닦는다. 꽂은 자리에서 다시 J를 누르면 거둔다. 깃발이 없으면 사람 곁에서 일한다", false, func(): pass))
				out.append(_row("대형 장비", "자동 세척 레일부터는 140 m 창문 안 관제실에서 주문한다", false, func(): pass))
		"matrix":
			for bi in Game.MATRIX.size():
				var b: Dictionary = Game.MATRIX[bi]
				var id: String = b["id"]
				var lv := Game.mx_level(id)
				var need := Game.mx_need(id)
				if lv >= 4:
					out.append(_row("%s 4/4   완료" % b["name"], "모든 칸이 열렸습니다", false, func(): pass))
				else:
					var nd: Array = b["nodes"][lv]
					var amt: float = min(m, need)
					out.append(_row("%s %d/4 → %s   %s 리얄 남음" % [b["name"], lv, nd[0], Game.fmt(ceil(need))], "%s · 누르면 가진 돈에서 %s 리얄을 넣는다" % [nd[1], Game.fmt(floor(amt))], amt >= 1.0, func(): Game.order("mx", bi)))
		"boots":
			if Game.has_boots:
				out.append(_row("흡착 부츠   보유", "F로 벽에 붙어 걷는다. 지나간 자리가 닦인다", false, func(): pass))
			else:
				out.append(_row("흡착 부츠   %s 리얄" % Game.fmt(Game.BOOTS_COST), "곤돌라 없이 벽을 바닥처럼 걷는다. 지나간 자리가 닦인다", m >= Game.BOOTS_COST, func(): Game.order("boots")))
	return out

func _process(dt: float) -> void:
	money_l.text = "%s 리얄" % Game.fmt(floor(Game.money))
	var auto: bool = Game.auto_settle()
	bucket_bar.visible = not auto
	if auto:
		bucket_l.text = "호스 릴: 닦는 즉시 정산"
	else:
		var f: float = clamp(Game.carried / Game.cap(), 0.0, 1.0)
		bucket_bar.value = f
		bucket_l.text = "통 %s / %s m²%s" % [Game.fmt(floor(Game.carried)), Game.fmt(round(Game.cap())), " · 값 %s 리얄" % Game.fmt(floor(Game.carried_v * Game.pay())) if Game.carried > 0.5 else ""]
		var fill := StyleBoxFlat.new()
		fill.bg_color = HIVIS if f >= 0.999 else Color(0.11, 0.64, 0.84)
		fill.set_corner_radius_all(3)
		bucket_bar.add_theme_stylebox_override("fill", fill)
	fuel_l.visible = Game.jet_lv > 0 and (Game.fuel < 0.999 or player.jet)
	fuel_bar.visible = fuel_l.visible
	fuel_l.text = "제트팩 연료 %d초" % int(Game.fuel * Game.jet_sec())
	fuel_bar.value = Game.fuel
	var p: Vector3 = player.feet()
	var sp: float = world.sector_progress(p.x, max(p.y, 0.0), player.side)
	var hy: float = max(p.y, 0.0)
	var mults := "콤보 ×%.1f" % Game.combo + ("  높이 ×%.2f" % Game.height_mult(hy) if hy > 3.0 else "") + ("  취기 %d단계 ×%.2f" % [Game.drunk, 1.0 + Game.DRUNK_PAY * Game.drunk] if Game.drunk > 0 else "") + ("  %s %d초" % [Game.FOODS[Game.food]["name"], int(Game.food_t)] if Game.food > 0 else "")
	if Game.rush > 0.0:
		mults += "  러시 ×3 (%d초)" % int(ceil(Game.rush))
	if Game.team:
		mults += "  합동 ×1.2"
	if Game.storm > 0.0:
		mults += "  폭풍 ×2 (%d초)" % int(ceil(Game.storm))
	combo_l.text = mults
	combo_l.modulate.a = 1.0 if Game.combo > 1.05 or Game.rush > 0.0 or Game.storm > 0.0 or hy > 3.0 or Game.drunk > 0 or Game.food > 0 else 0.45
	stat_l.text = "%s · 반경 %.2f m · 단가 %.2f\n%s m²/초 · +%s 리얄/초\n높이 %d m · 이 섹터 %d%% · 끝낸 섹터 %d" % [Game.TOOLS[Game.tool]["name"], Game.brush_r(), Game.pay(), Game.fmt(Game.rate_ema if Game.rate_ema > 0.005 else 0.0), Game.fmt(Game.income_ema if Game.income_ema > 0.005 else 0.0), int(hy), int(sp * 100.0), Game.secs_done]
	medal_l.visible = Game.hub_open("office") or Game.found.size() > 0
	medal_l.text = "훈장 %d · 분실물 %d/%d" % [Game.medals, Game.found.size(), Game.FINDS.size()]
	var gs: Array = Game.next_goals()
	goal_box.visible = not gs.is_empty()
	for i in _goals.size():
		var on: bool = i < gs.size()
		_goals[i]["l"].visible = on
		_goals[i]["bar"].visible = on
		if on:
			var g: Dictionary = gs[i]
			_goals[i]["l"].text = "%s   %s / %s %s" % [g["name"], Game.fmt(floor(min(g["have"], g["need"]))), Game.fmt(g["need"]), g["unit"]]
			_goals[i]["bar"].value = clampf(g["have"] / g["need"], 0.0, 1.0)
	_job_panel()
	_team_panel()
	compass.visible = player.mode != 3 and player.mode != 2 and not help.visible
	compass.queue_redraw()
	var ph: Dictionary = Game.PHASES[Game.phase()]
	clock_l.text = "%02d:%02d %s · %s" % [int(Game.tod), int(fmod(Game.tod, 1.0) * 6.0) * 10, ph["name"], ph["note"]]
	clock_l.visible = not help.visible
	rush_edge.visible = Game.rush > 0.0
	rush_edge.modulate.a = 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.008)
	unload_bar.visible = player.unloading
	unload_bar.value = player.unload_progress()
	var done := Game.area_done()
	var pct := done / Game.GOAL * 100.0
	prog_l.text = ("%.6f %%" % pct) if pct < 0.001 else (("%.4f %%" % pct) if pct < 0.1 else ("%.3f %%" % pct))
	_map_t += dt
	map_box.get_child(1).visible = Game.map_on
	if _map_t > 0.3:
		_map_t = 0.0
		var eta := Game.dur((Game.GOAL - done) / Game.rate_ema) if Game.rate_ema > 0.01 else ""
		var f1: float = Game.side_done(1) * 100.0
		var f2: float = Game.side_done(-1) * 100.0
		var tx := "%s m² 닦음" % Game.fmt(floor(done)) + (" · 이 속도면 %s" % eta if eta != "" else "")
		tx += "\n남벽 %s · 북벽 %s" % [_pc(f1), _pc(f2)]
		if Game.auto_rate() * Game.robot_weather() - Game.crew_rate > 1.0 and Game.front_n < Game.COLS:
			var fa: Array = Game.front_at()
			tx += " · 로봇 본대 %s %.1f km" % ["남벽" if fa[1] > 0 else "북벽", fa[0] / 1000.0]
		prog_sub.text = tx
		if Game.map_on:
			_refresh_map()
			map_box.get_child(1).get_child(0).queue_redraw()
	job_box.position.y = tr.size.y + 26.0
	prompt_l.text = player.prompt
	prompt_box.visible = player.prompt != "" and not shop.visible and not menu.visible
	cross.visible = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	mode_l.text = "H 도움말 · P 함께하기 · M 마우스 방식(%s) · G 그래픽(%s) · N 소리(%s)" % ["커서" if Game.cursor_mode else "고정", "높음" if Game.quality > 0 else "가볍게", "켬" if Game.sound_on else "끔"]
	_t += dt
	if _t > 0.25:
		_t = 0.0
		_refresh_shop()
	var cam := get_viewport().get_camera_3d()
	for i in range(_floats.size() - 1, -1, -1):
		var f2: Dictionary = _floats[i]
		f2["t"] += dt
		if f2["t"] > 1.6 or cam == null:
			f2["l"].queue_free()
			_floats.remove_at(i)
			continue
		f2["l"].visible = not cam.is_position_behind(f2["pos"])
		f2["l"].position = cam.unproject_position(f2["pos"]) + Vector2(-60, -30 - f2["t"] * 50.0)
		f2["l"].modulate.a = clamp(1.6 - f2["t"], 0.0, 1.0)

func _pc(v: float) -> String:
	return ("%.4f%%" % v) if v < 0.1 else (("%.2f%%" % v) if v < 10.0 else ("%.1f%%" % v))

func _job_panel() -> void:
	var ev = world.events
	job_box.visible = not shop.visible and (not ev.job.is_empty() or not ev.offer.is_empty())
	if not job_box.visible:
		return
	if not ev.job.is_empty():
		var j: Dictionary = ev.job
		job_l.text = "의뢰: " + j["title"]
		job_bar.value = clampf(j["have"] / j["need"], 0.0, 1.0)
		var pr := "%d%%" % int(100.0 * job_bar.value) if j["need"] <= 1.0 else "%s / %s" % [Game.fmt(floor(j["have"])), Game.fmt(j["need"])]
		job_sub.text = "%s · 남은 시간 %d초" % [pr, int(ceil(j["t"]))]
		job_sub.add_theme_color_override("font_color", Color(1.0, 0.5, 0.35) if j["t"] < 12.0 else MUTE)
	else:
		var o: Dictionary = ev.offer
		job_l.text = "새 의뢰: " + o["title"]
		job_bar.value = ev.offer_t / 45.0
		job_sub.text = "V: 수락 · 제한 %d초 · 보상 %s 리얄, 훈장 1개" % [int(o["time"]), Game.fmt(ceil(Game.contract_reward() * o["k"]))]
		job_sub.add_theme_color_override("font_color", Color(0.55, 0.92, 1.0))

func _team_panel() -> void:
	var ids: Array = Net.avatars.keys()
	team_box.visible = Net.active and ids.size() > 0
	if not team_box.visible:
		return
	var me: Vector3 = player.feet()
	for i in team_l.size():
		var on: bool = i < ids.size() and Net.avatars[ids[i]].fresh
		team_l[i][0].visible = on
		team_l[i][1].visible = on
		if not on:
			continue
		var a: Node3D = Net.avatars[ids[i]]
		var q = a.rig.s
		team_l[i][0].text = a.title
		team_l[i][0].add_theme_color_override("font_color", a.tag.modulate)
		var where: String = ["지상", "곤돌라 %d m" % int(q.gond.y), "벽 %d m" % int(q.wall.y), "실내", "카트", "비행선 %d m" % int(q.ship.y)][q.mode]
		if q.jet:
			where = "제트팩 %d m" % int(q.pos.y)
		if q.side != player.side:
			where = ("북벽 " if q.side < 0 else "남벽 ") + where
		team_l[i][1].text = "%s%s · %d m 거리" % [where, "" if Game.auto_settle() else " · 통 %d%%" % int(a.fill * 100.0), int(me.distance_to(q.feet()))]
