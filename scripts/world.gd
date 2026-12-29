extends Node3D
## 월드: 두 장벽, 사막, 지표면 건물, 창문 안 연구실, 곤돌라, 정산 트럭, 로봇 전선. 닦기 처리도 여기서 한다.
## 렌더 층: 1 = 유리에 비치는 것, 2 = 비치지 않는 것(장벽 자신, 도시, 이름표).

const FACADE := preload("res://shaders/facade.gdshader")
const GROUND := preload("res://shaders/ground.gdshader")
const SEA := preload("res://shaders/sea.gdshader")
const CITY := preload("res://shaders/city.gdshader")
const SKY := preload("res://shaders/sky.gdshader")
const OPENING := preload("res://shaders/opening.gdshader")
const Looks := preload("res://scripts/looks.gd")
const INK := Color(0.055, 0.075, 0.09)
const HIVIS := Color(0.90, 0.22, 0.04)
const FZ := 100.0
const TRUCK_Z := 111.3
const L_REFL := 1
const L_NOREFL := 2

var lk = Looks.new()
var font: Font
var font_bold: Font
var noise: Texture2D
var player: Node
var hud: Node
var env: Environment
var sun: DirectionalLight3D
var south_mat: ShaderMaterial
var north_mat: ShaderMaterial
var compat := false
var mirror_vp: SubViewport
var mirror_cam: Camera3D
var dunes: MeshInstance3D
var mountains: MeshInstance3D
var mull_v: MultiMeshInstance3D
var mull_h: MultiMeshInstance3D
var overlays := {}            # 닦는 중인 섹터 k → {node, tex, bits, n, mat, t}. 끝나면 잠깐 반짝이고 지도로 넘어간다
var smap_img: Image           # 끝낸 섹터 지도(셰이더와 미니맵이 함께 쓴다)
var smap: ImageTexture
var _smap_dirty := false
var _smap_t := 0.0
var _done_fx: Array = []      # 방금 끝나 반짝이는 섹터 [k, 남은 시간]
var crew: Node                # 로봇 작업조와 포탑
var city: Node3D              # 두 벽 사이의 도시와 통로, 상점가
var fog_k := 1.0              # 장면 연출이 안개를 걷는다
var _mull_at := Vector3(-1, -1, 0)
var side := 1                 # 카메라가 있는 쪽 벽
var _tex_dirty := {}
var _sec_quad: QuadMesh
var gondola: Node3D
var _gond := {}
var _cart := {}
var truck: Node3D
var _wheels: Array = []
var brush_ring: MeshInstance3D
var _ring_r := -1.0
var haze: GPUParticles3D
var sky: Node3D               # 비행선·열기구(airship.gd)
var mega: Node3D              # 초대형 장비(mega.gd)
var cine: Node3D              # 도입 영상·열차 등 장면(cine.gd)
var cats: Node3D              # 고양이(cats.gd)
var plaza: Node3D             # 낭비 광장(plaza.gd)
var radio: Node               # 라디오(radio.gd)
var title: Node               # 시작 화면(title.gd). 게임 중에는 없다
var ship_call = null          # 부른 비행선이 갈 곳
var _ship := {}
var hub_nodes: Array = []     # {data, label, pos, lights}
var window_nodes: Array = []  # {data, label}
var rooms := {}               # id → {origin, kiosk, exit, title}
var bots: Array = []
var fans: Array = []
var front_beacon: MeshInstance3D
var events: Node
var day: Node
var _sky: Sky
var _sky_mat: ShaderMaterial
var sfx: Node
var gondola_call = null       # 부르면 갈 곳 Vector2(x, 높이)
var cart_call = null          # 부르면 갈 곳 Vector2(x, z)
var _goff := 1.9
var cart: Node3D
var _cart_shape: CollisionShape3D
var _cart_prev := Vector2.ZERO
var roller: Node3D
var _roller_spin: Node3D
var _roller_arm: MeshInstance3D
var night := 0.0              # 0 낮, 1 한밤
var _caps: Array = []         # 날아가는 캡슐
var furnace_glow: OmniLight3D
var _glass_blocks: Array = []
var _save_t := 0.0

func _ready() -> void:
	_sec_quad = QuadMesh.new()
	_sec_quad.size = Vector2(Game.SEC, Game.SEC)
	font = load("res://assets/fonts/Pretendard-Regular.otf")
	font_bold = load("res://assets/fonts/Pretendard-Bold.otf")
	compat = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var img: Image = (load("res://assets/textures/noise.png") as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	img.generate_mipmaps()
	noise = ImageTexture.create_from_image(img)
	day = load("res://scripts/daynight.gd").new()
	day.world = self
	_build_env()
	_build_mirror()
	_build_ground()
	_build_walls()
	_build_hubs()
	_build_desert_props()
	_build_windows_and_rooms()
	_build_gondola()
	_build_truck()
	_build_cart()
	_build_misc()
	_rebuild_smap()
	for k in Game.partial:
		_ensure_overlay(k, Game.partial[k])
	Game.column_passed.connect(_on_column_passed)
	Game.upgraded.connect(_on_upgraded)
	Game.shifted.connect(func():
		rebuild()
		Net.resync()
		Net.say("새 교대+ %d번째. 유리가 다시 더러워졌습니다. 단가는 %.1f배" % [Game.shift, 1.0 + 0.5 * Game.shift], true, "open"))
	Net.world = self
	Game.sector_done.connect(_on_sector_done)
	Game.hub_opened.connect(func(h):
		if not h.has("side"):
			Game.toast.emit("%s 문 열었습니다 (%d m 지점)" % [h["name"], int(h["x"])] + (". 이제 의뢰가 들어옵니다" if h["id"] == "office" else ""), true))
	player = load("res://scripts/player.gd").new()
	player.world = self
	add_child(player)
	events = load("res://scripts/events.gd").new()
	events.world = self
	add_child(events)
	crew = load("res://scripts/robots.gd").new()
	crew.world = self
	add_child(crew)
	city = load("res://scripts/city.gd").new()
	city.world = self
	add_child(city)
	sky = load("res://scripts/airship.gd").new()
	sky.world = self
	add_child(sky)
	_ship = sky.make(Game.suit)
	add_child(_ship["node"])
	add_child(_ship["boom"])
	marker(_ship["node"], "비행선", Vector3(0.0, 3.6, 0.0)).name = "Tag"
	sfx = load("res://scripts/sfx.gd").new()
	sfx.world = self
	radio = load("res://scripts/radio.gd").new()
	radio.world = self
	add_child(radio)
	var mus: Node = load("res://scripts/music.gd").new()
	mus.world = self
	add_child(mus)
	add_child(sfx)
	day.sky_mat = _sky_mat
	add_child(day)
	day.apply()
	hud = load("res://scripts/hud.gd").new()
	hud.world = self
	hud.player = player
	add_child(hud)
	mega = load("res://scripts/mega.gd").new()
	mega.world = self
	add_child(mega)
	cine = load("res://scripts/cine.gd").new()
	cine.world = self
	add_child(cine)
	cats = load("res://scripts/cats.gd").new()
	cats.world = self
	add_child(cats)
	plaza = load("res://scripts/plaza.gd").new()
	plaza.world = self
	add_child(plaza)
	apply_opts()
	title = load("res://scripts/title.gd").new()
	title.world = self
	add_child(title)
	if (OS.get_cmdline_user_args().has("--autotest") or OS.get_cmdline_user_args().has("--probe")) and ResourceLoader.exists("res://scripts/dev_autotest.gd"):
		var t: Node = load("res://scripts/dev_autotest.gd").new()
		t.world = self
		add_child(t)
	else:
		apply_window()
		title.open()

# ── 시작 화면과 끝내기 ──
func start_pos() -> Vector3:   # 이어 할 때 서는 곳: 트럭 앞
	return Vector3(clampf(Game.truck_x - 5.0, Game.X0 + 3.0, Game.X1 - 3.0), 0.1, Game.truck_side * (FZ + 4.0)) if Game.cleaned > 1.0 else Game.START

func to_title() -> void:
	hud.close_all()
	mega.flush()
	if Net.active or Net.joining:
		Net.leave()
	Game.save_game()
	title.open()

func quit_game() -> void:
	mega.flush()
	if Net.active or Net.joining:
		Net.leave()
	Game.save_game()
	Game.save_settings()
	get_tree().quit()

func after_intro() -> void:   # 도입 영상 뒤의 첫 안내
	Game.toast.emit("왼쪽 버튼을 누른 채 유리를 문지르세요. 통이 차면 트럭 옆에서 E로 비웁니다", false)
	Game.toast.emit("H: 도움말 · Tab: 구역 지도 · Esc: 메뉴와 설정", false)

func replay_intro() -> void:
	var tod: float = Game.tod
	var at: Vector3 = player.global_position
	var yaw: float = player.yaw
	if Net.active or player.mode != 0 or player.jet:
		Game.toast.emit("혼자 땅에 서 있을 때 볼 수 있습니다", false)
		return
	cine.intro(func():
		Game.tod = tod
		player.global_position = at
		player.yaw = yaw
		player.look_down = 0.0
		player.pitch = 0.0
		hud.fade())

# ── 설정 적용 ──
var _bg := false               # 다른 창을 보고 있다

func apply_opts() -> void:
	var o: Dictionary = Game.opt
	var vp := get_viewport()
	vp.scaling_3d_scale = clampf(o["scale"], 0.4, 1.0)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if o["scale"] < 0.99 and not compat else Viewport.SCALING_3D_MODE_BILINEAR
	Engine.max_fps = int(o["fps"])
	get_tree().root.content_scale_factor = clampf(o["ui"], 0.7, 1.6)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, o["master"])))
	AudioServer.set_bus_mute(0, _bg and o["mute_bg"])
	if player.cam:
		player.capture(not player.shop_open and not player.frozen)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if o["vsync"] else DisplayServer.VSYNC_DISABLED)
		apply_window()
	apply_quality()

var _win := 0
func apply_window() -> void:
	var w: int = int(Game.opt["window"])
	if w == _win or DisplayServer.get_name() == "headless":
		return
	_win = w
	DisplayServer.window_set_mode([DisplayServer.WINDOW_MODE_WINDOWED, DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN][clampi(w, 0, 2)])

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_bg = what == NOTIFICATION_APPLICATION_FOCUS_OUT
		AudioServer.set_bus_mute(0, _bg and Game.opt["mute_bg"])

# 화면이 따라다닐 자리: 평소에는 사람, 장면을 보여 줄 때는 그 장면의 초점
func focus() -> Vector3:
	return cine.focus if cine and cine.on() else player.feet()

# ── 만들기 도우미 ──
func collider(parent: Node3D, size: Vector3, pos: Vector3) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	sb.position = pos
	sb.add_child(cs)
	parent.add_child(sb)

func big_box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, layer := L_REFL) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.layers = layer
	parent.add_child(mi)
	return mi

func shader_mat(sh: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("noise_tex", noise)
	return m

func facade_mat(sd := 1) -> ShaderMaterial:
	var m := shader_mat(FACADE)
	m.set_shader_parameter("refl", mirror_vp.get_texture())
	m.set_shader_parameter("planar", true)
	m.set_shader_parameter("refl_srgb", false)
	m.set_shader_parameter("face_s", float(sd))
	m.set_shader_parameter("night", night)
	day.glows.append([m, "night"])
	return m

# 화면에서 크기가 일정한 안내 이름표
func marker(parent: Node3D, text: String, pos: Vector3) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font_bold
	l.font_size = 56
	l.pixel_size = 0.0006
	l.fixed_size = true
	l.outline_size = 16
	l.outline_modulate = Color(INK, 0.85)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = pos
	l.layers = 8
	parent.add_child(l)
	return l

# 간판 글씨(붙박이)
func sign_text(parent: Node3D, text: String, pos: Vector3, yaw: float, px: float, col := Color.WHITE) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font_bold
	l.font_size = 128
	l.pixel_size = px
	l.outline_size = 0
	l.modulate = col * 1.6
	l.position = pos
	l.rotation_degrees.y = yaw
	l.double_sided = false
	parent.add_child(l)
	return l

# ── 환경 ──
func _make_env(main: bool) -> Environment:
	var e := Environment.new()
	if _sky == null:   # 본 카메라와 거울 카메라가 하늘 하나를 나눠 쓴다
		_sky_mat = shader_mat(SKY)
		_sky = Sky.new()
		_sky.sky_material = _sky_mat
		_sky.radiance_size = Sky.RADIANCE_SIZE_256
		_sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	e.background_mode = Environment.BG_SKY
	e.sky = _sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_sky_contribution = 0.55
	e.ambient_light_color = Color(0.95, 0.84, 0.72)
	e.ambient_light_energy = 0.75
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.fog_enabled = true
	e.fog_light_color = Color(0.80, 0.66, 0.50)
	e.fog_light_energy = 0.95
	e.fog_density = 0.00022
	e.fog_aerial_perspective = 0.35
	e.fog_sun_scatter = 0.18
	e.fog_sky_affect = 0.0
	if main:
		e.tonemap_mode = Environment.TONE_MAPPER_AGX
		e.tonemap_exposure = 1.10
		e.ssao_enabled = true
		e.ssao_radius = 1.6
		e.ssao_intensity = 2.2
		e.glow_enabled = true
		e.glow_intensity = 0.30
		e.glow_bloom = 0.0
		e.glow_hdr_threshold = 1.35
		e.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
		e.adjustment_enabled = true
		e.adjustment_contrast = 1.16
		e.adjustment_saturation = 1.20
	else:
		e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	return e

func _build_env() -> void:
	env = _make_env(true)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34.0, 38.0, 0.0)
	sun.light_color = Color(1.0, 0.86, 0.68)
	sun.light_energy = 1.75
	sun.light_angular_distance = 0.5
	sun.shadow_enabled = true
	sun.shadow_blur = 1.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 420.0
	sun.directional_shadow_split_1 = 0.05
	sun.directional_shadow_split_2 = 0.15
	sun.directional_shadow_split_3 = 0.40
	add_child(sun)

