extends Node
## 개발용: `-- --autotest --fresh`로 실행하면 장면을 돌며 user://shots/에 스크린샷을 찍고 끝낸다.
## `--only=ground,gondola`처럼 일부 장면만 고를 수도 있다.
## `--headless ... -- --autotest --soak --fresh`는 화면 없이 상점·의뢰·저장 규칙을 점검한다(저장은 dev_save.json을 따로 쓴다).
var world: Node
var out := "user://shots/"
var scenes: Array = []
var idx := -1
var wait := 0

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	world.hud.help.visible = false
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--net="):
			set_process(false)
			var d: Node = load("res://scripts/dev_net.gd").new()
			d.world = world
			add_child(d)
			return
	if OS.get_cmdline_user_args().has("--soak"):
		_soak()
		return
	if OS.get_cmdline_user_args().has("--probe"):
		world.hud.help.visible = true
		for c in world.get_children():   # 입력 확인용: 무거운 장면은 끄고 판정만 본다
			if c is Node3D and c != world.player and c != world.gondola and c != world.truck and not c is Camera3D and not c is StaticBody3D:
				c.visible = false
		world.env.background_mode = Environment.BG_COLOR
		world.env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		world.env.fog_enabled = false
		world.sun.shadow_enabled = false
		world.mirror_cam.cull_mask = 0
		if OS.get_cmdline_user_args().has("--rich"):
			Game.money = 1000.0
			Game.hand_cleaned = 100.0
			world.player.global_position = Vector3(78.0, 0.1, 119.0)
			world.player.yaw = PI
		if OS.get_cmdline_user_args().has("--late"):
			Game.money = 3.0e6
			Game.hand_cleaned = 2000.0
			Game.has_gondola = true
			Game.cable = 4
			Game.winch = 3
			Game.cart_lv = 4
			Game.has_caps = true
			Game.has_glide = true
			Game.has_boots = true
			Game.furn = 3
			Game.medals = 9
			Game.tool = 3
			Game.gondola_x = 60.0
			world.player.global_position = Vector3(66.0, 0.1, 104.0)
		return
	var only: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
	for n in ["coop", "coop2", "menu", "d_dawn", "d_noon", "d_dusk", "d_night", "d_night2", "d_night3", "rig", "rig2", "rig3", "ground", "truck", "hubs", "glass", "shop", "cart", "roller", "cart_out", "gondola", "gondola_down", "room", "boots", "glide", "gold", "storm", "big", "robots", "crew1", "crew2", "crew3", "crew4", "guns", "wave", "north", "north2", "west", "west2", "northg", "northb", "shop2", "shop3", "helpv", "drone", "c_west", "c_street", "c_walk", "c_night", "c_pub", "c_hats", "c_stall", "c_train", "gate", "gate2", "c_stand", "hat", "hat2", "hat3", "hat4", "c_far", "s_pub", "s_hats", "s_train", "s_steam", "s_room", "g_cart", "g_cart2", "station_v", "map", "pubmates", "hangar", "s_hangar", "sky", "sky2", "ship_v", "ship_b", "ship_out", "jet", "stand_e", "roof", "c_noon", "c_eve",
		"i0", "i1", "i2", "i3", "i4", "i5", "i6", "i7", "i8", "ride1", "ride2", "m_rain", "m_train", "m_sat", "m_tide", "entry", "entry2", "coats", "coats2", "coats3", "home1", "home3", "pal", "ledge", "zmap1", "zmap2", "zmap3", "title", "title2", "settings", "keys", "pause", "bases", "eastend", "s_cat", "pz1", "pz2", "pz3", "pz4", "pz5", "pz6", "pz7", "pz8", "pz9", "pz10", "s_radio", "s_junk", "s_sound", "pz11"]:
		if only.is_empty() or only.has(n):
			scenes.append(n)
	print("renderer: ", RenderingServer.get_current_rendering_method())

# 규칙 점검: 화면 없이 상점·의뢰·분실물·저장을 전부 한 번씩 돌린다
func _ok(name: String, c: bool) -> void:
	print("SOAK ", "통과 " if c else "실패 ", name)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _soak() -> void:
	await _frames(5)
	Game.tod = 12.0
	Game.opt["cut"] = false   # 장면은 따로 점검한다
	var p = world.player
	var e = world.events
	_ok("새 작업자는 벽 한가운데에 선다 (%.1f km)" % Game.km(p.global_position.x), absf(Game.km(p.global_position.x) - 85.0) < 0.1 and p.side == 1)
	# 정산: 트럭에 붓기 전에는 돈이 늘지 않는다
	Game.add_manual(10.0, 0.0)
	await _frames(20)
	_ok("닦기만 해서는 돈이 안 들어온다", Game.money == 0.0 and Game.carried == 10.0)
	stand(Game.truck_x, 107.6, PI, 0.0)
	await _frames(3)
	p._interact()
	while p.unloading:
		await _frames(1)
	_ok("트럭에서 E로 비우면 정산된다 (%.1f)" % Game.money, Game.carried == 0.0 and abs(Game.money - 15.0) < 0.2)
	# 높이·콤보·러시 배율
	Game.add_manual(1.0, 200.0)
	_ok("200 m 높이는 값 2배", abs(Game.carried_v - 2.0 * Game.combo) < 0.001)
	Game.settle(1.0)
	# 상점: 모든 줄을 끝까지 산다
	Game.hand_cleaned = 5000.0
	for id in ["tools", "garage", "office", "glass", "robots", "hangar", "ctrl", "matrix", "boots"]:
		Game.money = 1.0e15
		Game.medals = 999
		world.hud.open_shop(id, id)
		var n := 0
		for k in 400:
			var its: Array = world.hud._items()
			var hit := false
			for i in its.size():
				if its[i]["can"] and not (id in ["robots", "ctrl"] and k > 60):
					world.hud._press(i)
					n += 1
					hit = true
			if not hit:
				break
		_ok("상점 %s: %d번 구매" % [id, n], n > 0)
		world.hud.close_shop()
	_ok("전부 해금", Game.tool == 5 and Game.has_gondola and Game.cable == 4 and Game.winch == 3 and Game.cart_lv == 4 and Game.has_caps and Game.has_glide and Game.has_boots and Game.has_wave and Game.turret_n == Game.TURRET_MAX and Game.press == Game.PRESS_MAX and Game.furn == Game.FURN_MAX and Game.kiln and Game.perks["pay"] == 5 and Game.auto_settle() and Game.jet_lv == Game.JET.size() and Game.ship_lv == Game.SHIP.size())
	Game.robots = [0, 0, 0, 0, 0, 0, 0]
	Game.mx["c"] = 0.0
	await _new_stuff()
	# 의뢰 5종: 받기 → 끝내기, 그리고 시간 초과
	stand(60.0, 104.0, 0.0, 0.0)
	for kind in ["area", "stain", "height", "sector", "deliver"]:
		var o := {}
		for t in 200:
			e._last_kind = ""
			o = e._make_offer()
			if o["kind"] == kind:
				break
		e.offer = o
		e.accept()
		var m0: int = Game.medals
		await _frames(2)
		match kind:
			"area", "height":
				e.on_wipe(60.0, 499.0, 1.0, o["need"] + 1.0, true)
			"stain":
				for c in e._marks.get_children():
					if c.has_meta("p"):
						var q: Vector2 = c.get_meta("p")
						e.on_wipe(q.x, q.y, 1.0, 1.0, true)
			"sector":
				var k: int = e.job["key"]
				Game.complete_sector(k)
			"deliver":
				p._set_mode(4)
				Game.cart_pos = Vector2(e.job["pos"].x, 113.0)
		await _frames(3)
		_ok("의뢰 %s: %s" % [kind, o["title"]], Game.medals == m0 + 1 and e.job.is_empty())
	p._set_mode(0)
	e.offer = e._make_offer()
	e.accept()
	e.job["t"] = 0.01
	await _frames(3)
	_ok("의뢰 시간 초과 처리", e.job.is_empty())
	# 분실물 전부(남벽·북벽)
	for i in Game.FINDS.size():
		var d: Dictionary = Game.FINDS[i]
		if d["y"] > 0.0:
			p._set_mode(2)
			p.wall_pos = Vector2(d["x"], d["y"])
			p.side = d.get("side", 1)
		else:
			p._set_mode(0)
			p.global_position = Vector3(d["x"], 0.1, d.get("side", 1) * (100.0 + d["z"] + 1.0))
		await _frames(3)
	_ok("분실물 %d/%d" % [Game.found.size(), Game.FINDS.size()], Game.found.size() == Game.FINDS.size())
	# 캡슐
	p._set_mode(0)
	p.side = 1
	stand(Game.truck_x + 20.0, 104.0, 0.0, 0.0)
	await _frames(2)
	Game.add_manual(50.0)
	var m1: float = Game.money
	p._throw_capsule()
	_ok("캡슐: 던지면 통이 빈다", Game.carried == 0.0 and Game.flying == 50.0)
	while world._caps.size() > 0:
		await _frames(1)
	_ok("캡슐: 도착하면 정산", Game.flying == 0.0 and Game.money > m1)
	# 황금 얼룩, 폭풍
	e.gold.visible = true
	e.gold.position = Vector3(60, 2, 100.1)
	e.on_wipe(60.0, 2.0, 0.5, 0.1, true, -1)
	_ok("반대쪽 벽에서는 안 잡힌다", e.gold.visible)
	e.on_wipe(60.0, 2.0, 0.5, 0.1, true)
	_ok("황금 얼룩 → 러시 %d초" % int(Game.rush), Game.rush > 20.0)
	e.storm_next = 0.01
	await _frames(3)
	var day0 := []
	for h in [7.0, 12.0, 18.0, 23.0]:
		Game.tod = h
		day0.append(Game.phase())
	_ok("시간대 넷", day0 == [0, 1, 2, 3])
	_ok("모래폭풍 시작", Game.storm > 30.0)
	# 저장 왕복
	Game.robots = [3, 1, 0, 0, 0, 0, 0]
	Game.save_game()
	var before := [Game.tool, Game.cart_lv, Game.furn, Game.kiln, Game.medals, Game.found.duplicate(), Game.perks.duplicate(), Game.robots.duplicate()]
	var cash: float = Game.money
	var f := FileAccess.open(Game.SAVE_PATH, FileAccess.READ)
	Game.apply_state(JSON.parse_string(f.get_as_text()))
	_ok("저장 → 불러오기 같음", before == [Game.tool, Game.cart_lv, Game.furn, Game.kiln, Game.medals, Game.found, Game.perks, Game.robots] and abs(Game.money - cash) <= cash * 1.0e-14)
	Game.apply_state({"v": 1, "saved_at": Time.get_unix_time_from_system(), "money": 77.0, "tool": 2, "has_gondola": true, "cable": 1, "carried": 5.0, "robots": [2, 0, 0, 0, 0, 0, 0], "mx": {"c": 200, "w": 0, "s": 0, "l": 0, "e": 0}})
	_ok("이전 판 저장도 열린다", Game.money == 77.0 and Game.tool == 2 and Game.cart_lv == 0 and Game.carried_v == 5.0 and Game.found.is_empty())
	Game.apply_state({"front_col": 9, "col_prog": 12.0, "hand": [1000 * 50 + 3, 30000 * 50 + 7], "gondola_x": 40.0, "truck_x": 169990.0, "turret_n": 1, "turrets": [{"x": 120.0, "z": 105.0}]})
	_ok("이전 판(기지가 서쪽 끝)의 유리가 지금 기지 둘레로 옮겨진다", Game.front_0 == 8500 and Game.front_n == 9 and Game.is_clean(8508 * 50) and not Game.is_clean(8509 * 50) and Game.is_clean(9500 * 50 + 3) and absf(Game.col_x(8500)) < 0.1 and Game.gondola_x == 40.0 and Game.truck_x == -10.0 and Game.turrets[0]["x"] == 120.0)
	var kn := Game._moved(30000 * 50 + 7)
	_ok("북벽 섹터: 옛 x %.0f → 지금 x %.0f" % [(34000 - 1 - 30000) * 10.0, Game.col_x(kn / 50)], Game.is_clean(kn) and absf(Game.col_x(kn / 50) - (34000 - 1 - 30000) * 10.0) < 0.1)
	await _waste()
	await _late()
	await _input_test()
	await _scenes_test()
	# 끝까지 닦고 새 교대+
	Game.reset_vars()
	Game.tool = 3
	Game.robots = [0, 0, 0, 0, 0, 0, 40]
	Game.hand[5] = true
	Game.hand[20000 * 50] = true
	Game.recount()
	for q in range(12000, 12300):   # 초대형 장비가 먼저 닦아 둔 구간을 본대가 지나간다
		Game.wash_col(q)
	var steps := 0
	while not Game.won and steps < 40000:
		Game.crew_rate = 0.0
		Game._process(1.0)
		steps += 1
	_ok("두 벽을 끝까지 닦으면 완료 (%d초, %d열)" % [steps, Game.front_n], Game.won and Game.front_n == Game.COLS and abs(Game.side_done(1) - 1.0) < 1e-6 and abs(Game.side_done(-1) - 1.0) < 1e-6 and Game.zones.size() == 34 and Game.cdone_n == 0)
	Game.order("shift")
	_ok("새 교대+: 유리는 처음부터, 도구는 그대로", Game.shift == 1 and Game.front_n == 0 and Game.area_done() == 0.0 and Game.tool == 3 and Game.robots.max() == 0 and abs(Game.pay() - 2.25) < 0.001 and not Game.won)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Game.SAVE_PATH))
	get_tree().quit()

