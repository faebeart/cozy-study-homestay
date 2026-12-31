extends Node3D

enum State { IDLE, WALK, SIT, LAY_DOWN, GO_TO_HOUSE, IN_HOUSE }

var pet_id: String = ""
var pet_kind: String = "dog"
var pet_level: int = 1
var host_uid: int = -1
var stay_put: bool = false
var world_ref: Node3D = null
var current_state: State = State.IDLE

var _model_root: Node3D = null
var _body: Node3D = null
var _head: Node3D = null
var _tail: Node3D = null
var _shell: Node3D = null
var _fin_l: Node3D = null
var _fin_r: Node3D = null
var _leg_fl: Node3D = null
var _leg_fr: Node3D = null
var _leg_bl: Node3D = null
var _leg_br: Node3D = null

var _pond_center: Vector3 = Vector3.ZERO
var _swim_y: float = 0.06
var _orbit_r: float = 0.38
var _swim_angle: float = 0.0
var _swim_dir: float = 1.0
var _swim_speed: float = 0.85

var _rest_pos: Dictionary = {}
var _rest_rot: Dictionary = {}
var _rest_scale: Dictionary = {}

var _state_timer: float = 1.8
var _anim_time: float = 0.0
var _waypoints: Array[Vector3] = []
var _walk_speed: float = 1.05
var _hop_timer: float = 0.0
var _leap_timer: float = 0.0
var _leap_dur: float = 0.72
var _celebrate_timer: float = 0.0
var _celebrate_base_yaw: float = 0.0
var _head_look_yaw: float = 0.0
var _head_look_timer: float = 1.5
var _phase: float = 0.0
var _house_door_info: Dictionary = {}
var _house_tween: Tween = null
var _in_house_nod_timer: float = 0.0
var _house_cooldown: float = 0.0


func setup(p_pet_id: String, p_world: Node3D, spawn_pos: Vector3, p_level: int = 1, p_host_uid: int = -1) -> void:
	pet_id = p_pet_id
	pet_level = max(1, p_level)
	host_uid = p_host_uid
	world_ref = p_world
	var info: Dictionary = ItemCatalog.get_pet(pet_id)
	pet_kind = str(info.get("kind", "dog"))
	if pet_kind == "snail":
		_walk_speed = 0.24
	elif pet_kind == "fish":
		_walk_speed = 0.45
		_swim_angle = randf() * TAU
		_swim_dir = 1.0 if randf() < 0.5 else -1.0
		_swim_speed = 0.82
	elif pet_kind == "rabbit":
		_walk_speed = 0.72
	elif pet_kind == "cat":
		_walk_speed = 0.98
	else:
		_walk_speed = 1.12
	_phase = randf() * TAU
	_house_cooldown = randf_range(18.0, 32.0)
	position = spawn_pos

	var lvl_info: Dictionary = ItemCatalog.get_pet_level_info(pet_id, pet_level)
	var model_path: String = str(lvl_info.get("model", info.get("model", "")))
	reload_model(model_path, pet_level)

	_pick_next_state(true)


func set_pond_orbit(center: Vector3, swim_y: float, orbit_r: float) -> void:
	_pond_center = center
	_swim_y = swim_y
	_orbit_r = clampf(orbit_r, 0.24, 0.44)
	_swim_speed = 0.92 if pet_level == 1 else (0.76 if pet_level == 2 else 0.66)
	var r: float = _orbit_r
	position = Vector3(_pond_center.x + cos(_swim_angle) * r, _swim_y, _pond_center.z + sin(_swim_angle) * r)


func reload_model(model_path: String, new_level: int = -1) -> Node3D:
	if new_level > 0:
		pet_level = new_level
	if _model_root != null and is_instance_valid(_model_root):
		_model_root.queue_free()
	_model_root = null
	_body = null
	_head = null
	_tail = null
	_shell = null
	_fin_l = null
	_fin_r = null
	_leg_fl = null
	_leg_fr = null
	_leg_bl = null
	_leg_br = null
	_rest_pos.clear()
	_rest_rot.clear()
	_rest_scale.clear()

	var scene: PackedScene = ItemCatalog.load_model_scene(model_path)
	if scene != null:
		_model_root = scene.instantiate() as Node3D
		add_child(_model_root)
		_bind_joints(_model_root)
	return _model_root


