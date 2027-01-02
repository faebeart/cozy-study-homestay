extends Node3D

signal placement_changed(valid: bool, gx: int, gz: int)
signal object_selected(uid: int, item_id: String)
signal selection_cleared()
signal pet_tapped(pet_id: String)

const GRID_SIZE: int = 16
const HALF_GRID: float = float(GRID_SIZE) * 0.5
const TILE_SIZE: float = 1.0
const FIREFLY_COUNT: int = 24
const DAY_SUN_ENERGY_WEB: float = 0.58
const DAY_SUN_ENERGY_NATIVE: float = 0.78
const DAY_AMBIENT_ENERGY_WEB: float = 0.42
const DAY_AMBIENT_ENERGY_NATIVE: float = 0.48
const DAY_FILL_ENERGY_WEB: float = 0.10
const DAY_FILL_ENERGY_NATIVE: float = 0.16

var iso_camera: Node3D = null

var _env: Environment = null
var _sun_light: DirectionalLight3D = null
var _fill_light: DirectionalLight3D = null
var _is_night: bool = false
var _night_factor: float = 0.0
var _night_tween: Tween = null

var _glow_materials: Array[BaseMaterial3D] = []
var _night_lights: Array[OmniLight3D] = []
var _fireflies_root: Node3D = null
var _firefly_mmi: MultiMeshInstance3D = null
var _firefly_mm: MultiMesh = null
var _fireflies: Array[Dictionary] = []
var _prime_color_shader: Shader = null
var _prime_mat_cache: Dictionary = {}

var _objects_root: Node3D = null
var _pets_root: Node3D = null
var _bg_decor_root: Node3D = null
var _neighbors_root: Node3D = null
var _neighbor_slots: Dictionary = {} # friend_code -> Vector3 center
var _own_nameplate: Label3D = null
var _plot_mat: ShaderMaterial = null
var _rim_mat: StandardMaterial3D = null
var _pet_actors: Dictionary = {} # pet_id -> Node3D (pet_actor)
var _habitat_pets: Dictionary = {} # host_uid (int) -> Node3D (pet_actor)
var _grid_overlay: MeshInstance3D = null
var _ghost_root: Node3D = null
var _ghost_model_holder: Node3D = null
var _ghost_pad: MeshInstance3D = null
var _ghost_pad_mat: StandardMaterial3D = null
var _selection_pad: MeshInstance3D = null

var occupancy: Dictionary = {} # Vector2i -> uid
var placed_nodes: Dictionary = {} # uid -> Node3D
var placed_data: Dictionary = {} # uid -> Dictionary

var _swing_seats: Array[Dictionary] = [] # { "node": Node3D, "uid": int, "phase": float, "angle": float, "vel": float }
var _camp_flames: Array[Dictionary] = [] # { "node": Node3D, "uid": int, "phase": float, "light": OmniLight3D, "mats": Array }
var _anim_time: float = 0.0

# Placement / Move state
var _placement_active: bool = false
var _is_moving_existing: bool = false
var _moving_uid: int = -1
var _active_item_id: String = ""
var _ghost_gx: int = 7
var _ghost_gz: int = 7
var _ghost_rot: int = 0
var _ghost_valid: bool = false
var _ghost_park_garage_uid: int = -1

# Selection state
var _selected_uid: int = -1
var showcase_mode: bool = false


const NEIGHBOR_OFFSETS: Array[Vector3] = [
	Vector3(18.0, 0.0, 0.0),
	Vector3(-18.0, 0.0, 0.0),
	Vector3(0.0, 0.0, -18.0),
	Vector3(0.0, 0.0, 18.0),
	Vector3(18.0, 0.0, -18.0),
	Vector3(-18.0, 0.0, -18.0),
	Vector3(18.0, 0.0, 18.0),
	Vector3(-18.0, 0.0, 18.0),
]


func _ready() -> void:
	_setup_environment()
	_setup_lights()
	_setup_meadow()
	_setup_decor_surroundings()
	_setup_fireflies()
	_setup_grid_overlay()
	_setup_ghost_and_selection()

	_objects_root = Node3D.new()
	_objects_root.name = "PlacedObjects"
	add_child(_objects_root)

	_pets_root = Node3D.new()
	_pets_root.name = "Pets"
	add_child(_pets_root)

	_neighbors_root = Node3D.new()
	_neighbors_root.name = "Neighbors"
	add_child(_neighbors_root)

	iso_camera = Node3D.new()
	iso_camera.name = "IsoCamera"
	iso_camera.set_script(load("res://scripts/iso_camera.gd"))
	add_child(iso_camera)
	iso_camera.ground_tapped.connect(_on_ground_tapped)

	SaveManager.friends_changed.connect(rebuild_neighbors)
	CloudSync.friends_refreshed.connect(func(_ok: bool) -> void: rebuild_neighbors())
	SaveManager.stats_changed.connect(_refresh_own_nameplate)

	rebuild_from_save()
	set_night_mode(SaveManager.is_night, true)


func _process(delta: float) -> void:
	_anim_time += delta
	var dt_sw: float = minf(delta, 0.05)
	for i: int in range(_swing_seats.size() - 1, -1, -1):
		var entry: Dictionary = _swing_seats[i]
		var seat_obj: Variant = entry.get("node", null)
		if seat_obj == null or not is_instance_valid(seat_obj):
			_swing_seats.remove_at(i)
			continue
		var seat: Node3D = seat_obj as Node3D
		var phase: float = float(entry.get("phase", 0.0))
		var angle: float = float(entry.get("angle", 0.0))
		var vel: float = float(entry.get("vel", 0.0))
		var breeze: float = sin(_anim_time * 1.75 + phase) * 0.55
		var accel: float = -7.84 * angle - 1.15 * vel + breeze
		vel += accel * dt_sw
		angle = clampf(angle + vel * dt_sw, -0.78, 0.78)
		entry["angle"] = angle
		entry["vel"] = vel
		seat.rotation.x = angle

	# Organic flickering campfire flames + warm hearth light + blazing flame emission
	for i: int in range(_camp_flames.size() - 1, -1, -1):
		var fentry: Dictionary = _camp_flames[i]
		var f_obj: Variant = fentry.get("node", null)
		if f_obj == null or not is_instance_valid(f_obj):
			_camp_flames.remove_at(i)
			continue
		var fn: Node3D = f_obj as Node3D
		var fph: float = float(fentry.get("phase", 0.0))
		var fwave: float = sin(_anim_time * 11.0 + fph) * 0.08 + sin(_anim_time * 19.3 + fph * 1.7) * 0.05
		fn.scale = Vector3(1.0 - fwave * 0.45, 1.0 + fwave * 1.35, 1.0 - fwave * 0.45)
		var base_em: float = lerpf(0.65, 2.85, _night_factor)
		var flick_em: float = fwave * lerpf(0.35, 2.2, _night_factor)
		for fm_var: Variant in (fentry.get("mats", []) as Array):
			if fm_var is BaseMaterial3D:
				(fm_var as BaseMaterial3D).emission_energy_multiplier = maxf(0.25, base_em + flick_em)
		var l_obj: Variant = fentry.get("light", null)
		if l_obj != null and is_instance_valid(l_obj):
			var ol: OmniLight3D = l_obj as OmniLight3D
			if ol.visible:
				ol.light_energy = lerpf(0.0, 1.85 + fwave * 2.2, _night_factor)

	# Animate cozy drifting fireflies at night (single batched MultiMeshInstance3D draw call!)
	if _firefly_mmi != null and _firefly_mm != null:
		if _night_factor <= 0.02:
			if _firefly_mmi.visible:
				_firefly_mmi.visible = false
		else:
			if not _firefly_mmi.visible:
				_firefly_mmi.visible = true
			for i: int in range(_fireflies.size()):
				var ff: Dictionary = _fireflies[i]
				var base_p: Vector3 = ff["base"] as Vector3
				var ph: float = float(ff["phase"])
				var sp: float = float(ff["speed"])
				var pos: Vector3 = base_p + Vector3(
					sin(_anim_time * sp + ph) * 0.95,
					sin(_anim_time * sp * 1.4 + ph * 1.7) * 0.34,
					cos(_anim_time * sp * 0.85 + ph * 1.2) * 0.95
				)
				var blink: float = (0.35 + 0.65 * (0.5 + 0.5 * sin(_anim_time * 3.1 + ph * 2.3))) * _night_factor
				var sc: float = 0.75 + 0.55 * blink
				_firefly_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc, sc)), pos))
				_firefly_mm.set_instance_color(i, Color(1.0, 0.92, 0.45, clampf(blink, 0.0, 1.0)))


func _setup_environment() -> void:
	# Zero-rebake solid sky color & color ambient for silky-smooth Day/Night transitions on mobile!
	var is_web: bool = OS.has_feature("web")
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color("#7CC7EE")
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color("#E2EEF9")
	_env.ambient_light_energy = DAY_AMBIENT_ENERGY_WEB if is_web else DAY_AMBIENT_ENERGY_NATIVE
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 0.92
	_env.adjustment_enabled = false
	_env.glow_enabled = not is_web
	_env.glow_intensity = 0.42
	_env.glow_bloom = 0.12

	var we: WorldEnvironment = WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = _env
	add_child(we)


func _setup_lights() -> void:
	var is_web: bool = OS.has_feature("web")
	_sun_light = DirectionalLight3D.new()
	_sun_light.name = "CozySun"
	_sun_light.light_color = Color("#FFF4E0")
	_sun_light.light_energy = DAY_SUN_ENERGY_WEB if is_web else DAY_SUN_ENERGY_NATIVE
	_sun_light.light_specular = 0.18
	_sun_light.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	_sun_light.shadow_enabled = true
	_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun_light.shadow_blur = 1.4
	_sun_light.shadow_bias = 0.04
	_sun_light.shadow_normal_bias = 1.6
	_sun_light.directional_shadow_max_distance = 28.0
	add_child(_sun_light)

	_fill_light = DirectionalLight3D.new()
	_fill_light.name = "SkyFill"
	_fill_light.light_color = Color("#C4E0F8")
	_fill_light.light_energy = DAY_FILL_ENERGY_WEB if is_web else DAY_FILL_ENERGY_NATIVE
	_fill_light.light_specular = 0.0
	_fill_light.rotation_degrees = Vector3(-35.0, 145.0, 0.0)
	_fill_light.shadow_enabled = false
	add_child(_fill_light)


func _setup_fireflies() -> void:
	_fireflies_root = Node3D.new()
	_fireflies_root.name = "Fireflies"
	add_child(_fireflies_root)

	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 0.065
	sphere.height = 0.13
	sphere.radial_segments = 6
	sphere.rings = 4

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE

	_firefly_mm = MultiMesh.new()
	_firefly_mm.transform_format = MultiMesh.TRANSFORM_3D
	_firefly_mm.use_colors = true
	_firefly_mm.mesh = sphere
	_firefly_mm.instance_count = FIREFLY_COUNT

	_firefly_mmi = MultiMeshInstance3D.new()
	_firefly_mmi.name = "FireflyBatch"
	_firefly_mmi.multimesh = _firefly_mm
	_firefly_mmi.material_override = mat
	_firefly_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_firefly_mmi.visible = false
	_fireflies_root.add_child(_firefly_mmi)

	for i: int in range(FIREFLY_COUNT):
		var base_p: Vector3 = Vector3(randf_range(-7.2, 7.2), randf_range(0.55, 2.05), randf_range(-7.2, 7.2))
		_firefly_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, base_p))
		_firefly_mm.set_instance_color(i, Color(1.0, 0.92, 0.45, 0.0))
		_fireflies.append({
			"base": base_p,
			"phase": randf() * TAU,
			"speed": randf_range(0.45, 0.95),
		})


func set_night_mode(night: bool, instant: bool = false) -> void:
	_is_night = night
	var target: float = 1.0 if night else 0.0
	if _night_tween != null:
		_night_tween.kill()
	if night:
		for ol: OmniLight3D in _night_lights:
			if is_instance_valid(ol):
				ol.visible = true
	if instant:
		_apply_night_factor(target)
		if not night:
			for ol: OmniLight3D in _night_lights:
				if is_instance_valid(ol):
					ol.visible = false
	else:
		_night_tween = create_tween()
		_night_tween.tween_method(_apply_night_factor, _night_factor, target, 0.65).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		if not night:
			_night_tween.tween_callback(func() -> void:
				for ol: OmniLight3D in _night_lights:
					if is_instance_valid(ol):
						ol.visible = false
			)


func _apply_night_factor(f: float) -> void:
	_night_factor = f
	var is_web: bool = OS.has_feature("web")
	var day_sun: float = DAY_SUN_ENERGY_WEB if is_web else DAY_SUN_ENERGY_NATIVE
	var day_amb: float = DAY_AMBIENT_ENERGY_WEB if is_web else DAY_AMBIENT_ENERGY_NATIVE
	var day_fill: float = DAY_FILL_ENERGY_WEB if is_web else DAY_FILL_ENERGY_NATIVE
	if _env != null:
		_env.background_color = Color("#7CC7EE").lerp(Color("#162344"), f)
		_env.ambient_light_color = Color("#E2EEF9").lerp(Color("#41598F"), f)
		_env.ambient_light_energy = lerpf(day_amb, 0.38, f)
		_env.tonemap_exposure = lerpf(0.92, 1.00, f)
		_env.glow_intensity = lerpf(0.42, 0.98, f)
		_env.glow_bloom = lerpf(0.12, 0.25, f)
	if _sun_light != null:
		_sun_light.light_color = Color("#FFF4E0").lerp(Color("#9BB8F0"), f)
		_sun_light.light_energy = lerpf(day_sun, 0.40, f)
	if _fill_light != null:
		_fill_light.light_color = Color("#C4E0F8").lerp(Color("#3C5280"), f)
		_fill_light.light_energy = lerpf(day_fill, 0.18, f)
	var emit_strength: float = lerpf(0.65, 3.8, f)
	for gm: BaseMaterial3D in _glow_materials:
		if is_instance_valid(gm):
			gm.emission_energy_multiplier = emit_strength
	var omni_e: float = lerpf(0.0, 1.65, f)
	for ol: OmniLight3D in _night_lights:
		if is_instance_valid(ol):
			ol.light_energy = omni_e
	if _firefly_mmi != null:
		_firefly_mmi.visible = f > 0.02


func _setup_meadow() -> void:
	var outer_mesh: PlaneMesh = PlaneMesh.new()
	outer_mesh.size = Vector2(110.0, 110.0)
	var outer_mat: StandardMaterial3D = StandardMaterial3D.new()
	outer_mat.albedo_color = Color("#5CA43E")
	outer_mat.roughness = 0.96
	outer_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var outer_grass: MeshInstance3D = MeshInstance3D.new()
	outer_grass.name = "OuterMeadow"
	outer_grass.mesh = outer_mesh
	outer_grass.material_override = outer_mat
	outer_grass.position.y = -0.08
	add_child(outer_grass)

	var plot_mesh: PlaneMesh = PlaneMesh.new()
	plot_mesh.size = Vector2(float(GRID_SIZE), float(GRID_SIZE))
	var plot_shader: Shader = Shader.new()
	plot_shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_disabled;

uniform vec3 color_a : source_color = vec3(0.45, 0.74, 0.29);
uniform vec3 color_b : source_color = vec3(0.41, 0.695, 0.265);
uniform vec3 border_col : source_color = vec3(0.60, 0.81, 0.44);

