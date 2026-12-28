extends Node
## 스팀으로 함께하기. 로비가 방 목록과 초대를 맡고, SteamMultiplayerPeer가 친구 컴퓨터끼리 잇는다(막히면 밸브 중계 서버를 거친다).
## 서버나 공유기 설정이 필요 없다. 스팀이 꺼져 있거나 플러그인이 없으면 조용히 비활성으로 남고, 직접 연결은 그대로 된다.
## `Steam` 이름을 코드에 직접 쓰지 않는다. 플러그인이 없는 컴퓨터에서도 게임이 열려야 하기 때문이다.

const APP_ID := 480            # 밸브의 공개 시험용 앱(Spacewar). 스팀에 등록해 내 앱 번호를 받으면 이 숫자만 바꾼다
const FRIENDS_ONLY := 1        # 로비 종류: 친구와 초대받은 사람만
const F_IMMEDIATE := 4         # 친구 목록 거르기: 정식 친구

var net: Node
var api: Object
var fake := false              # 시험용 가짜 스팀(dev_steam.gd)
var ok := false
var why := "스팀을 아직 확인하지 않았습니다"
var me := 0
var my_name := ""
var lobby := 0
var friends: Array = []        # 접속 중인 친구 [{id, name, playing, lobby}]
var invites: Array = []        # 받은 초대 [{lobby, name}]
var invited := {}              # 내가 초대한 친구
var watch := false             # 창이 열려 있어 친구 목록을 새로 고친다
var _want := ""
var _t := 0.0

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--fake-steam"):
		fake = true
		api = load("res://scripts/dev_steam.gd").new()
		add_child(api)
	elif args.has("--autotest") or args.has("--probe") or DisplayServer.get_name() == "headless":
		return
	start.call_deferred()

func start() -> void:
	if ok:
		return
	if not fake:
		if not Engine.has_singleton("Steam") or not ClassDB.class_exists("SteamMultiplayerPeer"):
			why = "이 컴퓨터에서 스팀 플러그인을 읽지 못했습니다"
			net.changed.emit()
			return
		api = Engine.get_singleton("Steam")
	var r: Dictionary = api.steamInitEx(APP_ID, false)
	if int(r.get("status", 1)) != 0:
		why = "스팀이 꺼져 있습니다. 스팀을 켜고 로그인한 뒤 다시 확인하세요"
		net.changed.emit()
		return
	ok = true
	why = ""
	me = api.getSteamID()
	my_name = api.getPersonaName()
	if Game.nick.strip_edges() == "":
		Game.nick = my_name.left(12)
	if not fake:
		api.initRelayNetworkAccess()
	api.connect("lobby_created", _created)
	api.connect("lobby_joined", _joined)
	api.connect("join_requested", func(id: int, _who: int): join(id))
	api.connect("lobby_invite", _invited)
	# 게임이 꺼진 채 초대를 수락하면 스팀이 이 인자를 붙여 실행한다
	var ca := OS.get_cmdline_args()
	for i in ca.size() - 1:
		if ca[i] == "+connect_lobby" and ca[i + 1].is_valid_int():
			join(int(ca[i + 1]))
	net.changed.emit()

func _process(dt: float) -> void:
	if not ok:
		return
	api.run_callbacks()
	_t += dt
	if _t > 2.0:
		_t = 0.0
		if lobby != 0 and net.active and not net.client:
			api.setLobbyData(lobby, "n", str(net.peers.size()))
		if watch:
			refresh_friends()

func refresh_friends() -> void:
	var out: Array = []
	for i in mini(api.getFriendCount(F_IMMEDIATE), 500):
		var id: int = api.getFriendByIndex(i, F_IMMEDIATE)
		if api.getFriendPersonaState(id) == 0:
			continue
		var g: Dictionary = api.getFriendGamePlayed(id)
		var here := int(g.get("id", 0)) == APP_ID
		var lb = g.get("lobby", 0)
		out.append({"id": id, "name": str(api.getFriendPersonaName(id)), "playing": here, "lobby": int(lb) if here and (typeof(lb) == TYPE_INT or (typeof(lb) == TYPE_STRING and lb.is_valid_int())) else 0})
	out.sort_custom(func(a, b): return [not a["lobby"] > 0, not a["playing"], a["name"]] < [not b["lobby"] > 0, not b["playing"], b["name"]])
	if out.hash() != friends.hash():
		friends = out
		net.changed.emit()

