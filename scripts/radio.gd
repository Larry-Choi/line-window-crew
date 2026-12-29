extends Node
## 라디오. assets/radio/의 폴더 하나가 방송국 하나다(폴더 이름 = 주파수와 이름, 파일 이름 = 노래 제목, mp3·ogg·wav).
## user://radio/에 넣은 파일은 "내 노래"로 나온다(휴대용에서만).
## 방송은 시계에 맞춰 흐른다: 같은 방송을 트는 사람은 언제 켜도, 누구든 같은 곳을 듣는다.
## 광장 라디오(tower)는 한 사람이 돌리면 모두에게 바뀌고, 휴대용(me)은 나만 듣는다. 휴대용을 켜면 광장 소리는 내 귀에 안 들린다.

const DIR := "res://assets/radio"
const MINE := "user://radio"
const GAP := 7.0               # 노래 사이에 진행자가 말하는 시간
const EXT := ["mp3", "ogg", "wav"]
const TOWER := Vector3(-97.5, 3.0, 126.5)

var world: Node
var st: Array = []             # [{name, files, mine}]
var me := {"p": null, "ch": -1, "skip": 0.0, "i": -1, "t": 0.0, "at": 0.0, "on": false}
var tower := {"p": null, "ch": -1, "skip": 0.0, "i": -1, "t": 0.0, "at": 0.0, "on": false}
var loud := 0.0                # 지금 내 귀에 들리는 라디오의 크기(배경음악이 이만큼 물러난다)
var beat := 0.0                # 소리에 맞춰 출렁이는 값
var _len := {}                 # 파일 → 길이(초). 못 읽는 파일은 0
var _song := {}                # 파일 → 음원(지금 쓰는 것만)
var _busy := {}
var _mx := Mutex.new()
var _bus := 0

func _ready() -> void:
	if AudioServer.get_bus_index("Radio") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Radio")
		_bus = AudioServer.get_bus_index("Radio")
		var hp := AudioEffectHighPassFilter.new()   # 고물 라디오: 낮고 높은 소리가 없고 찌그러진다
		hp.cutoff_hz = 420.0
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = 3300.0
		var ds := AudioEffectDistortion.new()
		ds.mode = AudioEffectDistortion.MODE_OVERDRIVE
		ds.drive = 0.22
		ds.post_gain = 2.0
		for e in [hp, lp, ds]:
			AudioServer.add_bus_effect(_bus, e)
	_bus = AudioServer.get_bus_index("Radio")
	var a := AudioStreamPlayer.new()
	a.bus = "Radio"
	add_child(a)
	me["p"] = a
	var b := AudioStreamPlayer3D.new()
	b.bus = "Radio"
	b.unit_size = 16.0
	b.max_distance = 170.0
	b.attenuation_filter_cutoff_hz = 20500.0
	b.position = TOWER
	add_child(b)
	tower["p"] = b
	scan()

func scan() -> void:   # 방송국 목록을 다시 읽는다
	st = []
	var dirs: Array = []
	for d in ResourceLoader.list_directory(DIR):   # 내보낸 게임에서도 원래 이름으로 보인다
		if d.ends_with("/"):
			dirs.append(d.trim_suffix("/"))
	dirs.sort_custom(func(x: String, y: String): return x.naturalnocasecmp_to(y) < 0)
	for d in dirs:
		var fs: Array = []
		for f in ResourceLoader.list_directory("%s/%s" % [DIR, d]):
			if f.get_extension().to_lower() in EXT:
				fs.append("%s/%s/%s" % [DIR, d, f])
		fs.sort_custom(func(x: String, y: String): return x.naturalnocasecmp_to(y) < 0)
		if not fs.is_empty():
			st.append({"name": d, "files": fs})

func mine() -> Dictionary:   # 내 노래 폴더
	var fs: Array = []
	if DirAccess.dir_exists_absolute(MINE):
		for f in DirAccess.get_files_at(MINE):
			if f.get_extension().to_lower() in EXT:
				fs.append("%s/%s" % [MINE, f])
	fs.sort_custom(func(x: String, y: String): return x.naturalnocasecmp_to(y) < 0)
	return {"name": "내 노래", "files": fs}

func open_folder() -> void:   # 내 노래 폴더를 탐색기로 연다
	DirAccess.make_dir_recursive_absolute(MINE)
	var f := FileAccess.open(MINE + "/여기에 mp3를 넣으세요.txt", FileAccess.WRITE)
	if f:
		f.store_string("mp3, ogg, wav 파일을 이 폴더에 넣으면 휴대용 라디오(U로 켜고 I로 주파수)에 '내 노래'가 생깁니다.\n파일 이름이 노래 제목으로 나옵니다. 앞에 01, 02를 붙이면 그 순서대로 나오고 번호는 화면에 안 보입니다.\n")
	OS.shell_open(ProjectSettings.globalize_path(MINE))