# 북벽, 순환도로, 작업조, 포탑, 물결포
func _new_stuff() -> void:
	var p = world.player
	var cr = world.crew
	Game.turrets = []
	stand(200.0, -103.0, PI, 0.0)
	await _frames(3)
	_ok("북벽 앞에 서면 북쪽으로 친다", p.side == -1)
	var a0 := Game.carried_v
	var c0 := Game.combo
	Game.tod = 12.0
	var got: float = world.clean_brush(200.0, 2.0, 1.0, -1)
	var k: int = Game.sec_key(200.0, 2.0, -1)
	_ok("북벽이 닦이고 값은 1.5배 (%.2f m²)" % got, got > 2.5 and Game.partial_n.has(k) and k / 50 >= 17000 and abs((Game.carried_v - a0) / got - 1.5 * c0 * 1.01) < 0.03)
	_ok("같은 자리 남벽은 그대로", not Game.partial.has(Game.sec_key(200.0, 2.0, 1)))
	Game.settle(1.0e9)
	# 카트로 서쪽 끝을 돌아 북벽까지
	p._set_mode(4)
	Game.cart_pos = Vector2(Game.X0 - 21.0, 112.0)
	Game.cart_yaw = 0.0
	p.cart_v = 0.0
	Input.action_press("fwd")
	var t0 := Time.get_ticks_msec()
	while Game.cart_pos.y > -112.0 and Time.get_ticks_msec() - t0 < 25000:
		await _frames(1)
	_ok("카트로 서쪽 끝을 돌아 북벽 도로에 닿는다 (z=%.0f)" % Game.cart_pos.y, Game.cart_pos.y <= -112.0 and p.side == -1)
	# 통로: 남벽 도로에서 곧장 북벽 도로까지. 첫 통로와 먼 통로 둘 다
	for gx in [Game.gate_x(Game.BASE_GATE), Game.gate_x(0), Game.gate_x(169)]:
		Game.cart_pos = Vector2(gx + 1.0, 118.0)
		Game.cart_yaw = 0.0
		p.cart_v = 0.0
		p.global_position = Vector3(gx + 1.0, 0.1, 118.0)
		await _frames(30)   # 충돌체가 따라올 시간
		Game.cart_pos = Vector2(gx + 1.0, 118.0)
		t0 = Time.get_ticks_msec()
		while Game.cart_pos.y > -112.0 and Time.get_ticks_msec() - t0 < 25000:
			await _frames(1)
		_ok("카트로 %.0f m 통로를 지나 북벽에 닿는다 (x=%.1f, z=%.0f, %.1f초)" % [gx, Game.cart_pos.x, Game.cart_pos.y, (Time.get_ticks_msec() - t0) / 1000.0], Game.cart_pos.y <= -112.0 and p.side == -1)
	# 도시 차도는 달리고 건물은 막는다
	Game.cart_pos = Vector2(Game.X0 - 12.0, 17.5)
	Game.cart_yaw = -PI * 0.5
	p.cart_v = 0.0
	t0 = Time.get_ticks_msec()
	while Game.cart_pos.x < Game.X0 + 400.0 and Time.get_ticks_msec() - t0 < 20000:
		await _frames(1)
	_ok("서문으로 들어가 도시 차도를 달린다 (x=%.0f)" % Game.cart_pos.x, Game.cart_pos.x >= Game.X0 + 400.0 and p.in_city())
	Game.cart_pos = Vector2(430.0, 17.5)
	Game.cart_yaw = PI
	p.cart_v = 0.0
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2500:
		await _frames(1)
	Input.action_release("fwd")
	_ok("건물은 뚫지 못한다 (z=%.1f)" % Game.cart_pos.y, Game.cart_pos.y > 20.0 and Game.cart_pos.y < 26.0)
	p.cart_v = 0.0
	await _city()
	await _flight()
	p.cart_v = 0.0
	# 작업조: 종류마다 200초를 돌려 이름값만큼 진짜 면적이 닦이는지 본다
	set_process(false)
	world.set_process(false)
	cr.set_process(false)
	Game.set_process(false)
	for side in [1, -1]:
		for i in 7:
			if side < 0 and i in [1, 2, 6]:
				continue
			stand(3000.0 + i * 700.0, side * 104.0, 0.0, 0.0)
			p.side = side
			Game.robots = [0, 0, 0, 0, 0, 0, 0]
			Game.robots[i] = 1
			Game.mx["l"] = 0.0
			Game.perks["l"] = 0
			cr._last.clear()
			var ar := Game.area_done()
			for n in 4000:
				cr._simulate(0.05)
				if n % 200 == 0:
					world._process(0.05)
			var rate: float = (Game.area_done() - ar) / 200.0
			_ok("%s %s: 초당 %.2f m² (이름값 %.2f)" % ["남벽" if side > 0 else "북벽", cr.NAMES[i], rate, Game.crew_rate], Game.crew_rate > 0.5 and abs(rate / Game.crew_rate - 1.0) < 0.22)
	Game.set_process(true)
	# 깃발
	Game.robots = [2, 0, 0, 0, 0, 0, 0]
	Game.do_flag(Vector3(9000.0, 200.0, -1))
	for n in 600:
		cr._simulate(0.05)
	var okf := true
	for u in cr.units:
		okf = okf and u["side"] == -1 and Vector2(u["p"].x - 9000.0, u["p"].y - 200.0).length() < 45.0
	_ok("깃발을 꽂으면 로봇이 그리로 간다", okf and cr.units.size() == 2)
	Game.do_flag(Vector3(Game.GONE, 0, 0))
	Game.robots = [0, 0, 0, 0, 0, 0, 0]
	# 포탑
	Game.press = 0
	Game.turret_n = 2
	Game.do_turret(Vector3(12000.0, 0.0, 105.0))
	Game.do_turret(Vector3(12100.0, 0.0, -105.0))
	Game.do_turret(Vector3(12200.0, 0.0, 105.0))
	_ok("가진 수만큼만 세운다", Game.turrets.size() == 2)
	cr._sync_guns()
	var a1 := Game.area_done()
	for n in 3000:
		cr._simulate(0.05)
	var gz: float = Game.area_done() - a1
	_ok("포탑 두 대가 앞 유리를 다 닦고 멈춘다 (%.0f m²)" % gz, gz > 300.0 and cr.guns[0]["idle"] and cr.guns[1]["idle"] and world.sector_progress(12001.0, 5.0, 1) > 0.6)
	Game.do_turret(Vector3(Game.GONE, 0.0, 0.0))
	_ok("거두면 다시 쓸 수 있다", Game.turrets.size() == 1)
	Game.turrets = []
	# 물결포
	var m0: float = Game.money
	var a2 := Game.area_done()
	cr.launch(13000.0, 0.0, 1, 1.0, true)
	for n in 400:
		if cr.waves.is_empty():
			break
		cr._process(0.02)
	_ok("물결포: %.0f m²를 닦고 바로 정산" % (Game.area_done() - a2), Game.area_done() - a2 > 20.0 and Game.money > m0 and cr.waves.is_empty())
	set_process(true)
	world.set_process(true)
	cr.set_process(true)
	p._set_mode(0)
	p.side = 1

func _hold(keys: Array, sec: float, f := Callable()) -> void:   # 키를 누른 채 게임 시간으로 sec초(또는 f가 참이 될 때까지)
	for k in keys:
		Input.action_press(k)
	var t := 0.0
	while t < sec and not (f.is_valid() and f.call()):
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.1)
	for k in keys:
		Input.action_release(k)

func _tap(k: String) -> void:
	Input.action_press(k)
	await _frames(1)
	Input.action_release(k)
	await _frames(1)

# 휴게소, 제트팩, 비행선
func _flight() -> void:
	var p = world.player
	var sv := [Game.mx["c"], Game.tool, Game.hand_cleaned]
	Game.mx["c"] = 0.0
	Game.tool = 3
	Game.hand_cleaned = 5000.0
	Game.drunk = 0
	Game.money = 1.0e6
	p._set_mode(0)
	stand(Game.gate_x(Game.BASE_GATE) + 60.0, 121.5, PI, 0.0)
	await _frames(45)
	var pr0: String = p.prompt
	p._interact()
	_ok("걸어서 휴게소에 E를 누르면 열린다 (%d줄, 안내: %s)" % [world.hud._items().size(), pr0], world.hud.shop_id == "stand" and world.hud._items().size() == 4 and pr0.contains("휴게소"))
	world.hud._press(1)
	_ok("휴게소에서 캔맥주를 마신다", Game.drunk == 1)
	Game.drunk = 0
	Game.keg_n = 3
	Game.keg_v = 330.0
	Game.cart_pos = Vector2(Game.gate_x(Game.BASE_GATE) + 66.0, 113.0)
	var m0 := Game.money
	world.hud._press(0)
	_ok("카트가 옆에 있으면 걸어서도 케그를 판다 (+%.0f)" % (Game.money - m0), Game.keg_n == 0 and Game.money > m0 + 200.0)
	world.hud.close_all()
	# 주민
	Game.tod = 13.0
	var noon: float = world.city.crowd()
	Game.tod = 20.0
	_ok("주민은 한낮에 줄고 저녁에 는다 (%.2f → %.2f)" % [noon, world.city.crowd()], noon < 0.35 and world.city.crowd() > 0.9)
	Game.tod = 12.0
	# 제트팩
	Game.jet_lv = 0
	Game.has_glide = false
	stand(600.0, 106.0, 0.0, 0.0)
	await _hold([], 0.3)
	await _tap("jump")
	await _hold([], 0.1)
	await _tap("jump")
	_ok("제트팩이 없으면 두 번 눌러도 못 뜬다", not p.jet)
	Game.has_glide = true
	Game.jet_lv = 1
	Game.fuel = 1.0
	await _hold([], 1.0)
	await _tap("jump")
	await _hold([], 0.15)
	await _tap("jump")
	_ok("공중에서 Space를 다시 누르면 제트팩이 켜진다", p.jet)
	await _hold(["jump"], 4.0)
	var y1: float = p.global_position.y
	_ok("Space로 오른다 (%.0f m, 연료 %.2f)" % [y1, Game.fuel], y1 > 30.0 and Game.fuel < 0.9)
	await _hold([], 1.0)
	_ok("놓으면 제자리에 떠 있다 (%.1f m)" % (p.global_position.y - y1), absf(p.global_position.y - y1) < 3.5)
	await _hold(["fwd"], 3.0)
	_ok("벽을 뚫지 못한다 (z=%.1f)" % p.global_position.z, p.global_position.z >= 100.3 and p.global_position.z < 101.5)
	var c0: float = Game.carried
	p.global_position.z = 103.5
	var at: Vector3 = p.global_position
	world.clean_swath(at.x - 3.0, at.y + 1.0, at.x + 3.0, at.y + 1.0, 1.0)
	_ok("높은 유리가 닦인다", Game.carried > c0 + 4.0)
	Game.has_boots = true
	p._toggle_boots()
	_ok("떠 있는 높이에서 바로 벽에 붙는다 (%.0f m)" % p.wall_pos.y, p.mode == 2 and p.wall_pos.y > 25.0)
	await _hold([], 4.2)
	_ok("발을 디디면 연료가 찬다", Game.fuel > 0.99)
	p._leap()
	_ok("벽에서 뛰면 제트팩이 켜진다", p.jet and p.mode == 0)
	Game.fuel = 0.02
	await _hold(["jump"], 1.2)
	_ok("연료가 떨어지면 날개로 바뀐다", not p.jet and p.gliding)
	# 창문
	Game.fuel = 1.0
	p._set_mode(0)
	p.global_position = Vector3(55.0, 23.0, 103.0)
	p._force_air = true
	p.jet = true
	await _frames(2)
	p._interact()
	_ok("떠서 열린 창문으로 들어간다", p.mode == 3 and p.room_id == "matrix")
	p.global_position = world.rooms["matrix"]["exit"]
	p._interact()
	await _frames(3)
	_ok("나오면 창밖에 떠 있다 (%.0f m)" % p.global_position.y, p.mode == 0 and p.jet and p.global_position.y > 18.0 and p.global_position.z > 100.4)
	# 도시 안 비행
	stand(300.0, 17.0, 0.0, 0.0)
	p.global_position.y = 6.0
	p._force_air = true
	p.jet = true
	Game.fuel = 1.0
	Game.jet_lv = 4
	await _hold(["jump", "fwd"], 7.0)
	_ok("도시 안에서는 건물 높이 아래로만 난다 (%.0f m, z=%.1f)" % [p.global_position.y, p.global_position.z], p.global_position.y <= 45.1 and absf(p.global_position.z) < 26.0)
	p.jet = false
	# 비행선: 부르기, 타기, 벽, 지붕 넘기, 붐, 정산, 뛰어내리기
	Game.ship_lv = 1
	stand(700.0, 112.0, 0.0, 0.0)
	await _frames(3)
	p._call_ship()
	await _hold([], 25.0, func(): return world.ship_call == null)
	await _frames(2)
	_ok("K로 부르면 내 옆에 내려온다 (%.1f m)" % p.feet().distance_to(Game.ship_pos), world.ship_call == null and p.prompt == "E: 비행선 타기")
	p._interact()
	_ok("E로 탄다", p.mode == 5)
	await _hold(["jump"], 3.0)
	_ok("Space로 떠오른다 (%.0f m)" % Game.ship_pos.y, Game.ship_pos.y > 12.0)
	Game.ship_yaw = 0.0
	await _hold(["fwd"], 6.0)
	_ok("벽에 막힌다 (z=%.1f)" % Game.ship_pos.z, absf(Game.ship_pos.z - 106.5) < 0.1)
	Game.ship_pos.y = 504.5
	await _hold(["fwd"], 16.0, func(): return Game.ship_pos.z < -115.0)
	_ok("지붕을 넘어 북벽으로 간다 (z=%.0f)" % Game.ship_pos.z, Game.ship_pos.z < -110.0 and p.side == -1)
	await _hold(["run"], 5.0)
	_ok("북벽 쪽으로 내려간다 (%.0f m)" % Game.ship_pos.y, Game.ship_pos.y < 480.0)
	Game.ship_lv = 2
	Game.carried = 0.0
	Game.carried_v = 0.0
	Game.ship_pos = Vector3(900.0, 100.0, -112.0)
	Game.ship_yaw = -PI * 0.5
	p.ship_v = 0.0
	p.ship_vy = 0.0
	world.hud.help.visible = false
	Game.cursor_mode = true
	p.held = true
	var a0 := Game.area_done()
	await _hold(["fwd"], 6.0)
	var got: float = Game.area_done() - a0
	p.held = false
	var sp1: float = world.sector_progress(930.0, 101.0, -1)
	_ok("세척 붐: 6초에 %.0f m², 통 %.1f m², 섹터 %.2f" % [got, Game.carried - got, sp1], got > 350.0 and absf(Game.carried - got) < 1.0 and sp1 > 0.3)
	Game.truck_side = -1
	Game.truck_x = 900.0
	world.truck.position = Vector3(900.0, 0.0, -112.0)
	Game.ship_pos = Vector3(903.0, 14.0, -114.0)
	p.ship_v = 0.0
	await _frames(3)
	m0 = Game.money
	p._interact()
	await _hold([], 5.0, func(): return not p.unloading)
	_ok("비행선에서 호스로 정산한다 (+%.0f)" % (Game.money - m0), Game.carried == 0.0 and Game.money > m0)
	Game.ship_pos.y = 60.0
	Game.fuel = 1.0
	p._interact()
	_ok("높은 데서 E를 누르면 제트팩으로 뛰어내린다", p.mode == 0 and p.jet)
	await _frames(3)
	p.jet = false
	p._set_mode(0)
	var d1: Dictionary = JSON.parse_string(JSON.stringify(Game.state_dict()))
	var sp: Vector3 = Game.ship_pos
	Game.jet_lv = 0
	Game.ship_lv = 0
	Game.ship_pos = Vector3.ZERO
	Game.apply_state(d1)
	_ok("제트팩과 비행선이 저장된다", Game.jet_lv == 4 and Game.ship_lv == 2 and Game.ship_pos.distance_to(sp) < 0.1)
	Game.truck_side = 1
	Game.truck_x = 12.0
	world.rebuild()
	Game.mx["c"] = sv[0]
	Game.tool = sv[1]
	Game.hand_cleaned = sv[2]
	Game.carried = 0.0
	Game.carried_v = 0.0
	stand(20.0, 104.0, 0.0, 0.0)

