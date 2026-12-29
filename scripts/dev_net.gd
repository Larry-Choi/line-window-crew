extends Node
## 개발용: 화면 없이 여러 프로세스를 띄워 함께하기를 점검한다.
## 방장: -- --autotest --net=host --n=4      참가자: -- --autotest --net=join --ip=127.0.0.1 --name=이름 --slot=1
var world: Node
var a := {}
var log_ := []

func _ready() -> void:
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--") and x.contains("="):
			a[x.get_slice("=", 0).trim_prefix("--")] = x.get_slice("=", 1)
	world.hud.help.visible = false
	Game.nick = a.get("name", "방장")
	Game.tod = 12.0
	Game.opt["cut"] = false
	if a["net"] == "host":
		_host()
	elif a["net"] == "busyhost":
		_busy_host()
	elif a["net"] == "idle":     # 화면으로 조작해 보는 쪽의 상대
		_idle()
	elif a["net"] == "late":
		_late()
	elif a["net"].begins_with("steam"):
		_steam(a["net"].trim_prefix("steam"))
	else:
		_join()

func ok(n: String, c: bool) -> void:
	print("NET %s %s %s" % [Game.nick, "통과" if c else "실패", n])

func secs(t: float) -> void:
	await get_tree().create_timer(t).timeout

func until(f: Callable, t := 20.0) -> bool:
	var e := Time.get_ticks_msec() + int(t * 1000.0)
	while Time.get_ticks_msec() < e:
		if f.call():
			return true
		await get_tree().process_frame
	return false

func sum() -> String:   # 유리 상태 요약. 모두 같아야 한다
	var hk := Game.hand.keys()
	hk.sort()
	var pk := Game.partial.keys()
	pk.sort()
	var h := hash(hk)
	var n := 0
	for k in pk:
		h = hash([h, k, Game.partial[k]])
		n += Game.partial_n[k]
	return "%d/%d/%d/%d/%d" % [hk.size(), pk.size(), n, h, Game.tot_n]

func _heard() -> bool:   # 자리에서 나는 소리 가운데 뿡이 있는가
	return world.sfx._pool3.any(func(q): return q.playing and q.stream == world.sfx._st["honk1"])

func stand(x: float, z: float) -> void:
	world.player.place(Vector3(x, 0.1, z))

func scrub(x0: float, y0: float, x1: float, y1: float, r: float) -> void:   # 여러 프레임에 걸쳐 닦는다
	var y := y0
	while y <= y1:
		world.clean_swath(x0, y, x1, y, r)
		world.player.wiping = true
		await get_tree().process_frame
		y += r