func my_list() -> Array:   # 휴대용으로 들을 수 있는 방송: 연 주파수들 + 내 노래
	var a: Array = st.slice(0, Game.ch_n)
	var m := mine()
	if not m["files"].is_empty():
		a.append(m)
	return a

static func title(path: String) -> String:   # "03 - 노래.mp3" → "노래"
	var t := path.get_file().get_basename()
	var i := 0
	while i < t.length() and t[i] in "0123456789":
		i += 1
	if i > 0 and i < 4 and i < t.length() and t[i] in " ._-":
		while i < t.length() and t[i] in " ._-":
			i += 1
		if i < t.length():
			t = t.substr(i)
	return t

# ── 다루기 ──
func toggle() -> void:
	if not _have():
		return
	Game.my_radio = not Game.my_radio
	Game.save_settings()
	Game.sound.emit("static" if Game.my_radio else "click")

func next_ch() -> void:
	if not _have():
		return
	var l := my_list()
	Game.my_ch = (Game.my_ch + 1) % maxi(1, l.size()) if Game.my_radio else Game.my_ch
	Game.my_radio = true
	Game.save_settings()
	Game.sound.emit("static")
	if l.size() < 2:
		Game.toast.emit("들을 수 있는 방송이 하나뿐입니다. 낭비 광장 라디오에서 주파수를 더 열 수 있습니다", false)

func skip() -> void:   # 다음 곡. 휴대용이 꺼져 있고 광장 라디오가 들리면 그쪽은 못 넘긴다
	if not _have():
		return
	if not Game.my_radio:
		Game.toast.emit("휴대용 라디오가 꺼져 있습니다 (U: 켜기)", false)
		return
	var n := _where(me, _cur(me))
	if not n.is_empty():
		me["skip"] += n["len"] + GAP - n["pos"] + 0.02
		me["i"] = -1
		Game.sound.emit("static")

func _have() -> bool:
	if Game.radio_lv > 0:
		return true
	Game.toast.emit("라디오가 없습니다. 기지 서쪽 낭비 광장에서 팝니다", false)
	return false

func _cur(u: Dictionary) -> Dictionary:   # 이 라디오가 맞춘 방송
	if is_same(u, tower):
		return st[Game.radio_ch] if Game.radio_ch >= 0 and Game.radio_ch < mini(st.size(), Game.ch_n) else {}
	var l := my_list()
	return l[Game.my_ch % l.size()] if not l.is_empty() else {}

# 지금 이 방송이 나가고 있는 자리 {i, pos, len}. 길이를 아직 모르면 비어 있다
func _where(u: Dictionary, s: Dictionary) -> Dictionary:
	if s.is_empty():
		return {}
	var tot := 0.0
	for f in s["files"]:
		if not _len.has(f):
			return {}
		if _len[f] > 1.0:
			tot += _len[f] + GAP
	if tot <= 0.0:
		return {}
	var t := fmod(Time.get_unix_time_from_system() + u["skip"], tot)
	for i in s["files"].size():
		var l: float = _len[s["files"][i]]
		if l <= 1.0:
			continue
		if t < l + GAP:
			return {"i": i, "pos": t, "len": l}
		t -= l + GAP
	return {}

static func _open(f: String) -> AudioStream:
	if f.begins_with("res://"):
		return load(f) as AudioStream
	match f.get_extension().to_lower():
		"mp3":
			return AudioStreamMP3.load_from_file(f)
		"ogg":
			return AudioStreamOggVorbis.load_from_file(f)
	return AudioStreamWAV.load_from_file(f)

func _measure(fs: Array) -> void:   # 다른 스레드: 노래 길이를 잰다(큰 파일에 화면이 멈추지 않게)
	for f in fs:
		var a := _open(f)
		var l := a.get_length() if a else 0.0
		_got.call_deferred(f, l, null)

func _fetch(f: String) -> void:
	_got.call_deferred(f, -1.0, _open(f))

func _got(f: String, l: float, a: AudioStream) -> void:
	_busy.erase(f)
	if l >= 0.0:
		_len[f] = l
	else:
		_song[f] = a