func _bind_joints(node: Node) -> void:
	if node is Node3D:
		var n3: Node3D = node as Node3D
		var nm: String = n3.name
		if nm.begins_with("Body") and _body == null:
			_body = n3
			_cache_rest("body", n3)
		elif nm.begins_with("Head") and _head == null:
			_head = n3
			_cache_rest("head", n3)
		elif nm.begins_with("Tail") and _tail == null:
			_tail = n3
			_cache_rest("tail", n3)
		elif nm.begins_with("Shell") and _shell == null:
			_shell = n3
			_cache_rest("shell", n3)
		elif nm.begins_with("FinL") and _fin_l == null:
			_fin_l = n3
			_cache_rest("fin_l", n3)
		elif nm.begins_with("FinR") and _fin_r == null:
			_fin_r = n3
			_cache_rest("fin_r", n3)
		elif nm.begins_with("LegFL") and _leg_fl == null:
			_leg_fl = n3
			_cache_rest("fl", n3)
		elif nm.begins_with("LegFR") and _leg_fr == null:
			_leg_fr = n3
			_cache_rest("fr", n3)
		elif nm.begins_with("LegBL") and _leg_bl == null:
			_leg_bl = n3
			_cache_rest("bl", n3)
		elif nm.begins_with("LegBR") and _leg_br == null:
			_leg_br = n3
			_cache_rest("br", n3)
	for child: Node in node.get_children():
		_bind_joints(child)


func _cache_rest(key: String, n3: Node3D) -> void:
	_rest_pos[key] = n3.position
	_rest_rot[key] = n3.rotation
	_rest_scale[key] = n3.scale


func get_joint_names() -> Array[String]:
	var out: Array[String] = []
	if _body != null: out.append("Body")
	if _head != null: out.append("Head")
	if _tail != null: out.append("Tail")
	if _shell != null: out.append("Shell")
	if _fin_l != null: out.append("FinL")
	if _fin_r != null: out.append("FinR")
	if _leg_fl != null: out.append("LegFL")
	if _leg_fr != null: out.append("LegFR")
	if _leg_bl != null: out.append("LegBL")
	if _leg_br != null: out.append("LegBR")
	return out


func force_state_for_test(st: State) -> void:
	current_state = st
	_state_timer = 3.0


func trigger_happy_hop() -> void:
	_hop_timer = 0.45


func trigger_fish_leap() -> void:
	if pet_kind != "fish":
		return
	_leap_timer = _leap_dur
	_hop_timer = 0.0


func trigger_pet_love() -> void:
	if pet_kind == "fish":
		trigger_fish_leap()
		if world_ref != null and world_ref.has_method("spawn_water_ripples"):
			world_ref.spawn_water_ripples(Vector3(position.x, 0.088, position.z), true)
		return
	if current_state == State.IN_HOUSE:
		_in_house_nod_timer = 0.55
		_state_timer = maxf(_state_timer, 3.5)
		if world_ref != null and world_ref.has_method("spawn_floating_hearts"):
			world_ref.spawn_floating_hearts(position + Vector3(0.0, 0.54, 0.0), 2)
		return
	_hop_timer = 0.54
	if pet_kind == "snail":
		if world_ref != null and world_ref.has_method("spawn_floating_hearts"):
			world_ref.spawn_floating_hearts(position + Vector3(0.0, 0.28, 0.0), 1)
		return
	# Cats, dogs, and rabbits: happily hop or sit down for pets + float hearts!
	if not stay_put and (current_state == State.WALK or current_state == State.LAY_DOWN) and randf() < 0.58:
		current_state = State.SIT
		_state_timer = randf_range(3.6, 5.2)
		_waypoints.clear()
	elif not stay_put and current_state == State.SIT:
		_state_timer = maxf(_state_timer, 3.0)
	if world_ref != null and world_ref.has_method("spawn_floating_hearts"):
		var hy: float = 0.36 if pet_kind == "rabbit" else 0.52
		world_ref.spawn_floating_hearts(position + Vector3(0.0, hy, 0.0), 2)


