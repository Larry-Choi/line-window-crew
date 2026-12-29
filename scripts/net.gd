extends Node
## 함께하기(최대 4명). 자동 로드 Net.
## 방장이 돈·업그레이드·로봇·의뢰를 계산하고, 참가자는 닦은 획과 행동을 보낸다.
## 닦은 획은 모두에게 그대로 재생되므로 유리의 먼지 상태가 누구 화면에서나 같다.
## 연결은 두 가지: 스팀(친구 초대, 포트 설정 필요 없음. steam_link.gd)과 직접 연결(ENet, 같은 공유기나 주소 입력).
## 규칙은 MultiplayerAPI 위에만 얹혀 있어 어느 쪽이든 똑같이 돈다.

signal changed                 # 명단이나 연결 상태가 바뀌었다
const PORT := 24565
const LAN_PORT := 24566
const MAX := 4
const VER := 8                 # 규칙이 바뀌면 올린다. 다르면 같은 방에 못 들어간다
const CHUNK := 180000          # 큰 상태는 이만큼씩 나눠 보낸다(스팀 한 묶음 한도가 512 KB)
const Avatar := preload("res://scripts/avatar.gd")
const SteamLink := preload("res://scripts/steam_link.gd")

var world: Node
var active := false            # 방에 연결돼 있다
var client := false            # 남의 방에 들어가 있다
var joining := false
var via_steam := false        # 지금 방이 스팀 방인가
var steam: Node
var wage := 0.0                # 남의 방에서 내가 닦은 몫(배율 전 면적). 나갈 때 내 작업장 단가로 받는다
var _claim := 0.0              # 마지막으로 보낸 뒤 내 화면에서 닦였다고 본 면적
var _parts := {}
var peers := {}                # id → {name, suit}
var avatars := {}              # id → Avatar(나는 빼고)
var status := ""
var public_ip := ""
var rooms := {}                # 같은 네트워크에서 찾은 방: ip → {name, n, t}
var _suit := 0
var _strokes := PackedInt32Array()
var _sell := 0.0
var _t_state := 0.0
var _t_crew := 0.0
var _t_vals := 0.0
var _t_up := 0.0
var _t_lan := 0.0
var _t_join := 0.0
var _up_hash := 0
var _udp_out: PacketPeerUDP
var _udp_in: PacketPeerUDP
var _thread: Thread
var _mapped := false

func _ready() -> void:
	process_priority = 10
	steam = SteamLink.new()
	steam.net = self
	add_child(steam)
	multiplayer.peer_disconnected.connect(_peer_left)
	multiplayer.connected_to_server.connect(func(): rpc_id(1, "hello", VER, my_name(), Game.suit))
	multiplayer.connection_failed.connect(func(): _fail("연결하지 못했습니다. " + ("친구의 방이 아직 열려 있는지 확인하세요" if via_steam else "주소와 방화벽(UDP %d)을 확인하세요" % PORT)))
	multiplayer.server_disconnected.connect(func(): leave("방이 닫혔습니다. 내 작업장으로 돌아왔습니다"))

func my_name() -> String:
	return Game.nick if Game.nick.strip_edges() != "" else "작업자"

func my_id() -> int:
	return multiplayer.get_unique_id() if active else 1

func my_suit() -> int:
	return peers[my_id()]["suit"] if active and peers.has(my_id()) else Game.suit

func _clean_name(n: String) -> String:
	var s := n.strip_edges().replace("\n", " ").left(12)
	return s if s != "" else "작업자"

# ── 방 만들기·참가·나가기 ──
func host_game() -> bool:
	if active or joining:
		return false
	var p := ENetMultiplayerPeer.new()
	if p.create_server(PORT, MAX + 3) != OK:   # 정원 초과인 사람에게도 이유를 알려 줘야 하므로 여유를 둔다
		_say_me("방을 만들지 못했습니다. UDP %d 포트를 다른 프로그램이 쓰고 있습니다" % PORT)
		return false
	_open_room(p, false)
	return true

