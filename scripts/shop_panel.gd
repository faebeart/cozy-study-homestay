extends Control

signal closed()
signal coins_pressed()
signal item_place_requested(item_id: String)
signal item_bought(item_id: String, bundle_qty: int)
signal pet_adopted(pet_id: String)
signal pet_find_requested(pet_id: String)
signal pet_upgrade_requested(pet_id: String)
signal habitat_pet_buy_requested(pet_id: String)
signal habitat_pet_find_requested(pet_id: String)

const TOUCH_SCROLL_DEADZONE: float = 10.0

var _current_category: String = "all"
var _drawer: PanelContainer = null
var _coins_lbl: Label = null
var _tab_scroll: ScrollContainer = null
var _tabs_row: HBoxContainer = null
var _scroll: ScrollContainer = null
var _grid: GridContainer = null
var _tab_buttons: Dictionary = {}

var _touch_target: String = ""
var _touch_idx: int = -1
var _touch_start: Vector2 = Vector2.ZERO
var _touch_last: Vector2 = Vector2.ZERO
var _touch_dragging: bool = false
var _grid_scroll_f: float = 0.0
var _grid_vel: float = 0.0
var _tab_scroll_f: float = 0.0
var _tab_vel: float = 0.0
var _suppress_click_until_ms: int = 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_build_ui()
	SaveManager.coins_changed.connect(_on_data_changed_int)
	SaveManager.inventory_changed.connect(_on_data_changed)
	SaveManager.pets_changed.connect(_on_data_changed)


func _apply_safe_area_margins() -> void:
	if _drawer == null:
		return
	var insets: Dictionary = CozyUITheme.get_safe_area_insets(get_viewport())
	_drawer.offset_left = float(maxi(10, 8 + int(ceil(float(insets["left"])))))
	_drawer.offset_right = -float(maxi(10, 8 + int(ceil(float(insets["right"])))))
	_drawer.offset_bottom = -float(maxi(10, 10 + int(ceil(float(insets["bottom"])))))


func _build_ui() -> void:
	var backdrop: ColorRect = ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.16, 0.11, 0.07, 0.42)
	backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			hide_shop()
		elif ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed:
			hide_shop()
	)
	add_child(backdrop)

	_drawer = PanelContainer.new()
	_drawer.anchor_left = 0.0
	_drawer.anchor_right = 1.0
	_drawer.anchor_top = 0.25
	_drawer.anchor_bottom = 1.0
	_drawer.offset_left = 10.0
	_drawer.offset_right = -10.0
	_drawer.offset_top = 0.0
	_drawer.offset_bottom = -8.0
	CozyUITheme.style_card(_drawer, CozyUITheme.COL_CREAM, CozyUITheme.COL_WOOD_BORDER, 24, 14)
	add_child(_drawer)
	_apply_safe_area_margins()
	call_deferred("_apply_safe_area_margins")
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_apply_safe_area_margins):
		get_viewport().size_changed.connect(_apply_safe_area_margins)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_drawer.add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	vbox.add_child(header)

	header.add_child(CozyUITheme.make_icon_rect("shop", 24))
	var title: Label = CozyUITheme.make_label("Homestead Shop", 21, CozyUITheme.COL_WOOD_DARK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var c_data: Dictionary = CozyUITheme.make_icon_pill("coin", "3", Color("#FFF1C2"), CozyUITheme.COL_GOLD_DARK, 15, 18, 11, 5)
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
	header.add_child(c_pill)

	var close_btn: Button = Button.new()
	CozyUITheme.style_icon_button(close_btn, "close", CozyUITheme.COL_CREAM_DARK, Color("#E7D6B8"), CozyUITheme.COL_WOOD_BORDER, 44, 44, 19, 22)
	close_btn.pressed.connect(hide_shop)
	header.add_child(close_btn)

	# Scrollable horizontal tab bar so tabs fit comfortably on portrait phones!
	_tab_scroll = ScrollContainer.new()
	_tab_scroll.follow_focus = false
	_tab_scroll.scroll_deadzone = 1000
	_tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tab_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vbox.add_child(_tab_scroll)

	_tabs_row = HBoxContainer.new()
	_tabs_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs_row.add_theme_constant_override("separation", 6)
	_tab_scroll.add_child(_tabs_row)

	var tab_defs: Array = [
		["all", "All"],
		["buildings", "House"],
		["nature", "Garden"],
		["decor", "Decor"],
		["pets", "Pets"],
		["cars", "Cars"],
		["bag", "Bag"],
	]
	for td_var: Variant in tab_defs:
		var td: Array = td_var as Array
		var cat: String = str(td[0])
		var lbl: String = str(td[1])
		var btn: Button = Button.new()
		btn.text = lbl
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_select_category.bind(cat))
		_tabs_row.add_child(btn)
		_tab_buttons[cat] = btn
	_configure_touch_scroll_children(_tabs_row)

	_scroll = ScrollContainer.new()
	_scroll.follow_focus = false
	_scroll.scroll_deadzone = 1000
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_scroll)

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_scroll.add_child(_grid)

	_update_tab_styles()
	# Cards & thumbnails build lazily in open_shop() for faster startup!