func is_in_house() -> bool:
	return current_state == State.IN_HOUSE


func _set_house_hidden_parts(hidden: bool) -> void:
	if _leg_fl != null: _leg_fl.visible = not hidden
	if _leg_fr != null: _leg_fr.visible = not hidden
	if _leg_bl != null: _leg_bl.visible = not hidden
	if _leg_br != null: _leg_br.visible = not hidden
	if _tail != null: _tail.visible = not hidden


func _get_house_y_offset() -> float:
	if pet_id == "pet_dog_corgi":
		return -0.07
	if pet_id == "pet_dog_shiba":
		return -0.14
	return -0.11


func exit_dog_house_immediate() -> void:
	if _house_tween != null and _house_tween.is_valid():
		_house_tween.kill()
		_house_tween = null
	_set_house_hidden_parts(false)
	if _model_root != null:
		_model_root.scale = Vector3.ONE
		_model_root.position = Vector3.ZERO
	_in_house_nod_timer = 0.0
	if current_state == State.IN_HOUSE or current_state == State.GO_TO_HOUSE:
		current_state = State.IDLE
		_state_timer = 1.5
		_house_cooldown = randf_range(45.0, 75.0)
		_waypoints.clear()


func _enter_dog_house() -> void:
	if _house_door_info.is_empty() or not bool(_house_door_info.get("ok", false)):
		current_state = State.IDLE
		_state_timer = 2.0
		return
	if _house_tween != null and _house_tween.is_valid():
		_house_tween.kill()
	current_state = State.IN_HOUSE
	_state_timer = randf_range(6.5, 11.5)
	_house_cooldown = randf_range(45.0, 75.0)
	_waypoints.clear()
	_set_house_hidden_parts(true)
	var target_pos: Vector3 = _house_door_info["peek_pos"] as Vector3
	var target_yaw: float = float(_house_door_info["yaw"])
	var yaw_diff: float = wrapf(target_yaw - rotation.y, -PI, PI)
	var y_off: float = _get_house_y_offset()
	_house_tween = create_tween().set_parallel(true)
	_house_tween.tween_property(self, "position", target_pos, 0.32).set_ease(Tween.EASE_OUT)
	_house_tween.tween_property(self, "rotation:y", rotation.y + yaw_diff, 0.28).set_ease(Tween.EASE_OUT)
	if _model_root != null:
		_house_tween.tween_property(_model_root, "scale", Vector3(0.78, 0.78, 0.78), 0.30).set_ease(Tween.EASE_OUT)
		_house_tween.tween_property(_model_root, "position:y", y_off, 0.30).set_ease(Tween.EASE_OUT)


func _leave_dog_house() -> void:
	if _house_tween != null and _house_tween.is_valid():
		_house_tween.kill()
	var info: Dictionary = {}
	if world_ref != null and world_ref.has_method("get_dog_house_door_info"):
		info = world_ref.get_dog_house_door_info(host_uid)
	if not bool(info.get("ok", false)):
		exit_dog_house_immediate()
		return
	_house_door_info = info
	_set_house_hidden_parts(false)
	var exit_pos: Vector3 = info["entry_pos"] as Vector3
	current_state = State.IDLE
	_state_timer = 1.0
	_house_cooldown = randf_range(45.0, 75.0)
	_in_house_nod_timer = 0.0
	_house_tween = create_tween().set_parallel(true)
	_house_tween.tween_property(self, "position", exit_pos, 0.36).set_ease(Tween.EASE_OUT)
	if _model_root != null:
		_house_tween.tween_property(_model_root, "scale", Vector3.ONE, 0.30).set_ease(Tween.EASE_OUT)
		_house_tween.tween_property(_model_root, "position:y", 0.0, 0.30).set_ease(Tween.EASE_OUT)
	_house_tween.chain().tween_callback(func() -> void:
		if not stay_put and current_state == State.IDLE:
			_pick_next_state(false)
	)


