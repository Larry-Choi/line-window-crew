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
	for n in ["coop", "coop2", "menu", "d_dawn", "d_noon", "d_dusk", "d_night", "d_night2", "d_night3", "rig", "rig2", "rig3", "ground", "truck", "hubs", "glass", "shop", "cart", "roller", "cart_out", "gondola", "gondola_down", "room", "boots", "glide", "gold", "storm", "big", "robots", "crew1", "crew2", "crew3", "crew4", "guns", "wave", "north", "north2", "west", "west2", "northg", "northb", "shop2", "shop3", "helpv", "drone", "c_west", "c_street", "c_walk", "c_night", "c_pub", "c_hats", "c_stall", "c_train", "gate", "gate2", "c_stand", "hat", "hat2", "hat3", "hat4", "c_far", "s_pub", "s_hats", "s_train", "s_steam", "s_room", "g_cart", "g_cart2", "station_v", "map", "pubmates", "hangar", "s_hangar", "sky", "sky2", "ship_v", "ship_b", "ship_out", "jet", "stand_e", "roof", "c_noon", "c_eve"]:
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
	var p = world.player
	var e = world.events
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
	Game.apply_state({"front_col": 9, "col_prog": 12.0, "hand": [500, 501]})
	_ok("이전 판의 로봇 전선과 섹터가 이어진다", Game.front_0 == 0 and Game.front_n == 9 and Game.is_clean(8 * 50) and Game.is_clean(500) and not Game.is_clean(9 * 50))
	# 끝까지 닦고 새 교대+
	Game.reset_vars()
	Game.tool = 3
	Game.robots = [0, 0, 0, 0, 0, 0, 40]
	Game.hand[5] = true
	Game.hand[20000 * 50] = true
	var steps := 0
	while not Game.won and steps < 40000:
		Game.crew_rate = 0.0
		Game._process(1.0)
		steps += 1
	_ok("두 벽을 끝까지 닦으면 완료 (%d초, %d열)" % [steps, Game.front_n], Game.won and Game.front_n == Game.COLS and abs(Game.side_done(1) - 1.0) < 1e-6 and abs(Game.side_done(-1) - 1.0) < 1e-6)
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
	Game.cart_pos = Vector2(-21.0, 112.0)
	Game.cart_yaw = 0.0
	p.cart_v = 0.0
	Input.action_press("fwd")
	var t0 := Time.get_ticks_msec()
	while Game.cart_pos.y > -112.0 and Time.get_ticks_msec() - t0 < 25000:
		await _frames(1)
	_ok("카트로 서쪽 끝을 돌아 북벽 도로에 닿는다 (z=%.0f)" % Game.cart_pos.y, Game.cart_pos.y <= -112.0 and p.side == -1)
	# 통로: 남벽 도로에서 곧장 북벽 도로까지. 첫 통로와 먼 통로 둘 다
	for gx in [Game.gate_x(0), Game.gate_x(88)]:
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
	Game.cart_pos = Vector2(-12.0, 17.5)
	Game.cart_yaw = -PI * 0.5
	p.cart_v = 0.0
	t0 = Time.get_ticks_msec()
	while Game.cart_pos.x < 400.0 and Time.get_ticks_msec() - t0 < 20000:
		await _frames(1)
	_ok("서문으로 들어가 도시 차도를 달린다 (x=%.0f)" % Game.cart_pos.x, Game.cart_pos.x >= 400.0 and p.in_city())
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
	Game.do_flag(Vector3(-1, 0, 0))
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
	Game.do_turret(Vector3(-1.0, 0.0, 0.0))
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
	stand(Game.gate_x(0) + 60.0, 121.5, PI, 0.0)
	await _frames(45)
	var pr0: String = p.prompt
	p._interact()
	_ok("걸어서 휴게소에 E를 누르면 열린다 (%d줄, 안내: %s)" % [world.hud._items().size(), pr0], world.hud.shop_id == "stand" and world.hud._items().size() == 4 and pr0.contains("휴게소"))
	world.hud._press(1)
	_ok("휴게소에서 캔맥주를 마신다", Game.drunk == 1)
	Game.drunk = 0
	Game.keg_n = 3
	Game.keg_v = 330.0
	Game.cart_pos = Vector2(Game.gate_x(0) + 66.0, 113.0)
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
		stand(Game.gate_x(0) + d["dx"], d["z"] - signf(d["z"]) * 3.0 if absf(d["z"]) > 15.0 else d["z"] + signf(d["z"]) * 2.0, 0.0, 0.0)
		await _frames(3)
		p._interact()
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
	Game.cart_pos = Vector2(Game.gate_x(0) + st["dx"], -112.0)
	p.global_position = Vector3(Game.cart_pos.x, 0.0, Game.cart_pos.y)
	await _frames(45)
	p._interact()
	_ok("북벽 휴게소에 팔면 이익이 난다 (+%.0f)" % (Game.money - m0), Game.keg_n == 0 and Game.money - m0 > 12.0 * Game.BREW[0][1])
	var pr := Game.stand_price(0, 1)
	Game.keg_n = 12
	Game.keg_v = 1320.0
	Game.sell_kegs(0, 1)
	_ok("같은 휴게소에 몰아 팔면 시세가 내린다", Game.stand_price(0, 1) < pr)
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
	# 고속철
	p._set_mode(0)
	stand(Game.gate_x(0) - 52.0, -8.0, 0.0, 0.0)
	var md := Game.medals
	Game.money = 1.0e6
	Game.order("train", 20 * 1000)
	await _frames(40)
	_ok("고속철로 20 km역에 내린다 (x=%.0f)" % p.global_position.x, absf(p.global_position.x - Game.gate_x(20)) < 120.0 and p.in_city() and Game.medals == md + 1)
	Game.order("train", 1 * 1000 + 20)
	await _frames(5)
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
