extends Control

signal start_requested(duration_sec: int, reward_coins: int)
signal closed()

const FocusTimerScript = preload("res://scripts/focus_timer.gd")

const MIN_MINUTES: int = 1
const MAX_MINUTES: int = 180
const ROW_HEIGHT: float = 44.0
const WHEEL_HEIGHT: float = 216.0

var _selected_minutes: int = 20
var _scroll_value: float = 20.0
var _scroll_vel: float = 0.0
var _dragging: bool = false
var _drag_idx: int = -1
var _drag_last_y: float = 0.0
var _mouse_dragging: bool = false
var _mouse_last_y: float = 0.0

var _wheel_area: Control = null
var _row_labels: Array[Label] = []
var _reward_panel: PanelContainer = null
var _reward_lbl: Label = null
var _reward_icon: TextureRect = null
var _start_btn: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	_update_wheel_visuals()
	_update_reward_preview()


func _build_ui() -> void:
	var backdrop: ColorRect = ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.14, 0.10, 0.06, 0.52)
	backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and ev.device != InputEvent.DEVICE_ID_EMULATION:
			close_picker()
		elif ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			close_picker()
	)
	add_child(backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(340, 0)
	CozyUITheme.style_card(card, CozyUITheme.COL_CREAM, CozyUITheme.COL_WOOD_BORDER, 26, 20)
	center.add_child(card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	# Header
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	vbox.add_child(header)

	header.add_child(CozyUITheme.make_icon_rect("timer", 24))
	var title: Label = CozyUITheme.make_label("Study Timer", 20, CozyUITheme.COL_WOOD_DARK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close_btn: Button = Button.new()
	close_btn.text = ""
	close_btn.custom_minimum_size = Vector2(36, 36)
	CozyUITheme.style_button(close_btn, CozyUITheme.COL_CREAM_DARK, Color("#E7D6B8"), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 18, 15, 6, 4)
	CozyUITheme.set_button_icon(close_btn, "close", 16)
	close_btn.pressed.connect(close_picker)
	header.add_child(close_btn)

	# Hint
	vbox.add_child(CozyUITheme.make_label("Scroll to pick your study time", 13, CozyUITheme.COL_WOOD_MUTED, HORIZONTAL_ALIGNMENT_CENTER))

	# Wheel picker container
	var wheel_frame: PanelContainer = PanelContainer.new()
	wheel_frame.add_theme_stylebox_override("panel", CozyUITheme.make_box(Color("#F8EFE0"), Color("#D8C1A0"), 18, 2, 10, 6, false))
	vbox.add_child(wheel_frame)

	_wheel_area = Control.new()
	_wheel_area.custom_minimum_size = Vector2(0, WHEEL_HEIGHT)
	_wheel_area.clip_contents = true
	_wheel_area.mouse_filter = Control.MOUSE_FILTER_STOP
	_wheel_area.gui_input.connect(_on_wheel_gui_input)
	wheel_frame.add_child(_wheel_area)

	# Center highlight band
	var band: Panel = Panel.new()
	band.anchor_left = 0.04
	band.anchor_right = 0.96
	band.anchor_top = 0.5
	band.anchor_bottom = 0.5
	band.offset_top = -23.0
	band.offset_bottom = 23.0
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.add_theme_stylebox_override("panel", CozyUITheme.make_box(Color("#FFF1C2"), CozyUITheme.COL_GOLD_DARK, 14, 2, 0, 0, false))
	_wheel_area.add_child(band)

	# 7 rolling rows (-3..+3) for silky wrap-free scrolling
	_row_labels.clear()
	for _i in range(7):
		var lbl: Label = CozyUITheme.make_label("", 24, CozyUITheme.COL_WOOD_DARK, HORIZONTAL_ALIGNMENT_CENTER)
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_wheel_area.add_child(lbl)
		_row_labels.append(lbl)

	# Fine stepper + quick presets
	var step_row: HBoxContainer = HBoxContainer.new()
	step_row.alignment = BoxContainer.ALIGNMENT_CENTER
	step_row.add_theme_constant_override("separation", 6)
	vbox.add_child(step_row)

	var minus_btn: Button = Button.new()
	minus_btn.text = "-1m"
	minus_btn.custom_minimum_size = Vector2(54, 34)
	CozyUITheme.style_button(minus_btn, CozyUITheme.COL_CREAM_DARK, Color("#EADAC0"), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 11, 13, 8, 4)
	minus_btn.pressed.connect(func() -> void: set_minutes(_selected_minutes - 1))
	step_row.add_child(minus_btn)

	for preset_m in [20, 40, 60, 90]:
		var pbtn: Button = Button.new()
		pbtn.text = "%dm" % preset_m
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.custom_minimum_size = Vector2(0, 34)
		CozyUITheme.style_button(pbtn, Color.WHITE, Color("#FFF1C2"), CozyUITheme.COL_WOOD_DARK, Color("#D8C1A0"), 11, 13, 6, 4)
		pbtn.pressed.connect(func() -> void: set_minutes(preset_m))
		step_row.add_child(pbtn)

	var plus_btn: Button = Button.new()
	plus_btn.text = "+1m"
	plus_btn.custom_minimum_size = Vector2(54, 34)
	CozyUITheme.style_button(plus_btn, CozyUITheme.COL_CREAM_DARK, Color("#EADAC0"), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 11, 13, 8, 4)
	plus_btn.pressed.connect(func() -> void: set_minutes(_selected_minutes + 1))
	step_row.add_child(plus_btn)

	# Live Coin Reward Preview Pill
	_reward_panel = PanelContainer.new()
	_reward_panel.add_theme_stylebox_override("panel", CozyUITheme.make_box(Color("#FFF1C2"), CozyUITheme.COL_GOLD_DARK, 16, 2, 14, 9, false))
	vbox.add_child(_reward_panel)

	var r_row: HBoxContainer = HBoxContainer.new()
	r_row.alignment = BoxContainer.ALIGNMENT_CENTER
	r_row.add_theme_constant_override("separation", 8)
	_reward_panel.add_child(r_row)

	_reward_icon = CozyUITheme.make_icon_rect("coin", 20)
	r_row.add_child(_reward_icon)

	_reward_lbl = CozyUITheme.make_label("+1 Coin · Next at 40m", 14, CozyUITheme.COL_GOLD_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	r_row.add_child(_reward_lbl)

	# Big Start Studying button
	_start_btn = Button.new()
	_start_btn.text = "Start Studying"
	_start_btn.custom_minimum_size = Vector2(0, 52)
	CozyUITheme.style_button(_start_btn, CozyUITheme.COL_TERRACOTTA, CozyUITheme.COL_TERRACOTTA_HOVER, Color.WHITE, Color("#A84B28"), 18, 17, 16, 10)
	CozyUITheme.set_button_icon(_start_btn, "play", 18)
	_start_btn.pressed.connect(func() -> void:
		var mins: int = clampi(_selected_minutes, MIN_MINUTES, MAX_MINUTES)
		var reward: int = FocusTimerScript.calculate_reward_coins(mins)
		visible = false
		start_requested.emit(mins * 60, reward)
	)
	vbox.add_child(_start_btn)

	# Subtle demo link for quick animation testing
	var demo_row: HBoxContainer = HBoxContainer.new()
	demo_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(demo_row)

	var demo_btn: Button = Button.new()
	demo_btn.text = "5s Demo (+1 Coin)"
	CozyUITheme.style_button(demo_btn, Color.TRANSPARENT, Color(0.95, 0.85, 0.55, 0.25), CozyUITheme.COL_WOOD_MUTED, Color.TRANSPARENT, 12, 12, 12, 4)
	CozyUITheme.set_button_icon(demo_btn, "star", 14)
	demo_btn.pressed.connect(func() -> void:
		visible = false
		start_requested.emit(5, 1)
	)
	demo_row.add_child(demo_btn)


func open_picker(initial_minutes: int = 20) -> void:
	set_minutes(initial_minutes)
	_scroll_value = float(_selected_minutes)
	_scroll_vel = 0.0
	_dragging = false
	_drag_idx = -1
	_mouse_dragging = false
	visible = true
	_update_wheel_visuals()
	_update_reward_preview()


func close_picker() -> void:
	_dragging = false
	_drag_idx = -1
	_mouse_dragging = false
	_scroll_vel = 0.0
	visible = false
	closed.emit()


func set_minutes(mins: int) -> void:
	_selected_minutes = clampi(mins, MIN_MINUTES, MAX_MINUTES)
	_scroll_value = float(_selected_minutes)
	_scroll_vel = 0.0
	_update_wheel_visuals()
	_update_reward_preview()


func get_selected_minutes() -> int:
	return _selected_minutes


func _process(delta: float) -> void:
	if not visible:
		return
	if not _dragging and not _mouse_dragging:
		if absf(_scroll_vel) > 0.25:
			_scroll_value += _scroll_vel * delta
			_scroll_vel *= exp(-7.0 * delta)
			if _scroll_value < float(MIN_MINUTES):
				_scroll_value = float(MIN_MINUTES)
				_scroll_vel = 0.0
			elif _scroll_value > float(MAX_MINUTES):
				_scroll_value = float(MAX_MINUTES)
				_scroll_vel = 0.0
		else:
			_scroll_vel = 0.0
			var target: float = clampf(round(_scroll_value), float(MIN_MINUTES), float(MAX_MINUTES))
			_scroll_value = lerpf(_scroll_value, target, clampf(delta * 14.0, 0.0, 1.0))
			if absf(_scroll_value - target) < 0.005:
				_scroll_value = target

		var new_m: int = clampi(roundi(_scroll_value), MIN_MINUTES, MAX_MINUTES)
		if new_m != _selected_minutes:
			_selected_minutes = new_m
			_update_reward_preview()
		_update_wheel_visuals()


func _apply_drag_delta(dy: float, dt: float) -> void:
	var dv: float = -dy / ROW_HEIGHT
	_scroll_value = clampf(_scroll_value + dv, float(MIN_MINUTES), float(MAX_MINUTES))
	_scroll_vel = clampf(lerpf(_scroll_vel, dv / maxf(dt, 0.008), 0.45), -45.0, 45.0)
	var new_m: int = clampi(roundi(_scroll_value), MIN_MINUTES, MAX_MINUTES)
	if new_m != _selected_minutes:
		_selected_minutes = new_m
		_update_reward_preview()
	_update_wheel_visuals()


func _on_wheel_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var ev: InputEventScreenTouch = event as InputEventScreenTouch
		if ev.pressed and _drag_idx == -1:
			_dragging = true
			_drag_idx = ev.index
			_drag_last_y = ev.position.y
			_scroll_vel = 0.0
			_wheel_area.accept_event()
		elif not ev.pressed and ev.index == _drag_idx:
			_dragging = false
			_drag_idx = -1
			_wheel_area.accept_event()
		return

	if event is InputEventScreenDrag:
		var dev: InputEventScreenDrag = event as InputEventScreenDrag
		if _dragging and dev.index == _drag_idx:
			var dy: float = dev.position.y - _drag_last_y
			_drag_last_y = dev.position.y
			_apply_drag_delta(dy, get_process_delta_time())
			_wheel_area.accept_event()
		return

	if event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			set_minutes(_selected_minutes - 1)
			_wheel_area.accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			set_minutes(_selected_minutes + 1)
			_wheel_area.accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_dragging = true
				_mouse_last_y = mb.position.y
				_scroll_vel = 0.0
			else:
				_mouse_dragging = false
			_wheel_area.accept_event()
		return

	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and _mouse_dragging:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var dy: float = mm.position.y - _mouse_last_y
		_mouse_last_y = mm.position.y
		_apply_drag_delta(dy, get_process_delta_time())
		_wheel_area.accept_event()


func _input(event: InputEvent) -> void:
	# Allow dragging to continue smoothly even if finger slips outside the wheel box
	if not visible or not _dragging:
		return
	if event is InputEventScreenTouch:
		var ev: InputEventScreenTouch = event as InputEventScreenTouch
		if not ev.pressed and ev.index == _drag_idx:
			_dragging = false
			_drag_idx = -1
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var dev: InputEventScreenDrag = event as InputEventScreenDrag
		if dev.index == _drag_idx:
			var local_y: float = _wheel_area.get_global_transform().affine_inverse().basis_xform(dev.position).y
			var dy: float = local_y - _drag_last_y
			_drag_last_y = local_y
			_apply_drag_delta(dy, get_process_delta_time())
			get_viewport().set_input_as_handled()


func _update_wheel_visuals() -> void:
	if _wheel_area == null or _row_labels.is_empty():
		return
	var w: float = _wheel_area.size.x if _wheel_area.size.x > 10.0 else 280.0
	var cy: float = WHEEL_HEIGHT * 0.5
	var base_m: int = roundi(_scroll_value)

	for i: int in range(_row_labels.size()):
		var slot: int = i - 3 # -3..+3
		var m_val: int = base_m + slot
		var lbl: Label = _row_labels[i]
		if m_val < MIN_MINUTES or m_val > MAX_MINUTES:
			lbl.visible = false
			continue
		lbl.visible = true
		var delta_rows: float = float(m_val) - _scroll_value
		var dist: float = absf(delta_rows)
		lbl.text = "%d min" % m_val
		var fsize: int = int(round(lerpf(27.0, 14.0, clampf(dist / 2.2, 0.0, 1.0))))
		lbl.add_theme_font_size_override("font_size", fsize)
		var alpha: float = clampf(1.0 - dist * 0.36, 0.08, 1.0)
		var col: Color = CozyUITheme.COL_WOOD_DARK if dist < 0.45 else CozyUITheme.COL_WOOD_MUTED
		lbl.add_theme_color_override("font_color", Color(col.r, col.g, col.b, alpha))
		lbl.position = Vector2(0.0, cy + delta_rows * ROW_HEIGHT - ROW_HEIGHT * 0.5)
		lbl.size = Vector2(w, ROW_HEIGHT)


func _update_reward_preview() -> void:
	if _reward_lbl == null or _reward_panel == null:
		return
	var reward: int = FocusTimerScript.calculate_reward_coins(_selected_minutes)
	var next_tier: int = (reward + 1) * 20
	if reward <= 0:
		_reward_panel.add_theme_stylebox_override("panel", CozyUITheme.make_box(CozyUITheme.COL_CREAM_DARK, Color("#CBB493"), 16, 2, 14, 9, false))
		_reward_lbl.text = "0 Coins · 20+ min earns 1 coin"
		_reward_lbl.add_theme_color_override("font_color", CozyUITheme.COL_WOOD_MUTED)
		if _reward_icon != null:
			_reward_icon.modulate = Color(0.7, 0.65, 0.58, 0.65)
	else:
		_reward_panel.add_theme_stylebox_override("panel", CozyUITheme.make_box(Color("#FFF1C2"), CozyUITheme.COL_GOLD_DARK, 16, 2, 14, 9, false))
		var noun: String = "Coin" if reward == 1 else "Coins"
		_reward_lbl.text = "+%d %s · Next at %dm" % [reward, noun, next_tier]
		_reward_lbl.add_theme_color_override("font_color", CozyUITheme.COL_GOLD_DARK)
		if _reward_icon != null:
			_reward_icon.modulate = Color.WHITE
	if _start_btn != null:
		if reward > 0:
			_start_btn.text = "Start %dm (+%d %s)" % [_selected_minutes, reward, "Coin" if reward == 1 else "Coins"]
		else:
			_start_btn.text = "Start %dm Focus" % _selected_minutes
