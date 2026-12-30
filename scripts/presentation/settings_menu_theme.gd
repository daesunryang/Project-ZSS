class_name SettingsMenuTheme
extends RefCounted
## The look of the settings screen (docs/11 §22.4), built from
## SettingsMenuSettings: the installed Noto Sans KR (SettingsMenuSettings.
## font_names; no other Korean font is asked for), a dark panel like the
## HUD's, and plain flat buttons and tabs. Label variations: TITLE, HEADING,
## SUBHEADING, NOTE, WARNING.

const TITLE: StringName = &"SettingsTitle"
const HEADING: StringName = &"SettingsHeading"
const SUBHEADING: StringName = &"SettingsSubheading"
const NOTE: StringName = &"SettingsNote"
const WARNING: StringName = &"SettingsWarning"
const WEIGHT_TAG: String = "wght"
const BORDER_PX: int = 1
const BUTTON_PADDING: Vector2 = Vector2(14.0, 6.0)
const TAB_PADDING: Vector2 = Vector2(18.0, 8.0)
const CHECK_PADDING: Vector2 = Vector2(6.0, 4.0)
## Slider track thickness and grabber look.
const TRACK_PX: int = 6
## Check box icon: side in pixels per body font pixel, border, check mark.
const CHECK_ICON_SCALE: float = 1.125
const CHECK_BORDER_PX: int = 2
const CHECK_MARK_WIDTH_PX: float = 2.4
const CHECK_MARK: PackedVector2Array = [Vector2(0.24, 0.52), Vector2(0.43, 0.71), Vector2(0.77, 0.3)]


## A theme for the screen. Logs a warning when the font is not installed
## (the engine's default font and the system's fallback are used then).
static func build(menu: SettingsMenuSettings) -> Theme:
	var theme: Theme = Theme.new()
	var body: Font = font(menu, menu.font_weight)
	var bold: Font = font(menu, menu.heading_font_weight)
	theme.default_font = body
	theme.default_font_size = menu.body_font_size

	theme.set_stylebox(&"panel", &"PanelContainer", _flat(menu.panel_color, menu.panel_border_color, BORDER_PX, menu.corner_radius_px, Vector2(menu.panel_padding_px, menu.panel_padding_px)))
	var tab_panel: StyleBoxFlat = _flat(menu.panel_color.lightened(0.04), menu.panel_border_color, BORDER_PX, menu.corner_radius_px, Vector2.ZERO)
	theme.set_stylebox(&"panel", &"TabContainer", tab_panel)
	theme.set_stylebox(&"tab_selected", &"TabContainer", _flat(menu.button_pressed_color, menu.accent_color, BORDER_PX, menu.corner_radius_px, TAB_PADDING))
	theme.set_stylebox(&"tab_unselected", &"TabContainer", _flat(menu.button_color, menu.panel_border_color, BORDER_PX, menu.corner_radius_px, TAB_PADDING))
	theme.set_stylebox(&"tab_hovered", &"TabContainer", _flat(menu.button_hover_color, menu.panel_border_color, BORDER_PX, menu.corner_radius_px, TAB_PADDING))
	theme.set_stylebox(&"tab_focus", &"TabContainer", _flat(Color(0.0, 0.0, 0.0, 0.0), menu.accent_color, BORDER_PX, menu.corner_radius_px, TAB_PADDING))
	theme.set_font(&"font", &"TabContainer", bold)
	theme.set_font_size(&"font_size", &"TabContainer", menu.heading_font_size)
	theme.set_color(&"font_selected_color", &"TabContainer", Color.WHITE)
	theme.set_color(&"font_unselected_color", &"TabContainer", menu.note_color)
	theme.set_color(&"font_hovered_color", &"TabContainer", Color.WHITE)

	for type: StringName in [&"Button", &"OptionButton"]:
		theme.set_stylebox(&"normal", type, _flat(menu.button_color, menu.panel_border_color, BORDER_PX, menu.corner_radius_px, BUTTON_PADDING))
		theme.set_stylebox(&"hover", type, _flat(menu.button_hover_color, menu.panel_border_color, BORDER_PX, menu.corner_radius_px, BUTTON_PADDING))
		theme.set_stylebox(&"pressed", type, _flat(menu.button_pressed_color, menu.accent_color, BORDER_PX, menu.corner_radius_px, BUTTON_PADDING))
		theme.set_stylebox(&"focus", type, _flat(Color(0.0, 0.0, 0.0, 0.0), menu.accent_color, BORDER_PX, menu.corner_radius_px, BUTTON_PADDING))
		theme.set_stylebox(&"disabled", type, _flat(menu.button_color.darkened(0.3), menu.panel_border_color.darkened(0.4), BORDER_PX, menu.corner_radius_px, BUTTON_PADDING))
		theme.set_color(&"font_disabled_color", type, menu.note_color.darkened(0.4))

	# Check boxes read as "[v] text", not as buttons: no box, a light hover.
	var clear: StyleBoxFlat = _flat(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 0, menu.corner_radius_px, CHECK_PADDING)
	for state: StringName in [&"normal", &"pressed", &"disabled", &"hover_pressed"]:
		theme.set_stylebox(state, &"CheckBox", clear)
	theme.set_stylebox(&"hover", &"CheckBox", _flat(menu.button_hover_color, Color(0.0, 0.0, 0.0, 0.0), 0, menu.corner_radius_px, CHECK_PADDING))
	theme.set_stylebox(&"focus", &"CheckBox", _flat(Color(0.0, 0.0, 0.0, 0.0), menu.accent_color, BORDER_PX, menu.corner_radius_px, CHECK_PADDING))
	var icon_px: int = roundi(float(menu.body_font_size) * CHECK_ICON_SCALE)
	theme.set_icon(&"unchecked", &"CheckBox", check_icon(icon_px, menu.note_color, Color(0.0, 0.0, 0.0, 0.0), false))
	theme.set_icon(&"checked", &"CheckBox", check_icon(icon_px, menu.accent_color, menu.accent_color, true))
	theme.set_constant(&"h_separation", &"CheckBox", 10)
	for color_name: StringName in [&"font_color", &"font_pressed_color", &"font_hover_color", &"font_hover_pressed_color", &"font_focus_color"]:
		theme.set_color(color_name, &"CheckBox", Color.WHITE)

	# Sliders: the whole track shows, the part up to the grabber in the accent.
	theme.set_stylebox(&"slider", &"HSlider", _track(menu.button_color.lightened(0.12), menu.panel_border_color))
	theme.set_stylebox(&"grabber_area", &"HSlider", _track(menu.accent_color.darkened(0.15), menu.accent_color.darkened(0.15)))
	theme.set_stylebox(&"grabber_area_highlight", &"HSlider", _track(menu.accent_color, menu.accent_color))
	theme.set_stylebox(&"background", &"ProgressBar", _track(menu.button_color.lightened(0.12), menu.panel_border_color))
	theme.set_stylebox(&"fill", &"ProgressBar", _track(menu.accent_color, menu.accent_color))

	theme.set_type_variation(TITLE, &"Label")
	theme.set_font(&"font", TITLE, bold)
	theme.set_font_size(&"font_size", TITLE, menu.title_font_size)
	theme.set_type_variation(HEADING, &"Label")
	theme.set_font(&"font", HEADING, bold)
	theme.set_font_size(&"font_size", HEADING, menu.heading_font_size)
	theme.set_color(&"font_color", HEADING, menu.accent_color)
	theme.set_type_variation(SUBHEADING, &"Label")
	theme.set_font(&"font", SUBHEADING, bold)
	theme.set_font_size(&"font_size", SUBHEADING, menu.body_font_size)
	theme.set_color(&"font_color", SUBHEADING, menu.accent_color.lerp(Color.WHITE, 0.35))
	theme.set_type_variation(NOTE, &"Label")
	theme.set_font_size(&"font_size", NOTE, menu.note_font_size)
	theme.set_color(&"font_color", NOTE, menu.note_color)
	theme.set_type_variation(WARNING, &"Label")
	theme.set_font_size(&"font_size", WARNING, menu.body_font_size)
	theme.set_color(&"font_color", WARNING, menu.warning_color)
	return theme