# 도시: 상점, 취기, 케그 납품, 모자, 고속철
func _city() -> void:
	var p = world.player
	Game.money = 1.0e6
	var n0 := 0
	for i in Game.FINDS.size():
		var f: Dictionary = Game.FINDS[i]
		if Game.free_at(f["x"], f.get("side", 1) * (100.0 + f["z"]), 0.3) or f["y"] > 0.0:
			n0 += 1
	_ok("분실물은 모두 갈 수 있는 자리에 있다 (%d/%d)" % [n0, Game.FINDS.size()], n0 == Game.FINDS.size())
	# 상점마다 문 앞에 서면 E로 열리고, 줄이 뜬다
	for i in Game.CITY_SHOPS.size():
		var d: Dictionary = Game.CITY_SHOPS[i]
		p._set_mode(0)
		stand(Game.gate_x(Game.BASE_GATE) + d["dx"], d["z"] - signf(d["z"]) * 3.0 if absf(d["z"]) > 15.0 else d["z"] + signf(d["z"]) * 2.0, 0.0, 0.0)
		await _frames(3)
		p._interact()
		if d["id"] == "train":
			_ok("고속철역에서 E를 누르면 구역 지도가 열린다", world.hud.zmap.visible and p.shop_open and p.station_here() == Game.BASE_GATE)
		else:
			_ok("%s가 E로 열린다 (%d줄)" % [d["name"], world.hud._items().size()], world.hud.shop_id == d["id"] and p.shop_open and world.hud._items().size() >= 4)
		world.hud.close_all()
	# 취기
	Game.drunk = 0
	Game.hat = 0
	Game.combo = 1.0
	Game.carried = 0.0
	Game.carried_v = 0.0
	Game.add_manual(1.0, 0.0)
	var v0: float = Game.carried_v
	Game.order("beer")
	Game.order("beer")
	Game.combo = 1.0
	Game.carried_v = 0.0
	Game.add_manual(1.0, 0.0)
	_ok("맥주 두 잔: 손값 +24%% (%.3f)" % (Game.carried_v / v0), Game.drunk == 2 and absf(Game.carried_v / v0 - 1.24) < 0.02)
	Game.cart_lv = 4
	Game.cart_pos = Vector2(62.0, -17.0)
	stand(63.0, -15.5, 0.0, 0.0)
	await _frames(3)
	p._interact()
	_ok("취하면 카트 시동이 안 걸린다", p.mode == 0)
	Game.order("soup")
	p._interact()
	_ok("해장국을 먹으면 걸린다", p.mode == 4 and Game.drunk == 0)
	# 케그: 싣고 북벽 휴게소까지 가서 판다
	p._set_mode(0)
	_ok("카트가 맥줏집 앞에 있다", world.city.cart_at_pub())
	for i in 15:
		Game.order("keg")
	var m0 := Game.money
	_ok("케그는 실을 수 있는 만큼만 (%d통), 넘친 값은 돌려받는다" % Game.keg_n, Game.keg_n == 12 and absf(m0 - (1.0e6 - 12.0 * Game.BREW[0][1])) < 400.0)
	p._set_mode(4)
	var st: Dictionary = Game.STANDS[1]
	Game.cart_pos = Vector2(Game.gate_x(Game.BASE_GATE) + st["dx"], -112.0)
	p.global_position = Vector3(Game.cart_pos.x, 0.0, Game.cart_pos.y)
	await _frames(45)
	p._interact()
	_ok("북벽 휴게소에 팔면 이익이 난다 (+%.0f)" % (Game.money - m0), Game.keg_n == 0 and Game.money - m0 > 12.0 * Game.BREW[0][1])
	var bg: int = Game.BASE_GATE
	var pr := Game.stand_price(bg, 1)
	Game.keg_n = 12
	Game.keg_v = 1320.0
	Game.sell_kegs(bg, 1)
	_ok("같은 휴게소에 몰아 팔면 시세가 내린다", Game.stand_price(bg, 1) < pr)
	Game.order("brew")
	_ok("양조 설비 단계가 오른다", Game.brew == 1)
	# 모자와 음식
	var cap0 := Game.cap()
	Game.order("hat", 1)
	_ok("안전모: 통 +20%%", Game.hat == 1 and Game.hats & 2 != 0 and absf(Game.cap() / cap0 - 1.2) < 0.01)
	Game.order("food", 3)
	_ok("팔라펠: 통 +50%% (%.2f배)" % (Game.cap() / cap0), Game.cap() / cap0 > 1.6)
	Game.food = 0
	Game.grant("hat", 0)
	await _rail()
	# 저장
	Game.brew = 3
	Game.hats = 0b1011
	Game.hat = 3
	Game.keg_n = 5
	Game.keg_v = 900.0
	var d1: Dictionary = JSON.parse_string(JSON.stringify(Game.state_dict()))
	var sts := Game.stations.duplicate()
	Game.brew = 0
	Game.hats = 0
	Game.stations = []
	Game.apply_state(d1)
	_ok("도시 진행이 저장된다", Game.brew == 3 and Game.hats == 0b1011 and Game.stations == sts)
	Game.keg_n = 0
	Game.keg_v = 0.0
	Game.hat = 0
	Game.drunk = 0
	Game.carried = 0.0
	Game.carried_v = 0.0
	Game.money = 1.0e6
	Game.gain(NAN)
	_ok("NaN이 잔고를 망치지 않는다", Game.money == 1.0e6)

var _pt := 0.0
func _probe(dt: float) -> void:
	_pt += dt
	if _pt > 0.2:
		_pt = 0.0
		var p = world.player
		print("PROBE help=", world.hud.help.visible, " shop=", world.hud.shop.visible, " cursor=", Game.cursor_mode, " mmode=", Input.mouse_mode, " mode=", p.mode, " pos=", p.global_position.snapped(Vector3.ONE * 0.1), " yaw=", snappedf(p.yaw, 0.01), " pitch=", snappedf(p.pitch, 0.01), " ring=", p.ring_on, p.ring_at.snapped(Vector3.ONE * 0.1), " cleaned=", snappedf(Game.cleaned, 0.1), " carried=", snappedf(Game.carried, 0.1), " money=", snappedf(Game.money, 0.1), " gond=", Vector2(Game.gondola_x, Game.gondola_y).snapped(Vector2.ONE * 0.1), " truck=", snappedf(world.truck.position.x, 0.1), " cart=", Game.cart_pos.snapped(Vector2.ONE * 0.1), " cv=", snappedf(p.cart_v, 0.1), " unl=", p.unloading, " combo=", snappedf(Game.combo, 0.01), " med=", Game.medals, " lv=", Game.cart_lv, " wall=", p.wall_pos.snapped(Vector2.ONE * 0.1), " hand=", snappedf(Game.hand_cleaned, 0.1), " job=", world.events.job.get("title", ""), " offer=", world.events.offer.get("title", ""), " tool=", Game.tool, " q=", Game.quality, " menu=", world.hud.menu.visible, " peers=", Net.peers.size(), " client=", Net.client, " seen=", Net.others().size(), " nick=", Game.nick, " tod=", snappedf(Game.tod, 0.01), " side=", p.side, " cyaw=", snappedf(Game.cart_yaw, 0.01), " guns=", Game.turrets.size(), " gunn=", Game.turret_n, " wcd=", snappedf(Game.wave_cd, 0.1), " wave=", Game.has_wave, " units=", world.crew.units.size(), " crew=", snappedf(Game.crew_rate, 0.1), " flag=", 0 if Game.flag.is_empty() else 1, " nd=", snappedf(Game.side_done(-1) * 8.5e7, 0.1), " bots=", Game.robots[0] + Game.robots[1] + Game.robots[2] + Game.robots[3])

