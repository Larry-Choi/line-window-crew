extends SkeletonModifier3D
## 작업 로봇의 두 팔을 봉·운전대에 갖다 대는 IK. 애니메이션이 끝난 뒤에 팔과 손가락만 덮어쓴다.
## 내 몸, 유리에 비친 몸, 동료 아바타가 전부 이 자세를 쓴다.

# 팔마다: at = 주먹이 감쌀 점(월드), along = 쥔 봉의 방향(월드, 엄지 쪽이 +), w = 세기
var grips := {"R": {"at": Vector3.ZERO, "along": Vector3.UP, "w": 0.0}, "L": {"at": Vector3.ZERO, "along": Vector3.UP, "w": 0.0}}
var head_pitch := 0.0
var head_yaw := 0.0
var lean := 0.0
var twist := 0.0              # 허리 비틀기: +면 왼 어깨가 앞으로
var _b := {}

func _find(sk: Skeleton3D, n: String) -> int:
	for v in [n, n.replace(".", "_")]:
		var i := sk.find_bone(v)
		if i >= 0:
			return i
	return -1

func _setup(sk: Skeleton3D) -> void:
	for s in ["R", "L"]:
		var d := {"up": _find(sk, "UpperArm." + s), "lo": _find(sk, "LowerArm." + s), "roots": [], "fingers": []}
		for n in ["Palm1.", "Palm2.", "Palm3.", "Thumb."]:
			d["roots"].append(_find(sk, n + s))
		for n in ["Index.", "Index2.", "Middle1.", "Middle2.", "Ring1.", "Ring2.", "Thumb2."]:
			d["fingers"].append(_find(sk, n + s))
		var g := func(n: String) -> Transform3D: return sk.get_bone_global_rest(_find(sk, n + s))
		var lo: Transform3D = sk.get_bone_global_rest(d["lo"])
		var inv := lo.affine_inverse()
		var wrist: Vector3 = (g.call("Palm1.").origin + g.call("Palm2.").origin + g.call("Palm3.").origin) / 3.0
		var a: Vector3 = g.call("Middle1.").origin
		var b: Vector3 = g.call("Middle2.").origin
		var fist: Vector3 = (a + b + wrist * 0.35) / 2.35
		var axis: Vector3 = (g.call("Index.").origin - g.call("Ring1.").origin).normalized()   # 새끼 → 검지: 봉이 지나는 축
		d["wrist"] = inv * wrist
		d["fist"] = inv * fist
		d["axis"] = (inv.basis * axis).normalized()
		d["l1"] = sk.get_bone_global_rest(d["up"]).origin.distance_to(lo.origin)
		d["l2"] = lo.origin.distance_to(wrist)
		_b[s] = d
	_b["head"] = _find(sk, "Head")
	_b["neck"] = _find(sk, "Neck")
	_b["abdomen"] = _find(sk, "Abdomen")

func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _b.is_empty():
		_setup(sk)
	var inv := sk.global_transform.affine_inverse()
	var right := (inv.basis * (sk.global_basis.x)).normalized()
	var up := (inv.basis * sk.global_basis.z).normalized()   # 모델은 Z가 위로 저장돼 있다
	if abs(lean) > 0.001:
		_turn(sk, _b["abdomen"], right, lean)
	if abs(twist) > 0.001:
		_turn(sk, _b["abdomen"], up, -twist)
		_turn(sk, _b["neck"], up, twist)
	if abs(head_pitch) > 0.001 or abs(head_yaw) > 0.001:
		_turn(sk, _b["head"], up, head_yaw)
		_turn(sk, _b["head"], (Basis(up, head_yaw) * right), -head_pitch)
	for s in ["R", "L"]:
		if grips[s]["w"] > 0.001:
			_solve(sk, _b[s], grips[s], inv, 1.0 if s == "R" else -1.0)

func _turn(sk: Skeleton3D, i: int, axis: Vector3, a: float) -> void:
	var t := sk.get_bone_global_pose(i)
	t.basis = Basis(axis.normalized(), a) * t.basis
	sk.set_bone_global_pose(i, t)

