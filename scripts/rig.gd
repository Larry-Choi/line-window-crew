extends Node3D
## 작업자 한 명의 겉모습: 로봇 몸, 두 팔, 손에 든 도구, 활공 날개, 물방울·모래 효과, 머리 전등.
## 내 캐릭터와 동료가 같은 코드를 쓴다. 자세 값(S)만 있으면 어디서든 똑같이 그려진다.

const ArmIK := preload("res://scripts/arm_ik.gd")
const FZ := 100.0
const BODY := 0.40            # 작업 로봇 모델 배율(키 약 1.8 m)
const EYE := 1.62
const HAT_SINK := [0.0, 0.06, 0.06, 0.04, 0.0, 0.0, 0.02]   # 모자마다 머리에 얼마나 눌러쓰는가
const EYE_F := 0.03           # 눈은 몸 중심보다 앞에 있다
const SUITS := [Color(0.03, 0.30, 0.46), Color(0.62, 0.16, 0.05), Color(0.10, 0.36, 0.16), Color(0.36, 0.14, 0.46)]
const SUIT_NAMES := ["파랑", "주황", "초록", "보라"]

# 한 사람의 자세. 네트워크로 오가는 것도 이 값들이다
class S:
	var mode := 0             # player.Mode: 0 지상, 1 곤돌라, 2 벽, 3 실내, 4 카트, 5 비행선
	var pos := Vector3.ZERO   # 발 위치
	var yaw := 0.0
	var pitch := 0.0
	var look := 0.0
	var heading := 0.0
	var wall := Vector2.ZERO
	var cart := Vector2.ZERO
	var cart_yaw := 0.0
	var steer := 0.0
	var gond := Vector2.ZERO
	var goff := 1.9
	var ring := Vector3.ZERO  # 닦는 자리
	var touch := false        # 도구가 유리에 닿아 있다
	var wiping := false
	var gliding := false
	var unloading := false
	var rolling := false
	var wave := false
	var move := 0.0           # 걷는 속도(0이면 서 있음)
	var r := 0.35
	var tool := 0
	var bob := 0.0
	var side := 1             # 1 남쪽 벽, -1 북쪽 벽
	var pal := -1             # 데리고 다니는 고양이
	var gside := 1            # 그 사람 곤돌라가 있는 쪽
	var hat := 0
	var kegs := 0             # 카트에 실은 케그
	var drunk := 0
	var jet := false          # 제트팩으로 떠 있다
	var thrust := 0.0         # 분사 세기
	var pack := false         # 제트팩을 메고 있다
	var radio := false        # 휴대용 라디오를 켰다
	var ship := Vector3.ZERO  # 비행선 선실 바닥
	var ship_yaw := 0.0
	func feet() -> Vector3:
		match mode:
			1:
				return Vector3(gond.x, gond.y, side * (FZ + 1.0))
			2:
				return Vector3(wall.x, wall.y, side * FZ)
			5:
				return ship
		return pos

var world: Node
var s := S.new()
var body: Node3D
var anim: AnimationPlayer
var ik: SkeletonModifier3D
var suit := 0
var local := false
var tool_root: Node3D
var tool_pole: MeshInstance3D
var tool_head: Node3D
var _tool_key := ""
var glider: Node3D
var pack: Node3D
var radio: Node3D             # 허리에 찬 라디오
var _still := 0.0
var _flames: Array = []
var spray: GPUParticles3D
var puffs: GPUParticles3D
var stream: GPUParticles3D
var lamp: SpotLight3D
var _k := 0.0                 # 0 = 들고 있음, 1 = 유리에 댐
var _tilt := 0.0
var _low := 0.0               # 벽에서 멀면 도구를 내려 시야를 비운다
var _at := Vector3.ZERO
var _w := 0.0
var _head: MeshInstance3D
var _head_rest := Basis.IDENTITY
var _hat_i := 0
var _head_layer := 4