# 남쪽 유리면에 비칠 풍경을 찍는 카메라. 벽면을 기준으로 본 카메라를 뒤집어 놓는다
func _build_mirror() -> void:
	mirror_vp = SubViewport.new()
	mirror_vp.size = Vector2i(960, 540)
	mirror_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	mirror_vp.use_hdr_2d = not compat
	mirror_vp.audio_listener_enable_3d = false
	add_child(mirror_vp)
	mirror_cam = Camera3D.new()
	mirror_cam.cull_mask = L_REFL | 4   # 4 = 내 머리(본 카메라에는 안 보인다)
	mirror_cam.environment = _make_env(false)
	mirror_vp.add_child(mirror_cam)

func _update_mirror() -> void:
	var c := get_viewport().get_camera_3d()
	var on: bool = c != null and player.mode != 3 and abs(c.global_position.z) > FZ
	mirror_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if not on:
		return
	var win := get_viewport().get_visible_rect().size
	var px := Vector2(get_window().size) * (0.75 if Game.quality > 0 else 0.4)
	var want := Vector2i(maxi(64, int(px.y * win.x / win.y)), maxi(64, int(px.y)))
	if (mirror_vp.size - want).length() > 2.0:
		mirror_vp.size = want
	var b := c.global_basis
	var o := c.global_position
	mirror_cam.global_transform = Transform3D(Basis(Vector3(-b.x.x, -b.x.y, b.x.z), Vector3(b.y.x, b.y.y, -b.y.z), Vector3(b.z.x, b.z.y, -b.z.z)), Vector3(o.x, o.y, 2.0 * FZ * signf(o.z) - o.z))
	mirror_cam.fov = c.fov
	mirror_cam.near = c.near
	mirror_cam.far = c.far

func apply_quality() -> void:
	var hi: bool = Game.quality > 0
	env.ssao_enabled = hi
	env.ssil_enabled = false
	sun.directional_shadow_max_distance = 420.0 if hi else 160.0
	get_viewport().msaa_3d = Viewport.MSAA_4X if hi else Viewport.MSAA_DISABLED
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	mirror_vp.msaa_3d = Viewport.MSAA_2X if hi else Viewport.MSAA_DISABLED
	haze.visible = hi

# ── 땅 ──
func _build_ground() -> void:
	var pads := PackedVector3Array()
	for h in Game.HUBS:
		pads.append(Vector3(h["x"], h.get("side", 1) * (FZ + 30.0), 15.0))
	var gm := shader_mat(GROUND)
	gm.set_shader_parameter("pads", pads)
	dunes = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2800.0, 2400.0)
	pm.subdivide_width = 349
	pm.subdivide_depth = 299
	dunes.mesh = pm
	dunes.material_override = gm
	dunes.extra_cull_margin = 60.0
	dunes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dunes)
	var fm := shader_mat(GROUND)
	fm.set_shader_parameter("pads", pads)
	fm.set_shader_parameter("displaced", false)
	var far := MeshInstance3D.new()
	var fp := PlaneMesh.new()
	fp.size = Vector2(300000.0, 60000.0)
	far.mesh = fp
	far.material_override = fm
	far.position = Vector3(Game.X0 + 150000.0 - 40.0, -0.9, 0.0)
	add_child(far)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	sb.add_child(cs)
	add_child(sb)
	var sea := MeshInstance3D.new()
	var sp := PlaneMesh.new()
	sp.size = Vector2(160000.0, 220000.0)
	sea.mesh = sp
	sea.material_override = shader_mat(SEA)
	sea.position = Vector3(Game.X0 - 80046.0, -0.75, 0.0)
	add_child(sea)
	_build_mountains()

func _build_mountains() -> void:
	var fn := FastNoiseLite.new()
	fn.seed = 11
	fn.frequency = 0.00042
	fn.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	fn.fractal_octaves = 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 220
	var nz := 22
	for side in [1.0, -1.0]:
		var base := nx * nz if side < 0.0 else 0
		for j in nz:
			for i in nx:
				var u := float(i) / (nx - 1)
				var v := float(j) / (nz - 1)
				var x := lerpf(-15000.0, 15000.0, u)
				var z: float = side * lerpf(4300.0, 9000.0, v)
				var r: float = max(0.0, fn.get_noise_2d(x, z) * 0.6 + 0.42)
				var h: float = pow(r, 1.7) * 1150.0 * smoothstep(0.0, 0.30, v) * smoothstep(0.0, 0.05, u) * (1.0 - smoothstep(0.92, 1.0, u))
				st.set_color(Color(0.42, 0.25, 0.17).lerp(Color(0.60, 0.42, 0.29), clampf(h / 800.0 + fn.get_noise_2d(x * 5.0, z * 5.0) * 0.25, 0.0, 1.0)))
				st.add_vertex(Vector3(x, h - 14.0, z))
		for j in nz - 1:
			for i in nx - 1:
				var a := base + j * nx + i
				var q := [a, a + 1, a + nx, a + 1, a + nx + 1, a + nx]
				if side < 0.0:
					q.reverse()
				for id in q:
					st.add_index(id)
	st.generate_normals()
	mountains = MeshInstance3D.new()
	mountains.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mountains.material_override = m
	mountains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mountains)

# ── 두 장벽 ──
func _build_walls() -> void:
	smap_img = Image.create(1000, 1700, false, Image.FORMAT_L8)
	smap = ImageTexture.create_from_image(smap_img)
	south_mat = facade_mat(1)
	north_mat = facade_mat(-1)
	for m in [south_mat, north_mat]:
		m.set_shader_parameter("smap", smap)
		m.set_shader_parameter("use_smap", true)
	var cz := FZ - Game.WALL_T * 0.5
	var cap := lk.pbr(Color(0.14, 0.12, 0.10), 0.38, 0.8)
	var strip := lk.pbr(Color(1.0, 0.72, 0.40), 0.4, 0.0, 3.0)
	var inner := shader_mat(CITY)
	day.glows.append([inner, "night"])
	for s in [1.0, -1.0]:
		var w := MeshInstance3D.new()
		w.mesh = _holed_plane(FZ * s, s, Game.WALL_H)
		w.material_override = south_mat if s > 0.0 else north_mat
		w.layers = L_NOREFL
		add_child(w)
		var top := Game.WALL_H - Game.SEC
		collider(self, Vector3(Game.LINE_LEN, top, Game.WALL_T), Vector3(0.0, Game.SEC + top * 0.5, cz * s))
		for seg in wall_segments():
			collider(self, Vector3(seg.y - seg.x, Game.SEC, Game.WALL_T), Vector3((seg.x + seg.y) * 0.5, Game.SEC * 0.5, cz * s))
		big_box(self, Vector3(Game.LINE_LEN, 2.4, Game.WALL_T + 1.6), Vector3(0.0, Game.WALL_H + 1.2, cz * s), cap, L_NOREFL)
		# 양쪽 끝 마감과 불빛
		for e in [-1.0, 1.0]:
			var ex: float = e * Game.X1
			big_box(self, Vector3(1.6, Game.WALL_H + 2.4, Game.WALL_T + 1.0), Vector3(ex + e * 0.8, Game.WALL_H * 0.5 + 1.2, cz * s), cap, L_NOREFL)
			for z in [-9.0, 9.0]:
				big_box(self, Vector3(0.12, Game.WALL_H - 8.0, 0.35), Vector3(ex + e * 1.66, Game.WALL_H * 0.5, cz * s + z), strip, L_NOREFL)
			for i in 33:
				big_box(self, Vector3(0.3, 0.5, Game.WALL_T - 5.0), Vector3(ex + e * 1.7, 15.0 * i + 10.0, cz * s), lk.pbr(Color(0.30, 0.25, 0.20), 0.5, 0.7), L_NOREFL)
		# 안쪽 면: 테라스 도시
		var iz: float = (FZ - Game.WALL_T) * s
		var iw := MeshInstance3D.new()
		iw.mesh = _holed_plane(iz - s * 0.4, -s, Game.WALL_H - 1.0)
		iw.material_override = inner
		iw.layers = L_NOREFL
		add_child(iw)
	# 가까운 곳에만 놓는 진짜 창틀
	var mm := lk.pbr(Color(0.20, 0.165, 0.13), 0.5, 0.55)
	mull_v = _multi(Vector3(0.075, Game.WALL_H, 0.11), 81, mm)
	mull_h = _multi(Vector3(200.0, 0.075, 0.12), 53, mm)
	for i in 81:
		mull_v.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3((i - 40) * 2.5, Game.WALL_H * 0.5, 0.0)))
	for i in 49:
		mull_h.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(0.0, (i - 24) * 2.5, 0.0)))
	# 벽 아래 턱: 통로 앞에서 끊긴다
	var sill := _multi(Vector3.ONE, 2 * (Game.GATE_N + 1), lk.pbr(Color(0.42, 0.38, 0.33), 0.85))
	var n := 0
	for sd in [1.0, -1.0]:
		for seg in wall_segments():
			sill.multimesh.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(seg.y - seg.x, 0.35, 0.5)), Vector3((seg.x + seg.y) * 0.5, 0.1, sd * (FZ + 0.2))))
			n += 1

# 벽 아래쪽(높이 10 m까지)이 막혀 있는 구간들: 통로 사이사이
func wall_segments() -> Array:
	var out: Array = []
	var a := Game.X0
	for g in Game.GATE_N:
		out.append(Vector2(a, Game.gate_x(g) - 5.0))
		a = Game.gate_x(g) + 5.0
	out.append(Vector2(a, Game.X1))
	return out