func _aim(b: Basis, d: Vector3) -> Basis:   # 뼈의 Y축을 d로 최단 회전
	var y := b.y.normalized()
	if y.dot(d) < -0.9999:
		return Basis(b.x.normalized(), PI) * b
	return Basis(Quaternion(y, d)) * b

func _solve(sk: Skeleton3D, d: Dictionary, g: Dictionary, inv: Transform3D, side: float) -> void:
	var up0 := sk.get_bone_global_pose(d["up"])
	var lo0 := sk.get_bone_global_pose(d["lo"])
	var S := up0.origin
	var C: Vector3 = inv * (g["at"] as Vector3)
	var A: Vector3 = (inv.basis * (g["along"] as Vector3)).normalized()
	var gb := sk.global_basis
	# 팔꿈치는 바깥 아래로 뺀다
	var hint: Vector3 = (inv.basis * (gb.x.normalized() * -side * 0.75 - gb.z.normalized() * 0.65 - (-gb.y.normalized()) * 0.35)).normalized()
	var T := C
	var ub := up0.basis
	var lb := lo0.basis
	var E := Vector3.ZERO
	var W := Vector3.ZERO
	var F := Vector3.UP
	var wrot := Basis.IDENTITY
	var l1: float = d["l1"]
	var l2: float = d["l2"]
	for it in 4:
		var v := T - S
		var dist := clampf(v.length(), abs(l1 - l2) * 1.02, (l1 + l2) * 0.998)
		var dir := v.normalized()
		var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
		var h := (hint - dir * hint.dot(dir)).normalized()
		E = S + dir * (l1 * ca) + h * (l1 * sqrt(1.0 - ca * ca))
		W = S + dir * dist
		F = (W - E).normalized()
		ub = _aim(up0.basis, (E - S).normalized())
		lb = _aim(lo0.basis, F)
		# 손목 방향이 뼈 Y축과 살짝 다르므로 실제 손목 위치로 한 번 더 맞춘다
		var wl: Vector3 = (lb.orthonormalized() * (d["wrist"] as Vector3)).normalized()
		lb = Basis(Quaternion(wl, F)) * lb
		# 팔을 비틀어 쥐는 축을 봉에 맞춘다
		var ax: Vector3 = (lb.orthonormalized() * (d["axis"] as Vector3))
		var p1 := (ax - F * ax.dot(F))
		var p2 := (A - F * A.dot(F))
		if p1.length() > 0.01 and p2.length() > 0.05:
			lb = Basis(F, p1.normalized().signed_angle_to(p2.normalized(), F)) * lb
		ax = (lb.orthonormalized() * (d["axis"] as Vector3)).normalized()
		var q := Quaternion(ax, A)
		var an := q.get_angle()
		wrot = Basis(q.get_axis().normalized(), minf(an, 1.05)) if an > 0.001 else Basis.IDENTITY
		var fist: Vector3 = W + wrot * (lb.orthonormalized() * ((d["fist"] - d["wrist"]) as Vector3))
		T += (C - fist) * 0.9
	var w: float = g["w"]
	sk.set_bone_global_pose(d["up"], Transform3D(_mix(up0.basis, ub, w), S))
	var e2 := sk.get_bone_global_pose(d["lo"]).origin
	var lob := _mix(lo0.basis, lb, w)
	sk.set_bone_global_pose(d["lo"], Transform3D(lob, e2))
	var lt := Transform3D(lob, e2)
	var wp: Vector3 = lt * (d["wrist"] as Vector3)
	for i in d["roots"]:
		var rt: Transform3D = lt * sk.get_bone_rest(i)
		var cur := sk.get_bone_global_pose(i)
		var o: Vector3 = wp + wrot * (rt.origin - wp)
		var bb: Basis = wrot * rt.basis
		if w < 0.999:
			o = cur.origin.lerp(o, w)
			bb = _mix(cur.basis, bb, w)
		sk.set_bone_global_pose(i, Transform3D(bb, o))
	for i in d["fingers"]:
		sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(sk.get_bone_rest(i).basis.get_rotation_quaternion(), w))

func _mix(a: Basis, b: Basis, w: float) -> Basis:
	if w >= 0.999:
		return b
	return Basis(a.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), w)) * Basis.from_scale(a.get_scale())