func _host() -> void:
	await secs(0.5)
	# 진행 중이던 작업장에 친구가 들어오는 상황
	Game.money = 500.0
	Game.tool = 3
	Game.hand_cleaned = 300.0
	Game.mark_hubs_seen()
	world.events.offer_next = 1.0e9    # 의뢰는 아래에서 직접 띄운다
	stand(20.0, 103.0)
	await scrub(16.0, 0.5, 24.0, 3.0, 0.6)
	Game.carried = 0.0
	Game.carried_v = 0.0
	var m0: float = Game.money
	ok("방 만들기", Net.host_game())
	print("NET-OPEN")
	var n := int(a.get("n", "2"))
	ok("%d명 모임" % n, await until(func(): return Net.peers.size() == n, 60.0))
	ok("작업복 색이 서로 다르다", Net.peers.values().map(func(q): return q["suit"]).reduce(func(s, q): return s | (1 << q), 0) == (1 << n) - 1)
	ok("아바타 %d개" % (n - 1), await until(func(): return Net.others().size() == n - 1))
	# 다 같이 닦기: 자리가 일부러 겹친다
	var hc0: float = Game.hand_cleaned
	await scrub(26.0, 0.5, 40.0, 9.5, 0.6)
	var mine: float = Game.carried
	Game.carried = 0.0
	Game.carried_v = 0.0
	await secs(6.0)
	print("NET-SUM ", sum())
	print("NET-OWN 방장 %.1f 전체 %.1f" % [mine, Game.hand_cleaned - hc0])
	ok("참가자가 닦은 면적이 합산된다 (%.0f m²)" % Game.hand_cleaned, Game.hand_cleaned > 420.0)
	ok("참가자의 정산이 공동 잔고로 들어온다", await until(func(): return Game.money > m0 + 5.0 or Game.has_gondola, 30.0))
	ok("참가자가 산 곤돌라가 모두에게 생긴다", await until(func(): return Game.has_gondola, 30.0))
	ok("참가자의 T로 트럭이 온다", await until(func(): return abs(Game.truck_x - 90.0) < 0.1, 30.0))
	ok("참가자의 러시가 전파된다", await until(func(): return Game.rush > 0.0, 30.0))
	# 의뢰: 방장 화면에 뜨고 참가자가 수락, 여럿이 채운다
	Game.cart_lv = 1
	world.events.offer = {"kind": "area", "title": "40 m² 닦기", "need": 40.0, "time": 60.0, "k": 1.0}
	world.events.offer_t = 45.0
	Net.event("offer", [world.events.offer, 45.0])
	ok("참가자가 의뢰를 수락한다", await until(func(): return not world.events.job.is_empty(), 30.0))
	var fin: bool = await until(func(): return Game.medals == 1, 25.0)
	ok("여럿이 닦아 의뢰를 끝낸다", fin)
	ok("참가자가 찾은 분실물", await until(func(): return Game.found.has(0), 30.0))
	# 북벽·포탑·물결포·작업조
	Game.has_wave = true
	Game.turret_n = 1
	ok("참가자가 세운 포탑", await until(func(): return Game.turrets.size() == 1, 40.0))
	ok("참가자가 북벽을 닦았다", await until(func(): return Game.side_done(-1) > 0.0, 40.0))
	Game.ship_lv = 2
	Game.jet_lv = 1
	ok("참가자의 비행선이 북벽을 닦는다", await until(func(): return Net.others().any(func(q): return q.mode == 5 and q.ship.z < -100.0 and q.rolling), 40.0))
	ok("참가자가 꽂은 깃발", await until(func(): return not Game.flag.is_empty(), 40.0))
	Game.robots = [3, 2, 1, 1, 0, 1, 0]
	await secs(8.0)
	ok("작업조가 일한다 (%d대, %.0f m²/초)" % [world.crew.units.size(), Game.crew_rate], world.crew.units.size() == 10 and Game.crew_rate > 30.0)
	Game.robots = [0, 0, 0, 0, 0, 0, 0]
	Game.turrets = []
	# 로봇 전선이 지나가면 참가자 화면의 열도 같이 넘어간다
	Game.robots[3] = 40
	await until(func(): return Game.front_n >= 6, 40.0)
	Game.robots[3] = 0
	# 초대형 장비: 참가자가 쏘면 모두의 유리에서 같은 구간이 닦인다(본대가 지나간 자리와 일부러 겹친다)
	Game.hand_cleaned = 5000.0
	Game.mega_lv = [1, 1, 0, 0]
	var a0: float = Game.area_done()
	ok("참가자가 쏜 초대형 장비가 닦는다", await until(func(): return world.mega.runs.size() == 1, 40.0))
	await until(func(): return world.mega.runs.is_empty(), 40.0)
	ok("닦인 만큼 면적이 는다 (%.0f m²)" % (Game.area_done() - a0), Game.area_done() - a0 > 30000.0)
	ok("참가자가 만난 고양이가 도감에 오른다", await until(func(): return Game.cats.has(3), 20.0))
	Game.money = 1.0e6
	ok("참가자가 낭비한다: 라디오, 바람 인형, 불꽃", await until(func(): return Game.radio_lv == 1 and Game.dancers == 1 and world.plaza.fw.busy(), 20.0))
	ok("경적은 산 사람에게만 달린다", await until(func(): return Game.horns & 2 != 0, 20.0) and Game.horn == 0)
	ok("동료의 경적이 들린다", await until(_heard, 20.0))
	await secs(4.0)
	print("NET-SUM2 %s col%d" % [sum(), Game.front_n])
	await until(func(): return Net.peers.size() == 1, 40.0)
	ok("모두 나가면 명단이 빈다", Net.peers.size() == 1 and Net.avatars.is_empty())
	Net.leave("")
	get_tree().quit()