# 통로가 뚫린 벽면 한 장. 위쪽은 통짜, 아래 10 m는 구간마다. 셰이더가 월드 좌표로 그려 이음매가 없다
func _holed_plane(z: float, face: float, y1: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quads: Array = [Rect2(Game.X0, Game.SEC, Game.LINE_LEN, y1 - Game.SEC)]
	for seg in wall_segments():
		quads.append(Rect2(seg.x, 0.0, seg.y - seg.x, Game.SEC + 0.02))
	for q in quads:
		var c := [Vector3(q.position.x, q.position.y, z), Vector3(q.end.x, q.position.y, z), Vector3(q.end.x, q.end.y, z), Vector3(q.position.x, q.end.y, z)]
		for t in ([0, 2, 1, 0, 3, 2] if face > 0.0 else [0, 1, 2, 0, 2, 3]):
			st.set_normal(Vector3(0, 0, face))
			st.set_uv(Vector2((c[t].x - q.position.x) / q.size.x, 1.0 - (c[t].y - q.position.y) / q.size.y))
			st.add_vertex(c[t])
	return st.commit()

func _multi(size: Vector3, n: int, m: Material) -> MultiMeshInstance3D:
	var mi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = size
	mm.mesh = bm
	mm.instance_count = n
	mi.multimesh = mm
	mi.material_override = m
	mi.layers = L_NOREFL
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 200.0
	add_child(mi)
	return mi

# ── 지표면 건물 ──
func _build_hubs() -> void:
	for h in Game.HUBS:
		var root := Node3D.new()
		var hs: int = h.get("side", 1)
		var pos := Vector3(h["x"], 0.0, hs * (FZ + 30.0))
		root.position = pos
		root.rotation.y = 0.0 if hs > 0 else PI
		add_child(root)
		var han: bool = h["id"] == "hangar"
		collider(root, Vector3(17.0, 9.0, 13.0) if han else Vector3(10.0, 10.0, 10.0), Vector3(0.0, 5.0, 0.0))
		var lights: Array = []
		match h.get("shop", h["id"]):
			"tools":
				lk.model("base/basemodule_A.gltf", root, Vector3.ZERO, 5.2, 180.0)
				lk.model("base/roofmodule_cargo_A.gltf", root, Vector3(0.6, 5.6, 0.8), 4.6, 200.0)
				for i in 4:
					lk.model("base/containers_%s.gltf" % ["A", "B", "C", "D"][i], root, Vector3(-8.6 + (i % 2) * 2.4, 0.0, -3.0 + (i / 2) * 2.6), 4.4, i * 8.0 - 10.0)
				lk.model("base/cargo_A_stacked.gltf", root, Vector3(9.0, 0.0, 2.0), 3.0, 12.0)
			"garage":
				lk.model("base/basemodule_garage.gltf", root, Vector3.ZERO, 5.4, 180.0)
				lk.model("base/roofmodule_base.gltf", root, Vector3(0.0, 5.8, 0.6), 5.0)
				lk.model("base/structure_tall.gltf", root, Vector3(11.5, 0.0, 1.0), 4.2, 15.0)
				lk.model("base/cargo_B_stacked.gltf", root, Vector3(-9.2, 0.0, 1.0), 2.8, -14.0)
				lk.model("base/spacetruck.gltf", root, Vector3(-8.6, 0.33, -5.2), 4.0, 210.0)
			"office":
				lk.model("base/basemodule_B.gltf", root, Vector3.ZERO, 5.2, 180.0)
				lk.model("base/roofmodule_solarpanels.gltf", root, Vector3(0.4, 5.6, 0.6), 4.8, 180.0)
				lk.model("base/structure_tall.gltf", root, Vector3(-9.6, 0.0, 2.0), 3.6, -20.0)
				lk.model("town/bench.gltf", root, Vector3(6.6, 0.0, -6.0), 5.0, 180.0)
				lk.model("town/car_hatchback.gltf", root, Vector3(9.4, 0.0, -2.0), 4.4, 24.0)
			"hangar":
				_build_hangar(root)
			"glass":
				lk.model("base/basemodule_C.gltf", root, Vector3.ZERO, 5.2, 180.0)
				_build_furnace(root)
			_:
				lk.model("base/basemodule_E.gltf", root, Vector3.ZERO, 5.2, 180.0)
				lk.model("base/landingpad_large.gltf", root, Vector3(14.5, 0.0, 5.0), 4.4, 0.0)
				lk.model("base/lander_A.gltf", root, Vector3(14.5, 2.2, 5.0), 3.4, 220.0)
				lk.model("base/cargodepot_A.gltf", root, Vector3(-12.5, 0.0, 4.0), 4.0, 165.0)
		# 간판: 기둥 둘, 판, 글씨
		var sg := Node3D.new()
		sg.position = Vector3(0.0, 0.0, -8.6 if han else -7.6)
		root.add_child(sg)
		for x in [-3.6, 3.6]:
			lk.rod(sg, Vector3(x, 0.0, 0.0), Vector3(x, 5.0, 0.0), 0.09, lk.pbr(Looks.STEEL, 0.35, 0.8))
		lk.box(sg, Vector3(8.0, 1.5, 0.22), Vector3(0.0, 4.6, 0.0), lk.pbr(INK, 0.5, 0.3), 0.05)
		lk.box(sg, Vector3(8.2, 0.10, 0.28), Vector3(0.0, 5.38, 0.0), lk.pbr(HIVIS, 0.4, 0.0, 1.6), 0.02)
		sign_text(sg, h["name"], Vector3(0.0, 4.6, -0.13), 180.0, 0.0072)
		for x in [-2.6, 2.6]:
			var ol := OmniLight3D.new()
			ol.position = Vector3(x, 3.4, -1.2)
			ol.light_color = Color(1.0, 0.78, 0.5)
			ol.light_energy = 1.6
			ol.omni_range = 7.0
			sg.add_child(ol)
			lights.append(ol)
		var l := marker(self, h["name"], pos + Vector3(0.0, 9.6, 0.0))
		hub_nodes.append({"data": h, "label": l, "pos": pos, "lights": lights})

# 비행 격납고: 둥근 지붕, 반쯤 열린 문, 계류탑
func _build_hangar(root: Node3D) -> void:
	var shell := lk.pbr(Color(0.80, 0.81, 0.80), 0.42, 0.25)
	var rib := lk.pbr(HIVIS, 0.42)
	var dk := lk.pbr(INK, 0.55, 0.2)
	var R := 8.2
	for i in 12:   # 지붕은 넓은 판을 둥글게 이어 붙인다
		var a := PI * (i + 0.5) / 12.0
		var p := lk.box(root, Vector3(R * PI / 12.0 + 0.12, 0.30, 13.0), Vector3(cos(a) * R, sin(a) * R * 0.98, 0.0), shell, 0.04)
		p.rotation.z = a - PI * 0.5
	for z in [-6.5, -2.2, 2.2, 6.5]:
		for i in 12:
			var a2 := PI * (i + 0.5) / 12.0
			var p2 := lk.box(root, Vector3(R * PI / 12.0 + 0.2, 0.42, 0.34), Vector3(cos(a2) * (R + 0.1), sin(a2) * (R + 0.1) * 0.98, z), rib if absf(z) > 5.0 else dk, 0.03)
			p2.rotation.z = a2 - PI * 0.5
	# 앞뒤 벽: 높이를 원에 맞춘 세로 판
	for i in 13:
		var x := -7.4 + i * 1.233
		var hh := sqrt(maxf(0.1, 7.95 * 7.95 - x * x)) * 0.97
		var open := absf(x) < 2.6
		lk.box(root, Vector3(1.20, hh, 0.18), Vector3(x, hh * 0.5, 5.9), shell, 0.02)
		if open:
			var gap := 4.6
			lk.box(root, Vector3(1.20, hh - gap, 0.18), Vector3(x, gap + (hh - gap) * 0.5, -5.9), shell, 0.02)
		else:
			lk.box(root, Vector3(1.20, hh, 0.18), Vector3(x, hh * 0.5, -5.9), shell if i % 2 == 0 else lk.pbr(Color(0.68, 0.70, 0.70), 0.42, 0.25), 0.02)
	lk.box(root, Vector3(6.4, 0.3, 0.4), Vector3(0, 4.6, -6.0), rib, 0.05)
	lk.box(root, Vector3(6.2, 4.5, 0.1), Vector3(0, 2.25, -5.2), lk.pbr(Color(1.0, 0.80, 0.52), 0.7, 0.0, 0.7), 0.0)
	# 문 안쪽에 걸린 제트팩들과 작업대
	for i in 3:
		var jp: Node3D = lk.jetpack()
		jp.position = Vector3(-1.9 + i * 1.9, 2.1, -5.6)
		jp.scale = Vector3.ONE * 2.3
		root.add_child(jp)
	lk.box(root, Vector3(5.6, 0.9, 0.7), Vector3(0, 0.45, -5.75), dk, 0.05)
	# 계류탑과 바람 자루
	var al := lk.pbr(Looks.STEEL, 0.32, 0.85)
	var m := Node3D.new()
	m.position = Vector3(-14.5, 0.0, -3.0)
	root.add_child(m)
	for q in [Vector3(-1.2, 0, -1.2), Vector3(1.2, 0, -1.2), Vector3(1.2, 0, 1.2), Vector3(-1.2, 0, 1.2)]:
		lk.rod(m, q, Vector3(q.x * 0.25, 11.0, q.z * 0.25), 0.09, al)
	for y in [2.5, 5.0, 7.5, 10.0]:
		var w: float = lerpf(2.4, 0.6, y / 11.0) + 0.1
		lk.box(m, Vector3(w, 0.10, w), Vector3(0, y, 0), rib, 0.02)
	lk.ball(m, 0.4, Vector3(0, 11.3, 0), lk.pbr(Color(1.0, 0.25, 0.12), 0.4, 0.0, 3.0))
	var sock := lk.pbr(Color(0.95, 0.45, 0.10), 0.8)
	lk.rod(root, Vector3(10.6, 0, -4.0), Vector3(10.6, 7.0, -4.0), 0.07, al)
	lk.cyl(root, 0.42, 2.4, Vector3(11.9, 6.7, -4.0), sock, Vector3(1.0, -0.12, 0.0), 0.20, 16)
	lk.bake(root)
	lk.model("base/containers_A.gltf", root, Vector3(11.5, 0.0, 2.0), 4.4, 20.0)
	lk.model("base/cargo_A_stacked.gltf", root, Vector3(10.4, 0.0, -1.2), 2.8, -12.0)

func _build_desert_props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for i in 24:
		var x := -26.0 + i * 15.5 + rng.randf_range(-2.0, 2.0)
		var clear := true
		for h in Game.HUBS:
			if h.get("side", 1) > 0 and abs(x - h["x"]) < 13.0:
				clear = false
		if absf(x - Game.CAT_HOME_POS.x) < 7.0 or absf(x - Game.BASE_ST_X) < 8.0 or absf(x - Game.st_x(Game.BASE_GATE)) < 8.0:   # 쉼터와 역 자리
			clear = false
		if clear:
			lk.palm(self, Vector3(x, 0.0, FZ + 20.5 + rng.randf() * 2.0), rng.randf_range(7.0, 11.5), i)
	for sd in [1.0, -1.0]:
		for i in 14:
			var sl := lk.model("town/streetlight.gltf", self, Vector3(4.0 + i * 34.0, 0.0, sd * (FZ + 18.4)), 6.4, 0.0)
			sl.rotation_degrees.y = 90.0 * sd
			var bulb := StandardMaterial3D.new()
			bulb.albedo_color = Color(1.0, 0.86, 0.62)
			bulb.emission_enabled = true
			bulb.emission = Color(1.0, 0.74, 0.40)
			day.bulbs.append(bulb)
			lk.ball(self, 0.16, Vector3(4.0 + i * 34.0, 5.72, sd * (FZ + 16.6)), bulb, Vector3(1.6, 0.5, 1.0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var lp := SpotLight3D.new()
			lp.position = Vector3(4.0 + i * 34.0, 5.6, sd * (FZ + 16.6))
			lp.rotation_degrees.x = -90.0
			lp.spot_range = 17.0
			lp.spot_angle = 62.0
			lp.spot_attenuation = 0.7
			lp.light_color = Color(1.0, 0.76, 0.46)
			lp.light_specular = 0.3
			add_child(lp)
			day.add_light(lp, 15.0)
	for i in 46:
		var x2 := rng.randf_range(-45.0, 900.0)
		var z2 := FZ + rng.randf_range(62.0, 420.0)
		var s := rng.randf_range(2.5, 6.0) * (1.0 + (z2 - FZ) / 160.0)
		var kinds := ["rocks_A", "rocks_B", "rock_A", "rock_B"]
		lk.model("base/%s.gltf" % kinds[i % 4], self, Vector3(x2, -0.35 * s * 0.4, z2), s, rng.randf() * 360.0)
	for i in 40:
		lk.model("base/rock_%s.gltf" % ("A" if i % 2 else "B"), self, Vector3(rng.randf_range(-40.0, 420.0), -0.06, FZ + rng.randf_range(23.0, 60.0)), rng.randf_range(0.5, 2.4), rng.randf() * 360.0)
	# 북쪽: 야자수 드문드문, 바위, 물탱크, 풍력 터빈. 하루 종일 벽 그늘이다
	for i in 16:
		var xn := -14.0 + i * 24.0 + rng.randf_range(-3.0, 3.0)
		if abs(xn - 40.0) > 13.0 and abs(xn - 84.0) > 13.0 and abs(xn - 128.0) > 13.0 and absf(xn - Game.BASE_ST_X) > 8.0 and absf(xn - Game.st_x(Game.BASE_GATE)) > 8.0:
			lk.palm(self, Vector3(xn, 0.0, -(FZ + 21.0 + rng.randf() * 2.0)), rng.randf_range(6.0, 9.0), 500 + i)
	for i in 34:
		var kn := ["rocks_A", "rocks_B", "rock_A", "rock_B"]
		var sn := rng.randf_range(2.0, 6.5)
		lk.model("base/%s.gltf" % kn[i % 4], self, Vector3(rng.randf_range(-40.0, 700.0), -0.14 * sn, -(FZ + rng.randf_range(46.0, 260.0))), sn, rng.randf() * 360.0)
	lk.model("town/watertower.gltf", self, Vector3(156.0, 0.0, -(FZ + 52.0)), 17.0, 0.0)
	for i in 6:
		var tn := lk.model("base/windturbine_tall.gltf", self, Vector3(20.0 + i * 120.0, 4.0, -(FZ + 300.0 + (i % 2) * 90.0)), 30.0, 180.0)
		var fn2 := tn.find_child("windturbine_tall_fan", true, false)
		if fn2:
			fans.append(fn2)
	# 서쪽 끝 도로 표지판
	for q in [[Vector3(Game.X0 - 9.0, 0.0, 119.0), -90.0, "북벽  ↖", "230 m"], [Vector3(Game.X0 - 9.0, 0.0, -119.0), -90.0, "남벽  ↗", "230 m"], [Vector3(Game.X1 + 9.0, 0.0, 119.0), 90.0, "↗  북벽", "230 m"], [Vector3(Game.X1 + 9.0, 0.0, -119.0), 90.0, "↖  남벽", "230 m"]]:
		var sg := Node3D.new()
		sg.position = q[0]
		sg.rotation_degrees.y = q[1]
		add_child(sg)
		for sx in [-1.5, 1.5]:
			lk.rod(sg, Vector3(sx, 0, 0), Vector3(sx, 3.6, 0), 0.06, lk.pbr(Looks.STEEL, 0.35, 0.8))
		for fc in [1.0, -1.0]:
			lk.box(sg, Vector3(3.8, 1.7, 0.10), Vector3(0, 3.1, 0.05 * fc), lk.pbr(Color(0.03, 0.26, 0.42), 0.5), 0.05)
			sign_text(sg, q[2], Vector3(0, 3.42, 0.12 * fc), 0.0 if fc > 0.0 else 180.0, 0.0044)
			sign_text(sg, q[3], Vector3(0, 2.72, 0.12 * fc), 0.0 if fc > 0.0 else 180.0, 0.0030, Color(1.0, 0.85, 0.5))
	# 태양광 단지와 풍력 터빈
	for ix in 9:
		for iz in 4:
			lk.model("base/solarpanel.gltf", self, Vector3(212.0 + ix * 9.5, 0.0, FZ + 38.0 + iz * 8.0), 8.0, 0.0)
	for i in 9:
		var t := lk.model("base/windturbine_tall.gltf", self, Vector3(-10.0 + i * 95.0, 4.0, FZ + 330.0 + (i % 3) * 70.0), 30.0, 0.0)
		var f := t.find_child("windturbine_tall_fan", true, false)
		if f:
			fans.append(f)
	lk.model("town/watertower.gltf", self, Vector3(132.0, 0.0, FZ + 50.0), 17.0, 0.0)
	lk.model("base/drill_structure.gltf", self, Vector3(172.0, 0.0, FZ + 66.0), 8.0, 25.0)

# ── 창문과 그 안의 방 ──
func _build_windows_and_rooms() -> void:
	var fr := lk.pbr(HIVIS, 0.4)
	var al := lk.pbr(Looks.STEEL, 0.32, 0.85)
	var dk := lk.pbr(INK, 0.45, 0.4)
	var idx := 0
	for w in Game.WINDOWS:
		var root := Node3D.new()
		root.position = Vector3(w["x"], w["y"], FZ)
		add_child(root)
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(3.0, 4.0)
		q.mesh = qm
		var om := ShaderMaterial.new()
		om.shader = OPENING
		q.material_override = om
		q.position = Vector3(0.0, 2.0, 0.125)
		q.layers = L_NOREFL
		root.add_child(q)
		lk.box(root, Vector3(3.7, 0.34, 0.5), Vector3(0.0, 4.15, 0.22), fr, 0.05)
		for x in [-1.67, 1.67]:
			lk.box(root, Vector3(0.34, 4.3, 0.5), Vector3(x, 2.0, 0.22), fr, 0.05)
			# 바깥으로 젖힌 유리문
			var leaf := lk.box(root, Vector3(1.4, 3.9, 0.06), Vector3(x + sign(x) * 0.62, 2.0, 0.72), lk.pbr(Color(0.10, 0.17, 0.20), 0.06, 0.6), 0.02)
			leaf.rotation_degrees.y = -62.0 * sign(x)
		# 발판과 난간
		lk.box(root, Vector3(4.2, 0.12, 1.25), Vector3(0.0, -0.10, 0.70), dk, 0.03)
		for x in [-1.9, 1.9]:
			lk.rod(root, Vector3(x, -0.1, 1.25), Vector3(x, -1.0, 0.1), 0.05, al)
			lk.rod(root, Vector3(x, -0.05, 1.28), Vector3(x, 0.95, 1.28), 0.03, al)
			lk.rod(root, Vector3(x, 0.95, 0.35), Vector3(x, 0.95, 1.28), 0.03, fr)
		# 차양과 간판
		lk.box(root, Vector3(4.6, 0.08, 1.5), Vector3(0.0, 4.75, 0.80), fr, 0.03).rotation_degrees.x = 14.0
		lk.box(root, Vector3(4.2, 0.72, 0.14), Vector3(0.0, 5.45, 0.25), dk, 0.03)
		sign_text(root, w["name"], Vector3(0.0, 5.45, 0.34), 0.0, 0.0036)
		var ol := OmniLight3D.new()
		ol.light_color = Color(1.0, 0.72, 0.42)
		ol.light_energy = 3.0
		ol.omni_range = 9.0
		ol.position = Vector3(0.0, 2.6, 1.6)
		root.add_child(ol)
		var l := marker(self, w["name"], Vector3(w["x"], w["y"] + 7.0, FZ + 0.6))
		window_nodes.append({"data": w, "label": l})
		_build_room(w, Vector3(w["x"], 0.3, 7000.0 + idx * 80.0))
		idx += 1

# 창문 안쪽 방. 실제로는 벽 속이지만 따로 떨어진 공간에 지어 두고 드나든다
func _build_room(w: Dictionary, o: Vector3) -> void:
	var root := Node3D.new()
	root.position = o
	add_child(root)
	var tile := lk.pbr(Color(0.27, 0.28, 0.30), 0.32, 0.1)
	var tile2 := lk.pbr(Color(0.32, 0.33, 0.35), 0.30, 0.1)
	var wall := lk.pbr(Color(0.62, 0.60, 0.57), 0.8)
	var panel := lk.pbr(Color(0.70, 0.68, 0.64), 0.6)
	var dk := lk.pbr(INK, 0.4, 0.4)
	var fr := lk.pbr(HIVIS, 0.45)
	var warm := lk.pbr(Color(1.0, 0.86, 0.66), 0.5, 0.0, 2.2)
	collider(root, Vector3(16.0, 0.4, 11.0), Vector3(0.0, -0.2, 0.0))
	collider(root, Vector3(16.0, 0.4, 11.0), Vector3(0.0, 5.0, 0.0))
	collider(root, Vector3(0.4, 5.0, 11.0), Vector3(-8.0, 2.5, 0.0))
	collider(root, Vector3(0.4, 5.0, 11.0), Vector3(8.0, 2.5, 0.0))
	collider(root, Vector3(16.0, 5.0, 0.4), Vector3(0.0, 2.5, -5.5))
	collider(root, Vector3(16.0, 5.0, 0.4), Vector3(0.0, 2.5, 5.5))
	collider(root, Vector3(2.6, 1.2, 1.0), Vector3(0.0, 0.6, -4.0))
	big_box(root, Vector3(16.4, 0.3, 11.4), Vector3(0.0, -0.19, 0.0), dk)
	for ix in 8:
		for iz in 5:
			lk.box(root, Vector3(1.96, 0.06, 2.12), Vector3(-7.0 + ix * 2.0, -0.03, -4.32 + iz * 2.16), tile if (ix + iz) % 2 else tile2, 0.012)
	big_box(root, Vector3(16.4, 0.3, 11.4), Vector3(0.0, 5.15, 0.0), wall)
	for s in [-1.0, 1.0]:
		big_box(root, Vector3(0.3, 5.2, 11.4), Vector3(s * 8.15, 2.5, 0.0), wall)
		for i in 5:
			lk.box(root, Vector3(0.10, 3.2, 2.0), Vector3(s * 7.96, 2.8, -4.3 + i * 2.15), panel, 0.03)
		lk.box(root, Vector3(0.12, 0.9, 10.8), Vector3(s * 7.95, 0.55, 0.0), dk, 0.03)
		lk.box(root, Vector3(0.14, 0.07, 10.8), Vector3(s * 7.94, 1.06, 0.0), fr, 0.01)
	for s2 in [-1.0, 1.0]:
		big_box(root, Vector3(16.4, 5.2, 0.3), Vector3(0.0, 2.5, s2 * 5.65), wall)
		for i in 7:
			if s2 > 0.0 and i == 3:
				continue
			lk.box(root, Vector3(2.12, 3.2, 0.10), Vector3(-6.75 + i * 2.25, 2.8, s2 * 5.46), panel, 0.03)
		if s2 < 0.0:
			lk.box(root, Vector3(15.8, 0.9, 0.12), Vector3(0.0, 0.55, s2 * 5.45), dk, 0.03)
			lk.box(root, Vector3(15.8, 0.07, 0.14), Vector3(0.0, 1.06, s2 * 5.44), fr, 0.01)
	for x in [-4.0, 4.0]:
		lk.box(root, Vector3(0.35, 0.08, 9.0), Vector3(x, 4.95, 0.0), warm, 0.02)
		for z in [-2.6, 2.6]:
			var ol := OmniLight3D.new()
			ol.light_color = Color(1.0, 0.88, 0.70)
			ol.light_energy = 0.62
			ol.omni_range = 8.5
			ol.position = Vector3(x, 4.3, z)
			root.add_child(ol)
	# 바깥으로 난 창(들어온 곳): 하늘과 사막
	var view := MeshInstance3D.new()
	var vq := QuadMesh.new()
	vq.size = Vector2(3.0, 4.0)
	view.mesh = vq
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.offsets = PackedFloat32Array([0.0, 0.52, 0.58, 0.60, 1.0])
	gr.colors = PackedColorArray([Color(0.16, 0.42, 0.78), Color(0.68, 0.80, 0.86), Color(0.95, 0.84, 0.66), Color(0.80, 0.62, 0.42), Color(0.62, 0.45, 0.29)])
	gt.gradient = gr
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	var vm := StandardMaterial3D.new()
	vm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vm.albedo_texture = gt
	vm.albedo_color = Color(1.35, 1.35, 1.35)
	view.material_override = vm
	day.panes.append(vm)
	view.position = Vector3(0.0, 2.0, 5.43)
	view.rotation_degrees.y = 180.0
	root.add_child(view)
	for x in [-1.6, 1.6]:
		lk.box(root, Vector3(0.24, 4.2, 0.4), Vector3(x, 2.05, 5.32), fr, 0.04)
	lk.box(root, Vector3(3.5, 0.24, 0.4), Vector3(0.0, 4.15, 5.32), fr, 0.04)
	var dl := SpotLight3D.new()
	dl.position = Vector3(0.0, 3.4, 5.0)
	dl.rotation_degrees = Vector3(-38.0, 0.0, 0.0)
	dl.light_color = Color(1.0, 0.90, 0.74)
	dl.light_energy = 2.6
	dl.spot_range = 12.0
	dl.spot_angle = 48.0
	root.add_child(dl)
	# 단말
	lk.box(root, Vector3(2.4, 0.9, 0.8), Vector3(0.0, 0.45, -4.0), dk, 0.06)
	lk.box(root, Vector3(2.5, 0.08, 0.95), Vector3(0.0, 0.94, -3.96), fr, 0.02)
	var scr := lk.box(root, Vector3(2.3, 1.3, 0.08), Vector3(0.0, 1.85, -4.25), dk, 0.03)
	scr.rotation_degrees.x = -8.0
	var glow := lk.box(root, Vector3(2.14, 1.14, 0.03), Vector3(0.0, 1.85, -4.195), lk.pbr(Color(0.03, 0.20, 0.27), 0.2, 0.0, 1.8), 0.01)
	glow.rotation_degrees.x = -8.0
	var st := sign_text(root, w["name"], Vector3(0.0, 1.98, -4.13), 0.0, 0.0018, Color(0.6, 0.95, 1.0))
	st.rotation_degrees.x = -8.0
	var st2 := sign_text(root, "E 단말 열기", Vector3(0.0, 1.62, -4.17), 0.0, 0.0010, Color(1.0, 0.8, 0.55))
	st2.rotation_degrees.x = -8.0
	var cl := OmniLight3D.new()
	cl.position = Vector3(0.0, 1.9, -3.2)
	cl.light_color = Color(0.35, 0.85, 1.0)
	cl.light_energy = 0.9
	cl.omni_range = 4.0
	root.add_child(cl)
	# 가구
	lk.model("room/rug_rectangle_stripes_A.gltf", root, Vector3(0.0, 0.0, 0.6), 1.7)
	lk.model("room/couch_pillows.gltf", root, Vector3(-6.4, 0.0, 1.4), 1.05, 90.0)
	lk.model("room/table_low.gltf", root, Vector3(-4.2, 0.0, 1.4), 0.9, 90.0)
	lk.model("room/lamp_standing.gltf", root, Vector3(-6.9, 0.0, 4.2), 1.0)
	lk.model("room/cactus_medium_A.gltf", root, Vector3(6.9, 0.0, 4.4), 1.4)
	lk.model("room/cactus_small_A.gltf", root, Vector3(-4.2, 0.45, 1.8), 0.9)
	lk.model("room/cabinet_medium_decorated.gltf", root, Vector3(-5.4, 0.0, -4.7), 1.1)
	lk.model("room/table_medium_long.gltf", root, Vector3(6.2, 0.0, -0.6), 0.95, 90.0)
	lk.model("room/chair_stool.gltf", root, Vector3(4.6, 0.0, -0.2), 1.0, 20.0)
	lk.model("room/shelf_B_large_decorated.gltf", root, Vector3(7.85, 2.6, -0.6), 1.2, -90.0)
	lk.model("room/pictureframe_large_A.gltf", root, Vector3(-7.85, 2.9, 1.4), 1.3, 90.0)
	match w["id"]:
		"matrix":
			for i in 5:
				lk.box(root, Vector3(0.36, 0.5, 0.36), Vector3(5.7 + (i % 2) * 0.8, 1.2, -1.6 + i * 0.5), lk.pbr([Color(0.1, 0.7, 0.9), HIVIS, Color(0.2, 0.8, 0.4), Color(0.95, 0.7, 0.1), Color(0.6, 0.4, 0.9)][i], 0.3, 0.0, 1.4), 0.05)
		"boots":
			for i in 3:
				for s in [-0.16, 0.16]:
					lk.box(root, Vector3(0.22, 0.42, 0.26), Vector3(6.0 + s, 1.17, -1.5 + i * 0.9), fr if i == 1 else dk, 0.05)
					lk.box(root, Vector3(0.24, 0.12, 0.48), Vector3(6.0 + s, 1.01, -1.42 + i * 0.9), lk.pbr(Color(0.04, 0.04, 0.04), 0.7), 0.04)
		_:
			for i in 3:
				lk.box(root, Vector3(0.08, 0.7, 1.0), Vector3(7.0, 1.6, -1.8 + i * 1.15), lk.pbr(Color(0.04, 0.26, 0.20), 0.2, 0.0, 1.6), 0.02)
	rooms[w["id"]] = {"origin": o, "kiosk": o + Vector3(0.0, 0.0, -3.0), "exit": o + Vector3(0.0, 0.0, 4.4), "spawn": o + Vector3(0.0, 0.2, 3.2)}

func make_gondola() -> Dictionary:
	var g := Node3D.new()
	var d := {"node": g, "cables": lk.gondola(g), "arms": []}
	# 벽을 짚는 팔: 큰 도구를 쓸수록 곤돌라가 벽에서 멀어진다
	for sx in [-1.45, 1.45]:
		var arm := Node3D.new()
		arm.position = Vector3(sx, 0.05, -0.6)
		g.add_child(arm)
		var r := lk.cyl(arm, 0.03, 1.0, Vector3.ZERO, lk.pbr(Looks.STEEL, 0.32, 0.85), Vector3.BACK, -1.0, 10)
		var w := lk.cyl(arm, 0.12, 0.10, Vector3.ZERO, lk.pbr(Color(0.03, 0.03, 0.03), 0.85), Vector3.RIGHT)
		d["arms"].append([r, w])
	for sx in [-1.5, 1.5]:   # 작업등
		var wl := SpotLight3D.new()
		wl.position = Vector3(sx, 2.0, -0.1)
		wl.rotation_degrees = Vector3(-14.0, 0.0, 0.0)
		wl.spot_range = 13.0
		wl.spot_angle = 58.0
		wl.light_color = Color(1.0, 0.92, 0.78)
		g.add_child(wl)
		day.add_light(wl, 2.6)
	return d

func place_gondola(d: Dictionary, x: float, y: float, off: float, sd := 1) -> void:
	d["node"].position = Vector3(x, y + 0.12, sd * (FZ + off))
	d["node"].rotation.y = 0.0 if sd > 0 else PI
	for a in d["arms"]:
		var ln: float = off - 0.6
		a[0].scale = Vector3(1.0, ln, 1.0)
		a[0].position.z = -ln * 0.5
		a[1].position.z = -ln + 0.13
	var cl: float = Game.WALL_H - y - 2.3
	for c in d["cables"]:
		c.scale.y = cl
		c.position.y = 2.15 + cl * 0.5

func _build_gondola() -> void:
	_gond = make_gondola()
	gondola = _gond["node"]
	add_child(gondola)
	marker(gondola, "곤돌라", Vector3(0.0, 3.2, 0.0)).name = "Tag"

func _build_truck() -> void:
	truck = Node3D.new()
	truck.position = Vector3(Game.truck_x, 0.0, Game.truck_side * TRUCK_Z)
	truck.rotation_degrees.y = 90.0
	add_child(truck)
	var s := 4.4
	var cab := lk.model("base/spacetruck_large.gltf", truck, Vector3(0.0, 0.13 * s, 1.4), s)
	var tr := lk.model("base/spacetruck_trailer.gltf", truck, Vector3(0.0, 0.14 * s, -3.5), s)
	for n in [cab, tr]:
		for c in n.find_children("*wheel*", "MeshInstance3D", true, false):
			_wheels.append(c)
	# 정산 탱크와 전광판
	var tank := lk.pbr(Color(0.80, 0.82, 0.83), 0.25, 0.7)
	lk.cyl(truck, 0.92, 3.6, Vector3(0.0, 1.55, -3.5), tank, Vector3.BACK, -1.0, 28)
	for z in [-5.0, -3.5, -2.0]:
		lk.cyl(truck, 0.95, 0.12, Vector3(0.0, 1.55, z), lk.pbr(HIVIS, 0.4), Vector3.BACK, -1.0, 28)
	for sx in [-1.0, 1.0]:
		lk.box(truck, Vector3(0.08, 0.62, 1.7), Vector3(sx * 0.98, 1.75, -3.5), lk.pbr(INK, 0.4), 0.02)
		sign_text(truck, "정산", Vector3(sx * 1.03, 1.75, -3.5), 90.0 * sx, 0.0034, Color(1.0, 0.75, 0.25))
	collider(truck, Vector3(2.4, 3.0, 9.4), Vector3(0.0, 1.5, -1.2))
	marker(truck, "정산 트럭", Vector3(0.0, 4.4, -1.0)).name = "Tag"

func gondola_off() -> float:   # 벽에서 곤돌라 중심까지
	return _goff

func truck_moving() -> bool:
	return abs(truck.position.x - Game.truck_x) > 0.3

# 유리 공방: 용해로 불빛, 굴뚝, 구워 낸 유리 블록
func _build_furnace(root: Node3D) -> void:
	var dk := lk.pbr(INK, 0.5, 0.4)
	var br := lk.pbr(Color(0.42, 0.20, 0.13), 0.9)
	var hot := lk.pbr(Color(1.0, 0.42, 0.08), 0.6, 0.0, 5.0)
	var f := Node3D.new()
	f.position = Vector3(9.6, 0.0, -1.0)
	root.add_child(f)
	lk.box(f, Vector3(4.6, 3.6, 4.0), Vector3(0, 1.8, 0), br, 0.12)
	for y in [0.5, 1.8, 3.1]:
		lk.box(f, Vector3(4.72, 0.14, 4.12), Vector3(0, y, 0), dk, 0.03)
	lk.box(f, Vector3(2.0, 1.3, 0.12), Vector3(0, 1.15, -2.02), hot, 0.04)
	for x in [-0.6, 0.0, 0.6]:
		lk.box(f, Vector3(0.10, 1.4, 0.14), Vector3(x, 1.15, -2.08), dk, 0.02)
	lk.box(f, Vector3(2.5, 0.22, 0.4), Vector3(0, 1.95, -2.1), lk.pbr(HIVIS, 0.45), 0.05)
	lk.cyl(f, 0.72, 7.0, Vector3(1.1, 6.9, 0.6), br, Vector3.UP, 0.52, 22)
	lk.cyl(f, 0.62, 0.5, Vector3(1.1, 10.3, 0.6), dk, Vector3.UP, -1.0, 22)
	lk.cyl(f, 1.1, 1.2, Vector3(-1.0, 4.1, 0.3), lk.pbr(Looks.STEEL, 0.35, 0.8), Vector3.UP, 1.5, 24)
	collider(f, Vector3(4.6, 3.6, 4.0), Vector3(0, 1.8, 0))
	furnace_glow = OmniLight3D.new()
	furnace_glow.position = Vector3(0, 1.2, -3.0)
	furnace_glow.light_color = Color(1.0, 0.45, 0.12)
	furnace_glow.omni_range = 11.0
	f.add_child(furnace_glow)
	# 유리 블록 팔레트
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.85, 0.92, 0.55)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.roughness = 0.05
	gm.metallic = 0.2
	gm.emission_enabled = true
	gm.emission = Color(0.10, 0.45, 0.55)
	gm.emission_energy_multiplier = 0.5
	for p in 2:
		lk.box(root, Vector3(2.2, 0.16, 2.2), Vector3(-8.0 - p * 2.8, 0.08, -3.2 + p * 1.2), lk.pbr(Color(0.45, 0.32, 0.18), 0.9), 0.02)
		for i in 18:
			var b := lk.box(root, Vector3(0.62, 0.34, 0.62), Vector3(-8.68 - p * 2.8 + (i % 3) * 0.68, 0.34 + (i / 9) * 0.36, -3.88 + p * 1.2 + ((i / 3) % 3) * 0.68), gm, 0.05)
			_glass_blocks.append(b)

func make_cart() -> Dictionary:
	var c := Node3D.new()
	var d := {"node": c, "parts": lk.cart(c)}
	for hl in lk.headlights(c):
		day.add_light(hl, 7.0)
	d["speed"] = sign_text(c, "0", Vector3(0.32, 1.092, -0.762), 0.0, 0.00078, Color(0.75, 0.97, 1.0))
	d["speed"].rotation.x = -0.35
	d["kegs"] = []
	for i in 12:   # 짐칸은 물탱크 자리라 지붕에 싣는다
		d["kegs"].append(lk.keg(c, Vector3(-0.42 + (i % 3) * 0.42, 2.09, 0.56 - (i / 3) * 0.35), 0.74))
	return d

func show_kegs(d: Dictionary, n: int) -> void:
	for i in 12:
		d["kegs"][i].visible = i < n

func place_cart(d: Dictionary, at: Vector2, yaw: float, steer: float, prev: Vector2) -> void:
	d["node"].position = Vector3(at.x, 0.0, at.y)
	d["node"].rotation.y = yaw
	var parts: Dictionary = d["parts"]
	parts["tank"].visible = Game.cart_lv >= 2
	parts["turbo"].visible = Game.cart_lv >= 3
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	for w in parts["wheels"]:
		w["spin"].rotate_x(-(at - prev).dot(fwd) / 0.31)
		if w["front"]:
			w["pivot"].rotation.y = -steer * 0.42
	parts["wheel"].rotation.y = -steer * 1.5

func _build_cart() -> void:
	_cart = make_cart()
	cart = _cart["node"]
	add_child(cart)
	var sb := StaticBody3D.new()
	_cart_shape = CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.4, 1.2, 2.9)
	_cart_shape.shape = bs
	sb.position.y = 0.7
	sb.add_child(_cart_shape)
	cart.add_child(sb)
	marker(cart, "카트", Vector3(0.0, 2.9, 0.0)).name = "Tag"
	_cart_prev = Game.cart_pos
	roller = Node3D.new()
	add_child(roller)
	_roller_spin = lk.roller(roller)
	_roller_arm = lk.cyl(self, 0.05, 1.0, Vector3.ZERO, lk.pbr(HIVIS, 0.4), Vector3.UP, -1.0, 10)
	roller.visible = false
	_roller_arm.visible = false

# 통에서 트럭으로 쏟아지는 모래
func make_stream() -> GPUParticles3D:
	var stream := GPUParticles3D.new()
	stream.amount = 150
	stream.lifetime = 0.45
	stream.local_coords = false
	stream.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.07
	pm.spread = 3.0
	pm.gravity = Vector3(0.0, -6.0, 0.0)
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	stream.process_material = pm
	var sm := SphereMesh.new()
	sm.radius = 0.028
	sm.height = 0.056
	sm.radial_segments = 6
	sm.rings = 3
	sm.material = lk.pbr(Color(0.80, 0.64, 0.42), 0.95)
	stream.draw_pass_1 = sm
	return stream

func set_storm(k: float) -> void:
	var hp: ParticleProcessMaterial = haze.process_material
	haze.speed_scale = 1.0 + 2.2 * k
	(haze.draw_pass_1.surface_get_material(0) as StandardMaterial3D).albedo_color = Color(0.93, 0.78, 0.58, 0.055 + 0.16 * k)
	hp.initial_velocity_max = 5.0 + 6.0 * k

func _soft_tex() -> GradientTexture2D:
	var t := GradientTexture2D.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.32), Color(1, 1, 1, 0.0)])
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 128
	t.height = 128
	return t