void fragment() {
	vec2 tile_uv = UV * 16.0;
	vec2 cell = floor(tile_uv);
	float checker = mod(cell.x + cell.y, 2.0);
	vec3 col = mix(color_a, color_b, checker);
	float edge = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	if (edge < 0.012) {
		col = border_col;
	}
	ALBEDO = col;
	ROUGHNESS = 0.95;
}
"""
	var plot_mat: ShaderMaterial = ShaderMaterial.new()
	plot_mat.shader = plot_shader
	_plot_mat = plot_mat
	var plot: MeshInstance3D = MeshInstance3D.new()
	plot.name = "BuildablePlot"
	plot.mesh = plot_mesh
	plot.material_override = plot_mat
	plot.position.y = 0.0
	add_child(plot)

	var rim_mat: StandardMaterial3D = StandardMaterial3D.new()
	rim_mat.albedo_color = Color("#87B85B")
	rim_mat.roughness = 0.95
	_rim_mat = rim_mat
	var rim_w: float = 0.22
	var rim_h: float = 0.08
	var rim_y: float = -0.055
	var rim_defs: Array = [
		["PlotRimN", Vector3(float(GRID_SIZE) + rim_w * 2.0, rim_h, rim_w), Vector3(0.0, rim_y, -(HALF_GRID + rim_w * 0.5))],
		["PlotRimS", Vector3(float(GRID_SIZE) + rim_w * 2.0, rim_h, rim_w), Vector3(0.0, rim_y, HALF_GRID + rim_w * 0.5)],
		["PlotRimW", Vector3(rim_w, rim_h, float(GRID_SIZE)), Vector3(-(HALF_GRID + rim_w * 0.5), rim_y, 0.0)],
		["PlotRimE", Vector3(rim_w, rim_h, float(GRID_SIZE)), Vector3(HALF_GRID + rim_w * 0.5, rim_y, 0.0)],
	]
	for rd_var: Variant in rim_defs:
		var rd: Array = rd_var as Array
		var rim_mesh: BoxMesh = BoxMesh.new()
		rim_mesh.size = rd[1] as Vector3
		var rim: MeshInstance3D = MeshInstance3D.new()
		rim.name = str(rd[0])
		rim.mesh = rim_mesh
		rim.material_override = rim_mat
		rim.position = rd[2] as Vector3
		add_child(rim)


func _setup_decor_surroundings() -> void:
	var deco_root: Node3D = Node3D.new()
	deco_root.name = "BackgroundDecor"
	_bg_decor_root = deco_root
	add_child(deco_root)

	var spots: Array = [
		["res://assets/models/tree_pine_cute.glb", Vector3(-10.5, -0.08, -9.8), 1.35, 0.4],
		["res://assets/models/tree_apple_cute.glb", Vector3(-11.8, -0.08, -4.5), 1.25, 1.1],
		["res://assets/models/tree_pine_cute.glb", Vector3(-10.8, -0.08, 2.5), 1.18, 2.0],
		["res://assets/models/tree_apple_cute.glb", Vector3(-10.2, -0.08, 9.6), 1.30, 0.8],
		["res://assets/models/tree_pine_cute.glb", Vector3(-4.0, -0.08, -10.8), 1.40, 1.7],
		["res://assets/models/tree_apple_cute.glb", Vector3(2.8, -0.08, -11.0), 1.22, 2.4],
		["res://assets/models/tree_pine_cute.glb", Vector3(9.8, -0.08, -10.6), 1.32, 0.2],
		["res://assets/models/tree_apple_cute.glb", Vector3(11.4, -0.08, -3.5), 1.20, 1.5],
		["res://assets/models/tree_pine_cute.glb", Vector3(10.8, -0.08, 5.2), 1.28, 2.9],
		["res://assets/models/flower_patch.glb", Vector3(-9.6, -0.08, -1.2), 1.10, 0.6],
		["res://assets/models/flower_patch.glb", Vector3(9.8, -0.08, 0.4), 1.10, 1.8],
	]
	for entry: Variant in spots:
		var arr: Array = entry as Array
		var scene: PackedScene = ItemCatalog.load_model_scene(str(arr[0]))
		if scene != null:
			var inst: Node3D = scene.instantiate() as Node3D
			inst.position = arr[1] as Vector3
			var sc: float = float(arr[2])
			inst.scale = Vector3(sc, sc, sc)
			inst.rotation.y = float(arr[3])
			deco_root.add_child(inst)


func _setup_grid_overlay() -> void:
	var im: ImmediateMesh = ImmediateMesh.new()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.98, 0.92, 0.42)

	im.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	var y: float = 0.025
	for i: int in range(GRID_SIZE + 1):
		var p: float = -HALF_GRID + float(i) * TILE_SIZE
		im.surface_add_vertex(Vector3(p, y, -HALF_GRID))
		im.surface_add_vertex(Vector3(p, y, HALF_GRID))
		im.surface_add_vertex(Vector3(-HALF_GRID, y, p))
		im.surface_add_vertex(Vector3(HALF_GRID, y, p))
	im.surface_end()

	_grid_overlay = MeshInstance3D.new()
	_grid_overlay.name = "GridOverlay"
	_grid_overlay.mesh = im
	_grid_overlay.visible = false
	add_child(_grid_overlay)


func _setup_ghost_and_selection() -> void:
	_ghost_root = Node3D.new()
	_ghost_root.name = "GhostPreview"
	_ghost_root.visible = false
	add_child(_ghost_root)

	_ghost_pad_mat = StandardMaterial3D.new()
	_ghost_pad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_pad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_pad_mat.albedo_color = Color(0.24, 0.85, 0.42, 0.55)

	var pad_mesh: PlaneMesh = PlaneMesh.new()
	pad_mesh.size = Vector2(1.0, 1.0)
	_ghost_pad = MeshInstance3D.new()
	_ghost_pad.mesh = pad_mesh
	_ghost_pad.material_override = _ghost_pad_mat
	_ghost_pad.position.y = 0.045
	_ghost_root.add_child(_ghost_pad)

	_ghost_model_holder = Node3D.new()
	_ghost_root.add_child(_ghost_model_holder)

	var sel_mat: StandardMaterial3D = StandardMaterial3D.new()
	sel_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sel_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sel_mat.albedo_color = Color(0.98, 0.80, 0.25, 0.58)
	var sel_mesh: PlaneMesh = PlaneMesh.new()
	sel_mesh.size = Vector2(1.0, 1.0)
	_selection_pad = MeshInstance3D.new()
	_selection_pad.name = "SelectionPad"
	_selection_pad.mesh = sel_mesh
	_selection_pad.material_override = sel_mat
	_selection_pad.position.y = 0.040
	_selection_pad.visible = false
	add_child(_selection_pad)


# ============================================================
# Grid math helpers
# ============================================================
func grid_to_world(gx: int, gz: int, footprint: Vector2i) -> Vector3:
	var wx: float = -HALF_GRID + (float(gx) + float(footprint.x) * 0.5) * TILE_SIZE
	var wz: float = -HALF_GRID + (float(gz) + float(footprint.y) * 0.5) * TILE_SIZE
	return Vector3(wx, 0.0, wz)


func world_to_grid_raw(world_pos: Vector3) -> Vector2i:
	var gx: int = int(floor((world_pos.x + HALF_GRID) / TILE_SIZE))
	var gz: int = int(floor((world_pos.z + HALF_GRID) / TILE_SIZE))
	return Vector2i(gx, gz)


func world_to_grid_clamped(world_pos: Vector3, footprint: Vector2i) -> Vector2i:
	var gx: int = int(round((world_pos.x + HALF_GRID) / TILE_SIZE - float(footprint.x) * 0.5))
	var gz: int = int(round((world_pos.z + HALF_GRID) / TILE_SIZE - float(footprint.y) * 0.5))
	gx = clampi(gx, 0, GRID_SIZE - footprint.x)
	gz = clampi(gz, 0, GRID_SIZE - footprint.y)
	return Vector2i(gx, gz)


func can_place(gx: int, gz: int, footprint: Vector2i, ignore_uid: int = -1) -> bool:
	if gx < 0 or gz < 0 or gx + footprint.x > GRID_SIZE or gz + footprint.y > GRID_SIZE:
		return false
	for x: int in range(gx, gx + footprint.x):
		for z: int in range(gz, gz + footprint.y):
			var cell: Vector2i = Vector2i(x, z)
			if occupancy.has(cell):
				var occ_uid: int = int(occupancy[cell])
				if occ_uid != ignore_uid:
					return false
	return true


func is_cell_walkable(gx: int, gz: int) -> bool:
	if gx < 0 or gz < 0 or gx >= GRID_SIZE or gz >= GRID_SIZE:
		return false
	var cell: Vector2i = Vector2i(gx, gz)
	if not occupancy.has(cell):
		return true
	var uid: int = int(occupancy[cell])
	if placed_data.has(uid):
		var item_id: String = str((placed_data[uid] as Dictionary)["item_id"])
		return item_id == "path_stepping_stones" or item_id == "flower_patch"
	return false


func find_walk_path(from_world: Vector3, to_world: Vector3) -> Array[Vector3]:
	var start: Vector2i = world_to_grid_raw(from_world)
	var goal: Vector2i = world_to_grid_raw(to_world)
	if not is_cell_walkable(goal.x, goal.y):
		return []
	if start == goal:
		return [grid_to_world(goal.x, goal.y, Vector2i(1, 1))]

	var queue: Array[Vector2i] = [start]
	var came_from: Dictionary = {start: start}
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var found: bool = false
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur == goal:
			found = true
			break
		for d: Vector2i in dirs:
			var nxt: Vector2i = cur + d
			if came_from.has(nxt):
				continue
			if not is_cell_walkable(nxt.x, nxt.y):
				continue
			came_from[nxt] = cur
			queue.append(nxt)

	if not found:
		return []

	var cells: Array[Vector2i] = []
	var step: Vector2i = goal
	while step != start:
		cells.append(step)
		step = came_from[step] as Vector2i
	cells.reverse()

	var result: Array[Vector3] = []
	for i: int in range(cells.size()):
		var c: Vector2i = cells[i]
		var wp: Vector3 = grid_to_world(c.x, c.y, Vector2i(1, 1))
		if i == cells.size() - 1:
			wp += Vector3(randf_range(-0.14, 0.14), 0.0, randf_range(-0.14, 0.14))
		result.append(wp)
	return result


func get_random_walkable_pos_near_home(home_pos: Vector3, max_blocks: float = 5.0, from_world: Vector3 = Vector3.INF) -> Vector3:
	var hc: Vector2i = world_to_grid_raw(home_pos)
	var candidates: Array[Vector3] = []

	if from_world.is_finite():
		var start: Vector2i = world_to_grid_raw(from_world)
		var visited: Dictionary = {start: true}
		var queue: Array[Vector2i] = [start]
		var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		var head: int = 0
		while head < queue.size():
			var cur: Vector2i = queue[head]
			head += 1
			var wp: Vector3 = grid_to_world(cur.x, cur.y, Vector2i(1, 1))
			if cur != start and wp.distance_to(home_pos) <= max_blocks:
				candidates.append(wp)
			for d: Vector2i in dirs:
				var nxt: Vector2i = cur + d
				if visited.has(nxt):
					continue
				if not is_cell_walkable(nxt.x, nxt.y):
					continue
				visited[nxt] = true
				queue.append(nxt)
	else:
		var r: int = int(ceil(max_blocks))
		for gx: int in range(max(0, hc.x - r), min(GRID_SIZE, hc.x + r + 1)):
			for gz: int in range(max(0, hc.y - r), min(GRID_SIZE, hc.y + r + 1)):
				if is_cell_walkable(gx, gz):
					var wp2: Vector3 = grid_to_world(gx, gz, Vector2i(1, 1))
					if wp2.distance_to(home_pos) <= max_blocks:
						candidates.append(wp2)

	if candidates.is_empty():
		return _find_nearest_walkable_world(home_pos)
	return candidates[randi() % candidates.size()]


func _find_nearest_walkable_world(origin_pos: Vector3) -> Vector3:
	var oc: Vector2i = world_to_grid_raw(origin_pos)
	var best_pos: Vector3 = origin_pos
	var best_d: float = 99999.0
	for gx: int in range(GRID_SIZE):
		for gz: int in range(GRID_SIZE):
			if is_cell_walkable(gx, gz):
				var d: float = Vector2(gx - oc.x, gz - oc.y).length()
				if d < best_d:
					best_d = d
					best_pos = grid_to_world(gx, gz, Vector2i(1, 1))
	return best_pos


func nudge_pets_out_of_solid_tiles() -> void:
	for pid_var: Variant in _pet_actors.keys():
		var actor: Node3D = _pet_actors[pid_var] as Node3D
		if not is_instance_valid(actor):
			continue
		if actor.pet_kind == "rabbit" or actor.pet_kind == "snail" or actor.pet_kind == "fish":
			continue
		var cell: Vector2i = world_to_grid_raw(actor.position)
		if not is_cell_walkable(cell.x, cell.y):
			actor.position = _find_nearest_walkable_world(actor.position)
			actor.force_repath()
		else:
			actor.force_repath()
	for h_uid_var: Variant in _habitat_pets.keys():
		var h_actor: Node3D = _habitat_pets[h_uid_var] as Node3D
		if not is_instance_valid(h_actor) or h_actor.pet_kind != "dog":
			continue
		if h_actor.has_method("is_in_house") and bool(h_actor.call("is_in_house")):
			continue
		var h_cell: Vector2i = world_to_grid_raw(h_actor.position)
		if not is_cell_walkable(h_cell.x, h_cell.y):
			h_actor.position = _find_nearest_walkable_world(h_actor.position)
			h_actor.force_repath()
		else:
			h_actor.force_repath()


func get_dog_house_door_info(host_uid: int) -> Dictionary:
	if host_uid < 0 or not placed_data.has(host_uid):
		return {"ok": false}
	var ed: Dictionary = placed_data[host_uid] as Dictionary
	var item_id: String = str(ed.get("item_id", ""))
	if not ItemCatalog.is_dog_house(item_id):
		return {"ok": false}
	var rot: int = posmod(int(ed.get("rot", 0)), 4)
	var rot_y: float = float(rot) * (-PI * 0.5)
	var fwd: Vector3 = Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, rot_y)
	var center: Vector3 = grid_to_world(int(ed["gx"]), int(ed["gz"]), Vector2i(1, 1))
	var door_z: float = 0.301 if item_id == "dog_house_lv2" else 0.335
	var peek_pos: Vector3 = center + fwd * (door_z - 0.145)
	var door_step: Vector3 = center + fwd * 0.58
	var entry_pos: Vector3 = center + fwd * 1.0
	var entry_cell: Vector2i = world_to_grid_raw(entry_pos)
	if not is_cell_walkable(entry_cell.x, entry_cell.y):
		entry_pos = _get_front_of_host_spawn_pos(host_uid)
	return {
		"ok": true,
		"center": center,
		"peek_pos": peek_pos,
		"door_step": door_step,
		"entry_pos": entry_pos,
		"yaw": rot_y,
		"item_id": item_id,
	}


func get_home_world_pos(kind: String, host_uid: int = -1) -> Vector3:
	if host_uid >= 0 and placed_data.has(host_uid):
		var hed: Dictionary = placed_data[host_uid] as Dictionary
		var h_item: String = str(hed["item_id"])
		var h_fp: Vector2i = ItemCatalog.get_rotated_size(h_item, int(hed.get("rot", 0)))
		return grid_to_world(int(hed["gx"]), int(hed["gz"]), h_fp)
	if kind == "dog":
		for uid_var: Variant in placed_data.keys():
			var ed: Dictionary = placed_data[int(uid_var)] as Dictionary
			if ItemCatalog.is_dog_house(str(ed["item_id"])):
				return grid_to_world(int(ed["gx"]), int(ed["gz"]), Vector2i(1, 1))
	for uid_var: Variant in placed_data.keys():
		var ed: Dictionary = placed_data[int(uid_var)] as Dictionary
		if str(ed["item_id"]).begins_with("cottage_"):
			return grid_to_world(int(ed["gx"]), int(ed["gz"]), Vector2i(3, 3))
	return Vector3.ZERO


func spawn_puff_effect(world_pos: Vector3, radius: float = 1.0, sparkle: bool = false) -> void:
	var fx_root: Node3D = Node3D.new()
	fx_root.name = "PuffVFX"
	fx_root.position = world_pos + Vector3(0.0, 0.22, 0.0)
	add_child(fx_root)

	var puff_mesh: SphereMesh = SphereMesh.new()
	puff_mesh.radius = 0.28 * clampf(radius, 0.65, 1.5)
	puff_mesh.height = 0.50 * clampf(radius, 0.65, 1.5)
	puff_mesh.radial_segments = 6
	puff_mesh.rings = 4

	var count: int = 10
	for i: int in range(count):
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(1.0, 0.97, 0.92, 0.92)
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = puff_mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ang: float = (float(i) / float(count)) * TAU + randf_range(-0.2, 0.2)
		var start_r: float = 0.22 * radius
		var end_r: float = randf_range(0.75, 1.18) * radius
		mi.position = Vector3(cos(ang) * start_r, randf_range(0.0, 0.14), sin(ang) * start_r)
		mi.scale = Vector3(0.22, 0.22, 0.22)
		fx_root.add_child(mi)

		var target_pos: Vector3 = Vector3(cos(ang) * end_r, randf_range(0.32, 0.72), sin(ang) * end_r)
		var dur: float = randf_range(0.42, 0.58)
		var tw: Tween = create_tween().set_parallel(true)
		tw.tween_property(mi, "position", target_pos, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(mi, "scale", Vector3(1.05, 1.05, 1.05), dur * 0.35).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "scale", Vector3(0.01, 0.01, 0.01), dur * 0.65).set_delay(dur * 0.35).set_ease(Tween.EASE_IN)
		tw.tween_property(mat, "albedo_color:a", 0.0, dur * 0.7).set_delay(dur * 0.3)

	if sparkle:
		var sp_mesh: SphereMesh = SphereMesh.new()
		sp_mesh.radius = 0.09
		sp_mesh.height = 0.18
		sp_mesh.radial_segments = 5
		sp_mesh.rings = 3
		for j: int in range(6):
			var smat: StandardMaterial3D = StandardMaterial3D.new()
			smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			smat.albedo_color = Color(1.0, 0.88, 0.32, 1.0)
			var smi: MeshInstance3D = MeshInstance3D.new()
			smi.mesh = sp_mesh
			smi.material_override = smat
			smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var sang: float = (float(j) / 6.0) * TAU + randf_range(-0.25, 0.25)
			smi.position = Vector3(cos(sang) * 0.18, 0.35, sin(sang) * 0.18)
			fx_root.add_child(smi)
			var send_pos: Vector3 = Vector3(cos(sang) * 0.85 * radius, randf_range(0.95, 1.65), sin(sang) * 0.85 * radius)
			var stw: Tween = create_tween().set_parallel(true)
			stw.tween_property(smi, "position", send_pos, 0.68).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			stw.tween_property(smi, "scale", Vector3(0.01, 0.01, 0.01), 0.68).set_ease(Tween.EASE_IN)
			stw.tween_property(smat, "albedo_color:a", 0.0, 0.5).set_delay(0.18)

	var cleanup: Tween = create_tween()
	cleanup.tween_interval(0.75)
	cleanup.tween_callback(fx_root.queue_free)


func _ensure_prime_shader() -> Shader:
	if _prime_color_shader != null:
		return _prime_color_shader
	_prime_color_shader = Shader.new()
	_prime_color_shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D palette_tex : source_color, filter_nearest;
uniform int roof_mode = 0;
uniform vec3 roof_color : source_color = vec3(0.722, 0.400, 0.294);
uniform vec3 trim_color : source_color = vec3(0.467, 0.573, 0.463);
uniform vec3 door_color : source_color = vec3(0.620, 0.451, 0.322);

uniform vec3 src_terracotta : source_color = vec3(0.851, 0.420, 0.263);
uniform vec3 src_terracotta_dark : source_color = vec3(0.722, 0.310, 0.176);
uniform vec3 src_sage : source_color = vec3(0.498, 0.651, 0.482);
uniform vec3 src_slate : source_color = vec3(0.604, 0.647, 0.694);
uniform vec3 src_oak : source_color = vec3(0.776, 0.545, 0.349);
uniform vec3 src_cedar : source_color = vec3(0.690, 0.447, 0.275);
uniform vec3 src_cream : source_color = vec3(1.000, 0.953, 0.871);
uniform vec3 src_butter : source_color = vec3(0.992, 0.902, 0.722);
uniform vec3 src_gold : source_color = vec3(0.949, 0.757, 0.306);

void fragment() {
	vec3 col = texture(palette_tex, UV).rgb;
	if (roof_mode == 0) {
		if (distance(col, src_terracotta) < 0.045) {
			col = roof_color;
		} else if (distance(col, src_terracotta_dark) < 0.045) {
			col = roof_color * 0.74;
		} else if (distance(col, src_sage) < 0.045) {
			col = trim_color;
		} else if (distance(col, src_oak) < 0.045) {
			col = door_color;
		} else if (distance(col, src_cedar) < 0.045) {
			col = door_color * 0.84;
		} else if (distance(col, src_gold) < 0.045) {
			col = vec3(0.52, 0.38, 0.12);
		} else if (distance(col, src_cream) < 0.045 || distance(col, src_butter) < 0.045) {
			// Soften overly bright plaster so houses integrate warmly into the meadow
			col = mix(col, vec3(0.42, 0.37, 0.31), 0.16);
		} else {
			col *= 0.86;
		}
	} else if (roof_mode == 1) {
		if (distance(col, src_terracotta) < 0.045) {
			col = roof_color;
		} else if (distance(col, src_terracotta_dark) < 0.045) {
			col = roof_color * 0.74;
		} else if (distance(col, src_sage) < 0.045) {
			col = trim_color;
		} else if (distance(col, src_cream) < 0.045 || distance(col, src_butter) < 0.045) {
			col = mix(col, vec3(0.42, 0.37, 0.31), 0.12);
		} else {
			col *= 0.92;
		}
	} else if (roof_mode == 2) {
		if (distance(col, src_sage) < 0.045) {
			col = roof_color;
		} else {
			col *= 0.94;
		}
	} else if (roof_mode == 3) {
		if (distance(col, src_slate) < 0.045) {
			col = roof_color;
		} else {
			col *= 0.94;
		}
	}
	ALBEDO = col;
	ROUGHNESS = 0.88;
	SPECULAR = 0.20;
}
"""
	return _prime_color_shader


