class_name CozyUITheme
extends RefCounted

const COL_CREAM: Color = Color("#FFF8EB")
const COL_CREAM_DARK: Color = Color("#F5E8D0")
const COL_WOOD_BORDER: Color = Color("#B07D52")
const COL_WOOD_DARK: Color = Color("#4A3222")
const COL_WOOD_MUTED: Color = Color("#7E614B")
const COL_TERRACOTTA: Color = Color("#D96B43")
const COL_TERRACOTTA_HOVER: Color = Color("#E57B54")
const COL_SAGE: Color = Color("#5E9E56")
const COL_SAGE_HOVER: Color = Color("#6CB064")
const COL_GOLD: Color = Color("#F2C14E")
const COL_GOLD_DARK: Color = Color("#C99626")
const COL_SLATE: Color = Color("#7A8B99")
const COL_DANGER: Color = Color("#C95149")
const COL_DISABLED: Color = Color("#CFC4B4")

static var _icon_cache: Dictionary = {}


static func load_icon(icon_name: String) -> Texture2D:
	if _icon_cache.has(icon_name):
		return _icon_cache[icon_name] as Texture2D
	var path: String = "res://assets/ui/%s.svg" % icon_name
	var res: Resource = ResourceLoader.load(path)
	if res is Texture2D:
		_icon_cache[icon_name] = res
		return res as Texture2D
	return null


static func make_icon_rect(icon_name: String, size_px: int = 18) -> TextureRect:
	var tr_icon: TextureRect = TextureRect.new()
	tr_icon.custom_minimum_size = Vector2(float(size_px), float(size_px))
	tr_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_icon.texture = load_icon(icon_name)
	return tr_icon


static func set_button_icon(btn: Button, icon_name: String, size_px: int = 18) -> void:
	btn.icon = load_icon(icon_name)
	btn.expand_icon = true
	btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	if btn.text.is_empty():
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.add_theme_constant_override("h_separation", 0)
	else:
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.add_theme_constant_override("h_separation", 7)
	btn.add_theme_constant_override("icon_max_width", size_px)


static func style_icon_button(btn: Button, icon_name: String, bg: Color, hover: Color, border: Color, width_px: int = 44, height_px: int = 44, icon_px: int = 20, radius: int = -1, text_col: Color = COL_WOOD_DARK) -> void:
	btn.text = ""
	btn.custom_minimum_size = Vector2(float(width_px), float(height_px))
	var pad_h: int = maxi(2, floori(float(width_px - icon_px) * 0.5))
	var pad_v: int = maxi(2, floori(float(height_px - icon_px) * 0.5))
	var rad: int = radius if radius >= 0 else floori(float(mini(width_px, height_px)) * 0.5)
	style_button(btn, bg, hover, text_col, border, rad, 15, pad_h, pad_v)
	set_button_icon(btn, icon_name, icon_px)