func _ready() -> void:
	body = world.lk.model("worker/worker.glb", self, Vector3.ZERO, BODY)
	paint(suit)
	anim = body.find_child("AnimationPlayer", true, false)
	for a in ["Idle", "Walking", "Running", "Sitting", "Dance"]:
		if anim.has_animation(a):
			anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR if a != "Sitting" else Animation.LOOP_NONE
	var sk: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	ik = ArmIK.new()
	sk.add_child(ik)
	if local:   # 내 머리는 거울에만 비친다. 몸통·팔·다리는 내려다보면 그대로 보인다
		for m in body.find_children("*", "MeshInstance3D", true, false):
			if m.name.begins_with("Head"):
				m.layers = 4
	for m in body.find_children("Head*", "MeshInstance3D", true, false):
		_head = m
	_head_rest = sk.get_bone_global_rest(sk.find_bone("Head_2")).basis.orthonormalized()
	tool_root = Node3D.new()
	add_child(tool_root)
	tool_pole = world.lk.cyl(tool_root, 0.022, 1.0, Vector3.ZERO, world.lk.pbr(world.Looks.STEEL, 0.3, 0.85), Vector3.UP, -1.0, 10)
	glider = world.lk.glider()
	glider.visible = false
	add_child(glider)
	pack = world.lk.jetpack()
	pack.visible = false
	add_child(pack)
	radio = world.lk.hand_radio()
	radio.visible = false
	add_child(radio)
	_flames = [pack.get_node("F0"), pack.get_node("F1")]
	spray = world.make_spray()
	add_child(spray)
	puffs = world.make_puffs()
	stream = world.make_stream()
	add_child(stream)
	lamp = SpotLight3D.new()      # 머리 전등: 어두우면 켜진다
	lamp.spot_range = 34.0
	lamp.spot_angle = 34.0
	lamp.spot_attenuation = 0.8
	lamp.light_color = Color(1.0, 0.93, 0.80)
	lamp.light_energy = 0.0
	lamp.shadow_enabled = false
	lamp.light_specular = 0.12
	add_child(lamp)

func show_head(on: bool) -> void:   # 내 머리: 장면을 밖에서 비출 때만 보인다
	_head_layer = 1 if on else 4
	if not local or body == null:
		return
	for m in body.find_children("*", "MeshInstance3D", true, false):
		if m.name.begins_with("Head"):
			m.layers = _head_layer
	for c in _head.get_children():
		if c.name.begins_with("Hat"):
			world.lk.set_layer(c, _head_layer)

func _exit_tree() -> void:
	if is_instance_valid(puffs):
		puffs.queue_free()

func paint(i: int) -> void:   # 작업복 색
	suit = i % SUITS.size()
	if body == null:
		return
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		for j in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(j) as StandardMaterial3D
			if m and m.resource_name == "Main":
				var c := m.duplicate() as StandardMaterial3D
				c.albedo_color = SUITS[suit]
				c.roughness = 0.42
				mi.set_surface_override_material(j, c)

func _wear(i: int) -> void:   # 모자는 머리 메시에 얹는다. 뼈대 좌표는 위가 +Z, 앞이 -Y
	for c in _head.get_children():
		if c.name.begins_with("Hat"):
			c.queue_free()
	if i < 1:
		return
	var up := _head_rest.inverse() * Vector3(0, 0, 1)
	var fr := _head_rest.inverse() * Vector3(0, -1, 0)
	var bb: AABB = _head.get_aabb()
	var c := bb.get_center()
	var hw := 0.5 * minf(absf(bb.size.dot(up.cross(fr).abs())), absf(bb.size.dot(fr.abs())))
	var top := 0.5 * absf(bb.size.dot(up.abs()))
	var k := hw / 0.33
	var h: Node3D = world.lk.hat(i)
	h.name = "Hat"
	h.transform = Transform3D(Basis(up.cross(fr), up, fr) * Basis.from_scale(Vector3.ONE * k), c + up * (top - HAT_SINK[i] * k))
	_head.add_child(h)
	if local:
		world.lk.set_layer(h, _head_layer)

func _play(a: String, spd := 1.0) -> void:
	if anim and anim.has_animation(a):
		if anim.current_animation != a and not (a == "Sitting" and anim.assigned_animation == a):
			anim.play(a, 0.2)
		anim.speed_scale = spd