func _get_prime_material(color_key: String, roof_mode: int, source_tex: Texture2D) -> ShaderMaterial:
	var cache_key: String = "%d_%s" % [roof_mode, color_key]
	if _prime_mat_cache.has(cache_key):
		return _prime_mat_cache[cache_key] as ShaderMaterial
	var info: Dictionary = ItemCatalog.HOUSE_PRIME_COLORS.get(color_key, ItemCatalog.HOUSE_PRIME_COLORS["terracotta"]) as Dictionary
	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = _ensure_prime_shader()
	sm.set_shader_parameter("palette_tex", source_tex)
	sm.set_shader_parameter("roof_mode", roof_mode)
	sm.set_shader_parameter("roof_color", info.get("roof", info["color"]) as Color)
	sm.set_shader_parameter("trim_color", info.get("trim", Color("#779276")) as Color)
	sm.set_shader_parameter("door_color", info.get("door", Color("#9E7352")) as Color)
	_prime_mat_cache[cache_key] = sm
	return sm


func _apply_house_prime_color(root: Node, color_key: String, roof_mode: int = 0) -> void:
	if root is MeshInstance3D:
		var mi: MeshInstance3D = root as MeshInstance3D
		if mi.mesh != null:
			for s_i: int in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.mesh.surface_get_material(s_i)
				if mat is BaseMaterial3D:
					var bm: BaseMaterial3D = mat as BaseMaterial3D
					if not bm.resource_name.contains("Glow") and bm.albedo_texture != null:
						mi.set_surface_override_material(s_i, _get_prime_material(color_key, roof_mode, bm.albedo_texture))
	for child: Node in root.get_children():
		_apply_house_prime_color(child, color_key, roof_mode)


func _copy_placed_entry(ed: Dictionary) -> Dictionary:
	var copy: Dictionary = {
		"uid": int(ed["uid"]),
		"item_id": str(ed["item_id"]),
		"gx": int(ed["gx"]),
		"gz": int(ed["gz"]),
		"rot": posmod(int(ed.get("rot", 0)), 4),
	}
	if ed.has("prime_color"):
		copy["prime_color"] = str(ed["prime_color"])
	if ed.has("parked_garage_uid"):
		copy["parked_garage_uid"] = int(ed["parked_garage_uid"])
	if ed.has("park_mode"):
		copy["park_mode"] = str(ed["park_mode"])
	if ed.has("inhabitant") and typeof(ed["inhabitant"]) == TYPE_DICTIONARY:
		var inh: Dictionary = ed["inhabitant"] as Dictionary
		copy["inhabitant"] = {
			"pet_id": str(inh.get("pet_id", "")),
			"level": int(inh.get("level", 1)),
		}
	return copy


func _get_car_parked_in_garage(garage_uid: int, ignore_car_uid: int = -1) -> int:
	for uid_var: Variant in placed_data.keys():
		var uid: int = int(uid_var)
		if uid == ignore_car_uid:
			continue
		var ed: Dictionary = placed_data[uid] as Dictionary
		if int(ed.get("parked_garage_uid", -1)) == garage_uid:
			return uid
	return -1


func _find_free_garage_at_cell(cell: Vector2i, ignore_car_uid: int = -1) -> int:
	if occupancy.has(cell):
		var uid: int = int(occupancy[cell])
		if placed_data.has(uid) and ItemCatalog.is_garage(str((placed_data[uid] as Dictionary)["item_id"])):
			if _get_car_parked_in_garage(uid, ignore_car_uid) == -1:
				return uid
	return -1


func _compute_parked_car_transform(garage_uid: int, park_mode: String) -> Dictionary:
	if not placed_data.has(garage_uid):
		return {"pos": Vector3.ZERO, "rot": 0, "rot_y": 0.0}
	var ged: Dictionary = placed_data[garage_uid] as Dictionary
	var g_pos: Vector3 = grid_to_world(int(ged["gx"]), int(ged["gz"]), Vector2i(2, 2))
	var g_rot: int = posmod(int(ged.get("rot", 0)), 4)
	var rot_y: float = float(g_rot) * (-PI * 0.5)
	var fwd: Vector3 = Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, rot_y)
	var offset: float = 0.66 if park_mode == "half" else 0.08
	var level_y: float = 0.06
	return {"pos": g_pos + fwd * offset + Vector3(0.0, level_y, 0.0), "rot": g_rot, "rot_y": rot_y}
func _occupy_cells(uid: int, gx: int, gz: int, footprint: Vector2i) -> void:
	for x: int in range(gx, gx + footprint.x):
		for z: int in range(gz, gz + footprint.y):
			occupancy[Vector2i(x, z)] = uid


func _release_cells(uid: int, gx: int, gz: int, footprint: Vector2i) -> void:
	for x: int in range(gx, gx + footprint.x):
		for z: int in range(gz, gz + footprint.y):
			var cell: Vector2i = Vector2i(x, z)
			if occupancy.has(cell) and int(occupancy[cell]) == uid:
				occupancy.erase(cell)


func _find_first_free_spot(item_id: String, rot_steps: int) -> Vector2i:
	var fp: Vector2i = ItemCatalog.get_rotated_size(item_id, rot_steps)
	var center: Vector2i = Vector2i(floori(float(GRID_SIZE - fp.x) * 0.5), floori(float(GRID_SIZE - fp.y) * 0.5))
	var best: Vector2i = center
	var best_dist: float = 99999.0
	for gx: int in range(GRID_SIZE - fp.x + 1):
		for gz: int in range(GRID_SIZE - fp.y + 1):
			if can_place(gx, gz, fp):
				var d: float = Vector2(gx - center.x, gz - center.y).length()
				if d < best_dist:
					best_dist = d
					best = Vector2i(gx, gz)
	return best


# ============================================================
# Save rebuild & object instantiation
# ============================================================
func rebuild_from_save() -> void:
	clear_selection()
	cancel_placement()
	occupancy.clear()
	placed_data.clear()
	_swing_seats.clear()
	_camp_flames.clear()
	_glow_materials.clear()
	_night_lights.clear()
	for child: Node in _objects_root.get_children():
		_objects_root.remove_child(child)
		child.queue_free()
	placed_nodes.clear()

	for entry: Variant in SaveManager.placed_objects:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var ed: Dictionary = entry as Dictionary
		var uid: int = int(ed["uid"])
		var item_id: String = str(ed["item_id"])
		var gx: int = int(ed["gx"])
		var gz: int = int(ed["gz"])
		var rot: int = posmod(int(ed.get("rot", 0)), 4)
		if not ItemCatalog.has_item(item_id):
			continue
		var fp: Vector2i = ItemCatalog.get_rotated_size(item_id, rot)
		var copy: Dictionary = _copy_placed_entry(ed)
		placed_data[uid] = copy
		if int(copy.get("parked_garage_uid", -1)) < 0:
			_occupy_cells(uid, gx, gz, fp)
		_spawn_object_node(copy, false)

	_update_all_auto_connects()
	_sync_all_parked_car_positions()
	rebuild_pets_from_save()
	if not showcase_mode:
		call_deferred("_deferred_rebuild_neighbors")
	_apply_night_factor(_night_factor)


func _deferred_rebuild_neighbors() -> void:
	if not showcase_mode:
		rebuild_neighbors()
		_apply_night_factor(_night_factor)


func _format_study_short(total_mins: int) -> String:
	if total_mins < 60:
		return "%dm" % total_mins
	var hrs: int = floori(float(total_mins) / 60.0)
	var rem: int = total_mins % 60
	return ("%dh" % hrs) if rem == 0 else ("%dh %dm" % [hrs, rem])


func _make_nameplate(label_text: String, pos: Vector3) -> Label3D:
	var lbl: Label3D = Label3D.new()
	lbl.text = label_text
	lbl.position = pos
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.font_size = 46
	lbl.outline_size = 14
	lbl.pixel_size = 0.011
	lbl.modulate = Color("#FFF8EB")
	lbl.outline_modulate = Color("#4A3222")
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return lbl


func _refresh_own_nameplate() -> void:
	if _own_nameplate != null and is_instance_valid(_own_nameplate):
		_own_nameplate.queue_free()
		_own_nameplate = null
	if showcase_mode or SaveManager.friend_codes.is_empty() or not SaveManager.show_own_nameplate:
		return
	var house_pos: Vector3 = Vector3.ZERO
	var best_lv: int = 0
	for uid_var: Variant in placed_data.keys():
		var ed: Dictionary = placed_data[int(uid_var)] as Dictionary
		var iid: String = str(ed.get("item_id", ""))
		if iid.begins_with("cottage_"):
			var lv: int = int(ItemCatalog.get_item(iid).get("level", 1))
			if lv >= best_lv:
				best_lv = lv
				var fp: Vector2i = ItemCatalog.get_rotated_size(iid, int(ed.get("rot", 0)))
				house_pos = grid_to_world(int(ed["gx"]), int(ed["gz"]), fp)
	var nm: String = SaveManager.display_name.strip_edges()
	if nm.is_empty():
		nm = "You"
	var text: String = "%s\n%s · %dd" % [nm, _format_study_short(SaveManager.total_study_minutes), SaveManager.streak_days]
	var height_y: float = 4.65 if best_lv >= 3 else (4.15 if best_lv == 2 else 3.75)
	_own_nameplate = _make_nameplate(text, house_pos + Vector3(0.0, height_y, 0.0))
	_neighbors_root.add_child(_own_nameplate)


func focus_neighbor(code: String) -> bool:
	var clean: String = code.strip_edges().to_upper()
	if not _neighbor_slots.has(clean):
		return false
	var pos: Vector3 = _neighbor_slots[clean] as Vector3
	if iso_camera != null:
		iso_camera.focus_world_point(pos, 14.5)
	return true


func rebuild_neighbors() -> void:
	if _neighbors_root == null:
		return
	_own_nameplate = null
	_neighbor_slots.clear()
	for ch: Node in _neighbors_root.get_children():
		_neighbors_root.remove_child(ch)
		ch.queue_free()

	if showcase_mode:
		if iso_camera != null:
			iso_camera.set_pan_bounds(-8.5, 8.5, -8.5, 8.5, 24.0)
		_update_background_decor_visibility()
		return

	var min_x: float = -7.5
	var max_x: float = 7.5
	var min_z: float = -7.5
	var max_z: float = 7.5
	var active_count: int = 0

	var slot_idx: int = 0
	for code: String in SaveManager.friend_codes:
		if slot_idx >= NEIGHBOR_OFFSETS.size():
			break
		var plot: Dictionary = SaveManager.friend_cache.get(code, {}) as Dictionary
		if plot.is_empty():
			continue
		var offset: Vector3 = NEIGHBOR_OFFSETS[slot_idx]
		slot_idx += 1
		active_count += 1
		_neighbor_slots[code] = offset
		min_x = minf(min_x, offset.x - 7.5)
		max_x = maxf(max_x, offset.x + 7.5)
		min_z = minf(min_z, offset.z - 7.5)
		max_z = maxf(max_z, offset.z + 7.5)
		_build_neighbor_plot(code, plot, offset)

	if active_count > 0:
		_refresh_own_nameplate()
		if iso_camera != null:
			iso_camera.set_pan_bounds(min_x, max_x, min_z, max_z, 30.0)
	else:
		if iso_camera != null:
			iso_camera.set_pan_bounds(-7.5, 7.5, -7.5, 7.5, 21.0)
	_update_background_decor_visibility()


func _update_background_decor_visibility() -> void:
	if _bg_decor_root == null:
		return
	for ch: Node in _bg_decor_root.get_children():
		if not (ch is Node3D):
			continue
		var n3: Node3D = ch as Node3D
		var blocked: bool = false
		if not showcase_mode:
			for off_var: Variant in _neighbor_slots.values():
				var off: Vector3 = off_var as Vector3
				if absf(n3.position.x - off.x) <= 10.8 and absf(n3.position.z - off.z) <= 10.8:
					blocked = true
					break
		n3.visible = not blocked


