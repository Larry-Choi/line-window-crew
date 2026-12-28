extends Node3D
## 진행 중에 끼어드는 일들: 황금 얼룩과 러시, 의뢰, 모래폭풍, 분실물.
## 함께할 때 의뢰·폭풍은 방장이 굴리고, 황금 얼룩은 각자 자기 것이 보인다(잡으면 모두 러시).

const FZ := 100.0
const L_NOREFL := 2
const HIVIS := Color(0.90, 0.22, 0.04)
const GOLD := Color(1.0, 0.72, 0.16)

var world: Node
var rng := RandomNumberGenerator.new()
# 황금 얼룩
var gold: Node3D
var gold_tag: Label3D
var gold_t := 0.0
var gold_next := 30.0
var _rush_was := 0.0
# 의뢰
var offer := {}
var offer_t := 0.0
var offer_next := 6.0
var job := {}
var _last_kind := ""
var _marks: Node3D
var _job_tag: Label3D
# 모래폭풍
var storm_next := 300.0
var _storm_warned := false
var _storm_k := 0.0
var _fog0 := 0.0
# 분실물
var finds := {}               # 번호 → {node, tag, pos}

func _ready() -> void:
	rng.randomize()
	if OS.get_cmdline_user_args().has("--autotest") or OS.get_cmdline_user_args().has("--probe"):
		rng.seed = 7
	_fog0 = world.env.fog_density
	Game.found_one.connect(_on_found)
	gold = Node3D.new()
	gold.visible = false
	add_child(gold)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.95, 0.58, 0.08)
	m.metallic = 0.25
	m.roughness = 0.40
	m.emission_enabled = true
	m.emission = Color(1.0, 0.55, 0.08)
	m.emission_energy_multiplier = 0.30
	gold.add_child(_splat(0.40, 5, m))
	for i in 5:   # 둘레에 튄 방울
		var an := i * TAU / 5.0 + 0.4
		world.lk.cyl(gold, 0.035 + 0.012 * (i % 3), 0.02, Vector3(cos(an), sin(an), 0) * (0.56 + 0.05 * (i % 2)), m, Vector3.BACK).layers = L_NOREFL
	var gl := OmniLight3D.new()
	gl.light_color = GOLD
	gl.light_energy = 0.45
	gl.omni_range = 5.0
	gl.position = Vector3(0, 0, 0.8)
	gold.add_child(gl)
	gold_tag = world.marker(gold, "황금 얼룩", Vector3(0, 0.75, 0.1))
	gold_tag.modulate = GOLD
	_marks = Node3D.new()
	add_child(_marks)
	_job_tag = world.marker(self, "", Vector3.ZERO)
	_job_tag.modulate = Color(0.55, 0.92, 1.0)
	_job_tag.visible = false
	for i in Game.FINDS.size():
		if not Game.found.has(i):
			_make_find(i)

# 유리에 튄 얼룩: 가장자리가 삐죽하고 아래로 흘러내린 자국
func _splat(r: float, seed_v: int, m: Material) -> MeshInstance3D:
	var g := RandomNumberGenerator.new()
	g.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	var n := 40
	var ring: Array = []
	for i in n:
		var a := i * TAU / n
		var rr: float = r * g.randf_range(0.62, 1.0) * (1.35 if g.randf() < 0.18 else 1.0)
		ring.append(Vector3(cos(a) * rr * 1.1, sin(a) * rr * 0.9, 0.0))
	for i in n:
		for p in [Vector3.ZERO, ring[(i + 1) % n], ring[i]]:
			st.add_vertex(p)
	for i in 4:   # 흘러내린 줄
		var x: float = g.randf_range(-0.62, 0.62) * r
		var w: float = r * g.randf_range(0.05, 0.10)
		var y: float = -r * g.randf_range(1.2, 2.3)
		for p in [Vector3(x - w, 0, 0.001), Vector3(x + w, 0, 0.001), Vector3(x + w * 0.5, y, 0.001), Vector3(x - w, 0, 0.001), Vector3(x + w * 0.5, y, 0.001), Vector3(x - w * 0.5, y, 0.001)]:
			st.add_vertex(p)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.layers = L_NOREFL
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _glow(c: Color, a := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r * 1.7, c.g * 1.7, c.b * 1.7, a)
	if a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _process(raw: float) -> void:
	if Game.idle:
		return
	var dt: float = min(raw, 0.1)
	_gold(dt)
	_jobs(dt)
	_storm(dt)
	_finds(dt)