# 눈의 위치와 방향
static func eye(q: S) -> Transform3D:
	var o: Vector3
	var b: Basis
	match q.mode:
		2:
			var f := Vector3(cos(q.heading), sin(q.heading), 0.0)
			var up := Vector3(0, 0, q.side)
			var fw := f * cos(q.pitch) + up * sin(q.pitch)
			var u := up * cos(q.pitch) - f * sin(q.pitch)
			b = Basis(fw.cross(u), u, -fw)
			o = Vector3(q.wall.x, q.wall.y, q.side * (FZ + 0.12 + EYE)) + f * EYE_F
		4:
			b = Basis(Vector3.UP, q.cart_yaw + q.look) * Basis(Vector3.RIGHT, q.pitch)
			o = Vector3(q.cart.x, 0.0, q.cart.y) + Basis(Vector3.UP, q.cart_yaw) * Vector3(0.0, 1.52, 0.12)
		5:
			b = Basis(Vector3.UP, q.ship_yaw + q.look) * Basis(Vector3.RIGHT, q.pitch)
			o = q.ship + Basis(Vector3.UP, q.ship_yaw) * Vector3(0.0, EYE + 0.03, -1.10)
		_:
			b = Basis(Vector3.UP, q.yaw) * Basis(Vector3.RIGHT, q.pitch)
			o = q.pos + Vector3.UP * EYE + Vector3(-sin(q.yaw), 0.0, -cos(q.yaw)) * EYE_F
	return Transform3D(b, o)

func _pose(b: Basis, at: Vector3) -> void:
	body.global_transform = Transform3D(b.scaled(Vector3.ONE * BODY), at)