# 만들어진 연결 위에 방을 연다(스팀·직접 연결 공통)
func _open_room(p: MultiplayerPeer, by_steam: bool) -> void:
	multiplayer.multiplayer_peer = p
	via_steam = by_steam
	active = true
	client = false
	joining = false
	peers = {1: {"name": _clean_name(my_name()), "suit": Game.suit}}
	status = "방을 열었습니다"
	public_ip = ""
	if by_steam:
		changed.emit()
		return
	_udp_out = PacketPeerUDP.new()
	_udp_out.set_broadcast_enabled(true)
	_udp_out.set_dest_address("255.255.255.255", LAN_PORT)
	if DisplayServer.get_name() != "headless":
		_thread = Thread.new()
		_thread.start(_upnp)
	changed.emit()

func _upnp() -> void:   # 공유기가 허락하면 인터넷에서 들어올 문을 자동으로 연다
	var u := UPNP.new()
	var ip := ""
	if u.discover(2000, 2, "InternetGatewayDevice") == UPNP.UPNP_RESULT_SUCCESS and u.get_gateway() and u.get_gateway().is_valid_gateway():
		if u.add_port_mapping(PORT, PORT, "LineWindowCrew", "UDP") == UPNP.UPNP_RESULT_SUCCESS:
			ip = u.query_external_address()
	_upnp_done.call_deferred(ip)

func _upnp_done(ip: String) -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null
	_mapped = ip != ""
	public_ip = ip if active and not client else ""
	changed.emit()

func join_game(ip: String) -> void:
	if active or joining:
		return
	ip = ip.strip_edges()
	if ip == "":
		_say_me("방 주소를 입력하세요")
		return
	world.mega.flush()
	Game.save_game()
	var p := ENetMultiplayerPeer.new()
	if p.create_client(ip, PORT) != OK:
		_say_me("주소가 올바르지 않습니다: " + ip.left(40))
		return
	via_steam = false
	_dial(p, "%s에 연결하는 중" % ip.left(40), 10.0)
	Game.last_ip = ip
	Game.save_settings()

func _dial(p: MultiplayerPeer, what: String, sec: float) -> void:
	multiplayer.multiplayer_peer = p
	joining = true
	_t_join = sec
	status = what
	changed.emit()

func _fail(why: String) -> void:
	joining = false
	status = why
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	steam.drop_lobby()
	_say_me(why)
	changed.emit()

func leave(why := "") -> void:
	if not active and not joining:
		return
	var was := client
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	steam.drop_lobby()
	active = false
	client = false
	joining = false
	peers.clear()
	_strokes.clear()
	_sell = 0.0
	_claim = 0.0
	_parts.clear()
	for id in avatars.keys():
		_drop_avatar(id)
	if _udp_out:
		_udp_out.close()
		_udp_out = null
	if _mapped:
		_mapped = false
		var u := UPNP.new()
		if u.discover(800, 2, "InternetGatewayDevice") == UPNP.UPNP_RESULT_SUCCESS:
			u.delete_port_mapping(PORT, "UDP")
	status = why
	if was and world:   # 내 작업장으로 돌아간다
		Game.reset_vars()
		Game.load_game()
		world.rebuild()
		world.player.place(world.start_pos())
		Game.tell_away()
		if wage > 0.5:   # 도와준 만큼 내 작업장 단가로 품삯을 받는다
			var w: float = floor(wage * Game.pay())
			Game.gain(w)
			Game.save_game()
			Game.toast.emit("품삯: 친구 방에서 닦은 %s m²만큼 %s 리얄을 받았습니다" % [Game.fmt(floor(wage)), Game.fmt(w)], true)
	wage = 0.0
	if world:
		world.player.rig.paint(Game.suit)
	if why != "":
		_say_me(why)
	changed.emit()

func _peer_left(id: int) -> void:
	if client or not peers.has(id):
		return
	var n: String = peers[id]["name"]
	peers.erase(id)
	_drop_avatar(id)
	say("%s 님이 나갔습니다" % n, false, "leave")
	for q in _others():
		rpc_id(q, "s_roster", peers)
	changed.emit()

func _others(except := 0) -> Array:   # 방장이 보낼 참가자들
	var out: Array = []
	for id in peers:
		if id != 1 and id != except:
			out.append(id)
	return out

func _say_me(t: String) -> void:
	Game.toast.emit(t, false)

# 모두에게 알림. 방장 쪽에서만 부른다
func say(t: String, gold := false, snd := "") -> void:
	Game.toast.emit(t, gold)
	if snd != "":
		Game.sound.emit(snd)
	if active and not client:
		for id in _others():
			rpc_id(id, "s_toast", t, gold, snd)