static func make_icon_pill(icon_name: String, initial_text: String, bg: Color = COL_CREAM, border: Color = COL_WOOD_BORDER, font_size: int = 14, icon_px: int = 18, pad_h: int = 12, pad_v: int = 6) -> Dictionary:
	var panel: PanelContainer = PanelContainer.new()
	style_pill(panel, bg, border, pad_h, pad_v)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	panel.add_child(row)
	var icon_rect: TextureRect = make_icon_rect(icon_name, icon_px)
	row.add_child(icon_rect)
	var lbl: Label = make_label(initial_text, font_size, COL_WOOD_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	row.add_child(lbl)
	return {"panel": panel, "label": lbl, "icon": icon_rect}


static func make_box(bg: Color, border: Color = COL_WOOD_BORDER, radius: int = 16, border_w: int = 2, pad_h: int = 14, pad_v: int = 10, shadow: bool = false) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = float(pad_h)
	sb.content_margin_right = float(pad_h)
	sb.content_margin_top = float(pad_v)
	sb.content_margin_bottom = float(pad_v)
	if shadow:
		sb.shadow_color = Color(0.22, 0.14, 0.08, 0.18)
		sb.shadow_size = 8
		sb.shadow_offset = Vector2(0.0, 3.0)
	return sb


static func style_button(btn: Button, bg: Color, hover: Color, text_col: Color = Color.WHITE, border: Color = Color.TRANSPARENT, radius: int = 14, font_size: int = 15, pad_h: int = 14, pad_v: int = 9) -> void:
	var border_w: int = 2 if border.a > 0.01 else 0
	btn.add_theme_stylebox_override("normal", make_box(bg, border, radius, border_w, pad_h, pad_v, false))
	btn.add_theme_stylebox_override("hover", make_box(hover, border, radius, border_w, pad_h, pad_v, false))
	btn.add_theme_stylebox_override("pressed", make_box(bg.darkened(0.10), border, radius, border_w, pad_h, pad_v, false))
	btn.add_theme_stylebox_override("disabled", make_box(COL_DISABLED, Color("#B5A998"), radius, 1, pad_h, pad_v, false))
	btn.add_theme_stylebox_override("focus", make_box(bg, COL_GOLD, radius, 2, pad_h, pad_v, false))
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_disabled_color", Color("#7A6F62"))
	btn.add_theme_font_size_override("font_size", font_size)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func style_pill(panel: PanelContainer, bg: Color = COL_CREAM, border: Color = COL_WOOD_BORDER, pad_h: int = 12, pad_v: int = 6) -> void:
	panel.add_theme_stylebox_override("panel", make_box(bg, border, 20, 2, pad_h, pad_v, true))


static func style_card(panel: PanelContainer, bg: Color = COL_CREAM, border: Color = COL_WOOD_BORDER, radius: int = 20, pad: int = 16) -> void:
	panel.add_theme_stylebox_override("panel", make_box(bg, border, radius, 3, pad, pad, true))


static func make_label(text: String, font_size: int = 15, color: Color = COL_WOOD_DARK, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.horizontal_alignment = align
	return lbl


static func get_safe_area_insets(viewport: Viewport) -> Dictionary:
	var result: Dictionary = {"top": 0.0, "right": 0.0, "bottom": 0.0, "left": 0.0}
	if viewport == null:
		return result
	var vp_size: Vector2 = viewport.get_visible_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return result

	if OS.has_feature("web"):
		var raw: Variant = JavaScriptBridge.eval("window.getCozySafeAreaInsets ? window.getCozySafeAreaInsets() : '0,0,0,0,1'")
		if raw != null:
			var parts: PackedStringArray = str(raw).split(",")
			if parts.size() >= 5:
				var t: float = parts[0].to_float()
				var r: float = parts[1].to_float()
				var b: float = parts[2].to_float()
				var l: float = parts[3].to_float()
				var ih: float = parts[4].to_float()
				if ih > 1.0:
					var scale_y: float = vp_size.y / ih
					result["top"] = clampf(t * scale_y, 0.0, 140.0)
					result["right"] = clampf(r * scale_y, 0.0, 100.0)
					result["bottom"] = clampf(b * scale_y, 0.0, 120.0)
					result["left"] = clampf(l * scale_y, 0.0, 100.0)
		return result

	var screen_size: Vector2i = DisplayServer.screen_get_size()
	var safe_rect: Rect2i = DisplayServer.get_display_safe_area()
	if screen_size.x > 0 and screen_size.y > 0 and safe_rect.size.x > 0 and safe_rect.size.y > 0:
		var scale_x: float = vp_size.x / float(screen_size.x)
		var scale_y: float = vp_size.y / float(screen_size.y)
		var top_px: float = maxf(0.0, float(safe_rect.position.y))
		var left_px: float = maxf(0.0, float(safe_rect.position.x))
		var right_px: float = maxf(0.0, float(screen_size.x - safe_rect.end.x))
		var bottom_px: float = maxf(0.0, float(screen_size.y - safe_rect.end.y))
		result["top"] = clampf(top_px * scale_y, 0.0, 140.0)
		result["right"] = clampf(right_px * scale_x, 0.0, 100.0)
		result["bottom"] = clampf(bottom_px * scale_y, 0.0, 120.0)
		result["left"] = clampf(left_px * scale_x, 0.0, 100.0)
	return result