func _build_neighbor_plot(code: String, plot: Dictionary, offset: Vector3) -> void:
	var n_root: Node3D = Node3D.new()
	n_root.name = "Neighbor_%s" % code
	n_root.position = offset
	_neighbors_root.add_child(n_root)

	# Matching 16x16 meadow plot & cream rim strips
	if _plot_mat != null:
		var pm: PlaneMesh = PlaneMesh.new()
		pm.size = Vector2(float(GRID_SIZE), float(GRID_SIZE))
		var p_mi: MeshInstance3D = MeshInstance3D.new()
		p_mi.mesh = pm
		p_mi.material_override = _plot_mat
		p_mi.position.y = 0.0
		n_root.add_child(p_mi)

	if _rim_mat != null:
		var rim_w: float = 0.22
		var rim_h: float = 0.08
		var rim_y: float = -0.055
		var rim_defs: Array = [
			[Vector3(float(GRID_SIZE) + rim_w * 2.0, rim_h, rim_w), Vector3(0.0, rim_y, -(HALF_GRID + rim_w * 0.5))],
			[Vector3(float(GRID_SIZE) + rim_w * 2.0, rim_h, rim_w), Vector3(0.0, rim_y, HALF_GRID + rim_w * 0.5)],
			[Vector3(rim_w, rim_h, float(GRID_SIZE)), Vector3(-(HALF_GRID + rim_w * 0.5), rim_y, 0.0)],
			[Vector3(rim_w, rim_h, float(GRID_SIZE)), Vector3(HALF_GRID + rim_w * 0.5, rim_y, 0.0)],
		]
		for rd_var: Variant in rim_defs:
			var rd: Array = rd_var as Array
			var rbm: BoxMesh = BoxMesh.new()
			rbm.size = rd[0] as Vector3
			var rmi: MeshInstance3D = MeshInstance3D.new()
			rmi.mesh = rbm
			rmi.material_override = _rim_mat
			rmi.position = rd[1] as Vector3
			n_root.add_child(rmi)

	# Cozy stepping-stone connector strictly inside the 8.22..9.78 meadow gap (no rim overlap!)
	var gap_dir: Vector3 = (-offset).normalized()
	var is_cardinal: bool = not (absf(gap_dir.x) > 0.5 and absf(gap_dir.z) > 0.5)
	if is_cardinal:
		var step_mat: StandardMaterial3D = StandardMaterial3D.new()
		step_mat.albedo_color = Color("#DDD1BC")
		step_mat.roughness = 0.92
		var step_box: BoxMesh = BoxMesh.new()
		# Shorter along travel direction (0.46) so stones at 8.68 & 9.32 stay 0.23u clear of both rims and 0.18u apart
		step_box.size = Vector3(0.46, 0.045, 0.88) if absf(gap_dir.x) > 0.5 else Vector3(0.88, 0.045, 0.46)
		for s_dist: float in [8.68, 9.32]:
			var stone: MeshInstance3D = MeshInstance3D.new()
			stone.mesh = step_box
			stone.material_override = step_mat
			stone.position = Vector3(gap_dir.x * s_dist, -0.052, gap_dir.z * s_dist)
			n_root.add_child(stone)

	# Build local occupancy for auto-connecting fences/paths
	var raw_objs: Variant = plot.get("placed_objects", [])
	var objs: Array = raw_objs as Array if typeof(raw_objs) == TYPE_ARRAY else []
	var n_occ: Dictionary = {}
	var n_data: Dictionary = {}
	for entry_v: Variant in objs:
		if typeof(entry_v) != TYPE_DICTIONARY:
			continue
		var ed: Dictionary = entry_v as Dictionary
		var iid: String = str(ed.get("item_id", ""))
		if not ItemCatalog.has_item(iid):
			continue
		var uid: int = int(ed.get("uid", -1))
		if uid >= 0:
			n_data[uid] = ed
		if int(ed.get("parked_garage_uid", -1)) < 0:
			var fp: Vector2i = ItemCatalog.get_rotated_size(iid, posmod(int(ed.get("rot", 0)), 4))
			for dx: int in range(fp.x):
				for dz: int in range(fp.y):
					n_occ[Vector2i(int(ed.get("gx", 0)) + dx, int(ed.get("gz", 0)) + dz)] = iid

	var house_pos: Vector3 = Vector3.ZERO
	var best_lv: int = 0

	for entry_v: Variant in objs:
		if typeof(entry_v) != TYPE_DICTIONARY:
			continue
		var ed: Dictionary = entry_v as Dictionary
		var iid: String = str(ed.get("item_id", ""))
		if not ItemCatalog.has_item(iid):
			continue
		var gx: int = int(ed.get("gx", 0))
		var gz: int = int(ed.get("gz", 0))
		var rot: int = posmod(int(ed.get("rot", 0)), 4)
		var fp: Vector2i = ItemCatalog.get_rotated_size(iid, rot)
		var local_pos: Vector3 = grid_to_world(gx, gz, fp)
		var rot_y: float = float(rot) * (-PI * 0.5)
		var model_path: String = str(ItemCatalog.get_item(iid).get("model", ""))

		if ItemCatalog.is_auto_connect(iid):
			var grp: String = ItemCatalog.get_auto_connect_group(iid)
			var mask: int = 0
			for bit_pair: Array in [[ItemCatalog.DIR_N, 0, -1], [ItemCatalog.DIR_E, 1, 0], [ItemCatalog.DIR_S, 0, 1], [ItemCatalog.DIR_W, -1, 0]]:
				var nc: Vector2i = Vector2i(gx + int(bit_pair[1]), gz + int(bit_pair[2]))
				if n_occ.has(nc) and ItemCatalog.get_auto_connect_group(str(n_occ[nc])) == grp:
					mask |= int(bit_pair[0])
			var fv: Dictionary = ItemCatalog.get_auto_connect_variant(grp, mask)
			model_path = str(fv["model"])
			rot_y = float(fv["rot_y"])

		var g_uid: int = int(ed.get("parked_garage_uid", -1))
		if g_uid >= 0 and n_data.has(g_uid):
			var ged: Dictionary = n_data[g_uid] as Dictionary
			var g_rot: int = posmod(int(ged.get("rot", 0)), 4)
			var g_rot_y: float = float(g_rot) * (-PI * 0.5)
			var g_center: Vector3 = grid_to_world(int(ged.get("gx", 0)), int(ged.get("gz", 0)), Vector2i(2, 2))
			var g_fwd: Vector3 = Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, g_rot_y)
			var shift: float = 0.0 if str(ed.get("park_mode", "half")) == "in" else 0.92
			local_pos = g_center + g_fwd * shift
			rot_y = g_rot_y

		var scene: PackedScene = ItemCatalog.load_model_scene(model_path)
		if scene == null:
			continue
		var holder: Node3D = Node3D.new()
		holder.position = local_pos
		n_root.add_child(holder)
		var model: Node3D = scene.instantiate() as Node3D
		model.rotation.y = rot_y
		holder.add_child(model)
		_register_glow_materials(model)
		if ItemCatalog.is_color_editable(iid):
			var pcol: String = str(ed.get("prime_color", ItemCatalog.get_default_prime_color(iid)))
			_apply_house_prime_color(model, pcol, ItemCatalog.get_prime_color_mode(iid))

		if iid.begins_with("cottage_"):
			var lv: int = int(ItemCatalog.get_item(iid).get("level", 1))
			if lv >= best_lv:
				best_lv = lv
				house_pos = local_pos

		# Spawn habitat inhabitants in cozy static idle poses
		if ed.has("inhabitant") and typeof(ed["inhabitant"]) == TYPE_DICTIONARY:
			var inh: Dictionary = ed["inhabitant"] as Dictionary
			var inh_pid: String = str(inh.get("pet_id", ""))
			var inh_lv: int = max(1, int(inh.get("level", 1)))
			if ItemCatalog.has_pet(inh_pid):
				var p_info: Dictionary = ItemCatalog.get_pet_level_info(inh_pid, inh_lv)
				var p_scene: PackedScene = ItemCatalog.load_model_scene(str(p_info.get("model", "")))
				if p_scene != null:
					var pm_node: Node3D = p_scene.instantiate() as Node3D
					if iid == "cozy_pond":
						pm_node.position = local_pos + Vector3(0.22, float(p_info.get("swim_y", 0.06)), 0.24)
					elif iid == "garden_bed_lv1":
						pm_node.position = local_pos + Vector3(0.0, 0.26, 0.0)
					else:
						pm_node.position = local_pos + Vector3(0.0, 0.0, 0.85).rotated(Vector3.UP, rot_y)
					pm_node.rotation.y = rot_y
					n_root.add_child(pm_node)

	# Spawn up to 6 free-roaming friend pets neatly in front of their main house
	var raw_pets: Variant = plot.get("adopted_pets", [])
	var pet_arr: Array = raw_pets as Array if typeof(raw_pets) == TYPE_ARRAY else []
	var raw_levels: Variant = plot.get("pet_levels", {})
	var lvl_dict: Dictionary = raw_levels as Dictionary if typeof(raw_levels) == TYPE_DICTIONARY else {}
	var pet_idx: int = 0
	for pv: Variant in pet_arr:
		if pet_idx >= 6:
			break
		var pid: String = str(pv)
		if not ItemCatalog.has_pet(pid):
			continue
		var plv: int = max(1, int(lvl_dict.get(pid, 1)))
		var pinfo: Dictionary = ItemCatalog.get_pet_level_info(pid, plv)
		var psc: PackedScene = ItemCatalog.load_model_scene(str(pinfo.get("model", "")))
		if psc != null:
			var pnode: Node3D = psc.instantiate() as Node3D
			var col_off: float = (float(pet_idx % 3) - 1.0) * 0.85
			var row_off: float = 2.35 + float(floori(float(pet_idx) / 3.0)) * 0.78
			pnode.position = house_pos + Vector3(col_off, 0.0, row_off)
			pnode.rotation.y = deg_to_rad(25.0)
			n_root.add_child(pnode)
			pet_idx += 1

	# Floating 3D nameplate right above the friend's main house!
	var disp_name: String = str(plot.get("display_name", code))
	var t_mins: int = max(0, int(plot.get("total_study_minutes", 0)))
	var streak: int = max(0, int(plot.get("streak_days", 1)))
	var label_txt: String = "%s\n%s · %dd" % [disp_name, _format_study_short(t_mins), streak]
	var height_y: float = 4.65 if best_lv >= 3 else (4.15 if best_lv == 2 else 3.75)
	n_root.add_child(_make_nameplate(label_txt, house_pos + Vector3(0.0, height_y, 0.0)))


func _clear_world_contents() -> void:
	clear_selection()
	cancel_placement()
	occupancy.clear()
	placed_data.clear()
	_swing_seats.clear()
	_camp_flames.clear()
	_glow_materials.clear()
	_night_lights.clear()
	for child: Node in _objects_root.get_children():
		_objects_root.remove_child(child)
		child.queue_free()
	placed_nodes.clear()
	for pchild: Node in _pets_root.get_children():
		pchild.queue_free()
	_pet_actors.clear()
	if _neighbors_root != null:
		_own_nameplate = null
		for nch: Node in _neighbors_root.get_children():
			nch.queue_free()
	_habitat_pets.clear()


func _add_showcase_item(uid: int, item_id: String, gx: int, gz: int, rot: int = 0, extra: Dictionary = {}) -> void:
	var entry: Dictionary = {
		"uid": uid,
		"item_id": item_id,
		"gx": gx,
		"gz": gz,
		"rot": posmod(rot, 4),
	}
	for k: Variant in extra.keys():
		entry[str(k)] = extra[k]
	placed_data[uid] = entry
	var fp: Vector2i = ItemCatalog.get_rotated_size(item_id, rot)
	if int(entry.get("parked_garage_uid", -1)) < 0:
		_occupy_cells(uid, gx, gz, fp)
	_spawn_object_node(entry, false)


func enter_showcase_map() -> void:
	showcase_mode = true
	_clear_world_contents()

	# Row 1: Houses Lv.1 -> Lv.2 -> Lv.3 + Shed (base colors only, z=1..3)
	_add_showcase_item(101, "cottage_lv1", 1, 1, 0)
	_add_showcase_item(102, "cottage_lv2", 5, 1, 0)
	_add_showcase_item(103, "cottage_lv3", 9, 1, 0)
	_add_showcase_item(104, "shed_lv1", 13, 2, 0)

	# Row 2: Garages Lv.1 -> Lv.2 -> Lv.3 (with vehicles parked halfway in) + Dog Houses Lv.1 -> Lv.2 -> Lv.3 (z=6..7)
	_add_showcase_item(201, "garage_lv1", 1, 6, 0)
	_add_showcase_item(202, "garage_lv2", 4, 6, 0)
	_add_showcase_item(203, "garage_lv3", 7, 6, 0)
	_add_showcase_item(211, "car_basic", 1, 6, 0, {"parked_garage_uid": 201, "park_mode": "half"})
	_add_showcase_item(212, "car_pickup", 4, 6, 0, {"parked_garage_uid": 202, "park_mode": "half"})
	_add_showcase_item(213, "car_tractor", 7, 6, 0, {"parked_garage_uid": 203, "park_mode": "half"})
	_add_showcase_item(221, "dog_house", 10, 6, 0, {"inhabitant": {"pet_id": "pet_dog_corgi", "level": 1}})
	_add_showcase_item(222, "dog_house_lv2", 12, 6, 0, {"inhabitant": {"pet_id": "pet_dog_shiba", "level": 1}})
	_add_showcase_item(223, "dog_house_lv3", 14, 6, 0, {"inhabitant": {"pet_id": "pet_dog_spotted", "level": 1}})

	# Row 3: Garden Beds (Snail Lv.1 -> Lv.2 -> Lv.3) + Rabbit Cage + Oak Tree Swing (z=9..10)
	_add_showcase_item(301, "garden_bed_lv1", 1, 10, 0, {"inhabitant": {"pet_id": "pet_snail", "level": 1}})
	_add_showcase_item(302, "garden_bed_lv1", 4, 10, 0, {"inhabitant": {"pet_id": "pet_snail", "level": 2}})
	_add_showcase_item(303, "garden_bed_lv1", 7, 10, 0, {"inhabitant": {"pet_id": "pet_snail", "level": 3}})
	_add_showcase_item(304, "rabbit_cage", 10, 9, 0)
	_add_showcase_item(305, "tree_swing_lv1", 13, 9, 0)

	# Row 4: Cozy Ponds (Goldfish -> Giant Koi -> Cozy Shark) + Nature & Decor strip (z=12..14)
	_add_showcase_item(401, "cozy_pond", 1, 12, 0, {"inhabitant": {"pet_id": "pet_fish", "level": 1}})
	_add_showcase_item(402, "cozy_pond", 4, 12, 0, {"inhabitant": {"pet_id": "pet_fish", "level": 2}})
	_add_showcase_item(403, "cozy_pond", 7, 12, 0, {"inhabitant": {"pet_id": "pet_fish", "level": 3}})
	_add_showcase_item(411, "tree_pine_cute", 10, 12, 0)
	_add_showcase_item(412, "tree_apple_cute", 11, 12, 0)
	_add_showcase_item(413, "flower_patch", 12, 12, 0)
	_add_showcase_item(414, "potted_plant_cluster", 13, 12, 0)
	_add_showcase_item(415, "garden_bench", 14, 12, 0)
	_add_showcase_item(416, "lantern_post", 15, 12, 0)
	_add_showcase_item(421, "path_stepping_stones", 10, 14, 0)
	_add_showcase_item(422, "path_stepping_stones", 11, 14, 0)
	_add_showcase_item(423, "path_stepping_stones", 12, 14, 0)
	_add_showcase_item(431, "fence", 13, 14, 0)
	_add_showcase_item(432, "fence", 14, 14, 0)
	_add_showcase_item(433, "fence", 15, 14, 0)
	_add_showcase_item(441, "tree_house", 1, 14, 0)
	_add_showcase_item(442, "campfire_tent", 4, 14, 0)

	_update_all_auto_connects()
	_sync_all_parked_car_positions()

	# Spawn all 14 animals & levels staying put in place!
	# 3 Cats in front of the 3 cottages
	var cat_spots: Array = [
		["pet_cat", grid_to_world(2, 4, Vector2i(1, 1))],
		["pet_cat_tuxedo", grid_to_world(6, 4, Vector2i(1, 1))],
		["pet_cat_calico", grid_to_world(10, 4, Vector2i(1, 1))],
	]
	for cs_v: Variant in cat_spots:
		var cs: Array = cs_v as Array
		var cid: String = str(cs[0])
		var cpos: Vector3 = cs[1] as Vector3
		var c_actor: Node3D = Node3D.new()
		c_actor.name = "Showcase_" + cid
		c_actor.set_script(load("res://scripts/pet_actor.gd"))
		_pets_root.add_child(c_actor)
		c_actor.setup(cid, self, cpos, 1, -1)
		c_actor.set_stay_put(true, deg_to_rad(25.0))
		_pet_actors[cid] = c_actor

	# 2 Rabbits inside Rabbit Cage front open run
	var cage_ed: Dictionary = placed_data[304] as Dictionary
	var rab_spots: Array = [
		["pet_rabbit_white", _rabbit_local_to_world(cage_ed, Vector2(-0.36, 0.44))],
		["pet_rabbit_lop", _rabbit_local_to_world(cage_ed, Vector2(0.42, 0.44))],
	]
	for rs_v: Variant in rab_spots:
		var rs: Array = rs_v as Array
		var rid: String = str(rs[0])
		var rpos: Vector3 = rs[1] as Vector3
		var r_actor: Node3D = Node3D.new()
		r_actor.name = "Showcase_" + rid
		r_actor.set_script(load("res://scripts/pet_actor.gd"))
		_pets_root.add_child(r_actor)
		r_actor.setup(rid, self, rpos, 1, -1)
		r_actor.set_stay_put(true, deg_to_rad(25.0))
		_pet_actors[rid] = r_actor

	# 3 Dogs directly in front of each Dog House level
	for dh_uid: int in [221, 222, 223]:
		var d_actor: Node3D = _spawn_habitat_pet(dh_uid, false)
		if d_actor != null:
			var ded: Dictionary = placed_data[dh_uid] as Dictionary
			d_actor.position = grid_to_world(int(ded["gx"]), int(ded["gz"]) + 1, Vector2i(1, 1))
			d_actor.set_stay_put(true, deg_to_rad(25.0))

	# 3 Snails (Lv.1, Lv.2, Lv.3 Unicorn) right in front of their Garden Beds on open grass!
	for bed_uid: int in [301, 302, 303]:
		var s_actor: Node3D = _spawn_habitat_pet(bed_uid, false)
		if s_actor != null:
			var bed_d: Dictionary = placed_data[bed_uid] as Dictionary
			var bed_center: Vector3 = grid_to_world(int(bed_d["gx"]), int(bed_d["gz"]), Vector2i(2, 1))
			s_actor.position = Vector3(bed_center.x, 0.0, bed_center.z + 0.72)
			s_actor.set_stay_put(true, deg_to_rad(30.0))

	# 3 Pond Fish (Goldfish Lv.1, Giant Koi Lv.2, Cozy Shark Lv.3) visible in front-right water
	for pond_uid: int in [401, 402, 403]:
		var f_actor: Node3D = _spawn_habitat_pet(pond_uid, false)
		if f_actor != null:
			var pc: Vector3 = get_pond_center(pond_uid)
			var flinfo: Dictionary = ItemCatalog.get_pet_level_info(f_actor.pet_id, f_actor.pet_level)
			var sy: float = float(flinfo.get("swim_y", 0.06))
			f_actor.position = Vector3(pc.x + 0.22, sy, pc.z + 0.24)
			f_actor.set_stay_put(true, deg_to_rad(35.0))

	_apply_night_factor(_night_factor)


func exit_showcase_map() -> void:
	showcase_mode = false
	rebuild_from_save()


func _sync_all_parked_car_positions() -> void:
	for uid_var: Variant in placed_data.keys():
		var uid: int = int(uid_var)
		var ed: Dictionary = placed_data[uid] as Dictionary
		var g_uid: int = int(ed.get("parked_garage_uid", -1))
		if g_uid >= 0 and placed_data.has(g_uid) and placed_nodes.has(uid):
			var mode: String = str(ed.get("park_mode", "half"))
			var tf: Dictionary = _compute_parked_car_transform(g_uid, mode)
			var holder: Node3D = placed_nodes[uid] as Node3D
			holder.position = tf["pos"] as Vector3
			for c: Node in holder.get_children():
				if c is Node3D:
					(c as Node3D).rotation.y = float(tf["rot_y"])
			ed["rot"] = int(tf["rot"])
			ed["gx"] = int((placed_data[g_uid] as Dictionary)["gx"])
			ed["gz"] = int((placed_data[g_uid] as Dictionary)["gz"])


func rebuild_pets_from_save() -> void:
	for child: Node in _pets_root.get_children():
		_pets_root.remove_child(child)
		child.queue_free()
	_pet_actors.clear()
	if _neighbors_root != null:
		_own_nameplate = null
		for nch: Node in _neighbors_root.get_children():
			_neighbors_root.remove_child(nch)
			nch.queue_free()
	_habitat_pets.clear()

	for pet_id: String in SaveManager.adopted_pets:
		if not ItemCatalog.is_habitat_pet(pet_id):
			spawn_pet(pet_id)

	for uid_var: Variant in placed_data.keys():
		var uid: int = int(uid_var)
		var ed: Dictionary = placed_data[uid] as Dictionary
		if ed.has("inhabitant") and typeof(ed["inhabitant"]) == TYPE_DICTIONARY:
			_spawn_habitat_pet(uid, false)


func get_rabbit_cage_entry() -> Dictionary:
	for uid_var: Variant in placed_data.keys():
		var ed: Dictionary = placed_data[int(uid_var)] as Dictionary
		if ItemCatalog.is_rabbit_cage(str(ed["item_id"])):
			return ed
	return {}


func _rabbit_local_to_world(cage_ed: Dictionary, local_xz: Vector2) -> Vector3:
	var c_pos: Vector3 = grid_to_world(int(cage_ed["gx"]), int(cage_ed["gz"]), Vector2i(2, 2))
	var rot_y: float = float(posmod(int(cage_ed.get("rot", 0)), 4)) * (-PI * 0.5)
	var v: Vector3 = Vector3(local_xz.x, 0.04, local_xz.y).rotated(Vector3.UP, rot_y)
	return c_pos + v