# 그 사람 자리에서 손이 닿을 만한 유리 위의 점
func _spot(q, dx: float, dy: float) -> Vector2:
	var p: Vector3 = q.feet()
	var x: float = clampf(p.x + rng.randf_range(-dx, dx), Game.X0 + 2.0, Game.X1 - 2.0)
	if q.mode == 1 or q.mode == 2 or q.jet:
		var top: float = Game.max_height() + 2.0 if q.mode == 1 else Game.WALL_H - 2.0
		return Vector2(x, clampf(p.y + 1.2 + rng.randf_range(-dy, dy), 0.8, top))
	return Vector2(x, rng.randf_range(0.8, 2.6))

# 월드가 닦을 때마다 부른다
func on_wipe(x: float, y: float, r: float, m2: float, mine: bool, sd := 1) -> void:
	if mine and gold.visible and gold.position.z * sd > 0.0 and Vector2(x - gold.position.x, y - gold.position.y).length() < r + 0.35:
		gold.visible = false
		gold_next = rng.randf_range(55.0, 85.0) * pow(0.8, Game.perks["gold"]) / (1.0 + Game.zb("gold"))
		Game.start_rush()
		Game.sound.emit("rush")
		Game.toast.emit("러시! %d초 동안 단가 3배, 닦는 폭 +25%%" % int(Game.rush), true)
		Net.act("rush")
	if job.is_empty() or Net.client:
		return
	match job["kind"]:
		"area":
			job["have"] += m2
		"height":
			if y >= job["y"]:
				job["have"] += m2
		"stain":
			for c in _marks.get_children():
				if job.get("side", 1) == sd and c.has_meta("p") and Vector2(x, y).distance_to(c.get_meta("p")) < r + 0.25:
					job["have"] += 1
					Net.event("stain", c.get_meta("p"))
					_wipe_stain(c.get_meta("p"))

func _wipe_stain(p: Vector2) -> void:
	for c in _marks.get_children():
		if c.has_meta("p") and p.distance_to(c.get_meta("p")) < 0.01:
			c.remove_meta("p")
			c.queue_free()
			Game.sound.emit("pop")

# ── 황금 얼룩 ──
func _gold(dt: float) -> void:
	if gold.visible:
		gold_t -= dt
		var s: float = 1.0 + 0.10 * sin(gold_t * 6.0)
		gold.scale = Vector3(s, s, 1.0) * (1.0 if gold_t > 5.0 or fmod(gold_t, 0.5) > 0.2 else 0.6)
		gold_tag.text = "황금 얼룩 %d" % int(ceil(gold_t))
		if gold_t <= 0.0:
			gold.visible = false
			gold_next = rng.randf_range(45.0, 70.0) * pow(0.8, Game.perks["gold"]) / (1.0 + Game.zb("gold"))
	elif Game.hand_cleaned > 12.0 and Game.rush <= 0.0 and world.player.mode in [0, 1, 2]:
		gold_next -= dt * (2.0 if Game.phase() == 2 else 1.0)
		if gold_next <= 0.0:
			var p := _spot(world.player.rig.s, 14.0 if world.player.mode != 1 else 9.0, 7.0)
			if world.player.mode == 0 and world.player.off_wall() > 14.0:
				gold_next = 4.0      # 벽에서 멀면 돌아올 때까지 미룬다
				return
			gold.position = Vector3(p.x, p.y, world.player.side * (FZ + 0.10))
			gold.rotation.y = world.player.face()
			gold.visible = true
			gold_t = 26.0
			Game.sound.emit("sparkle")
	if Game.rush <= 0.0 and _rush_was > 0.0:
		Game.toast.emit("러시 끝", false)
	_rush_was = Game.rush

# ── 의뢰 ──
func _hand_rate() -> float:
	var r: float = Game.brush_r()
	return 2.0 * r * (2.0 + 0.3 * r) * 0.5 * pow(maxf(1.0, Net.peers.size()), 0.8)   # 사람이 많으면 의뢰도 커진다

