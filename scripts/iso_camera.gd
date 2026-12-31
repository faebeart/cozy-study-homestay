extends Node3D

signal ground_tapped(screen_pos: Vector2)

const DEFAULT_YAW_DEG: float = 45.0
const DEFAULT_PITCH_DEG: float = -40.0
const MIN_ZOOM: float = 2.8
const MAX_ZOOM: float = 21.0
const DEFAULT_ZOOM: float = 13.0
const PAN_LIMIT: float = 7.5
const DRAG_THRESHOLD_PX: float = 12.0

var start_screen_orbit: bool = true
var input_enabled: bool = false

var _pan_min_x: float = -PAN_LIMIT
var _pan_max_x: float = PAN_LIMIT
var _pan_min_z: float = -PAN_LIMIT
var _pan_max_z: float = PAN_LIMIT
var _max_zoom: float = MAX_ZOOM

var _target_pos: Vector3 = Vector3(0.0, 0.0, 0.0)
var _target_zoom: float = DEFAULT_ZOOM
var _current_zoom: float = DEFAULT_ZOOM
var _target_yaw: float = deg_to_rad(DEFAULT_YAW_DEG)
var _current_yaw: float = deg_to_rad(DEFAULT_YAW_DEG)
var _pitch_rad: float = deg_to_rad(DEFAULT_PITCH_DEG)
var _orbit_time: float = 0.0

var _camera: Camera3D = null
var _mouse_down: bool = false
var _mouse_dragging: bool = false
var _mouse_press_pos: Vector2 = Vector2.ZERO
var _mouse_last_pos: Vector2 = Vector2.ZERO

var _touches: Dictionary = {}
var _touch_press_pos: Vector2 = Vector2.ZERO
var _touch_dragging: bool = false
var _was_pinching: bool = false
var _last_pinch_dist: float = 0.0


func _ready() -> void:
	_camera = Camera3D.new()
	_camera.name = "MainCamera"
	_camera.fov = 38.0
	_camera.near = 0.8
	_camera.far = 110.0
	_camera.current = true
	add_child(_camera)
	_apply_transform(true)


func _process(delta: float) -> void:
	if start_screen_orbit:
		_orbit_time += delta
		_target_pos = Vector3(0.0, 0.0, 0.0)
		_target_yaw = deg_to_rad(DEFAULT_YAW_DEG) + sin(_orbit_time * 0.28) * 0.42
		_target_zoom = 11.2
	else:
		_target_yaw = deg_to_rad(DEFAULT_YAW_DEG)

	var smooth: float = clampf(delta * 11.0, 0.0, 1.0)
	position = position.lerp(_target_pos, smooth)
	_current_zoom = lerpf(_current_zoom, _target_zoom, smooth)
	_current_yaw = lerp_angle(_current_yaw, _target_yaw, clampf(delta * 4.5, 0.0, 1.0))
	_apply_transform(false)


func _apply_transform(_snap: bool) -> void:
	rotation = Vector3(0.0, _current_yaw, 0.0)
	if _camera != null:
		var dist: float = _current_zoom
		var cos_p: float = cos(_pitch_rad)
		var sin_p: float = -sin(_pitch_rad)
		_camera.position = Vector3(0.0, sin_p * dist, cos_p * dist)
		var look_y: float = lerpf(0.22, 0.55, clampf((_current_zoom - MIN_ZOOM) / 5.0, 0.0, 1.0))
		_camera.look_at(global_position + Vector3(0.0, look_y, 0.0), Vector3.UP)


func set_start_screen_mode(active: bool) -> void:
	start_screen_orbit = active
	input_enabled = not active
	if not active:
		_target_yaw = deg_to_rad(DEFAULT_YAW_DEG)
		_target_zoom = DEFAULT_ZOOM


func set_pan_bounds(min_x: float, max_x: float, min_z: float, max_z: float, extra_zoom: float = MAX_ZOOM) -> void:
	_pan_min_x = min_x
	_pan_max_x = max_x
	_pan_min_z = min_z
	_pan_max_z = max_z
	_max_zoom = maxf(MAX_ZOOM, extra_zoom)
	_target_pos.x = clampf(_target_pos.x, _pan_min_x, _pan_max_x)
	_target_pos.z = clampf(_target_pos.z, _pan_min_z, _pan_max_z)
	_target_zoom = clampf(_target_zoom, MIN_ZOOM, _max_zoom)


func focus_world_point(world_pos: Vector3, zoom: float = -1.0) -> void:
	_target_pos.x = clampf(world_pos.x, _pan_min_x, _pan_max_x)
	_target_pos.z = clampf(world_pos.z, _pan_min_z, _pan_max_z)
	if zoom > 0.0:
		_target_zoom = clampf(zoom, MIN_ZOOM, _max_zoom)