func _rabbit_world_to_local(cage_ed: Dictionary, wp: Vector3) -> Vector2:
	var c_pos: Vector3 = grid_to_world(int(cage_ed["gx"]), int(cage_ed["gz"]), Vector2i(2, 2))
	var rot_y: float = float(posmod(int(cage_ed.get("rot", 0)), 4)) * (-PI * 0.5)
	var v: Vector3 = (wp - c_pos).rotated(Vector3.UP, -rot_y)
	return Vector2(v.x, v.z)


func get_rabbit_run_random_pos() -> Vector3:
	var cage: Dictionary = get_rabbit_cage_entry()
	if cage.is_empty():
		return Vector3.ZERO
	# 3 open quadrants in cage-local Godot XZ (hutch sits at (-0.47, -0.47), food trough at (+0.58, -0.66))
	var quads: Array[Vector2] = [
		Vector2( 0.42,  0.42), # front-right hub
		Vector2(-0.42,  0.42), # front-left arm (right in front of hutch door!)
		Vector2( 0.46, -0.18), # back-right arm (clear of food trough!)
	]
	var q: Vector2 = quads[randi() % quads.size()]
	var j: Vector2 = Vector2(randf_range(-0.20, 0.20), randf_range(-0.20, 0.20))
	return _rabbit_local_to_world(cage, q + j)


func get_rabbit_hop_path(from_world: Vector3, to_world: Vector3) -> Array[Vector3]:
	var cage: Dictionary = get_rabbit_cage_entry()
	if cage.is_empty():
		return [to_world]
	var fl: Vector2 = _rabbit_world_to_local(cage, from_world)
	var tl: Vector2 = _rabbit_world_to_local(cage, to_world)
	var out: Array[Vector3] = []
	# Route cleanly around the hutch corner via front-right hub (0.42, 0.42) so bunnies NEVER clip the hutch!
	var from_left_arm: bool = fl.x < 0.0 and fl.y > 0.0
	var to_back_arm: bool = tl.x > 0.0 and tl.y < 0.0
	var from_back_arm: bool = fl.x > 0.0 and fl.y < 0.0
	var to_left_arm: bool = tl.x < 0.0 and tl.y > 0.0
	if (from_left_arm and to_back_arm) or (from_back_arm and to_left_arm):
		out.append(_rabbit_local_to_world(cage, Vector2(0.42, 0.42)))
	out.append(to_world)
	return out


func _relocate_rabbits_to_cage() -> void:
	for pid_var: Variant in _pet_actors.keys():
		var actor: Node3D = _pet_actors[pid_var] as Node3D
		if is_instance_valid(actor) and actor.pet_kind == "rabbit":
			actor.position = get_rabbit_run_random_pos()
			actor.force_repath()


func get_garden_bed_entry(bed_uid: int = -1) -> Dictionary:
	if bed_uid >= 0 and placed_data.has(bed_uid):
		var bed_d: Dictionary = placed_data[bed_uid] as Dictionary
		if str(bed_d["item_id"]) == "garden_bed_lv1":
			return bed_d
		return {}
	for uid_var: Variant in placed_data.keys():
		var ed: Dictionary = placed_data[int(uid_var)] as Dictionary
		if str(ed["item_id"]) == "garden_bed_lv1":
			return ed
	return {}


func _bed_local_to_world(bed_ed: Dictionary, local_xz: Vector2) -> Vector3:
	var rot: int = posmod(int(bed_ed.get("rot", 0)), 4)
	var fp: Vector2i = ItemCatalog.get_rotated_size("garden_bed_lv1", rot)
	var b_pos: Vector3 = grid_to_world(int(bed_ed["gx"]), int(bed_ed["gz"]), fp)
	var rot_y: float = float(rot) * (-PI * 0.5)
	var v: Vector3 = Vector3(local_xz.x, 0.245, local_xz.y).rotated(Vector3.UP, rot_y)
	return b_pos + v


func get_snail_bed_random_pos(bed_uid: int = -1) -> Vector3:
	var bed: Dictionary = get_garden_bed_entry(bed_uid)
	if bed.is_empty():
		return Vector3.ZERO
	# Strictly inside garden_bed_lv1 inner soil box (frame 1.66x0.82m, wall 0.09m, soil top y=0.245m)
	var local_xz: Vector2 = Vector2(randf_range(-0.58, 0.58), randf_range(-0.20, 0.20))
	return _bed_local_to_world(bed, local_xz)


func get_pond_center(pond_uid: int) -> Vector3:
	if not placed_data.has(pond_uid):
		return Vector3.ZERO
	var ed: Dictionary = placed_data[pond_uid] as Dictionary
	return grid_to_world(int(ed["gx"]), int(ed["gz"]), Vector2i(2, 2))


func _cleanup_actor_glow_light(actor: Node3D) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var old_light: Node = actor.get_node_or_null("UnicornGlow")
	if old_light != null:
		if old_light is OmniLight3D:
			_night_lights.erase(old_light as OmniLight3D)
		old_light.queue_free()


func _spawn_habitat_pet(host_uid: int, celebrate: bool = false) -> Node3D:
	if not placed_data.has(host_uid):
		return null
	var ed: Dictionary = placed_data[host_uid] as Dictionary
	if not ed.has("inhabitant") or typeof(ed["inhabitant"]) != TYPE_DICTIONARY:
		return null
	var inh: Dictionary = ed["inhabitant"] as Dictionary
	var pet_id: String = str(inh.get("pet_id", ""))
	var lvl: int = int(inh.get("level", 1))
	var info: Dictionary = ItemCatalog.get_pet(pet_id)
	if info.is_empty():
		return null

	if _habitat_pets.has(host_uid):
		var old_actor: Node3D = _habitat_pets[host_uid] as Node3D
		if is_instance_valid(old_actor):
			_cleanup_actor_glow_light(old_actor)
			old_actor.queue_free()
		_habitat_pets.erase(host_uid)

	var kind: String = str(info.get("kind", "snail"))
	var lvl_info: Dictionary = ItemCatalog.get_pet_level_info(pet_id, lvl)
	var spawn_pos: Vector3 = Vector3.ZERO
	if kind == "snail":
		spawn_pos = get_snail_bed_random_pos(host_uid)
	elif kind == "fish":
		var pc: Vector3 = get_pond_center(host_uid)
		var swim_y: float = float(lvl_info.get("swim_y", 0.06))
		var orbit_r: float = float(lvl_info.get("orbit_r", 0.38))
		spawn_pos = Vector3(pc.x + orbit_r, swim_y, pc.z)
	elif kind == "dog":
		spawn_pos = _get_front_of_host_spawn_pos(host_uid)

	var actor: Node3D = Node3D.new()
	actor.name = "HabitatPet_%d_%s" % [host_uid, pet_id]
	actor.set_script(load("res://scripts/pet_actor.gd"))
	_pets_root.add_child(actor)
	actor.setup(pet_id, self, spawn_pos, lvl, host_uid)
	if kind == "fish":
		var pc2: Vector3 = get_pond_center(host_uid)
		actor.set_pond_orbit(pc2, float(lvl_info.get("swim_y", 0.06)), float(lvl_info.get("orbit_r", 0.38)))
	_sync_pet_glow_and_light(actor, pet_id, lvl)
	_habitat_pets[host_uid] = actor
	if celebrate:
		spawn_puff_effect(actor.position, 0.72, true)
		actor.play_celebration_twirl()
	return actor


func _relocate_habitat_pet(host_uid: int) -> void:
	if not _habitat_pets.has(host_uid) or not placed_data.has(host_uid):
		return
	var actor: Node3D = _habitat_pets[host_uid] as Node3D
	if not is_instance_valid(actor):
		return
	var ed: Dictionary = placed_data[host_uid] as Dictionary
	var item_id: String = str(ed["item_id"])
	if item_id == "garden_bed_lv1":
		actor.position = get_snail_bed_random_pos(host_uid)
		actor.force_repath()
	elif item_id == "cozy_pond":
		var lvl_info: Dictionary = ItemCatalog.get_pet_level_info(actor.pet_id, actor.pet_level)
		actor.set_pond_orbit(get_pond_center(host_uid), float(lvl_info.get("swim_y", 0.06)), float(lvl_info.get("orbit_r", 0.38)))
	elif ItemCatalog.is_dog_house(item_id):
		if actor.has_method("exit_dog_house_immediate"):
			actor.call("exit_dog_house_immediate")
		actor.position = _get_front_of_host_spawn_pos(host_uid)
		actor.force_repath()


func _relocate_snails_to_bed() -> void:
	for uid_var: Variant in _habitat_pets.keys():
		var h_uid: int = int(uid_var)
		if placed_data.has(h_uid) and str((placed_data[h_uid] as Dictionary)["item_id"]) == "garden_bed_lv1":
			_relocate_habitat_pet(h_uid)


func get_random_snail_pos(_from_world: Vector3) -> Vector3:
	return get_snail_bed_random_pos()


func _get_front_of_host_spawn_pos(host_uid: int) -> Vector3:
	if not placed_data.has(host_uid):
		return get_random_walkable_pos_near_home(Vector3.ZERO, 3.0)
	var home_entry: Dictionary = placed_data[host_uid] as Dictionary
	var item_id: String = str(home_entry["item_id"])
	var rot: int = posmod(int(home_entry.get("rot", 0)), 4)
	var fp: Vector2i = ItemCatalog.get_rotated_size(item_id, rot)
	var home_pos: Vector3 = grid_to_world(int(home_entry["gx"]), int(home_entry["gz"]), fp)
	var half_d: float = float(fp.y) * 0.5
	var rot_y: float = float(rot) * (-PI * 0.5)
	var fwd: Vector3 = Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, rot_y)
	var right: Vector3 = Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, rot_y)

	var candidates: Array[Vector3] = []
	for off: float in [0.0, 0.85, -0.85, 1.5, -1.5]:
		candidates.append(home_pos + fwd * (half_d + 0.90) + right * off)
	for off: float in [0.0, 0.85, -0.85]:
		candidates.append(home_pos + fwd * (half_d + 1.80) + right * off)
	candidates.append(home_pos + fwd * (half_d + 2.65))

	var fallback: Vector3 = Vector3.INF
	for cand: Vector3 in candidates:
		var cell: Vector2i = world_to_grid_raw(cand)
		if not is_cell_walkable(cell.x, cell.y):
			continue
		if not fallback.is_finite():
			fallback = cand
		var crowded: bool = false
		for pid_var: Variant in _pet_actors.keys():
			var existing: Node3D = _pet_actors[pid_var] as Node3D
			if is_instance_valid(existing) and Vector2(cand.x - existing.position.x, cand.z - existing.position.z).length() < 0.65:
				crowded = true
				break
		if not crowded:
			for h_var: Variant in _habitat_pets.keys():
				if int(h_var) == host_uid:
					continue
				var ex_h: Node3D = _habitat_pets[h_var] as Node3D
				if is_instance_valid(ex_h) and Vector2(cand.x - ex_h.position.x, cand.z - ex_h.position.z).length() < 0.65:
					crowded = true
					break
		if not crowded:
			return cand

	if fallback.is_finite():
		return fallback
	return get_random_walkable_pos_near_home(home_pos, 4.0)


func _get_front_of_home_spawn_pos(kind: String) -> Vector3:
	if kind == "rabbit":
		var rc_pos: Vector3 = get_rabbit_run_random_pos()
		if rc_pos != Vector3.ZERO:
			return rc_pos
	if kind == "snail":
		var bed_pos: Vector3 = get_snail_bed_random_pos()
		if bed_pos != Vector3.ZERO:
			return bed_pos
		return Vector3.ZERO
	var home_entry: Dictionary = {}
	if kind == "dog":
		for uid_var: Variant in placed_data.keys():
			var ed: Dictionary = placed_data[int(uid_var)] as Dictionary
			if ItemCatalog.is_dog_house(str(ed["item_id"])):
				home_entry = ed
				break
	if home_entry.is_empty():
		for uid_var: Variant in placed_data.keys():
			var ed: Dictionary = placed_data[int(uid_var)] as Dictionary
			if str(ed["item_id"]).begins_with("cottage_"):
				home_entry = ed
				break
	if home_entry.is_empty():
		return get_random_walkable_pos_near_home(Vector3.ZERO, 3.0)

	var item_id: String = str(home_entry["item_id"])
	var rot: int = posmod(int(home_entry.get("rot", 0)), 4)
	var fp: Vector2i = ItemCatalog.get_rotated_size(item_id, rot)
	var home_pos: Vector3 = grid_to_world(int(home_entry["gx"]), int(home_entry["gz"]), fp)
	var half_d: float = float(fp.y) * 0.5
	var rot_y: float = float(rot) * (-PI * 0.5)
	var fwd: Vector3 = Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, rot_y)
	var right: Vector3 = Vector3(1.0, 0.0, 0.0).rotated(Vector3.UP, rot_y)

	# Prioritized front-yard spots right in front of the entrance (unobstructed!)
	var candidates: Array[Vector3] = []
	for off: float in [0.0, 0.9, -0.9, 1.6, -1.6]:
		candidates.append(home_pos + fwd * (half_d + 0.95) + right * off)
	for off: float in [0.0, 0.9, -0.9]:
		candidates.append(home_pos + fwd * (half_d + 1.85) + right * off)
	candidates.append(home_pos + fwd * (half_d + 2.75))

	var fallback: Vector3 = Vector3.INF
	for cand: Vector3 in candidates:
		var cell: Vector2i = world_to_grid_raw(cand)
		if not is_cell_walkable(cell.x, cell.y):
			continue
		if not fallback.is_finite():
			fallback = cand
		var crowded: bool = false
		for pid_var: Variant in _pet_actors.keys():
			var existing: Node3D = _pet_actors[pid_var] as Node3D
			if is_instance_valid(existing) and Vector2(cand.x - existing.position.x, cand.z - existing.position.z).length() < 0.65:
				crowded = true
				break
		if not crowded:
			return cand

	if fallback.is_finite():
		return fallback
	return get_random_walkable_pos_near_home(home_pos, 4.0)


func _sync_pet_glow_and_light(actor: Node3D, pet_id: String, lvl: int) -> void:
	_register_glow_materials(actor)
	_cleanup_actor_glow_light(actor)
	if pet_id == "pet_snail" and lvl >= 3:
		var ol: OmniLight3D = OmniLight3D.new()
		ol.name = "UnicornGlow"
		ol.position = Vector3(0.0, 0.24, 0.06)
		ol.light_color = Color("#FFE28A")
		ol.omni_range = 1.8
		ol.shadow_enabled = false
		ol.light_energy = lerpf(0.0, 1.15, _night_factor)
		ol.visible = _night_factor > 0.02
		actor.add_child(ol)
		_night_lights.append(ol)


func spawn_pet(pet_id: String, celebrate: bool = false) -> Node3D:
	if _pet_actors.has(pet_id):
		return _pet_actors[pet_id] as Node3D
	var info: Dictionary = ItemCatalog.get_pet(pet_id)
	if info.is_empty():
		return null
	var kind: String = str(info.get("kind", "dog"))
	var spawn_pos: Vector3 = _get_front_of_home_spawn_pos(kind)
	var lvl: int = SaveManager.get_pet_level(pet_id)

	var actor: Node3D = Node3D.new()
	actor.name = "Pet_" + pet_id
	actor.set_script(load("res://scripts/pet_actor.gd"))
	_pets_root.add_child(actor)
	actor.setup(pet_id, self, spawn_pos, lvl)
	_sync_pet_glow_and_light(actor, pet_id, lvl)
	_pet_actors[pet_id] = actor
	if celebrate:
		spawn_puff_effect(spawn_pos, 0.72, true)
		actor.play_celebration_twirl()
	return actor


func get_pet_actor(pet_id: String) -> Node3D:
	if _pet_actors.has(pet_id):
		var a: Node3D = _pet_actors[pet_id] as Node3D
		if is_instance_valid(a):
			return a
	return null


func upgrade_pet(pet_id: String) -> Dictionary:
	if not SaveManager.has_pet(pet_id):
		return {"ok": false, "reason": "not_owned"}
	var cur_lvl: int = SaveManager.get_pet_level(pet_id)
	var max_lvl: int = ItemCatalog.get_pet_max_level(pet_id)
	if cur_lvl >= max_lvl:
		return {"ok": false, "reason": "max"}
	var cur_info: Dictionary = ItemCatalog.get_pet_level_info(pet_id, cur_lvl)
	var cost: int = int(cur_info.get("upgrade_cost", 2))
	if not SaveManager.spend_coins(cost):
		return {"ok": false, "reason": "coins", "cost": cost}
	var new_lvl: int = cur_lvl + 1
	SaveManager.set_pet_level(pet_id, new_lvl)
	var actor: Node3D = get_pet_actor(pet_id)
	var new_info: Dictionary = ItemCatalog.get_pet_level_info(pet_id, new_lvl)
	if actor != null:
		actor.reload_model(str(new_info.get("model", "")), new_lvl)
		_sync_pet_glow_and_light(actor, pet_id, new_lvl)
		spawn_puff_effect(actor.position, 0.65, true)
		actor.play_celebration_twirl()
	return {"ok": true, "level": new_lvl, "name": str(new_info.get("name", pet_id)), "sound": str(new_info.get("sound", ""))}


func downgrade_pet(pet_id: String) -> Dictionary:
	if not SaveManager.has_pet(pet_id):
		return {"ok": false, "reason": "not_owned"}
	var cur_lvl: int = SaveManager.get_pet_level(pet_id)
	if cur_lvl <= 1:
		return {"ok": false, "reason": "min"}
	var new_lvl: int = cur_lvl - 1
	SaveManager.set_pet_level(pet_id, new_lvl)
	var actor: Node3D = get_pet_actor(pet_id)
	var new_info: Dictionary = ItemCatalog.get_pet_level_info(pet_id, new_lvl)
	if actor != null:
		actor.reload_model(str(new_info.get("model", "")), new_lvl)
		_sync_pet_glow_and_light(actor, pet_id, new_lvl)
		spawn_puff_effect(actor.position, 0.58, false)
		actor.play_celebration_twirl()
	return {"ok": true, "level": new_lvl, "name": str(new_info.get("name", pet_id)), "sound": str(new_info.get("sound", ""))}


func get_selected_uid() -> int:
	return _selected_uid