func _cloud(amount: int, life: float, col: Color, size: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	var ramp := GradientTexture1D.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	ramp.gradient = g
	pm.color_ramp = ramp
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_tex()
	m.albedo_color = col
	q.material = m
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.layers = L_NOREFL
	add_child(p)
	return p

func _build_misc() -> void:
	brush_ring = MeshInstance3D.new()
	var um := StandardMaterial3D.new()
	um.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	um.albedo_color = Color(1, 1, 1, 0.62)
	um.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	um.no_depth_test = true
	brush_ring.material_override = um
	brush_ring.rotation_degrees.x = 90.0
	brush_ring.visible = false
	brush_ring.layers = L_NOREFL
	add_child(brush_ring)
	front_beacon = big_box(self, Vector3(0.25, 60.0, 0.25), Vector3.ZERO, lk.pbr(Color(0.10, 0.65, 0.95), 0.5, 0.0, 2.2))
	for i in Game.ROBOTS.size():
		var b: Node3D = lk.bot(i)
		b.visible = false
		add_child(b)
		bots.append(b)
	haze = _cloud(36, 14.0, Color(0.93, 0.78, 0.58, 0.055), 17.0)
	var hp: ParticleProcessMaterial = haze.process_material
	hp.emission_box_extents = Vector3(75.0, 3.0, 34.0)
	hp.direction = Vector3(1, 0, 0.1)
	hp.spread = 8.0
	hp.initial_velocity_min = 2.0
	hp.initial_velocity_max = 5.0
	hp.gravity = Vector3.ZERO
	haze.preprocess = 10.0
	haze.visibility_aabb = AABB(Vector3(-160, -20, -90), Vector3(360, 60, 180))

# 닦을 때 튀는 물방울과 먼지
func make_spray() -> GPUParticles3D:
	var spray := GPUParticles3D.new()
	spray.amount = 90
	spray.lifetime = 0.75
	spray.local_coords = false
	spray.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.4
	pm.direction = Vector3(0.0, 0.4, 1.0)
	pm.spread = 62.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 2.6
	pm.gravity = Vector3(0.0, -8.0, 0.0)
	pm.scale_min = 0.4
	pm.scale_max = 1.2
	spray.process_material = pm
	var sm := SphereMesh.new()
	sm.radius = 0.022
	sm.height = 0.05
	sm.radial_segments = 8
	sm.rings = 4
	sm.material = lk.pbr(Color(0.80, 0.93, 1.0), 0.08, 0.0, 0.35)
	spray.draw_pass_1 = sm
	return spray

func make_puffs() -> GPUParticles3D:
	var puffs := _cloud(26, 1.3, Color(0.86, 0.72, 0.52, 0.42), 0.9)
	puffs.emitting = false
	var pp: ParticleProcessMaterial = puffs.process_material
	pp.direction = Vector3(0, -0.6, 1)
	pp.spread = 40.0
	pp.initial_velocity_min = 0.3
	pp.initial_velocity_max = 1.1
	pp.gravity = Vector3(0.25, -0.9, 0.2)
	pp.scale_min = 0.5
	pp.scale_max = 1.3
	return puffs

# 처음 산 탈것을 내 근처에 놓는다(사람마다 한 대씩)
func _on_upgraded(kind: String) -> void:
	var p: Vector3 = player.feet()
	if kind == "gondola":
		Game.gondola_x = maxf(Game.X0 + 6.0, p.x - 8.0)
		Game.gondola_side = player.side
		Game.toast.emit("곤돌라가 생겼습니다. 벽 앞에서 R로 부르고 E로 탑니다", true)
	elif kind == "cart":
		Game.cart_pos = Vector2(maxf(Game.X0 + 4.0, p.x - 7.0), player.side * 116.0)
		Game.cart_yaw = -PI * 0.5
		_cart_prev = Game.cart_pos
		Game.toast.emit("카트가 생겼습니다. C로 부르고 E로 탑니다", true)
	elif kind == "ship":
		Game.ship_pos = Game.SHIP_HOME
		Game.toast.emit("비행선이 생겼습니다. K로 부르고 E로 탑니다", true)

# 다른 작업장(방)의 상태로 유리와 분실물을 다시 만든다
func rebuild() -> void:
	for k in overlays.keys():
		_drop_overlay(k)
	_done_fx.clear()
	mega.finish_all()
	if cine.on() and cine.kind != "title":
		cine.stop()
	_rebuild_smap()
	for k in Game.partial:
		_ensure_overlay(k, Game.partial[k])
	for c in _caps:
		c["node"].queue_free()
	_caps.clear()
	gondola_call = null
	cart_call = null
	ship_call = null
	truck.position.x = Game.truck_x
	_cart_prev = Game.cart_pos
	events.rebuild()
	crew.rebuild()
	cats.rebuild()
	hud.close_all()

# ── 섹터 덧판 ──
func _ensure_overlay(k: int, bits := PackedByteArray()) -> Dictionary:
	if overlays.has(k):
		return overlays[k]
	var c := k / Game.SROWS
	var sd := Game.col_side(c)
	if bits.size() != Game.SEC_CELLS:
		bits = PackedByteArray()
		bits.resize(Game.SEC_CELLS)
	var n := 0
	for id in Game.SEC_CELLS:
		if bits[id] != 0:
			n += 1
			bits[id] = 255
	var tex := ImageTexture.create_from_image(Image.create_from_data(Game.NC, Game.NC, false, Image.FORMAT_L8, bits))
	var sm := facade_mat(sd)
	sm.set_shader_parameter("use_mask", true)
	sm.set_shader_parameter("mask", tex)
	var mi := MeshInstance3D.new()
	mi.mesh = _sec_quad
	mi.material_override = sm
	mi.position = Vector3(Game.col_x(c) + 5.0, (k % Game.SROWS) * Game.SEC + 5.0, sd * (FZ + 0.03))
	mi.rotation.y = 0.0 if sd > 0 else PI
	mi.layers = L_NOREFL
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var o := {"node": mi, "tex": tex, "bits": bits, "n": n, "mat": sm}
	overlays[k] = o
	return o

func _drop_overlay(k: int) -> void:
	if not overlays.has(k):
		return
	for i in range(day.glows.size() - 1, -1, -1):
		if day.glows[i][0] == overlays[k]["mat"]:
			day.glows.remove_at(i)
			break
	overlays[k]["node"].queue_free()
	overlays.erase(k)
	_tex_dirty.erase(k)

func _smap_set(k: int, on: bool) -> void:
	var c := k / Game.SROWS
	smap_img.set_pixel(c % 1000, (c / 1000) * 50 + k % Game.SROWS, Color.WHITE if on else Color.BLACK)
	_smap_dirty = true

func _on_column_passed(c: int) -> void:
	if c < 0:   # 한꺼번에 많이 지나갔다
		for k in overlays.keys():
			if Game.in_front(k / Game.SROWS):
				_drop_overlay(k)
		return
	for r in Game.SROWS:
		_drop_overlay(c * Game.SROWS + r)
	if Game.cdone[c] != 0:   # 본대가 아니라 초대형 장비가 닦은 열은 지도에 칠한다
		_smap_col(c)

func _smap_col(c: int) -> void:
	smap_img.fill_rect(Rect2i(c % 1000, (c / 1000) * 50, 1, 50), Color.WHITE)
	_smap_dirty = true

func sec_pos(k: int) -> Vector3:
	var c := k / Game.SROWS
	return Vector3(Game.col_x(c) + 5.0, (k % Game.SROWS) * Game.SEC + 5.0, Game.col_side(c) * (FZ + 0.5))

func _on_sector_done(k: int, bonus: float) -> void:
	_smap_set(k, true)
	if overlays.has(k):
		var m: ShaderMaterial = overlays[k]["mat"]
		create_tween().tween_method(func(v: float): m.set_shader_parameter("flash", v), 1.0, 0.0, 1.1)
		_done_fx.append([k, 1.2])
	if hud and bonus > 0.0:
		hud.float_text(sec_pos(k), "섹터 완료 +%s" % Game.fmt(bonus))

# 섹터 하나 안에서 셀 범위를 닦는다. 새로 닦인 칸 수를 돌려준다(끝나면 남은 칸까지 친다)
func _mark_in(k: int, i0: int, i1: int, j0: int, j1: int, cx: float, cy: float, r2: float, robot: bool) -> int:
	var o: Dictionary = overlays[k] if overlays.has(k) else _ensure_overlay(k)
	var bits: PackedByteArray = o["bits"]
	var got := 0
	for j in range(j0, j1 + 1):
		var dy := j - cy
		var row := j * Game.NC
		for i in range(i0, i1 + 1):
			if bits[row + i] == 0 and (r2 < 0.0 or (i - cx) * (i - cx) + dy * dy <= r2):
				bits[row + i] = 255
				got += 1
	if got == 0:
		return 0
	o["bits"] = bits
	o["n"] += got
	if not robot:
		Game.hand_n[k] = Game.hand_n.get(k, 0) + got
	_tex_dirty[k] = true
	Game.partial[k] = bits
	Game.partial_n[k] = o["n"]
	if o["n"] >= Game.DONE_AT:
		got += Game.SEC_CELLS - o["n"]
		bits.fill(255)
		o["bits"] = bits
		Game.complete_sector(k, robot)
	return got

# 중심 (px, py), 반지름(또는 반폭) hx·hy 안의 칸을 닦인 것으로 표시하고 새로 닦인 면적을 돌려준다
func _mark_area(px: float, py: float, hx: float, hy: float, disc: bool, sd: int, robot: bool) -> float:
	px -= Game.X0   # 칸은 서쪽 끝부터 센다
	var C: float = Game.CELL
	var NC: int = Game.NC
	var i0 := maxi(0, int(floor((px - hx) / C + 0.5)))
	var i1 := mini(Game.WCOLS * NC - 1, int(ceil((px + hx) / C - 0.5)) - (0 if disc else 0))
	var j0 := maxi(0, int(floor((py - hy) / C + 0.5)))
	var j1 := mini(Game.SROWS * NC - 1, int(ceil((py + hy) / C - 0.5)))
	if not disc:
		i1 = mini(i1, i0 + maxi(0, roundi(2.0 * hx / C) - 1))
		j1 = mini(j1, j0 + maxi(0, roundi(2.0 * hy / C) - 1))
	if i1 < i0 or j1 < j0:
		return 0.0
	var cells := 0
	var r2: float = (hx / C) * (hx / C) if disc else -1.0
	for sc in range(i0 / NC, i1 / NC + 1):
		var c := sc if sd > 0 else Game.COLS - 1 - sc
		if Game.in_front(c):
			continue
		var bx := sc * NC
		for sr in range(j0 / NC, j1 / NC + 1):
			var k: int = c * Game.SROWS + sr
			if Game.hand.has(k):
				continue
			var by := sr * NC
			cells += _mark_in(k, maxi(0, i0 - bx), mini(NC - 1, i1 - bx), maxi(0, j0 - by), mini(NC - 1, j1 - by), px / C - 0.5 - bx, py / C - 0.5 - by, r2, robot)
	return cells * Game.CELL_AREA

func mark(px: float, py: float, r: float, sd := 1, robot := false) -> float:
	return _mark_area(px, py, r, r, true, sd, robot)

func mark_rect(px: float, py: float, hx: float, hy: float, sd := 1, robot := false) -> float:
	return _mark_area(px, py, hx, hy, false, sd, robot)

# 내가 닦는다. 통이 가득이면 안 닦인다. 좌표는 1 cm로 맞춰 동료 화면에서도 같은 칸이 닦인다
func clean_brush(px: float, py: float, r: float, sd := 1) -> float:
	if not Game.auto_settle() and Game.cap() - Game.carried <= 0.001:
		return 0.0
	px = roundi(px * 100.0) / 100.0
	py = roundi(py * 100.0) / 100.0
	r = roundi(r * 100.0) / 100.0
	var got := mark(px, py, r, sd)
	if got > 0.0:
		Game.add_manual(got, py, sd)
		Net.claim(got)
		Net.stroke(px, py, r, r, sd, 0)
	if events:
		events.on_wipe(px, py, r, got, true, sd)
	return got

# 네모난 띠를 닦는다(비행선 세척 붐)
func clean_rect(px: float, py: float, hx: float, hy: float, sd := 1) -> float:
	if not Game.auto_settle() and Game.cap() - Game.carried <= 0.001:
		return 0.0
	px = roundi(px * 100.0) / 100.0
	py = roundi(py * 100.0) / 100.0
	hx = roundi(clampf(hx, 0.05, 15.0) * 100.0) / 100.0
	hy = roundi(clampf(hy, 0.05, 25.0) * 100.0) / 100.0
	var got := mark_rect(px, py, hx, hy, sd)
	if got > 0.0:
		Game.add_manual(got, maxf(0.0, py), sd)
		Net.claim(got)
		Net.stroke(px, py, hx, hy, sd, 2)
	if events:
		events.on_wipe(px, py, hy, got, true, sd)
	return got

# 지나간 띠를 닦는다
func clean_swath(x0: float, y0: float, x1: float, y1: float, r: float, sd := 1) -> float:
	var d := Vector2(x1 - x0, y1 - y0).length()
	var n := maxi(1, int(ceil(d / max(0.2, r * 0.5))))
	var got := 0.0
	for a in range(1, n + 1):
		var t := float(a) / n
		got += clean_brush(lerp(x0, x1, t), lerp(y0, y1, t), r, sd)
	return got

func sector_progress(x: float, y: float, sd := 1) -> float:   # 0~1, 완료면 1
	var k := Game.sec_key(x, y, sd)
	if Game.is_clean(k):
		return 1.0
	if overlays.has(k):
		return min(1.0, float(overlays[k]["n"]) / Game.DONE_AT)
	return 0.0

func _rebuild_smap() -> void:
	smap_img.fill(Color.BLACK)
	for k in Game.hand:
		_smap_set(k, true)
	if Game.cdone_n > 0:
		for c in Game.COLS:
			if Game.cdone[c] != 0:
				_smap_col(c)
	_smap_dirty = true

func show_ring(pos: Vector3, r: float, on: bool) -> void:
	brush_ring.visible = on
	if not on:
		return
	if abs(r - _ring_r) > 0.001:
		_ring_r = r
		var tm := TorusMesh.new()
		tm.inner_radius = max(0.01, r - 0.012 - r * 0.006)
		tm.outer_radius = r + 0.012 + r * 0.006
		tm.rings = 48
		tm.ring_segments = 6
		brush_ring.mesh = tm
	brush_ring.position = pos

func near_window(x: float, y: float, sd := 1) -> Dictionary:
	if sd < 0:
		return {}
	for w in Game.WINDOWS:
		if abs(x - w["x"]) < 3.2 and abs(y - (w["y"] + 1.0)) < 3.5:
			return w
	return {}

func near_hub(p: Vector3) -> Dictionary:
	if p.y > 3.0:
		return {}
	for h in hub_nodes:
		if Vector2(p.x - h["pos"].x, p.z - h["pos"].z).length() < 11.5:
			return h["data"]
	return {}

# 가까운 창틀을 옮긴다. 통로 앞에서는 세로 틀은 10 m 위에서 시작하고 가로 틀은 양쪽으로 나뉜다
func _place_mullions(f: Vector3) -> void:
	var at := Vector3(clampf(snappedf(f.x, 2.5), Game.X0 + 100.0, Game.X1 - 100.0), clampf(snappedf(f.y, 2.5), 60.0, Game.WALL_H - 60.0), side)
	if at == _mull_at:
		return
	_mull_at = at
	mull_v.position = Vector3(at.x, 0.0, side * (FZ + 0.05))
	mull_h.position = Vector3(at.x, at.y, side * (FZ + 0.05))
	var gx := Game.gate_x(Game.gate_at(at.x))
	var h := Game.WALL_H
	for i in 81:
		var x := (i - 40) * 2.5
		var cut: bool = absf(at.x + x - gx) < 4.9
		var y0 := Game.SEC if cut else 0.0
		mull_v.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(1.0, (h - y0) / h, 1.0)), Vector3(x, (h + y0) * 0.5, 0.0)))
	var extra := 49
	for i in 49:
		var y := (i - 24) * 2.5
		var tf := Transform3D(Basis.IDENTITY, Vector3(0.0, y, 0.0))
		if at.y + y < 9.9 and absf(gx - at.x) < 105.0:   # 통로 왼쪽과 오른쪽
			var l := gx - 5.0 - (at.x - 100.0)
			var r := at.x + 100.0 - (gx + 5.0)
			tf = Transform3D(Basis.from_scale(Vector3(maxf(0.0001, l / 200.0), 1.0, 1.0)), Vector3(-100.0 + l * 0.5, y, 0.0))
			if extra < 53:
				mull_h.multimesh.set_instance_transform(extra, Transform3D(Basis.from_scale(Vector3(maxf(0.0001, r / 200.0), 1.0, 1.0)), Vector3(100.0 - r * 0.5, y, 0.0)))
				extra += 1
		mull_h.multimesh.set_instance_transform(i, tf)
	for i in range(extra, 53):
		mull_h.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3.ZERO))