func play_celebration_twirl() -> void:
	exit_dog_house_immediate()
	_celebrate_timer = 0.95
	_celebrate_base_yaw = deg_to_rad(45.0)
	rotation.y = _celebrate_base_yaw
	current_state = State.IDLE
	_state_timer = 2.6
	_waypoints.clear()
	if _model_root != null:
		_model_root.scale = Vector3(0.18, 0.18, 0.18)
		var tw: Tween = create_tween()
		tw.tween_property(_model_root, "scale", Vector3(1.18, 1.18, 1.18), 0.20).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_property(_model_root, "scale", Vector3.ONE, 0.18).set_ease(Tween.EASE_IN_OUT)


func set_stay_put(enabled: bool, facing_yaw: float = 0.0) -> void:
	stay_put = enabled
	if enabled:
		_waypoints.clear()
		current_state = State.IDLE
		_state_timer = 999.0
		rotation.y = facing_yaw


func force_repath() -> void:
	if stay_put:
		return
	if current_state == State.IN_HOUSE or current_state == State.GO_TO_HOUSE:
		return
	_waypoints.clear()
	if current_state == State.WALK:
		_pick_next_state(false)


func _process(delta: float) -> void:
	_anim_time += delta
	_head_look_timer -= delta
	if _hop_timer > 0.0:
		_hop_timer = max(0.0, _hop_timer - delta)
	if _house_cooldown > 0.0 and current_state != State.IN_HOUSE and current_state != State.GO_TO_HOUSE:
		_house_cooldown = maxf(0.0, _house_cooldown - delta)

	if _celebrate_timer > 0.0:
		_celebrate_timer = max(0.0, _celebrate_timer - delta)
		var p: float = 1.0 - (_celebrate_timer / 0.95)
		if _model_root != null:
			var jump_h: float = 0.65 if pet_kind == "fish" else (0.48 if (pet_kind == "snail" or pet_kind == "rabbit") else 0.85)
			_model_root.position.y = sin(p * PI) * jump_h
		rotation.y = _celebrate_base_yaw + p * TAU
		_apply_celebration_pose(delta)
		if _celebrate_timer <= 0.0:
			if _model_root != null:
				_model_root.position.y = 0.0
			rotation.y = _celebrate_base_yaw
		return

	if stay_put:
		_head_look_timer -= delta
		if _head_look_timer <= 0.0:
			_head_look_timer = randf_range(1.6, 3.8)
			_head_look_yaw = randf_range(-0.28, 0.28)
		current_state = State.IDLE
		_apply_procedural_animation(delta)
		return

	if pet_kind == "fish":
		var leap_mult: float = 1.65 if _leap_timer > 0.0 else 1.0
		_swim_angle += _swim_dir * _swim_speed * leap_mult * delta
		var r: float = clampf(_orbit_r + sin(_anim_time * 0.8 + _phase) * 0.045, 0.24, 0.46)
		var next_pos: Vector3 = Vector3(_pond_center.x + cos(_swim_angle) * r, _swim_y, _pond_center.z + sin(_swim_angle) * r)
		var move_v: Vector3 = next_pos - position
		move_v.y = 0.0
		position = next_pos
		if move_v.length_squared() > 0.000001:
			var dir: Vector3 = move_v.normalized()
			rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(delta * 9.0, 0.0, 1.0))
		_apply_procedural_animation(delta)
		return

	if _in_house_nod_timer > 0.0:
		_in_house_nod_timer = maxf(0.0, _in_house_nod_timer - delta)

	if current_state == State.IN_HOUSE:
		_state_timer -= delta
		if _head_look_timer <= 0.0:
			_head_look_timer = randf_range(1.3, 2.8)
			_head_look_yaw = randf_range(-0.42, 0.42)
		if _state_timer <= 0.0:
			_leave_dog_house()
			return
		_apply_procedural_animation(delta)
		return

	if current_state == State.GO_TO_HOUSE:
		if _waypoints.is_empty() or _state_timer <= 0.0:
			_enter_dog_house()
		else:
			var next_hwp: Vector3 = _waypoints[0]
			var to_hwp: Vector3 = next_hwp - position
			to_hwp.y = 0.0
			var hdist: float = to_hwp.length()
			if hdist < 0.09:
				_waypoints.remove_at(0)
				if _waypoints.is_empty():
					_enter_dog_house()
					return
			else:
				var hdir: Vector3 = to_hwp / hdist
				position += hdir * minf(hdist, _walk_speed * delta)
				rotation.y = lerp_angle(rotation.y, atan2(hdir.x, hdir.z), clampf(delta * 9.0, 0.0, 1.0))
		_apply_procedural_animation(delta)
		return

	_state_timer -= delta
	if _head_look_timer <= 0.0:
		_head_look_timer = randf_range(1.6, 3.8)
		_head_look_yaw = randf_range(-0.36, 0.36) if current_state != State.LAY_DOWN else randf_range(-0.14, 0.14)

	if current_state == State.WALK:
		if _waypoints.is_empty() or _state_timer <= 0.0:
			_pick_next_state(false)
		else:
			var next_wp: Vector3 = _waypoints[0]
			var to_wp: Vector3 = next_wp - position
			to_wp.y = 0.0
			var dist: float = to_wp.length()
			if dist < 0.07:
				_waypoints.remove_at(0)
				if _waypoints.is_empty():
					_pick_next_state(false)
			else:
				var dir: Vector3 = to_wp / dist
				var step_pos: Vector3 = position + dir * minf(dist, _walk_speed * delta)
				# Hard-object safety check for free-roaming pets (rabbits & snails stay strictly inside their enclosures!)
				if pet_kind != "rabbit" and pet_kind != "snail" and world_ref != null and world_ref.has_method("is_cell_walkable"):
					var next_cell: Vector2i = world_ref.world_to_grid_raw(step_pos)
					var cur_cell: Vector2i = world_ref.world_to_grid_raw(position)
					if next_cell != cur_cell and not world_ref.is_cell_walkable(next_cell.x, next_cell.y):
						force_repath()
						_apply_procedural_animation(delta)
						return
				position = step_pos
				var target_yaw: float = atan2(dir.x, dir.z)
				rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * (4.5 if pet_kind == "snail" else 8.5), 0.0, 1.0))
	else:
		if _state_timer <= 0.0:
			_pick_next_state(false)

	_apply_procedural_animation(delta)