func get_selected_host_pet_id() -> String:
	if _selected_uid < 0 or not placed_data.has(_selected_uid):
		return ""
	var item_id: String = str((placed_data[_selected_uid] as Dictionary).get("item_id", ""))
	return ItemCatalog.get_habitat_pet_for_item(item_id)


func get_selected_inhabitant() -> Dictionary:
	if _selected_uid < 0 or not placed_data.has(_selected_uid):
		return {}
	var ed: Dictionary = placed_data[_selected_uid] as Dictionary
	if ed.has("inhabitant") and typeof(ed["inhabitant"]) == TYPE_DICTIONARY:
		return ed["inhabitant"] as Dictionary
	return {}


func get_habitat_pet_actor(host_uid: int) -> Node3D:
	if _habitat_pets.has(host_uid):
		var a: Node3D = _habitat_pets[host_uid] as Node3D
		if is_instance_valid(a):
			return a
	return null


func find_first_empty_habitat_uid(host_key: String) -> int:
	for uid_var: Variant in placed_data.keys():
		var uid: int = int(uid_var)
		var ed: Dictionary = placed_data[uid] as Dictionary
		if ItemCatalog.matches_habitat_host(str(ed["item_id"]), host_key) and not ed.has("inhabitant"):
			return uid
	return -1


func find_first_occupied_habitat_uid(host_key: String) -> int:
	for uid_var: Variant in placed_data.keys():
		var uid: int = int(uid_var)
		var ed: Dictionary = placed_data[uid] as Dictionary
		if ItemCatalog.matches_habitat_host(str(ed["item_id"]), host_key) and ed.has("inhabitant"):
			return uid
	return -1


func find_habitat_uid_with_pet(pet_id: String) -> int:
	for uid_var: Variant in placed_data.keys():
		var uid: int = int(uid_var)
		var ed: Dictionary = placed_data[uid] as Dictionary
		if ed.has("inhabitant") and typeof(ed["inhabitant"]) == TYPE_DICTIONARY:
			if str((ed["inhabitant"] as Dictionary).get("pet_id", "")) == pet_id:
				return uid
	return -1


func add_inhabitant_to_host(host_uid: int, specific_pet_id: String = "") -> Dictionary:
	if not placed_data.has(host_uid):
		return {"ok": false, "reason": "no_host"}
	var ed: Dictionary = placed_data[host_uid] as Dictionary
	if ed.has("inhabitant"):
		return {"ok": false, "reason": "occupied"}
	var item_id: String = str(ed["item_id"])
	var pet_id: String = specific_pet_id if not specific_pet_id.is_empty() else ItemCatalog.get_habitat_pet_for_item(item_id)
	if pet_id.is_empty() or not ItemCatalog.is_pet_allowed_in_host(pet_id, item_id):
		return {"ok": false, "reason": "not_habitat"}
	var pinfo: Dictionary = ItemCatalog.get_pet(pet_id)
	var req_lv: int = int(pinfo.get("requires_house_lv", 0))
	if req_lv > 0 and SaveManager.get_max_house_level() < req_lv:
		return {"ok": false, "reason": "house_lv", "req_lv": req_lv}
	var cost: int = int(pinfo.get("cost", 1))
	if not SaveManager.spend_coins(cost):
		return {"ok": false, "reason": "coins", "cost": cost}
	ed["inhabitant"] = {"pet_id": pet_id, "level": 1}
	var actor: Node3D = _spawn_habitat_pet(host_uid, true)
	_sync_save_placed()
	var lvl_info: Dictionary = ItemCatalog.get_pet_level_info(pet_id, 1)
	return {
		"ok": true,
		"pet_id": pet_id,
		"level": 1,
		"name": str(lvl_info.get("name", pet_id)),
		"sound": str(lvl_info.get("sound", "")),
		"actor": actor,
	}


func upgrade_habitat_pet(host_uid: int) -> Dictionary:
	if not placed_data.has(host_uid):
		return {"ok": false, "reason": "no_host"}
	var ed: Dictionary = placed_data[host_uid] as Dictionary
	if not ed.has("inhabitant") or typeof(ed["inhabitant"]) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "empty"}
	var inh: Dictionary = ed["inhabitant"] as Dictionary
	var pet_id: String = str(inh.get("pet_id", ""))
	var cur_lvl: int = int(inh.get("level", 1))
	var max_lvl: int = ItemCatalog.get_pet_max_level(pet_id)
	if cur_lvl >= max_lvl:
		return {"ok": false, "reason": "max"}
	var cur_info: Dictionary = ItemCatalog.get_pet_level_info(pet_id, cur_lvl)
	var cost: int = int(cur_info.get("upgrade_cost", 2))
	if not SaveManager.spend_coins(cost):
		return {"ok": false, "reason": "coins", "cost": cost}
	var new_lvl: int = cur_lvl + 1
	inh["level"] = new_lvl
	ed["inhabitant"] = inh
	var new_info: Dictionary = ItemCatalog.get_pet_level_info(pet_id, new_lvl)
	var actor: Node3D = get_habitat_pet_actor(host_uid)
	if actor != null:
		actor.reload_model(str(new_info.get("model", "")), new_lvl)
		if actor.pet_kind == "fish":
			actor.set_pond_orbit(get_pond_center(host_uid), float(new_info.get("swim_y", 0.06)), float(new_info.get("orbit_r", 0.38)))
		_sync_pet_glow_and_light(actor, pet_id, new_lvl)
		spawn_puff_effect(actor.position, 0.72, true)
		actor.play_celebration_twirl()
	_sync_save_placed()
	return {
		"ok": true,
		"pet_id": pet_id,
		"level": new_lvl,
		"name": str(new_info.get("name", pet_id)),
		"sound": str(new_info.get("sound", "")),
	}


func downgrade_habitat_pet(host_uid: int) -> Dictionary:
	if not placed_data.has(host_uid):
		return {"ok": false, "reason": "no_host"}
	var ed: Dictionary = placed_data[host_uid] as Dictionary
	if not ed.has("inhabitant") or typeof(ed["inhabitant"]) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "empty"}
	var inh: Dictionary = ed["inhabitant"] as Dictionary
	var pet_id: String = str(inh.get("pet_id", ""))
	var cur_lvl: int = int(inh.get("level", 1))
	if cur_lvl <= 1:
		return {"ok": false, "reason": "min"}
	var new_lvl: int = cur_lvl - 1
	inh["level"] = new_lvl
	ed["inhabitant"] = inh
	var new_info: Dictionary = ItemCatalog.get_pet_level_info(pet_id, new_lvl)
	var actor: Node3D = get_habitat_pet_actor(host_uid)
	if actor != null:
		actor.reload_model(str(new_info.get("model", "")), new_lvl)
		if actor.pet_kind == "fish":
			actor.set_pond_orbit(get_pond_center(host_uid), float(new_info.get("swim_y", 0.06)), float(new_info.get("orbit_r", 0.38)))
		_sync_pet_glow_and_light(actor, pet_id, new_lvl)
		spawn_puff_effect(actor.position, 0.62, false)
		actor.play_celebration_twirl()
	_sync_save_placed()
	return {
		"ok": true,
		"pet_id": pet_id,
		"level": new_lvl,
		"name": str(new_info.get("name", pet_id)),
		"sound": str(new_info.get("sound", "")),
	}


func get_pet_world_pos(pet_id: String) -> Variant:
	if _pet_actors.has(pet_id):
		var a: Node3D = _pet_actors[pet_id] as Node3D
		if is_instance_valid(a):
			return a.position
	return null


func _spawn_object_node(entry: Dictionary, animate_pop: bool) -> Node3D:
	var uid: int = int(entry["uid"])
	var item_id: String = str(entry["item_id"])
	var gx: int = int(entry["gx"])
	var gz: int = int(entry["gz"])
	var rot: int = int(entry["rot"])
	var fp: Vector2i = ItemCatalog.get_rotated_size(item_id, rot)

	var holder: Node3D = Node3D.new()
	holder.name = "Item_%d_%s" % [uid, item_id]
	var g_uid: int = int(entry.get("parked_garage_uid", -1))
	if g_uid >= 0 and placed_data.has(g_uid):
		var tf: Dictionary = _compute_parked_car_transform(g_uid, str(entry.get("park_mode", "half")))
		holder.position = tf["pos"] as Vector3
		rot = int(tf["rot"])
	else:
		holder.position = grid_to_world(gx, gz, fp)
	_objects_root.add_child(holder)

	_attach_model_to_holder(holder, item_id, rot, gx, gz, uid)
	placed_nodes[uid] = holder

	if animate_pop:
		spawn_puff_effect(holder.position, maxf(0.85, float(max(fp.x, fp.y)) * 0.62), false)
		holder.scale = Vector3(0.18, 0.06, 0.18)
		var tw: Tween = create_tween()
		tw.tween_property(holder, "scale", Vector3(1.12, 0.88, 1.12), 0.15).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_property(holder, "scale", Vector3(0.96, 1.06, 0.96), 0.10).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(holder, "scale", Vector3.ONE, 0.10).set_ease(Tween.EASE_OUT)
	return holder


func _attach_model_to_holder(holder: Node3D, item_id: String, rot: int, gx: int, gz: int, uid: int) -> void:
	for c: Node in holder.get_children():
		c.queue_free()

	var model_path: String = ""
	var rot_y: float = float(rot) * (-PI * 0.5)
	if ItemCatalog.is_auto_connect(item_id):
		var group: String = ItemCatalog.get_auto_connect_group(item_id)
		var mask: int = _compute_group_mask(gx, gz, group, uid)
		var fv: Dictionary = ItemCatalog.get_auto_connect_variant(group, mask)
		model_path = str(fv["model"])
		rot_y = float(fv["rot_y"])
	else:
		var info: Dictionary = ItemCatalog.get_item(item_id)
		model_path = str(info.get("model", ""))

	var scene: PackedScene = ItemCatalog.load_model_scene(model_path)
	if scene != null:
		var model: Node3D = scene.instantiate() as Node3D
		model.rotation.y = rot_y
		holder.add_child(model)
		_register_swing_seats(model, uid)
		_register_glow_materials(model)
		var added_light: OmniLight3D = _attach_night_light_if_needed(holder, item_id)
		_register_camp_flames(model, uid, added_light)
		if ItemCatalog.is_color_editable(item_id) and placed_data.has(uid):
			var pcol: String = str((placed_data[uid] as Dictionary).get("prime_color", ItemCatalog.get_default_prime_color(item_id)))
			_apply_house_prime_color(model, pcol, ItemCatalog.get_prime_color_mode(item_id))


func _register_swing_seats(root: Node, uid: int = -1) -> void:
	if root.name == "SwingSeat" and root is Node3D:
		_swing_seats.append({"node": root as Node3D, "uid": uid, "phase": randf() * TAU, "angle": 0.0, "vel": 0.0})
	for child: Node in root.get_children():
		_register_swing_seats(child, uid)


func _collect_flame_mats(node: Node, out_mats: Array) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			for s_i: int in range(mi.mesh.get_surface_count()):
				var orig_mat: Material = mi.mesh.surface_get_material(s_i)
				if orig_mat is BaseMaterial3D:
					var mat_copy: BaseMaterial3D = (orig_mat.duplicate() as BaseMaterial3D)
					mat_copy.emission_enabled = true
					if orig_mat.resource_name.contains("Glow"):
						mat_copy.emission = Color("#FFD45C")
					else:
						mat_copy.emission = Color("#FF6E1A")
					mat_copy.emission_energy_multiplier = lerpf(0.65, 2.85, _night_factor)
					mi.set_surface_override_material(s_i, mat_copy)
					out_mats.append(mat_copy)
	for ch: Node in node.get_children():
		_collect_flame_mats(ch, out_mats)


func _register_camp_flames(root: Node, uid: int, light_node: OmniLight3D) -> void:
	if root.name.begins_with("CampFlame") and root is Node3D:
		var flame_mats: Array = []
		_collect_flame_mats(root, flame_mats)
		_camp_flames.append({"node": root as Node3D, "uid": uid, "phase": randf() * TAU, "light": light_node, "mats": flame_mats})
		return
	for child: Node in root.get_children():
		_register_camp_flames(child, uid, light_node)


func _register_glow_materials(root: Node) -> void:
	if root is MeshInstance3D:
		var mi: MeshInstance3D = root as MeshInstance3D
		if mi.mesh != null:
			for s_i: int in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.mesh.surface_get_material(s_i)
				if mat is BaseMaterial3D and mat.resource_name.contains("Glow"):
					var bm: BaseMaterial3D = mat as BaseMaterial3D
					if not _glow_materials.has(bm):
						bm.emission_enabled = true
						bm.emission = Color("#FFD470")
						bm.emission_energy_multiplier = lerpf(0.65, 3.8, _night_factor)
						_glow_materials.append(bm)
	for child: Node in root.get_children():
		_register_glow_materials(child)


func _attach_night_light_if_needed(holder: Node3D, item_id: String) -> OmniLight3D:
	var light_pos: Vector3 = Vector3.ZERO
	var light_col: Color = Color("#FFBE6B")
	var add_light: bool = false
	var omni_range: float = 4.6
	if item_id.begins_with("cottage_"):
		light_pos = Vector3(0.0, 1.45, 1.55)
		add_light = true
		omni_range = 5.4
	elif item_id == "tree_house":
		light_pos = Vector3(0.0, 2.05, 0.72)
		add_light = true
		omni_range = 4.8
	elif item_id == "campfire_tent":
		light_pos = Vector3(0.44, 0.45, 0.34)
		light_col = Color("#FF9442")
		add_light = true
		omni_range = 5.2
	elif item_id == "lantern_post":
		light_pos = Vector3(0.0, 1.15, 0.25)
		add_light = true
		omni_range = 4.2
	elif ItemCatalog.is_dog_house(item_id):
		light_pos = Vector3(0.0, 0.85, 0.48)
		add_light = true
		omni_range = 3.6 if item_id == "dog_house_lv3" else (3.2 if item_id == "dog_house_lv2" else 2.8)
	elif item_id == "garage_lv2":
		light_pos = Vector3(0.75, 1.05, 1.05)
		add_light = true
		omni_range = 3.8
	elif item_id == "garage_lv3":
		light_pos = Vector3(0.0, 1.15, 1.18)
		add_light = true
		omni_range = 4.6
	elif ItemCatalog.is_vehicle(item_id):
		light_pos = Vector3(0.0, 0.42, 0.88)
		add_light = true
		omni_range = 2.6

	if add_light:
		var ol: OmniLight3D = OmniLight3D.new()
		ol.position = light_pos
		ol.light_color = light_col
		ol.omni_range = omni_range
		ol.shadow_enabled = false
		ol.light_energy = lerpf(0.0, 1.65, _night_factor)
		ol.visible = _night_factor > 0.02
		holder.add_child(ol)
		_night_lights.append(ol)
		return ol
	return null


func trigger_swing_push(uid: int) -> void:
	var pushed: bool = false
	for entry: Dictionary in _swing_seats:
		if int(entry.get("uid", -1)) == uid:
			var angle: float = float(entry.get("angle", 0.0))
			var vel: float = float(entry.get("vel", 0.0))
			var dir: float = (-1.0 if angle > 0.02 else 1.0) if absf(vel) < 0.08 else (1.0 if vel >= 0.0 else -1.0)
			entry["vel"] = clampf(vel + dir * 1.35, -2.6, 2.6)
			pushed = true
	if pushed:
		SoundManager.play_sfx("shop_open", 0.05, -10.5)


func spawn_water_ripples(center: Vector3, with_droplets: bool = false) -> void:
	var ring_count: int = 3 if with_droplets else 2
	for i: int in range(ring_count):
		var ring: MeshInstance3D = MeshInstance3D.new()
		var tm: TorusMesh = TorusMesh.new()
		tm.inner_radius = 0.28
		tm.outer_radius = 0.34
		tm.rings = 16
		tm.ring_segments = 6
		ring.mesh = tm
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.86, 0.97, 1.0, 0.82)
		ring.material_override = mat
		ring.position = Vector3(center.x, 0.088, center.z)
		ring.scale = Vector3(0.22, 0.14, 0.22)
		add_child(ring)
		var tw: Tween = create_tween()
		tw.tween_interval(float(i) * 0.16)
		tw.tween_property(ring, "scale", Vector3(1.68, 0.10, 1.68), 0.82).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.82).set_ease(Tween.EASE_IN)
		tw.tween_callback(ring.queue_free)

	if with_droplets:
		var d_mat: StandardMaterial3D = StandardMaterial3D.new()
		d_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		d_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		d_mat.albedo_color = Color(0.82, 0.96, 1.0, 0.92)
		var d_mesh: SphereMesh = SphereMesh.new()
		d_mesh.radius = 0.042
		d_mesh.height = 0.084
		d_mesh.radial_segments = 6
		d_mesh.rings = 4
		for j: int in range(7):
			var drop: MeshInstance3D = MeshInstance3D.new()
			drop.mesh = d_mesh
			drop.material_override = d_mat
			drop.position = Vector3(center.x, 0.11, center.z)
			add_child(drop)
			var ang: float = (float(j) / 7.0) * TAU + randf_range(-0.25, 0.25)
			var dist: float = randf_range(0.22, 0.42)
			var peak_y: float = randf_range(0.32, 0.56)
			var mid_p: Vector3 = Vector3(center.x + cos(ang) * dist * 0.5, peak_y, center.z + sin(ang) * dist * 0.5)
			var end_p: Vector3 = Vector3(center.x + cos(ang) * dist, 0.06, center.z + sin(ang) * dist)
			var dtw: Tween = create_tween()
			dtw.tween_property(drop, "position", mid_p, 0.24).set_ease(Tween.EASE_OUT)
			dtw.tween_property(drop, "position", end_p, 0.26).set_ease(Tween.EASE_IN)
			dtw.parallel().tween_property(drop, "scale", Vector3(0.2, 0.2, 0.2), 0.26)
			dtw.tween_callback(drop.queue_free)


