extends PanelContainer
## 일시정지 메뉴(Esc, 패드 메뉴 버튼).

var hud: Node
var _title_b: Button
var _slot_l: Label

func _ready() -> void:
	add_theme_stylebox_override("panel", hud.card())
	for sd in ["left", "right", "top", "bottom"]:
		set("anchor_" + sd, 0.5)
		set("offset_" + sd, 0.0)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	custom_minimum_size = Vector2(380, 0)
	visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	v.add_child(hud._lab("메뉴", 26, hud.INK, true))
	_slot_l = hud._lab("", 15, Color(0.33, 0.40, 0.45))
	v.add_child(_slot_l)
	v.add_child(_b("계속하기", func(): hud.close_all()))
	v.add_child(_b("설정", func(): hud.open_settings()))
	v.add_child(_b("함께하기", func(): hud.toggle_menu()))
	v.add_child(_b("도움말", func():
		hud.close_all()
		hud.help.visible = true))
	_title_b = _b("저장하고 시작 화면으로", func(): hud.world.to_title())
	v.add_child(_title_b)
	v.add_child(_b("저장하고 게임 끝내기", func(): hud.world.quit_game()))

func _b(t: String, act: Callable) -> Button:
	var b: Button = hud.big_button(t, act)
	return b

func open(on: bool) -> void:
	visible = on
	if on:
		_slot_l.text = "%s 님의 방에 참가 중" % Net.peers[1]["name"] if Net.client else "저장 칸 %d · %s m² 닦음 · 작업 시간 %s" % [Game.slot + 1, Game.fmt(floor(Game.cleaned)), Game.clock(Game.play_sec)]
		_title_b.text = "방에서 나와 시작 화면으로" if Net.active else "저장하고 시작 화면으로"
