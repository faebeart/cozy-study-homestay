extends Control

signal closed()
signal coupon_redeemed(msg: String)

var _balance_lbl: Label = null
var _mode_lbl: Label = null
var _code_input: LineEdit = null
var _status_lbl: Label = null
var _disable_test_btn: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	SaveManager.coins_changed.connect(_on_coins_changed)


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

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(336, 0)
	CozyUITheme.style_card(card, CozyUITheme.COL_CREAM, CozyUITheme.COL_WOOD_BORDER, 26, 20)
	center.add_child(card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	# Header
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	vbox.add_child(header)

	header.add_child(CozyUITheme.make_icon_rect("coin", 24))
	var title: Label = CozyUITheme.make_label("Your Coins", 20, CozyUITheme.COL_WOOD_DARK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close_btn: Button = Button.new()
	close_btn.text = ""
	close_btn.custom_minimum_size = Vector2(36, 36)
	CozyUITheme.style_button(close_btn, CozyUITheme.COL_CREAM_DARK, Color("#E7D6B8"), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 18, 15, 6, 4)
	CozyUITheme.set_button_icon(close_btn, "close", 16)
	close_btn.pressed.connect(close_modal)
	header.add_child(close_btn)

	# Coin balance card
	var bal_card: PanelContainer = PanelContainer.new()
	bal_card.add_theme_stylebox_override("panel", CozyUITheme.make_box(Color("#FFF1C2"), CozyUITheme.COL_GOLD_DARK, 18, 2, 16, 14, false))
	vbox.add_child(bal_card)

	var bv: VBoxContainer = VBoxContainer.new()
	bv.add_theme_constant_override("separation", 4)
	bal_card.add_child(bv)

	var bal_row: HBoxContainer = HBoxContainer.new()
	bal_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bal_row.add_theme_constant_override("separation", 10)
	bv.add_child(bal_row)

	bal_row.add_child(CozyUITheme.make_icon_rect("coin", 34))
	_balance_lbl = CozyUITheme.make_label("3 Coins", 24, CozyUITheme.COL_GOLD_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	bal_row.add_child(_balance_lbl)

	_mode_lbl = CozyUITheme.make_label("Test Mode active (FAEBE)", 12, CozyUITheme.COL_TERRACOTTA, HORIZONTAL_ALIGNMENT_CENTER)
	_mode_lbl.visible = false
	bv.add_child(_mode_lbl)

	var earn_hint: Label = CozyUITheme.make_label("Study 20+ min to earn 1 coin per 20 min", 12, CozyUITheme.COL_WOOD_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	bv.add_child(earn_hint)

	# Divider label
	var sep: HSeparator = HSeparator.new()
	vbox.add_child(sep)

	# Coupon Code section
	vbox.add_child(CozyUITheme.make_label("Coupon Code", 14, CozyUITheme.COL_WOOD_DARK, HORIZONTAL_ALIGNMENT_LEFT))

	_code_input = LineEdit.new()
	_code_input.placeholder_text = "Enter code..."
	_code_input.custom_minimum_size = Vector2(0, 44)
	_code_input.clear_button_enabled = true
	_code_input.add_theme_stylebox_override("normal", CozyUITheme.make_box(Color.WHITE, CozyUITheme.COL_WOOD_BORDER, 12, 2, 12, 8, false))
	_code_input.add_theme_stylebox_override("focus", CozyUITheme.make_box(Color.WHITE, CozyUITheme.COL_GOLD_DARK, 12, 2, 12, 8, false))
	_code_input.add_theme_color_override("font_color", CozyUITheme.COL_WOOD_DARK)
	_code_input.add_theme_color_override("font_placeholder_color", CozyUITheme.COL_WOOD_MUTED)
	_code_input.add_theme_color_override("caret_color", CozyUITheme.COL_WOOD_DARK)
	_code_input.add_theme_font_size_override("font_size", 16)
	_code_input.text_submitted.connect(_on_code_submitted)
	vbox.add_child(_code_input)

	var redeem_btn: Button = Button.new()
	redeem_btn.text = "Redeem"
	redeem_btn.custom_minimum_size = Vector2(0, 44)
	CozyUITheme.style_button(redeem_btn, CozyUITheme.COL_TERRACOTTA, CozyUITheme.COL_TERRACOTTA_HOVER, Color.WHITE, Color("#A84B28"), 14, 15, 14, 8)
	redeem_btn.pressed.connect(_on_redeem_pressed)
	vbox.add_child(redeem_btn)

	_status_lbl = CozyUITheme.make_label("", 12, CozyUITheme.COL_SAGE, HORIZONTAL_ALIGNMENT_CENTER)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.visible = false
	vbox.add_child(_status_lbl)

	_disable_test_btn = Button.new()
	_disable_test_btn.text = "Deactivate Test Mode"
	_disable_test_btn.visible = false
	_disable_test_btn.custom_minimum_size = Vector2(0, 36)
	CozyUITheme.style_button(_disable_test_btn, CozyUITheme.COL_CREAM_DARK, Color("#EADAC0"), CozyUITheme.COL_WOOD_MUTED, CozyUITheme.COL_WOOD_BORDER, 12, 12, 10, 5)
	_disable_test_btn.pressed.connect(func() -> void:
		SaveManager.disable_test_mode()
		_refresh_view()
		_status_lbl.text = "Test mode turned off. Normal coins active."
		_status_lbl.add_theme_color_override("font_color", CozyUITheme.COL_WOOD_MUTED)
		_status_lbl.visible = true
	)
	vbox.add_child(_disable_test_btn)


func open_modal() -> void:
	if _code_input != null:
		_code_input.text = ""
	if _status_lbl != null:
		_status_lbl.text = ""
		_status_lbl.visible = false
	_refresh_view()
	visible = true


func close_modal() -> void:
	if visible:
		SoundManager.play_ui_close()
	visible = false
	closed.emit()


func _on_coins_changed(_c: int) -> void:
	if visible:
		_refresh_view()


func _refresh_view() -> void:
	if _balance_lbl == null:
		return
	if SaveManager.INFINITE_COINS_TEST_MODE:
		_balance_lbl.text = "Infinite Coins"
		if _mode_lbl != null:
			_mode_lbl.visible = true
		if _disable_test_btn != null:
			_disable_test_btn.visible = true
	else:
		var c: int = SaveManager.coins
		_balance_lbl.text = "%d %s" % [c, "Coin" if c == 1 else "Coins"]
		if _mode_lbl != null:
			_mode_lbl.visible = false
		if _disable_test_btn != null:
			_disable_test_btn.visible = false


func _on_code_submitted(_text: String) -> void:
	_on_redeem_pressed()


func _on_redeem_pressed() -> void:
	if _code_input == null or _status_lbl == null:
		return
	var res: Dictionary = SaveManager.redeem_coupon(_code_input.text)
	var ok: bool = bool(res.get("ok", false))
	var msg: String = str(res.get("msg", ""))
	_status_lbl.text = msg
	_status_lbl.add_theme_color_override("font_color", CozyUITheme.COL_SAGE if ok else CozyUITheme.COL_DANGER)
	_status_lbl.visible = true
	if ok:
		SoundManager.play_upgrade()
		_code_input.text = ""
		_refresh_view()
		coupon_redeemed.emit(msg)
	else:
		SoundManager.play_error()