func _process(delta: float) -> void:
	if not visible or _touch_dragging:
		return
	var friction: float = exp(-7.5 * delta)
	if _scroll != null and _grid != null and absf(_grid_vel) > 12.0:
		var max_v: float = maxf(0.0, _grid.size.y - _scroll.size.y)
		_grid_scroll_f += _grid_vel * delta
		if _grid_scroll_f <= 0.0:
			_grid_scroll_f = 0.0
			_grid_vel = 0.0
		elif _grid_scroll_f >= max_v:
			_grid_scroll_f = max_v
			_grid_vel = 0.0
		else:
			_grid_vel *= friction
		_scroll.scroll_vertical = roundi(_grid_scroll_f)
	elif absf(_grid_vel) > 0.0:
		_grid_vel = 0.0

	if _tab_scroll != null and _tabs_row != null and absf(_tab_vel) > 12.0:
		var max_h: float = maxf(0.0, _tabs_row.size.x - _tab_scroll.size.x)
		_tab_scroll_f += _tab_vel * delta
		if _tab_scroll_f <= 0.0:
			_tab_scroll_f = 0.0
			_tab_vel = 0.0
		elif _tab_scroll_f >= max_h:
			_tab_scroll_f = max_h
			_tab_vel = 0.0
		else:
			_tab_vel *= friction
		_tab_scroll.scroll_horizontal = roundi(_tab_scroll_f)
	elif absf(_tab_vel) > 0.0:
		_tab_vel = 0.0