func _join() -> void:
	var slot := int(a.get("slot", "1"))
	Game.money = 77.0           # 내 원래 작업장
	Game.tool = 2
	Game.save_game()
	await secs(0.3 * slot)
	Net.join_game(a.get("ip", "127.0.0.1"))
	ok("접속", await until(func(): return Net.client, 30.0))
	ok("방장의 잔고와 유리를 받는다", Game.money >= 400.0 and Game.partial.size() > 0 and Game.tool == 3)
	ok("다른 사람이 보인다", await until(func(): return Net.others().size() >= 1))
	await secs(1.0)
	stand(36.0 + slot * 6.0, 103.0)
	await scrub(34.0 + slot * 6.0, 0.5, 48.0 + slot * 6.0, 9.5, 0.6)
	var before_adj: float = Game.carried
	await secs(7.0)
	print("NET-SUM ", sum())
	print("NET-OWN %s 보정 전 %.1f 후 %.1f 품삯 몫 %.1f" % [Game.nick, before_adj, Game.carried, Net.wage])
	if slot == 1:
		# 트럭 옆에서 비우기
		var before: float = Game.money
		world.player.place(Vector3(world.truck.position.x, 0.1, 107.6))
		await secs(0.4)
		world.player._interact()
		await until(func(): return not world.player.unloading and Game.carried == 0.0, 10.0)
		ok("정산 뒤 공동 잔고가 오른다", await until(func(): return Game.money > before + 5.0))
		world.hud.open_shop("garage", "정비소")
		world.hud._press(0)
		ok("곤돌라 구매", await until(func(): return Game.has_gondola))
		world.hud.close_all()
		Net.call_truck(90.0, 1)
		await until(func(): return abs(Game.truck_x - 90.0) < 0.1)
		world.events.gold.position = Vector3(60.0, 1.5, 100.1)
		world.events.gold.visible = true
		world.events.on_wipe(60.0, 1.5, 0.5, 0.1, true)
	else:
		ok("동료의 구매가 내게도 적용된다", await until(func(): return Game.has_gondola, 40.0))
		ok("러시를 같이 받는다", await until(func(): return Game.rush > 0.0, 40.0))
	ok("의뢰가 보인다", await until(func(): return not world.events.offer.is_empty() or not world.events.job.is_empty(), 40.0))
	if slot == 1:
		world.events.accept()
	ok("의뢰가 시작된다", await until(func(): return not world.events.job.is_empty()))
	Game.carried = 0.0
	Game.carried_v = 0.0
	stand(60.0 + slot * 9.0, 103.0)
	await scrub(56.0 + slot * 9.0, 0.5, 64.0 + slot * 9.0, 8.0, 0.6)
	ok("의뢰 완료 알림(훈장)", await until(func(): return Game.medals == 1, 40.0))
	if slot == 1:
		world.player.place(Vector3(96.0, 0.1, 143.0))
	ok("분실물이 모두에게서 사라진다", await until(func(): return Game.found.has(0) and not world.events.finds.has(0), 30.0))
	if slot == 1:
		await until(func(): return Game.turret_n == 1)
		Game.place_turret(Vector3(130.0, 0.0, 105.0))
		world.player.place(Vector3(300.0, 0.1, -103.0))
		for i in 8:
			world.clean_swath(296.0, 0.5 + i, 312.0, 0.5 + i, 0.7, -1)
			world.player.wiping = true
			await get_tree().process_frame
		await until(func(): return Game.ship_lv == 2)
		var p = world.player
		p._board()
		Game.ship_pos = Vector3(700.0, 80.0, -114.0)
		Game.ship_yaw = -PI * 0.5
		p.held = true
		world.hud.help.visible = false
		var mz: float = Game.carried
		Input.action_press("fwd")
		await secs(3.0)
		Input.action_release("fwd")
		p.held = false
		ok("비행선 붐으로 닦은 값이 내 통에 남는다 (%.0f m²)" % (Game.carried - mz), Game.carried - mz > 40.0)
		await secs(0.6)
		p._leave_ship()
		ok("뛰어내리면 제트팩", p.jet)
		await secs(0.3)
		p.place(Vector3(300.0, 0.1, -103.0))
		await until(func(): return Game.has_wave)
		world.crew.launch(320.0, 0.0, -1, 1.0, true)
		Game.set_flag(Vector3(400.0, 20.0, 1.0))
	else:
		ok("동료의 비행선이 보인다", await until(func(): return Net.avatars.values().any(func(a): return a.rig.s.mode == 5 and a.ship["boom"].visible and a.ship["node"].position.z < -100.0), 40.0))
		ok("동료의 물결포가 보인다", await until(func(): return world.crew.waves.size() > 0, 40.0))
	ok("포탑이 보인다", await until(func(): return world.crew.guns.size() == 1, 40.0))
	ok("로봇이 보인다", await until(func(): return world.crew.units.size() == 10 and world.crew.units[0]["p"].distance_to(Vector3(400, 20, 0)) < 90.0, 40.0))
	ok("전선 동기화", await until(func(): return Game.front_n >= 6, 60.0))
	await secs(2.0 + 0.0)
	await until(func(): return Game.robots[3] == 0, 40.0)
	await until(func(): return Game.mega_lv[0] == 1, 40.0)
	if slot == 1:
		await secs(1.0)
		Game.order("fire", 0 + 100 * 8632)
		Game.order("cat", 3)
	ok("초대형 장비가 내 화면에서도 훑는다", await until(func(): return world.mega.runs.size() == 1, 40.0))
	await until(func(): return world.mega.runs.is_empty(), 40.0)
	ok("고양이 도감이 같다", await until(func(): return Game.cats.has(3), 20.0))
	if slot == 1:
		await until(func(): return Game.money > 9.0e5, 20.0)
		Game.order("radio")
		Game.order("dancer")
		Game.order("fw", 0)
		Game.order("horn", 1)
	ok("산 라디오와 인형이 모두에게 생긴다", await until(func(): return Game.radio_lv == 1 and Game.ch_n == 1 and Game.dancers == 1 and Game.wasted > 2000.0, 20.0))
	ok("불꽃놀이를 같이 본다", await until(func(): return world.plaza.fw.busy(), 20.0))
	if slot == 1:
		ok("내가 산 경적이 달린다", await until(func(): return Game.horn == 1, 20.0))
		await secs(1.0)
		world.plaza.honk()
	else:
		ok("동료의 경적이 들린다", await until(_heard, 20.0) and Game.horn == 0)
	await secs(2.0)
	print("NET-SUM2 %s col%d" % [sum(), Game.front_n])
	await secs(1.0)
	var w0: float = Net.wage
	Net.leave("방에서 나왔습니다")
	ok("나가면 내 작업장이 돌아온다", Game.tool == 2 and abs(Game.money - 77.0 - floor(w0 * 1.5)) < 2.0 and not Game.has_gondola and Net.avatars.is_empty())
	await secs(0.5)
	get_tree().quit()