func trigger_pond_interaction(uid: int) -> void:
	var pc: Vector3 = get_pond_center(uid)
	spawn_water_ripples(Vector3(pc.x, 0.088, pc.z), false)
	SoundManager.play_sfx("pet_water", 0.06, -8.5)
	if _habitat_pets.has(uid):
		var actor: Node3D = _habitat_pets[uid] as Node3D
		if is_instance_valid(actor) and actor.pet_kind == "fish":
			actor.trigger_fish_leap()
			spawn_water_ripples(Vector3(actor.position.x, 0.088, actor.position.z), true)


func spawn_campfire_sparks(world_pos: Vector3) -> void:
	SoundManager.play_sfx("paint_brush", 0.06, -9.5)
	var s_mesh: BoxMesh = BoxMesh.new()
	s_mesh.size = Vector3(0.055, 0.055, 0.055)
	for i: int in range(7):
		var spark: MeshInstance3D = MeshInstance3D.new()
		spark.mesh = s_mesh
		var smat: StandardMaterial3D = StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.albedo_color = Color("#FFE066") if i % 2 == 0 else Color("#FF8C3B")
		spark.material_override = smat
		spark.position = world_pos + Vector3(randf_range(-0.12, 0.12), 0.30, randf_range(-0.12, 0.12))
		add_child(spark)
		var end_p: Vector3 = spark.position + Vector3(randf_range(-0.28, 0.28), randf_range(0.65, 1.15), randf_range(-0.28, 0.28))
		var tw: Tween = create_tween().set_parallel(true)
		tw.tween_property(spark, "position", end_p, 0.85).set_ease(Tween.EASE_OUT)
		tw.tween_property(spark, "scale", Vector3(0.15, 0.15, 0.15), 0.85)
		tw.tween_property(smat, "albedo_color:a", 0.0, 0.85)
		tw.chain().tween_callback(spark.queue_free)