# ── 부르기: 너무 멀면 가까이 옮겨 놓고 거기서부터 달려온다 ──
func call_truck(x: float, sd: int) -> void:
	Net.call_truck(x, sd)

func send_truck(x: float, sd: int) -> void:   # 방장이 정한다
	Game.truck_x = clampf(x, Game.X0 + 4.0, Game.X1 - 4.0)
	if sd != Game.truck_side:
		Game.truck_side = sd
		truck.position.x = Game.truck_x + 160.0
	elif abs(truck.position.x - Game.truck_x) > 160.0:
		truck.position.x = Game.truck_x + 160.0 * signf(truck.position.x - Game.truck_x)

func call_gondola(x: float, y: float, sd: int) -> void:
	gondola_call = Vector2(clampf(x, Game.X0 + 2.0, Game.X1 - 2.0), y)
	if sd != Game.gondola_side:
		Game.gondola_side = sd
		Game.gondola_x = x + 70.0
	elif abs(Game.gondola_x - x) > 70.0:
		Game.gondola_x = maxf(Game.X0 + 2.0, x + 70.0 * signf(Game.gondola_x - x))

func call_cart(at: Vector2) -> void:
	cart_call = at
	if absf(at.y) < FZ and absf(Game.cart_pos.y) < 24.0 and at.y * Game.cart_pos.y > 0.0 and Game.cart_pos.distance_to(at) < 80.0:
		return
	if absf(at.y) < FZ or absf(Game.cart_pos.y) < FZ:   # 도시로 부르거나 도시에서 부르면 같은 길 위에 옮겨 놓고 온다
		Game.cart_pos = Vector2(at.x + (55.0 if at.x - Game.X0 < 70.0 or Game.cart_pos.x > at.x else -55.0), at.y)
		return
	if Game.cart_pos.distance_to(at) > 160.0 or signf(at.y) != signf(Game.cart_pos.y):
		var from_w: bool = Game.cart_pos.x < at.x and at.x - Game.X0 > 170.0
		Game.cart_pos = Vector2(at.x + (-150.0 if from_w else 150.0), signf(at.y) * (FZ + 13.0))