func _make_offer() -> Dictionary:
	var kinds: Array = ["area", "stain"]
	if Game.has_gondola:
		kinds.append("sector")
		if Game.cable >= 1:
			kinds.append("height")
	if Game.cart_lv >= 1:
		kinds.append("deliver")
	kinds.erase(_last_kind)
	var k: String = kinds[rng.randi() % kinds.size()]
	_last_kind = k
	var rate := _hand_rate()
	match k:
		"area":
			var n: float = _round(rate * 38.0)
			return {"kind": k, "title": "%s m² 닦기" % Game.fmt(n), "need": n, "time": 80.0, "k": 1.0}
		"stain":
			return {"kind": k, "title": "찌든 얼룩 6개 지우기", "need": 6.0, "time": 70.0, "k": 1.0}
		"height":
			var h: float = floor(Game.max_height() * 0.5)
			var n2: float = _round(rate * 34.0)
			return {"kind": k, "title": "높이 %d m 위에서 %s m² 닦기" % [int(h), Game.fmt(n2)], "need": n2, "y": h, "time": 90.0 + h / (2.4 * Game.winch_mult()), "k": 1.4}
		"sector":
			return {"kind": k, "title": "표시된 섹터 하나 끝내기", "need": 1.0, "time": clampf(110.0 / rate * 1.6 + 70.0, 80.0, 260.0), "k": 1.3}
	var dist: float = 1200.0 if Game.cart_lv >= 3 else 500.0
	return {"kind": "deliver", "title": "카트로 %d m 긴급 배달" % int(dist), "need": 1.0, "dist": dist, "time": dist / (world.player.cart_top() * 0.8) + 16.0, "k": 1.2}

func _round(v: float) -> float:
	var s: float = pow(10.0, floor(log(maxf(v, 10.0)) / log(10.0)) - 1.0) * 5.0
	return maxf(10.0, round(v / s) * s)

func accept() -> void:
	if offer.is_empty():
		if job.is_empty():
			Game.toast.emit("지금 들어온 의뢰가 없습니다" if Game.hub_open("office") else "의뢰는 감독 사무소가 문을 연 뒤에 들어옵니다", false)
		return
	if Net.client:
		Net.act("accept")
	else:
		accept_for(world.player.rig.s)

# 수락한 사람의 자리를 기준으로 일감을 펼친다(방장)
func accept_for(q) -> void:
	if offer.is_empty() or not job.is_empty():
		return
	var j := offer
	offer = {}
	j["have"] = 0.0
	j["t"] = j["time"]
	var p: Vector3 = q.feet()
	var sd: int = 1 if p.z >= 0.0 else -1
	j["side"] = sd
	match j["kind"]:
		"stain":
			j["spots"] = PackedVector2Array()
			for i in int(j["need"]):
				j["spots"].append(_spot(q, 24.0 if q.mode != 1 else 12.0, 8.0))
		"sector":
			var best := Vector2i(0, -1)
			var bd := 1.0e9
			var row1: int = clampi(int((Game.max_height() + 1.5) / Game.SEC) - 1, 0, Game.SROWS - 1)
			var c0 := int(floor(clampf(p.x, Game.X0, Game.X1 - 1.0) / Game.SEC))
			for c in range(maxi(-Game.WCOLS / 2, c0 - 12), mini(Game.WCOLS / 2, c0 + 13)):
				for r in range(0, row1 + 1):
					if Game.is_clean(Game.sec_key(c * 10.0 + 5.0, r * 10.0 + 5.0, sd)):
						continue
					var d: float = Vector2(c * 10.0 + 5.0 - p.x, r * 10.0 + 5.0 - p.y).length()
					if d < bd:
						bd = d
						best = Vector2i(c, r)
			if best.y < 0:
				offer_next = 5.0
				Net.event("offer", [{}, 0.0])
				return
			j["key"] = Game.sec_key(best.x * 10.0 + 5.0, best.y * 10.0 + 5.0, sd)
			j["pos"] = Vector3(best.x * 10.0 + 5.0, best.y * 10.0 + 5.0, sd * (FZ + 0.25))
		"deliver":
			var dir: float = 1.0 if p.x - Game.X0 < j["dist"] + 30.0 or (rng.randf() < 0.5 and Game.X1 - p.x > j["dist"] + 30.0) else -1.0
			j["pos"] = Vector3(p.x + dir * j["dist"], 0.0, sd * (FZ + 13.0))
	_show_job(j)
	Net.event("job", j)