func _pick_next_state(initial: bool) -> void:
	_waypoints.clear()
	var roll: float = randf()
	if initial:
		current_state = State.WALK
	elif pet_kind == "snail":
		current_state = State.IDLE if roll < 0.42 else State.WALK
	elif current_state == State.WALK:
		if roll < 0.34:
			current_state = State.IDLE
		elif roll < 0.68:
			current_state = State.SIT
		else:
			current_state = State.LAY_DOWN
	else:
		# Dogs occasionally head back into their doghouse to peek out!
		if pet_kind == "dog" and host_uid >= 0 and not stay_put and _house_cooldown <= 0.0 and roll < 0.20 and world_ref != null and world_ref.has_method("get_dog_house_door_info"):
			var dinfo: Dictionary = world_ref.get_dog_house_door_info(host_uid)
			if bool(dinfo.get("ok", false)):
				_house_door_info = dinfo
				var entry_p: Vector3 = dinfo["entry_pos"] as Vector3
				var hpath: Array[Vector3] = world_ref.find_walk_path(position, entry_p)
				if not hpath.is_empty() or position.distance_to(entry_p) < 0.85:
					hpath.append(dinfo["door_step"] as Vector3)
					_waypoints = hpath
					current_state = State.GO_TO_HOUSE
					_state_timer = 12.0
					return
		if roll < 0.64:
			current_state = State.WALK
		elif roll < 0.80:
			current_state = State.SIT
		elif roll < 0.92:
			current_state = State.LAY_DOWN
		else:
			current_state = State.IDLE

	if current_state == State.WALK:
		if pet_kind == "rabbit":
			_state_timer = randf_range(3.5, 6.5)
			if world_ref != null and world_ref.has_method("get_rabbit_run_random_pos"):
				var r_target: Vector3 = world_ref.get_rabbit_run_random_pos()
				_waypoints = world_ref.get_rabbit_hop_path(position, r_target)
			else:
				current_state = State.IDLE
				_state_timer = 2.0
		elif pet_kind == "snail":
			_state_timer = randf_range(4.5, 8.5)
			if world_ref != null and world_ref.has_method("get_snail_bed_random_pos"):
				var s_target: Vector3 = world_ref.get_snail_bed_random_pos(host_uid)
				if s_target == Vector3.ZERO:
					current_state = State.IDLE
					_state_timer = 2.0
				else:
					_waypoints = [s_target]
			else:
				current_state = State.IDLE
				_state_timer = 2.0
		elif pet_kind == "fish":
			current_state = State.WALK
			_state_timer = 99.0
		else:
			_state_timer = randf_range(5.0, 9.0)
			if world_ref != null and world_ref.has_method("find_walk_path"):
				var home: Vector3 = world_ref.get_home_world_pos(pet_kind, host_uid)
				var target: Vector3 = world_ref.get_random_walkable_pos_near_home(home, 5.0, position)
				var path: Array[Vector3] = world_ref.find_walk_path(position, target)
				if path.is_empty():
					current_state = State.IDLE
					_state_timer = randf_range(1.5, 2.8)
				else:
					_waypoints = path
			else:
				current_state = State.IDLE
				_state_timer = 2.0
	elif current_state == State.IDLE:
		_state_timer = randf_range(2.2, 4.5)
	elif current_state == State.SIT:
		_state_timer = randf_range(3.5, 6.5)
	elif current_state == State.LAY_DOWN:
		_state_timer = randf_range(4.5, 8.5)