func _input(event: InputEvent) -> void:
	if not visible:
		return

	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		if _was_just_swiping():
			get_viewport().set_input_as_handled()
		return

	if event is InputEventScreenTouch:
		var ev: InputEventScreenTouch = event as InputEventScreenTouch
		if ev.pressed:
			if _touch_idx == -1:
				var hit_grid: bool = false
				if _scroll != null and _scroll.get_global_rect().has_point(ev.position):
					var vbar: VScrollBar = _scroll.get_v_scroll_bar()
					var on_vbar: bool = vbar != null and vbar.visible and vbar.get_global_rect().has_point(ev.position)
					if not on_vbar:
						hit_grid = true
				if hit_grid:
					_touch_target = "grid"
					_touch_idx = ev.index
					_touch_start = ev.position
					_touch_last = ev.position
					_touch_dragging = false
					_grid_scroll_f = float(_scroll.scroll_vertical)
					_grid_vel = 0.0
				elif _tab_scroll != null and _tab_scroll.get_global_rect().has_point(ev.position):
					_touch_target = "tabs"
					_touch_idx = ev.index
					_touch_start = ev.position
					_touch_last = ev.position
					_touch_dragging = false
					_tab_scroll_f = float(_tab_scroll.scroll_horizontal)
					_tab_vel = 0.0
		elif ev.index == _touch_idx:
			if _touch_dragging:
				_suppress_click_until_ms = Time.get_ticks_msec() + 180
				get_viewport().set_input_as_handled()
			_touch_target = ""
			_touch_idx = -1
			_touch_dragging = false
		return

	if event is InputEventScreenDrag:
		var dev: InputEventScreenDrag = event as InputEventScreenDrag
		if dev.index != _touch_idx or _touch_target == "":
			return
		var delta: Vector2 = dev.position - _touch_last
		var total: Vector2 = dev.position - _touch_start
		if not _touch_dragging:
			var start_drag: bool = false
			if _touch_target == "grid":
				start_drag = absf(total.y) >= TOUCH_SCROLL_DEADZONE or total.length() >= TOUCH_SCROLL_DEADZONE
			elif _touch_target == "tabs":
				start_drag = absf(total.x) >= TOUCH_SCROLL_DEADZONE
			if start_drag:
				_touch_dragging = true
				if _touch_target == "grid" and _scroll != null:
					_grid_scroll_f = float(_scroll.scroll_vertical)
				elif _touch_target == "tabs" and _tab_scroll != null:
					_tab_scroll_f = float(_tab_scroll.scroll_horizontal)
				var fo: Control = get_viewport().gui_get_focus_owner()
				if fo != null:
					fo.release_focus()
		if _touch_dragging:
			var dt: float = maxf(get_process_delta_time(), 0.008)
			if _touch_target == "grid" and _scroll != null and _grid != null:
				var max_v: float = maxf(0.0, _grid.size.y - _scroll.size.y)
				_grid_scroll_f = clampf(_grid_scroll_f - delta.y, 0.0, max_v)
				_scroll.scroll_vertical = roundi(_grid_scroll_f)
				_grid_vel = clampf(lerpf(_grid_vel, -delta.y / dt, 0.45), -2200.0, 2200.0)
			elif _touch_target == "tabs" and _tab_scroll != null and _tabs_row != null:
				var max_h: float = maxf(0.0, _tabs_row.size.x - _tab_scroll.size.x)
				_tab_scroll_f = clampf(_tab_scroll_f - delta.x, 0.0, max_h)
				_tab_scroll.scroll_horizontal = roundi(_tab_scroll_f)
				_tab_vel = clampf(lerpf(_tab_vel, -delta.x / dt, 0.45), -2200.0, 2200.0)
			_touch_last = dev.position
			get_viewport().set_input_as_handled()


func _was_just_swiping() -> bool:
	return _touch_dragging or Time.get_ticks_msec() < _suppress_click_until_ms


func _clear_touch_state() -> void:
	_touch_target = ""
	_touch_idx = -1
	_touch_dragging = false
	_grid_vel = 0.0
	_tab_vel = 0.0


func _reset_grid_scroll() -> void:
	_clear_touch_state()
	_grid_scroll_f = 0.0
	if _scroll != null:
		_scroll.scroll_vertical = 0


