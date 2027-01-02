extends Control

signal closed()
signal visit_requested(friend_code: String)
signal visit_home_requested()

var _card: PanelContainer = null
var _name_input: LineEdit = null
var _code_lbl: Label = null
var _own_tag_btn: Button = null
var _link_modal: Control = null
var _link_card: PanelContainer = null
var _link_input: LineEdit = null
var _link_status_lbl: Label = null
var _sync_lbl: Label = null
var _add_input: LineEdit = null
var _add_status_lbl: Label = null
var _list_box: VBoxContainer = null
var _qr_poll_timer: Timer = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	_qr_poll_timer = Timer.new()
	_qr_poll_timer.wait_time = 0.2
	_qr_poll_timer.one_shot = false
	add_child(_qr_poll_timer)
	_qr_poll_timer.timeout.connect(_on_qr_poll_tick)
	SaveManager.friends_changed.connect(_refresh_all)
	CloudSync.sync_completed.connect(_on_sync_completed)
	CloudSync.friends_refreshed.connect(_on_friends_refreshed)
	CloudSync.friend_lookup_result.connect(_on_friend_lookup_result)
	CloudSync.device_link_result.connect(_on_device_link_result)


func _build_ui() -> void:
	var backdrop: ColorRect = ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.14, 0.10, 0.06, 0.52)
	backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and ev.device != InputEvent.DEVICE_ID_EMULATION:
			close_modal()
		elif ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			close_modal()
	)
	add_child(backdrop)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(468, 0)
	CozyUITheme.style_card(_card, CozyUITheme.COL_CREAM, CozyUITheme.COL_WOOD_BORDER, 28, 20)
	center.add_child(_card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	_card.add_child(vbox)

	# Header
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	vbox.add_child(header)

	header.add_child(CozyUITheme.make_icon_rect("friends", 30))
	var title: Label = CozyUITheme.make_label("Neighborhood", 24, CozyUITheme.COL_WOOD_DARK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close_btn: Button = Button.new()
	CozyUITheme.style_icon_button(close_btn, "close", CozyUITheme.COL_CREAM_DARK, Color("#E7D6B8"), CozyUITheme.COL_WOOD_BORDER, 44, 44, 19, 22)
	close_btn.pressed.connect(close_modal)
	header.add_child(close_btn)

	# Your Homestead Profile Card
	var prof_card: PanelContainer = PanelContainer.new()
	prof_card.add_theme_stylebox_override("panel", CozyUITheme.make_box(Color("#FFF2CC"), CozyUITheme.COL_GOLD_DARK, 18, 2, 16, 14, false))
	vbox.add_child(prof_card)

	var pv: VBoxContainer = VBoxContainer.new()
	pv.add_theme_constant_override("separation", 11)
	prof_card.add_child(pv)

	var name_row: HBoxContainer = HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	pv.add_child(name_row)

	_name_input = LineEdit.new()
	_name_input.placeholder_text = "Your name…"
	_name_input.max_length = 24
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.custom_minimum_size = Vector2(0, 46)
	_name_input.add_theme_stylebox_override("normal", CozyUITheme.make_box(Color.WHITE, CozyUITheme.COL_WOOD_BORDER, 12, 1, 12, 6, false))
	_name_input.add_theme_color_override("font_color", CozyUITheme.COL_WOOD_DARK)
	_name_input.add_theme_color_override("font_placeholder_color", Color("#9E8872"))
	_name_input.add_theme_font_size_override("font_size", 16)
	_name_input.text_submitted.connect(func(_t: String) -> void: _on_save_name_pressed())
	name_row.add_child(_name_input)

	var save_name_btn: Button = Button.new()
	save_name_btn.text = "Save"
	save_name_btn.custom_minimum_size = Vector2(88, 46)
	CozyUITheme.style_button(save_name_btn, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 12, 15, 12, 6)
	save_name_btn.pressed.connect(_on_save_name_pressed)
	name_row.add_child(save_name_btn)

	var code_row: HBoxContainer = HBoxContainer.new()
	code_row.alignment = BoxContainer.ALIGNMENT_CENTER
	code_row.add_theme_constant_override("separation", 8)
	pv.add_child(code_row)

	_code_lbl = CozyUITheme.make_label("Code: ------", 17, CozyUITheme.COL_WOOD_DARK)
	_code_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_row.add_child(_code_lbl)

	var copy_btn: Button = Button.new()
	copy_btn.text = "Copy"
	copy_btn.custom_minimum_size = Vector2(82, 42)
	CozyUITheme.style_button(copy_btn, Color.WHITE, CozyUITheme.COL_CREAM_DARK, CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 12, 15, 10, 5)
	copy_btn.pressed.connect(_on_copy_code_pressed)
	code_row.add_child(copy_btn)

	var qr_btn: Button = Button.new()
	qr_btn.text = "QR"
	qr_btn.custom_minimum_size = Vector2(84, 42)
	CozyUITheme.style_button(qr_btn, CozyUITheme.COL_GOLD, CozyUITheme.COL_GOLD.lightened(0.10), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_GOLD_DARK, 12, 15, 10, 5)
	CozyUITheme.set_button_icon(qr_btn, "qr", 18)
	qr_btn.pressed.connect(_on_show_qr_pressed)
	code_row.add_child(qr_btn)

	var tag_row: HBoxContainer = HBoxContainer.new()
	tag_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tag_row.add_theme_constant_override("separation", 10)
	pv.add_child(tag_row)

	var tag_lbl: Label = CozyUITheme.make_label("Own house name tag", 15, CozyUITheme.COL_WOOD_DARK)
	tag_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag_row.add_child(tag_lbl)

	_own_tag_btn = Button.new()
	_own_tag_btn.custom_minimum_size = Vector2(96, 40)
	_own_tag_btn.pressed.connect(func() -> void:
		SoundManager.play_ui_tap()
		SaveManager.set_show_own_nameplate(not SaveManager.show_own_nameplate)
	)
	tag_row.add_child(_own_tag_btn)

	var link_toggle_row: HBoxContainer = HBoxContainer.new()
	link_toggle_row.alignment = BoxContainer.ALIGNMENT_CENTER
	link_toggle_row.add_theme_constant_override("separation", 10)
	pv.add_child(link_toggle_row)

	var link_lbl: Label = CozyUITheme.make_label("Use on second device", 15, CozyUITheme.COL_WOOD_DARK)
	link_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	link_toggle_row.add_child(link_lbl)

	var link_toggle_btn: Button = Button.new()
	link_toggle_btn.text = "Link Device"
	link_toggle_btn.custom_minimum_size = Vector2(116, 40)
	CozyUITheme.style_button(link_toggle_btn, CozyUITheme.COL_GOLD, CozyUITheme.COL_GOLD.lightened(0.10), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_GOLD_DARK, 12, 14, 10, 5)
	link_toggle_btn.pressed.connect(_open_link_modal)
	link_toggle_row.add_child(link_toggle_btn)

	_sync_lbl = CozyUITheme.make_label("Sync ready", 13, CozyUITheme.COL_WOOD_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	pv.add_child(_sync_lbl)

	# Add Friend row
	var add_row: HBoxContainer = HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 8)
	vbox.add_child(add_row)

	_add_input = LineEdit.new()
	_add_input.placeholder_text = "Enter friend's code…"
	_add_input.max_length = 12
	_add_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_input.custom_minimum_size = Vector2(0, 48)
	_add_input.add_theme_stylebox_override("normal", CozyUITheme.make_box(Color.WHITE, CozyUITheme.COL_WOOD_BORDER, 12, 2, 12, 6, false))
	_add_input.add_theme_color_override("font_color", CozyUITheme.COL_WOOD_DARK)
	_add_input.add_theme_color_override("font_placeholder_color", Color("#9E8872"))
	_add_input.add_theme_font_size_override("font_size", 16)
	_add_input.text_submitted.connect(func(_t: String) -> void: _on_add_friend_pressed())
	add_row.add_child(_add_input)

	var scan_btn: Button = Button.new()
	scan_btn.tooltip_text = "Scan QR Code"
	CozyUITheme.style_icon_button(scan_btn, "camera", CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color("#407339"), 54, 48, 24, 12, Color.WHITE)
	scan_btn.pressed.connect(_on_scan_qr_pressed)
	add_row.add_child(scan_btn)

	var add_btn: Button = Button.new()
	add_btn.text = "Add"
	add_btn.custom_minimum_size = Vector2(86, 48)
	CozyUITheme.style_button(add_btn, CozyUITheme.COL_TERRACOTTA, CozyUITheme.COL_TERRACOTTA_HOVER, Color.WHITE, Color("#A84B28"), 12, 16, 14, 6)
	add_btn.pressed.connect(_on_add_friend_pressed)
	add_row.add_child(add_btn)

	_add_status_lbl = CozyUITheme.make_label("", 14, CozyUITheme.COL_WOOD_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_add_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_add_status_lbl.visible = false
	vbox.add_child(_add_status_lbl)

	# Scrollable neighbors list
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 230)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 10)
	scroll.add_child(_list_box)

	# Bottom quick buttons
	var bot_row: HBoxContainer = HBoxContainer.new()
	bot_row.add_theme_constant_override("separation", 10)
	vbox.add_child(bot_row)

	var home_btn: Button = Button.new()
	home_btn.text = "My Home"
	home_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home_btn.custom_minimum_size = Vector2(0, 48)
	CozyUITheme.style_button(home_btn, CozyUITheme.COL_CREAM_DARK, Color("#E7D6B8"), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 14, 16, 12, 8)
	CozyUITheme.set_button_icon(home_btn, "home", 20)
	home_btn.pressed.connect(func() -> void:
		SoundManager.play_ui_tap()
		close_modal()
		visit_home_requested.emit()
	)
	bot_row.add_child(home_btn)

	var refresh_btn: Button = Button.new()
	refresh_btn.text = "Refresh All"
	refresh_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	refresh_btn.custom_minimum_size = Vector2(0, 48)
	CozyUITheme.style_button(refresh_btn, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 14, 16, 12, 8)
	refresh_btn.pressed.connect(func() -> void:
		SoundManager.play_ui_tap()
		if _sync_lbl != null:
			_sync_lbl.text = "Refreshing…"
		CloudSync.push_now()
		CloudSync.fetch_all_friends()
	)
	bot_row.add_child(refresh_btn)

	# Dedicated Link Device pop-up modal (renders above the Neighborhood card)
	_link_modal = Control.new()
	_link_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_link_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_link_modal.visible = false
	add_child(_link_modal)

	var link_backdrop: ColorRect = ColorRect.new()
	link_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	link_backdrop.color = Color(0.10, 0.07, 0.04, 0.58)
	link_backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and ev.device != InputEvent.DEVICE_ID_EMULATION:
			_close_link_modal()
		elif ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			_close_link_modal()
	)
	_link_modal.add_child(link_backdrop)

	var link_center: CenterContainer = CenterContainer.new()
	link_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	link_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_link_modal.add_child(link_center)

	_link_card = PanelContainer.new()
	_link_card.custom_minimum_size = Vector2(420, 0)
	CozyUITheme.style_card(_link_card, CozyUITheme.COL_CREAM, CozyUITheme.COL_GOLD_DARK, 26, 20)
	link_center.add_child(_link_card)

	var link_vbox: VBoxContainer = VBoxContainer.new()
	link_vbox.add_theme_constant_override("separation", 14)
	_link_card.add_child(link_vbox)

	var link_header: HBoxContainer = HBoxContainer.new()
	link_header.add_theme_constant_override("separation", 10)
	link_vbox.add_child(link_header)

	link_header.add_child(CozyUITheme.make_icon_rect("qr", 26))
	var link_title: Label = CozyUITheme.make_label("Link Device", 22, CozyUITheme.COL_WOOD_DARK)
	link_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	link_header.add_child(link_title)

	var l_close: Button = Button.new()
	CozyUITheme.style_icon_button(l_close, "close", CozyUITheme.COL_CREAM_DARK, Color("#E7D6B8"), CozyUITheme.COL_WOOD_BORDER, 44, 44, 19, 22)
	l_close.pressed.connect(_close_link_modal)
	link_header.add_child(l_close)

	var link_hint: Label = CozyUITheme.make_label(
		"Sync this homestead with a second device. Keep your Link QR private!",
		13,
		CozyUITheme.COL_WOOD_MUTED,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	link_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	link_vbox.add_child(link_hint)

	var link_btns: HBoxContainer = HBoxContainer.new()
	link_btns.add_theme_constant_override("separation", 10)
	link_vbox.add_child(link_btns)

	var show_link_btn: Button = Button.new()
	show_link_btn.text = "Show Link QR"
	show_link_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	show_link_btn.custom_minimum_size = Vector2(0, 48)
	CozyUITheme.style_button(show_link_btn, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 12, 15, 10, 6)
	CozyUITheme.set_button_icon(show_link_btn, "qr", 19)
	show_link_btn.pressed.connect(_on_show_link_qr_pressed)
	link_btns.add_child(show_link_btn)

	var scan_link_btn: Button = Button.new()
	scan_link_btn.text = "Scan Link QR"
	scan_link_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scan_link_btn.custom_minimum_size = Vector2(0, 48)
	CozyUITheme.style_button(scan_link_btn, CozyUITheme.COL_TERRACOTTA, CozyUITheme.COL_TERRACOTTA_HOVER, Color.WHITE, Color("#A84B28"), 12, 15, 10, 6)
	CozyUITheme.set_button_icon(scan_link_btn, "camera", 19)
	scan_link_btn.pressed.connect(_on_scan_link_qr_pressed)
	link_btns.add_child(scan_link_btn)

	var link_paste_row: HBoxContainer = HBoxContainer.new()
	link_paste_row.add_theme_constant_override("separation", 8)
	link_vbox.add_child(link_paste_row)

	_link_input = LineEdit.new()
	_link_input.placeholder_text = "Or paste COZYLINK: key…"
	_link_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_link_input.custom_minimum_size = Vector2(0, 46)
	_link_input.add_theme_stylebox_override("normal", CozyUITheme.make_box(Color.WHITE, CozyUITheme.COL_WOOD_BORDER, 12, 1, 12, 6, false))
	_link_input.add_theme_color_override("font_color", CozyUITheme.COL_WOOD_DARK)
	_link_input.add_theme_color_override("font_placeholder_color", Color("#9E8872"))
	_link_input.add_theme_font_size_override("font_size", 15)
	_link_input.text_submitted.connect(func(_t: String) -> void: _on_connect_link_pressed())
	link_paste_row.add_child(_link_input)

	var connect_btn: Button = Button.new()
	connect_btn.text = "Connect"
	connect_btn.custom_minimum_size = Vector2(96, 46)
	CozyUITheme.style_button(connect_btn, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 12, 15, 10, 6)
	connect_btn.pressed.connect(_on_connect_link_pressed)
	link_paste_row.add_child(connect_btn)

	_link_status_lbl = CozyUITheme.make_label("", 14, CozyUITheme.COL_WOOD_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_link_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_link_status_lbl.visible = false
	link_vbox.add_child(_link_status_lbl)


func open_modal() -> void:
	if _card != null:
		_card.custom_minimum_size.x = clampf(get_viewport_rect().size.x - 32.0, 360.0, 480.0)
	if _link_modal != null:
		_link_modal.visible = false
	_refresh_all()
	if _name_input != null:
		_name_input.text = SaveManager.display_name
	if _add_status_lbl != null:
		_add_status_lbl.visible = false
	visible = true
	CloudSync.fetch_all_friends()


func close_modal() -> void:
	if _qr_poll_timer != null:
		_qr_poll_timer.stop()
	if _link_modal != null:
		_link_modal.visible = false
	if visible:
		SoundManager.play_ui_close()
	visible = false
	closed.emit()


func _open_link_modal() -> void:
	SoundManager.play_ui_tap()
	if _link_card != null:
		_link_card.custom_minimum_size.x = clampf(get_viewport_rect().size.x - 36.0, 340.0, 440.0)
	if _link_status_lbl != null:
		_link_status_lbl.visible = false
	if _link_modal != null:
		_link_modal.visible = true


func _close_link_modal() -> void:
	if _qr_poll_timer != null:
		_qr_poll_timer.stop()
	if _link_modal != null and _link_modal.visible:
		SoundManager.play_ui_close()
		_link_modal.visible = false


func _format_study_time(total_mins: int) -> String:
	if total_mins < 60:
		return "%dm" % total_mins
	var hrs: int = floori(float(total_mins) / 60.0)
	var rem: int = total_mins % 60
	return ("%dh" % hrs) if rem == 0 else ("%dh %dm" % [hrs, rem])


func _refresh_own_tag_btn() -> void:
	if _own_tag_btn == null:
		return
	if SaveManager.show_own_nameplate:
		_own_tag_btn.text = "Shown"
		CozyUITheme.style_button(_own_tag_btn, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 12, 14, 10, 5)
	else:
		_own_tag_btn.text = "Hidden"
		CozyUITheme.style_button(_own_tag_btn, CozyUITheme.COL_CREAM_DARK, Color("#E7D6B8"), CozyUITheme.COL_WOOD_MUTED, CozyUITheme.COL_WOOD_BORDER, 12, 14, 10, 5)


func _refresh_all() -> void:
	if _code_lbl != null:
		_code_lbl.text = "Your Code: %s" % SaveManager.friend_code
	_refresh_own_tag_btn()
	if _sync_lbl != null:
		_sync_lbl.text = CloudSync.last_sync_status
	if _list_box == null:
		return
	for ch: Node in _list_box.get_children():
		ch.queue_free()

	if SaveManager.friend_codes.is_empty():
		var empty_lbl: Label = CozyUITheme.make_label(
			"No neighbors yet!\nShare your code or add a friend's code above.",
			15,
			CozyUITheme.COL_WOOD_MUTED,
			HORIZONTAL_ALIGNMENT_CENTER
		)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list_box.add_child(empty_lbl)
		return

	for code: String in SaveManager.friend_codes:
		var plot: Dictionary = SaveManager.friend_cache.get(code, {}) as Dictionary
		var nm: String = str(plot.get("display_name", code))
		var mins: int = int(plot.get("total_study_minutes", 0))
		var st: int = int(plot.get("streak_days", 1))

		var row_card: PanelContainer = PanelContainer.new()
		row_card.add_theme_stylebox_override("panel", CozyUITheme.make_box(Color("#FFF8EB"), Color("#D8C1A0"), 14, 2, 14, 11, false))
		_list_box.add_child(row_card)

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row_card.add_child(row)

		var txt_v: VBoxContainer = VBoxContainer.new()
		txt_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt_v.add_theme_constant_override("separation", 3)
		row.add_child(txt_v)

		txt_v.add_child(CozyUITheme.make_label(nm, 17, CozyUITheme.COL_WOOD_DARK))
		var sub: String = "%s · %dd streak · %s" % [_format_study_time(mins), st, code] if not plot.is_empty() else ("%s · Loading…" % code)
		txt_v.add_child(CozyUITheme.make_label(sub, 13, CozyUITheme.COL_WOOD_MUTED))

		var visit_btn: Button = Button.new()
		visit_btn.text = "Visit"
		visit_btn.custom_minimum_size = Vector2(82, 42)
		CozyUITheme.style_button(visit_btn, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 12, 15, 10, 5)
		visit_btn.pressed.connect(func() -> void:
			SoundManager.play_ui_tap()
			close_modal()
			visit_requested.emit(code)
		)
		row.add_child(visit_btn)

		var rm_btn: Button = Button.new()
		CozyUITheme.style_icon_button(rm_btn, "close", CozyUITheme.COL_CREAM_DARK, Color("#F2CBC6"), Color("#D8C1A0"), 44, 44, 17, 12, CozyUITheme.COL_DANGER)
		rm_btn.pressed.connect(func() -> void:
			SoundManager.play_ui_close()
			SaveManager.remove_friend_code(code)
		)
		row.add_child(rm_btn)


func _on_save_name_pressed() -> void:
	if _name_input == null:
		return
	var nm: String = _name_input.text.strip_edges()
	if nm.is_empty():
		SoundManager.play_error()
		return
	SaveManager.set_display_name(nm)
	SoundManager.play_ui_tap()
	if _sync_lbl != null:
		_sync_lbl.text = "Saving & syncing…"
	CloudSync.push_now()


func _on_copy_code_pressed() -> void:
	var code: String = SaveManager.friend_code
	DisplayServer.clipboard_set(code)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("navigator.clipboard && navigator.clipboard.writeText('%s').catch(function(){})" % code)
	SoundManager.play_coin_ping(1.08)
	if _sync_lbl != null:
		_sync_lbl.text = "Copied %s!" % code


func _on_show_qr_pressed() -> void:
	SoundManager.play_ui_tap()
	var code: String = SaveManager.friend_code
	var nm: String = SaveManager.display_name.strip_edges()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.CozyQR && window.CozyQR.showMyQr(%s, %s)" % [JSON.stringify(code), JSON.stringify(nm)])
	else:
		DisplayServer.clipboard_set("https://faebeart.github.io/cozy-study-homestay/?add=" + code)
		if _sync_lbl != null:
			_sync_lbl.text = "Invite link copied! (QR opens on phone)"


func _on_scan_qr_pressed() -> void:
	SoundManager.play_ui_tap()
	if OS.has_feature("web"):
		if _add_status_lbl != null:
			_add_status_lbl.text = "Opening camera scanner…"
			_add_status_lbl.add_theme_color_override("font_color", CozyUITheme.COL_WOOD_MUTED)
			_add_status_lbl.visible = true
		JavaScriptBridge.eval("window.CozyQR && window.CozyQR.openScanner()")
		if _qr_poll_timer != null:
			_qr_poll_timer.start()
	else:
		if _add_status_lbl != null:
			_add_status_lbl.text = "Camera QR scan works on phone/Web."
			_add_status_lbl.add_theme_color_override("font_color", CozyUITheme.COL_WOOD_MUTED)
			_add_status_lbl.visible = true


func _on_qr_poll_tick() -> void:
	if not OS.has_feature("web"):
		if _qr_poll_timer != null:
			_qr_poll_timer.stop()
		return
	var scanned: String = str(JavaScriptBridge.eval("window.CozyQR ? window.CozyQR.consumePendingCode() : ''"))
	if scanned == "<null>":
		scanned = ""
	if not scanned.is_empty():
		if _qr_poll_timer != null:
			_qr_poll_timer.stop()
		if _add_input != null:
			_add_input.text = scanned
		_on_add_friend_pressed()
		return
	var scanned_link: String = str(JavaScriptBridge.eval("window.CozyQR ? window.CozyQR.consumePendingLink() : ''"))
	if scanned_link == "<null>":
		scanned_link = ""
	if not scanned_link.is_empty():
		if _qr_poll_timer != null:
			_qr_poll_timer.stop()
		if _link_status_lbl != null:
			_link_status_lbl.text = "Linking device…"
			_link_status_lbl.add_theme_color_override("font_color", CozyUITheme.COL_WOOD_MUTED)
			_link_status_lbl.visible = true
		CloudSync.link_device_from_string(scanned_link)
		return
	var is_open: bool = bool(JavaScriptBridge.eval("window.CozyQR ? window.CozyQR.isOpen() : false"))
	if not is_open and _qr_poll_timer != null:
		_qr_poll_timer.stop()


func _on_show_link_qr_pressed() -> void:
	SoundManager.play_ui_tap()
	CloudSync.push_now()
	var code: String = SaveManager.friend_code
	var tok: String = SaveManager.edit_token
	var nm: String = SaveManager.display_name.strip_edges()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.CozyQR && window.CozyQR.showLinkQr(%s, %s, %s)" % [JSON.stringify(code), JSON.stringify(tok), JSON.stringify(nm)])
	else:
		DisplayServer.clipboard_set("COZYLINK:%s:%s" % [code, tok])
		if _link_status_lbl != null:
			_link_status_lbl.text = "Private link key copied! (QR opens on phone)"
			_link_status_lbl.add_theme_color_override("font_color", CozyUITheme.COL_WOOD_MUTED)
			_link_status_lbl.visible = true


func _on_scan_link_qr_pressed() -> void:
	SoundManager.play_ui_tap()
	if OS.has_feature("web"):
		if _link_status_lbl != null:
			_link_status_lbl.text = "Opening camera for Device Link QR…"
			_link_status_lbl.add_theme_color_override("font_color", CozyUITheme.COL_WOOD_MUTED)
			_link_status_lbl.visible = true
		JavaScriptBridge.eval("window.CozyQR && window.CozyQR.openLinkScanner()")
		if _qr_poll_timer != null:
			_qr_poll_timer.start()
	else:
		if _link_status_lbl != null:
			_link_status_lbl.text = "Camera QR scan works on phone/Web."
			_link_status_lbl.add_theme_color_override("font_color", CozyUITheme.COL_WOOD_MUTED)
			_link_status_lbl.visible = true


func _on_connect_link_pressed() -> void:
	if _link_input == null:
		return
	var raw: String = _link_input.text
	if _link_status_lbl != null:
		_link_status_lbl.text = "Connecting device…"
		_link_status_lbl.add_theme_color_override("font_color", CozyUITheme.COL_WOOD_MUTED)
		_link_status_lbl.visible = true
	SoundManager.play_ui_tap()
	CloudSync.link_device_from_string(raw)


func _on_device_link_result(ok: bool, msg: String) -> void:
	if _link_status_lbl != null:
		_link_status_lbl.text = msg
		_link_status_lbl.add_theme_color_override("font_color", CozyUITheme.COL_SAGE if ok else CozyUITheme.COL_DANGER)
		_link_status_lbl.visible = true
	if ok:
		SoundManager.play_upgrade()
		if _link_input != null:
			_link_input.text = ""
		if _name_input != null:
			_name_input.text = SaveManager.display_name
		_refresh_all()
		var tree: SceneTree = get_tree()
		if tree != null:
			tree.create_timer(1.1).timeout.connect(func() -> void:
				if _link_modal != null and _link_modal.visible:
					_link_modal.visible = false
				if visible:
					close_modal()
			)
	else:
		SoundManager.play_error()


func _on_add_friend_pressed() -> void:
	if _add_input == null:
		return
	var raw: String = _add_input.text
	if _add_status_lbl != null:
		_add_status_lbl.text = "Looking up homestead…"
		_add_status_lbl.add_theme_color_override("font_color", CozyUITheme.COL_WOOD_MUTED)
		_add_status_lbl.visible = true
	SoundManager.play_ui_tap()
	CloudSync.add_friend_by_code(raw)


func _on_sync_completed(ok: bool, msg: String) -> void:
	if _sync_lbl != null:
		_sync_lbl.text = msg
		_sync_lbl.add_theme_color_override("font_color", CozyUITheme.COL_SAGE if ok else CozyUITheme.COL_DANGER)


func _on_friends_refreshed(ok: bool) -> void:
	if visible:
		_refresh_all()
		if _sync_lbl != null:
			_sync_lbl.text = "Neighbors updated" if ok else "Offline — showing cached plots"


func _on_friend_lookup_result(ok: bool, _code: String, msg: String) -> void:
	if _add_status_lbl != null:
		_add_status_lbl.text = msg
		_add_status_lbl.add_theme_color_override("font_color", CozyUITheme.COL_SAGE if ok else CozyUITheme.COL_DANGER)
		_add_status_lbl.visible = true
	if ok:
		SoundManager.play_upgrade()
		if _add_input != null:
			_add_input.text = ""
		_refresh_all()
	else:
		SoundManager.play_error()
