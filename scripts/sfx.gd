extends Node
## 효과음. 한 번 나는 소리와, 상태에 따라 음량이 바뀌는 반복음.

const LOOPS := ["wipe_cloth", "wipe_rubber", "wipe_spray", "wipe_motor", "wind", "cart", "winch", "sand", "robot", "city", "jet", "prop"]
const VOL := {"step": -20.0, "tick": -14.0, "buy": -6.0, "click": -12.0, "cash": -5.0, "full": -9.0, "horn": -12.0, "thud": -9.0, "sector": -5.0, "sparkle": -8.0, "whoosh": -9.0, "charge": -9.0, "surge": -4.0, "train": -7.0, "bell": -11.0, "glug": -8.0, "meow1": -10.0, "meow2": -11.0, "meow3": -10.0, "purr": -9.0, "intro": -3.0, "storm_in": -3.0, "mega_train": -4.0, "beam": -4.0, "tide": -2.0, "static": -10.0, "jingle": -9.0, "gacha": -5.0, "plop": -6.0, "honk0": -9.0, "honk1": -7.0, "honk2": -6.0, "honk3": -6.0, "honk4": -5.0, "honk5": -7.0}
var world: Node
var _st := {}
var _loops := {}
var _pool: Array = []
var _pool3: Array = []
var _i3 := 0
var _i := 0
var _tick := 0.0

func _ready() -> void:
	for f in ["step", "tick", "buy", "click", "cash", "full", "horn", "thud", "sector", "sparkle", "whoosh", "hatch", "rush", "pop", "offer", "accept", "job", "find", "open", "phase", "join", "leave", "ping", "charge", "surge", "glug", "bell", "train", "meow1", "meow2", "meow3", "purr", "storm_in", "mega_train", "beam", "tide", "intro", "static", "jingle", "gacha", "plop", "fw_boom", "fw_up", "fw_crack", "honk0", "honk1", "honk2", "honk3", "honk4", "honk5"] + LOOPS:
		var p := "res://assets/audio/%s.wav" % f
		if ResourceLoader.exists(p):
			_st[f] = load(p)
	for i in 10:
		var a := AudioStreamPlayer.new()
		a.bus = "Fx"
		add_child(a)
		_pool.append(a)
	for i in 14:   # 자리에서 나는 소리
		var b := AudioStreamPlayer3D.new()
		b.bus = "Fx"
		b.max_distance = 2200.0
		b.attenuation_filter_cutoff_hz = 20500.0
		add_child(b)
		_pool3.append(b)
	for f in LOOPS:
		if not _st.has(f):
			continue
		var s: AudioStreamWAV = _st[f].duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate) - 1
		var a := AudioStreamPlayer.new()
		a.stream = s
		a.volume_db = -80.0
		a.bus = "Fx"
		add_child(a)
		a.play()
		_loops[f] = {"p": a, "v": 0.0}
	Game.sound.connect(play)
	Game.sector_done.connect(func(_k, b): if b > 0.0: play("sector"))
	Game.hub_opened.connect(func(h): if not h.has("side"): play("open"))

func play(n: String, pitch := 1.0) -> void:
	if not Game.sound_on or not _st.has(n):
		return
	var a: AudioStreamPlayer = _pool[_i]
	_i = (_i + 1) % _pool.size()
	a.stream = _st[n]
	a.volume_db = VOL.get(n, -8.0)
	a.pitch_scale = pitch * (randf_range(0.92, 1.08) if n in ["step", "tick", "pop", "thud"] else 1.0)
	a.play()

func play_at(n: String, at: Vector3, pitch := 1.0, unit := 12.0) -> void:   # unit: 이 거리(m)까지는 크게 들린다
	if not Game.sound_on or not _st.has(n):
		return
	var a: AudioStreamPlayer3D = _pool3[_i3]
	_i3 = (_i3 + 1) % _pool3.size()
	a.stream = _st[n]
	a.global_position = at
	a.unit_size = unit
	a.volume_db = VOL.get(n, -4.0)
	a.pitch_scale = pitch
	a.play()

func _set_loop(n: String, vol: float, pitch: float, dt: float) -> void:
	if not _loops.has(n):
		return
	var l: Dictionary = _loops[n]
	l["v"] = lerpf(l["v"], vol if Game.sound_on else 0.0, min(1.0, dt * 9.0))
	l["p"].volume_db = linear_to_db(maxf(0.0001, l["v"]))
	l["p"].pitch_scale = maxf(0.05, lerpf(l["p"].pitch_scale, pitch, min(1.0, dt * 8.0)))

func _process(dt: float) -> void:
	var p = world.player
	var w: bool = p.wiping
	var t: int = Game.tool
	var pc: float = 1.0 + (Game.combo - 1.0) * 0.12 + (0.12 if Game.rush > 0.0 else 0.0)
	var foot: bool = p.mode < 4
	_set_loop("wipe_cloth", 0.30 if w and foot and t == 0 else 0.0, pc, dt)
	_set_loop("wipe_rubber", 0.26 if w and foot and (t == 1 or t == 2) else 0.0, pc * (0.86 if t == 2 else 1.0), dt)
	_set_loop("wipe_spray", 0.34 if w and foot and t == 3 else 0.0, pc, dt)
	_set_loop("wipe_motor", 0.30 if w and (t >= 4 or not foot) else 0.0, pc * (0.8 if t == 5 else 1.0), dt)
	var alt: float = clampf(p.feet().y / 160.0, 0.0, 1.0)
	var inside: bool = p.mode == 3
	var st: float = world.events.storm_level()
	_set_loop("wind", 0.02 if inside else 0.07 + alt * 0.22 + st * 0.40 + (0.25 if p.gliding else 0.0), 0.9 + alt * 0.3 + st * 0.2, dt)
	var cv: float = abs(p.cart_v)
	_set_loop("cart", (0.10 + 0.20 * clampf(cv / 20.0, 0.0, 1.0)) if p.mode == 4 else 0.0, 0.6 + cv / 26.0, dt)
	var g: float = 1.0 if p.mode == 1 and p.moving > 0.1 else 0.0
	_set_loop("winch", 0.16 * g, 1.0 + 0.1 * Game.winch, dt)
	_set_loop("robot", 0.0 if inside else 0.15 * world.crew.noise(), 1.0, dt)
	_set_loop("jet", 0.10 + 0.24 * p.thrust if p.thrust > 0.0 else 0.0, 0.8 + 0.35 * p.thrust, dt)
	_set_loop("prop", 0.13 + 0.12 * clampf(absf(p.ship_v) / 30.0, 0.0, 1.0) if p.mode == 5 else 0.0, 0.8 + absf(p.ship_v) / 60.0 + absf(p.ship_vy) / 60.0, dt)
	_set_loop("city", 0.16 if p.in_city() and not inside else 0.0, 1.0, dt)
	_set_loop("sand", 0.36 if p.unloading else 0.0, 1.0 + 0.5 * p.unload_progress(), dt)
	if p.unloading:
		_tick += dt
		if _tick > 0.07:
			_tick = 0.0
			play("tick", 0.9 + p.unload_progress() * 0.9)
