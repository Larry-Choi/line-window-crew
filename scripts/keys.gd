extends Node
## 입력(자동 로드 Keys): 키 배치와 바꾸기, 게임패드, 마지막에 쓴 장치 감지, 안내 글의 키 이름 바꿔 주기, 진동.
## 안내 글은 어디서나 기본 키 이름("E: 타기", "Space로 상승")으로 쓰고, 화면에 낼 때 hint()를 거치면 지금 키나 패드 버튼으로 바뀐다.

signal changed                 # 장치가 바뀌었거나 키를 새로 정했다

# [동작, 설명, 기본 키, 패드 버튼(-1 없음), 패드 버튼 이름]
const ACTS := [
	["fwd", "앞으로", KEY_W, -1, ""], ["back", "뒤로", KEY_S, -1, ""], ["left", "왼쪽", KEY_A, -1, ""], ["right", "오른쪽", KEY_D, -1, ""],
	["jump", "점프 · 상승", KEY_SPACE, JOY_BUTTON_A, "Ⓐ"], ["run", "달리기 · 하강", KEY_SHIFT, JOY_BUTTON_LEFT_SHOULDER, "LB"],
	["interact", "상호작용", KEY_E, JOY_BUTTON_X, "Ⓧ"], ["boots", "흡착 부츠", KEY_F, JOY_BUTTON_Y, "Ⓨ"],
	["truck", "정산 트럭 부르기", KEY_T, JOY_BUTTON_DPAD_UP, "십자 위"], ["gondola", "곤돌라 부르기", KEY_R, JOY_BUTTON_DPAD_LEFT, "십자 왼쪽"],
	["cart", "카트 부르기", KEY_C, JOY_BUTTON_DPAD_RIGHT, "십자 오른쪽"], ["ship", "비행선 부르기", KEY_K, JOY_BUTTON_DPAD_DOWN, "십자 아래"],
	["capsule", "정산 캡슐", KEY_Q, -1, "RB"], ["surge", "물결포", KEY_Z, -1, "LT"],
	["turret", "살수 포탑", KEY_Y, -1, "RB+Ⓨ"], ["flag", "작업 깃발", KEY_J, -1, "RB+Ⓧ"],
	["accept", "의뢰 수락", KEY_V, JOY_BUTTON_B, "Ⓑ"], ["wave", "손 흔들기 · 신호", KEY_X, JOY_BUTTON_RIGHT_STICK, "오른쪽 스틱 누르기"],
	["radio", "휴대용 라디오 켜고 끄기", KEY_U, -1, "RB+십자 위"], ["radio_ch", "라디오 주파수", KEY_I, -1, "RB+십자 오른쪽"], ["radio_skip", "라디오 다음 곡", KEY_O, -1, "RB+십자 왼쪽"],
	["map", "구역 지도", KEY_TAB, JOY_BUTTON_BACK, "보기"], ["pause", "메뉴", KEY_ESCAPE, JOY_BUTTON_START, "메뉴"],
	["menu", "함께하기", KEY_P, -1, "메뉴"], ["help", "도움말", KEY_H, -1, "RB+Ⓐ"],
	["mouse_mode", "마우스 방식", KEY_M, -1, ""], ["quality", "그래픽 품질", KEY_G, -1, ""], ["mute", "소리 켜고 끄기", KEY_N, -1, ""], ["music", "음악 켜고 끄기", KEY_B, -1, ""],
]
const FIXED := ["pause"]       # 바꿀 수 없는 것
const LOOK := {"look_up": KEY_UP, "look_down": KEY_DOWN, "look_left": KEY_LEFT, "look_right": KEY_RIGHT}
const AXES := [["left", JOY_AXIS_LEFT_X, -1.0], ["right", JOY_AXIS_LEFT_X, 1.0], ["fwd", JOY_AXIS_LEFT_Y, -1.0], ["back", JOY_AXIS_LEFT_Y, 1.0],
	["look_left", JOY_AXIS_RIGHT_X, -1.0], ["look_right", JOY_AXIS_RIGHT_X, 1.0], ["look_up", JOY_AXIS_RIGHT_Y, -1.0], ["look_down", JOY_AXIS_RIGHT_Y, 1.0],
	["surge", JOY_AXIS_TRIGGER_LEFT, 1.0], ["wipe_pad", JOY_AXIS_TRIGGER_RIGHT, 1.0]]