# cx = 눈의 변환(내 캐릭터는 실제 카메라). wheel = 카트 운전대 노드
func update(dt: float, cx: Transform3D, wheel: Node3D) -> void:
	if s.hat != _hat_i:
		_hat_i = s.hat
		_wear(_hat_i)
	# ── 몸 ──
	match s.mode:
		2:   # 벽이 바닥이 되도록 몸을 눕힌다
			var up := Vector3(0, 0, s.side)
			var fw := Vector3(cos(s.heading), sin(s.heading), 0.0)
			_pose(Basis(up.cross(fw), up, fw), Vector3(s.wall.x, s.wall.y, s.side * (FZ + 0.13)))
		4:
			var cb := Basis(Vector3.UP, s.cart_yaw)
			_pose(cb * Basis(Vector3.UP, PI), Vector3(s.cart.x, 0.0, s.cart.y) + cb * Vector3(0, 0.36, 0.20))
		5:
			var hb := Basis(Vector3.UP, s.ship_yaw)
			_pose(hb * Basis(Vector3.UP, PI), s.ship + hb * Vector3(0, 0.03, -1.07))
		_:
			_pose(Basis(Vector3.UP, s.yaw + PI), s.pos)
	if s.mode == 4:
		_play("Sitting")
	elif s.wave:
		_play("Wave")
	elif s.move > 0.1 and not s.gliding and s.mode in [0, 2, 3]:
		_play("Running" if s.move > 6.0 else "Walking", s.move / (7.0 if s.move > 6.0 else 3.4))
	elif not local and _still > 2.5 and (s.radio or world.radio.tower_near(s.pos)):   # 음악이 있으면 가만히 못 있는다
		_play("Dance")
	else:
		_play("Idle", 1.6 if s.wiping else 1.0)
	_still = _still + dt if s.mode == 0 and s.move < 0.1 and not s.wiping and not s.jet and not s.touch and not s.unloading else 0.0
	ik.head_pitch = s.pitch * 0.75
	ik.head_yaw = clampf(s.look, -1.2, 1.2) if s.mode in [4, 5] else 0.0
	ik.twist = move_toward(ik.twist, 0.42 if s.mode in [0, 1, 2] and not s.gliding and not s.wave else 0.0, dt * 3.0)
	ik.lean = move_toward(ik.lean, 0.10 if s.touch else 0.0, dt)
	lamp.global_transform = Transform3D(cx.basis, cx.origin + cx.basis.y * 0.12)
	lamp.visible = s.mode != 3 and world.night > 0.02
	lamp.light_energy = 3.2 * world.night
	# ── 도구 머리: 종류나 크기가 바뀌면 다시 만든다 ──
	var r: float = s.r
	var key := "%d|%.2f" % [s.tool, r]
	if key != _tool_key:
		_tool_key = key
		if tool_head:
			tool_head.queue_free()
		tool_head = world.lk.tool_head(s.tool, r)
		tool_root.add_child(tool_head)
		(spray.process_material as ParticleProcessMaterial).emission_sphere_radius = r * 0.8
		(puffs.process_material as ParticleProcessMaterial).emission_box_extents = Vector3(r * 0.7, r * 0.7, 0.05)
	var holding: bool = s.mode in [0, 1, 2] and not s.gliding and not s.unloading and not s.wave and anim.current_animation != "Dance"
	var fx: bool = s.wiping and s.mode < 4
	spray.emitting = fx
	puffs.emitting = fx or (s.mode in [4, 5] and s.wiping)
	stream.emitting = s.unloading
	tool_root.visible = holding
	glider.visible = s.gliding
	pack.visible = s.pack and s.mode < 4
	if pack.visible:   # 등에 멘다. 몸 모델은 앞이 +Z
		pack.global_transform = body.global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, Vector3(0, 1.10, -0.27))
		for i in 2:
			_flames[i].visible = s.jet and s.thrust > 0.05
			_flames[i].scale = Vector3(1.0, s.thrust * randf_range(0.8, 1.25), 1.0)
	radio.visible = s.radio and s.mode != 3
	if radio.visible:
		radio.global_transform = body.global_transform.orthonormalized() * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.31, 0.86, 0.02))
	var gr: Dictionary = ik.grips["R"]
	var gl: Dictionary = ik.grips["L"]
	var want := 1.0
	if s.mode in [4, 5]:
		if s.unloading and s.mode == 5:   # 비행선 바닥에서 트럭으로 호스를 내린다
			_pour(s.ship + Vector3(0, -0.6, 0), world.truck.global_transform * Vector3(0.0, 2.35, -3.5))
		if wheel:
			gr["at"] = wheel.global_transform * Vector3(0.18, 0.0, 0.0)
			gl["at"] = wheel.global_transform * Vector3(-0.18, 0.0, 0.0)
			gr["along"] = -wheel.global_basis.z
			gl["along"] = -wheel.global_basis.z
	elif s.gliding:
		glider.global_transform = Transform3D(Basis(Vector3.UP, s.yaw), s.pos + Vector3(0, 1.55, 0))
		gr["at"] = glider.global_transform * Vector3(0.30, -0.24, -0.62)
		gl["at"] = glider.global_transform * Vector3(-0.30, -0.24, -0.62)
		gr["along"] = -glider.global_basis.x
		gl["along"] = glider.global_basis.x
	elif s.unloading:   # 통 호스를 트럭으로 겨눈다
		var tank: Vector3 = world.truck.global_transform * Vector3(0.0, 2.35, -3.5)
		var hr0: Vector3 = cx * Vector3(0.17, -0.36, -0.42)
		var aim := (tank - hr0).normalized()
		gr["at"] = hr0
		gr["along"] = aim
		gl["at"] = hr0 + aim * 0.20 - cx.basis.x * 0.08
		gl["along"] = aim
		_pour(hr0 + aim * 0.42, tank)
	elif holding and s.mode != 3:
		_hold(dt, cx, r, gr, gl)
	else:
		want = 0.0
		_k = 0.0
	if s.mode == 3:
		tool_root.visible = false
	_w = move_toward(_w, want, dt * 7.0)
	gr["w"] = _w
	gl["w"] = _w