func _show_job(j: Dictionary) -> void:
	job = j
	offer = {}
	_clear_marks()
	Game.sound.emit("accept")
	match job["kind"]:
		"stain":
			var i := 0
			for s in job["spots"]:
				var n := Node3D.new()
				n.position = Vector3(s.x, s.y, job.get("side", 1) * (FZ + 0.09))
				n.rotation.y = 0.0 if job.get("side", 1) > 0 else PI
				n.set_meta("p", s)
				_marks.add_child(n)
				var m := StandardMaterial3D.new()
				m.albedo_color = Color(0.16, 0.10, 0.05)
				m.roughness = 0.30
				n.add_child(_splat(0.26, i * 13 + 3, m))
				world.marker(n, "얼룩", Vector3(0, 0.55, 0.1)).modulate = Color(0.55, 0.92, 1.0)
				i += 1
		"sector":
			var g := _glow(Color(0.25, 0.85, 1.0))
			for sd in [[Vector3(0, 5, 0), Vector3(10.2, 0.14, 0.1)], [Vector3(0, -5, 0), Vector3(10.2, 0.14, 0.1)], [Vector3(5, 0, 0), Vector3(0.14, 10.2, 0.1)], [Vector3(-5, 0, 0), Vector3(0.14, 10.2, 0.1)]]:
				world.big_box(_marks, sd[1], job["pos"] + sd[0], g, L_NOREFL)
		"deliver":
			var g2 := _glow(Color(0.25, 0.85, 1.0), 0.75)
			var o: Vector3 = job["pos"]
			for z in [-4.4, 4.4]:
				world.big_box(_marks, Vector3(0.35, 7.0, 0.35), o + Vector3(0, 3.5, z), g2, L_NOREFL)
			world.big_box(_marks, Vector3(0.35, 0.5, 9.2), o + Vector3(0, 7.0, 0), g2, L_NOREFL)
			world.big_box(_marks, Vector3(0.8, 160.0, 0.8), o + Vector3(0, 80.0, 0), _glow(Color(0.25, 0.85, 1.0), 0.22), L_NOREFL)

func _clear_marks() -> void:
	for c in _marks.get_children():
		c.queue_free()

func _end_job(ok: bool) -> void:
	if ok:
		var pay: float = Game.contract_reward() * job["k"]
		Game.gain(pay)
		Game.medals += 1
		Game.contracts_done += 1
		Net.say("의뢰 완료: %s  +%s 리얄, 훈장 +1" % [job["title"], Game.fmt(ceil(pay))], true, "job")
		if Game.contracts_done == 1:
			Net.say("훈장은 감독 사무소에서 특성으로 바꿉니다")
	else:
		Net.say("의뢰 시간 초과. 벌금은 없습니다")
	Net.event("job_end")
	_close_job()

func _close_job() -> void:
	job = {}
	_job_tag.visible = false
	_clear_marks()
	offer_next = 22.0

func _jobs(dt: float) -> void:
	if not Game.hub_open("office"):
		return
	var host: bool = not Net.client
	if job.is_empty():
		if offer.is_empty():
			offer_next -= dt
			if host and offer_next <= 0.0 and world.player.mode != 3:
				offer = _make_offer()
				offer_t = 45.0
				Game.sound.emit("offer")
				Net.event("offer", [offer, offer_t])
		else:
			offer_t -= dt
			if offer_t <= 0.0:
				offer = {}
				offer_next = 20.0
				Net.event("offer", [{}, 0.0])
		return
	job["t"] -= dt
	var p: Vector3 = world.player.feet()
	if host:
		match job["kind"]:
			"sector":
				job["have"] = 1.0 if Game.is_clean(job["key"]) else world.sector_progress(job["pos"].x, job["pos"].y, job["side"]) * 0.99
			"deliver":
				for q in [world.player.rig.s] + Net.others():
					if q.mode == 4 and q.cart.y * job["side"] > 0.0 and abs(q.cart.x - job["pos"].x) < 6.0:
						job["have"] = 1.0
	_job_tag.visible = job.has("pos") and world.player.mode != 3
	if _job_tag.visible:
		_job_tag.position = job["pos"] + Vector3(0, 6.2 if job["kind"] == "sector" else 9.0, 0.4 * job["side"])
		_job_tag.text = "의뢰 %d m" % int(Vector2(p.x - job["pos"].x, p.y - job["pos"].y).length())
	if host:
		if job["have"] >= job["need"] - 0.0001:
			_end_job(true)
		elif job["t"] <= 0.0:
			_end_job(false)

# ── 함께하기 ──
func net_state() -> Dictionary:   # 새로 들어온 사람에게 줄 지금 상황
	var spots := PackedVector2Array()
	for c in _marks.get_children():
		if c.has_meta("p"):
			spots.append(c.get_meta("p"))
	var j := job.duplicate()
	if j.has("spots"):
		j["spots"] = spots
	return {"offer": offer, "offer_t": offer_t, "job": j}

func net_apply(d: Dictionary) -> void:
	offer = d["offer"]
	offer_t = d["offer_t"]
	if not d["job"].is_empty():
		_show_job(d["job"])