const TOKENS := {"E": "interact", "T": "truck", "R": "gondola", "C": "cart", "K": "ship", "Q": "capsule", "F": "boots", "V": "accept", "Y": "turret", "Z": "surge", "J": "flag", "X": "wave", "U": "radio", "I": "radio_ch", "O": "radio_skip",
	"Tab": "map", "P": "menu", "H": "help", "M": "mouse_mode", "G": "quality", "N": "mute", "B": "music", "Space": "jump", "Shift": "run", "Esc": "pause"}

var bind := {}                 # 동작 → 실제 키
var pad := false               # 마지막 입력이 게임패드인가
var dev := 0
var _re: RegEx
var _plain := true
var _wob := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in ACTS:
		bind[a[0]] = a[2]
	_re = RegEx.new()
	_re.compile("(?<![A-Za-z0-9가-힣/+])(WASD|W/S|A/D|왼쪽 버튼|Space|Shift|Tab|Esc|[ETRCKQFVYZJXPHMGNBUIO])(?=(:|로|를|을|으로|는|와|과|만|키| |,|\\)|·|$))")
	apply()
	Input.joy_connection_changed.connect(func(d: int, on: bool):
		if on:
			dev = d
		elif d == dev and pad:
			_set_pad(false))

func apply() -> void:
	_plain = true
	for a in ACTS:
		var n: String = a[0]
		if InputMap.has_action(n):
			InputMap.erase_action(n)
		InputMap.add_action(n, 0.25)
		_key(n, bind[n])
		if bind[n] != a[2]:
			_plain = false
		if a[3] >= 0:
			var j := InputEventJoypadButton.new()
			j.device = -1
			j.button_index = a[3]
			InputMap.action_add_event(n, j)
	for n in LOOK:
		if InputMap.has_action(n):
			InputMap.erase_action(n)
		InputMap.add_action(n, 0.16)
		_key(n, LOOK[n])
	for q in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:   # 창에서 고르기·돌아가기. Godot 기본값에는 패드 단추가 없다
		var jb := InputEventJoypadButton.new()
		jb.device = -1
		jb.button_index = q[1]
		if not InputMap.action_has_event(q[0], jb):
			InputMap.action_add_event(q[0], jb)
	if not InputMap.has_action("wipe"):
		InputMap.add_action("wipe")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("wipe", mb)
	if not InputMap.has_action("wipe_pad"):
		InputMap.add_action("wipe_pad", 0.3)
	for x in AXES:
		var m := InputEventJoypadMotion.new()
		m.device = -1
		m.axis = x[1]
		m.axis_value = x[2]
		if not InputMap.action_has_event(x[0], m):
			InputMap.action_add_event(x[0], m)
	changed.emit()

func _key(n: String, k: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	InputMap.action_add_event(n, ev)
	var ev2 := InputEventKey.new()   # 원격 접속 프로그램이 물리 키 값을 안 넘길 때를 대비
	ev2.keycode = k
	InputMap.action_add_event(n, ev2)

# 같은 키를 쓰던 동작이 있으면 그 동작과 맞바꾼다
func rebind(act: String, k: int) -> void:
	for o in bind:
		if o != act and bind[o] == k:
			if o in FIXED:
				return
			bind[o] = bind[act]
	bind[act] = k
	apply()
	Game.save_settings()

func reset_binds() -> void:
	for a in ACTS:
		bind[a[0]] = a[2]
	apply()
	Game.save_settings()

func store(c: ConfigFile) -> void:
	for a in ACTS:
		if bind[a[0]] != a[2]:
			c.set_value("keys", a[0], bind[a[0]])

func restore(c: ConfigFile) -> void:
	for a in ACTS:
		if a[0] in FIXED:
			continue
		var k: int = int(c.get_value("keys", a[0], a[2]))
		if k > 0:
			bind[a[0]] = k
	apply()

func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.45):
		dev = e.device
		_set_pad(true)
	elif e is InputEventKey or e is InputEventMouseButton or (e is InputEventMouseMotion and e.relative.length() > 3.0):
		_set_pad(false)

