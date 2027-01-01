extends Control

signal collected()

const CONFETTI_COLORS: Array[Color] = [
	Color("#F6C445"),
	Color("#E07A5F"),
	Color("#74B857"),
	Color("#62B8EB"),
	Color("#F2A6B3"),
	Color("#FFF3CC"),
]

const STEADY_SPIN_SPEED: float = 2.2

var _backdrop: ColorRect = null
var _fx_layer: Control = null
var _card: PanelContainer = null

# 3D Hero Coin Stage
var _coin_stage: Control = null
var _rays_bg: Control = null
var _viewport_container: SubViewportContainer = null
var _sub_viewport: SubViewport = null
var _coin_root: Node3D = null
var _hero_coin: Node3D = null
var _side_coin_l: Node3D = null
var _side_coin_r: Node3D = null
var _orbit_sparkles: Node3D = null
var _warmup_star: Node3D = null
var _coin_scene_built: bool = false

var _title_lbl: Label = null
var _sub_lbl: Label = null
var _reward_panel: PanelContainer = null
var _reward_icon: TextureRect = null
var _reward_lbl: Label = null
var _streak_lbl: Label = null
var _mins_lbl: Label = null
var _collect_btn: Button = null

var _particles: Array[Dictionary] = []
var _fly_coins: Array[TextureRect] = []
var _target_coins: int = 0
var _shown_coins: int = 0
var _count_timer: float = 0.0
var _counting: bool = false
var _closing: bool = false
var _anim_time: float = 0.0
var _spin_angle: float = 0.0
var _spin_boost: float = 0.0
var _ray_angle: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.14, 0.09, 0.04, 0.0)
	add_child(_backdrop)

	_fx_layer = Control.new()
	_fx_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_layer.draw.connect(_draw_particles)
	add_child(_fx_layer)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(396, 0)
	CozyUITheme.style_card(_card, CozyUITheme.COL_CREAM, CozyUITheme.COL_GOLD_DARK, 28, 22)
	center.add_child(_card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_card.add_child(vbox)

	# --- 3D SPINNING GOLDEN COIN HERO STAGE ---
	_coin_stage = Control.new()
	_coin_stage.custom_minimum_size = Vector2(240, 174)
	_coin_stage.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_coin_stage.mouse_filter = Control.MOUSE_FILTER_STOP
	_coin_stage.gui_input.connect(_on_coin_stage_gui_input)
	vbox.add_child(_coin_stage)

	_rays_bg = Control.new()
	_rays_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rays_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rays_bg.draw.connect(_draw_sunburst_rays)
	_coin_stage.add_child(_rays_bg)

	_viewport_container = SubViewportContainer.new()
	_viewport_container.stretch = true
	_viewport_container.custom_minimum_size = Vector2(174, 174)
	_viewport_container.size = Vector2(174, 174)
	_viewport_container.anchor_left = 0.5
	_viewport_container.anchor_right = 0.5
	_viewport_container.anchor_top = 0.5
	_viewport_container.anchor_bottom = 0.5
	_viewport_container.offset_left = -87.0
	_viewport_container.offset_right = 87.0
	_viewport_container.offset_top = -87.0
	_viewport_container.offset_bottom = 87.0
	_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coin_stage.add_child(_viewport_container)

	_title_lbl = CozyUITheme.make_label("Study Complete!", 24, CozyUITheme.COL_WOOD_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_title_lbl)

	_sub_lbl = CozyUITheme.make_label("You focused for 20 min!", 14, CozyUITheme.COL_WOOD_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_sub_lbl)

	_reward_panel = PanelContainer.new()
	_reward_panel.add_theme_stylebox_override("panel", CozyUITheme.make_box(Color("#FFF1C2"), CozyUITheme.COL_GOLD_DARK, 18, 2, 16, 12, false))
	vbox.add_child(_reward_panel)

	var r_row: HBoxContainer = HBoxContainer.new()
	r_row.alignment = BoxContainer.ALIGNMENT_CENTER
	r_row.add_theme_constant_override("separation", 10)
	_reward_panel.add_child(r_row)

	_reward_icon = CozyUITheme.make_icon_rect("coin", 30)
	r_row.add_child(_reward_icon)

	_reward_lbl = CozyUITheme.make_label("+1 Coin", 22, CozyUITheme.COL_GOLD_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	r_row.add_child(_reward_lbl)

	var stats_row: HBoxContainer = HBoxContainer.new()
	stats_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stats_row.add_theme_constant_override("separation", 8)
	vbox.add_child(stats_row)

	var s_data: Dictionary = CozyUITheme.make_icon_pill("streak", "1d", Color("#FFE4D6"), CozyUITheme.COL_TERRACOTTA, 14, 17, 10, 5)
	_streak_lbl = s_data["label"] as Label
	stats_row.add_child(s_data["panel"] as PanelContainer)

	var m_data: Dictionary = CozyUITheme.make_icon_pill("timer", "0m", Color("#E3F1DF"), CozyUITheme.COL_SAGE, 14, 17, 10, 5)
	_mins_lbl = m_data["label"] as Label
	stats_row.add_child(m_data["panel"] as PanelContainer)

	_collect_btn = Button.new()
	_collect_btn.text = "Collect & Continue"
	_collect_btn.custom_minimum_size = Vector2(0, 56)
	CozyUITheme.style_button(_collect_btn, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 18, 17, 16, 10)
	CozyUITheme.set_button_icon(_collect_btn, "check", 20)
	_collect_btn.pressed.connect(_on_collect_pressed)
	vbox.add_child(_collect_btn)


func _build_3d_coin_scene() -> void:
	# Isolated transparent environment tuned for gleaming cartoon gold on WebGL2!
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#FFF4D4")
	env.ambient_light_energy = 0.68
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC

	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	_sub_viewport.add_child(we)

	# 3-point golden studio lighting (zero cubemap dependency!)
	var key_light: DirectionalLight3D = DirectionalLight3D.new()
	key_light.light_color = Color("#FFF9E6")
	key_light.light_energy = 1.35
	key_light.rotation_degrees = Vector3(-28.0, -32.0, 0.0)
	_sub_viewport.add_child(key_light)

	var rim_light: DirectionalLight3D = DirectionalLight3D.new()
	rim_light.light_color = Color("#FFD166")
	rim_light.light_energy = 0.85
	rim_light.rotation_degrees = Vector3(22.0, 145.0, 0.0)
	_sub_viewport.add_child(rim_light)

	var bounce_light: DirectionalLight3D = DirectionalLight3D.new()
	bounce_light.light_color = Color("#FFE599")
	bounce_light.light_energy = 0.42
	bounce_light.rotation_degrees = Vector3(45.0, -15.0, 0.0)
	_sub_viewport.add_child(bounce_light)

	var cam: Camera3D = Camera3D.new()
	cam.fov = 30.0
	cam.look_at_from_position(Vector3(0.0, 0.22, 3.65), Vector3.ZERO, Vector3.UP)
	_sub_viewport.add_child(cam)

	_coin_root = Node3D.new()
	_coin_root.name = "CoinRoot"
	_sub_viewport.add_child(_coin_root)

	_hero_coin = _build_3d_coin_mesh(1.0)
	_coin_root.add_child(_hero_coin)

	_side_coin_l = _build_3d_coin_mesh(0.68)
	_side_coin_l.position = Vector3(-0.78, -0.08, -0.62)
	_side_coin_l.visible = false
	_coin_root.add_child(_side_coin_l)

	_side_coin_r = _build_3d_coin_mesh(0.68)
	_side_coin_r.position = Vector3(0.78, -0.08, -0.62)
	_side_coin_r.visible = false
	_coin_root.add_child(_side_coin_r)

	# 4 orbiting diamond sparkles catching the light
	_orbit_sparkles = Node3D.new()
	_coin_root.add_child(_orbit_sparkles)
	var spark_mat: StandardMaterial3D = StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.albedo_color = Color("#FFF6C4")
	var spark_mesh: BoxMesh = BoxMesh.new()
	spark_mesh.size = Vector3(0.11, 0.11, 0.11)
	for i: int in range(4):
		var sp: MeshInstance3D = MeshInstance3D.new()
		sp.mesh = spark_mesh
		sp.material_override = spark_mat
		var ang: float = float(i) * (TAU / 4.0)
		sp.position = Vector3(cos(ang) * 1.05, sin(ang * 2.0) * 0.28, sin(ang) * 0.72)
		sp.rotation_degrees = Vector3(45.0, 45.0, 0.0)
		_orbit_sparkles.add_child(sp)

	# Warm-up 3D emerald-gold star for 0-coin (<20m) focus sessions
	_warmup_star = _build_3d_warmup_star()
	_warmup_star.visible = false
	_coin_root.add_child(_warmup_star)


func _build_3d_coin_mesh(scale_mul: float) -> Node3D:
	var coin: Node3D = Node3D.new()
	coin.scale = Vector3(scale_mul, scale_mul, scale_mul)

	var mat_face: StandardMaterial3D = StandardMaterial3D.new()
	mat_face.albedo_color = Color("#FFD447")
	mat_face.metallic = 0.28
	mat_face.roughness = 0.24
	mat_face.metallic_specular = 0.80
	mat_face.emission_enabled = true
	mat_face.emission = Color("#FFAE19")
	mat_face.emission_energy_multiplier = 0.22

	var mat_rim: StandardMaterial3D = StandardMaterial3D.new()
	mat_rim.albedo_color = Color("#E59F18")
	mat_rim.metallic = 0.34
	mat_rim.roughness = 0.22
	mat_rim.metallic_specular = 0.85
	mat_rim.emission_enabled = true
	mat_rim.emission = Color("#D9820B")
	mat_rim.emission_energy_multiplier = 0.14

	var mat_star: StandardMaterial3D = StandardMaterial3D.new()
	mat_star.albedo_color = Color("#FFF4B8")
	mat_star.metallic = 0.20
	mat_star.roughness = 0.18
	mat_star.metallic_specular = 0.90
	mat_star.emission_enabled = true
	mat_star.emission = Color("#FFD95A")
	mat_star.emission_energy_multiplier = 0.32

	# Main thick body cylinder (faces along +/-Z)
	var body_mesh: CylinderMesh = CylinderMesh.new()
	body_mesh.top_radius = 0.72
	body_mesh.bottom_radius = 0.72
	body_mesh.height = 0.14
	body_mesh.radial_segments = 32
	var body_mi: MeshInstance3D = MeshInstance3D.new()
	body_mi.mesh = body_mesh
	body_mi.material_override = mat_rim
	body_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	coin.add_child(body_mi)

	# Slightly raised gleaming inner face discs (front & back)
	var face_mesh: CylinderMesh = CylinderMesh.new()
	face_mesh.top_radius = 0.58
	face_mesh.bottom_radius = 0.58
	face_mesh.height = 0.152
	face_mesh.radial_segments = 32
	var face_mi: MeshInstance3D = MeshInstance3D.new()
	face_mi.mesh = face_mesh
	face_mi.material_override = mat_face
	face_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	coin.add_child(face_mi)

	# Raised beveled rim torus on both faces
	var torus_mesh: TorusMesh = TorusMesh.new()
	torus_mesh.inner_radius = 0.56
	torus_mesh.outer_radius = 0.74
	torus_mesh.rings = 32
	torus_mesh.ring_segments = 12
	for sz_sign: float in [-1.0, 1.0]:
		var rim_mi: MeshInstance3D = MeshInstance3D.new()
		rim_mi.mesh = torus_mesh
		rim_mi.material_override = mat_rim
		rim_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		rim_mi.position = Vector3(0.0, 0.0, sz_sign * 0.055)
		rim_mi.scale = Vector3(1.0, 0.42, 1.0)
		coin.add_child(rim_mi)

	# 16 milled golden edge ridges catching specular glints as it spins
	var ridge_mesh: BoxMesh = BoxMesh.new()
	ridge_mesh.size = Vector3(0.038, 0.038, 0.135)
	for i: int in range(16):
		var ang: float = float(i) * (TAU / 16.0)
		var r_mi: MeshInstance3D = MeshInstance3D.new()
		r_mi.mesh = ridge_mesh
		r_mi.material_override = mat_star
		r_mi.position = Vector3(cos(ang) * 0.73, sin(ang) * 0.73, 0.0)
		r_mi.rotation = Vector3(0.0, 0.0, ang)
		coin.add_child(r_mi)

	# Embossed 3D 5-pointed star on BOTH +Z and -Z faces
	var arm_mesh: PrismMesh = PrismMesh.new()
	arm_mesh.size = Vector3(0.22, 0.34, 0.055)
	var cap_mesh: CylinderMesh = CylinderMesh.new()
	cap_mesh.top_radius = 0.14
	cap_mesh.bottom_radius = 0.16
	cap_mesh.height = 0.055
	cap_mesh.radial_segments = 10
	for z_dir: float in [-1.0, 1.0]:
		var star_grp: Node3D = Node3D.new()
		star_grp.position = Vector3(0.0, 0.0, z_dir * 0.088)
		coin.add_child(star_grp)
		var cap_mi: MeshInstance3D = MeshInstance3D.new()
		cap_mi.mesh = cap_mesh
		cap_mi.material_override = mat_star
		cap_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		star_grp.add_child(cap_mi)
		for k: int in range(5):
			var a: float = float(k) * (TAU / 5.0)
			var arm_mi: MeshInstance3D = MeshInstance3D.new()
			arm_mi.mesh = arm_mesh
			arm_mi.material_override = mat_star
			arm_mi.position = Vector3(sin(a) * 0.21, cos(a) * 0.21, 0.0)
			arm_mi.rotation = Vector3(0.0, 0.0, -a)
			star_grp.add_child(arm_mi)

	return coin


func _build_3d_warmup_star() -> Node3D:
	var grp: Node3D = Node3D.new()
	var mat_sage: StandardMaterial3D = StandardMaterial3D.new()
	mat_sage.albedo_color = Color("#74B857")
	mat_sage.roughness = 0.28
	mat_sage.metallic_specular = 0.65
	mat_sage.emission_enabled = true
	mat_sage.emission = Color("#5AA140")
	mat_sage.emission_energy_multiplier = 0.22

	var mat_core: StandardMaterial3D = StandardMaterial3D.new()
	mat_core.albedo_color = Color("#FFE37E")
	mat_core.roughness = 0.22
	mat_core.emission_enabled = true
	mat_core.emission = Color("#FFCC33")
	mat_core.emission_energy_multiplier = 0.30

	var core_mesh: SphereMesh = SphereMesh.new()
	core_mesh.radius = 0.30
	core_mesh.height = 0.60
	var core_mi: MeshInstance3D = MeshInstance3D.new()
	core_mi.mesh = core_mesh
	core_mi.material_override = mat_core
	core_mi.scale = Vector3(1.0, 1.0, 0.55)
	grp.add_child(core_mi)

	var arm_mesh: PrismMesh = PrismMesh.new()
	arm_mesh.size = Vector3(0.36, 0.56, 0.22)
	for k: int in range(5):
		var a: float = float(k) * (TAU / 5.0)
		var arm_mi: MeshInstance3D = MeshInstance3D.new()
		arm_mi.mesh = arm_mesh
		arm_mi.material_override = mat_sage
		arm_mi.position = Vector3(sin(a) * 0.38, cos(a) * 0.38, 0.0)
		arm_mi.rotation = Vector3(0.0, 0.0, -a)
		grp.add_child(arm_mi)

	return grp


func _draw_sunburst_rays() -> void:
	if _rays_bg == null:
		return
	var sz: Vector2 = _rays_bg.size
	var center: Vector2 = sz * 0.5
	var max_r: float = minf(sz.x, sz.y) * 0.49
	var is_gold: bool = _target_coins > 0

	# Soft radial glow disc
	var glow_col: Color = Color(1.0, 0.85, 0.35, 0.26) if is_gold else Color(0.45, 0.78, 0.38, 0.20)
	_rays_bg.draw_circle(center, max_r * 0.78, glow_col)
	var inner_col: Color = Color(1.0, 0.94, 0.62, 0.32) if is_gold else Color(0.75, 0.94, 0.65, 0.25)
	_rays_bg.draw_circle(center, max_r * 0.50, inner_col)

	# 12 rotating sunburst wedges
	var ray_col: Color = Color(1.0, 0.82, 0.22, 0.22) if is_gold else Color(0.46, 0.76, 0.36, 0.16)
	var ray_count: int = 12
	var wedge_half: float = 0.11
	for i: int in range(ray_count):
		var a: float = _ray_angle + float(i) * (TAU / float(ray_count))
		var p1: Vector2 = center + Vector2(cos(a - wedge_half), sin(a - wedge_half)) * max_r
		var p2: Vector2 = center + Vector2(cos(a + wedge_half), sin(a + wedge_half)) * max_r
		_rays_bg.draw_colored_polygon(PackedVector2Array([center, p1, p2]), ray_col)


func _on_coin_stage_gui_input(event: InputEvent) -> void:
	var tapped: bool = false
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		tapped = true
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		tapped = true
	if tapped and not _closing:
		_spin_boost = 9.0
		SoundManager.play_coin_ping(randf_range(0.96, 1.08))
		if _coin_root != null:
			var ptw: Tween = create_tween()
			_coin_root.scale = Vector3(1.16, 1.16, 1.16)
			ptw.tween_property(_coin_root, "scale", Vector3.ONE, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		_spawn_confetti_burst(14, true)
		_coin_stage.accept_event()


func _ensure_3d_coin_scene() -> void:
	if _coin_scene_built or _viewport_container == null:
		return
	_sub_viewport = SubViewport.new()
	_sub_viewport.name = "Coin3DViewport"
	_sub_viewport.size = Vector2i(256, 256)
	_sub_viewport.transparent_bg = true
	_sub_viewport.own_world_3d = true
	_sub_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_sub_viewport.msaa_3d = Viewport.MSAA_DISABLED if OS.has_feature("web") else Viewport.MSAA_2X
	_viewport_container.add_child(_sub_viewport)
	_build_3d_coin_scene()
	_coin_scene_built = true


func show_celebration(reward_coins: int, minutes: int) -> void:
	_ensure_3d_coin_scene()
	if _card != null:
		_card.custom_minimum_size.x = clampf(get_viewport_rect().size.x - 32.0, 356.0, 420.0)
	_closing = false
	_target_coins = max(0, reward_coins)
	_shown_coins = 0
	_count_timer = 0.0
	_anim_time = 0.0
	_spin_angle = 0.0
	_spin_boost = 11.0
	_counting = _target_coins > 0

	# Configure 3D hero stage
	if _hero_coin != null:
		_hero_coin.visible = _target_coins > 0
	if _side_coin_l != null:
		_side_coin_l.visible = _target_coins >= 2
	if _side_coin_r != null:
		_side_coin_r.visible = _target_coins >= 2
	if _orbit_sparkles != null:
		_orbit_sparkles.visible = _target_coins > 0
	if _warmup_star != null:
		_warmup_star.visible = _target_coins == 0
	if _coin_root != null:
		_coin_root.position = Vector3.ZERO
		_coin_root.scale = Vector3(0.15, 0.15, 0.15)
		var ctw: Tween = create_tween()
		ctw.tween_property(_coin_root, "scale", Vector3(1.15, 1.15, 1.15), 0.34).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		ctw.tween_property(_coin_root, "scale", Vector3.ONE, 0.16).set_ease(Tween.EASE_IN_OUT)

	if _sub_lbl != null:
		_sub_lbl.text = "Quick focus complete!" if minutes <= 0 else ("You focused for %d min!" % minutes)
	if _streak_lbl != null:
		_streak_lbl.text = "%dd" % SaveManager.streak_days
	if _mins_lbl != null:
		_mins_lbl.text = "%dm" % SaveManager.total_study_minutes

	if _target_coins > 0:
		_reward_panel.add_theme_stylebox_override("panel", CozyUITheme.make_box(Color("#FFF1C2"), CozyUITheme.COL_GOLD_DARK, 18, 2, 16, 12, false))
		_reward_icon.visible = true
		_reward_lbl.add_theme_font_size_override("font_size", 24)
		_reward_lbl.add_theme_color_override("font_color", CozyUITheme.COL_GOLD_DARK)
		_reward_lbl.text = "+0 Coins"
	else:
		_reward_panel.add_theme_stylebox_override("panel", CozyUITheme.make_box(Color("#E3F1DF"), CozyUITheme.COL_SAGE, 18, 2, 14, 12, false))
		_reward_icon.visible = false
		_reward_lbl.add_theme_font_size_override("font_size", 14)
		_reward_lbl.add_theme_color_override("font_color", Color("#3D6E35"))
		_reward_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_reward_lbl.text = "Great warm-up! Study 20+ min to earn coins."

	if _collect_btn != null:
		_collect_btn.disabled = false

	visible = true
	_backdrop.color.a = 0.0
	_card.pivot_offset = _card.size * 0.5 if _card.size.x > 10.0 else Vector2(169, 210)
	_card.scale = Vector2(0.45, 0.45)
	_card.modulate.a = 0.0

	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(_backdrop, "color:a", 0.58, 0.25)
	tw.tween_property(_card, "modulate:a", 1.0, 0.22)
	tw.tween_property(_card, "scale", Vector2(1.06, 1.06), 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.chain().tween_property(_card, "scale", Vector2(1.0, 1.0), 0.14).set_ease(Tween.EASE_IN_OUT)

	_spawn_confetti_burst(34, false)


func _spawn_confetti_burst(count: int, append_mode: bool = false) -> void:
	if not append_mode:
		_particles.clear()
	var vp: Vector2 = get_viewport_rect().size
	var origin: Vector2 = vp * 0.5
	if append_mode and _coin_stage != null:
		origin = _coin_stage.get_global_rect().get_center()
	for i: int in range(count):
		var ang: float = randf() * TAU
		var spd: float = randf_range(160.0, 440.0) if not append_mode else randf_range(90.0, 260.0)
		var is_coin: bool = (append_mode or (i % 4 == 0 and _target_coins > 0))
		_particles.append({
			"pos": origin + Vector2(randf_range(-22.0, 22.0), randf_range(-22.0, 22.0)),
			"vel": Vector2(cos(ang) * spd, sin(ang) * spd - randf_range(120.0, 270.0)),
			"size": randf_range(9.0, 14.0) if is_coin else randf_range(7.0, 12.0),
			"rot": randf() * TAU,
			"vrot": randf_range(-8.0, 8.0),
			"life": 0.0,
			"max_life": randf_range(1.2, 2.2),
			"color": Color("#F6C445") if is_coin else CONFETTI_COLORS[i % CONFETTI_COLORS.size()],
			"is_coin": is_coin,
		})
	_fx_layer.queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_anim_time += delta
	_ray_angle += delta * (0.45 + _spin_boost * 0.08)
	if _rays_bg != null:
		_rays_bg.queue_redraw()

	# Smooth turbo spin decaying to majestic showcase spin
	_spin_angle += delta * (STEADY_SPIN_SPEED + _spin_boost)
	_spin_boost *= exp(-2.8 * delta)
	if _spin_boost < 0.02:
		_spin_boost = 0.0

	var tilt_x: float = sin(_anim_time * 2.0) * 0.22
	var tilt_z: float = sin(_anim_time * 1.4) * 0.09
	var bob_y: float = sin(_anim_time * 3.0) * 0.06

	if _hero_coin != null and _hero_coin.visible:
		_hero_coin.rotation = Vector3(tilt_x, _spin_angle, tilt_z)
		_hero_coin.position.y = bob_y
	if _side_coin_l != null and _side_coin_l.visible:
		_side_coin_l.rotation = Vector3(-tilt_x * 0.7, _spin_angle * 0.92 + 0.8, 0.14)
		_side_coin_l.position.y = -0.08 + sin(_anim_time * 3.0 + 1.2) * 0.06
	if _side_coin_r != null and _side_coin_r.visible:
		_side_coin_r.rotation = Vector3(-tilt_x * 0.7, _spin_angle * 0.92 - 0.8, -0.14)
		_side_coin_r.position.y = -0.08 + sin(_anim_time * 3.0 + 2.4) * 0.06
	if _orbit_sparkles != null and _orbit_sparkles.visible:
		_orbit_sparkles.rotation.y = _anim_time * 1.35
		_orbit_sparkles.rotation.z = sin(_anim_time * 1.1) * 0.18
	if _warmup_star != null and _warmup_star.visible:
		_warmup_star.rotation = Vector3(tilt_x * 0.8, _spin_angle * 0.85, tilt_z)
		_warmup_star.position.y = bob_y

	if _counting:
		_count_timer += delta
		var step_dt: float = clampf(0.45 / maxf(float(_target_coins), 1.0), 0.08, 0.24)
		if _count_timer >= step_dt:
			_count_timer = 0.0
			_shown_coins += 1
			SoundManager.play_coin_ping(0.94 + float(_shown_coins) * 0.06)
			var noun: String = "Coin" if _shown_coins == 1 else "Coins"
			_reward_lbl.text = "+%d %s" % [_shown_coins, noun]
			_reward_panel.pivot_offset = _reward_panel.size * 0.5
			var pt: Tween = create_tween()
			_reward_panel.scale = Vector2(1.10, 1.10)
			pt.tween_property(_reward_panel, "scale", Vector2(1.0, 1.0), 0.14).set_ease(Tween.EASE_OUT)
			if _shown_coins >= _target_coins:
				_counting = false

	var alive: Array[Dictionary] = []
	for p: Dictionary in _particles:
		var life: float = float(p["life"]) + delta
		if life < float(p["max_life"]):
			var vel: Vector2 = p["vel"] as Vector2
			vel.y += 520.0 * delta
			vel.x *= exp(-1.1 * delta)
			p["vel"] = vel
			p["pos"] = (p["pos"] as Vector2) + vel * delta
			p["rot"] = float(p["rot"]) + float(p["vrot"]) * delta
			p["life"] = life
			alive.append(p)
	_particles = alive
	if _fx_layer != null:
		_fx_layer.queue_redraw()


func _draw_particles() -> void:
	for p: Dictionary in _particles:
		var life_t: float = clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var col: Color = p["color"] as Color
		col.a = clampf(1.0 - life_t * life_t, 0.0, 1.0)
		var pos: Vector2 = p["pos"] as Vector2
		var sz: float = float(p["size"])
		if bool(p["is_coin"]):
			_fx_layer.draw_circle(pos, sz * 0.58, col)
			var inner: Color = Color(1.0, 0.96, 0.72, col.a)
			_fx_layer.draw_circle(pos, sz * 0.34, inner)
		else:
			var rot: float = float(p["rot"])
			_fx_layer.draw_set_transform(pos, rot, Vector2.ONE)
			_fx_layer.draw_rect(Rect2(-sz * 0.5, -sz * 0.32, sz, sz * 0.64), col, true)
	_fx_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _on_collect_pressed() -> void:
	if _closing:
		return
	_closing = true
	SoundManager.play_buy()
	if _collect_btn != null:
		_collect_btn.disabled = true

	# Upward victory flip-spin on the 3D coin!
	_spin_boost = 14.0
	if _coin_root != null:
		var vtw: Tween = create_tween().set_parallel(true)
		vtw.tween_property(_coin_root, "position:y", 1.2, 0.28).set_ease(Tween.EASE_OUT)
		vtw.tween_property(_coin_root, "scale", Vector3(0.2, 0.2, 0.2), 0.28)

	# Spawn flying coin burst toward top-left coin pill!
	var burst_count: int = clampi(_target_coins, 0, 6)
	var vp: Vector2 = get_viewport_rect().size
	var origin: Vector2 = vp * 0.5
	var target_pos: Vector2 = Vector2(48.0, 38.0)
	for i: int in range(burst_count):
		var c: TextureRect = CozyUITheme.make_icon_rect("coin", 26)
		c.position = origin + Vector2(randf_range(-28.0, 28.0), randf_range(-16.0, 16.0))
		c.z_index = 20
		add_child(c)
		_fly_coins.append(c)
		var ftw: Tween = create_tween()
		ftw.tween_interval(float(i) * 0.06)
		ftw.tween_property(c, "position", target_pos, 0.42).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_QUAD)
		ftw.parallel().tween_property(c, "scale", Vector2(0.6, 0.6), 0.42)
		ftw.tween_callback(func() -> void:
			if is_instance_valid(c):
				c.queue_free()
		)

	var out_tw: Tween = create_tween().set_parallel(true)
	out_tw.tween_property(_card, "scale", Vector2(0.85, 0.85), 0.24)
	out_tw.tween_property(_card, "modulate:a", 0.0, 0.22)
	out_tw.tween_property(_backdrop, "color:a", 0.0, 0.26)
	out_tw.chain().tween_interval(0.22 if burst_count > 0 else 0.02)
	out_tw.chain().tween_callback(func() -> void:
		_particles.clear()
		_fly_coins.clear()
		visible = false
		_closing = false
		collected.emit()
	)