func _process(dt: float) -> void:
	if OS.get_cmdline_user_args().has("--soak"):
		return
	if scenes.is_empty():
		_probe(dt)
		return
	wait -= 1
	RenderingServer.render_loop_enabled = wait <= 4   # 기다리는 동안은 그리지 않는다(소프트웨어 렌더링이 느리다)
	if wait > 0:
		return
	if idx >= 0:
		get_viewport().get_texture().get_image().save_png(out + scenes[idx] + ".png")
		print("SHOT %s 그리기 %d번, 삼각형 %d만" % [scenes[idx], int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 10000.0)])
		print("shot ", scenes[idx], " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	idx += 1
	if idx >= scenes.size():
		get_tree().quit()
		return
	Engine.time_scale = 1.0
	world.cine.stop()
	call("_" + scenes[idx])
	wait = 7 if scenes[idx] in ["truck", "gold"] else 14

func stand(x: float, z: float, yaw: float, pitch: float) -> void:
	var p = world.player
	p._set_mode(0)
	p._blend = 0.0
	p.global_position = Vector3(x, 0.1, z)
	p.yaw = yaw
	p.pitch = pitch

func wipe_rect(x0: float, y0: float, x1: float, y1: float) -> void:
	var r: float = Game.brush_r()
	var y := y0
	var i := 0
	while y <= y1:
		var x := x0
		while x <= x1:
			world.clean_brush(x, y + sin(x * 1.7 + i) * r * 0.25, r)
			Game.carried = 0.0
			Game.carried_v = 0.0
			x += r * 0.5
		y += r * 1.1
		i += 1

func _mate(id: int, name_: String, suit: int, f: Callable) -> void:   # 통신 없이 동료를 세워 본다
	Net.active = true
	Net.peers[1] = {"name": "나", "suit": 0}
	Net.peers[id] = {"name": name_, "suit": suit}
	if not Net.avatars.has(id):
		var a: Node3D = load("res://scripts/avatar.gd").new()
		a.world = world
		a.title = name_
		a.suit = suit
		world.add_child(a)
		Net.avatars[id] = a
	var q = load("res://scripts/rig.gd").S.new()
	f.call(q)
	Net.avatars[id].feed(Net.pack(q))

func _crew() -> void:
	Game.has_gondola = true
	Game.cart_lv = 3
	Game.gondola_x = 160.0
	Game.cart_pos = Vector2(200.0, 113.0)
	_mate(2, "민수", 1, func(q):
		q.pos = Vector3(25.5, 0.0, 102.8)
		q.yaw = 0.35
		q.ring = Vector3(24.6, 1.9, 100.1)
		q.touch = true
		q.wiping = true
		q.r = 0.6
		q.tool = 1
		q.gond = Vector2(70.0, 0.0)
		q.cart = Vector2(80.0, 113.0))
	_mate(3, "지은", 2, func(q):
		q.mode = 1
		q.pos = Vector3(31.0, 5.2, 102.0)
		q.gond = Vector2(31.0, 5.0)
		q.ring = Vector3(31.8, 7.2, 100.1)
		q.touch = true
		q.yaw = -0.2
		q.pitch = 0.1
		q.r = 0.9
		q.tool = 2
		q.cart = Vector2(90.0, 113.0))
	_mate(4, "현우", 3, func(q):
		q.mode = 4
		q.cart = Vector2(29.0, 108.2)
		q.cart_yaw = PI * 0.5 + 0.35
		q.pos = Vector3(29.0, 0.0, 108.2)
		q.gond = Vector2(100.0, 0.0))

func _coop() -> void:
	_base()
	_t_at(15.0)
	Game.tool = 1
	wipe_rect(21.0, 0.4, 25.0, 2.6)
	_crew()
	stand(20.0, 108.0, -1.05, 0.10)

func _coop2() -> void:
	_t_at(20.2)
	_crew()
	stand(19.0, 110.0, -0.95, 0.10)

func _solo() -> void:
	for id in Net.avatars.keys():
		Net._drop_avatar(id)
	Net.active = false
	Net.peers.clear()

func _menu() -> void:
	_t_at(9.0)
	for id in Net.avatars.keys():
		Net._drop_avatar(id)
	Net.active = false
	Net.peers.clear()
	stand(20.0, 108.0, -1.05, 0.05)
	Net.rooms["192.168.0.12"] = {"name": "민수", "n": 2, "t": 99.0}
	Game.nick = "일로"
	world.hud.menu.name_e.text = "일로"
	world.hud.toggle_menu()

func _t_at(t: float) -> void:
	Game.tod = t
	world.day.apply()

func _d_dawn() -> void:
	_base()
	_t_at(6.4)
	Game.tool = 1
	stand(14.0, 104.6, -0.75, 0.02)

func _d_noon() -> void:
	world.hud.close_all()
	_t_at(12.0)
	stand(11.6, 102.9, 0.2, 0.05)

func _d_dusk() -> void:
	_solo()
	world.hud.close_all()
	_t_at(18.0)
	stand(30.0, 112.5, 1.25, 0.05)

func _d_night() -> void:
	world.hud.close_all()
	_t_at(23.5)
	stand(30.0, 113.0, -1.0, 0.16)

func _d_night2() -> void:
	world.hud.close_all()
	_t_at(22.0)
	Game.tool = 1
	wipe_rect(6.0, 0.4, 11.0, 2.6)
	stand(11.6, 102.9, 0.35, 0.05)

func _d_night3() -> void:
	world.hud.close_all()
	_t_at(1.0)
	stand(60.0, 175.0, 0.1, 0.12)

func _base() -> void:
	world.hud.close_all()
	Game.rush = 0.0
	Game.storm = 0.0
	world.hud.shop.visible = false
	world.hud.shop_id = ""
	world.player.shop_open = false

func _outside(at: Vector3, to: Vector3) -> void:   # 바깥에서 본 작업자
	var c := Camera3D.new()
	c.cull_mask = 7
	world.add_child(c)
	c.global_position = at
	c.look_at(to)
	c.fov = 45.0
	c.make_current()

func _rig() -> void:
	_ground()
	_outside(Vector3(13.2, 1.5, 100.5), Vector3(11.6, 1.0, 102.4))

func _rig2() -> void:
	_cart()
	Input.action_release("fwd")
	world.player.cart_v = 0.0
	_outside(Vector3(37.6, 1.9, 108.8), Vector3(40.0, 1.0, 112.0))

func _rig3() -> void:
	_gondola()
	_outside(Vector3(55.6, 20.4, 100.8), Vector3(52.0, 19.2, 102.2))

func _ground() -> void:
	_solo()
	Game.tool = 1
	wipe_rect(6.0, 0.4, 11.0, 2.6)
	world.player.cam.make_current()
	stand(11.6, 102.6, 0.35, 0.0)

func _truck() -> void:
	world.hud.close_all()
	Game.carried = 60000.0
	Game.carried_v = 70.0
	Game.truck_x = 12.0
	world.truck.position.x = 12.0
	stand(10.0, 107.8, PI - 0.15, 0.10)
	world.player._start_unload()

func _hubs() -> void:
	Game.hand_cleaned = 450.0
	stand(60.0, 108.0, PI - 0.55, 0.06)

func _glass() -> void:
	Game.hand_cleaned = 450.0
	Game.furn = 2
	Game.stock = 900.0
	stand(180.0, 113.0, PI + 0.35, 0.08)

func _shop() -> void:
	Game.money = 5000.0
	Game.hand_cleaned = 450.0
	stand(78.0, 119.0, PI, 0.0)
	world.hud.open_shop("garage", "장비 정비소")

func _cart() -> void:
	world.hud.close_all()
	world.player.cam.make_current()
	_base()
	Game.cart_lv = 4
	Game.cart_pos = Vector2(40.0, 112.0)
	Game.cart_yaw = -PI * 0.5
	world.cart_call = null
	var p = world.player
	p._set_mode(4)
	p._blend = 0.0
	p.look = 0.0
	p.pitch = -0.12
	p.cart_v = 18.0

func _roller() -> void:
	_base()
	Game.cart_lv = 4
	Game.cart_pos = Vector2(40.0, 104.0)
	Game.cart_yaw = -PI * 0.5
	var p = world.player
	p._set_mode(4)
	p._blend = 0.0
	p.look = 0.75
	p._look_t = 99.0
	p.pitch = 0.02
	p.cart_v = 9.0
	p.held = true
	Input.action_press("fwd")

func _cart_out() -> void:
	Input.action_release("fwd")
	world.player.held = false
	Game.cart_lv = 4
	Game.cart_pos = Vector2(40.0, 112.0)
	Game.cart_yaw = -PI * 0.5 + 0.5
	stand(36.4, 114.6, -PI * 0.5 + 0.6, -0.18)

func _gondola() -> void:
	world.player.cam.make_current()
	Game.money = 5000.0
	Game.hand_cleaned = 450.0
	Game.has_gondola = true
	Game.cable = 2
	Game.tool = 2
	Game.gondola_x = 52.0
	Game.gondola_y = 18.0
	wipe_rect(46.0, 15.0, 52.5, 24.0)
	var p = world.player
	p._set_mode(1)
	p._blend = 0.0
	p.yaw = 0.25
	p.pitch = 0.05

func _gondola_down() -> void:
	_gondola()
	world.player.yaw = -1.1
	world.player.pitch = -0.55

func _room() -> void:
	world.player._enter_room(Game.WINDOWS[0])
	world.player._blend = 0.0

func _boots() -> void:
	world.player.cam.make_current()
	Game.has_boots = true
	var p = world.player
	p._set_mode(2)
	p._blend = 0.0
	p.wall_pos = Vector2(70.0, 30.0)
	p.heading = 1.1
	p.pitch = -0.28
	for i in 40:
		var o: Vector2 = p.wall_pos
		p.wall_pos += Vector2(cos(p.heading), sin(p.heading)) * 0.3
		world.clean_swath(o.x, o.y, p.wall_pos.x, p.wall_pos.y, Game.brush_r() * 1.2)
		Game.carried = 0.0

func _glide() -> void:
	world.player.cam.make_current()
	Game.has_glide = true
	Game.has_gondola = true
	stand(80.0, 140.0, -1.0, 0.05)
	world.player.global_position.y = 60.0
	world.player.gliding = true
	world.player._force_air = true
	world.player.velocity = Vector3(8, -2, 0)

func _gold() -> void:
	_base()
	Game.tool = 1
	stand(20.0, 103.4, -0.1, 0.0)
	var e = world.events
	e.gold.position = Vector3(21.0, 1.7, 100.1)
	e.gold.visible = true
	e.gold_t = 20.0
	e.offer = {"kind": "stain", "title": "찌든 얼룩 6개 지우기", "need": 6.0, "time": 70.0, "k": 1.0}
	e.accept()

func _storm() -> void:
	_base()
	Game.storm = 30.0
	world.events._storm_k = 1.0
	stand(26.0, 109.0, -1.25, 0.04)

func _big() -> void:
	_base()
	world.events._storm_k = 0.0
	Game.tool = 5
	Game.gondola_x = 150.0
	Game.gondola_y = 60.0
	Game.cable = 2
	world._goff = 5.2
	wipe_rect(140.0, 54.0, 152.0, 64.0)
	var p = world.player
	p._set_mode(1)
	p._blend = 0.0
	p.yaw = 0.2
	p.pitch = 0.0

func _robots() -> void:
	_base()
	_t_at(15.0)
	Game.robots = [3, 2, 1, 1, 0, 1, 0]
	Game.front_0 = 0
	Game.front_n = 9
	Game.has_gondola = true
	stand(74.0, 140.0, -0.55, 0.12)

func _run(sec: float) -> void:   # 작업조만 앞서 돌려 놓는다
	for n in int(sec / 0.05):
		world.crew._simulate(0.05)
	for u in world.crew.units:
		u["show"] = u["p"]

func _crew1() -> void:   # 땅에서 닦는 사람 눈에 보이는 Mk1·Mk2
	_solo()
	_base()
	_t_at(15.0)
	Game.reset_vars()
	Game.tod = 15.0
	world.rebuild()
	Game.tool = 1
	Game.robots = [3, 2, 0, 0, 0, 0, 0]
	stand(63.0, 107.0, 0.5, 0.12)
	world.player._process(0.02)
	_run(45.0)

func _crew2() -> void:
	Game.robots = [4, 3, 2, 1, 0, 0, 0]
	stand(60.0, 122.0, -0.25, 0.30)
	world.player._process(0.02)
	_run(25.0)

func _crew3() -> void:   # 밤
	_t_at(23.0)

func _crew4() -> void:   # 큰 장비
	_t_at(10.0)
	Game.robots = [4, 3, 2, 2, 1, 1, 1]
	stand(60.0, 175.0, -0.35, 0.22)
	world.player._process(0.02)
	_run(40.0)

func _guns() -> void:
	Game.reset_vars()
	Game.tod = 11.0
	world.rebuild()
	world.day.apply()
	Game.turret_n = 3
	Game.turrets = [{"x": 58.0, "z": 105.0}, {"x": 66.0, "z": 105.5}]
	stand(53.0, 112.0, -0.6, 0.10)
	world.player._process(0.02)
	world.crew._sync_guns()
	_run(30.0)

func _wave() -> void:
	Game.has_wave = true
	Game.tool = 3
	stand(80.0, 110.0, 0.0, 0.16)
	world.player._process(0.02)
	world.crew.launch(80.0, 0.0, 1, 1.0, true)
	for i in 12:
		world.crew._run_wave(world.crew.waves[0], 0.04)
	world.crew.waves[0]["v"] = 0.4

func _north() -> void:
	Game.reset_vars()
	Game.tod = 14.0
	world.rebuild()
	world.day.apply()
	Game.tool = 2
	stand(24.0, -104.0, PI - 0.5, 0.05)
	world.player._process(0.02)
	for i in 8:
		world.clean_swath(20.0, 0.5 + i * 0.5, 26.0 + sin(i) * 0.6, 0.5 + i * 0.5, 0.6, -1)

func _north2() -> void:
	Game.hand_cleaned = 2000.0
	stand(20.0, -112.0, -1.25, 0.04)

func _west() -> void:
	stand(-30.0, 122.0, 0.05, 0.02)

func _west2() -> void:
	stand(-22.0, 60.0, -0.75, 0.10)

func _northg() -> void:
	Game.has_gondola = true
	Game.gondola_side = -1
	Game.gondola_x = 52.0
	Game.gondola_y = 18.0
	Game.cable = 2
	Game.tool = 2
	var p = world.player
	p._set_mode(1)
	p.side = -1
	p._blend = 0.0
	p.yaw = PI + 0.25
	p.pitch = 0.05
	for i in 8:
		world.clean_swath(47.0, 15.0 + i, 52.5, 15.0 + i, 0.8, -1)

func _northb() -> void:
	Game.has_boots = true
	var p = world.player
	p._set_mode(2)
	p.side = -1
	p._blend = 0.0
	p.wall_pos = Vector2(70.0, 30.0)
	p.heading = 1.1
	p.pitch = -0.28
	for i in 40:
		var o: Vector2 = p.wall_pos
		p.wall_pos += Vector2(cos(p.heading), sin(p.heading)) * 0.3
		world.clean_swath(o.x, o.y, p.wall_pos.x, p.wall_pos.y, Game.brush_r() * 1.2, -1)
		Game.carried = 0.0


func _shop2() -> void:
	Game.money = 5000.0
	Game.hand_cleaned = 2000.0
	Game.turret_n = 1
	stand(84.0, -119.0, 0.0, 0.0)
	world.hud.open_shop("garage", "북벽 정비소")

func _shop3() -> void:
	Game.won = true
	Game.medals = 4
	world.hud.open_shop("office", "감독 사무소")

func _helpv() -> void:
	world.hud.close_all()
	world.hud.help.visible = true

func _drone() -> void:
	Game.reset_vars()
	Game.tod = 16.6
	world.hud.close_all()
	world.hud.help.visible = false
	world.rebuild()
	world.day.apply()
	Game.tool = 3
	Game.robots = [1, 0, 1, 2, 0, 0, 0]
	Game.flag = {"x": 60.0, "y": 11.0, "side": 1}
	stand(66.0, 117.0, 0.35, 0.26)
	world.player._process(0.02)
	_run(12.0)

# ── 도시 ──
func _city_base(t: float) -> void:
	Game.reset_vars()
	Game.tod = t
	Game.hand_cleaned = 2000.0
	Game.tool = 1
	Game.cart_lv = 2
	Game.cart_pos = Vector2(-400.0, 113.0)
	world.hud.close_all()
	world.hud.help.visible = false
	world.rebuild()
	world.day.apply()

func _c_west() -> void:
	_city_base(15.0)
	stand(-34.0, 24.0, -1.35, 0.10)

func _c_street() -> void:
	_city_base(15.0)
	stand(118.0, 17.0, -1.45, 0.12)

func _c_walk() -> void:
	_city_base(10.0)
	stand(420.0, 7.5, -1.55, 0.06)

func _c_night() -> void:
	_city_base(22.0)
	stand(300.0, 20.0, -1.75, 0.16)

func _c_pub() -> void:
	_city_base(20.5)
	Game.keg_n = 6
	Game.cart_pos = Vector2(66.0, -17.0)
	Game.cart_yaw = -PI * 0.5
	stand(52.0, -12.6, -0.35, 0.10)

func _c_hats() -> void:
	_city_base(14.0)
	stand(98.0, 13.4, PI + 0.35, 0.08)

func _c_stall() -> void:
	_city_base(17.0)
	stand(139.5, 15.8, 0.35, 0.02)

func _c_train() -> void:
	_city_base(11.0)
	stand(150.0, -6.5, -1.45, 0.16)
	world.city._tx = -20.0

func _gate() -> void:
	_city_base(15.0)
	stand(222.0, 118.0, -0.62, 0.06)

func _gate2() -> void:
	_city_base(15.0)
	stand(236.5, 70.0, PI, 0.05)

func _c_stand() -> void:
	_city_base(18.0)
	Game.keg_n = 8
	Game.keg_v = 800.0
	stand(289.0, 113.0, PI - 0.45, 0.03)

func _hat() -> void:   # 유리에 비친 모자
	_city_base(14.0)
	Game.hats = 127
	Game.hat = 3
	stand(60.0, 102.6, 0.0, -0.02)
	for i in 8:
		world.clean_swath(57.0, 0.4 + i * 0.4, 63.0, 0.4 + i * 0.4, 0.6)

func _hat2() -> void:
	Game.hat = 5

func _hat3() -> void:
	Game.hat = 2
	Game.drunk = 4

func _hat4() -> void:
	Game.drunk = 0
	Game.hat = 6

func _s_pub() -> void:
	_city_base(20.5)
	Game.money = 5000.0
	Game.keg_n = 2
	Game.drunk = 1
	Game.drunk_t = 60.0
	Game.cart_pos = Vector2(66.0, -17.0)
	stand(60.0, -20.5, 0.0, 0.0)
	world.hud.open_shop("pub", "두 벽 사이 호프")

func _s_hats() -> void:
	_city_base(14.0)
	Game.money = 25000.0
	Game.hats = 0b11
	Game.hat = 1
	stand(105.0, 20.5, PI, 0.0)
	world.hud.open_shop("hats", "모자 사막")

func _s_train() -> void:
	_city_base(14.0)
	Game.money = 700.0
	stand(183.0, -7.5, 0.0, 0.0)
	world.hud.open_shop("train", "고속철역")

func _s_steam() -> void:   # --fake-steam 과 함께
	_city_base(14.0)
	stand(60.0, 104.0, 0.0, 0.0)
	Net.steam.refresh_friends()
	Net.steam.invites = [{"lobby": 5, "name": "김건민"}]
	Net.steam.friends[1]["lobby"] = 77
	world.hud.toggle_menu()

func _s_room() -> void:
	Net.steam.host()
	Net.steam.refresh_friends()

func _pubmates() -> void:   # 모자를 쓴 동료와 케그를 실은 동료의 카트
	world.hud.close_all()
	_city_base(16.0)
	Game.cart_pos = Vector2(-400.0, 113.0)
	_mate(2, "민수", 1, func(q):
		q.pos = Vector3(62.0, 0.0, -19.0)
		q.yaw = -2.3
		q.hat = 2
		q.drunk = 3
		q.tool = 1
		q.cart = Vector2(70.0, -16.5)
		q.cart_yaw = -PI * 0.5 + 0.25
		q.kegs = 10
		q.gond = Vector2(300.0, 0.0))
	_mate(3, "지은", 2, func(q):
		q.pos = Vector3(64.6, 0.0, -20.4)
		q.yaw = -2.7
		q.hat = 5
		q.tool = 2
		q.cart = Vector2(400.0, 113.0)
		q.gond = Vector2(300.0, 0.0))
	stand(66.0, -11.6, 0.18, -0.02)

func _g_cart() -> void:   # 카트로 통로에 들어선다
	world.hud.close_all()
	_city_base(15.0)
	var p = world.player
	p._set_mode(4)
	p._blend = 0.0
	Game.keg_n = 8
	Game.keg_v = 880.0
	Game.cart_pos = Vector2(236.5, 112.0)
	Game.cart_yaw = 0.08
	p.look = 0.0
	p.pitch = -0.05

func _g_cart2() -> void:   # 북쪽으로 나와 도시를 가로지른다
	Game.cart_pos = Vector2(236.0, 62.0)
	Game.cart_yaw = -0.10

func _station_v() -> void:
	_city_base(13.0)
	world.player._set_mode(0)
	stand(170.0, -15.5, -0.95, 0.22)

func _map() -> void:
	world.hud.close_all()
	Net.leave("")
	_city_base(14.0)
	stand(60.0, 104.0, 0.0, 0.0)
	pass

func _c_far() -> void:
	_city_base(16.0)
	stand(120180.0, 17.0, -1.45, 0.14)

# ── 하늘 ──
func _air_base(t: float) -> void:
	_city_base(t)
	Net.active = false
	for id in Net.avatars.keys():
		Net._drop_avatar(id)
	Net.peers.clear()
	Game.hand_cleaned = 5000.0
	Game.tool = 4
	Game.has_gondola = true
	Game.cable = 3
	Game.jet_lv = 2
	Game.fuel = 0.8
	Game.ship_lv = 2
	Game.ship_pos = Game.SHIP_HOME
	world.ship_call = null

func _hangar() -> void:
	_air_base(9.0)
	Game.ship_lv = 0
	stand(336.0, 108.0, PI - 0.05, 0.12)

func _s_hangar() -> void:
	Game.money = 5.0e6
	Game.ship_lv = 1
	stand(350.0, 118.5, PI, 0.1)
	world.hud.open_shop("hangar", "비행 격납고")

func _sky() -> void:
	_air_base(7.6)
	stand(120.0, 150.0, PI + 0.3, 0.22)

func _sky2() -> void:
	_air_base(17.6)
	stand(200.0, 104.0, -0.9, 0.2)
	for i in 10:
		world.clean_swath(198.0, 0.4 + i * 0.4, 216.0, 0.4 + i * 0.4, 0.8)

func _ship_v() -> void:   # 비행선 안에서
	_air_base(15.0)
	var p = world.player
	p._board()
	p._blend = 0.0
	Game.ship_pos = Vector3(420.0, 60.0, 118.0)
	Game.ship_yaw = -PI * 0.5
	p.look = 0.0
	p.pitch = -0.05

func _ship_b() -> void:   # 붐으로 닦는 중(고개를 벽 쪽으로)
	var p = world.player
	p.look = 0.75
	p.pitch = 0.0
	p.held = true
	p.ship_v = 14.0
	Input.action_press("fwd")

func _ship_out() -> void:   # 밖에서 본 비행선(동료)
	Input.action_release("fwd")
	world.player.held = false
	_air_base(16.0)
	stand(420.0, 170.0, 0.25, 0.32)
	_mate(2, "민수", 1, func(q):
		q.mode = 5
		q.pos = Vector3(400.0, 22.0, 118.0)
		q.ship = q.pos
		q.ship_yaw = -PI * 0.5
		q.rolling = true
		q.wiping = true
		q.cart = Vector2(700.0, 113.0)
		q.gond = Vector2(700.0, 0.0))
	_mate(3, "지은", 2, func(q):
		q.pos = Vector3(426.0, 11.0, 150.0)
		q.yaw = 0.6
		q.jet = true
		q.thrust = 1.0
		q.tool = 2
		q.r = 0.9
		q.ship = Vector3(440.0, 0.6, 126.0)
		q.ship_yaw = PI * 0.5
		q.cart = Vector2(700.0, 113.0)
		q.gond = Vector2(700.0, 0.0))

func _jet() -> void:   # 제트팩으로 떠서 닦기
	_air_base(14.0)
	stand(600.0, 104.2, 0.0, 0.0)
	var p = world.player
	p.global_position.y = 30.0
	p._force_air = true
	p.jet = true
	for i in 6:
		world.clean_swath(594.0, 28.0 + i, 606.0, 28.0 + i, 1.0)

func _stand_e() -> void:
	_air_base(19.6)
	world.player.jet = false
	Game.money = 900.0
	stand(295.0, 120.4, PI, 0.02)
	world.city._place_stands(world.player.feet())
	world.player._interact()

func _roof() -> void:
	_air_base(12.0)
	var p = world.player
	p._board()
	p._blend = 0.0
	Game.ship_pos = Vector3(420.0, 515.0, 40.0)
	Game.ship_yaw = -1.1
	p.look = 0.0
	p.pitch = -0.35

func _c_noon() -> void:
	_city_base(13.0)
	world.player._set_mode(0)
	stand(118.0, 17.0, -1.45, 0.12)

func _c_eve() -> void:
	_city_base(20.0)
	stand(118.0, 17.0, -1.45, 0.12)

# ── 도입 영상, 열차, 초대형 장비(시간을 멈추고 한 장면씩) ──
func _at_intro(t: float) -> void:
	_city_base(7.4)
	world.player.cam.make_current()
	world.cine.intro()
	world.cine.t = t
	Engine.time_scale = 0.0

func _i0() -> void: _at_intro(1.4)
func _i1() -> void: _at_intro(3.5)
func _i2() -> void: _at_intro(5.2)
func _i3() -> void: _at_intro(6.6)
func _i4() -> void: _at_intro(8.7)
func _i5() -> void: _at_intro(10.6)
func _i6() -> void: _at_intro(13.3)
func _i7() -> void: _at_intro(14.8)
func _i8() -> void: _at_intro(16.55)

func _at_ride(t: float) -> void:
	_city_base(16.0)
	world.cine.ride(Game.BASE_ST, 125, func(): pass)
	world.cine.t = t
	Engine.time_scale = 0.0

func _ride1() -> void: _at_ride(1.6)
func _ride2() -> void: _at_ride(5.3)

func _at_mega(i: int, k: float) -> void:
	_city_base(15.0)
	Game.mega_lv = [1, 1, 1, 1]
	var rg := Game.mega_cols(i, 8600)
	world.mega.finish_all()
	world.mega.start(i, 1, rg.x, rg.y)
	var r: Dictionary = world.mega.runs[0]
	world.cine.watch(r)
	r["t"] = Game.MEGA[i]["sec"] * k
	while r["at"] < lerpf(r["a"], r["b"], k):
		world.mega._step(r)
	world.smap.update(world.smap_img)
	Engine.time_scale = 0.0

func _m_rain() -> void: _at_mega(0, 0.5)
func _m_train() -> void: _at_mega(1, 0.5)
func _m_sat() -> void: _at_mega(2, 0.5)
func _m_tide() -> void: _at_mega(3, 0.5)

func _entry() -> void:
	world.mega.finish_all()
	_city_base(9.0)
	world.player._set_mode(0)
	world.player.cam.make_current()
	stand(Game.st_x(Game.BASE_ST) + 7.0, 112.0, PI - 0.5, 0.08)

func _entry2() -> void:
	_city_base(20.5)
	stand(Game.st_x(85) - 1.0, 116.5, PI, 0.02)

func _line_up(at: Vector3, pose: String) -> void:
	for i in 8:
		var n: Node3D = world.lk.cat(i, pose)
		world.add_child(n)
		n.position = at + Vector3(i * 0.62, 0, 0)
		n.rotation.y = 0.35
		get_tree().create_timer(9.0).timeout.connect(n.queue_free)

func _coats() -> void:
	_city_base(9.5)
	_line_up(Vector3(-62.2, 0.0, 111.0), "sit")
	_line_up(Vector3(-62.2, 0.0, 113.0), "stand")
	stand(-60.0, 108.3, PI, -0.35)

func _coats2() -> void:
	_line_up(Vector3(-52.2, 0.0, 111.0), "stand")
	stand(-60.0, 108.3, PI, -0.35)

func _coats3() -> void:
	_line_up(Vector3(-72.2, 0.0, 111.0), "sleep")
	_line_up(Vector3(-72.2, 0.0, 112.6), "loaf")
	stand(-70.0, 108.3, PI, -0.35)

func _home1() -> void:
	_city_base(16.5)
	Game.cats = [0, 1, 2, 5]
	Game.cat_home = 1
	world.cats.rebuild()
	stand(-13.0, 114.4, PI, -0.08)

func _home3() -> void:
	_city_base(18.3)
	Game.cats = range(24)
	Game.cat_home = 3
	world.cats.rebuild()
	stand(-13.0, 111.0, PI, 0.12)

func _pal() -> void:
	_city_base(10.0)
	Game.cats = range(8)
	Game.pal = 0
	stand(30.0, 108.0, 0.5, -0.35)
	world.cats.pals.clear()

func _ledge() -> void:
	_city_base(9.0)
	Game.pal = -1
	Game.has_gondola = true
	Game.cable = 2
	Game.gondola_x = 101.5
	Game.gondola_y = 46.6
	var p = world.player
	p._set_mode(1)
	p.side = 1
	p._blend = 0.0
	p.yaw = -0.75
	p.pitch = -0.12

func _mess() -> void:   # 여기저기 닦인 벽
	_city_base(14.0)
	Game.tool = 4
	Game.hand_cleaned = 6000.0
	Game.money = 3.0e6
	Game.mega_lv = [2, 1, 0, 0]
	Game.robots = [6, 4, 2, 1, 0, 0, 0]
	for q in range(8560, 8640):
		for row in 50:
			if (q * 7 + row * 13) % 11 < 9 - row / 6:
				var k: int = q * 50 + row
				if not Game.is_clean(k):
					Game._tally(q, row)
					Game.hand[k] = true
	for q in range(9000, 10000):
		Game.wash_col(q)
	for q in range(5600, 5900):
		Game.wash_col(Game.COLS - 1 - q)
	world._rebuild_smap()

func _zmap1() -> void:
	_mess()
	stand(Game.st_x(Game.BASE_ST), 116.8, 0.0, 0.0)
	world.hud.toggle_map()

func _zmap2() -> void:
	world.hud.zmap.sel = 9
	world.hud.zmap.sel_x = 9200.0
	world.hud.zmap._scan()
	world.hud.zmap._aim(1)
	world.hud.zmap.hover = {"side": 1, "x": 17500.0}
	world.hud.zmap._refresh()

func _zmap3() -> void:
	world.hud.close_all()
	stand(230.0, 140.0, 0.6, 0.25)

func _title() -> void:
	_city_base(18.2)
	world.title.open()

func _title2() -> void:
	world.title.open()
	world.title._to("new")

func _settings() -> void:
	world.title.close()
	_city_base(14.0)
	stand(60.0, 104.0, 0.0, 0.0)
	world.hud.settings.tab = 0
	world.hud.open_settings()

func _keys() -> void:
	world.hud.settings.show_tab(3)

func _pause() -> void:
	world.hud.close_all()
	world.hud.toggle_pause()

func _bases() -> void:   # 기지 전경
	_city_base(8.0)
	stand(-70.0, 150.0, -0.9, 0.12)
	world.player.global_position.y = 0.1

func _eastend() -> void:
	_city_base(8.0)
	stand(85040.0, 60.0, 0.7, 0.10)

func _s_cat() -> void:
	_city_base(14.0)
	Game.cats = [0, 1, 2, 3, 8, 9]
	Game.cat_home = 1
	Game.money = 50000.0
	stand(-9.4, 118.0, PI, 0.0)
	world.hud.open_shop("cathome", "고양이 쉼터")

# ── 낭비 광장 ──
func _pz(t: float, lv: int, st: int) -> void:
	_city_base(t)
	Game.money = 3.0e6
	Game.radio_lv = lv
	Game.ch_n = 4 if lv > 0 else 0
	Game.radio_ch = 1
	Game.dancers = 8
	Game.statue = st
	Game.wishes = 34
	Game.wasted = 6.2e6
	for i in Game.FIGS.size():
		Game.figs[i] = 1 if i % 6 != 4 else 0
	world.radio.loud = 1.0

func _pz1() -> void:   # 길에서 본 전경
	_pz(9.0, 2, 4)
	stand(-93.0, 108.0, PI, 0.10)

func _pz2() -> void:   # 기지 쪽 문
	_pz(16.0, 2, 5)
	stand(-60.0, 119.0, PI * 0.5 + 0.18, 0.10)

func _pz3() -> void:   # 뽑기와 진열장
	_pz(10.0, 1, 1)
	stand(-86.4, 121.8, PI - 0.12, 0.10)

func _pz4() -> void:   # 만물상
	_pz(10.0, 1, 1)
	stand(-79.0, 121.0, PI, 0.05)

func _pz5() -> void:   # 라디오
	_pz(17.0, 3, 1)
	stand(-97.5, 120.6, PI, 0.08)

func _pz6() -> void:   # 분수
	_pz(11.0, 1, 3)
	stand(-111.6, 121.4, PI + 0.42, -0.14)

func _pz7() -> void:   # 다 키운 동상
	_pz(9.5, 3, 12)
	stand(560.0, 330.0, 1.42, 0.30)

func _pz8() -> void:   # 밤 불꽃놀이
	_pz(21.5, 2, 6)
	stand(-90.0, 112.0, PI + 0.25, 0.32)
	world.plaza.fw.start(1, 7)
	for i in 70:
		world.plaza.fw._process(0.1)

func _pz9() -> void:   # 벽에 비친 170 km 불꽃놀이
	_pz(21.5, 2, 6)
	stand(-150.0, 104.0, PI + 0.5, 0.42)
	world.plaza.fw.start(2, 11)
	for i in 160:
		world.plaza.fw._process(0.1)

func _pz10() -> void:   # 동료가 라디오를 차고 춤춘다
	_pz(10.0, 2, 2)
	var f := func(q):
		q.pos = Vector3(-95.4, 0.1, 122.4)
		q.yaw = 0.4
		q.radio = true
		q.gond = Vector2(-300, 0)
		q.cart = Vector2(-300, 120)
	_mate(2, "소라", 1, f)
	stand(-96.0, 118.6, PI, -0.05)
	Net.avatars[2].rig._still = 9.0

func _s_radio() -> void:
	_pz(10.0, 1, 1)
	Game.ch_n = 3
	stand(-97.5, 121.8, PI, 0.05)
	world.hud.open_shop("radio", "광장 라디오")

func _s_sound() -> void:
	_pz(10.0, 1, 1)
	world.hud.open_settings()
	world.hud.settings.show_tab(1)

func _pz11() -> void:   # 내 허리의 라디오
	_pz(10.0, 1, 1)
	Game.my_radio = true
	stand(-97.5, 118.4, PI, -1.15)

func _s_junk() -> void:
	_pz(10.0, 1, 1)
	stand(-79.0, 121.8, PI, 0.05)
	world.hud.open_shop("junk", "만물상")

func _waste() -> void:
	var p = world.player
	var pz = world.plaza
	var rd = world.radio
	Game.reset_vars()
	Game.idle = false
	Game.tod = 12.0
	world.rebuild()
	p._set_mode(0)
	Game.money = 1.0e9
	Game.my_radio = false
	Game.my_ch = 0
	var ok_ := true
	for q in pz.SPOTS:
		stand(q[1].x, q[1].z - (1.6 if q[0] == "wish" else 0.4), PI, 0.0)
		if q[0] == "wish":
			p.global_position.z = q[1].z - 3.4
		var at: Vector3 = p.global_position
		await _frames(6)
		if pz.near() != q[0] or not p.prompt.contains("E:") or Vector2(at.x - p.global_position.x, at.z - p.global_position.z).length() > 0.3:
			ok_ = false
			print("SOAK 실패 자리: ", q[0], " ", pz.near(), " ", p.prompt, " ", at, p.global_position)
	_ok("낭비 광장의 여섯 자리에 서면 안내가 뜬다", ok_)
	stand(-97.5, 123.2, PI, 0.0)
	await _frames(3)
	p._interact()
	_ok("라디오가 없으면 창에서 산다", world.hud.shop_id == "radio" and Game.radio_lv == 0 and rd.now() == "")
	world.hud._press(0)
	_ok("고물 라디오를 사면 첫 방송이 나온다 (%s)" % rd.st[0]["name"], Game.radio_lv == 1 and Game.ch_n == 1 and rd.st.size() >= 4)
	var t0 := Time.get_ticks_msec()
	while not (rd.tower["p"].playing or rd.tower["i"] == -2) and Time.get_ticks_msec() - t0 < 8000:
		await _frames(2)
	rd.tower["skip"] = 0.0
	if rd.tower["i"] == -2:   # 하필 노래 사이면 앞으로 돌린다
		rd.tower["skip"] = rd.GAP + 1.0
	await _frames(90)
	await get_tree().create_timer(1.2).timeout
	_ok("소리가 난다: %s (크기 %.2f)" % [rd.now(), rd.beat], rd.tower["p"].playing and rd.beat > 0.01 and rd.now().contains("♪"))
	_ok("라디오가 나오면 배경음악이 물러난다 (%.1f dB)" % AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")), AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")) < -20.0)
	var f0: String = rd.tower["file"]
	Game.order("station")
	Game.order("station")
	Game.order("station")
	Game.order("station")
	_ok("주파수 %d개를 모두 연다" % Game.ch_n, Game.ch_n == rd.st.size() and Game.radio_ch == rd.st.size() - 1)
	await _frames(20)
	_ok("돌리면 다른 노래가 나온다", rd.tower["file"] != f0)
	# 휴대용과 내 노래
	DirAccess.make_dir_recursive_absolute(rd.MINE)
	var mine: String = rd.MINE + "/07 - 점검용 노래.ogg"
	DirAccess.copy_absolute(ProjectSettings.globalize_path(rd.st[0]["files"][0]), ProjectSettings.globalize_path(mine))
	rd.toggle()
	_ok("휴대용 라디오를 켠다", Game.my_radio and rd.my_list().size() == rd.st.size() + 1)
	var seen: Array = []
	for i in rd.my_list().size():
		await _frames(4)
		seen.append(rd._cur(rd.me)["name"])
		rd.next_ch()
	_ok("I로 모든 방송과 내 노래를 돈다 (%s)" % ", ".join(seen), seen.size() == rd.st.size() + 1 and seen.has("내 노래") and Game.my_ch == 0)
	Game.my_ch = rd.st.size()
	t0 = Time.get_ticks_msec()
	while not rd.me["p"].playing and rd.me["i"] != -2 and Time.get_ticks_msec() - t0 < 8000:
		await _frames(2)
	_ok("내 노래 파일이 재생되고 제목은 번호를 뗀다 (%s)" % rd.title(rd.me["file"]), rd.me["file"] == mine and rd.title(mine) == "점검용 노래" and rd._len[mine] > 30.0)
	_ok("휴대용을 켜면 광장 소리는 안 들린다", rd.tower["p"].volume_db < -60.0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(mine))
	var w0: Dictionary = rd._where(rd.tower, rd._cur(rd.tower))
	rd.tower["skip"] += w0["len"] - w0["pos"] + 1.0
	await _frames(4)
	_ok("노래 사이에는 진행자가 말한다 (%s)" % rd.tower["now"], str(rd.tower["now"]).begins_with("DJ:") and not rd.tower["p"].playing)
	rd.tower["skip"] = 0.0
	rd.toggle()
	Game.order("radio")
	Game.order("radio")
	Game.order("radio")
	await _frames(4)
	_ok("금박 스피커까지 올린다", Game.radio_lv == 3 and pz._cones.size() == 8 and pz._bars.size() == 12)
	# 만물상
	world.hud.close_all()
	stand(-79.0, 122.6, PI, 0.0)
	await _frames(3)
	p._interact()
	_ok("만물상이 열린다", world.hud.shop_id == "junk" and world.hud._rows.size() == 1 + Game.HORNS.size() + 1)
	for i in range(1, Game.HORNS.size()):
		world.hud._press(1 + i)
	_ok("경적을 모두 사고 마지막 것이 달린다", Game.horns == (1 << Game.HORNS.size()) - 1 and Game.horn == Game.HORNS.size() - 1)
	world.hud._press(1)
	_ok("다른 경적으로 바꿔 단다", Game.horn == 0)
	for i in 9:
		world.hud._press(1 + Game.HORNS.size())
	await _frames(3)
	_ok("바람 인형 여덟이 춤춘다", Game.dancers == 8 and pz._dance.size() == 8)
	world.hud.close_all()
	Game.horn = 3
	pz.honk()
	_ok("경적을 연달아 못 누른다", pz._honk_t > 0.3)
	# 뽑기: 다 모을 때까지
	Game.money = 1.0e15
	stand(-87.5, 123.2, PI, 0.0)
	await _frames(3)
	var n0 := 0
	while Game.fig_kinds() < Game.FIGS.size() and n0 < 900:
		pz._prize_t = 0.0
		p._interact()
		n0 += 1
		if n0 % 20 == 0:
			await _frames(1)
	await _frames(3)
	_ok("모형 %d종을 %d번 만에 다 모은다" % [Game.fig_kinds(), n0], Game.fig_kinds() == Game.FIGS.size() and Game.figs.reduce(func(a, b): return a + b, 0) == Game.pulls)
	ok_ = true
	for i in pz._figs.size():   # 칸 밖으로 나온 모형이 없는가
		var hb := AABB()
		for m in pz._figs[i].find_children("*", "MeshInstance3D", true, false):
			if m.mesh and i != 18:
				var b: AABB = pz._figs[i].global_transform.affine_inverse() * m.global_transform * m.mesh.get_aabb()
				hb = b if hb.size == Vector3.ZERO else hb.merge(b)
		if hb.size.y > 0.80 or hb.size.x > 1.35 or hb.position.y < -0.08:
			ok_ = false
			print("SOAK 실패 모형 크기: ", Game.FIGS[i][0], " ", hb)
	_ok("모형이 모두 칸 안에 들어간다", ok_)
	# 동상, 불꽃놀이, 분수
	Game.money = 1.0e12
	for i in 13:
		Game.order("statue")
	await _frames(3)
	_ok("동상을 600 m까지 키운다", Game.statue == Game.STATUE_H.size() and pz._statue and absf(pz._statue.position.z - pz.statue_pos(600.0).z) < 0.1)
	for i in 3:
		Game.order("fw", i)
		var again := Game.money
		Game.order("fw", i)
		ok_ = ok_ and Game.money == again and pz.fw._q.size() + pz.fw._live.size() >= int(Game.FW[i][2]) - 1
		for k in 700:
			pz.fw._process(0.1)
			if k % 40 == 0:
				await _frames(1)
		ok_ = ok_ and not pz.fw.busy()
		Game.fw_t = 0.0
	_ok("불꽃놀이 세 가지가 끝까지 터지고 치워진다", ok_ and pz.fw.get_child_count() == 1)
	Game.money = 1.0e6
	stand(-114.0, 122.4, PI, 0.0)
	await _frames(3)
	p._interact()
	_ok("동전 하나는 잔고의 1%", absf(Game.money - 990000.0) < 1.0 and Game.wishes == 1)
	for i in 29:
		p._interact()
	await _frames(40)
	_ok("서른 번 던지면 금색 오리가 떠오른다", Game.wishes == 30 and pz._duck.visible and pz._coins.get_child_count() == 30)
	_ok("낭비한 돈이 쌓이고 칭호가 오른다 (%s리얄, %s)" % [Game.fmt(Game.wasted), Game.WASTE_RANK[Game.waste_rank()][1]], Game.wasted > 1.0e8 and Game.waste_rank() >= 5)
	# 저장
	var st0 := [Game.radio_lv, Game.ch_n, Game.radio_ch, Game.dancers, Game.statue, Game.horns, Game.figs.duplicate(), Game.pulls, Game.wishes]
	var ws := Game.wasted
	var js := JSON.stringify(Game.state_dict())
	Game.reset_vars()
	await _frames(3)
	_ok("새로 시작하면 광장이 빈다", Game.radio_lv == 0 and Game.fig_kinds() == 0 and pz._dance.is_empty() and pz._statue == null and not rd.tower["p"].playing)
	Game.apply_state(JSON.parse_string(js))
	await _frames(3)
	_ok("저장했다 불러오면 그대로다", st0 == [Game.radio_lv, Game.ch_n, Game.radio_ch, Game.dancers, Game.statue, Game.horns, Game.figs, Game.pulls, Game.wishes] and absf(Game.wasted - ws) < 1.0 and pz._dance.size() == 8)
	var pay := [Game.pay(), Game.cap(), Game.hand_mult(0.0)]
	Game._no_waste()
	_ok("성능에는 아무 도움이 안 된다", pay == [Game.pay(), Game.cap(), Game.hand_mult(0.0)])
	Game.reset_vars()
	Game.horn = 0
	Game.my_radio = false
	Game.save_settings()
	Game.tod = 12.0
	Game.money = 1.0e6
	Game.tool = 3
	Game.has_gondola = true
	Game.cart_lv = 4
	await _frames(2)