func _apply_celebration_pose(delta: float) -> void:
	var blend: float = clampf(delta * 14.0, 0.0, 1.0)
	var t: float = _anim_time + _phase
	if _body != null:
		_body.position = _body.position.lerp(_rest_pos.get("body", Vector3.ZERO) as Vector3, blend)
		var br: Vector3 = _rest_rot.get("body", Vector3.ZERO) as Vector3
		br.x -= 0.18
		_body.rotation = _body.rotation.lerp(br, blend)
	if _tail != null:
		var tail_r: Vector3 = _rest_rot.get("tail", Vector3.ZERO) as Vector3
		tail_r.y += sin(t * 22.0) * 0.65
		_tail.rotation = _tail.rotation.lerp(tail_r, blend)
	if _leg_fl != null:
		var fl: Vector3 = _rest_rot.get("fl", Vector3.ZERO) as Vector3
		fl.x -= 0.68
		_leg_fl.rotation = _leg_fl.rotation.lerp(fl, blend)
	if _leg_fr != null:
		var fr: Vector3 = _rest_rot.get("fr", Vector3.ZERO) as Vector3
		fr.x -= 0.68
		_leg_fr.rotation = _leg_fr.rotation.lerp(fr, blend)
	if _leg_bl != null:
		var bl: Vector3 = _rest_rot.get("bl", Vector3.ZERO) as Vector3
		bl.x += 0.42
		_leg_bl.rotation = _leg_bl.rotation.lerp(bl, blend)
	if _leg_br != null:
		var brl: Vector3 = _rest_rot.get("br", Vector3.ZERO) as Vector3
		brl.x += 0.42
		_leg_br.rotation = _leg_br.rotation.lerp(brl, blend)