# 쉬지 않고 닦는 방에 중간에 들어오기, 다섯 번째 사람 거절, 방장이 닫기
func _busy_host() -> void:
	Game.tool = 5
	Game.mx["c"] = 1.0e9        # 통 없이 계속 닦는다
	Game.cable = 4
	Net.host_game()
	print("NET-OPEN")
	Game.robots = [4, 3, 2, 1, 1, 1, 1]   # 로봇도 쉬지 않고 닦는다
	Game.turret_n = 2
	Game.press = 3
	Game.turrets = [{"x": 160.0, "z": 105.0}, {"x": 170.0, "z": -105.0}]
	var lap := 0
	while lap < 14 or (Net.peers.size() < 4 and lap < 60):   # 넷이 모일 때까지 쉬지 않고 닦는다
		await scrub(4.0 + lap * 9.0, 0.5, 14.0 + lap * 9.0, 60.0, 0.9)
		lap += 1
	ok("닦는 중에 들어온 사람이 있다", Net.peers.size() == 4)
	Game.robots = [0, 0, 0, 0, 0, 0, 0]
	Game.turrets = []
	await secs(5.0)
	print("NET-SUM ", sum())
	await secs(2.0)
	Net.leave("")
	await secs(1.0)
	get_tree().quit()

func _late() -> void:
	Game.money = 12.0
	Game.save_game()
	await secs(1.0 + 0.9 * int(a["slot"]))
	Net.join_game("127.0.0.1")
	await until(func(): return Net.client or not Net.joining, 30.0)
	if not Net.client:
		ok("정원이 차면 거절당한다: " + Net.status, Net.status.contains("가득") and abs(Game.money - 12.0) < 0.1)
		get_tree().quit()
		return
	for lap in 4:
		await scrub(3.0 + int(a["slot"]) * 20.0 + lap * 6.0, 20.0, 18.0 + int(a["slot"]) * 20.0 + lap * 6.0, 70.0, 1.1)
	await until(func(): return not Net.client or world.player.mode == 99, 0.1)
	var last := ""
	await secs(3.0)
	while Net.client:
		last = sum()
		await secs(0.5)
	print("NET-SUM ", last)
	ok("방장이 닫으면 내 작업장으로 돌아오고 품삯을 받는다 (%.0f)" % Game.money, Game.money > 30.0 and Net.avatars.is_empty() and Game.partial.is_empty())
	get_tree().quit()