# ── 철도, 정기권, 고양이 ──
func _rail() -> void:
	var p = world.player
	p._set_mode(0)
	Game.money = 1.0e6
	Game.rail_pass = false
	stand(Game.st_x(Game.BASE_ST), 118.6, PI, 0.0)
	world.city.update(p.feet(), 0.02)
	await _frames(3)
	_ok("기지 앞 역 입구에 서면 안내가 뜬다 (%s)" % p.prompt, p.station_here() == Game.BASE_ST and p.prompt.contains("열차"))
	p._interact()
	_ok("역에서 E를 누르면 지도가 열린다", world.hud.zmap.visible)
	var z = world.hud.zmap
	z._click({"side": -1, "x": Game.gate_x(20) + 3.0})
	_ok("지도에서 북벽을 고르면 그 구역이 보인다", z.sel == Game.zone_of(Game.gate_x(20), -1) and z._dest() == 20)
	var md := Game.medals
	var m0 := Game.money
	z._ride()
	await _frames(40)
	_ok("열차로 20 km역 북벽 쪽에 내린다 (x=%.0f, z=%.0f, -%.0f리얄)" % [p.global_position.x, p.global_position.z, m0 - Game.money], absf(p.global_position.x - Game.st_x(20)) < 3.0 and p.side == -1 and p.global_position.z < -100.0 and Game.medals == md + 1 and m0 - Game.money > 300.0)
	_ok("내린 자리가 역 앞이다", p.nearest_station()[0] == 20 and p.nearest_station()[1] < 12.0)
	Game.order("pass")
	_ok("정기권을 사면 공짜", Game.rail_pass and Game.fare(3, 100) == 0.0)
	stand(Game.st_x(20), -118.6, 0.0, 0.0)
	await _frames(25)
	world.hud.toggle_map()
	z._go(Game.BASE_ST, 1)
	await _frames(10)
	_ok("기지로 돌아온다", absf(p.global_position.x - Game.st_x(Game.BASE_ST)) < 3.0 and p.side == 1)
	# 고양이
	Game.cats = []
	Game.cat_home = 0
	world.cats._settle()
	var met := 0
	var pay0 := Game.hand_mult(0.0)
	for i in Game.CATS.size():
		var c: Dictionary = Game.CATS[i]
		var sd: int = c.get("side", 1)
		var at := Vector3(c["x"], c["y"], sd * (100.0 + c["z"]))
		if c["y"] > 3.0:
			p._set_mode(2)
			p.side = sd
			p.wall_pos = Vector2(c["x"] + 1.0, c["y"])
		else:
			p._set_mode(0)
			for q in 16:   # 고양이 둘레에서 설 수 있는 자리
				var o := Vector2(cos(q * 0.4), sin(q * 0.4)) * 1.7
				if Game.free_at(at.x + o.x, at.z + o.y, 0.4):
					p.global_position = Vector3(at.x + o.x, 0.1, at.z + o.y)
					break
			p.velocity = Vector3.ZERO
		await _frames(2)
		var n: Dictionary = world.cats.near()
		if not n.is_empty() and n["i"] == i:
			p._interact()
			if world.hud.shop.visible or world.hud.zmap.visible:
				print("SOAK 실패 고양이 대신 창이 열렸다: ", c["name"])
				world.hud.close_all()
		else:
			print("SOAK 실패 고양이에게 손이 안 닿는다: ", c["name"], " ", p.feet(), " ", n)
		met = Game.cats.size()
	_ok("고양이 %d/%d마리를 E로 쓰다듬었다" % [met, Game.CATS.size()], met == Game.CATS.size())
	_ok("손값이 오른다 (×%.2f)" % (Game.hand_mult(0.0) / pay0), Game.hand_mult(0.0) / pay0 > 1.2 and Game.cat_t > 80.0)
	p._set_mode(0)
	Game.cats = Game.cats.slice(0, 7)
	Game.money = 1.0e7
	stand(Game.CAT_HOME_POS.x + 3.6, Game.CAT_HOME_POS.z - 2.6, PI, 0.0)
	await _frames(3)
	p._interact()
	_ok("팻말 앞에서 E를 누르면 쉼터가 열린다", world.hud.shop_id == "cathome")
	for i in 3:
		world.hud._press(1)
	_ok("쉼터를 끝까지 늘린다", Game.cat_home == 3)
	world.hud._press(2)
	_ok("한 마리를 데리고 다닌다", Game.pal == 0)
	world.hud.close_all()
	stand(150.0, 104.0, 0.0, 0.0)
	await _hold(["right"], 3.0)
	await _frames(20)
	_ok("고양이가 따라온다 (%.1f m)" % p.global_position.distance_to(world.cats.pals[1]["pos"]), world.cats.pals.has(1) and p.global_position.distance_to(world.cats.pals[1]["pos"]) < 6.0)
	Game.pal = -1
	Game.combo = 2.0
	Game.cat_t = 5.0
	for i in 80:
		Game.keep_combo(0.05, false)
	_ok("골골송이 콤보를 지킨다", Game.combo == 2.0)
	Game.cats = []
	Game.cat_home = 0
	Game.cat_t = 0.0
	world.cats._settle()