func net_event(kind: String, data) -> void:
	match kind:
		"offer":
			offer = data[0]
			offer_t = data[1]
			if not offer.is_empty():
				Game.sound.emit("offer")
		"job":
			_show_job(data)
		"stain":
			_wipe_stain(data)
		"job_end":
			_close_job()

func net_vals() -> PackedFloat64Array:
	return PackedFloat64Array([job.get("have", 0.0), job.get("t", 0.0), offer_t])

func net_vals_apply(v: PackedFloat64Array) -> void:
	if not job.is_empty():
		job["have"] = v[0]
		job["t"] = v[1]
	offer_t = v[2]

func rebuild() -> void:   # 다른 작업장으로 옮겼다
	job = {}
	offer = {}
	_job_tag.visible = false
	_clear_marks()
	gold.visible = false
	gold_next = 30.0
	offer_next = 12.0
	storm_next = 300.0
	_storm_warned = false
	for i in finds.keys():
		finds[i]["node"].queue_free()
	finds.clear()
	for i in Game.FINDS.size():
		if not Game.found.has(i):
			_make_find(i)

# ── 모래폭풍 ──
func _storm(dt: float) -> void:
	if not Net.client and Game.storm <= 0.0 and Game.hand_cleaned > 250.0:
		storm_next -= dt
		if storm_next < 9.0 and not _storm_warned:
			_storm_warned = true
			Net.say("모래폭풍이 옵니다. 몰아치는 동안 손으로 닦은 유리는 값이 2배, 로봇은 절반 속도", true, "horn")
		if storm_next <= 0.0:
			Game.storm = 38.0
			_storm_warned = false
			storm_next = rng.randf_range(300.0, 420.0)
	_storm_k = move_toward(_storm_k, 1.0 if Game.storm > 3.0 else 0.0, dt / 4.0)
	var k: float = _storm_k if world.player.mode != 3 else 0.0
	var e: Environment = world.env
	e.fog_density = lerpf(_fog0, 0.017, k * k) * world.fog_k
	e.fog_sky_affect = 0.90 * k
	var dusty: Color = Color(0.72, 0.50, 0.30) * lerpf(1.0, 0.22, world.night)
	e.fog_light_color = world.day.fog.lerp(dusty, k)
	world.sun.light_energy = world.day.sun_e * lerpf(1.0, 0.43, k)
	world.set_storm(k)

func storm_level() -> float:
	return _storm_k

# ── 분실물 ──
func _make_find(i: int) -> void:
	var d: Dictionary = Game.FINDS[i]
	var n := Node3D.new()
	var fs: int = d.get("side", 1)
	n.position = Vector3(d["x"], d["y"], fs * (FZ + d["z"]))
	n.rotation.y = 0.0 if fs > 0 else PI
	add_child(n)
	var bx: Node3D = world.lk.lost_box()
	bx.position.y = 0.75
	n.add_child(bx)
	if d["y"] > 0.0:
		world.lk.box(n, Vector3(1.3, 0.08, 0.9), Vector3(0, 0.36, -0.15), world.lk.pbr(Color(0.055, 0.075, 0.09), 0.5, 0.4), 0.02)
	world.big_box(n, Vector3(0.22, 70.0 if d["y"] == 0.0 else 9.0, 0.22), Vector3(0, 36.0 if d["y"] == 0.0 else 6.0, 0), _glow(GOLD, 0.28), L_NOREFL)
	var tag: Label3D = world.marker(n, "분실물", Vector3(0, 2.0, 0))
	tag.modulate = GOLD
	finds[i] = {"node": n, "box": bx, "tag": tag}

func _finds(dt: float) -> void:
	var p: Vector3 = world.player.feet()
	var inside: bool = world.player.mode == 3
	for i in finds.keys():
		var f: Dictionary = finds[i]
		f["node"].visible = not world.cine.on()
		var at: Vector3 = f["node"].position
		var d: float = p.distance_to(at)
		f["box"].rotate_y(dt * 1.2)
		f["tag"].visible = not inside and d < 90.0 and d > 5.0
		var got: bool = d < (4.4 if world.player.mode == 4 else 2.6)
		if at.y > 0.0:
			got = p.z * at.z > 0.0 and abs(p.x - at.x) < 3.6 and p.y > at.y - 3.2 and p.y < at.y + 2.2 and (world.player.mode in [1, 2] or world.player.jet)
		if got and not inside and not f.has("sent"):
			f["sent"] = true
			Game.order("find", i)

func _on_found(i: int) -> void:
	if finds.has(i):
		finds[i]["node"].queue_free()
		finds.erase(i)