func call_ship(to: Vector3) -> void:   # 멀리 있으면 가까운 하늘에서 나타나 내려온다
	ship_call = to
	var flat := Vector2(Game.ship_pos.x - to.x, Game.ship_pos.z - to.z)
	if flat.length() > 230.0 or Game.ship_pos.z * to.z < 0.0:
		var sx := 1.0 if to.x - Game.X0 < 240.0 or Game.ship_pos.x > to.x else -1.0
		Game.ship_pos = Vector3(to.x + 190.0 * sx, maxf(38.0, to.y + 12.0), signf(to.z) * (FZ + 34.0))
		Game.ship_yaw = PI * 0.5 * sx

func fly_capsule(from: Vector3, a: float, v: float) -> void:
	var n: Node3D = lk.capsule()
	add_child(n)
	var d: float = from.distance_to(truck.global_position)
	_caps.append({"node": n, "from": from, "t": 0.0, "len": 0.7 + d / 70.0, "a": a, "v": v})

func throw_capsule(from: Vector3) -> void:
	fly_capsule(from, Game.carried, Game.carried_v)
	Net.act("capsule", from)
	Game.flying += Game.carried
	Game.flying_v += Game.carried_v
	Game.carried = 0.0
	Game.carried_v = 0.0

func _update_vehicles(dt: float) -> void:
	# 곤돌라: 부르면 스스로 온다
	if gondola_call != null and player.mode != 1:
		var sp: float = Game.winch_mult()
		Game.gondola_x = move_toward(Game.gondola_x, gondola_call.x, 11.0 * sp * dt)
		Game.gondola_y = move_toward(Game.gondola_y, gondola_call.y, 9.0 * sp * dt)
		if abs(Game.gondola_x - gondola_call.x) < 0.01 and abs(Game.gondola_y - gondola_call.y) < 0.01:
			gondola_call = null
			Game.sound.emit("thud")
	_goff = lerpf(_goff, 1.9 + clampf((Game.brush_r() - 0.9) * 1.05, 0.0, 4.6), min(1.0, dt * 3.0))
	gondola.visible = Game.has_gondola
	gondola.get_node("Tag").visible = player.mode in [0, 4, 5] and Game.gondola_side == player.side and player.global_position.distance_to(gondola.position) > 9.0
	place_gondola(_gond, Game.gondola_x, Game.gondola_y, _goff, Game.gondola_side)
	# 카트
	cart.visible = Game.cart_lv > 0
	_cart_shape.disabled = Game.cart_lv <= 0 or player.mode == 4
	if cart_call != null and player.mode != 4:
		var to: Vector2 = cart_call - Game.cart_pos
		# 다 와서는 도로 방향으로 돌려 세운다. 벽을 보고 서면 타자마자 박는다
		var ry: float = -PI * 0.5 if sin(Game.cart_yaw) < 0.0 else PI * 0.5
		if to.length() < 0.1 and abs(wrapf(Game.cart_yaw - ry, -PI, PI)) < 0.03:
			cart_call = null
		else:
			Game.cart_yaw = lerp_angle(Game.cart_yaw, atan2(-to.x, -to.y) if to.length() > 5.0 else ry, min(1.0, dt * 6.0))
			Game.cart_pos = Game.cart_pos.move_toward(cart_call, min(34.0, 3.0 + to.length() * 2.2) * dt)
	place_cart(_cart, Game.cart_pos, Game.cart_yaw, player.steer if player.mode == 4 else 0.0, _cart_prev)
	_cart_prev = Game.cart_pos
	show_kegs(_cart, Game.keg_n)
	cart.get_node("Tag").visible = player.mode in [0, 1, 2] and Game.cart_pos.y * player.side > 0.0 and player.feet().distance_to(cart.position) > 9.0
	_cart["speed"].text = "%d" % int(abs(player.cart_v) * 3.6)
	var ro: bool = player.mode == 4 and player.rolling
	roller.visible = ro
	_roller_arm.visible = ro
	if ro:
		var cs := signf(Game.cart_pos.y)
		roller.position = Vector3(Game.cart_pos.x, 0.0, cs * FZ)
		roller.rotation.y = 0.0 if cs > 0.0 else PI
		_roller_spin.rotate_y(dt * 11.0)
		var a0 := Vector3(Game.cart_pos.x, 2.05, Game.cart_pos.y - 0.5 * cs)
		var a1 := Vector3(Game.cart_pos.x, 2.6, cs * (FZ + 0.72))
		_roller_arm.global_transform = Transform3D(lk._basis_y(a1 - a0) * Basis.from_scale(Vector3(1.0, a0.distance_to(a1), 1.0)), (a0 + a1) * 0.5)
		player.rig.puffs.global_position = Vector3(Game.cart_pos.x, 2.4, cs * (FZ + 0.6))
	# 비행선: 사기 전에는 격납고 옆에 전시되어 있다
	_ship["node"].visible = Game.ship_lv > 0 or (player.side > 0 and player.mode != 3)
	if Game.ship_lv < 1:
		Game.ship_pos = Game.SHIP_HOME + Vector3(0, sin(Time.get_ticks_msec() * 0.0009) * 0.12, 0)
	var sv: float = 0.0
	if ship_call != null and player.mode != 5:
		var to3: Vector3 = ship_call - Game.ship_pos
		var fl := Vector2(to3.x, to3.z).length()
		if to3.length() < 0.05:
			ship_call = null
		else:
			sv = minf(46.0, 1.2 + fl * 0.75)
			var fwd := Vector2(-sin(Game.ship_yaw), -cos(Game.ship_yaw))
			var gx := move_toward(Game.ship_pos.x, ship_call.x, absf(to3.x) / maxf(fl, 0.01) * sv * dt + 0.2 * dt)
			var gz := move_toward(Game.ship_pos.z, ship_call.z, absf(to3.z) / maxf(fl, 0.01) * sv * dt + 0.2 * dt)
			var gy := move_toward(Game.ship_pos.y, maxf(ship_call.y, fl * 0.16), (4.0 + absf(to3.y) * 0.8) * dt)
			Game.ship_pos = Vector3(gx, gy, gz)
			var ry2: float = atan2(-to3.x, -to3.z) if fl > 16.0 else (PI * 0.5 if sin(Game.ship_yaw) > 0.0 else -PI * 0.5)
			Game.ship_yaw = lerp_angle(Game.ship_yaw, ry2, min(1.0, dt * 1.8))
	sky.place(_ship, Game.ship_pos, Game.ship_yaw, player.steer if player.mode == 5 else 0.0, player.ship_v if player.mode == 5 else sv, dt)
	sky.place_boom(_ship, player.mode == 5 and player.rolling, Game.ship_pos, Game.ship_yaw, player.side, dt)
	_ship["alt"].text = "%d m   %d km/h" % [int(Game.ship_pos.y), int(absf(player.ship_v) * 3.6)] if player.mode == 5 else ""
	var stag: Label3D = _ship["node"].get_node("Tag")
	stag.visible = player.mode != 5 and player.mode != 3 and not player.in_city() and Game.ship_pos.z * player.side > 0.0 and player.feet().distance_to(Game.ship_pos) > 10.0 and player.feet().distance_to(Game.ship_pos) < 320.0
	stag.text = "비행선" if Game.ship_lv > 0 else "비행선 (격납고에서 판매)"
	if _ship["boom"].visible:
		player.rig.puffs.global_position = _ship["boom"].position + Vector3(0, 0, 0.6 * player.side)
	# 캡슐
	for i in range(_caps.size() - 1, -1, -1):
		var c: Dictionary = _caps[i]
		c["t"] += dt / c["len"]
		var end: Vector3 = truck.global_transform * Vector3(0.0, 2.6, -3.5)
		var t: float = min(1.0, c["t"])
		c["node"].global_position = c["from"].lerp(end, t) + Vector3(0, sin(t * PI) * (2.0 + c["from"].distance_to(end) * 0.12), 0)
		c["node"].rotate_x(dt * 7.0)
		if t >= 1.0:
			if c["v"] > 0.0:   # 동료가 던진 캡슐은 모양만 날아온다
				Game.flying = maxf(0.0, Game.flying - c["a"])
				Game.flying_v = maxf(0.0, Game.flying_v - c["v"])
				hud.float_text(end, "+%s 리얄" % Game.fmt(floor(Game.sell(c["v"]))))
				Game.sound.emit("cash")
			c["node"].queue_free()
			_caps.remove_at(i)
	# 유리 공방: 굽는 동안 불빛이 살아나고 블록이 쌓인다
	if furnace_glow:
		var on: float = 1.0 if Game.furn_flow > 0.0 else (0.25 if Game.furn > 0 else 0.0)
		furnace_glow.light_energy = lerpf(furnace_glow.light_energy, on * (4.0 + sin(Time.get_ticks_msec() * 0.011) * 0.7), min(1.0, dt * 4.0))
		var n: int = 0 if Game.furn == 0 else clampi(int(36.0 * Game.stock / maxf(1.0, Game.furn_cap())) + 2, 2, 36)
		for b in _glass_blocks.size():
			_glass_blocks[b].visible = b < n