## The first installed font of menu.font_names at `weight` (a variable font
## is set to that weight).
static func font(menu: SettingsMenuSettings, weight: int) -> Font:
	var system: SystemFont = SystemFont.new()
	system.font_names = menu.font_names
	system.font_weight = weight
	if not menu.font_names.has(system.get_font_name()):
		GameLogger.warning("settings", "settings screen font is not installed; the default font is used", {"wanted": ", ".join(menu.font_names), "found": system.get_font_name(), "operation": "settings_font"})
		return system
	var variation: FontVariation = FontVariation.new()
	variation.base_font = system
	variation.variation_opentype = {WEIGHT_TAG: weight}
	return variation


## A square check box icon `side` pixels wide: a border, and when `checked`
## a filled box with a white check mark.
static func check_icon(side: int, border: Color, fill: Color, checked: bool) -> ImageTexture:
	var image: Image = Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))
	for y: int in side:
		for x: int in side:
			var edge: bool = x < CHECK_BORDER_PX or y < CHECK_BORDER_PX or x >= side - CHECK_BORDER_PX or y >= side - CHECK_BORDER_PX
			if edge:
				image.set_pixel(x, y, border)
			elif checked:
				image.set_pixel(x, y, fill)
	if checked:
		var radius: float = CHECK_MARK_WIDTH_PX * 0.5
		for y: int in side:
			for x: int in side:
				var point: Vector2 = Vector2(float(x) + 0.5, float(y) + 0.5) / float(side)
				for index: int in CHECK_MARK.size() - 1:
					var nearest: Vector2 = Geometry2D.get_closest_point_to_segment(point, CHECK_MARK[index], CHECK_MARK[index + 1])
					if point.distance_to(nearest) * float(side) <= radius:
						image.set_pixel(x, y, Color.WHITE)
						break
	return ImageTexture.create_from_image(image)


static func _track(color: Color, border: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = _flat(color, border, 1, TRACK_PX, Vector2.ZERO)
	box.content_margin_top = float(TRACK_PX) * 0.5
	box.content_margin_bottom = float(TRACK_PX) * 0.5
	return box


static func _flat(color: Color, border: Color, border_px: int, radius: int, padding: Vector2) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = border
	box.set_border_width_all(border_px)
	box.set_corner_radius_all(radius)
	box.content_margin_left = padding.x
	box.content_margin_right = padding.x
	box.content_margin_top = padding.y
	box.content_margin_bottom = padding.y
	return box
