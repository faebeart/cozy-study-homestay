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

var _backdrop: ColorRect = null
var _fx_layer: Control = null
var _card: PanelContainer = null
var _emblem: TextureRect = null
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
var _bob_time: float = 0.0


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
	_card.custom_minimum_size = Vector2(332, 0)
	CozyUITheme.style_card(_card, CozyUITheme.COL_CREAM, CozyUITheme.COL_GOLD_DARK, 28, 22)
	center.add_child(_card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_card.add_child(vbox)

	var em_row: HBoxContainer = HBoxContainer.new()
	em_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(em_row)

	_emblem = CozyUITheme.make_icon_rect("star", 54)
	_emblem.pivot_offset = Vector2(27, 27)
	em_row.add_child(_emblem)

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
	_collect_btn.custom_minimum_size = Vector2(0, 50)
	CozyUITheme.style_button(_collect_btn, CozyUITheme.COL_SAGE, CozyUITheme.COL_SAGE_HOVER, Color.WHITE, Color("#407339"), 18, 16, 16, 10)
	CozyUITheme.set_button_icon(_collect_btn, "check", 18)
	_collect_btn.pressed.connect(_on_collect_pressed)
	vbox.add_child(_collect_btn)


func show_celebration(reward_coins: int, minutes: int) -> void:
	_closing = false
	_target_coins = max(0, reward_coins)
	_shown_coins = 0
	_count_timer = 0.0
	_bob_time = 0.0
	_counting = _target_coins > 0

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
	_card.pivot_offset = _card.size * 0.5 if _card.size.x > 10.0 else Vector2(166, 175)
	_card.scale = Vector2(0.45, 0.45)
	_card.modulate.a = 0.0

	var tw: Tween = create_tween().set_parallel(true)
	tw.tween_property(_backdrop, "color:a", 0.58, 0.25)
	tw.tween_property(_card, "modulate:a", 1.0, 0.22)
	tw.tween_property(_card, "scale", Vector2(1.06, 1.06), 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.chain().tween_property(_card, "scale", Vector2(1.0, 1.0), 0.14).set_ease(Tween.EASE_IN_OUT)

	_spawn_confetti_burst(34)


func _spawn_confetti_burst(count: int) -> void:
	_particles.clear()
	var vp: Vector2 = get_viewport_rect().size
	var origin: Vector2 = vp * 0.5
	for i: int in range(count):
		var ang: float = randf() * TAU
		var spd: float = randf_range(160.0, 460.0)
		var is_coin: bool = (i % 4 == 0 and _target_coins > 0)
		_particles.append({
			"pos": origin + Vector2(randf_range(-25.0, 25.0), randf_range(-25.0, 25.0)),
			"vel": Vector2(cos(ang) * spd, sin(ang) * spd - randf_range(140.0, 290.0)),
			"size": randf_range(9.0, 14.0) if is_coin else randf_range(7.0, 12.0),
			"rot": randf() * TAU,
			"vrot": randf_range(-8.0, 8.0),
			"life": 0.0,
			"max_life": randf_range(1.6, 2.5),
			"color": Color("#F6C445") if is_coin else CONFETTI_COLORS[i % CONFETTI_COLORS.size()],
			"is_coin": is_coin,
		})
	_fx_layer.queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_bob_time += delta
	if _emblem != null:
		_emblem.position.y = sin(_bob_time * 3.8) * 5.0
		_emblem.rotation = sin(_bob_time * 2.4) * 0.12

	if _counting:
		_count_timer += delta
		var step_dt: float = clampf(0.45 / maxf(float(_target_coins), 1.0), 0.08, 0.24)
		if _count_timer >= step_dt:
			_count_timer = 0.0
			_shown_coins += 1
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
	if not _particles.is_empty():
		_fx_layer.queue_redraw()
	elif _fx_layer != null:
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
	if _collect_btn != null:
		_collect_btn.disabled = true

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