func _set_pad(on: bool) -> void:
	if pad == on:
		return
	pad = on
	changed.emit()

func key_name(k: int) -> String:
	match k:
		KEY_SPACE:
			return "Space"
		KEY_ESCAPE:
			return "Esc"
	var s := OS.get_keycode_string(k)
	return s if s != "" else "?"

func label(act: String) -> String:   # 지금 장치에서 이 동작의 버튼 이름
	for a in ACTS:
		if a[0] == act:
			return a[4] if pad and a[4] != "" else key_name(bind[act])
	return "?"

func hint(t: String) -> String:
	if _plain and not pad:
		return t
	var out := ""
	var at := 0
	for m in _re.search_all(t):
		out += t.substr(at, m.get_start() - at)
		var w := m.get_string(1)
		at = m.get_start() + w.length()
		match w:
			"WASD":
				out += "왼쪽 스틱" if pad else "%s%s%s%s" % [key_name(bind["fwd"]), key_name(bind["left"]), key_name(bind["back"]), key_name(bind["right"])]
			"W/S":
				out += "왼쪽 스틱 위아래" if pad else key_name(bind["fwd"]) + "/" + key_name(bind["back"])
			"A/D":
				out += "좌우" if pad else key_name(bind["left"]) + "/" + key_name(bind["right"])
			"왼쪽 버튼":
				out += "RT" if pad else w
			_:
				out += label(TOKENS[w])
		if out.substr(out.length() - w.length()) != w:   # 이름이 바뀌었으면 뒤따르는 조사도 맞춘다
			at = _josa(t, at, out)
			out += _fixed
	return out + t.substr(at)

var _fixed := ""
func _josa(t: String, at: int, word: String) -> int:   # 조사를 고쳐 _fixed에 넣고, 원문에서 읽은 자리를 돌려준다
	_fixed = ""
	var c := word.substr(word.length() - 1)
	var u := c.unicode_at(0)
	var fin := 0                # 0 받침 없음, 1 있음, 2 ㄹ
	if u >= 0xAC00 and u <= 0xD7A3:
		var j := (u - 0xAC00) % 28
		fin = 0 if j == 0 else (2 if j == 8 else 1)
	elif word.ends_with("Tab") or c in ["M", "N"]:
		fin = 1
	elif c in ["L", "R"]:
		fin = 2
	for q in [["으로", "로"], ["을", "를"], ["은", "는"], ["과", "와"], ["이", "가"]]:
		for p in q:
			if t.substr(at, p.length()) == p and t.substr(at + p.length(), 1) in [" ", ",", ".", "", "\n", ")"]:
				_fixed = q[0] if (fin == 1 or (fin == 2 and p != "로" and p != "으로")) else q[1]
				return at + p.length()
	return at

# ── 진동 ──
func rumble(weak: float, strong: float, sec: float) -> void:
	if pad and Game.opt["rumble"]:
		Input.start_joy_vibration(dev, weak, strong, sec)

func purr(k: float, dt: float) -> void:   # 닦는 동안의 잔떨림
	_wob -= dt
	if pad and k > 0.0 and _wob <= 0.0 and Game.opt["rumble"]:
		_wob = 0.10
		Input.start_joy_vibration(dev, k, 0.0, 0.14)