func spawn_floating_hearts(world_pos: Vector3, count: int = 2) -> void:
	var h_mat: StandardMaterial3D = StandardMaterial3D.new()
	h_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	h_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	h_mat.albedo_color = Color(1.0, 0.42, 0.56, 0.96)
	var lobe_mesh: SphereMesh = SphereMesh.new()
	lobe_mesh.radius = 0.056
	lobe_mesh.height = 0.112
	lobe_mesh.radial_segments = 8
	lobe_mesh.rings = 5
	var tip_mesh: BoxMesh = BoxMesh.new()
	tip_mesh.size = Vector3(0.105, 0.105, 0.068)

	for i: int in range(count):
		var heart: Node3D = Node3D.new()
		var left_lobe: MeshInstance3D = MeshInstance3D.new()
		left_lobe.mesh = lobe_mesh
		left_lobe.material_override = h_mat
		left_lobe.position = Vector3(-0.044, 0.036, 0.0)
		heart.add_child(left_lobe)

		var right_lobe: MeshInstance3D = MeshInstance3D.new()
		right_lobe.mesh = lobe_mesh
		right_lobe.material_override = h_mat
		right_lobe.position = Vector3(0.044, 0.036, 0.0)
		heart.add_child(right_lobe)

		var tip: MeshInstance3D = MeshInstance3D.new()
		tip.mesh = tip_mesh
		tip.material_override = h_mat
		tip.position = Vector3(0.0, -0.008, 0.0)
		tip.rotation_degrees = Vector3(0.0, 0.0, 45.0)
		heart.add_child(tip)

		var start_p: Vector3 = world_pos + Vector3((float(i) - float(count - 1) * 0.5) * 0.18 + randf_range(-0.05, 0.05), 0.04 * float(i), randf_range(-0.05, 0.05))
		heart.position = start_p
		heart.scale = Vector3(0.08, 0.08, 0.08)
		# Face toward isometric camera (~45° yaw)
		heart.rotation_degrees = Vector3(0.0, 45.0, 0.0)
		add_child(heart)

		var end_p: Vector3 = start_p + Vector3(randf_range(-0.18, 0.18), 0.92, randf_range(-0.18, 0.18))
		var tw: Tween = create_tween()
		tw.tween_interval(float(i) * 0.12)
		tw.tween_property(heart, "scale", Vector3(1.15, 1.15, 1.15), 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.parallel().tween_property(heart, "position", end_p, 1.05).set_ease(Tween.EASE_OUT)
		tw.tween_property(heart, "scale", Vector3(0.05, 0.05, 0.05), 0.24).set_ease(Tween.EASE_IN)
		tw.tween_callback(heart.queue_free)


func _trigger_item_interaction(uid: int, item_id: String, world_pos: Vector3) -> void:
	if item_id == "tree_swing_lv1":
		trigger_swing_push(uid)
	elif item_id == "cozy_pond":
		trigger_pond_interaction(uid)
	elif item_id == "campfire_tent":
		var holder: Node3D = placed_nodes.get(uid, null) as Node3D
		var fire_pos: Vector3 = world_pos
		if holder != null and placed_data.has(uid):
			var rot_y: float = float(int((placed_data[uid] as Dictionary).get("rot", 0))) * (-PI * 0.5)
			fire_pos = holder.position + Vector3(0.44, 0.0, 0.34).rotated(Vector3.UP, rot_y)
		spawn_campfire_sparks(fire_pos)
	elif ItemCatalog.is_rabbit_cage(item_id):
		for rid: String in ["pet_rabbit_white", "pet_rabbit_lop"]:
			if _pet_actors.has(rid):
				var r_actor: Node3D = _pet_actors[rid] as Node3D
				if is_instance_valid(r_actor):
					r_actor.trigger_pet_love()
		SoundManager.play_pet_sound("pet_rabbit_white")
	elif ItemCatalog.is_dog_house(item_id) and _habitat_pets.has(uid):
		var d_actor: Node3D = _habitat_pets[uid] as Node3D
		if is_instance_valid(d_actor) and d_actor.has_method("is_in_house") and bool(d_actor.call("is_in_house")):
			d_actor.trigger_pet_love()
			SoundManager.play_pet_sound(d_actor.pet_id)


# ============================================================
# Generalized 16-state auto-connect (fences & stone paths!)
# ============================================================
func _is_same_group_at(gx: int, gz: int, group: String, ignore_uid: int = -1) -> bool:
	var cell: Vector2i = Vector2i(gx, gz)
	if not occupancy.has(cell):
		return false
	var uid: int = int(occupancy[cell])
	if uid == ignore_uid or not placed_data.has(uid):
		return false
	var ed: Dictionary = placed_data[uid] as Dictionary
	return ItemCatalog.get_auto_connect_group(str(ed["item_id"])) == group


func _compute_group_mask(gx: int, gz: int, group: String, ignore_uid: int = -1) -> int:
	var mask: int = 0
	if _is_same_group_at(gx, gz - 1, group, ignore_uid):
		mask |= ItemCatalog.DIR_N
	if _is_same_group_at(gx + 1, gz, group, ignore_uid):
		mask |= ItemCatalog.DIR_E
	if _is_same_group_at(gx, gz + 1, group, ignore_uid):
		mask |= ItemCatalog.DIR_S
	if _is_same_group_at(gx - 1, gz, group, ignore_uid):
		mask |= ItemCatalog.DIR_W
	return mask


func _compute_fence_mask(gx: int, gz: int, ignore_uid: int = -1) -> int:
	return _compute_group_mask(gx, gz, "fence", ignore_uid)


func _refresh_group_node_at(gx: int, gz: int, group: String) -> void:
	var cell: Vector2i = Vector2i(gx, gz)
	if not occupancy.has(cell):
		return
	var uid: int = int(occupancy[cell])
	if not placed_data.has(uid) or not placed_nodes.has(uid):
		return
	var ed: Dictionary = placed_data[uid] as Dictionary
	if ItemCatalog.get_auto_connect_group(str(ed["item_id"])) != group:
		return
	var holder: Node3D = placed_nodes[uid] as Node3D
	_attach_model_to_holder(holder, str(ed["item_id"]), 0, gx, gz, -1)


func _update_group_and_neighbors(gx: int, gz: int, group: String) -> void:
	if group.is_empty():
		return
	_refresh_group_node_at(gx, gz, group)
	_refresh_group_node_at(gx, gz - 1, group)
	_refresh_group_node_at(gx + 1, gz, group)
	_refresh_group_node_at(gx, gz + 1, group)
	_refresh_group_node_at(gx - 1, gz, group)


func _update_all_auto_connects() -> void:
	for uid_var: Variant in placed_data.keys():
		var uid: int = int(uid_var)
		var ed: Dictionary = placed_data[uid] as Dictionary
		var grp: String = ItemCatalog.get_auto_connect_group(str(ed["item_id"]))
		if not grp.is_empty():
			_refresh_group_node_at(int(ed["gx"]), int(ed["gz"]), grp)


# ============================================================
# Placement & Move mode
# ============================================================
func is_placing() -> bool:
	return _placement_active


func start_placing_new(item_id: String, preferred_gx: int = -1, preferred_gz: int = -1) -> void:
	if not ItemCatalog.has_item(item_id):
		return
	clear_selection()
	_placement_active = true
	_is_moving_existing = false
	_moving_uid = -1
	_active_item_id = item_id
	_ghost_rot = 0
	_ghost_park_garage_uid = -1

	if ItemCatalog.is_vehicle(item_id):
		# Auto-snap straight onto the first available garage for instant delight!
		for uid_var: Variant in placed_data.keys():
			var uid: int = int(uid_var)
			if ItemCatalog.is_garage(str((placed_data[uid] as Dictionary)["item_id"])):
				if _get_car_parked_in_garage(uid) == -1:
					_ghost_park_garage_uid = uid
					break

	if _ghost_park_garage_uid < 0:
		if preferred_gx >= 0 and preferred_gz >= 0:
			var fp: Vector2i = ItemCatalog.get_rotated_size(item_id, _ghost_rot)
			_ghost_gx = clampi(preferred_gx, 0, GRID_SIZE - fp.x)
			_ghost_gz = clampi(preferred_gz, 0, GRID_SIZE - fp.y)
		else:
			var spot: Vector2i = _find_first_free_spot(item_id, _ghost_rot)
			_ghost_gx = spot.x
			_ghost_gz = spot.y

	_grid_overlay.visible = true
	_ghost_root.visible = true
	_rebuild_ghost_visual()
	_update_ghost_transform()


func start_moving_selected() -> void:
	if _selected_uid < 0 or not placed_data.has(_selected_uid):
		return
	var ed: Dictionary = placed_data[_selected_uid] as Dictionary
	var uid: int = _selected_uid
	clear_selection()

	_placement_active = true
	_is_moving_existing = true
	_moving_uid = uid
	_active_item_id = str(ed["item_id"])
	_ghost_gx = int(ed["gx"])
	_ghost_gz = int(ed["gz"])
	_ghost_rot = int(ed["rot"])
	_ghost_park_garage_uid = int(ed.get("parked_garage_uid", -1))

	if placed_nodes.has(uid):
		(placed_nodes[uid] as Node3D).visible = false

	_grid_overlay.visible = true
	_ghost_root.visible = true
	_rebuild_ghost_visual()
	_update_ghost_transform()


func rotate_ghost() -> void:
	if not _placement_active:
		return
	if ItemCatalog.is_auto_connect(_active_item_id) or _ghost_park_garage_uid >= 0:
		return
	_ghost_rot = posmod(_ghost_rot + 1, 4)
	var fp: Vector2i = ItemCatalog.get_rotated_size(_active_item_id, _ghost_rot)
	_ghost_gx = clampi(_ghost_gx, 0, GRID_SIZE - fp.x)
	_ghost_gz = clampi(_ghost_gz, 0, GRID_SIZE - fp.y)
	_rebuild_ghost_visual()
	_update_ghost_transform()


func cancel_placement() -> void:
	if _is_moving_existing and placed_nodes.has(_moving_uid):
		(placed_nodes[_moving_uid] as Node3D).visible = true
	_placement_active = false
	_is_moving_existing = false
	_moving_uid = -1
	_active_item_id = ""
	_ghost_park_garage_uid = -1
	if _ghost_root != null:
		_ghost_root.visible = false
	if _grid_overlay != null:
		_grid_overlay.visible = false


func confirm_placement() -> Dictionary:
	if not _placement_active or not _ghost_valid:
		return {"ok": false}

	var item_id: String = _active_item_id
	var fp: Vector2i = ItemCatalog.get_rotated_size(item_id, _ghost_rot)
	var grp: String = ItemCatalog.get_auto_connect_group(item_id)

	if _is_moving_existing:
		var uid: int = _moving_uid
		var ed: Dictionary = placed_data[uid] as Dictionary
		var old_gx: int = int(ed["gx"])
		var old_gz: int = int(ed["gz"])
		var old_fp: Vector2i = ItemCatalog.get_rotated_size(item_id, int(ed["rot"]))
		var old_g_uid: int = int(ed.get("parked_garage_uid", -1))

		if old_g_uid < 0:
			_release_cells(uid, old_gx, old_gz, old_fp)

		var holder: Node3D = placed_nodes[uid] as Node3D
		if _ghost_park_garage_uid >= 0 and ItemCatalog.is_vehicle(item_id):
			var ged: Dictionary = placed_data[_ghost_park_garage_uid] as Dictionary
			ed["parked_garage_uid"] = _ghost_park_garage_uid
			ed["park_mode"] = "half"
			ed["gx"] = int(ged["gx"])
			ed["gz"] = int(ged["gz"])
			ed["rot"] = int(ged["rot"])
			var tf: Dictionary = _compute_parked_car_transform(_ghost_park_garage_uid, "half")
			holder.position = tf["pos"] as Vector3
			holder.visible = true
			_attach_model_to_holder(holder, item_id, int(tf["rot"]), int(ed["gx"]), int(ed["gz"]), uid)
		else:
			ed.erase("parked_garage_uid")
			ed.erase("park_mode")
			ed["gx"] = _ghost_gx
			ed["gz"] = _ghost_gz
			ed["rot"] = _ghost_rot
			_occupy_cells(uid, _ghost_gx, _ghost_gz, fp)
			holder.position = grid_to_world(_ghost_gx, _ghost_gz, fp)
			holder.visible = true
			_attach_model_to_holder(holder, item_id, _ghost_rot, _ghost_gx, _ghost_gz, uid)

		var tw: Tween = create_tween()
		holder.scale = Vector3(0.76, 0.65, 0.76)
		tw.tween_property(holder, "scale", Vector3(1.08, 0.94, 1.08), 0.14).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_property(holder, "scale", Vector3.ONE, 0.12).set_ease(Tween.EASE_OUT)
		spawn_puff_effect(holder.position, maxf(0.85, float(max(fp.x, fp.y)) * 0.58), false)

		if ItemCatalog.is_garage(item_id):
			_sync_all_parked_car_positions()
		if ItemCatalog.is_rabbit_cage(item_id):
			_relocate_rabbits_to_cage()
		if item_id == "garden_bed_lv1" or item_id == "cozy_pond" or ItemCatalog.is_dog_house(item_id):
			_relocate_habitat_pet(uid)
		if not grp.is_empty():
			_update_group_and_neighbors(old_gx, old_gz, grp)
			_update_group_and_neighbors(_ghost_gx, _ghost_gz, grp)

		nudge_pets_out_of_solid_tiles()
		_sync_save_placed()
		cancel_placement()
		return {"ok": true, "mode": "move", "item_id": item_id, "remaining": SaveManager.get_inventory_count(item_id)}

	if not SaveManager.consume_inventory(item_id):
		cancel_placement()
		return {"ok": false}

	var new_uid: int = SaveManager.allocate_uid()
	var entry: Dictionary = {
		"uid": new_uid,
		"item_id": item_id,
		"gx": _ghost_gx,
		"gz": _ghost_gz,
		"rot": _ghost_rot,
	}
	if _ghost_park_garage_uid >= 0 and ItemCatalog.is_vehicle(item_id):
		var ged2: Dictionary = placed_data[_ghost_park_garage_uid] as Dictionary
		entry["parked_garage_uid"] = _ghost_park_garage_uid
		entry["park_mode"] = "half"
		entry["gx"] = int(ged2["gx"])
		entry["gz"] = int(ged2["gz"])
		entry["rot"] = int(ged2["rot"])
		placed_data[new_uid] = entry
		_spawn_object_node(entry, true)
	else:
		placed_data[new_uid] = entry
		_occupy_cells(new_uid, _ghost_gx, _ghost_gz, fp)
		_spawn_object_node(entry, true)

	if not grp.is_empty():
		_update_group_and_neighbors(_ghost_gx, _ghost_gz, grp)

	nudge_pets_out_of_solid_tiles()
	_sync_save_placed()

	var remaining: int = SaveManager.get_inventory_count(item_id)
	if remaining > 0:
		_ghost_park_garage_uid = -1
		var next_spot: Vector2i = _find_next_adjacent_spot(_ghost_gx, _ghost_gz, item_id, _ghost_rot)
		_ghost_gx = next_spot.x
		_ghost_gz = next_spot.y
		_rebuild_ghost_visual()
		_update_ghost_transform()
	else:
		cancel_placement()

	return {"ok": true, "mode": "new", "item_id": item_id, "remaining": remaining}


func _find_next_adjacent_spot(gx: int, gz: int, item_id: String, rot: int) -> Vector2i:
	var fp: Vector2i = ItemCatalog.get_rotated_size(item_id, rot)
	var offsets: Array[Vector2i] = [
		Vector2i(fp.x, 0),
		Vector2i(0, fp.y),
		Vector2i(-fp.x, 0),
		Vector2i(0, -fp.y),
	]
	for off: Vector2i in offsets:
		var nx: int = gx + off.x
		var nz: int = gz + off.y
		if can_place(nx, nz, fp):
			return Vector2i(nx, nz)
	return _find_first_free_spot(item_id, rot)


func _rebuild_ghost_visual() -> void:
	for c: Node in _ghost_model_holder.get_children():
		c.queue_free()
	if _active_item_id.is_empty():
		return
	var model_path: String = ""
	var rot_y: float = float(_ghost_rot) * (-PI * 0.5)
	if ItemCatalog.is_auto_connect(_active_item_id):
		var grp: String = ItemCatalog.get_auto_connect_group(_active_item_id)
		var mask: int = _compute_group_mask(_ghost_gx, _ghost_gz, grp, _moving_uid)
		var fv: Dictionary = ItemCatalog.get_auto_connect_variant(grp, mask)
		model_path = str(fv["model"])
		rot_y = float(fv["rot_y"])
	else:
		var info: Dictionary = ItemCatalog.get_item(_active_item_id)
		model_path = str(info.get("model", ""))

	var scene: PackedScene = ItemCatalog.load_model_scene(model_path)
	if scene != null:
		var model: Node3D = scene.instantiate() as Node3D
		model.rotation.y = rot_y
		_ghost_model_holder.add_child(model)


func _update_ghost_transform() -> void:
	var fp: Vector2i = ItemCatalog.get_rotated_size(_active_item_id, _ghost_rot)
	var pad_mesh: PlaneMesh = _ghost_pad.mesh as PlaneMesh
	if _ghost_park_garage_uid >= 0 and ItemCatalog.is_vehicle(_active_item_id) and placed_data.has(_ghost_park_garage_uid):
		var tf: Dictionary = _compute_parked_car_transform(_ghost_park_garage_uid, "half")
		_ghost_root.position = tf["pos"] as Vector3
		for c: Node in _ghost_model_holder.get_children():
			if c is Node3D:
				(c as Node3D).rotation.y = float(tf["rot_y"])
		var p_fp: Vector2i = ItemCatalog.get_rotated_size(_active_item_id, int(tf["rot"]))
		pad_mesh.size = Vector2(float(p_fp.x) * TILE_SIZE, float(p_fp.y) * TILE_SIZE)
		_ghost_valid = true
		_ghost_pad_mat.albedo_color = Color(0.22, 0.85, 0.42, 0.56)
	else:
		_ghost_root.position = grid_to_world(_ghost_gx, _ghost_gz, fp)
		pad_mesh.size = Vector2(float(fp.x) * TILE_SIZE, float(fp.y) * TILE_SIZE)
		_ghost_valid = can_place(_ghost_gx, _ghost_gz, fp, _moving_uid)
		if _ghost_valid:
			_ghost_pad_mat.albedo_color = Color(0.22, 0.85, 0.42, 0.56)
		else:
			_ghost_pad_mat.albedo_color = Color(0.92, 0.30, 0.28, 0.58)
	placement_changed.emit(_ghost_valid, _ghost_gx, _ghost_gz)


# ============================================================
# Selection, Upgrade, Rotate, Store
# ============================================================
func _on_ground_tapped(screen_pos: Vector2) -> void:
	if iso_camera == null:
		return
	var hit: Variant = iso_camera.screen_to_ground(screen_pos)
	if hit == null:
		return
	var world_pos: Vector3 = hit as Vector3

	if _placement_active:
		if ItemCatalog.is_vehicle(_active_item_id):
			var tap_cell: Vector2i = world_to_grid_raw(world_pos)
			var found_g: int = _find_free_garage_at_cell(tap_cell, _moving_uid)
			if found_g >= 0:
				_ghost_park_garage_uid = found_g
				_update_ghost_transform()
				return
			_ghost_park_garage_uid = -1
		var fp: Vector2i = ItemCatalog.get_rotated_size(_active_item_id, _ghost_rot)
		var g: Vector2i = world_to_grid_clamped(world_pos, fp)
		_ghost_gx = g.x
		_ghost_gz = g.y
		if ItemCatalog.is_auto_connect(_active_item_id):
			_rebuild_ghost_visual()
		_update_ghost_transform()
		return

	# Check parked cars first so you can easily tap a car's hood to select/slide it!
	if not showcase_mode:
		for uid_var: Variant in placed_data.keys():
			var puid: int = int(uid_var)
			var ped: Dictionary = placed_data[puid] as Dictionary
			if int(ped.get("parked_garage_uid", -1)) >= 0 and placed_nodes.has(puid):
				var pnode: Node3D = placed_nodes[puid] as Node3D
				var dist_car: float = Vector2(world_pos.x - pnode.position.x, world_pos.z - pnode.position.z).length()
				if dist_car < 0.65:
					select_object(puid)
					return

	# Check habitat pets (snails in Garden Beds, fish/sharks in Cozy Ponds)
	for h_uid_var: Variant in _habitat_pets.keys():
		var h_uid: int = int(h_uid_var)
		var h_actor: Node3D = _habitat_pets[h_uid] as Node3D
		if is_instance_valid(h_actor):
			var hd: float = Vector2(world_pos.x - h_actor.position.x, world_pos.z - h_actor.position.z).length()
			var h_tap_r: float = 0.56 if h_actor.pet_kind == "dog" else (0.44 if h_actor.pet_kind == "snail" else 0.48)
			if hd < h_tap_r:
				h_actor.trigger_pet_love()
				pet_tapped.emit(h_actor.pet_id)
				if not showcase_mode:
					select_object(h_uid)
				return

	# Check pet tap first for cute hop, sit & floating hearts!
	for pid_var: Variant in _pet_actors.keys():
		var pid: String = str(pid_var)
		var actor: Node3D = _pet_actors[pid] as Node3D
		if is_instance_valid(actor):
			var d: float = Vector2(world_pos.x - actor.position.x, world_pos.z - actor.position.z).length()
			var tap_r: float = 0.42 if actor.pet_kind == "snail" else 0.58
			if d < tap_r:
				actor.trigger_pet_love()
				pet_tapped.emit(pid)
				return

	var cell: Vector2i = world_to_grid_raw(world_pos)
	if occupancy.has(cell):
		var uid: int = int(occupancy[cell])
		var tapped_item_id: String = str((placed_data[uid] as Dictionary)["item_id"]) if placed_data.has(uid) else ""
		if not tapped_item_id.is_empty():
			_trigger_item_interaction(uid, tapped_item_id, world_pos)
		if showcase_mode:
			return
		select_object(uid)
	elif not showcase_mode:
		clear_selection()


func select_object(uid: int) -> void:
	if not placed_data.has(uid):
		clear_selection()
		return
	_selected_uid = uid
	var ed: Dictionary = placed_data[uid] as Dictionary
	var item_id: String = str(ed["item_id"])
	var fp: Vector2i = ItemCatalog.get_rotated_size(item_id, int(ed["rot"]))
	var sel_mesh: PlaneMesh = _selection_pad.mesh as PlaneMesh
	if int(ed.get("parked_garage_uid", -1)) >= 0 and placed_nodes.has(uid):
		sel_mesh.size = Vector2(float(fp.x) * TILE_SIZE + 0.14, float(fp.y) * TILE_SIZE + 0.14)
		_selection_pad.position = (placed_nodes[uid] as Node3D).position + Vector3(0.0, 0.02, 0.0)
	else:
		sel_mesh.size = Vector2(float(fp.x) * TILE_SIZE + 0.14, float(fp.y) * TILE_SIZE + 0.14)
		_selection_pad.position = grid_to_world(int(ed["gx"]), int(ed["gz"]), fp) + Vector3(0.0, 0.028, 0.0)
	_selection_pad.visible = true
	object_selected.emit(uid, item_id)


func clear_selection() -> void:
	_selected_uid = -1
	if _selection_pad != null:
		_selection_pad.visible = false
	selection_cleared.emit()


func rotate_selected() -> bool:
	if _selected_uid < 0 or not placed_data.has(_selected_uid):
		return false
	var ed: Dictionary = placed_data[_selected_uid] as Dictionary
	var item_id: String = str(ed["item_id"])
	if ItemCatalog.is_auto_connect(item_id) or int(ed.get("parked_garage_uid", -1)) >= 0:
		return false
	var old_rot: int = int(ed["rot"])
	var new_rot: int = posmod(old_rot + 1, 4)
	var old_fp: Vector2i = ItemCatalog.get_rotated_size(item_id, old_rot)
	var new_fp: Vector2i = ItemCatalog.get_rotated_size(item_id, new_rot)
	var gx: int = int(ed["gx"])
	var gz: int = int(ed["gz"])

	if not can_place(gx, gz, new_fp, _selected_uid):
		return false

	_release_cells(_selected_uid, gx, gz, old_fp)
	ed["rot"] = new_rot
	_occupy_cells(_selected_uid, gx, gz, new_fp)
	var holder: Node3D = placed_nodes[_selected_uid] as Node3D
	holder.position = grid_to_world(gx, gz, new_fp)
	_attach_model_to_holder(holder, item_id, new_rot, gx, gz, -1)
	if ItemCatalog.is_garage(item_id):
		_sync_all_parked_car_positions()
	if ItemCatalog.is_rabbit_cage(item_id):
		_relocate_rabbits_to_cage()
	if item_id == "garden_bed_lv1" or item_id == "cozy_pond" or ItemCatalog.is_dog_house(item_id):
		_relocate_habitat_pet(_selected_uid)
	_sync_save_placed()
	select_object(_selected_uid)
	return true


func is_selected_parked_car() -> bool:
	if _selected_uid < 0 or not placed_data.has(_selected_uid):
		return false
	return int((placed_data[_selected_uid] as Dictionary).get("parked_garage_uid", -1)) >= 0


func get_selected_park_mode() -> String:
	if _selected_uid < 0 or not placed_data.has(_selected_uid):
		return "half"
	return str((placed_data[_selected_uid] as Dictionary).get("park_mode", "half"))


func toggle_selected_park_mode() -> String:
	if not is_selected_parked_car():
		return ""
	var uid: int = _selected_uid
	var ed: Dictionary = placed_data[uid] as Dictionary
	var g_uid: int = int(ed.get("parked_garage_uid", -1))
	var new_mode: String = "in" if str(ed.get("park_mode", "half")) == "half" else "half"
	ed["park_mode"] = new_mode
	var tf: Dictionary = _compute_parked_car_transform(g_uid, new_mode)
	var holder: Node3D = placed_nodes[uid] as Node3D
	var tw: Tween = create_tween()
	tw.tween_property(holder, "position", tf["pos"] as Vector3, 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_selection_pad.position = (tf["pos"] as Vector3) + Vector3(0.0, 0.02, 0.0)
	_sync_save_placed()
	return new_mode


func upgrade_selected() -> Dictionary:
	if _selected_uid < 0 or not placed_data.has(_selected_uid):
		return {"ok": false, "reason": "none"}
	var uid: int = _selected_uid
	var ed: Dictionary = placed_data[uid] as Dictionary
	var item_id: String = str(ed["item_id"])
	var info: Dictionary = ItemCatalog.get_item(item_id)
	var next_id: String = str(info.get("upgrade_to", ""))
	if next_id.is_empty() or not ItemCatalog.has_item(next_id):
		return {"ok": false, "reason": "max"}
	var cost: int = int(info.get("upgrade_cost", 1))
	if not SaveManager.spend_coins(cost):
		return {"ok": false, "reason": "coins", "cost": cost}

	var gx: int = int(ed["gx"])
	var gz: int = int(ed["gz"])
	var rot: int = int(ed["rot"])
	ed["item_id"] = next_id

	var holder: Node3D = placed_nodes[uid] as Node3D
	holder.name = "Item_%d_%s" % [uid, next_id]
	_attach_model_to_holder(holder, next_id, rot, gx, gz, uid)

	var next_info: Dictionary = ItemCatalog.get_item(next_id)
	var next_lvl: int = int(next_info.get("level", 1))
	if next_id.begins_with("cottage_"):
		SaveManager.note_house_level(next_lvl)

	spawn_puff_effect(holder.position, 1.35, true)
	holder.scale = Vector3(0.68, 0.56, 0.68)
	var tw: Tween = create_tween()
	tw.tween_property(holder, "scale", Vector3(1.14, 1.10, 1.14), 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(holder, "scale", Vector3.ONE, 0.14).set_ease(Tween.EASE_IN_OUT)

	_sync_save_placed()
	select_object(uid)
	return {"ok": true, "new_item_id": next_id, "level": next_lvl}


func downgrade_selected() -> Dictionary:
	if _selected_uid < 0 or not placed_data.has(_selected_uid):
		return {"ok": false, "reason": "none"}
	var uid: int = _selected_uid
	var ed: Dictionary = placed_data[uid] as Dictionary
	var item_id: String = str(ed["item_id"])
	var info: Dictionary = ItemCatalog.get_item(item_id)
	var prev_id: String = str(info.get("downgrade_to", ""))
	if prev_id.is_empty() or not ItemCatalog.has_item(prev_id):
		return {"ok": false, "reason": "min"}

	var gx: int = int(ed["gx"])
	var gz: int = int(ed["gz"])
	var rot: int = int(ed["rot"])
	ed["item_id"] = prev_id

	var holder: Node3D = placed_nodes[uid] as Node3D
	holder.name = "Item_%d_%s" % [uid, prev_id]
	_attach_model_to_holder(holder, prev_id, rot, gx, gz, uid)

	spawn_puff_effect(holder.position, 1.25, false)
	holder.scale = Vector3(0.76, 0.68, 0.76)
	var tw: Tween = create_tween()
	tw.tween_property(holder, "scale", Vector3(1.08, 1.06, 1.08), 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(holder, "scale", Vector3.ONE, 0.12).set_ease(Tween.EASE_IN_OUT)

	_sync_save_placed()
	select_object(uid)
	var prev_info: Dictionary = ItemCatalog.get_item(prev_id)
	return {"ok": true, "new_item_id": prev_id, "level": int(prev_info.get("level", 1))}


func set_selected_prime_color(color_key: String) -> bool:
	if _selected_uid < 0 or not placed_data.has(_selected_uid):
		return false
	if not ItemCatalog.HOUSE_PRIME_COLORS.has(color_key):
		return false
	var uid: int = _selected_uid
	var ed: Dictionary = placed_data[uid] as Dictionary
	var item_id: String = str(ed["item_id"])
	if not ItemCatalog.is_color_editable(item_id):
		return false
	ed["prime_color"] = color_key
	var holder: Node3D = placed_nodes[uid] as Node3D
	_apply_house_prime_color(holder, color_key, ItemCatalog.get_prime_color_mode(item_id))
	var tw: Tween = create_tween()
	holder.scale = Vector3(0.96, 1.05, 0.96)
	tw.tween_property(holder, "scale", Vector3.ONE, 0.14).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_sync_save_placed()
	return true


func get_selected_prime_color() -> String:
	if _selected_uid < 0 or not placed_data.has(_selected_uid):
		return "terracotta"
	var ed: Dictionary = placed_data[_selected_uid] as Dictionary
	return str(ed.get("prime_color", ItemCatalog.get_default_prime_color(str(ed["item_id"]))))


func store_selected() -> String:
	if _selected_uid < 0 or not placed_data.has(_selected_uid):
		return ""
	var uid: int = _selected_uid
	var ed: Dictionary = placed_data[uid] as Dictionary
	var item_id: String = str(ed["item_id"])
	var gx: int = int(ed["gx"])
	var gz: int = int(ed["gz"])
	var fp: Vector2i = ItemCatalog.get_rotated_size(item_id, int(ed["rot"]))
	var grp: String = ItemCatalog.get_auto_connect_group(item_id)

	# If storing a garage, safely return its parked car to the Bag too!
	if ItemCatalog.is_garage(item_id):
		var parked_uid: int = _get_car_parked_in_garage(uid)
		if parked_uid >= 0 and placed_data.has(parked_uid):
			var p_item_id: String = str((placed_data[parked_uid] as Dictionary)["item_id"])
			placed_data.erase(parked_uid)
			if placed_nodes.has(parked_uid):
				(placed_nodes[parked_uid] as Node3D).queue_free()
				placed_nodes.erase(parked_uid)
			SaveManager.add_inventory(p_item_id, 1)

	if _habitat_pets.has(uid):
		var h_actor: Node3D = _habitat_pets[uid] as Node3D
		if is_instance_valid(h_actor):
			_cleanup_actor_glow_light(h_actor)
			h_actor.queue_free()
		_habitat_pets.erase(uid)

	if int(ed.get("parked_garage_uid", -1)) < 0:
		_release_cells(uid, gx, gz, fp)
	placed_data.erase(uid)
	if placed_nodes.has(uid):
		(placed_nodes[uid] as Node3D).queue_free()
		placed_nodes.erase(uid)

	if not grp.is_empty():
		_update_group_and_neighbors(gx, gz, grp)

	SaveManager.add_inventory(item_id, 1)
	_sync_save_placed()
	clear_selection()
	return item_id


func _sync_save_placed() -> void:
	var arr: Array = []
	for uid_var: Variant in placed_data.keys():
		arr.append(placed_data[uid_var])
	SaveManager.placed_objects = arr
	SaveManager.save_game()
	if not showcase_mode:
		CloudSync.schedule_push()


func place_item_direct_for_test(item_id: String, gx: int, gz: int, rot: int = 0) -> int:
	var fp: Vector2i = ItemCatalog.get_rotated_size(item_id, rot)
	if not can_place(gx, gz, fp):
		return -1
	if not SaveManager.consume_inventory(item_id):
		return -1
	var uid: int = SaveManager.allocate_uid()
	var entry: Dictionary = {"uid": uid, "item_id": item_id, "gx": gx, "gz": gz, "rot": rot}
	placed_data[uid] = entry
	_occupy_cells(uid, gx, gz, fp)
	_spawn_object_node(entry, false)
	var grp: String = ItemCatalog.get_auto_connect_group(item_id)
	if not grp.is_empty():
		_update_group_and_neighbors(gx, gz, grp)
	_sync_save_placed()
	return uid


func park_car_direct_for_test(item_id: String, garage_uid: int, mode: String = "half") -> int:
	if not placed_data.has(garage_uid):
		return -1
	if _get_car_parked_in_garage(garage_uid) >= 0:
		return -1
	if not SaveManager.consume_inventory(item_id):
		return -1
	var ged: Dictionary = placed_data[garage_uid] as Dictionary
	var uid: int = SaveManager.allocate_uid()
	var entry: Dictionary = {
		"uid": uid,
		"item_id": item_id,
		"gx": int(ged["gx"]),
		"gz": int(ged["gz"]),
		"rot": int(ged["rot"]),
		"parked_garage_uid": garage_uid,
		"park_mode": mode,
	}
	placed_data[uid] = entry
	_spawn_object_node(entry, false)
	_sync_save_placed()
	return uid