# ── 들어오기 ──
@rpc("any_peer", "reliable")
func hello(ver: int, name_: String, suit: int) -> void:
	if client or not active:
		return
	var id := multiplayer.get_remote_sender_id()
	if peers.has(id):
		return
	var why := ""
	if ver != VER:
		why = "게임 버전이 다릅니다. 같은 파일로 맞춰 주세요"
	elif peers.size() >= MAX:
		why = "방이 가득 찼습니다"
	if why != "":
		rpc_id(id, "s_reject", why)
		get_tree().create_timer(0.8).timeout.connect(func(): if active and multiplayer.get_peers().has(id): multiplayer.multiplayer_peer.disconnect_peer(id))
		return
	var used: Array = []
	for q in peers:
		used.append(peers[q]["suit"])
	suit = clampi(suit, 0, MAX - 1)
	while used.has(suit):
		suit = (suit + 1) % MAX
	peers[id] = {"name": _clean_name(name_), "suit": suit}
	var raw := JSON.stringify(Game.state_dict(), "", true, true).to_utf8_buffer()
	var at: Vector3 = world.player.feet()
	var extra := {"at": Vector3(maxf(Game.X0 + 3.0, at.x), 0.1, world.player.side * clampf(absf(at.z), 103.0, 125.0)) if world.player.mode != 3 else Vector3(Game.truck_x, 0.1, 104.0 * Game.truck_side), "slot": peers.size() - 1, "ev": world.events.net_state(), "truck": world.truck.position.x, "mega": world.mega.net_state()}
	_send_big(id, "welcome", raw, [peers, extra])
	for q in _others(id):
		rpc_id(q, "s_roster", peers)
	_sync_avatars()
	say("%s 님이 들어왔습니다" % peers[id]["name"], true, "join")
	changed.emit()

@rpc("authority", "reliable")
func s_reject(why: String) -> void:
	_fail(why)

# 큰 상태 보내기: 압축해서 조각으로
func _send_big(id: int, what: String, raw: PackedByteArray, meta: Array) -> void:
	var z := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var n := maxi(1, int(ceil(float(z.size()) / CHUNK)))
	for i in n:
		rpc_id(id, "s_big", what, i, n, z.slice(i * CHUNK, mini(z.size(), (i + 1) * CHUNK)), raw.size(), meta if i == n - 1 else [])

@rpc("authority", "reliable")
func s_big(what: String, i: int, n: int, part: PackedByteArray, size: int, meta: Array) -> void:
	if i == 0:
		_parts[what] = PackedByteArray()
	if not _parts.has(what) or n > 400:
		return
	_parts[what].append_array(part)
	if i < n - 1:
		return
	var z: PackedByteArray = _parts[what]
	_parts.erase(what)
	var d = JSON.parse_string(z.decompress(clampi(size, 1, 1 << 27), FileAccess.COMPRESSION_ZSTD).get_string_from_utf8())
	if what == "welcome" and meta.size() == 2:
		_welcome(d, meta[0], meta[1])
	elif what == "resync":
		_resynced(d)

func _welcome(d, roster: Dictionary, extra: Dictionary) -> void:
	if typeof(d) != TYPE_DICTIONARY:
		_fail("방 상태를 읽지 못했습니다")
		return
	joining = false
	active = true
	client = true
	peers = roster
	Game.reset_vars()
	Game.apply_state(d)
	Game.carried = 0.0
	Game.carried_v = 0.0
	Game.keg_n = 0
	Game.keg_v = 0.0
	wage = 0.0
	Game.mark_hubs_seen()
	var at: Vector3 = extra["at"]
	var slot: int = extra["slot"]
	Game.gondola_x = maxf(Game.X0 + 6.0, at.x + slot * 6.0)
	Game.gondola_y = 0.0
	Game.gondola_side = 1 if at.z >= 0.0 else -1
	Game.cart_pos = Vector2(maxf(Game.X0 + 4.0, at.x + slot * 5.0), 116.0 * Game.gondola_side)
	Game.ship_pos = Game.SHIP_HOME + Vector3(0, 0, 16.0 * slot)
	Game.ship_yaw = PI * 0.5
	world.rebuild()
	world.truck.position.x = extra["truck"]
	world.events.net_apply(extra["ev"])
	world.mega.net_apply(extra.get("mega", []))
	world.cine.slot = slot
	world.player.place(at + Vector3(1.6 * slot, 0.0, 0.0))
	world.player.rig.paint(my_suit())
	_sync_avatars()
	status = "%s의 방" % peers[1]["name"]
	_say_me("%s 님의 방에 들어왔습니다. 돈과 업그레이드는 함께 씁니다" % peers[1]["name"])
	Game.sound.emit("join")
	changed.emit()