func _run(u: Dictionary, on: bool, dt: float) -> void:
	var s := _cur(u) if on else {}
	var p = u["p"]
	if s.is_empty():
		if p.playing:
			p.stop()
		u["i"] = -1
		u["on"] = false
		u["now"] = ""
		return
	u["on"] = true
	if u["ch"] is int or u["ch"] != s["name"]:   # 주파수를 돌렸다: 잠깐 지직거린다
		u["ch"] = s["name"]
		u["i"] = -1
		u["t"] = 0.5
		p.stop()
	u["t"] = maxf(0.0, u["t"] - dt)
	var need: Array = []
	for f in s["files"]:
		if not _len.has(f) and not _busy.has(f):
			_busy[f] = true
			need.append(f)
	if not need.is_empty():
		WorkerThreadPool.add_task(_measure.bind(need))
	var w := _where(u, s)
	if w.is_empty():
		u["now"] = "주파수 맞추는 중"
		return
	var f: String = s["files"][w["i"]]
	u["file"] = f
	if w["pos"] >= w["len"]:   # 노래 사이: 진행자
		if p.playing and u["i"] != -2:
			p.stop()
		if u["i"] != -2:
			u["i"] = -2
			u["line"] = _dj(int(Time.get_unix_time_from_system() / 5.0), title(f), title(s["files"][(w["i"] + 1) % s["files"].size()]))
			if w["pos"] - w["len"] < 1.0 and loud > 0.05:
				Game.sound.emit("jingle")
		u["now"] = u["line"]
		return
	u["now"] = "♪ " + title(f)
	if not _song.has(f):
		if not _busy.has(f):
			_busy[f] = true
			WorkerThreadPool.add_task(_fetch.bind(f))
		return
	if _song[f] == null:
		return
	if u["i"] != w["i"] and u["t"] <= 0.0:
		u["i"] = w["i"]
		p.stream = _song[f]
		p.play(w["pos"])
	elif u["i"] == w["i"] and not p.playing and w["pos"] < w["len"] - 1.5:   # 창이 멈췄다가 돌아왔다
		p.play(w["pos"])

func _dj(k: int, was: String, next: String) -> String:
	var z: Array = Game.ZONES[Game.zone_of(world.player.feet().x, world.player.side)]
	var l := [
		"방금 들으신 곡은 '%s'였습니다" % was,
		"이어서 '%s' 보내 드립니다" % next,
		"교통 방송입니다. 170 km 전 구간 원활합니다. 차가 없습니다",
		"현재 벽 청소율 %.4f%%. 희망을 버리지 마십시오" % (Game.area_done() / Game.GOAL * 100.0),
		"오늘의 날씨: 모래. 내일도 모래",
		"%s 쪽 청취자 여러분, 유리에 얼굴 자국이 남았습니다" % z[0],
		"사연 보내실 주소는 벽입니다. 벽에 쓰시면 됩니다",
		"이 방송은 낭비 광장의 협찬으로 만들었습니다. 지금까지 %s 리얄 감사합니다" % Game.fmt(floor(Game.wasted)),
		"잃어버린 고양이를 찾습니다. 아, 스튜디오에 있네요",
		"청취자 퀴즈: 벽은 몇 장일까요? 정답은 두 장입니다. 상품은 없습니다",
	]
	return "DJ: " + l[k % l.size()]

# 사람이 광장 라디오 소리가 닿는 곳에 있는가(춤추는 데 쓴다)
func tower_near(at: Vector3) -> bool:
	return tower["on"] and tower["p"].playing and at.distance_to(TOWER) < 26.0

func now() -> String:   # 화면에 적을 글. 안 들리면 비어 있다
	var u := me if me["on"] else tower
	if not u["on"] or loud < 0.06:
		return ""
	var s := _cur(u)
	return "%s  %s" % [s["name"], u.get("now", "")] if not s.is_empty() else ""

func _process(dt: float) -> void:
	var p = world.player
	var play: bool = Game.radio_lv > 0 and Game.sound_on and not Game.idle
	_run(me, play and Game.my_radio, dt)
	var d: float = p.cam.global_position.distance_to(TOWER)
	_run(tower, play and d < 190.0, dt)
	tower["p"].volume_db = -80.0 if me["on"] or p.mode == 3 else 2.0
	var want := 0.0
	if me["on"]:
		want = 1.0
	elif tower["on"] and p.mode != 3:
		want = clampf(1.15 - d / 95.0, 0.0, 1.0)
	loud = move_toward(loud, want, dt * 1.2)
	AudioServer.set_bus_volume_db(_bus, linear_to_db(maxf(0.0001, Game.vol_radio)))
	for i in 3:
		AudioServer.set_bus_effect_enabled(_bus, i, Game.radio_lv == 1)
	var pk := db_to_linear(maxf(-60.0, AudioServer.get_bus_peak_volume_left_db(_bus, 0))) / maxf(0.05, Game.vol_radio) if me["p"].playing or tower["p"].playing else 0.0
	beat = lerpf(beat, clampf(pk * 1.6, 0.0, 1.0), minf(1.0, dt * 22.0))
	if Engine.get_process_frames() % 240 == 0:   # 안 쓰는 노래는 내려놓는다
		for f in _song.keys():
			if f != me.get("file", "") and f != tower.get("file", ""):
				_song.erase(f)