func _pour(from: Vector3, tank: Vector3) -> void:   # 모래 줄기
	stream.global_position = from
	var pm: ParticleProcessMaterial = stream.process_material
	var d: float = tank.distance_to(from)
	pm.direction = (tank - from).normalized() + Vector3(0, 0.18, 0)
	pm.initial_velocity_min = d / 0.45
	pm.initial_velocity_max = d / 0.45 * 1.08

func _hold(dt: float, cx: Transform3D, r: float, gr: Dictionary, gl: Dictionary) -> void:
	var sway := Vector3(cos(s.bob * 0.5) * 0.012, sin(s.bob) * 0.010, 0.0)
	var far: bool = s.mode == 0 and (s.pos.z * s.side > FZ + 5.5 or s.pos.z * s.side < FZ or Game.end_dist(s.pos.x) < -4.0)
	_low = lerpf(_low, 1.0 if far else 0.0, min(1.0, dt * 6.0))
	var rest: Vector3 = cx * (Vector3(0.26, 0.10, -1.35).lerp(Vector3(0.78, -0.62, -1.12), _low) + sway)
	var touch: bool = s.touch and s.mode != 2
	_k = move_toward(_k, 1.0 if touch else 0.0, dt * 6.0)
	var k: float = smoothstep(0.0, 1.0, _k)
	var goal := Vector3(s.ring.x, s.ring.y, s.side * (FZ + 0.13))
	if touch:
		var vx: float = s.side * (goal.x - _at.x) / maxf(dt, 0.001)
		_tilt = lerpf(_tilt, clampf(-vx * 0.06, -0.5, 0.5) if s.tool < 3 else 0.0, min(1.0, dt * 8.0))
		_at = goal if _k < 0.1 else _at.lerp(goal, min(1.0, dt * 26.0))
	var small: float = min(1.0, 0.42 / r) * lerpf(1.0, 0.72, _low)   # 들고 있을 때는 접은 크기
	var head: Vector3 = rest.lerp(_at, k)
	var hb: Basis = Basis(cx.basis.get_rotation_quaternion().slerp(Quaternion(Vector3.UP, 0.0 if s.side > 0 else PI) * Quaternion(Vector3.BACK, _tilt), k))
	if s.mode == 2:   # 부츠: 도구를 발 앞 유리에 대고 민다
		var fw := Vector3(cos(s.heading), sin(s.heading), 0.0)
		head = Vector3(s.wall.x, s.wall.y, s.side * (FZ + 0.13)) + fw * (1.5 + r * 0.72)
		small = 1.0
		k = 1.0
		hb = Basis(Vector3(sin(s.heading), -cos(s.heading), 0) * s.side, Vector3(cos(s.heading), sin(s.heading), 0), Vector3(0, 0, s.side))
	tool_head.global_transform = Transform3D(hb * Basis.from_scale(Vector3.ONE * lerpf(small, 1.0, k)), head)
	for c in tool_head.get_children():
		if c.name.begins_with("Spin") and s.wiping:
			c.rotate_object_local(Vector3.UP, dt * 14.0)
		if c.name == "Spray":
			c.visible = s.wiping
	# 두 손: 팔 길이 안에서 봉을 넓게 잡는다
	var hr: Vector3 = cx * (Vector3(0.23, -0.30, -0.44).lerp(Vector3(0.25, -0.42, -0.44), _low) + sway)
	var tip: Vector3 = head + hb * Vector3(0, -0.05, 0.85 if s.tool == 3 else 0.16) * lerpf(small, 1.0, k)
	var ax := (tip - hr).normalized()
	var tail: Vector3 = hr - ax * 0.34
	tool_pole.global_transform = Transform3D(world.lk._basis_y(ax) * Basis.from_scale(Vector3(1.0, tip.distance_to(tail), 1.0)), (tip + tail) * 0.5)
	gr["at"] = hr
	gr["along"] = ax
	gl["at"] = hr + ax * min(0.27, tip.distance_to(hr) * 0.5)
	gl["along"] = ax
	spray.global_position = head
	puffs.global_position = head + Vector3(0, 0, 0.2 * s.side)
	spray.rotation.y = 0.0 if s.side > 0 else PI
	puffs.rotation.y = spray.rotation.y
