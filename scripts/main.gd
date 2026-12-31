extends Node3D

var _world: Node3D = null
var _timer: Node = null
var _ui_layer: CanvasLayer = null

var _start_screen: Control = null
var _shop_panel: Control = null
var _hud_root: Control = null
var _hud_margin: MarginContainer = null

var _coins_lbl: Label = null
var _streak_lbl: Label = null
var _sound_btn: Button = null
var _friends_btn: Button = null
var _night_btn: Button = null
var _bag_btn: Button = null
var _focus_btn: Button = null
var _focus_cancel_btn: Button = null
var _timer_modal: Control = null
var _celebration: Control = null
var _coin_modal: Control = null
var _friends_modal: Control = null
var _running_timer_bar: PanelContainer = null
var _running_timer_icon: TextureRect = null
var _running_time_lbl: Label = null
var _running_sub_lbl: Label = null
var _running_progress: ProgressBar = null
var _running_cancel_btn: Button = null
var _timer_pulse_time: float = 0.0

var _main_dock: HBoxContainer = null
var _showcase_bar: PanelContainer = null
var _place_bar: VBoxContainer = null
var _place_hint_lbl: Label = null
var _place_rotate_btn: Button = null
var _place_confirm_btn: Button = null

var _select_bar: PanelContainer = null
var _select_thumb: TextureRect = null
var _select_title_lbl: Label = null
var _select_upgrade_btn: Button = null
var _select_downgrade_btn: Button = null
var _select_park_btn: Button = null
var _select_color_row: HBoxContainer = null
var _select_color_btns: Dictionary = {}
var _select_max_lbl: Label = null
var _select_rotate_btn: Button = null
var _select_move_btn: Button = null
var _select_store_btn: Button = null
var _select_habitat_box: VBoxContainer = null

var _toast_panel: PanelContainer = null
var _toast_lbl: Label = null
var _toast_tween: Tween = null

var _active_placing_item: String = ""
var _selected_item_id: String = ""
var _selected_pet_id: String = ""


func _ready() -> void:
	_world = Node3D.new()
	_world.name = "HomesteadWorld"
	_world.set_script(load("res://scripts/homestead_world.gd"))
	add_child(_world)
	_world.placement_changed.connect(_on_placement_changed)
	_world.object_selected.connect(_on_object_selected)
	_world.selection_cleared.connect(_on_selection_cleared)
	_world.pet_tapped.connect(_on_pet_tapped)

	_timer = Node.new()
	_timer.name = "FocusTimer"
	_timer.set_script(load("res://scripts/focus_timer.gd"))
	add_child(_timer)
	_timer.tick.connect(_on_timer_tick)
	_timer.session_started.connect(_on_timer_started)
	_timer.session_completed.connect(_on_timer_completed)
	_timer.session_cancelled.connect(_on_timer_cancelled)

	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "UIRoot"
	add_child(_ui_layer)

	_build_hud()

	_shop_panel = Control.new()
	_shop_panel.name = "ShopPanel"
	_shop_panel.set_script(load("res://scripts/shop_panel.gd"))
	_ui_layer.add_child(_shop_panel)
	_shop_panel.item_place_requested.connect(_on_shop_place_requested)
	_shop_panel.item_bought.connect(_on_shop_item_bought)
	_shop_panel.pet_adopted.connect(_on_pet_adopted)
	_shop_panel.pet_find_requested.connect(_on_pet_find_requested)
	_shop_panel.pet_upgrade_requested.connect(_on_pet_upgrade_requested)
	_shop_panel.habitat_pet_buy_requested.connect(_on_habitat_pet_buy_requested)
	_shop_panel.habitat_pet_find_requested.connect(_on_habitat_pet_find_requested)
	_shop_panel.coins_pressed.connect(_open_coin_modal)

	_start_screen = Control.new()
	_start_screen.name = "StartScreen"
	_start_screen.set_script(load("res://scripts/start_screen.gd"))
	_ui_layer.add_child(_start_screen)
	_start_screen.enter_pressed.connect(_enter_homestead)
	_start_screen.start_focus_pressed.connect(_start_focus_from_menu)
	_start_screen.showcase_pressed.connect(_enter_showcase_map)
	_start_screen.coins_pressed.connect(_open_coin_modal)
	_start_screen.reset_confirmed.connect(_on_reset_garden)

	_timer_modal = Control.new()
	_timer_modal.name = "StudyTimerModal"
	_timer_modal.set_script(load("res://scripts/study_timer_modal.gd"))
	_ui_layer.add_child(_timer_modal)
	_timer_modal.start_requested.connect(_on_timer_modal_start_requested)

	_celebration = Control.new()
	_celebration.name = "StudyCelebration"
	_celebration.set_script(load("res://scripts/study_celebration.gd"))
	_ui_layer.add_child(_celebration)
	_celebration.collected.connect(_on_celebration_collected)

	_coin_modal = Control.new()
	_coin_modal.name = "CoinModal"
	_coin_modal.set_script(load("res://scripts/coin_modal.gd"))
	_ui_layer.add_child(_coin_modal)
	_coin_modal.coupon_redeemed.connect(_on_coupon_redeemed)

	_friends_modal = Control.new()
	_friends_modal.name = "FriendsModal"
	_friends_modal.set_script(load("res://scripts/friends_modal.gd"))
	_ui_layer.add_child(_friends_modal)
	_friends_modal.visit_requested.connect(func(code: String) -> void:
		if _world.showcase_mode:
			_exit_showcase_to_homestead()
		if not _world.focus_neighbor(code):
			_show_toast("Waiting for neighbor data…")
	)
	_friends_modal.visit_home_requested.connect(func() -> void:
		if _world.showcase_mode:
			_exit_showcase_to_homestead()
		_world.iso_camera.focus_world_point(Vector3.ZERO, 13.0)
	)

	SaveManager.coins_changed.connect(_on_coins_changed)
	SaveManager.inventory_changed.connect(_on_inventory_changed)
	SaveManager.stats_changed.connect(_refresh_hud_stats)
	SaveManager.audio_settings_changed.connect(_refresh_sound_button)
	CloudSync.friend_lookup_result.connect(_on_global_friend_lookup)

	_refresh_hud_stats()
	_show_start_screen()

	if OS.has_feature("web"):
		var invite_t: Timer = Timer.new()
		invite_t.one_shot = true
		invite_t.wait_time = 1.8
		add_child(invite_t)
		invite_t.timeout.connect(func() -> void:
			var invite_code: String = str(JavaScriptBridge.eval("window.CozyQR ? window.CozyQR.consumePendingCode() : ''"))
			if not invite_code.is_empty():
				_show_toast("Adding friend %s…" % invite_code)
				CloudSync.add_friend_by_code(invite_code)
			invite_t.queue_free()
		)
		invite_t.start()

	# Restore timer AFTER all signals & UI exist so expired sessions celebrate immediately!
	_timer.restore_from_save()
	if _timer.is_running():
		_sync_running_timer_ui(_timer.get_remaining_sec(), _timer.get_total_sec())
	elif bool(SaveManager.pending_celebration.get("pending", false)):
		_enter_homestead()
		_celebration.show_celebration(
			int(SaveManager.pending_celebration.get("reward_coins", 0)),
			int(SaveManager.pending_celebration.get("minutes", 0))
		)


func _process(delta: float) -> void:
	if _running_timer_bar != null and _running_timer_bar.visible and _running_timer_icon != null:
		_timer_pulse_time += delta
		var sc: float = 1.0 + sin(_timer_pulse_time * 3.8) * 0.08
		_running_timer_icon.scale = Vector2(sc, sc)


func _apply_safe_area_margins() -> void:
	if _hud_margin == null:
		return
	var insets: Dictionary = CozyUITheme.get_safe_area_insets(get_viewport())
	_hud_margin.add_theme_constant_override("margin_left", maxi(14, 10 + int(ceil(float(insets["left"])))))
	_hud_margin.add_theme_constant_override("margin_right", maxi(14, 10 + int(ceil(float(insets["right"])))))
	_hud_margin.add_theme_constant_override("margin_top", maxi(20, 12 + int(ceil(float(insets["top"])))))
	_hud_margin.add_theme_constant_override("margin_bottom", maxi(20, 14 + int(ceil(float(insets["bottom"])))))