func _apply_procedural_animation(delta: float) -> void:
	var blend: float = clampf(delta * 7.5, 0.0, 1.0)
	var t: float = _anim_time + _phase
	var hop_y: float = 0.0
	if _hop_timer > 0.0:
		var hp: float = 1.0 - (_hop_timer / 0.45)
		hop_y = sin(hp * PI) * (0.30 if pet_kind == "fish" else (0.16 if pet_kind == "snail" or pet_kind == "rabbit" else 0.24))

	var b_pos: Vector3 = _rest_pos.get("body", Vector3.ZERO) as Vector3
	var b_rot: Vector3 = _rest_rot.get("body", Vector3.ZERO) as Vector3
	var b_scale: Vector3 = _rest_scale.get("body", Vector3.ONE) as Vector3
	var h_rot: Vector3 = _rest_rot.get("head", Vector3.ZERO) as Vector3
	var t_rot: Vector3 = _rest_rot.get("tail", Vector3.ZERO) as Vector3
	var sh_rot: Vector3 = _rest_rot.get("shell", Vector3.ZERO) as Vector3
	var fl_rot: Vector3 = _rest_rot.get("fl", Vector3.ZERO) as Vector3
	var fr_rot: Vector3 = _rest_rot.get("fr", Vector3.ZERO) as Vector3
	var bl_rot: Vector3 = _rest_rot.get("bl", Vector3.ZERO) as Vector3
	var br_rot: Vector3 = _rest_rot.get("br", Vector3.ZERO) as Vector3

	if pet_kind == "fish":
		var leap_y: float = 0.0
		var leap_pitch: float = 0.0
		var swish_boost: float = 1.0
		if _leap_timer > 0.0:
			_leap_timer = maxf(0.0, _leap_timer - delta)
			var lp: float = 1.0 - (_leap_timer / _leap_dur)
			var peak_h: float = 0.58 if pet_level == 1 else (0.64 if pet_level == 2 else 0.72)
			leap_y = sin(lp * PI) * peak_h
			leap_pitch = -cos(lp * PI) * 0.68
			swish_boost = 1.9
			if _leap_timer <= 0.0 and world_ref != null and world_ref.has_method("spawn_water_ripples"):
				world_ref.spawn_water_ripples(Vector3(position.x, 0.088, position.z), false)
		if _model_root != null:
			_model_root.position.y = hop_y + leap_y
			_model_root.rotation.x = leap_pitch
		var swish_spd: float = (9.5 if pet_level == 1 else (7.8 if pet_level == 2 else 6.6)) * swish_boost
		var swish: float = sin(t * swish_spd)
		b_pos.y += sin(t * 2.4) * 0.010
		b_rot.y += -swish * 0.10
		t_rot.y += swish * 0.52
		var fl_r: Vector3 = _rest_rot.get("fin_l", Vector3.ZERO) as Vector3
		var fr_r: Vector3 = _rest_rot.get("fin_r", Vector3.ZERO) as Vector3
		fl_r.y += sin(t * swish_spd * 0.65) * 0.24
		fr_r.y -= sin(t * swish_spd * 0.65) * 0.24
		if _body != null:
			_body.position = _body.position.lerp(b_pos, blend)
			_body.rotation = _body.rotation.lerp(b_rot, blend)
		if _tail != null:
			_tail.rotation = _tail.rotation.lerp(t_rot, blend)
		if _fin_l != null:
			_fin_l.rotation = _fin_l.rotation.lerp(fl_r, blend)
		if _fin_r != null:
			_fin_r.rotation = _fin_r.rotation.lerp(fr_r, blend)
		return

	if pet_kind == "snail":
		if _model_root != null:
			_model_root.position.y = hop_y
		var glide: float = sin(t * 3.8)
		if current_state == State.WALK:
			b_scale.z *= 1.0 + glide * 0.12
			b_scale.x *= 1.0 - glide * 0.05
			sh_rot.z += sin(t * 1.9) * 0.08
			h_rot.x += sin(t * 2.8) * 0.10
			h_rot.y += sin(t * 1.6) * 0.18
		else:
			b_scale.y *= 1.0 + sin(t * 2.0) * 0.04
			sh_rot.z += sin(t * 1.1) * 0.04
			h_rot.y += _head_look_yaw * 0.7
		if _body != null:
			_body.scale = _body.scale.lerp(b_scale, blend)
			_body.position = _body.position.lerp(b_pos, blend)
			_body.rotation = _body.rotation.lerp(b_rot, blend)
		if _shell != null:
			_shell.rotation = _shell.rotation.lerp(sh_rot, blend)
		if _head != null:
			_head.rotation = _head.rotation.lerp(h_rot, blend)
		return

	if current_state == State.IN_HOUSE:
		var nod_pitch: float = 0.0
		if _in_house_nod_timer > 0.0:
			var np: float = 1.0 - (_in_house_nod_timer / 0.55)
			nod_pitch = sin(np * TAU) * 0.22
		b_pos.y += sin(t * 2.2) * 0.012
		h_rot.y += _head_look_yaw
		h_rot.x += nod_pitch + sin(t * 1.4) * 0.05
		h_rot.z += sin(t * 1.1) * 0.09
		if _body != null:
			_body.position = _body.position.lerp(b_pos, blend)
			_body.rotation = _body.rotation.lerp(b_rot, blend)
		if _head != null:
			_head.rotation = _head.rotation.lerp(h_rot, blend)
		return

	if pet_kind == "rabbit":
		var bunny_bounce: float = 0.0
		match current_state:
			State.WALK:
				var hwave: float = sin(t * 9.0)
				bunny_bounce = absf(hwave) * 0.11
				b_rot.x += hwave * 0.18
				fl_rot.x -= hwave * 0.52
				fr_rot.x -= hwave * 0.52
				bl_rot.x += hwave * 0.62
				br_rot.x += hwave * 0.62
				h_rot.x -= hwave * 0.12
				t_rot.x += sin(t * 9.0) * 0.28
			State.IDLE:
				b_pos.y += sin(t * 2.8) * 0.008
				h_rot.y += _head_look_yaw
				t_rot.x += sin(t * 6.0) * 0.14
			State.SIT:
				b_pos.y -= 0.038
				b_rot.x -= 0.42
				h_rot.x += 0.34
				h_rot.y += _head_look_yaw
				bl_rot.x -= 0.95
				br_rot.x -= 0.95
			State.LAY_DOWN:
				b_pos.y -= 0.072
				h_rot.x += 0.10
				fl_rot.x -= 1.25
				fr_rot.x -= 1.25
				bl_rot.x += 1.15
				br_rot.x += 1.15
		if _model_root != null:
			_model_root.position.y = hop_y + bunny_bounce
	else:
		if _model_root != null:
			_model_root.position.y = hop_y
		var excited: float = 2.4 if _hop_timer > 0.0 else 1.0
		var breath: float = sin(t * 2.4) * 0.012
		match current_state:
			State.WALK, State.GO_TO_HOUSE:
				var stride: float = sin(t * 9.5) * 0.50
				b_pos.y += absf(sin(t * 9.5)) * 0.028
				b_rot.z += sin(t * 9.5) * 0.04
				fl_rot.x += stride
				br_rot.x += stride
				fr_rot.x -= stride
				bl_rot.x -= stride
				t_rot.y += sin(t * 10.0 * excited) * 0.45
				h_rot.x += sin(t * 9.5) * 0.05
			State.IDLE:
				b_pos.y += breath
				h_rot.y += _head_look_yaw
				h_rot.z += sin(t * 1.4) * 0.06
				t_rot.y += sin(t * (4.2 if pet_kind == "cat" else 8.0) * excited) * 0.42
			State.SIT:
				b_pos.y -= 0.095
				b_rot.x -= 0.44
				h_rot.x += 0.36
				h_rot.y += _head_look_yaw
				bl_rot.x -= 1.15
				br_rot.x -= 1.15
				t_rot.y += sin(t * (3.5 if pet_kind == "cat" else 7.2) * excited) * 0.38
			State.LAY_DOWN:
				b_pos.y -= 0.165 + breath * 0.4
				h_rot.x += 0.12 + sin(t * 1.6) * 0.03
				h_rot.y += _head_look_yaw
				fl_rot.x -= 1.32
				fr_rot.x -= 1.32
				bl_rot.x += 1.22
				br_rot.x += 1.22
				t_rot.y += sin(t * 2.1 * excited) * 0.22

	if _body != null:
		_body.position = _body.position.lerp(b_pos, blend)
		_body.rotation = _body.rotation.lerp(b_rot, blend)
	if _head != null:
		_head.rotation = _head.rotation.lerp(h_rot, blend)
	if _tail != null:
		_tail.rotation = _tail.rotation.lerp(t_rot, blend)
	if _leg_fl != null:
		_leg_fl.rotation = _leg_fl.rotation.lerp(fl_rot, blend)
	if _leg_fr != null:
		_leg_fr.rotation = _leg_fr.rotation.lerp(fr_rot, blend)
	if _leg_bl != null:
		_leg_bl.rotation = _leg_bl.rotation.lerp(bl_rot, blend)
	if _leg_br != null:
		_leg_br.rotation = _leg_br.rotation.lerp(br_rot, blend)