# ── 방 만들기 ──
func host() -> void:
	if not ok or net.active or net.joining:
		return
	_want = "host"
	net.via_steam = true
	net.joining = true
	net._t_join = 15.0
	net.status = "스팀에 방을 만드는 중"
	net.changed.emit()
	api.createLobby(FRIENDS_ONLY, net.MAX)

func _created(result: int, id: int) -> void:
	if _want != "host" or result != 1:
		if result == 1:
			api.leaveLobby(id)
		elif _want == "host":
			net._fail("스팀이 방을 만들지 못했습니다(코드 %d). 스팀 연결을 확인하세요" % result)
		return
	_want = ""
	lobby = id
	invited.clear()
	api.setLobbyData(id, "lwc", str(net.VER))
	api.setLobbyData(id, "name", net.my_name())
	api.setLobbyData(id, "n", "1")
	api.setLobbyJoinable(id, true)
	var p := _peer()
	var e: int = p.call("create_host", 0) if p else ERR_UNAVAILABLE
	if e != OK:
		net._fail("스팀 연결을 열지 못했습니다(코드 %d)" % e)
		return
	net._open_room(p, true)

func _peer() -> MultiplayerPeer:
	return (api.make_peer() if fake else ClassDB.instantiate("SteamMultiplayerPeer")) as MultiplayerPeer

# ── 참가 ──
func join(id: int) -> void:
	if not ok or id == 0 or id == lobby:
		return
	if net.active or net.joining:
		net.leave("")
	if net.world:
		net.world.mega.flush()
	Game.save_game()
	_want = "join"
	net.via_steam = true
	net.joining = true
	net._t_join = 15.0
	net.status = "친구의 방에 들어가는 중"
	invites = invites.filter(func(q): return q["lobby"] != id)
	net.changed.emit()
	api.joinLobby(id)

func _joined(id: int, _perm: int, _locked: bool, response: int) -> void:
	if _want != "join":   # 내가 만든 방에도 같은 신호가 온다
		return
	_want = ""
	if response != 1:
		net._fail({2: "방이 이미 닫혔습니다", 3: "들어갈 수 없는 방입니다. 방장과 스팀 친구인지 확인하세요", 4: "방이 가득 찼습니다"}.get(response, "스팀 방에 들어가지 못했습니다(코드 %d)" % response))
		return
	lobby = id
	var ver: String = api.getLobbyData(id, "lwc")
	if ver != str(net.VER):   # 앱 번호 480은 여러 개발자가 함께 쓰니 우리 방인지도 여기서 가린다
		net._fail("이 게임의 방이 아닙니다" if ver == "" else "게임 버전이 다릅니다. 같은 파일로 맞춰 주세요")
		return
	var owner_id: int = api.getLobbyOwner(id)
	var p := _peer()
	var e: int = ERR_UNAVAILABLE
	if p:
		e = p.call("create_client_id" if fake else "create_client", owner_id, 0)
	if e != OK:
		net._fail("스팀 연결을 열지 못했습니다(코드 %d)" % e)
		return
	net._dial(p, "%s의 방에 연결하는 중" % api.getLobbyData(id, "name"), 30.0)

func drop_lobby() -> void:
	_want = ""
	if lobby != 0 and ok:
		api.leaveLobby(lobby)
	lobby = 0
	invited.clear()

# ── 초대 ──
func invite(id: int) -> void:
	if lobby != 0 and api.inviteUserToLobby(lobby, id):
		invited[id] = true
		Game.toast.emit("초대를 보냈습니다. 친구가 게임을 켜 둔 상태여야 합니다", false)
	else:
		Game.toast.emit("초대를 보내지 못했습니다", false)
	net.changed.emit()

func overlay() -> void:
	if lobby != 0:
		api.activateGameOverlayInviteDialog(lobby)

func _invited(from: int, id: int, game: int) -> void:
	if (game & 0xFFFFFF) != APP_ID or net.active:
		return
	var n := str(api.getFriendPersonaName(from))
	invites = invites.filter(func(q): return q["lobby"] != id)
	invites.append({"lobby": id, "name": n})
	Game.toast.emit("%s 님이 함께 닦자고 초대했습니다. P를 눌러 참가하세요" % n, true)
	Game.sound.emit("ping")
	net.changed.emit()
