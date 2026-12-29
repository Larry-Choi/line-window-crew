extends Node3D
## 동료 한 명: 로봇 몸(rig), 이름표, 그 사람의 곤돌라와 카트. 받은 자세 값을 부드럽게 따라간다.

const Rig := preload("res://scripts/rig.gd")
const FZ := 100.0
var world: Node
var title := ""
var suit := 1
var rig: Node3D
var raw := PackedFloat32Array()
var fresh := false            # 자세를 한 번이라도 받았다
var busy := 0.0               # 방금까지 닦고 있었다
var fill := 0.0               # 통이 찬 정도
var tag: Label3D
var gond := {}
var cart := {}
var ship := {}
var roller: Node3D
var _spin: Node3D
var _to := Rig.S.new()
var _cart_prev := Vector2.ZERO
var _ship_prev := Vector3.ZERO
var _snap := true

func _ready() -> void:
	rig = Rig.new()
	rig.world = world
	rig.suit = suit
	add_child(rig)
	tag = world.marker(self, title, Vector3.ZERO)
	tag.modulate = Rig.SUITS[suit].lightened(0.55)
	gond = world.make_gondola()
	add_child(gond["node"])
	cart = world.make_cart()
	add_child(cart["node"])
	roller = Node3D.new()
	add_child(roller)
	_spin = world.lk.roller(roller)
	ship = world.sky.make(suit)
	add_child(ship["node"])
	add_child(ship["boom"])
	visible = false

func feed(a: PackedFloat32Array) -> void:
	raw = a
	var q := _to
	if int(a[0]) != q.mode or Vector3(a[1], a[2], a[3]).distance_to(q.pos) > 14.0:
		_snap = true
	q.mode = int(a[0])
	q.pos = Vector3(a[1], a[2], a[3])
	q.yaw = a[4]
	q.pitch = a[5]
	q.look = a[6]
	q.heading = a[7]
	q.wall = Vector2(a[8], a[9])
	q.cart = Vector2(a[10], a[11])
	q.cart_yaw = a[12]
	q.steer = a[13]
	q.gond = Vector2(a[14], a[15])
	q.goff = a[16]
	q.ring = Vector3(a[17], a[18], a[19])
	var fl := int(a[20])
	q.touch = fl & 1 != 0
	q.wiping = fl & 2 != 0
	q.gliding = fl & 4 != 0
	q.unloading = fl & 8 != 0
	q.rolling = fl & 16 != 0
	q.wave = fl & 32 != 0
	q.side = -1 if fl & 64 else 1
	q.gside = -1 if fl & 128 else 1
	q.move = a[21]
	q.r = a[22]
	q.tool = int(a[23])
	q.bob = a[24]
	fill = a[25]
	q.hat = clampi(int(a[26]), 0, Game.HATS.size() - 1)
	q.kegs = clampi(int(a[27]), 0, 12)
	q.drunk = clampi(int(a[28]), 0, Game.DRUNK_MAX)
	world.show_kegs(cart, q.kegs)
	q.ship = Vector3(a[29], a[30], a[31])
	q.ship_yaw = a[32]
	q.thrust = a[33]
	q.jet = fl & 256 != 0
	q.pack = Game.jet_lv > 0
	q.radio = fl & 16384 != 0
	q.pal = clampi(((fl >> 9) & 31) - 1, -1, Game.CATS.size() - 1)
	if q.wiping:
		busy = 1.5
	fresh = true

func _process(raw_dt: float) -> void:
	if not fresh:
		return
	var dt: float = min(raw_dt, 0.1)
	busy = maxf(0.0, busy - dt)
	var s = rig.s
	var k: float = 1.0 if _snap else 1.0 - exp(-dt * 13.0)
	_snap = false
	for n in ["mode", "touch", "wiping", "gliding", "unloading", "rolling", "wave", "move", "r", "tool", "side", "gside", "hat", "kegs", "drunk", "jet", "thrust", "pack", "pal", "radio"]:
		s.set(n, _to.get(n))
	for n in ["ship", "pos", "wall", "cart", "gond", "ring", "pitch", "look", "steer", "goff", "bob"]:
		s.set(n, lerp(s.get(n), _to.get(n), k))
	for n in ["yaw", "heading", "cart_yaw", "ship_yaw"]:
		s.set(n, lerp_angle(s.get(n), _to.get(n), k))
	visible = true
	# 곤돌라·카트(각자 한 대씩)
	gond["node"].visible = Game.has_gondola
	world.place_gondola(gond, s.gond.x, s.gond.y, s.goff, s.gside)
	cart["node"].visible = Game.cart_lv > 0
	world.place_cart(cart, s.cart, s.cart_yaw, s.steer, _cart_prev)
	_cart_prev = s.cart
	cart["speed"].text = ""
	roller.visible = s.rolling and s.mode == 4
	if roller.visible:
		roller.position = Vector3(s.cart.x, 0.0, s.side * FZ)
		roller.rotation.y = 0.0 if s.side > 0 else PI
		_spin.rotate_y(dt * 11.0)
	var e: Transform3D = Rig.eye(s)
	# 비행선
	ship["node"].visible = Game.ship_lv > 0
	world.sky.place(ship, s.ship, s.ship_yaw, s.steer if s.mode == 5 else 0.0, _ship_prev.distance_to(s.ship) / maxf(dt, 0.001), dt)
	_ship_prev = s.ship
	world.sky.place_boom(ship, s.rolling and s.mode == 5 and Game.ship_lv > 0, s.ship, s.ship_yaw, s.side, dt)
	rig.update(dt, e, cart["parts"]["wheel"] if s.mode != 5 else ship["wheel"])
	if ship["boom"].visible:
		rig.puffs.global_position = ship["boom"].position + Vector3(0, 0, 0.6 * s.side)
	if roller.visible:
		rig.puffs.global_position = Vector3(s.cart.x, 2.4, s.side * (FZ + 0.6))
	var up: Vector3 = Vector3(0, 0, s.side) if s.mode == 2 else Vector3.UP
	tag.global_position = e.origin + up * 0.75
	tag.text = title + ("  손 흔드는 중" if s.wave else "")

func _exit_tree() -> void:
	pass