func screen_to_ground(screen_pos: Vector2) -> Variant:
	if _camera == null:
		return null
	var origin: Vector3 = _camera.project_ray_origin(screen_pos)
	var dir: Vector3 = _camera.project_ray_normal(screen_pos)
	var ground_plane: Plane = Plane(Vector3.UP, 0.0)
	return ground_plane.intersects_ray(origin, dir)


func _is_pointer_over_ui() -> bool:
	var hovered: Control = get_viewport().gui_get_hovered_control()
	return hovered != null


func _pan_by_screen_delta(delta_px: Vector2) -> void:
	if _camera == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var vp_min: float = maxf(320.0, minf(vp.x, vp.y))
	var clamped_delta: Vector2 = delta_px.limit_length(vp_min * 0.25)
	var scale_factor: float = _current_zoom * (0.72 / vp_min)
	var right: Vector3 = _camera.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	var forward: Vector3 = -_camera.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var move: Vector3 = (-right * clamped_delta.x + forward * clamped_delta.y) * scale_factor
	_target_pos.x = clampf(_target_pos.x + move.x, _pan_min_x, _pan_max_x)
	_target_pos.z = clampf(_target_pos.z + move.z, _pan_min_z, _pan_max_z)


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or start_screen_orbit:
		return

	if event is InputEventMouseButton:
		# Ignore emulated mouse-from-touch events so mobile never double-pans or double-taps!
		if event.device == InputEvent.DEVICE_ID_EMULATION or _touches.size() > 0:
			return
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			var step_in: float = clampf(_target_zoom * 0.13, 0.35, 1.35)
			_target_zoom = clampf(_target_zoom - step_in, MIN_ZOOM, MAX_ZOOM)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			var step_out: float = clampf(_target_zoom * 0.13, 0.35, 1.35)
			_target_zoom = clampf(_target_zoom + step_out, MIN_ZOOM, MAX_ZOOM)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _is_pointer_over_ui():
					return
				_mouse_down = true
				_mouse_dragging = false
				_mouse_press_pos = mb.position
				_mouse_last_pos = mb.position
			else:
				if _mouse_down and not _mouse_dragging:
					ground_tapped.emit(mb.position)
				_mouse_down = false
				_mouse_dragging = false

	elif event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION or _touches.size() > 0:
			return
		if _mouse_down:
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			if not _mouse_dragging and mm.position.distance_to(_mouse_press_pos) > DRAG_THRESHOLD_PX:
				_mouse_dragging = true
			if _mouse_dragging:
				_pan_by_screen_delta(mm.position - _mouse_last_pos)
			_mouse_last_pos = mm.position

	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			if _is_pointer_over_ui() and _touches.is_empty():
				return
			_touches[st.index] = st.position
			if _touches.size() == 1:
				_touch_press_pos = st.position
				_touch_dragging = false
				_was_pinching = false
			elif _touches.size() >= 2:
				var pts: Array = _touches.values()
				_last_pinch_dist = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
				_touch_dragging = true
				_was_pinching = true
		else:
			if _touches.size() == 1 and _touches.has(st.index) and not _touch_dragging and not _was_pinching:
				ground_tapped.emit(st.position)
			_touches.erase(st.index)
			if _touches.size() < 2:
				_last_pinch_dist = 0.0
			if _touches.is_empty():
				_was_pinching = false
				_touch_dragging = false

	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event as InputEventScreenDrag
		if not _touches.has(sd.index):
			return
		var prev_pos: Vector2 = _touches[sd.index] as Vector2
		_touches[sd.index] = sd.position
		if _touches.size() == 1:
			# Prevent camera jump when lifting 1 of 2 fingers after pinching!
			if _was_pinching:
				return
			if not _touch_dragging and sd.position.distance_to(_touch_press_pos) > DRAG_THRESHOLD_PX:
				_touch_dragging = true
			if _touch_dragging:
				_pan_by_screen_delta(sd.position - prev_pos)
		elif _touches.size() >= 2:
			_was_pinching = true
			var pts: Array = _touches.values()
			var dist: float = (pts[0] as Vector2).distance_to(pts[1] as Vector2)
			if _last_pinch_dist > 12.0 and dist > 12.0:
				var ratio: float = clampf(_last_pinch_dist / dist, 0.86, 1.16)
				_target_zoom = clampf(_target_zoom * ratio, MIN_ZOOM, MAX_ZOOM)
			_last_pinch_dist = dist

	elif event is InputEventMagnifyGesture:
		if _touches.size() >= 2:
			return
		var mg: InputEventMagnifyGesture = event as InputEventMagnifyGesture
		if mg.factor > 0.0:
			var m_ratio: float = clampf(1.0 / mg.factor, 0.86, 1.16)
			_target_zoom = clampf(_target_zoom * m_ratio, MIN_ZOOM, MAX_ZOOM)