func _steam(role: String) -> void:
	Game.nick = ""
	Game.money = 77.0
	Game.save_game()
	await secs(0.5)
	var s = Net.steam
	ok("스팀 켜짐, 이름은 스팀 이름", s.ok and Game.nick == s.my_name)
	s.watch = true
	if role == "host":
		Game.money = 500.0
		stand(20.0, 103.0)
		await scrub(16.0, 0.5, 24.0, 3.0, 0.6)
		s.host()
		ok("스팀 방이 열린다", await until(func(): return Net.active and not Net.client and Net.via_steam and s.lobby != 0))
		print("NET-OPEN")
		ok("친구가 목록에서 보고 들어온다", await until(func(): return Net.peers.size() == 2, 40.0))
		s.refresh_friends()
		ok("접속 중인 친구만 목록에 있다 (%d명)" % s.friends.size(), s.friends.size() == 3)
		s.invite(1002)
		ok("초대한 친구가 들어온다", await until(func(): return Net.peers.size() == 3, 40.0))
		await secs(1.0)
		print("NET-SUM ", sum())
		ok("둘이 나간다", await until(func(): return Net.peers.size() == 1, 40.0))
		Net.leave("")
		ok("방을 닫으면 로비도 사라진다", s.lobby == 0 and s.api.getLobbyOwner(10007) == 0)
	else:
		if role == "join":
			ok("친구의 방이 목록에 뜬다", await until(func(): return s.friends.any(func(f): return f["lobby"] > 0), 30.0))
			s.join(s.friends.filter(func(f): return f["lobby"] > 0)[0]["lobby"])
		else:
			ok("초대가 도착한다", await until(func(): return s.invites.size() == 1, 60.0))
			s.join(s.invites[0]["lobby"])
			ok("받은 초대는 목록에서 빠진다", s.invites.is_empty())
		ok("스팀으로 접속", await until(func(): return Net.client, 30.0))
		await until(func(): return Net.peers.size() == 3, 40.0)
		await secs(1.0)
		print("NET-SUM ", sum())
		await secs(2.0)
		Net.leave("나왔습니다")
		ok("나가면 로비에서도 빠진다", s.lobby == 0 and not Net.active and Game.money == 77.0)
		s.join(424242)
		ok("없는 방은 이유를 알려 준다", await until(func(): return not Net.joining and Net.status.contains("닫혔"), 20.0))
	await secs(0.5)
	get_tree().quit()

func _idle() -> void:
	Game.tool = 2
	if a.has("ip"):
		Net.join_game(a["ip"])
		await until(func(): return Net.client)
	else:
		Net.host_game()
	print("NET-OPEN")
	stand(12.0, 103.0)
	for i in 400:
		await scrub(10.0 + i % 5, 0.5, 14.0 + i % 5, 3.0, 0.9)
		Game.carried = 0.0
		Game.carried_v = 0.0
		world.player.wiping = false
		print("NET-IDLE peers=%d %s names=%s" % [Net.peers.size(), sum(), ",".join(Net.peers.values().map(func(q): return q["name"]))])
		await secs(1.0)
	get_tree().quit()
