extends Control

signal enter_pressed()
signal start_focus_pressed()
signal showcase_pressed()
signal coins_pressed()
signal reset_confirmed()

var _root_margin: MarginContainer = null
var _coins_lbl: Label = null
var _streak_lbl: Label = null
var _mins_lbl: Label = null
var _focus_btn: Button = null
var _reset_btn: Button = null
var _reset_armed: bool = false
var _reset_timer: Timer = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	SaveManager.coins_changed.connect(_on_stats_updated)
	SaveManager.stats_changed.connect(_on_stats_updated_noarg)
	refresh_stats()


func _build_ui() -> void:
	# Subtle bottom vignette so the title card pops while keeping the orbiting 3D cottage clear
	_root_margin = MarginContainer.new()
	_root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root_margin)
	_apply_safe_area_margins()
	call_deferred("_apply_safe_area_margins")
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_apply_safe_area_margins):
		get_viewport().size_changed.connect(_apply_safe_area_margins)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_root_margin.add_child(vbox)

	# Floating Title Banner at top
	var title_card: PanelContainer = PanelContainer.new()
	CozyUITheme.style_card(title_card, Color(1.0, 0.973, 0.922, 0.93), CozyUITheme.COL_WOOD_BORDER, 24, 18)
	vbox.add_child(title_card)

	var title_vbox: VBoxContainer = VBoxContainer.new()
	title_vbox.add_theme_constant_override("separation", 4)
	title_card.add_child(title_vbox)

	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 8)
	title_vbox.add_child(title_row)
	title_row.add_child(CozyUITheme.make_icon_rect("home", 26))
	var title_lbl: Label = CozyUITheme.make_label("Cozy Study Homestead", 22, CozyUITheme.COL_WOOD_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	title_row.add_child(title_lbl)

	var sub_lbl: Label = CozyUITheme.make_label("Study 20+ mins · Earn Coins · Grow Your Garden", 13, CozyUITheme.COL_WOOD_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	title_vbox.add_child(sub_lbl)

	# Middle spacer lets the orbiting 3D Homestead shine!
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(spacer)

	# Bottom cozy action card
	var action_card: PanelContainer = PanelContainer.new()
	CozyUITheme.style_card(action_card, Color(1.0, 0.973, 0.922, 0.95), CozyUITheme.COL_WOOD_BORDER, 24, 18)
	vbox.add_child(action_card)

	var av: VBoxContainer = VBoxContainer.new()
	av.add_theme_constant_override("separation", 12)
	action_card.add_child(av)

	# Live stat pills row
	var stats_row: HBoxContainer = HBoxContainer.new()
	stats_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stats_row.add_theme_constant_override("separation", 8)
	av.add_child(stats_row)

	var c_data: Dictionary = CozyUITheme.make_icon_pill("coin", "3", Color("#FFF1C2"), CozyUITheme.COL_GOLD_DARK, 15, 19, 12, 6)
	_coins_lbl = c_data["label"] as Label
	var c_pill: PanelContainer = c_data["panel"] as PanelContainer
	c_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	c_pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for ch: Node in c_pill.get_children():
		if ch is Control:
			(ch as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	c_pill.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			SoundManager.play_ui_tap()
			coins_pressed.emit()
		elif ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and ev.device != InputEvent.DEVICE_ID_EMULATION:
			SoundManager.play_ui_tap()
			coins_pressed.emit()
	)
	stats_row.add_child(c_pill)

	var s_data: Dictionary = CozyUITheme.make_icon_pill("streak", "1d", Color("#FFE4D6"), CozyUITheme.COL_TERRACOTTA, 15, 19, 12, 6)
	_streak_lbl = s_data["label"] as Label
	stats_row.add_child(s_data["panel"] as PanelContainer)

	var m_data: Dictionary = CozyUITheme.make_icon_pill("timer", "0m", Color("#E3F1DF"), CozyUITheme.COL_SAGE, 15, 19, 12, 6)
	_mins_lbl = m_data["label"] as Label
	stats_row.add_child(m_data["panel"] as PanelContainer)

	# Primary Enter button
	var enter_btn: Button = Button.new()
	enter_btn.text = "Enter Homestead"
	enter_btn.custom_minimum_size = Vector2(0, 58)
	CozyUITheme.style_button(enter_btn, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 18, 18, 18, 12)
	CozyUITheme.set_button_icon(enter_btn, "play", 20)
	enter_btn.pressed.connect(func() -> void:
		_disarm_reset()
		SoundManager.play_ui_tap()
		enter_pressed.emit()
	)
	av.add_child(enter_btn)

	# Secondary Study Timer button
	_focus_btn = Button.new()
	_focus_btn.text = "Study Timer"
	_focus_btn.custom_minimum_size = Vector2(0, 52)
	CozyUITheme.style_button(_focus_btn, CozyUITheme.COL_TERRACOTTA, CozyUITheme.COL_TERRACOTTA_HOVER, Color.WHITE, Color("#A84B28"), 16, 16, 16, 10)
	CozyUITheme.set_button_icon(_focus_btn, "timer", 20)
	_focus_btn.pressed.connect(func() -> void:
		_disarm_reset()
		SoundManager.play_ui_tap()
		start_focus_pressed.emit()
	)
	av.add_child(_focus_btn)

	# Showcase Map button
	var showcase_btn: Button = Button.new()
	showcase_btn.text = "Showcase Map"
	showcase_btn.custom_minimum_size = Vector2(0, 48)
	CozyUITheme.style_button(showcase_btn, CozyUITheme.COL_GOLD, CozyUITheme.COL_GOLD.lightened(0.08), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_GOLD_DARK, 16, 15, 16, 9)
	CozyUITheme.set_button_icon(showcase_btn, "showcase", 20)
	showcase_btn.pressed.connect(func() -> void:
		_disarm_reset()
		SoundManager.play_ui_tap()
		showcase_pressed.emit()
	)
	av.add_child(showcase_btn)

	# Subtle reset button with 2-tap confirm
	var reset_row: HBoxContainer = HBoxContainer.new()
	reset_row.alignment = BoxContainer.ALIGNMENT_CENTER
	av.add_child(reset_row)

	_reset_btn = Button.new()
	_reset_btn.text = "Reset Garden"
	_reset_btn.custom_minimum_size = Vector2(0, 36)
	CozyUITheme.style_button(_reset_btn, Color.TRANSPARENT, Color(0.78, 0.32, 0.28, 0.12), CozyUITheme.COL_WOOD_MUTED, Color.TRANSPARENT, 12, 13, 14, 6)
	_reset_btn.pressed.connect(_on_reset_pressed)
	reset_row.add_child(_reset_btn)

	_reset_timer = Timer.new()
	_reset_timer.one_shot = true
	_reset_timer.wait_time = 4.0
	_reset_timer.timeout.connect(_disarm_reset)
	add_child(_reset_timer)


func _on_reset_pressed() -> void:
	if not _reset_armed:
		_reset_armed = true
		SoundManager.play_error()
		_reset_btn.text = "Tap again to confirm reset"
		CozyUITheme.style_button(_reset_btn, CozyUITheme.COL_DANGER, CozyUITheme.COL_DANGER.lightened(0.1), Color.WHITE, Color.TRANSPARENT, 12, 12, 14, 5)
		_reset_timer.start()
	else:
		_disarm_reset()
		SoundManager.play_ui_close()
		reset_confirmed.emit()


func _disarm_reset() -> void:
	_reset_armed = false
	if _reset_timer != null:
		_reset_timer.stop()
	if _reset_btn != null:
		_reset_btn.text = "Reset Garden"
		CozyUITheme.style_button(_reset_btn, Color.TRANSPARENT, Color(0.78, 0.32, 0.28, 0.12), CozyUITheme.COL_WOOD_MUTED, Color.TRANSPARENT, 12, 13, 14, 6)


func _on_stats_updated(_coins: int) -> void:
	refresh_stats()


func _on_stats_updated_noarg() -> void:
	refresh_stats()


func refresh_timer_status(running: bool, remaining_sec: int) -> void:
	if _focus_btn == null:
		return
	if running:
		var s: int = max(0, remaining_sec)
		var time_str: String = ""
		if s >= 3600:
			time_str = "%d:%02d:%02d" % [floori(float(s) / 3600.0), floori(float(s % 3600) / 60.0), s % 60]
		else:
			time_str = "%02d:%02d" % [floori(float(s) / 60.0), s % 60]
		_focus_btn.text = "Study Timer · %s" % time_str
	else:
		_focus_btn.text = "Study Timer"


func _apply_safe_area_margins() -> void:
	if _root_margin == null:
		return
	var insets: Dictionary = CozyUITheme.get_safe_area_insets(get_viewport())
	_root_margin.add_theme_constant_override("margin_left", maxi(22, 16 + int(ceil(float(insets["left"])))))
	_root_margin.add_theme_constant_override("margin_right", maxi(22, 16 + int(ceil(float(insets["right"])))))
	_root_margin.add_theme_constant_override("margin_top", maxi(40, 16 + int(ceil(float(insets["top"])))))
	_root_margin.add_theme_constant_override("margin_bottom", maxi(30, 16 + int(ceil(float(insets["bottom"])))))


func refresh_stats() -> void:
	if _coins_lbl != null:
		_coins_lbl.text = SaveManager.get_coins_display()
	if _streak_lbl != null:
		_streak_lbl.text = "%dd" % SaveManager.streak_days
	if _mins_lbl != null:
		_mins_lbl.text = "%dm" % SaveManager.total_study_minutes