# ── 구역 집계와 초대형 장비 ──
func _same_tally() -> bool:   # 하나씩 센 값과 처음부터 다시 센 값이 같은가
	var a := [Game.tot_n, Game.zone_n.duplicate(), Game.panel_n.duplicate(), Game.zones.duplicate()]
	a[3].sort()
	Game.recount()
	var b := Game.zones.duplicate()
	b.sort()
	return a[0] == Game.tot_n and a[1] == Game.zone_n and a[2] == Game.panel_n and a[3] == b

func _late() -> void:
	var p = world.player
	Game.reset_vars()
	world.rebuild()
	Game.tod = 12.0
	_ok("처음에는 모든 구역이 0%%", Game.zone_area(8) == 0.0 and Game.zone_area(33) == 0.0 and Game.area_done() == 0.0 and Game.panel_k(Game.panel_of(235.0, 5.0, 1)) == 0.0)
	# 손으로 판 하나를 끝낸다
	var c0 := Game.col_of(405.0, 1)
	var got := [0, 0.0]
	var f := func(pn: int, b: float):
		got[0] += 1
		got[1] = b
	Game.panel_done.connect(f)
	for c in 10:
		for row in 10:
			Game.complete_sector((c0 + c) * 50 + row)
	_ok("100 m 판을 끝내면 보너스 (+%.0f)" % got[1], got[0] == 1 and got[1] > 1500.0 and Game.panel_k(Game.panel_of(450.0, 50.0, 1)) == 1.0)
	Game.panel_done.disconnect(f)
	_ok("집계가 맞다(손)", _same_tally())
	# 살 수 있는 조건
	Game.money = 1.0e12
	Game.hand_cleaned = 10.0
	Game.order("mega", 0)
	_ok("손으로 4,000 m²를 닦기 전에는 못 산다", Game.mega_lv[0] == 0)
	Game.hand_cleaned = 5000.0
	for i in 4:
		Game.order("mega", i)
	_ok("초대형 장비 넷을 산다", Game.mega_lv == [1, 1, 1, 1])
	Game.robots = [0, 0, 0, 0, 0, 1, 0]
	for i in 200:   # 본대도 함께 나아가게 한다
		Game.crew_rate = 0.0
		Game._process(1.0)
	Game.robots = [0, 0, 0, 0, 0, 0, 0]
	for i in 4:
		var a0 := Game.area_done()
		var m0 := Game.money
		var xi: int = [Game.WCOLS / 2 + 40, 8600, 8700, 500][i]
		Game.order("fire", i + 100 * xi + (10 if i == 1 else 0))
		_ok("%s 발사" % Game.MEGA[i]["name"], world.mega.runs.size() == 1 and Game.mega_cd[i] > 50.0)
		Game.order("fire", i + 100 * xi)
		_ok("재장전 중에는 다시 못 쏜다", world.mega.runs.size() == 1)
		var t0 := Time.get_ticks_msec()
		while world.mega.runs.size() > 0:
			world.mega._process(0.1)
		var rg := Game.mega_cols(i, xi)
		var full: float = (rg.y - rg.x) * 5000.0 * (2.0 if i == 3 else 1.0)
		var d := Game.area_done() - a0
		_ok("%s: %s m² 가운데 %s m²를 새로 닦고 +%s 리얄 (계산 %d ms)" % [Game.MEGA[i]["name"], Game.fmt(full), Game.fmt(d), Game.fmt(Game.money - m0), Time.get_ticks_msec() - t0], d > full * 0.3 and d <= full + 1.0 and Game.money > m0)
		_ok("집계가 맞다(%s)" % Game.MEGA[i]["name"], _same_tally())
	_ok("해일이 구역 셋을 끝냈다: 보너스 %s" % str(Game.zones), Game.zones.has(0) and Game.zones.has(17) and Game.zb("mega") >= 0.05)
	_ok("구역 지도 셰이더 자료에도 칠해진다", world.smap_img.get_pixel(500, 20).r > 0.9)
	# 저장 왕복
	var before := [Game.tot_n, Game.zones.size(), Game.mega_lv.duplicate(), Game.cdone_n]
	Game.cats = [3, 5]
	Game.cat_home = 2
	Game.rail_pass = true
	Game.save_game()
	var sz := FileAccess.get_file_as_bytes(Game.SAVE_PATH).size()
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Game.SAVE_PATH))
	Game.reset_vars()
	Game.apply_state(raw)
	_ok("초대형 장비·구역·고양이가 저장된다 (%d KB)" % (sz / 1024), before == [Game.tot_n, Game.zones.size(), Game.mega_lv, Game.cdone_n] and Game.cats == [3, 5] and Game.cat_home == 2 and Game.rail_pass and _same_tally())
	# 저장 칸
	var i0: Dictionary = Game.slot_info(0)
	_ok("저장 칸 요약을 읽는다", typeof(i0) == TYPE_DICTIONARY)
	# 끝낼 때 훑던 구간을 마저 닦는다
	Game.mega_cd = [0.0, 0.0, 0.0, 0.0]
	Game.order("fire", 0 + 100 * 12000)
	var a1 := Game.area_done()
	world.mega.flush()
	_ok("끝낼 때 남은 구간을 마저 닦는다", world.mega.runs.is_empty() and absf(Game.area_done() - a1 - 200000.0) < 1000.0)
	Game.reset_vars()
	world.rebuild()