func _build_hud() -> void:
	_hud_root = Control.new()
	_hud_root.name = "GameplayHUD"
	_hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_hud_root)

	_hud_margin = MarginContainer.new()
	_hud_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_hud_margin)
	_apply_safe_area_margins()
	call_deferred("_apply_safe_area_margins")
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_apply_safe_area_margins):
		get_viewport().size_changed.connect(_apply_safe_area_margins)

	var outer_v: VBoxContainer = VBoxContainer.new()
	outer_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_v.add_theme_constant_override("separation", 10)
	_hud_margin.add_child(outer_v)

	# --- TOP BAR ---
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_theme_constant_override("separation", 8)
	outer_v.add_child(top_bar)

	var c_data: Dictionary = CozyUITheme.make_icon_pill("coin", "3", Color("#FFF3CC"), CozyUITheme.COL_GOLD_DARK, 15, 18, 11, 5)
	_coins_lbl = c_data["label"] as Label
	var c_pill: PanelContainer = c_data["panel"] as PanelContainer
	c_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	c_pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for ch: Node in c_pill.get_children():
		if ch is Control:
			(ch as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	c_pill.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			_open_coin_modal()
		elif ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and ev.device != InputEvent.DEVICE_ID_EMULATION:
			_open_coin_modal()
	)
	top_bar.add_child(c_pill)

	var s_data: Dictionary = CozyUITheme.make_icon_pill("streak", "1d", Color("#FFE6D8"), CozyUITheme.COL_TERRACOTTA, 15, 18, 11, 5)
	_streak_lbl = s_data["label"] as Label
	top_bar.add_child(s_data["panel"] as PanelContainer)

	var top_sp: Control = Control.new()
	top_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(top_sp)

	_friends_btn = Button.new()
	_friends_btn.text = ""
	_friends_btn.custom_minimum_size = Vector2(48, 46)
	CozyUITheme.style_button(_friends_btn, CozyUITheme.COL_CREAM, CozyUITheme.COL_CREAM_DARK, CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 23, 16, 10, 6)
	CozyUITheme.set_button_icon(_friends_btn, "friends", 24)
	_friends_btn.pressed.connect(_open_friends_modal)
	top_bar.add_child(_friends_btn)

	_sound_btn = Button.new()
	_sound_btn.text = ""
	_sound_btn.custom_minimum_size = Vector2(48, 46)
	CozyUITheme.style_button(_sound_btn, CozyUITheme.COL_CREAM, CozyUITheme.COL_CREAM_DARK, CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 23, 16, 10, 6)
	CozyUITheme.set_button_icon(_sound_btn, "sound_on", 24)
	_sound_btn.pressed.connect(_on_sound_toggle_pressed)
	top_bar.add_child(_sound_btn)

	_night_btn = Button.new()
	_night_btn.text = ""
	_night_btn.custom_minimum_size = Vector2(48, 46)
	CozyUITheme.style_button(_night_btn, CozyUITheme.COL_CREAM, CozyUITheme.COL_CREAM_DARK, CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 23, 16, 10, 6)
	CozyUITheme.set_button_icon(_night_btn, "moon", 24)
	_night_btn.pressed.connect(_on_night_toggle_pressed)
	top_bar.add_child(_night_btn)

	var menu_btn: Button = Button.new()
	menu_btn.text = ""
	menu_btn.custom_minimum_size = Vector2(48, 46)
	CozyUITheme.style_button(menu_btn, CozyUITheme.COL_CREAM, CozyUITheme.COL_CREAM_DARK, CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 23, 16, 10, 6)
	CozyUITheme.set_button_icon(menu_btn, "home", 24)
	menu_btn.pressed.connect(_show_start_screen)
	top_bar.add_child(menu_btn)

	# --- FLOATING TOAST ---
	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.modulate.a = 0.0
	_toast_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	CozyUITheme.style_pill(_toast_panel, Color("#4A3222"), CozyUITheme.COL_GOLD, 16, 8)
	_toast_lbl = CozyUITheme.make_label("", 14, Color("#FFF8EB"), HORIZONTAL_ALIGNMENT_CENTER)
	_toast_panel.add_child(_toast_lbl)
	outer_v.add_child(_toast_panel)

	# --- MIDDLE SPACER ---
	var mid_sp: Control = Control.new()
	mid_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer_v.add_child(mid_sp)

	# --- PROMINENT RUNNING STUDY TIMER CARD ---
	_running_timer_bar = PanelContainer.new()
	_running_timer_bar.visible = false
	_running_timer_bar.custom_minimum_size = Vector2(0, 86)
	CozyUITheme.style_card(_running_timer_bar, Color("#FFF7E6"), CozyUITheme.COL_GOLD_DARK, 20, 12)
	outer_v.add_child(_running_timer_bar)

	var rt_v: VBoxContainer = VBoxContainer.new()
	rt_v.add_theme_constant_override("separation", 8)
	_running_timer_bar.add_child(rt_v)

	var rt_top: HBoxContainer = HBoxContainer.new()
	rt_top.alignment = BoxContainer.ALIGNMENT_CENTER
	rt_top.add_theme_constant_override("separation", 10)
	rt_v.add_child(rt_top)

	_running_timer_icon = CozyUITheme.make_icon_rect("timer", 30)
	_running_timer_icon.pivot_offset = Vector2(15, 15)
	rt_top.add_child(_running_timer_icon)

	var rt_text_v: VBoxContainer = VBoxContainer.new()
	rt_text_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt_text_v.add_theme_constant_override("separation", 1)
	rt_top.add_child(rt_text_v)

	_running_time_lbl = CozyUITheme.make_label("20:00", 28, CozyUITheme.COL_WOOD_DARK, HORIZONTAL_ALIGNMENT_LEFT)
	rt_text_v.add_child(_running_time_lbl)

	_running_sub_lbl = CozyUITheme.make_label("Studying · +1 Coin", 13, CozyUITheme.COL_GOLD_DARK, HORIZONTAL_ALIGNMENT_LEFT)
	rt_text_v.add_child(_running_sub_lbl)

	_running_cancel_btn = Button.new()
	_running_cancel_btn.text = "Stop"
	_running_cancel_btn.custom_minimum_size = Vector2(74, 42)
	CozyUITheme.style_button(_running_cancel_btn, CozyUITheme.COL_DANGER, CozyUITheme.COL_DANGER.lightened(0.08), Color.WHITE, Color("#8E312B"), 14, 14, 10, 6)
	CozyUITheme.set_button_icon(_running_cancel_btn, "close_white", 14)
	_running_cancel_btn.pressed.connect(func() -> void: _timer.cancel_session())
	rt_top.add_child(_running_cancel_btn)

	_running_progress = ProgressBar.new()
	_running_progress.custom_minimum_size = Vector2(0, 12)
	_running_progress.min_value = 0.0
	_running_progress.max_value = 100.0
	_running_progress.value = 0.0
	_running_progress.show_percentage = false
	_running_progress.add_theme_stylebox_override("background", CozyUITheme.make_box(CozyUITheme.COL_CREAM_DARK, Color("#D8C1A0"), 6, 1, 0, 0, false))
	_running_progress.add_theme_stylebox_override("fill", CozyUITheme.make_box(CozyUITheme.COL_SAGE, Color("#407339"), 6, 0, 0, 0, false))
	rt_v.add_child(_running_progress)

	# --- CONTEXTUAL SELECTION BAR ---
	_select_bar = PanelContainer.new()
	_select_bar.visible = false
	CozyUITheme.style_card(_select_bar, CozyUITheme.COL_CREAM, CozyUITheme.COL_GOLD_DARK, 20, 12)
	outer_v.add_child(_select_bar)

	var sv: VBoxContainer = VBoxContainer.new()
	sv.add_theme_constant_override("separation", 8)
	_select_bar.add_child(sv)

	var s_header: HBoxContainer = HBoxContainer.new()
	s_header.alignment = BoxContainer.ALIGNMENT_CENTER
	s_header.add_theme_constant_override("separation", 10)
	sv.add_child(s_header)

	_select_thumb = TextureRect.new()
	_select_thumb.custom_minimum_size = Vector2(46, 46)
	_select_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_select_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	s_header.add_child(_select_thumb)

	_select_title_lbl = CozyUITheme.make_label("Selected Item", 15, CozyUITheme.COL_WOOD_DARK, HORIZONTAL_ALIGNMENT_LEFT)
	_select_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s_header.add_child(_select_title_lbl)

	_select_max_lbl = CozyUITheme.make_label("MAX", 13, CozyUITheme.COL_GOLD_DARK, HORIZONTAL_ALIGNMENT_RIGHT)
	_select_max_lbl.visible = false
	s_header.add_child(_select_max_lbl)

	_select_upgrade_btn = Button.new()
	_select_upgrade_btn.text = "Upgrade Lv.2 · 2 Coins"
	_select_upgrade_btn.visible = false
	_select_upgrade_btn.custom_minimum_size = Vector2(0, 40)
	CozyUITheme.style_button(_select_upgrade_btn, CozyUITheme.COL_GOLD, CozyUITheme.COL_GOLD.lightened(0.1), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_GOLD_DARK, 12, 14, 12, 6)
	CozyUITheme.set_button_icon(_select_upgrade_btn, "arrow_up", 16)
	_select_upgrade_btn.pressed.connect(_on_upgrade_selected_pressed)
	sv.add_child(_select_upgrade_btn)

	_select_downgrade_btn = Button.new()
	_select_downgrade_btn.text = "Downgrade to Lv.1"
	_select_downgrade_btn.visible = false
	_select_downgrade_btn.custom_minimum_size = Vector2(0, 34)
	CozyUITheme.style_button(_select_downgrade_btn, CozyUITheme.COL_CREAM_DARK, Color("#E9D6B5"), CozyUITheme.COL_WOOD_MUTED, CozyUITheme.COL_WOOD_BORDER, 12, 12, 10, 4)
	CozyUITheme.set_button_icon(_select_downgrade_btn, "arrow_down", 15)
	_select_downgrade_btn.pressed.connect(_on_downgrade_selected_pressed)
	sv.add_child(_select_downgrade_btn)

	_select_park_btn = Button.new()
	_select_park_btn.text = "Slide Fully Inside"
	_select_park_btn.visible = false
	_select_park_btn.custom_minimum_size = Vector2(0, 38)
	CozyUITheme.style_button(_select_park_btn, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 12, 13, 10, 6)
	CozyUITheme.set_button_icon(_select_park_btn, "car", 18)
	_select_park_btn.pressed.connect(_on_toggle_park_pressed)
	sv.add_child(_select_park_btn)

	_select_color_row = HBoxContainer.new()
	_select_color_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_select_color_row.add_theme_constant_override("separation", 6)
	_select_color_row.visible = false
	sv.add_child(_select_color_row)

	_select_habitat_box = VBoxContainer.new()
	_select_habitat_box.add_theme_constant_override("separation", 6)
	_select_habitat_box.visible = false
	sv.add_child(_select_habitat_box)
	_select_color_row.add_child(CozyUITheme.make_icon_rect("palette", 20))
	for ck: String in ItemCatalog.HOUSE_PRIME_COLOR_ORDER:
		var cinfo: Dictionary = ItemCatalog.HOUSE_PRIME_COLORS[ck] as Dictionary
		var col: Color = cinfo["color"] as Color
		var cbtn: Button = Button.new()
		cbtn.text = ""
		cbtn.tooltip_text = str(cinfo["name"])
		cbtn.custom_minimum_size = Vector2(30, 30)
		CozyUITheme.style_button(cbtn, col, col.lightened(0.12), Color.WHITE, CozyUITheme.COL_WOOD_BORDER, 15, 12, 0, 0)
		cbtn.pressed.connect(_on_prime_color_pressed.bind(ck))
		_select_color_row.add_child(cbtn)
		_select_color_btns[ck] = cbtn

	var s_btns: HBoxContainer = HBoxContainer.new()
	s_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	s_btns.add_theme_constant_override("separation", 8)
	sv.add_child(s_btns)

	_select_move_btn = Button.new()
	_select_move_btn.text = "Move"
	_select_move_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CozyUITheme.style_button(_select_move_btn, CozyUITheme.COL_TERRACOTTA, CozyUITheme.COL_TERRACOTTA_HOVER, Color.WHITE, Color("#A84B28"), 12, 13, 10, 7)
	CozyUITheme.set_button_icon(_select_move_btn, "move", 16)
	_select_move_btn.pressed.connect(_on_move_selected_pressed)
	s_btns.add_child(_select_move_btn)

	_select_rotate_btn = Button.new()
	_select_rotate_btn.text = "Rotate"
	_select_rotate_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CozyUITheme.style_button(_select_rotate_btn, CozyUITheme.COL_CREAM_DARK, Color("#E9D6B5"), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 12, 13, 10, 7)
	CozyUITheme.set_button_icon(_select_rotate_btn, "rotate", 16)
	_select_rotate_btn.pressed.connect(_on_rotate_selected_pressed)
	s_btns.add_child(_select_rotate_btn)

	_select_store_btn = Button.new()
	_select_store_btn.text = "Store"
	_select_store_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CozyUITheme.style_button(_select_store_btn, CozyUITheme.COL_SLATE, CozyUITheme.COL_SLATE.lightened(0.08), Color.WHITE, Color("#566673"), 12, 13, 10, 7)
	CozyUITheme.set_button_icon(_select_store_btn, "store", 16)
	_select_store_btn.pressed.connect(_on_store_selected_pressed)
	s_btns.add_child(_select_store_btn)

	var sc_btn: Button = Button.new()
	sc_btn.text = ""
	sc_btn.custom_minimum_size = Vector2(38, 36)
	CozyUITheme.style_button(sc_btn, CozyUITheme.COL_CREAM_DARK, Color("#E9D6B5"), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 12, 14, 8, 7)
	CozyUITheme.set_button_icon(sc_btn, "close", 15)
	sc_btn.pressed.connect(func() -> void:
		SoundManager.play_ui_close()
		_selected_pet_id = ""
		_world.clear_selection()
	)
	s_btns.add_child(sc_btn)

	# --- CONTEXTUAL PLACEMENT BAR ---
	_place_bar = VBoxContainer.new()
	_place_bar.visible = false
	_place_bar.add_theme_constant_override("separation", 8)
	outer_v.add_child(_place_bar)

	var hint_pill: PanelContainer = PanelContainer.new()
	hint_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	CozyUITheme.style_pill(hint_pill, CozyUITheme.COL_CREAM, CozyUITheme.COL_WOOD_BORDER, 14, 6)
	_place_hint_lbl = CozyUITheme.make_label("Tap ground to position", 13, CozyUITheme.COL_WOOD_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	hint_pill.add_child(_place_hint_lbl)
	_place_bar.add_child(hint_pill)

	var p_btns: HBoxContainer = HBoxContainer.new()
	p_btns.add_theme_constant_override("separation", 10)
	_place_bar.add_child(p_btns)

	var cancel_btn: Button = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(0, 48)
	cancel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CozyUITheme.style_button(cancel_btn, CozyUITheme.COL_DANGER, CozyUITheme.COL_DANGER.lightened(0.08), Color.WHITE, Color("#8E312B"), 16, 15, 12, 8)
	CozyUITheme.set_button_icon(cancel_btn, "close_white", 16)
	cancel_btn.pressed.connect(_on_place_cancel_pressed)
	p_btns.add_child(cancel_btn)

	_place_rotate_btn = Button.new()
	_place_rotate_btn.text = "Rotate"
	_place_rotate_btn.custom_minimum_size = Vector2(0, 48)
	_place_rotate_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CozyUITheme.style_button(_place_rotate_btn, CozyUITheme.COL_CREAM, CozyUITheme.COL_CREAM_DARK, CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 16, 15, 12, 8)
	CozyUITheme.set_button_icon(_place_rotate_btn, "rotate", 18)
	_place_rotate_btn.pressed.connect(func() -> void:
		SoundManager.play_rotate()
		_world.rotate_ghost()
	)
	p_btns.add_child(_place_rotate_btn)

	_place_confirm_btn = Button.new()
	_place_confirm_btn.text = "Place"
	_place_confirm_btn.custom_minimum_size = Vector2(0, 48)
	_place_confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CozyUITheme.style_button(_place_confirm_btn, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 16, 15, 12, 8)
	CozyUITheme.set_button_icon(_place_confirm_btn, "check", 18)
	_place_confirm_btn.pressed.connect(_on_place_confirm_pressed)
	p_btns.add_child(_place_confirm_btn)

	# --- SHOWCASE MAP BOTTOM BAR ---
	_showcase_bar = PanelContainer.new()
	_showcase_bar.visible = false
	CozyUITheme.style_card(_showcase_bar, CozyUITheme.COL_CREAM, CozyUITheme.COL_GOLD_DARK, 20, 10)
	outer_v.add_child(_showcase_bar)

	var sh_row: HBoxContainer = HBoxContainer.new()
	sh_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sh_row.add_theme_constant_override("separation", 10)
	_showcase_bar.add_child(sh_row)

	sh_row.add_child(CozyUITheme.make_icon_rect("showcase", 20))
	var sh_lbl: Label = CozyUITheme.make_label("Showcase Map", 14, CozyUITheme.COL_WOOD_DARK)
	sh_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh_row.add_child(sh_lbl)

	var sh_back_btn: Button = Button.new()
	sh_back_btn.text = "My Homestead"
	sh_back_btn.custom_minimum_size = Vector2(0, 40)
	CozyUITheme.style_button(sh_back_btn, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 14, 13, 14, 6)
	CozyUITheme.set_button_icon(sh_back_btn, "home", 16)
	sh_back_btn.pressed.connect(_exit_showcase_to_homestead)
	sh_row.add_child(sh_back_btn)

	# --- MAIN BOTTOM DOCK ---
	_main_dock = HBoxContainer.new()
	_main_dock.add_theme_constant_override("separation", 8)
	outer_v.add_child(_main_dock)

	var shop_btn: Button = Button.new()
	shop_btn.text = "Shop"
	shop_btn.custom_minimum_size = Vector2(0, 52)
	shop_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CozyUITheme.style_button(shop_btn, CozyUITheme.COL_TERRACOTTA, CozyUITheme.COL_TERRACOTTA_HOVER, Color.WHITE, Color("#A84B28"), 18, 15, 8, 8)
	CozyUITheme.set_button_icon(shop_btn, "shop", 20)
	shop_btn.pressed.connect(func() -> void:
		if _timer_modal != null:
			_timer_modal.visible = false
		SoundManager.play_shop_open()
		_world.clear_selection()
		_shop_panel.open_shop("all")
	)
	_main_dock.add_child(shop_btn)

	_focus_btn = Button.new()
	_focus_btn.text = "Study Timer"
	_focus_btn.custom_minimum_size = Vector2(0, 52)
	_focus_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_focus_btn.size_flags_stretch_ratio = 1.25
	CozyUITheme.style_button(_focus_btn, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 18, 15, 8, 8)
	CozyUITheme.set_button_icon(_focus_btn, "timer", 20)
	_focus_btn.pressed.connect(_on_focus_button_pressed)
	_main_dock.add_child(_focus_btn)

	_focus_cancel_btn = Button.new()
	_focus_cancel_btn.text = ""
	_focus_cancel_btn.visible = false
	_focus_cancel_btn.custom_minimum_size = Vector2(44, 52)
	CozyUITheme.style_button(_focus_cancel_btn, CozyUITheme.COL_DANGER, CozyUITheme.COL_DANGER.lightened(0.08), Color.WHITE, Color("#8E312B"), 16, 15, 6, 8)
	CozyUITheme.set_button_icon(_focus_cancel_btn, "close_white", 16)
	_focus_cancel_btn.pressed.connect(func() -> void: _timer.cancel_session())
	_main_dock.add_child(_focus_cancel_btn)

	_bag_btn = Button.new()
	_bag_btn.text = "Bag"
	_bag_btn.custom_minimum_size = Vector2(0, 52)
	_bag_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CozyUITheme.style_button(_bag_btn, CozyUITheme.COL_CREAM, CozyUITheme.COL_CREAM_DARK, CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 18, 15, 8, 8)
	CozyUITheme.set_button_icon(_bag_btn, "bag", 20)
	_bag_btn.pressed.connect(func() -> void:
		if _timer_modal != null:
			_timer_modal.visible = false
		SoundManager.play_shop_open()
		_world.clear_selection()
		_shop_panel.open_shop("bag")
	)
	_main_dock.add_child(_bag_btn)


# ============================================================
# Screen switching
# ============================================================
func _show_start_screen() -> void:
	if _world.showcase_mode:
		_world.exit_showcase_map()
	if _showcase_bar != null:
		_showcase_bar.visible = false
	if _main_dock != null:
		_main_dock.visible = true
	_world.cancel_placement()
	_world.clear_selection()
	if _timer_modal != null:
		_timer_modal.visible = false
	if _friends_modal != null:
		_friends_modal.visible = false
	_shop_panel.visible = false
	_hud_root.visible = false
	_start_screen.refresh_stats()
	_start_screen.refresh_timer_status(_timer.is_running(), _timer.get_remaining_sec())
	_start_screen.visible = true
	_world.iso_camera.set_start_screen_mode(true)


func _enter_showcase_map() -> void:
	_start_screen.visible = false
	_hud_root.visible = true
	if _timer_modal != null:
		_timer_modal.visible = false
	if _friends_modal != null:
		_friends_modal.visible = false
	_shop_panel.visible = false
	_main_dock.visible = false
	_select_bar.visible = false
	_place_bar.visible = false
	_showcase_bar.visible = true
	_world.enter_showcase_map()
	_world.iso_camera.set_start_screen_mode(false)
	_world.iso_camera.focus_world_point(Vector3(0.0, 0.0, 0.0), 19.0)
	_refresh_hud_stats()
	_show_toast("Showcase Map! Pan, zoom & tap animals")


func _exit_showcase_to_homestead() -> void:
	_world.exit_showcase_map()
	_showcase_bar.visible = false
	_main_dock.visible = true
	_world.iso_camera.focus_world_point(Vector3(0.0, 0.0, 0.0), 13.0)
	_refresh_hud_stats()
	_show_toast("Back at your homestead!")


func _enter_homestead() -> void:
	_start_screen.visible = false
	_hud_root.visible = true
	_world.iso_camera.set_start_screen_mode(false)
	_refresh_hud_stats()


func _start_focus_from_menu() -> void:
	if _timer.is_running():
		_enter_homestead()
		return
	if _timer_modal != null:
		_timer_modal.open_picker(20)


func _on_timer_modal_start_requested(duration_sec: int, reward_coins: int) -> void:
	SoundManager.play_timer_start()
	if _start_screen != null and _start_screen.visible:
		_enter_homestead()
	_start_timer(duration_sec, reward_coins)


func _on_reset_garden() -> void:
	_timer.cancel_session()
	SaveManager.reset_save()
	_world.rebuild_from_save()
	_world.set_night_mode(false, true)
	_refresh_night_button()
	_start_screen.refresh_stats()
	_show_toast("Garden reset to starter cottage!")


func _on_sound_toggle_pressed() -> void:
	var new_enabled: bool = not SaveManager.sound_enabled
	SaveManager.set_sound_enabled(new_enabled)
	_refresh_sound_button()
	if new_enabled:
		SoundManager.play_ui_tap()
	_show_toast("Sound on!" if new_enabled else "Sound muted")


func _refresh_sound_button() -> void:
	if _sound_btn == null:
		return
	if SaveManager.sound_enabled:
		CozyUITheme.style_button(_sound_btn, CozyUITheme.COL_CREAM, CozyUITheme.COL_CREAM_DARK, CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 21, 16, 10, 6)
		CozyUITheme.set_button_icon(_sound_btn, "sound_on", 22)
	else:
		CozyUITheme.style_button(_sound_btn, CozyUITheme.COL_CREAM_DARK, Color("#E3D4B8"), CozyUITheme.COL_WOOD_MUTED, Color("#9B8976"), 21, 16, 10, 6)
		CozyUITheme.set_button_icon(_sound_btn, "sound_off", 22)


func _on_night_toggle_pressed() -> void:
	var new_night: bool = not SaveManager.is_night
	SoundManager.play_day_night(new_night)
	SaveManager.set_night_mode(new_night)
	_world.set_night_mode(new_night, false)
	_refresh_night_button()
	_show_toast("Cozy night mode!" if new_night else "Sunny morning!")


func _refresh_night_button() -> void:
	if _night_btn == null:
		return
	if SaveManager.is_night:
		_night_btn.text = ""
		CozyUITheme.style_button(_night_btn, Color("#24345C"), Color("#32477A"), Color("#FFE97A"), Color("#6C86C4"), 21, 16, 10, 6)
		CozyUITheme.set_button_icon(_night_btn, "sun", 22)
	else:
		_night_btn.text = ""
		CozyUITheme.style_button(_night_btn, CozyUITheme.COL_CREAM, CozyUITheme.COL_CREAM_DARK, CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 21, 16, 10, 6)
		CozyUITheme.set_button_icon(_night_btn, "moon", 22)


func _on_pet_adopted(pet_id: String) -> void:
	SoundManager.play_pet_sound(pet_id)
	var actor: Node3D = _world.spawn_pet(pet_id, true)
	var lvl_info: Dictionary = ItemCatalog.get_pet_level_info(pet_id, SaveManager.get_pet_level(pet_id))
	_show_toast("Welcome %s! %s" % [str(lvl_info.get("name", pet_id)), str(lvl_info.get("sound", ""))])
	if actor != null:
		var zoom: float = 7.6 if pet_id == "pet_snail" else 8.2
		_world.iso_camera.focus_world_point(actor.position, zoom)


func _on_pet_find_requested(pet_id: String) -> void:
	var pos_var: Variant = _world.get_pet_world_pos(pet_id)
	if pos_var != null:
		var zoom: float = 7.6 if pet_id == "pet_snail" else 9.0
		_world.iso_camera.focus_world_point(pos_var as Vector3, zoom)
	var lvl_info: Dictionary = ItemCatalog.get_pet_level_info(pet_id, SaveManager.get_pet_level(pet_id))
	_show_toast("%s: %s" % [str(lvl_info.get("name", pet_id)), str(lvl_info.get("sound", ""))])


func _on_pet_upgrade_requested(pet_id: String) -> void:
	var res: Dictionary = _world.upgrade_pet(pet_id)
	if bool(res.get("ok", false)):
		SoundManager.play_upgrade()
		var lvl: int = int(res.get("level", 2))
		var nm: String = str(res.get("name", pet_id))
		var pos_var: Variant = _world.get_pet_world_pos(pet_id)
		if pos_var != null:
			_world.iso_camera.focus_world_point(pos_var as Vector3, 7.6)
		if pet_id == "pet_snail" and lvl == 3:
			_show_toast("Upgraded to %s (Lv.3)!" % nm)
		else:
			_show_toast("Upgraded to %s (Lv.%d)!" % [nm, lvl])
	elif str(res.get("reason", "")) == "coins":
		SoundManager.play_error()
		_show_toast("Need %d coins to upgrade!" % int(res.get("cost", 1)))


func _on_habitat_pet_buy_requested(pet_id: String) -> void:
	var pinfo: Dictionary = ItemCatalog.get_pet(pet_id)
	var host_item: String = str(pinfo.get("per_habitat", ""))
	var empty_uid: int = _world.find_first_empty_habitat_uid(host_item)
	if empty_uid < 0:
		var hname: String = "Cozy Pond" if host_item == "cozy_pond" else ("Dog House" if host_item == "dog_house" else "Garden Bed")
		_show_toast("Place another %s first!" % hname)
		return
	var res: Dictionary = _world.add_inhabitant_to_host(empty_uid, pet_id)
	if bool(res.get("ok", false)):
		SoundManager.play_pet_sound(pet_id)
		_world.select_object(empty_uid)
		var actor: Node3D = _world.get_habitat_pet_actor(empty_uid)
		if actor != null:
			_world.iso_camera.focus_world_point(actor.position, 8.0 if host_item == "dog_house" else 7.6)
		_show_toast("Added %s! %s" % [str(res.get("name", pet_id)), str(res.get("sound", ""))])
	elif str(res.get("reason", "")) == "coins":
		SoundManager.play_error()
		_show_toast("Need %d coins!" % int(res.get("cost", 1)))
	elif str(res.get("reason", "")) == "house_lv":
		SoundManager.play_error()
		_show_toast("Upgrade Cottage to Lv.%d first!" % int(res.get("req_lv", 2)))


func _on_habitat_pet_find_requested(pet_id: String) -> void:
	var pinfo: Dictionary = ItemCatalog.get_pet(pet_id)
	var host_item: String = str(pinfo.get("per_habitat", ""))
	var occ_uid: int = _world.find_habitat_uid_with_pet(pet_id)
	if occ_uid < 0:
		occ_uid = _world.find_first_occupied_habitat_uid(host_item)
	if occ_uid >= 0:
		_world.select_object(occ_uid)
		var actor: Node3D = _world.get_habitat_pet_actor(occ_uid)
		if actor != null:
			_world.iso_camera.focus_world_point(actor.position, 8.2 if host_item == "dog_house" else 7.6)


func _on_pet_tapped(pet_id: String) -> void:
	SoundManager.play_pet_sound(pet_id)
	var is_hab: bool = ItemCatalog.is_habitat_pet(pet_id)
	var lvl: int = SaveManager.get_pet_level(pet_id)
	var max_lvl: int = ItemCatalog.get_pet_max_level(pet_id)
	var lvl_info: Dictionary = ItemCatalog.get_pet_level_info(pet_id, 1 if is_hab else lvl)
	_show_toast("%s: %s" % [str(lvl_info.get("name", pet_id)), str(lvl_info.get("sound", ""))])
	if is_hab:
		# Habitat pet taps select the host Garden Bed / Cozy Pond via homestead_world
		return
	if max_lvl > 1:
		_world.clear_selection()
		_selected_pet_id = pet_id
		_refresh_selection_ui()
		_select_bar.visible = true


# ============================================================
# Focus Timer handlers
# ============================================================
func _on_focus_button_pressed() -> void:
	if _timer.is_running():
		SoundManager.play_ui_tap()
		_show_toast("Stay focused! Timer is running.")
		return
	SoundManager.play_ui_tap()
	_world.clear_selection()
	if _timer_modal != null:
		_timer_modal.open_picker(20)


func _start_timer(duration_sec: int, reward_coins: int) -> void:
	if _timer_modal != null:
		_timer_modal.visible = false
	_timer.start_session(duration_sec, reward_coins)
	if reward_coins > 0:
		_show_toast("Focus started! +%d %s when done" % [reward_coins, "coin" if reward_coins == 1 else "coins"])
	else:
		_show_toast("Focus started! (20+ min earns coins)")


func _sync_running_timer_ui(remaining_sec: int, total_sec: int) -> void:
	var formatted: String = FocusTimerScript_format(remaining_sec)
	var reward: int = _timer.get_reward_coins()
	if _running_timer_bar != null:
		_running_timer_bar.visible = true
	if _running_time_lbl != null:
		_running_time_lbl.text = formatted
	if _running_sub_lbl != null:
		if reward > 0:
			_running_sub_lbl.text = "Studying · +%d %s" % [reward, "Coin" if reward == 1 else "Coins"]
			_running_sub_lbl.add_theme_color_override("font_color", CozyUITheme.COL_GOLD_DARK)
		else:
			_running_sub_lbl.text = "Studying · 0 Coins (<20m)"
			_running_sub_lbl.add_theme_color_override("font_color", CozyUITheme.COL_WOOD_MUTED)
	if _running_progress != null:
		var pct: float = 0.0
		if total_sec > 0:
			pct = clampf((float(total_sec - remaining_sec) / float(total_sec)) * 100.0, 0.0, 100.0)
		_running_progress.value = pct
	if _focus_btn != null:
		_focus_btn.visible = false
	if _focus_cancel_btn != null:
		_focus_cancel_btn.visible = false
	if _start_screen != null:
		_start_screen.refresh_timer_status(true, remaining_sec)


func _clear_running_timer_ui() -> void:
	if _running_timer_bar != null:
		_running_timer_bar.visible = false
	if _focus_btn != null:
		_focus_btn.visible = true
		_focus_btn.text = "Study Timer"
	if _focus_cancel_btn != null:
		_focus_cancel_btn.visible = false
	if _start_screen != null:
		_start_screen.refresh_timer_status(false, 0)


func _on_timer_started(duration_sec: int, _reward: int) -> void:
	_sync_running_timer_ui(duration_sec, duration_sec)


func _on_timer_tick(remaining_sec: int, total_sec: int) -> void:
	_sync_running_timer_ui(remaining_sec, total_sec)


func _on_timer_completed(reward_coins: int, mins: int) -> void:
	SoundManager.play_celebration()
	_clear_running_timer_ui()
	if _start_screen != null and _start_screen.visible:
		_enter_homestead()
	if _world != null:
		var pets_root: Node3D = _world.get("_pets_root") as Node3D
		if pets_root != null:
			for p: Node in pets_root.get_children():
				if p.has_method("trigger_happy_hop"):
					p.call("trigger_happy_hop")
	if _celebration != null:
		_celebration.show_celebration(reward_coins, mins)


func _on_celebration_collected() -> void:
	if _timer != null:
		_timer.clear_web_notification_title()
	SaveManager.clear_pending_celebration()
	_refresh_hud_stats()
	if _start_screen != null:
		_start_screen.refresh_stats()


func _on_timer_cancelled() -> void:
	SoundManager.play_ui_close()
	_clear_running_timer_ui()
	_show_toast("Focus session stopped")


func FocusTimerScript_format(sec: int) -> String:
	var s: int = max(0, sec)
	if s >= 3600:
		var hrs: int = floori(float(s) / 3600.0)
		var rem_m: int = floori(float(s % 3600) / 60.0)
		var rem_s: int = s % 60
		return "%d:%02d:%02d" % [hrs, rem_m, rem_s]
	var m: int = floori(float(s) / 60.0)
	var r: int = s % 60
	return "%02d:%02d" % [m, r]


# ============================================================
# Shop & Placement handlers
# ============================================================
func _on_shop_item_bought(item_id: String, bundle_qty: int) -> void:
	SoundManager.play_buy()
	var info: Dictionary = ItemCatalog.get_item(item_id)
	var item_name: String = str(info.get("name", item_id))
	_show_toast("Bought %d× %s!" % [bundle_qty, item_name])


func _on_shop_place_requested(item_id: String) -> void:
	if _timer_modal != null:
		_timer_modal.visible = false
	_active_placing_item = item_id
	_world.start_placing_new(item_id)
	_enter_placement_ui(false)


func _enter_placement_ui(is_moving: bool) -> void:
	_main_dock.visible = false
	_select_bar.visible = false
	_place_bar.visible = true
	var info: Dictionary = ItemCatalog.get_item(_active_placing_item)
	var item_name: String = str(info.get("name", _active_placing_item))
	var rotatable: bool = bool(info.get("rotatable", true))
	_place_rotate_btn.visible = rotatable
	if is_moving:
		_place_hint_lbl.text = "Tap ground or Garage to move · %s" % item_name if ItemCatalog.is_vehicle(_active_placing_item) else "Tap ground to move · %s" % item_name
	else:
		var left: int = SaveManager.get_inventory_count(_active_placing_item)
		_place_hint_lbl.text = "Tap Garage to park halfway in! (%d left)" % left if ItemCatalog.is_vehicle(_active_placing_item) else "Tap ground to place · %s (%d left)" % [item_name, left]


func _exit_placement_ui() -> void:
	_place_bar.visible = false
	_main_dock.visible = true
	_active_placing_item = ""


func _on_placement_changed(valid: bool, _gx: int, _gz: int) -> void:
	if _place_confirm_btn != null:
		_place_confirm_btn.disabled = not valid


func _on_place_cancel_pressed() -> void:
	SoundManager.play_ui_close()
	_world.cancel_placement()
	_exit_placement_ui()


func _on_place_confirm_pressed() -> void:
	var res: Dictionary = _world.confirm_placement()
	if not bool(res.get("ok", false)):
		SoundManager.play_error()
		return
	SoundManager.play_place()
	var item_id: String = str(res.get("item_id", ""))
	var info: Dictionary = ItemCatalog.get_item(item_id)
	var item_name: String = str(info.get("name", item_id))
	var remaining: int = int(res.get("remaining", 0))
	if str(res.get("mode", "")) == "move":
		_show_toast("Moved %s!" % item_name)
		_exit_placement_ui()
	else:
		if remaining > 0:
			_show_toast("Placed %s (%d left)" % [item_name, remaining])
			_place_hint_lbl.text = "Tap ground to place · %s (%d left)" % [item_name, remaining]
		else:
			_show_toast("Placed %s!" % item_name)
			_exit_placement_ui()


# ============================================================
# Selection handlers
# ============================================================
func _on_object_selected(_uid: int, item_id: String) -> void:
	if _timer_modal != null:
		_timer_modal.visible = false
	SoundManager.play_ui_tap()
	_selected_pet_id = ""
	_selected_item_id = item_id
	_refresh_selection_ui()
	_select_bar.visible = true


func _refresh_selection_ui() -> void:
	if not _selected_pet_id.is_empty():
		var p_lvl: int = SaveManager.get_pet_level(_selected_pet_id)
		var p_max: int = ItemCatalog.get_pet_max_level(_selected_pet_id)
		var p_info: Dictionary = ItemCatalog.get_pet_level_info(_selected_pet_id, p_lvl)
		if _select_thumb != null:
			_select_thumb.texture = ItemCatalog.load_pet_thumb(_selected_pet_id, p_lvl)
		_select_title_lbl.text = "%s · Lv.%d" % [str(p_info.get("name", _selected_pet_id)), p_lvl]
		_select_move_btn.visible = false
		_select_rotate_btn.visible = false
		_select_store_btn.visible = false
		_select_park_btn.visible = false
		_select_color_row.visible = false
		if _select_habitat_box != null:
			_select_habitat_box.visible = false
		if p_lvl < p_max:
			var n_info: Dictionary = ItemCatalog.get_pet_level_info(_selected_pet_id, p_lvl + 1)
			var up_cost: int = int(p_info.get("upgrade_cost", 2))
			var can_up: bool = SaveManager.INFINITE_COINS_TEST_MODE or SaveManager.coins >= up_cost
			_select_upgrade_btn.visible = true
			_select_max_lbl.visible = false
			_select_upgrade_btn.disabled = not can_up
			_select_upgrade_btn.text = ("Upgrade to Lv.%d (%s) · %d" % [p_lvl + 1, str(n_info.get("name", "")), up_cost]) if can_up else ("Upgrade Lv.%d · Need %d" % [p_lvl + 1, up_cost])
		else:
			_select_upgrade_btn.visible = false
			_select_max_lbl.visible = true
		if p_lvl > 1:
			var prev_p_info: Dictionary = ItemCatalog.get_pet_level_info(_selected_pet_id, p_lvl - 1)
			_select_downgrade_btn.visible = true
			_select_downgrade_btn.text = "Switch to Lv.%d (%s)" % [p_lvl - 1, str(prev_p_info.get("name", ""))]
		else:
			_select_downgrade_btn.visible = false
		return

	if _selected_item_id.is_empty():
		return
	var info: Dictionary = ItemCatalog.get_item(_selected_item_id)
	var fp: Vector2i = info.get("size", Vector2i(1, 1)) as Vector2i
	var lvl: int = int(info.get("level", 1))
	var next_id: String = str(info.get("upgrade_to", ""))
	var prev_id: String = str(info.get("downgrade_to", ""))
	if _select_thumb != null:
		_select_thumb.texture = ItemCatalog.load_item_thumb(_selected_item_id)
	_select_title_lbl.text = "%s · Lv.%d  (%d×%d)" % [str(info.get("name", _selected_item_id)), lvl, fp.x, fp.y]
	var is_parked: bool = _world.is_selected_parked_car()
	_select_move_btn.visible = true
	_select_store_btn.visible = true
	_select_rotate_btn.visible = bool(info.get("rotatable", true)) and not is_parked
	_select_park_btn.visible = is_parked
	if is_parked:
		var mode: String = _world.get_selected_park_mode()
		_select_park_btn.text = "Slide Fully Inside" if mode == "half" else "Park Halfway Out"

	if not next_id.is_empty() and ItemCatalog.has_item(next_id):
		var next_info: Dictionary = ItemCatalog.get_item(next_id)
		var next_lvl: int = int(next_info.get("level", lvl + 1))
		var up_cost: int = int(info.get("upgrade_cost", 1))
		var can_up: bool = SaveManager.INFINITE_COINS_TEST_MODE or SaveManager.coins >= up_cost
		_select_upgrade_btn.visible = true
		_select_max_lbl.visible = false
		_select_upgrade_btn.disabled = not can_up
		_select_upgrade_btn.text = ("Upgrade to Lv.%d (%s) · %d" % [next_lvl, str(next_info.get("name", "")), up_cost]) if can_up else ("Upgrade Lv.%d · Need %d" % [next_lvl, up_cost])
	else:
		_select_upgrade_btn.visible = false
		_select_max_lbl.visible = (lvl >= 3)

	if not prev_id.is_empty() and ItemCatalog.has_item(prev_id):
		var prev_info: Dictionary = ItemCatalog.get_item(prev_id)
		var prev_lvl: int = int(prev_info.get("level", lvl - 1))
		_select_downgrade_btn.visible = true
		_select_downgrade_btn.text = "Switch to Lv.%d (%s)" % [prev_lvl, str(prev_info.get("name", ""))]
	else:
		_select_downgrade_btn.visible = false

	var is_colorable: bool = ItemCatalog.is_color_editable(_selected_item_id)
	_select_color_row.visible = is_colorable
	if is_colorable:
		var active_ck: String = _world.get_selected_prime_color()
		for ck_var: Variant in _select_color_btns.keys():
			var ck: String = str(ck_var)
			var cbtn: Button = _select_color_btns[ck] as Button
			var col: Color = (ItemCatalog.HOUSE_PRIME_COLORS[ck] as Dictionary)["color"] as Color
			var bcol: Color = CozyUITheme.COL_WOOD_DARK if ck == active_ck else Color(1, 1, 1, 0.7)
			var bw: int = 3 if ck == active_ck else 2
			cbtn.add_theme_stylebox_override("normal", CozyUITheme.make_box(col, bcol, 15, bw, 0, 0, false))
			cbtn.add_theme_stylebox_override("hover", CozyUITheme.make_box(col.lightened(0.12), bcol, 15, bw, 0, 0, false))

	_refresh_habitat_box()


func _refresh_habitat_box() -> void:
	if _select_habitat_box == null:
		return
	for c: Node in _select_habitat_box.get_children():
		c.queue_free()
	var host_pet_id: String = _world.get_selected_host_pet_id()
	if host_pet_id.is_empty():
		_select_habitat_box.visible = false
		return
	_select_habitat_box.visible = true
	var host_uid: int = _world.get_selected_uid()
	var inh: Dictionary = _world.get_selected_inhabitant()
	var allowed_pets: Array[String] = ItemCatalog.get_habitat_pets_for_item(_selected_item_id)
	var pinfo: Dictionary = ItemCatalog.get_pet(host_pet_id)
	if inh.is_empty():
		if allowed_pets.size() > 1:
			_select_habitat_box.add_child(CozyUITheme.make_label("Add a Dog (1 per house):", 12, CozyUITheme.COL_WOOD_MUTED))
			var brow: HBoxContainer = HBoxContainer.new()
			brow.add_theme_constant_override("separation", 6)
			_select_habitat_box.add_child(brow)
			var short_names: Dictionary = {
				"pet_dog_corgi": "Corgi",
				"pet_dog_shiba": "Shiba",
				"pet_dog_spotted": "Patch",
			}
			for pid: String in allowed_pets:
				var di: Dictionary = ItemCatalog.get_pet(pid)
				var dcost: int = int(di.get("cost", 1))
				var req_lv: int = int(di.get("requires_house_lv", 0))
				var has_lv: bool = req_lv <= 0 or SaveManager.get_max_house_level() >= req_lv
				var can_buy_d: bool = has_lv and (SaveManager.INFINITE_COINS_TEST_MODE or SaveManager.coins >= dcost)
				var bbtn: Button = Button.new()
				bbtn.text = ("%s · %d" % [str(short_names.get(pid, "Dog")), dcost]) if has_lv else ("Lv.%d" % req_lv)
				bbtn.disabled = not can_buy_d
				bbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				bbtn.custom_minimum_size = Vector2(0, 36)
				CozyUITheme.style_button(bbtn, CozyUITheme.COL_GOLD, CozyUITheme.COL_GOLD.lightened(0.1), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_GOLD_DARK, 11, 12, 6, 5)
				CozyUITheme.set_button_icon(bbtn, "coin" if has_lv else "lock", 14)
				bbtn.pressed.connect(func() -> void:
					var res: Dictionary = _world.add_inhabitant_to_host(host_uid, pid)
					if bool(res.get("ok", false)):
						var actor: Node3D = _world.get_habitat_pet_actor(host_uid)
						if actor != null:
							_world.iso_camera.focus_world_point(actor.position, 8.2)
						_show_toast("Welcome %s! %s" % [str(res.get("name", pid)), str(res.get("sound", ""))])
						_refresh_selection_ui()
					elif str(res.get("reason", "")) == "coins":
						_show_toast("Need %d coins!" % int(res.get("cost", 1)))
				)
				brow.add_child(bbtn)
		else:
			var cost: int = int(pinfo.get("cost", 1))
			var can_buy: bool = SaveManager.INFINITE_COINS_TEST_MODE or SaveManager.coins >= cost
			var short_nm: String = "Fish" if host_pet_id == "pet_fish" else "Snail"
			var add_btn: Button = Button.new()
			add_btn.text = ("Add %s · %d" % [short_nm, cost]) if can_buy else ("Need %d coins" % cost)
			add_btn.disabled = not can_buy
			add_btn.custom_minimum_size = Vector2(0, 40)
			CozyUITheme.style_button(add_btn, CozyUITheme.COL_GOLD, CozyUITheme.COL_GOLD.lightened(0.1), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_GOLD_DARK, 12, 14, 12, 6)
			CozyUITheme.set_button_icon(add_btn, "coin", 16)
			add_btn.pressed.connect(func() -> void:
				var res: Dictionary = _world.add_inhabitant_to_host(host_uid, host_pet_id)
				if bool(res.get("ok", false)):
					var actor: Node3D = _world.get_habitat_pet_actor(host_uid)
					if actor != null:
						_world.iso_camera.focus_world_point(actor.position, 7.6)
					_show_toast("Added %s! %s" % [str(res.get("name", host_pet_id)), str(res.get("sound", ""))])
					_refresh_selection_ui()
				elif str(res.get("reason", "")) == "coins":
					_show_toast("Need %d coins!" % int(res.get("cost", 1)))
			)
			_select_habitat_box.add_child(add_btn)
	else:
		var ipid: String = str(inh.get("pet_id", host_pet_id))
		var ilvl: int = int(inh.get("level", 1))
		var imax: int = ItemCatalog.get_pet_max_level(ipid)
		var ilinfo: Dictionary = ItemCatalog.get_pet_level_info(ipid, ilvl)

		var hrow: HBoxContainer = HBoxContainer.new()
		hrow.alignment = BoxContainer.ALIGNMENT_CENTER
		hrow.add_theme_constant_override("separation", 8)
		_select_habitat_box.add_child(hrow)

		var ithumb: TextureRect = TextureRect.new()
		ithumb.custom_minimum_size = Vector2(36, 36)
		ithumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ithumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ithumb.texture = ItemCatalog.load_pet_thumb(ipid, ilvl)
		hrow.add_child(ithumb)

		var lbl_txt: String = str(ilinfo.get("name", ipid)) if imax == 1 else ("%s · Lv.%d" % [str(ilinfo.get("name", ipid)), ilvl])
		var ilbl: Label = CozyUITheme.make_label(lbl_txt, 14, CozyUITheme.COL_WOOD_DARK)
		ilbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hrow.add_child(ilbl)

		if imax == 1:
			var find_p: Button = Button.new()
			find_p.text = "Find"
			find_p.custom_minimum_size = Vector2(0, 32)
			CozyUITheme.style_button(find_p, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 10, 12, 10, 4)
			CozyUITheme.set_button_icon(find_p, "paw", 14)
			find_p.pressed.connect(func() -> void:
				var factor: Node3D = _world.get_habitat_pet_actor(host_uid)
				if factor != null:
					factor.trigger_happy_hop()
					_world.iso_camera.focus_world_point(factor.position, 8.2)
					_show_toast("%s: %s" % [str(ilinfo.get("name", ipid)), str(ilinfo.get("sound", ""))])
			)
			hrow.add_child(find_p)
		elif ilvl >= imax:
			var mbadge: Label = CozyUITheme.make_label("MAX", 12, CozyUITheme.COL_GOLD_DARK, HORIZONTAL_ALIGNMENT_RIGHT)
			hrow.add_child(mbadge)

		if ilvl < imax:
			var ninfo: Dictionary = ItemCatalog.get_pet_level_info(ipid, ilvl + 1)
			var up_cost: int = int(ilinfo.get("upgrade_cost", 2))
			var can_up: bool = SaveManager.INFINITE_COINS_TEST_MODE or SaveManager.coins >= up_cost
			var up_btn: Button = Button.new()
			up_btn.text = ("Upgrade to Lv.%d (%s) · %d" % [ilvl + 1, str(ninfo.get("name", "")), up_cost]) if can_up else ("Upgrade Lv.%d · Need %d" % [ilvl + 1, up_cost])
			up_btn.disabled = not can_up
			up_btn.custom_minimum_size = Vector2(0, 38)
			CozyUITheme.style_button(up_btn, CozyUITheme.COL_GOLD, CozyUITheme.COL_GOLD.lightened(0.1), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_GOLD_DARK, 12, 13, 10, 5)
			CozyUITheme.set_button_icon(up_btn, "arrow_up", 15)
			up_btn.pressed.connect(func() -> void:
				var ures: Dictionary = _world.upgrade_habitat_pet(host_uid)
				if bool(ures.get("ok", false)):
					var unm: String = str(ures.get("name", ipid))
					var ul: int = int(ures.get("level", ilvl + 1))
					var uactor: Node3D = _world.get_habitat_pet_actor(host_uid)
					if uactor != null:
						_world.iso_camera.focus_world_point(uactor.position, 7.6)
					_show_toast("Upgraded to %s (Lv.%d)!" % [unm, ul])
					_refresh_selection_ui()
				elif str(ures.get("reason", "")) == "coins":
					_show_toast("Need %d coins to upgrade!" % int(ures.get("cost", 1)))
			)
			_select_habitat_box.add_child(up_btn)

		if ilvl > 1:
			var p_info_d: Dictionary = ItemCatalog.get_pet_level_info(ipid, ilvl - 1)
			var dn_btn: Button = Button.new()
			dn_btn.text = "Switch to Lv.%d (%s)" % [ilvl - 1, str(p_info_d.get("name", ""))]
			dn_btn.custom_minimum_size = Vector2(0, 34)
			CozyUITheme.style_button(dn_btn, CozyUITheme.COL_CREAM_DARK, Color("#E9D6B5"), CozyUITheme.COL_WOOD_MUTED, CozyUITheme.COL_WOOD_BORDER, 12, 12, 10, 4)
			CozyUITheme.set_button_icon(dn_btn, "arrow_down", 14)
			dn_btn.pressed.connect(func() -> void:
				var dres: Dictionary = _world.downgrade_habitat_pet(host_uid)
				if bool(dres.get("ok", false)):
					_show_toast("Switched to %s (Lv.%d)!" % [str(dres.get("name", ipid)), int(dres.get("level", ilvl - 1))])
					_refresh_selection_ui()
			)
			_select_habitat_box.add_child(dn_btn)


func _on_prime_color_pressed(color_key: String) -> void:
	if _world.set_selected_prime_color(color_key):
		SoundManager.play_paint()
		var cname: String = str((ItemCatalog.HOUSE_PRIME_COLORS[color_key] as Dictionary)["name"])
		_show_toast("Roof painted %s!" % cname)
		_refresh_selection_ui()


func _on_downgrade_selected_pressed() -> void:
	if not _selected_pet_id.is_empty():
		var pres: Dictionary = _world.downgrade_pet(_selected_pet_id)
		if bool(pres.get("ok", false)):
			SoundManager.play_ui_close()
			_show_toast("Switched to %s (Lv.%d)!" % [str(pres.get("name", _selected_pet_id)), int(pres.get("level", 1))])
			_refresh_selection_ui()
		return
	var res: Dictionary = _world.downgrade_selected()
	if bool(res.get("ok", false)):
		SoundManager.play_ui_close()
		var new_id: String = str(res.get("new_item_id", ""))
		var new_info: Dictionary = ItemCatalog.get_item(new_id)
		_show_toast("Switched to %s (Lv.%d)!" % [str(new_info.get("name", new_id)), int(res.get("level", 1))])


func _on_toggle_park_pressed() -> void:
	var mode: String = _world.toggle_selected_park_mode()
	if mode == "in":
		SoundManager.play_place()
		_show_toast("Pulled fully inside garage!")
	elif mode == "half":
		SoundManager.play_place()
		_show_toast("Parked halfway in!")
	_refresh_selection_ui()


func _on_upgrade_selected_pressed() -> void:
	if not _selected_pet_id.is_empty():
		_on_pet_upgrade_requested(_selected_pet_id)
		_refresh_selection_ui()
		return
	var res: Dictionary = _world.upgrade_selected()
	if bool(res.get("ok", false)):
		SoundManager.play_upgrade()
		var new_id: String = str(res.get("new_item_id", ""))
		var new_info: Dictionary = ItemCatalog.get_item(new_id)
		var lvl: int = int(res.get("level", 2))
		if lvl == 2 and new_id == "cottage_lv2":
			_show_toast("Lv.2 Cottage! Cat & Dog House unlocked in Pets")
		elif new_id == "dog_house_lv2":
			_show_toast("Upgraded to Modern Dog House (Lv.2)!")
		elif new_id == "dog_house_lv3":
			_show_toast("Upgraded to Dog Castle (Lv.3)!")
		else:
			_show_toast("Upgraded to %s (Lv.%d)!" % [str(new_info.get("name", new_id)), lvl])
	elif str(res.get("reason", "")) == "coins":
		SoundManager.play_error()
		_show_toast("Need %d coins to upgrade!" % int(res.get("cost", 1)))


func _on_selection_cleared() -> void:
	_selected_item_id = ""
	_selected_pet_id = ""
	if _select_bar != null:
		_select_bar.visible = false


func _on_move_selected_pressed() -> void:
	SoundManager.play_ui_tap()
	_active_placing_item = _selected_item_id
	_world.start_moving_selected()
	_enter_placement_ui(true)


func _on_rotate_selected_pressed() -> void:
	if not _world.rotate_selected():
		SoundManager.play_error()
		_show_toast("Not enough space to rotate here!")
	else:
		SoundManager.play_rotate()


func _on_store_selected_pressed() -> void:
	var item_id: String = _world.store_selected()
	if not item_id.is_empty():
		SoundManager.play_store()
		var info: Dictionary = ItemCatalog.get_item(item_id)
		_show_toast("Stored %s in Bag" % str(info.get("name", item_id)))


# ============================================================
# Stats & Toast
# ============================================================
func _open_coin_modal() -> void:
	SoundManager.play_ui_tap()
	if _coin_modal != null:
		_coin_modal.open_modal()


func _open_friends_modal() -> void:
	SoundManager.play_ui_tap()
	if _friends_modal != null:
		_friends_modal.open_modal()


func _on_coupon_redeemed(msg: String) -> void:
	SoundManager.play_upgrade()
	_refresh_hud_stats()
	if _start_screen != null:
		_start_screen.refresh_stats()
	if _shop_panel != null and _shop_panel.visible:
		_shop_panel.call("_rebuild_cards")
	if _select_bar != null and _select_bar.visible:
		_refresh_selection_ui()
	_show_toast(msg)


func _on_coins_changed(_c: int) -> void:
	_refresh_hud_stats()
	if _select_bar != null and _select_bar.visible:
		_refresh_selection_ui()


func _on_inventory_changed() -> void:
	_refresh_hud_stats()


func _on_global_friend_lookup(ok: bool, code: String, msg: String) -> void:
	if _friends_modal != null and _friends_modal.visible:
		return
	_show_toast(msg)
	if ok:
		SoundManager.play_upgrade()
		if _world != null and not _world.showcase_mode:
			_world.focus_neighbor(code)
	else:
		SoundManager.play_error()


func _refresh_hud_stats() -> void:
	if _coins_lbl != null:
		_coins_lbl.text = SaveManager.get_coins_display()
	if _streak_lbl != null:
		_streak_lbl.text = "%dd" % SaveManager.streak_days
	if _bag_btn != null:
		var bag_count: int = SaveManager.get_total_bag_count()
		_bag_btn.text = "Bag (%d)" % bag_count if bag_count > 0 else "Bag"
	_refresh_sound_button()
	_refresh_night_button()


func _show_toast(msg: String) -> void:
	if _toast_panel == null or _toast_lbl == null:
		return
	_toast_lbl.text = msg
	_toast_panel.visible = true
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_panel.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast_panel, "modulate:a", 1.0, 0.16)
	_toast_tween.tween_interval(1.9)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.35)
	_toast_tween.tween_callback(func() -> void: _toast_panel.visible = false)
