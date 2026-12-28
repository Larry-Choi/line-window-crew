extends Node
## 개발용 가짜 스팀. 스팀 없이 steam_link.gd의 방 만들기·찾기·초대·참가 순서를 시험한다.
## 로비는 user://fakesteam/의 파일, 실제 연결은 ENet으로 흉내 낸다. 진짜 스팀의 연결 품질이나 중계는 시험하지 못한다.
signal lobby_created(connect: int, lobby_id: int)
signal lobby_joined(lobby: int, permissions: int, locked: bool, response: int)
signal join_requested(lobby_id: int, steam_id: int)
signal lobby_invite(inviter: int, lobby: int, game: int)
const DIR := "user://fakesteam/"
var sid := 1000
var _later: Array = []

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sid="):
			sid = int(a.substr(6))

func _read(id: int) -> Dictionary:
	var f := FileAccess.open(DIR + "%d.json" % id, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text()) if f else null
	return d if typeof(d) == TYPE_DICTIONARY else {}

func _write(id: int, d: Dictionary) -> void:
	var f := FileAccess.open(DIR + "%d.json" % id, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))

func steamInitEx(_app: int, _embed: bool) -> Dictionary:
	return {"status": 0, "verbal": "fake"}
func getSteamID() -> int:
	return sid
func getPersonaName() -> String:
	return "스팀%d" % sid
func run_callbacks() -> void:   # 진짜처럼 결과를 한 박자 늦게 돌려준다
	var q := _later
	_later = []
	for c in q:
		c.call()
	var p := DIR + "inv%d" % sid
	if FileAccess.file_exists(p):
		var a := FileAccess.open(p, FileAccess.READ).get_as_text().split(",")
		DirAccess.remove_absolute(p)
		lobby_invite.emit(int(a[0]), int(a[1]), 480)
func getFriendCount(_f: int) -> int:
	return 4
func getFriendByIndex(i: int, _f: int) -> int:
	return 1000 + i
func getFriendPersonaState(id: int) -> int:
	return 0 if id == sid else 1
func getFriendPersonaName(id: int) -> String:
	return "스팀%d" % id
func getFriendGamePlayed(id: int) -> Dictionary:
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".json"):
			var d := _read(int(f.get_basename()))
			if d.get("members", []).any(func(m): return int(m) == id):
				return {"id": 480, "lobby": int(f.get_basename())}
	return {}
func createLobby(_type: int, mx: int) -> void:
	var id := sid * 10 + 7
	_write(id, {"owner": sid, "max": mx, "members": [sid], "data": {}})
	_later.append(func(): lobby_created.emit(1, id))
	_later.append(func(): lobby_joined.emit(id, 0, false, 1))
func joinLobby(id: int) -> void:
	var d := _read(id)
	var r := 2 if d.is_empty() else (4 if d["members"].size() >= int(d["max"]) else 1)
	if r == 1:
		d["members"].append(sid)
		_write(id, d)
	_later.append(func(): lobby_joined.emit(id, 0, false, r))
func leaveLobby(id: int) -> void:
	var d := _read(id)
	if d.is_empty():
		return
	d["members"] = d["members"].filter(func(m): return int(m) != sid)
	if d["members"].is_empty():
		DirAccess.remove_absolute(DIR + "%d.json" % id)
	else:
		_write(id, d)
func setLobbyData(id: int, k: String, v: String) -> bool:
	var d := _read(id)
	if d.is_empty():
		return false
	d["data"][k] = v
	_write(id, d)
	return true
func getLobbyData(id: int, k: String) -> String:
	return _read(id).get("data", {}).get(k, "")
func setLobbyJoinable(_id: int, _on: bool) -> bool:
	return true
func getLobbyOwner(id: int) -> int:
	return int(_read(id).get("owner", 0))
func inviteUserToLobby(id: int, who: int) -> bool:
	FileAccess.open(DIR + "inv%d" % who, FileAccess.WRITE).store_string("%d,%d" % [sid, id])
	return true
func activateGameOverlayInviteDialog(_id: int) -> void:
	pass

func make_peer() -> MultiplayerPeer:
	return FakePeer.new()

class FakePeer extends ENetMultiplayerPeer:   # SteamMultiplayerPeer와 같은 이름의 함수로 ENet을 연다
	func create_host(_port: int) -> int:
		return create_server(24571, 8)
	func create_client_id(_owner: int, _port: int) -> int:
		return super.create_client("127.0.0.1", 24571)