# ── 키 바꾸기, 패드 ──
func _pad(b: int, on: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	e.pressed = on
	e.pressure = 1.0 if on else 0.0
	Input.parse_input_event(e)
	await _frames(2)

func _axis(a: int, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = a
	e.axis_value = v
	Input.parse_input_event(e)
	await _frames(2)

func _keyb(k: int, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = on
	Input.parse_input_event(e)
	await _frames(2)

func _input_test() -> void:
	var p = world.player
	Game.tod = 12.0
	world.hud.help.visible = false
	stand(60.0, 103.0, 0.0, 0.0)
	await _frames(3)
	# 키 이름
	_ok("기본 키면 글이 그대로다", Keys.hint("E: 카트 타기 · Space로 상승") == "E: 카트 타기 · Space로 상승")
	Keys.rebind("interact", KEY_L)
	_ok("키를 바꾸면 안내도 바뀐다 (%s)" % Keys.hint("E: 카트 타기"), Keys.hint("E: 카트 타기") == "L: 카트 타기")
	_ok("조사도 맞는다 (%s)" % Keys.hint("E로 타고 E를 누른다"), Keys.hint("E로 타고 E를 누른다") == "L로 타고 L을 누른다")
	Keys.rebind("truck", KEY_L)
	_ok("겹치면 서로 바뀐다", Keys.bind["truck"] == KEY_L and Keys.bind["interact"] == KEY_T)
	await _keyb(KEY_T, true)
	_ok("바뀐 키가 먹는다", Input.is_action_pressed("interact") and not Input.is_action_pressed("truck"))
	await _keyb(KEY_T, false)
	Keys.reset_binds()
	_ok("기본값으로 돌아온다", Keys.bind["interact"] == KEY_E and Keys.hint("T: 부르기") == "T: 부르기")
	# 지도, 메뉴
	await _keyb(KEY_TAB, true)
	await _keyb(KEY_TAB, false)
	_ok("Tab으로 구역 지도가 열린다", world.hud.zmap.visible and p.shop_open)
	await _keyb(KEY_TAB, true)
	await _keyb(KEY_TAB, false)
	_ok("다시 누르면 닫힌다", not world.hud.zmap.visible and not p.shop_open)
	await _keyb(KEY_ESCAPE, true)
	await _keyb(KEY_ESCAPE, false)
	_ok("Esc로 메뉴가 열린다", world.hud.pause_p.visible)
	world.hud.open_settings()
	for i in 5:
		world.hud.settings.show_tab(i)
		await _frames(2)
	_ok("설정 다섯 쪽이 열린다", world.hud.settings.visible and world.hud.settings.body.get_child_count() > 1)
	await _keyb(KEY_ESCAPE, true)
	await _keyb(KEY_ESCAPE, false)
	_ok("설정에서 Esc는 메뉴로", world.hud.pause_p.visible and not world.hud.settings.visible)
	await _keyb(KEY_ESCAPE, true)
	await _keyb(KEY_ESCAPE, false)
	_ok("메뉴에서 Esc는 게임으로", not p.shop_open)
	# 패드
	await _axis(JOY_AXIS_RIGHT_X, 1.0)
	_ok("스틱을 밀면 패드로 바뀐다", Keys.pad and Keys.hint("E: 타기") == "Ⓧ: 타기")
	_ok("패드 글 (%s)" % Keys.hint("왼쪽 버튼을 누른 채, C로 부르고 Tab으로 본다"), Keys.hint("왼쪽 버튼을 누른 채, C로 부르고 Tab으로 본다") == "RT를 누른 채, 십자 오른쪽으로 부르고 보기로 본다")
	var y0: float = p.yaw
	await _hold([], 0.4)
	await _axis(JOY_AXIS_RIGHT_X, 0.0)
	_ok("오른쪽 스틱으로 시점이 돈다 (%.2f)" % (p.yaw - y0), p.yaw < y0 - 0.2)
	p.yaw = 0.0
	var x0: float = p.global_position.x
	await _axis(JOY_AXIS_LEFT_X, 1.0)
	await _hold([], 0.8)
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	_ok("왼쪽 스틱으로 걷는다 (%.1f m)" % (p.global_position.x - x0), p.global_position.x > x0 + 1.0)
	stand(60.0, 102.4, 0.0, 0.05)
	var c0: float = Game.carried
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _hold([], 0.6)
	_ok("RT로 화면 한가운데를 닦는다 (%.2f m²)" % (Game.carried - c0), p.held and Game.carried > c0)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _frames(2)
	_ok("놓으면 멈춘다", not p.held)
	await _pad(JOY_BUTTON_BACK, true)
	await _pad(JOY_BUTTON_BACK, false)
	_ok("보기 버튼으로 지도", world.hud.zmap.visible)
	world.hud.zmap.cur = world.hud.zmap.canvas.global_position + world.hud.zmap._band(-1).get_center()
	await _pad(JOY_BUTTON_A, true)
	await _pad(JOY_BUTTON_A, false)
	_ok("Ⓐ로 지도에서 구역을 고른다 (%d)" % world.hud.zmap.sel, world.hud.zmap.sel == 17 + 8)
	await _pad(JOY_BUTTON_B, true)
	await _pad(JOY_BUTTON_B, false)
	_ok("Ⓑ로 닫는다", not world.hud.zmap.visible and not p.shop_open)
	await _pad(JOY_BUTTON_START, true)
	await _pad(JOY_BUTTON_START, false)
	await _frames(3)
	var fo := get_viewport().gui_get_focus_owner()
	_ok("메뉴 버튼으로 일시정지, 첫 단추가 골라진다", world.hud.pause_p.visible and fo is Button and fo.text == "계속하기")
	await _pad(JOY_BUTTON_DPAD_DOWN, true)
	await _pad(JOY_BUTTON_DPAD_DOWN, false)
	fo = get_viewport().gui_get_focus_owner()
	_ok("십자로 다음 단추 (%s)" % (fo.text if fo else "없음"), fo is Button and fo.text == "설정")
	await _pad(JOY_BUTTON_A, true)
	await _pad(JOY_BUTTON_A, false)
	await _frames(3)
	_ok("Ⓐ로 들어간다", world.hud.settings.visible)
	await _pad(JOY_BUTTON_B, true)
	await _pad(JOY_BUTTON_B, false)
	await _pad(JOY_BUTTON_B, true)
	await _pad(JOY_BUTTON_B, false)
	_ok("Ⓑ 두 번이면 게임으로", not p.shop_open)
	Game.turret_n = 1
	Game.turrets = []
	stand(60.0, 105.0, 0.0, 0.0)
	await _frames(2)
	await _pad(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _pad(JOY_BUTTON_Y, true)
	await _pad(JOY_BUTTON_Y, false)
	await _pad(JOY_BUTTON_RIGHT_SHOULDER, false)
	_ok("RB+Ⓨ로 포탑을 세운다", Game.turrets.size() == 1 and p.mode == 0)
	Game.turrets = []
	Game.turret_n = 0
	await _keyb(KEY_X, true)
	await _keyb(KEY_X, false)
	_ok("키보드를 누르면 돌아온다", not Keys.pad)
	world.hud.close_all()
	p.wave = 0.0

# ── 장면: 시작 화면 → 새 게임 → 도입 영상, 열차, 발사 장면, 건너뛰기 ──
func _scenes_test() -> void:
	var p = world.player
	Game.opt["cut"] = true
	Game.cleaned = 50.0
	world.title.open()
	await _frames(5)
	_ok("시작 화면: 게임은 멈춰 있다", world.title.visible and world.cine.kind == "title" and p.frozen and Game.idle and not world.hud.visible)
	world.title._settings()
	await _frames(3)
	_ok("시작 화면에서 설정을 연다", world.hud.settings.visible and world.hud.settings.is_visible_in_tree())
	await _keyb(KEY_ESCAPE, true)
	await _keyb(KEY_ESCAPE, false)
	_ok("Esc로 돌아온다", world.title.left.visible and world.hud.settings.get_parent() == world.hud.root)
	world.title.fresh(0)
	_ok("새 게임: 처음 상태에서 도입 영상이 시작된다", world.cine.kind == "intro" and Game.cleaned == 0.0 and not world.title.visible)
	var ok_ := true
	var dist := 1.0e9
	while world.cine.on():
		world.cine.update(0.04)
		if world.cine.t < 16.9:
			ok_ = ok_ and world.cine.cam.global_position.y > 0.4 and (absf(world.cine.cam.global_position.z) > 100.2)
		dist = world.cine.cam.global_position.distance_to(p.view().origin)
		if Engine.get_process_frames() % 6 == 0:
			await _frames(1)
	_ok("카메라가 땅이나 벽 속으로 들어가지 않는다", ok_)
	_ok("마지막에 눈 위치로 들어간다 (%.2f m)" % dist, dist < 0.3)
	await _frames(3)
	_ok("1인칭으로 이어진다", not p.frozen and get_viewport().get_camera_3d() == p.cam and world.hud.visible and p.pitch > 0.4 and absf(Game.tod - 7.5) < 0.2)
	await _hold([], 3.2)
	_ok("올려다본 시선이 눈높이로 내려온다 (%.2f)" % p.pitch, p.pitch < 0.1)
	world.cine.intro(func(): world.after_intro())
	await _frames(20)
	world.cine.t = 2.0
	await _keyb(KEY_SPACE, true)
	await _keyb(KEY_SPACE, false)
	await _frames(3)
	_ok("Space로 건너뛴다", not world.cine.on() and not p.frozen)
	# 열차
	Game.money = 1.0e6
	stand(Game.st_x(Game.BASE_ST), 118.6, PI, 0.0)
	world.city.update(p.feet(), 0.02)
	await _frames(3)
	p.ride_side = 1
	Game.order("train", 100 * 1000 + Game.BASE_ST)
	_ok("열차 장면이 나온다", world.cine.kind == "ride")
	while world.cine.on():
		world.cine.update(0.05)
	await _frames(3)
	_ok("장면이 끝나면 도착해 있다", absf(p.global_position.x - Game.st_x(100)) < 3.0 and not p.frozen)
	# 발사 장면
	Game.mega_lv = [1, 0, 0, 0]
	world.mega.mine = true
	Game.order("fire", 0 + 100 * 9000)
	_ok("내가 쏘면 장면이 나온다", world.cine.kind == "watch")
	while world.cine.on():
		world.mega._process(0.05)
		world.cine.update(0.05)
	_ok("끝나면 돌아온다", not p.frozen and world.hud.visible)
	world.mega.flush()
	Game.opt["cut"] = false
	Game.reset_vars()
	world.rebuild()