func _configure_touch_scroll_children(node: Node) -> void:
	for child: Node in node.get_children():
		if child is BaseButton:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_PASS
		elif child is Control:
			(child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_configure_touch_scroll_children(child)


func open_shop(category: String = "all") -> void:
	_current_category = category
	_update_tab_styles()
	_rebuild_cards()
	_reset_grid_scroll()
	visible = true


func hide_shop() -> void:
	if visible:
		SoundManager.play_ui_close()
	_clear_touch_state()
	visible = false
	closed.emit()


func _select_category(cat: String) -> void:
	if _was_just_swiping():
		return
	SoundManager.play_ui_tap()
	_current_category = cat
	_update_tab_styles()
	_rebuild_cards()
	_reset_grid_scroll()


func _update_tab_styles() -> void:
	for cat_var: Variant in _tab_buttons.keys():
		var cat: String = str(cat_var)
		var btn: Button = _tab_buttons[cat] as Button
		btn.custom_minimum_size = Vector2(0, 38)
		if cat == _current_category:
			CozyUITheme.style_button(btn, CozyUITheme.COL_TERRACOTTA, CozyUITheme.COL_TERRACOTTA_HOVER, Color.WHITE, Color("#A84B28"), 12, 14, 13, 8)
		else:
			CozyUITheme.style_button(btn, CozyUITheme.COL_CREAM_DARK, Color("#EADAC0"), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 12, 14, 13, 8)


func _on_data_changed_int(_c: int) -> void:
	if visible:
		_rebuild_cards()


func _on_data_changed() -> void:
	if visible:
		_rebuild_cards()


func _rebuild_cards() -> void:
	if _coins_lbl != null:
		_coins_lbl.text = SaveManager.get_coins_display()
	if _grid == null:
		return
	for c: Node in _grid.get_children():
		c.queue_free()

	var cards_added: int = 0
	if _current_category == "bag":
		for id: String in ItemCatalog.get_all_item_ids():
			if SaveManager.get_inventory_count(id) > 0:
				_grid.add_child(_create_item_card(id))
				cards_added += 1
	else:
		var item_ids: Array[String] = ItemCatalog.get_items_by_category(_current_category)
		for item_id: String in item_ids:
			_grid.add_child(_create_item_card(item_id))
			cards_added += 1
		if _current_category == "pets" or _current_category == "all":
			for pet_id: String in ItemCatalog.PET_ORDER:
				_grid.add_child(_create_pet_card(pet_id))
				cards_added += 1

	if cards_added == 0:
		var empty_lbl: Label = CozyUITheme.make_label("Your bag is empty!\nBuy items to place them.", 14, CozyUITheme.COL_WOOD_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		empty_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_grid.add_child(empty_lbl)

	_configure_touch_scroll_children(_grid)


func _create_item_card(item_id: String) -> PanelContainer:
	var info: Dictionary = ItemCatalog.get_item(item_id)
	var item_name: String = str(info.get("name", item_id))
	var accent: Color = info.get("accent", CozyUITheme.COL_TERRACOTTA) as Color
	var fp: Vector2i = info.get("size", Vector2i(1, 1)) as Vector2i
	var cost: int = int(info.get("cost", 1))
	var bundle: int = int(info.get("bundle", 1))
	var desc: String = str(info.get("desc", ""))
	var req_lv: int = int(info.get("requires_house_lv", 0))
	var req_garage: bool = bool(info.get("requires_garage", false))
	var locked_house: bool = req_lv > 0 and SaveManager.get_max_house_level() < req_lv
	var locked_garage: bool = req_garage and not SaveManager.has_any_garage()
	var locked: bool = locked_house or locked_garage
	var owned: int = SaveManager.get_inventory_count(item_id)
	var can_afford: bool = SaveManager.INFINITE_COINS_TEST_MODE or SaveManager.coins >= cost

	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CozyUITheme.style_card(card, Color.WHITE, Color("#DFC9AA"), 16, 10)

	var cv: VBoxContainer = VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	card.add_child(cv)

	var badge: PanelContainer = PanelContainer.new()
	badge.add_theme_stylebox_override("panel", CozyUITheme.make_box(accent.lightened(0.74), accent.lightened(0.32), 12, 1, 8, 6, false))
	cv.add_child(badge)

	var badge_box: Control = Control.new()
	badge_box.custom_minimum_size = Vector2(0, 98)
	badge.add_child(badge_box)

	var thumb_rect: TextureRect = TextureRect.new()
	thumb_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	thumb_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb_rect.texture = ItemCatalog.load_item_thumb(item_id)
	if locked:
		thumb_rect.modulate = Color(0.55, 0.55, 0.55, 0.72)
	badge_box.add_child(thumb_rect)

	var sz_pill: PanelContainer = PanelContainer.new()
	sz_pill.anchor_left = 1.0
	sz_pill.anchor_right = 1.0
	sz_pill.offset_left = -40.0
	sz_pill.offset_right = 2.0
	sz_pill.offset_top = -2.0
	sz_pill.offset_bottom = 20.0
	sz_pill.add_theme_stylebox_override("panel", CozyUITheme.make_box(Color(1, 0.98, 0.93, 0.92), CozyUITheme.COL_WOOD_BORDER, 8, 1, 5, 1, false))
	sz_pill.add_child(CozyUITheme.make_label("%d×%d" % [fp.x, fp.y], 12, CozyUITheme.COL_WOOD_DARK, HORIZONTAL_ALIGNMENT_CENTER))
	badge_box.add_child(sz_pill)

	if owned > 0:
		var bag_pill: PanelContainer = PanelContainer.new()
		bag_pill.offset_left = -2.0
		bag_pill.offset_top = -2.0
		bag_pill.add_theme_stylebox_override("panel", CozyUITheme.make_box(CozyUITheme.COL_SAGE, Color("#3E7037"), 8, 1, 6, 1, false))
		bag_pill.add_child(CozyUITheme.make_label("×%d" % owned, 12, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER))
		badge_box.add_child(bag_pill)

	var name_lbl: Label = CozyUITheme.make_label(item_name, 14, CozyUITheme.COL_WOOD_DARK)
	name_lbl.clip_text = true
	cv.add_child(name_lbl)

	var desc_lbl: Label = CozyUITheme.make_label(desc, 12, CozyUITheme.COL_WOOD_MUTED)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(desc_lbl)

	var sp: Control = Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(sp)

	if locked:
		var lock_btn: Button = Button.new()
		lock_btn.text = "Place Unterstand" if locked_garage else ("House Lv.%d" % req_lv)
		lock_btn.disabled = true
		lock_btn.custom_minimum_size = Vector2(0, 40)
		CozyUITheme.style_button(lock_btn, CozyUITheme.COL_DISABLED, CozyUITheme.COL_DISABLED, CozyUITheme.COL_WOOD_MUTED, Color("#B5A998"), 12, 13, 8, 7)
		CozyUITheme.set_button_icon(lock_btn, "lock", 16)
		cv.add_child(lock_btn)
	elif owned > 0:
		var place_btn: Button = Button.new()
		place_btn.text = "Place (%d)" % owned
		place_btn.custom_minimum_size = Vector2(0, 42)
		CozyUITheme.style_button(place_btn, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 12, 14, 10, 7)
		place_btn.pressed.connect(func() -> void:
			if _was_just_swiping():
				return
			hide_shop()
			item_place_requested.emit(item_id)
		)
		cv.add_child(place_btn)

		var buy_more_btn: Button = Button.new()
		buy_more_btn.text = "+%d  ·  %d" % [bundle, cost]
		buy_more_btn.disabled = not can_afford
		buy_more_btn.custom_minimum_size = Vector2(0, 40)
		CozyUITheme.style_button(buy_more_btn, CozyUITheme.COL_CREAM_DARK, Color("#E9D6B5"), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_WOOD_BORDER, 12, 13, 10, 6)
		CozyUITheme.set_button_icon(buy_more_btn, "coin", 16)
		buy_more_btn.pressed.connect(func() -> void:
			if _was_just_swiping():
				return
			if SaveManager.buy_item_bundle(item_id):
				item_bought.emit(item_id, bundle)
		)
		cv.add_child(buy_more_btn)
	else:
		var buy_btn: Button = Button.new()
		if bundle > 1:
			buy_btn.text = ("Buy %dx · %d" if can_afford else "Need %d") % ([bundle, cost] if can_afford else [cost])
		else:
			buy_btn.text = ("Buy · %d" if can_afford else "Need %d") % [cost]
		buy_btn.disabled = not can_afford
		buy_btn.custom_minimum_size = Vector2(0, 42)
		CozyUITheme.style_button(buy_btn, CozyUITheme.COL_TERRACOTTA, CozyUITheme.COL_TERRACOTTA_HOVER, Color.WHITE, Color("#A84B28"), 12, 14, 10, 8)
		CozyUITheme.set_button_icon(buy_btn, "coin", 16)
		buy_btn.pressed.connect(func() -> void:
			if _was_just_swiping():
				return
			if SaveManager.buy_item_bundle(item_id):
				item_bought.emit(item_id, bundle)
				hide_shop()
				item_place_requested.emit(item_id)
		)
		cv.add_child(buy_btn)

	return card


func _create_pet_card(pet_id: String) -> PanelContainer:
	var info: Dictionary = ItemCatalog.get_pet(pet_id)
	var is_hab: bool = ItemCatalog.is_habitat_pet(pet_id)
	var host_item: String = str(info.get("per_habitat", ""))
	var hab_stats: Dictionary = SaveManager.count_habitats(host_item) if is_hab else {}
	var adopted: bool = SaveManager.has_pet(pet_id)
	var cur_lvl: int = SaveManager.get_pet_level(pet_id)
	var max_lvl: int = ItemCatalog.get_pet_max_level(pet_id)
	var lvl_info: Dictionary = ItemCatalog.get_pet_level_info(pet_id, cur_lvl if (adopted and not is_hab) else 1)
	var pet_name: String = str(lvl_info.get("name", info.get("name", pet_id)))
	if adopted and not is_hab and max_lvl > 1:
		pet_name = "%s · Lv.%d" % [pet_name, cur_lvl]
	var accent: Color = info.get("accent", CozyUITheme.COL_GOLD) as Color
	var cost: int = int(info.get("cost", 1))
	var desc: String = str(info.get("desc", lvl_info.get("desc", ""))) if is_hab else str(lvl_info.get("desc", info.get("desc", "")))
	var req_lv: int = int(info.get("requires_house_lv", 0))
	var req_dh: bool = bool(info.get("requires_dog_house", false))
	var req_gb: bool = bool(info.get("requires_garden_bed", false))
	var req_pond: bool = bool(info.get("requires_pond", false))
	var req_rc: bool = bool(info.get("requires_rabbit_cage", false))
	var has_house_lv: bool = req_lv <= 0 or SaveManager.get_max_house_level() >= req_lv
	var has_dh: bool = SaveManager.has_any_dog_house()
	var has_gb: bool = SaveManager.has_placed_item("garden_bed_lv1")
	var has_pond: bool = SaveManager.has_placed_item("cozy_pond")
	var has_rc: bool = SaveManager.has_placed_item("rabbit_cage")
	var unlocked: bool = has_house_lv and (not req_dh or has_dh) and (not req_gb or has_gb) and (not req_pond or has_pond) and (not req_rc or has_rc)
	var can_afford: bool = SaveManager.INFINITE_COINS_TEST_MODE or SaveManager.coins >= cost

	var card: PanelContainer = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	CozyUITheme.style_card(card, Color.WHITE, Color("#DFC9AA"), 16, 10)

	var cv: VBoxContainer = VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	card.add_child(cv)

	var badge: PanelContainer = PanelContainer.new()
	badge.add_theme_stylebox_override("panel", CozyUITheme.make_box(accent.lightened(0.76), accent.lightened(0.32), 12, 1, 8, 6, false))
	cv.add_child(badge)

	var badge_box: Control = Control.new()
	badge_box.custom_minimum_size = Vector2(0, 98)
	badge.add_child(badge_box)

	var thumb_rect: TextureRect = TextureRect.new()
	thumb_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	thumb_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb_rect.texture = ItemCatalog.load_pet_thumb(pet_id, cur_lvl if (adopted and not is_hab) else 1)
	if not unlocked and not adopted:
		thumb_rect.modulate = Color(0.55, 0.55, 0.55, 0.72)
	badge_box.add_child(thumb_rect)

	var tag_pill: PanelContainer = PanelContainer.new()
	tag_pill.anchor_left = 1.0
	tag_pill.anchor_right = 1.0
	tag_pill.offset_left = -46.0
	tag_pill.offset_right = 2.0
	tag_pill.offset_top = -2.0
	tag_pill.offset_bottom = 20.0
	tag_pill.add_theme_stylebox_override("panel", CozyUITheme.make_box(Color("#FFF1C2"), CozyUITheme.COL_GOLD_DARK, 8, 1, 5, 1, false))
	var tag_row: HBoxContainer = HBoxContainer.new()
	tag_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tag_row.add_theme_constant_override("separation", 3)
	tag_row.add_child(CozyUITheme.make_icon_rect("paw", 12))
	tag_row.add_child(CozyUITheme.make_label("PET", 10, CozyUITheme.COL_WOOD_DARK, HORIZONTAL_ALIGNMENT_CENTER))
	tag_pill.add_child(tag_row)
	badge_box.add_child(tag_pill)

	if is_hab and int(hab_stats.get("total", 0)) > 0:
		var occ_pill: PanelContainer = PanelContainer.new()
		occ_pill.offset_left = -2.0
		occ_pill.offset_top = -2.0
		occ_pill.add_theme_stylebox_override("panel", CozyUITheme.make_box(CozyUITheme.COL_SAGE, Color("#3E7037"), 8, 1, 6, 1, false))
		occ_pill.add_child(CozyUITheme.make_label("%d/%d" % [int(hab_stats["occupied"]), int(hab_stats["total"])], 11, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER))
		badge_box.add_child(occ_pill)

	var name_lbl: Label = CozyUITheme.make_label(pet_name, 14, CozyUITheme.COL_WOOD_DARK)
	name_lbl.clip_text = true
	cv.add_child(name_lbl)

	var desc_lbl: Label = CozyUITheme.make_label(desc, 12, CozyUITheme.COL_WOOD_MUTED)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(desc_lbl)

	var sp: Control = Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(sp)

	if is_hab:
		var total_h: int = int(hab_stats.get("total", 0))
		var empty_h: int = int(hab_stats.get("empty_uid", -1))
		if not has_house_lv:
			var lhv: Button = Button.new()
			lhv.text = "House Lv.%d" % req_lv
			lhv.disabled = true
			lhv.custom_minimum_size = Vector2(0, 40)
			CozyUITheme.style_button(lhv, CozyUITheme.COL_DISABLED, CozyUITheme.COL_DISABLED, CozyUITheme.COL_WOOD_MUTED, Color("#B5A998"), 12, 13, 8, 7)
			CozyUITheme.set_button_icon(lhv, "lock", 16)
			cv.add_child(lhv)
		elif total_h == 0:
			var lhb: Button = Button.new()
			if host_item == "cozy_pond":
				lhb.text = "Place Cozy Pond"
			elif host_item == "dog_house":
				lhb.text = "Place Dog House"
			else:
				lhb.text = "Place Garden Bed"
			lhb.disabled = true
			lhb.custom_minimum_size = Vector2(0, 40)
			CozyUITheme.style_button(lhb, CozyUITheme.COL_DISABLED, CozyUITheme.COL_DISABLED, CozyUITheme.COL_WOOD_MUTED, Color("#B5A998"), 12, 13, 8, 7)
			CozyUITheme.set_button_icon(lhb, "lock", 16)
			cv.add_child(lhb)
		elif empty_h >= 0:
			var add_hb: Button = Button.new()
			var place_lbl: String = "Add to Pond" if host_item == "cozy_pond" else ("Add to House" if host_item == "dog_house" else "Add to Bed")
			add_hb.text = ("%s · %d" % [place_lbl, cost]) if can_afford else ("Need %d" % cost)
			add_hb.disabled = not can_afford
			add_hb.custom_minimum_size = Vector2(0, 42)
			CozyUITheme.style_button(add_hb, CozyUITheme.COL_GOLD, CozyUITheme.COL_GOLD.lightened(0.08), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_GOLD_DARK, 12, 13, 10, 8)
			CozyUITheme.set_button_icon(add_hb, "coin", 16)
			add_hb.pressed.connect(func() -> void:
				if _was_just_swiping():
					return
				hide_shop()
				habitat_pet_buy_requested.emit(pet_id)
			)
			cv.add_child(add_hb)
		else:
			var full_hb: Button = Button.new()
			full_hb.text = "%d/%d Full · Find" % [int(hab_stats["occupied"]), total_h]
			full_hb.custom_minimum_size = Vector2(0, 40)
			CozyUITheme.style_button(full_hb, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 12, 13, 10, 7)
			CozyUITheme.set_button_icon(full_hb, "check", 16)
			full_hb.pressed.connect(func() -> void:
				if _was_just_swiping():
					return
				hide_shop()
				habitat_pet_find_requested.emit(pet_id)
			)
			cv.add_child(full_hb)
	elif adopted:
		if max_lvl > 1 and cur_lvl < max_lvl:
			var up_cost: int = int(lvl_info.get("upgrade_cost", 2))
			var can_up: bool = SaveManager.INFINITE_COINS_TEST_MODE or SaveManager.coins >= up_cost
			var up_btn: Button = Button.new()
			up_btn.text = ("Lv.%d · %d" if can_up else "Need %d") % ([cur_lvl + 1, up_cost] if can_up else [up_cost])
			up_btn.disabled = not can_up
			up_btn.custom_minimum_size = Vector2(0, 40)
			CozyUITheme.style_button(up_btn, CozyUITheme.COL_GOLD, CozyUITheme.COL_GOLD.lightened(0.08), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_GOLD_DARK, 12, 13, 8, 7)
			CozyUITheme.set_button_icon(up_btn, "arrow_up", 16)
			up_btn.pressed.connect(func() -> void:
				if _was_just_swiping():
					return
				hide_shop()
				pet_upgrade_requested.emit(pet_id)
			)
			cv.add_child(up_btn)

		var find_btn: Button = Button.new()
		find_btn.text = "MAX · Find" if (max_lvl > 1 and cur_lvl >= max_lvl) else "Find"
		find_btn.custom_minimum_size = Vector2(0, 40)
		CozyUITheme.style_button(find_btn, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 12, 13, 10, 7)
		CozyUITheme.set_button_icon(find_btn, "star" if (max_lvl > 1 and cur_lvl >= max_lvl) else "check", 16)
		find_btn.pressed.connect(func() -> void:
			if _was_just_swiping():
				return
			hide_shop()
			pet_find_requested.emit(pet_id)
		)
		cv.add_child(find_btn)
	elif not has_house_lv:
		var lbtn: Button = Button.new()
		lbtn.text = "House Lv.%d" % req_lv
		lbtn.disabled = true
		lbtn.custom_minimum_size = Vector2(0, 40)
		CozyUITheme.style_button(lbtn, CozyUITheme.COL_DISABLED, CozyUITheme.COL_DISABLED, CozyUITheme.COL_WOOD_MUTED, Color("#B5A998"), 12, 13, 8, 7)
		CozyUITheme.set_button_icon(lbtn, "lock", 16)
		cv.add_child(lbtn)
	elif req_dh and not has_dh:
		var dbtn: Button = Button.new()
		dbtn.text = "Place Dog House"
		dbtn.disabled = true
		dbtn.custom_minimum_size = Vector2(0, 40)
		CozyUITheme.style_button(dbtn, CozyUITheme.COL_DISABLED, CozyUITheme.COL_DISABLED, CozyUITheme.COL_WOOD_MUTED, Color("#B5A998"), 12, 13, 8, 7)
		CozyUITheme.set_button_icon(dbtn, "lock", 16)
		cv.add_child(dbtn)
	elif req_gb and not has_gb:
		var gbtn: Button = Button.new()
		gbtn.text = "Place Garden Bed"
		gbtn.disabled = true
		gbtn.custom_minimum_size = Vector2(0, 40)
		CozyUITheme.style_button(gbtn, CozyUITheme.COL_DISABLED, CozyUITheme.COL_DISABLED, CozyUITheme.COL_WOOD_MUTED, Color("#B5A998"), 12, 13, 8, 7)
		CozyUITheme.set_button_icon(gbtn, "lock", 16)
		cv.add_child(gbtn)
	elif req_rc and not has_rc:
		var rbtn: Button = Button.new()
		rbtn.text = "Place Rabbit Cage"
		rbtn.disabled = true
		rbtn.custom_minimum_size = Vector2(0, 40)
		CozyUITheme.style_button(rbtn, CozyUITheme.COL_DISABLED, CozyUITheme.COL_DISABLED, CozyUITheme.COL_WOOD_MUTED, Color("#B5A998"), 12, 13, 8, 7)
		CozyUITheme.set_button_icon(rbtn, "lock", 16)
		cv.add_child(rbtn)
	else:
		var adopt_btn: Button = Button.new()
		adopt_btn.text = ("Adopt · %d" if can_afford else "Need %d") % [cost]
		adopt_btn.disabled = not can_afford
		adopt_btn.custom_minimum_size = Vector2(0, 42)
		CozyUITheme.style_button(adopt_btn, CozyUITheme.COL_GOLD, CozyUITheme.COL_GOLD.lightened(0.08), CozyUITheme.COL_WOOD_DARK, CozyUITheme.COL_GOLD_DARK, 12, 14, 10, 8)
		CozyUITheme.set_button_icon(adopt_btn, "coin", 16)
		adopt_btn.pressed.connect(func() -> void:
			if _was_just_swiping():
				return
			if SaveManager.adopt_pet(pet_id):
				hide_shop()
				pet_adopted.emit(pet_id)
		)
		cv.add_child(adopt_btn)

	return card