@rpc("authority", "reliable")
func s_roster(r: Dictionary) -> void:
	peers = r
	_sync_avatars()
	changed.emit()

func _sync_avatars() -> void:
	for id in avatars.keys():
		if not peers.has(id):
			_drop_avatar(id)
	for id in peers:
		if id != my_id() and not avatars.has(id):
			var a: Node3D = Avatar.new()
			a.world = world
			a.title = peers[id]["name"]
			a.suit = peers[id]["suit"]
			world.add_child(a)
			avatars[id] = a

func _drop_avatar(id: int) -> void:
	if avatars.has(id):
		if is_instance_valid(avatars[id]):
			avatars[id].queue_free()
		avatars.erase(id)

# ── 매 프레임 ──
func _process(dt: float) -> void:
	_lan(dt)
	if joining:
		_t_join -= dt
		if _t_join <= 0.0:
			_fail("응답이 없습니다. 방장이 방을 열어 두었는지 확인하세요")
		return
	if not active or world == null:
		return
	_t_state += dt
	if _t_state >= 0.05:
		_t_state = 0.0
		if _strokes.size() > 0:
			if client:
				rpc_id(1, "c_strokes", _strokes, _claim)
				_claim = 0.0
			else:
				for id in _others():
					rpc_id(id, "s_strokes", _strokes)
			_strokes = PackedInt32Array()
		if client:
			if _sell > 0.0:
				rpc_id(1, "c_sell", _sell)
				_sell = 0.0
			rpc_id(1, "c_state", pack(world.player.rig.s))
		elif peers.size() > 1:
			var ids := PackedInt32Array([1])
			var all := pack(world.player.rig.s)
			for id in avatars:
				if avatars[id].fresh:
					ids.append(id)
					all.append_array(avatars[id].raw)
			for id in _others():
				rpc_id(id, "s_states", ids, all)
	if client:
		return
	_t_crew += dt
	if _t_crew >= 0.1 and peers.size() > 1:
		_t_crew = 0.0
		var cu: PackedFloat32Array = world.crew.net_units()
		var cg: PackedFloat32Array = world.crew.net_guns()
		for id in _others():
			rpc_id(id, "s_crew", cu, cg)
	_t_vals += dt
	if _t_vals >= 0.125 and peers.size() > 1:
		_t_vals = 0.0
		var v := Game.net_vals()
		v.append_array(world.events.net_vals())
		for id in _others():
			rpc_id(id, "s_vals", v)
	_t_up += dt
	if _t_up >= 0.15 and peers.size() > 1:
		_t_up = 0.0
		var u := Game.upgrades()
		var h := hash(u)
		if h != _up_hash:
			_up_hash = h
			for id in _others():
				rpc_id(id, "s_up", u)

@rpc("authority", "unreliable_ordered", "call_remote", 2)
func s_crew(a: PackedFloat32Array, b: PackedFloat32Array) -> void:
	if client and a.size() % 8 == 0 and a.size() <= 8 * 32 and b.size() % 3 == 0:
		world.crew.net_feed(a, b)

# 새 교대+: 모두의 유리를 다시 맞춘다
func resync() -> void:
	if not active or client:
		return
	var raw := JSON.stringify(Game.state_dict(), "", true, true).to_utf8_buffer()
	for id in _others():
		_send_big(id, "resync", raw, [])

func _resynced(d) -> void:
	if not client or typeof(d) != TYPE_DICTIONARY:
		return
	var mine := [Game.gondola_x, Game.gondola_y, Game.gondola_side, Game.cart_pos, Game.cart_yaw]
	Game.apply_state(d)
	Game.gondola_x = mine[0]
	Game.gondola_y = mine[1]
	Game.gondola_side = mine[2]
	Game.cart_pos = mine[3]
	Game.cart_yaw = mine[4]
	Game.carried = 0.0
	Game.carried_v = 0.0
	world.rebuild()

