extends Node
## 배경음악. 길이가 같은 여덟 겹을 동시에 틀고, 시간대와 상황에 따라 겹마다 음량만 바꾼다.

const STEMS := ["pad", "bass", "day", "dusk", "night", "beat", "rush", "storm"]
const TRIM := {"pad": 0.85, "bass": 0.60, "day": 1.45, "dusk": 2.3, "night": 1.9, "beat": 1.0, "rush": 0.8, "storm": 0.8}
# 시간대(아침·낮·저녁·밤)별 겹의 크기
const MIX := {
	"pad": [1.0, 0.85, 1.0, 1.1], "bass": [0.55, 0.9, 0.8, 0.35], "day": [0.75, 1.0, 0.0, 0.0],
	"dusk": [0.45, 0.0, 1.0, 0.0], "night": [0.0, 0.0, 0.0, 1.0], "beat": [0.45, 0.85, 0.75, 0.0],
}
var world: Node
var _p: AudioStreamPlayer
var _s: AudioStreamSynchronized
var _v := {}
var _lp: AudioEffectLowPassFilter
var _on := 0.0

func _ready() -> void:
	for b in ["Music", "Fx"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	var bi := AudioServer.get_bus_index("Music")
	if AudioServer.get_bus_effect_count(bi) == 0:
		_lp = AudioEffectLowPassFilter.new()
		_lp.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(bi, _lp)
	else:
		_lp = AudioServer.get_bus_effect(bi, 0)
	_s = AudioStreamSynchronized.new()
	_s.stream_count = STEMS.size()
	for i in STEMS.size():
		var o: AudioStreamOggVorbis = load("res://assets/music/%s.ogg" % STEMS[i])
		o.loop = true
		_s.set_sync_stream(i, o)
		_s.set_sync_stream_volume(i, -60.0)
		_v[STEMS[i]] = 0.0
	_p = AudioStreamPlayer.new()
	_p.stream = _s
	_p.bus = "Music"
	add_child(_p)
	_p.play()

func _process(dt: float) -> void:
	_on = move_toward(_on, 1.0 if Game.music_on and Game.sound_on else 0.0, dt * 1.5)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(0.0001, _on * Game.vol_music * (1.0 - 0.96 * world.radio.loud))))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Fx"), linear_to_db(maxf(0.0001, Game.vol_fx)))
	_p.stream_paused = _on <= 0.0
	var ph: int = Game.phase()
	var storm: float = world.events.storm_level()
	var rush: float = 1.0 if Game.rush > 0.0 else 0.0
	var work: float = clampf((Game.combo - 1.0) / 0.8, 0.0, 1.0)
	for i in STEMS.size():
		var n: String = STEMS[i]
		var want := 0.0
		if MIX.has(n):
			want = MIX[n][ph]
			if n == "beat":   # 쉬지 않고 닦을수록 장단이 살아난다. 밤에도 일하면 조용히 들어온다
				want = want * (0.35 + 0.65 * work) + (0.35 * work if ph == 3 else 0.0)
			if n in ["day", "dusk", "night"]:
				want *= (1.0 - 0.75 * storm) * (1.0 - 0.45 * rush)
		elif n == "rush":
			want = rush
		else:
			want = storm
		_v[n] = move_toward(_v[n], want, dt * (0.9 if n == "rush" else 0.22))
		_s.set_sync_stream_volume(i, linear_to_db(maxf(0.0005, _v[n] * TRIM[n])))
	var inside: bool = world.player.mode == 3
	_lp.cutoff_hz = lerpf(_lp.cutoff_hz, 900.0 if inside else (6000.0 if world.player.shop_open else 20000.0), min(1.0, dt * 4.0))