func _process(dt: float) -> void:
	for k in _tex_dirty:
		if overlays.has(k):
			overlays[k]["tex"].update(Image.create_from_data(Game.NC, Game.NC, false, Image.FORMAT_L8, overlays[k]["bits"]))
	_tex_dirty.clear()
	for i in range(_done_fx.size() - 1, -1, -1):
		_done_fx[i][1] -= dt
		if _done_fx[i][1] <= 0.0:
			_drop_overlay(_done_fx[i][0])
			_done_fx.remove_at(i)
	_smap_t += dt
	if _smap_dirty and _smap_t > 0.12:
		_smap_t = 0.0
		_smap_dirty = false
		smap.update(smap_img)
	var fr: Array = Game.front_ranges()
	south_mat.set_shader_parameter("clean_a", fr[0])
	south_mat.set_shader_parameter("clean_b", fr[1])
	north_mat.set_shader_parameter("clean_a", fr[2])
	dt = min(dt, 0.1)
	cine.update(dt)
	var show_: bool = cine.on()
	# 플레이어를 따라다니는 것: 언덕 격자, 창틀, 먼 산, 모래 안개
	var f: Vector3 = focus()
	side = player.side if not show_ else (1 if f.z >= 0.0 else -1)
	var inside: bool = player.mode == 3 and not show_
	sun.visible = not inside
	env.ambient_light_energy = 0.62 if inside else day.ambient_e
	env.ambient_light_color = Color(0.95, 0.84, 0.72) if inside else env.ambient_light_color
	if not inside:
		var sx: float = snappedf(f.x, 32.0)
		if abs(dunes.position.x - sx) > 1.0 or dunes.position.z != 200.0 * side:
			dunes.position = Vector3(sx, 0.0, 200.0 * side)
			dunes.material_override.set_shader_parameter("center", Vector2(sx, 200.0 * side))
		mountains.position.x = maxf(f.x, Game.X0 + 14000.0)   # 산은 땅 위에만
		if not (show_ and cine.fast):
			_place_mullions(f)
		haze.global_position = Vector3(f.x - 20.0, 2.5, side * (FZ + 38.0))
	if not (show_ and cine.fast):
		city.update(f, dt)
	sky.update(f, dt)
	_update_vehicles(dt)
	player.rig.update(dt, player.cam.global_transform, _cart["parts"]["wheel"] if player.mode != 5 else _ship["wheel"])
	# 정산 트럭은 부른 곳으로 달려간다
	var tx: float = move_toward(truck.position.x, Game.truck_x, clampf(abs(truck.position.x - Game.truck_x) * 2.0, 3.0, 30.0) * dt)
	var moved: float = tx - truck.position.x
	if abs(moved) > 0.001:
		truck.rotation_degrees.y = 90.0 if moved > 0.0 else -90.0
		for w in _wheels:
			w.rotate_object_local(Vector3.RIGHT, abs(moved) / 0.45)
	truck.position.x = tx
	truck.position.z = Game.truck_side * TRUCK_Z
	truck.visible = not Game.auto_settle()
	truck.get_node("Tag").visible = not inside and Game.truck_side == side and Vector2(f.x - tx, f.z - truck.position.z).length() > 8.0
	for fan in fans:
		fan.rotate_object_local(Vector3.BACK, dt * 0.9)
	# 안내 이름표: 가까운 것부터, 화면에서 겹치는 것은 뺀다. 잠긴 건물은 다음 차례 하나만
	var cam: Camera3D = player.cam
	inside = inside or show_   # 장면 중에는 이름표를 띄우지 않는다
	if show_:
		truck.get_node("Tag").visible = false
		_ship["node"].get_node("Tag").visible = false
		cart.get_node("Tag").visible = false
		gondola.get_node("Tag").visible = false
	var seen: Array = []
	var next_id := ""
	for h in Game.HUBS:
		if h.get("side", 1) == side and not Game.hub_open(h["id"]):
			next_id = h["id"]
			break
	var order := hub_nodes.duplicate()
	order.sort_custom(func(a, b): return a["pos"].distance_squared_to(f) < b["pos"].distance_squared_to(f))
	for h in order:
		var d: Dictionary = h["data"]
		var dist: float = Vector2(f.x - h["pos"].x, f.z - h["pos"].z).length()
		var open: bool = Game.hub_open(d["id"])
		var show: bool = not inside and dist > 13.0 and dist < 220.0 and absf(f.z) > FZ and h["data"].get("side", 1) == side and (open or d["id"] == next_id)
		if show and cam:
			var v: Vector3 = h["pos"] - cam.global_position
			var br := atan2(v.x, v.z)
			for u in seen:
				if abs(wrapf(u - br, -PI, PI)) < 0.20:
					show = false
			if show:
				seen.append(br)
		h["label"].visible = show
		h["label"].text = "%s %d m" % [d["name"], int(dist)] if open else "%s (준비 중)\n손으로 %s m² 더 닦으면 개점" % [d["name"], Game.fmt(ceil(d["need"] - Game.hand_cleaned))]
		h["label"].modulate = Color.WHITE if open else Color(0.78, 0.78, 0.78)
		for li in h["lights"]:
			li.visible = open
	var spots: Array = []
	window_nodes.sort_custom(func(a, b): return Vector2(f.x - a["data"]["x"], f.y - a["data"]["y"]).length_squared() < Vector2(f.x - b["data"]["x"], f.y - b["data"]["y"]).length_squared())
	for w in window_nodes:
		var wd: Dictionary = w["data"]
		var wl: Label3D = w["label"]
		var wdist: float = Vector2(f.x - wd["x"], f.y - wd["y"]).length()
		wl.visible = not inside and side > 0 and wdist > 9.0 and Game.has_gondola
		if wl.visible and cam and not cam.is_position_behind(wl.global_position):   # 화면에서 겹치면 가까운 것만
			var at: Vector2 = cam.unproject_position(wl.global_position)
			if at.y < 96.0:   # 나침반 뒤로 숨는 글자는 끈다
				wl.visible = false
			for q in spots:
				if abs(q.x - at.x) < 260.0 and abs(q.y - at.y) < 34.0:
					wl.visible = false
			if wl.visible:
				spots.append(at)
		wl.text = "%s · 높이 %d m" % [wd["name"], int(wd["y"])]
	# 로봇 본대: 작업조가 감당하지 못하는 몫을 먼 곳에서 벽 높이 그대로 밀고 간다
	var fa: Array = Game.front_at()
	var on: bool = Game.auto_rate() * Game.robot_weather() - Game.crew_rate > 1.0 and Game.front_n < Game.COLS
	var bs: int = fa[1]
	front_beacon.visible = on
	front_beacon.position = Vector3(fa[0], 30.0, bs * (FZ + 0.4))
	var tt := Time.get_ticks_msec() / 1000.0
	var ys := [3.5, 8.0, 14.0, 20.0, 25.0, 74.0, 44.0]
	for i in bots.size():
		bots[i].visible = on and Game.robots[i] > Game.CREW[i][0]
		var wob := Vector2(sin(tt * (0.7 + i * 0.13) + i) * 3.2, sin(tt * (0.9 + i * 0.2) + i * 2.0) * 2.4)
		if i == 4:
			wob = Vector2(sin(tt * 0.5) * 3.0, 0.0)
		bots[i].position = Vector3(fa[0] + 1.0 + wob.x, ys[i] + wob.y, bs * (FZ + 0.12))
		bots[i].rotation.y = 0.0 if bs > 0 else PI
		if i < 2:
			bots[i].rotation.z = tt * 1.4
	_update_mirror()
	_save_t += dt
	if _save_t > 10.0:
		_save_t = 0.0
		Game.save_game()