# ── 자세 ──
const N := 34
func pack(s) -> PackedFloat32Array:
	var fl: int = (1 if s.touch else 0) | (2 if s.wiping else 0) | (4 if s.gliding else 0) | (8 if s.unloading else 0) | (16 if s.rolling else 0) | (32 if s.wave else 0) | (64 if s.side < 0 else 0) | (128 if s.gside < 0 else 0) | (256 if s.jet else 0) | ((s.pal + 1) << 9) | (16384 if s.radio else 0)
	return PackedFloat32Array([s.mode, s.pos.x, s.pos.y, s.pos.z, s.yaw, s.pitch, s.look, s.heading, s.wall.x, s.wall.y, s.cart.x, s.cart.y, s.cart_yaw, s.steer, s.gond.x, s.gond.y, s.goff, s.ring.x, s.ring.y, s.ring.z, fl, s.move, s.r, s.tool, s.bob, clampf(Game.carried / maxf(1.0, Game.cap()), 0.0, 1.0), s.hat, s.kegs, s.drunk, s.ship.x, s.ship.y, s.ship.z, s.ship_yaw, s.thrust])

func _sane(a: PackedFloat32Array) -> bool:
	if a.size() != N:
		return false
	for f in a:
		if is_nan(f) or is_inf(f):
			return false
	return a[0] >= 0.0 and a[0] <= 5.0 and a[22] > 0.0 and a[22] < 20.0 and a[23] >= 0.0 and a[23] < Game.TOOLS.size()

@rpc("any_peer", "unreliable_ordered", "call_remote", 1)
func c_state(a: PackedFloat32Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not client and avatars.has(id) and _sane(a):
		avatars[id].feed(a)

@rpc("authority", "unreliable_ordered", "call_remote", 1)
func s_states(ids: PackedInt32Array, all: PackedFloat32Array) -> void:
	for i in ids.size():
		if avatars.has(ids[i]):
			var a := all.slice(i * N, (i + 1) * N)
			if _sane(a):
				avatars[ids[i]].feed(a)

# ── 닦은 획: 1 cm 단위 정수로 보내 모두가 똑같이 재생한다 ──
# 한 획 = [종류, x, y, 반폭, 반높이]. 종류 비트: 1 북벽, 2 사각, 4 로봇·포탑
func stroke(x: float, y: float, hx: float, hy: float, sd: int, kind: int) -> void:
	if active:
		_strokes.append_array([kind | (1 if sd < 0 else 0), roundi(x * 100.0), roundi(y * 100.0), roundi(hx * 100.0), roundi(hy * 100.0)])

@rpc("any_peer", "reliable")
func c_strokes(a: PackedInt32Array, claim: float) -> void:
	var id := multiplayer.get_remote_sender_id()
	if client or not peers.has(id) or a.size() > 9000 or a.size() % 5 != 0:
		return
	for i in range(0, a.size(), 5):
		a[i] &= 3
	var got := _replay(a, true)
	# 둘이 같은 자리를 동시에 닦으면 각자 화면에서는 둘 다 자기가 닦은 줄 안다. 방장 기준으로 차이를 맞춰 두 번 벌지 않게 한다
	if is_finite(claim) and absf(claim - got) > 0.03:
		rpc_id(id, "s_adjust", got - claim)
	for q in _others(id):
		rpc_id(q, "s_strokes", a)

@rpc("authority", "reliable")
func s_strokes(a: PackedInt32Array) -> void:
	_replay(a, false)

@rpc("authority", "reliable")
func s_adjust(diff: float) -> void:
	if client and is_finite(diff):
		Game.adjust(diff)
		wage = maxf(0.0, wage + diff)

func claim(m2: float) -> void:   # 내 화면에서 새로 닦인 면적
	if client:
		_claim += m2
		wage += m2

func _replay(a: PackedInt32Array, count: bool) -> float:
	var sum := 0.0
	for i in range(0, a.size() - 4, 5):
		var op := a[i]
		var sd := -1 if op & 1 else 1
		var x := a[i + 1] / 100.0
		var y := a[i + 2] / 100.0
		var hx := clampf(a[i + 3] / 100.0, 0.05, 15.0)
		var hy := clampf(a[i + 4] / 100.0, 0.05, 25.0)
		var got: float = world.mark_rect(x, y, hx, hy, sd, op & 4 != 0) if op & 2 else world.mark(x, y, hx, sd, op & 4 != 0)
		if count:   # 방장만 면적을 더한다
			Game.add_remote(got)
			world.events.on_wipe(x, y, hx, got, false, sd)
		sum += got
	return sum

# ── 돈과 업그레이드 ──
func sell(v: float) -> void:
	_sell += v

@rpc("any_peer", "reliable")
func c_sell(v: float) -> void:
	if not client and peers.has(multiplayer.get_remote_sender_id()) and v > 0.0 and v < 1.0e9:
		Game.sell(v)

func cash(v: float) -> void:   # 케그를 판 돈(단가와 무관)
	rpc_id(1, "c_cash", v)

@rpc("any_peer", "reliable")
func c_cash(v: float) -> void:
	if not client and peers.has(multiplayer.get_remote_sender_id()) and v > 0.0 and v <= 12.0 * Game.BREW[Game.brew][2] * 3.2:
		Game.gain(v)

# 주문한 사람에게만 생기는 일(맥주, 음식, 케그, 모자, 고속철)
func grant(id: int, kind: String, i: int) -> void:
	if active and not client and peers.has(id):
		rpc_id(id, "s_grant", kind, i)

@rpc("authority", "reliable")
func s_grant(kind: String, i: int) -> void:
	if client:
		Game.grant(kind, i)

@rpc("authority", "unreliable_ordered", "call_remote", 1)
func s_vals(v: PackedFloat64Array) -> void:
	if client:
		world.events.net_vals_apply(v.slice(Game.apply_vals(v)))

@rpc("authority", "reliable")
func s_up(u: Dictionary) -> void:
	if client:
		Game.apply_upgrades(u)

func order(kind: String, i: int) -> void:
	rpc_id(1, "c_order", kind, i)

@rpc("any_peer", "reliable")
func c_order(kind: String, i: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not client and peers.has(id):
		Game.do_order(kind, i, peers[id]["name"], id)

@rpc("authority", "reliable")
func s_toast(t: String, gold: bool, snd: String) -> void:
	Game.toast.emit(t, gold)
	if snd != "":
		Game.sound.emit(snd)

# ── 트럭 ──
func call_truck(x: float, sd: int) -> void:
	if client:
		rpc_id(1, "c_truck", x, sd)
	else:
		_truck(x, sd, 1)

@rpc("any_peer", "reliable")
func c_truck(x: float, sd: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not client and peers.has(id) and not is_nan(x):
		_truck(x, 1 if sd > 0 else -1, id)

func _truck(x: float, sd: int, by: int) -> void:
	var busy := ""
	if by != 1 and world.player.unloading:
		busy = peers[1]["name"]
	for id in avatars:
		if id != by and avatars[id].rig.s.unloading:
			busy = peers[id]["name"]
	if busy != "":
		var t := "%s 님이 통을 비우는 중입니다. 잠시 뒤에 다시 부르세요" % busy
		if by == 1:
			_say_me(t)
		else:
			rpc_id(by, "s_toast", t, false, "")
		return
	world.send_truck(x, sd)
	if active:
		for id in _others():
			rpc_id(id, "s_truck", Game.truck_x, world.truck.position.x, Game.truck_side)

@rpc("authority", "reliable")
func s_truck(x: float, from: float, sd: int) -> void:
	Game.truck_x = x
	Game.truck_side = sd
	world.truck.position.x = from

# ── 그 밖의 일: 의뢰, 러시, 캡슐, 신호 ──
func event(kind: String, data = null) -> void:   # 방장 → 모두
	if active and not client:
		for id in _others():
			rpc_id(id, "s_event", kind, data)

@rpc("authority", "reliable")
func s_event(kind: String, data) -> void:
	_event(kind, data)

func act(kind: String, data = null) -> void:   # 누구나 → 방장이 처리하고 나머지에게 전한다
	if client:
		rpc_id(1, "c_act", kind, data)
	elif active:
		event(kind, [my_name(), data])

@rpc("any_peer", "reliable")
func c_act(kind: String, data) -> void:
	var id := multiplayer.get_remote_sender_id()
	if client or not peers.has(id):
		return
	if kind == "accept":
		if avatars.has(id):
			world.events.accept_for(avatars[id].rig.s)
		return
	if kind == "turret" or kind == "flag":
		if typeof(data) == TYPE_VECTOR3 and data.is_finite():
			if kind == "turret":
				Game.do_turret(data)
			else:
				Game.do_flag(data)
		return
	if kind == "surge":
		if typeof(data) != TYPE_PACKED_FLOAT32_ARRAY or data.size() != 6 or not (data[4] > 0.0 and data[4] < 15.0 and data[5] > 0.0 and data[5] < 90.0):
			return
	if kind == "honk" and (typeof(data) != TYPE_ARRAY or data.size() != 2 or typeof(data[0]) != TYPE_INT or typeof(data[1]) != TYPE_VECTOR3 or not data[1].is_finite()):
		return
	if not kind in ["rush", "capsule", "ping", "surge", "honk"]:
		return
	if (kind == "rush" and data != null) or (kind in ["capsule", "ping"] and typeof(data) != TYPE_VECTOR3):
		return
	var d := [peers[id]["name"], data]
	_event(kind, d)
	for q in _others(id):
		rpc_id(q, "s_event", kind, d)

func _event(kind: String, data) -> void:
	match kind:
		"rush":
			Game.start_rush()
			Game.sound.emit("rush")
			Game.toast.emit("%s 님이 황금 얼룩을 잡았습니다. 모두 러시 %d초" % [data[0], int(Game.rush)], true)
		"fire":   # 방장이 초대형 장비 발사를 알렸다
			Game.fired.emit(int(data[0]), int(data[1]), int(data[2]), int(data[3]))
		"fw":
			Game.fw_shot.emit(int(data[0]), int(data[1]))
		"honk":
			world.plaza.honk_at(int(data[1][0]), data[1][1])
		"capsule":
			world.fly_capsule(data[1], 0.0, 0.0)
		"surge":
			var w: PackedFloat32Array = data[1]
			world.crew.launch(w[0], w[1], 1 if w[2] > 0.0 else -1, w[3], false, w[4], w[5])
		"ping":
			Game.sound.emit("ping")
			Game.toast.emit("%s: 여기로 와 주세요 (%s %.1f km 지점)" % [data[0], "남벽" if data[1].z >= 0.0 else "북벽", Game.km(data[1].x)], true)
		_:
			world.events.net_event(kind, data)

# 가까이서 함께 닦는 동료가 있는가
func teamwork() -> bool:
	if world == null:
		return false
	var p: Vector3 = world.player.feet()
	for id in avatars:
		if avatars[id].busy > 0.0 and avatars[id].rig.s.feet().distance_to(p) < 15.0:
			return true
	return false

func others() -> Array:   # 나를 뺀 사람들의 자세
	var out: Array = []
	for id in avatars:
		if avatars[id].fresh:
			out.append(avatars[id].rig.s)
	return out

# ── 같은 네트워크의 방 찾기 ──
func listen(on: bool) -> void:
	if on and _udp_in == null:
		_udp_in = PacketPeerUDP.new()
		if _udp_in.bind(LAN_PORT) != OK:
			_udp_in = null
	elif not on and _udp_in:
		_udp_in.close()
		_udp_in = null
		rooms.clear()

func _lan(dt: float) -> void:
	if _udp_out and active and not client:
		_t_lan += dt
		if _t_lan > 1.0:
			_t_lan = 0.0
			_udp_out.put_packet(JSON.stringify({"lwc": VER, "name": peers[1]["name"], "n": peers.size()}).to_utf8_buffer())
	if _udp_in:
		var dirty := false
		var guard := 0
		while _udp_in.get_available_packet_count() > 0 and guard < 20:
			guard += 1
			var b := _udp_in.get_packet()
			var ip := _udp_in.get_packet_ip()
			if b.size() > 400:
				continue
			var d = JSON.parse_string(b.get_string_from_utf8())
			if typeof(d) == TYPE_DICTIONARY and int(d.get("lwc", 0)) == VER:
				dirty = dirty or not rooms.has(ip) or rooms[ip]["n"] != int(d.get("n", 1))
				rooms[ip] = {"name": _clean_name(str(d.get("name", ""))), "n": clampi(int(d.get("n", 1)), 1, MAX), "t": 4.0}
		for ip in rooms.keys():
			rooms[ip]["t"] -= dt
			if rooms[ip]["t"] <= 0.0:
				rooms.erase(ip)
				dirty = true
		if dirty:
			changed.emit()

func lan_ips() -> Array:   # 같은 네트워크 친구에게 알려 줄 주소
	var out: Array = []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	return out

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and (active or joining):
		steam.drop_lobby()
		if multiplayer.multiplayer_peer:
			multiplayer.multiplayer_peer.close()
