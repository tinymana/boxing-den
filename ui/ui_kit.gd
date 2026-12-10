class_name UIKit
extends RefCounted
## Shared look for every screen: black, antique gold and oxblood, with the
## slanted broadcast bars from the logo.

const BLACK := Color("#000000")
const PANEL := Color("#15110f")
const LINE := Color("#2c2520")
const GOLD := Color("#c9a24a")
const GOLD_HI := Color("#f0d58a")
const OX := Color("#6e1414")
const BLOOD := Color("#c2201c")
const STEEL := Color("#c9cdd2")
const CANVAS := Color("#ece6d6")
const MUTE := Color("#9a9188")

const FONT_PATHS := {
	"display": "res://assets/fonts/barlow-condensed-latin-800-italic.woff2",
	"metal": "res://assets/fonts/boxing_den_metal.fnt",
	"display_light": "res://assets/fonts/barlow-condensed-latin-700-italic.woff2",
	"label": "res://assets/fonts/barlow-condensed-latin-600-normal.woff2",
	"body": "res://assets/fonts/barlow-latin-500-normal.woff2",
	"body_bold": "res://assets/fonts/barlow-latin-600-normal.woff2",
}

static var _fonts: Dictionary = {}


static func font(kind: String) -> Font:
	if _fonts.has(kind):
		return _fonts[kind]
	var path := str(FONT_PATHS.get(kind, ""))
	var loaded: Font = null
	if path != "" and ResourceLoader.exists(path):
		loaded = load(path) as Font
		if kind == "metal" and loaded is FontFile:
			# A bitmap font drawn at one size: let it scale, and fall back to the normal
			# display face for anything it has no glyph for (lowercase, odd symbols).
			(loaded as FontFile).fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_ENABLED
			(loaded as FontFile).fallbacks = [font("display")]
	if loaded == null:
		loaded = ThemeDB.fallback_font
	_fonts[kind] = loaded
	return loaded


static func label(text: String, size: int, color: Color = CANVAS, kind: String = "body") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func box(color: Color, border_color: Color = Color.TRANSPARENT, border: int = 0, pad: int = 0, skew: float = 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border_color
	s.set_border_width_all(border)
	s.set_content_margin_all(pad)
	s.skew = Vector2(skew, 0.0)
	s.anti_aliasing = true
	return s


static func button(text: String, size: int = 28, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_override("font", font("display_light"))
	b.add_theme_font_size_override("font_size", size)
	var pad := int(size * 0.55)
	if primary:
		b.add_theme_stylebox_override("normal", _pad(box(GOLD, BLACK, 1, 0, 0.2), pad))
		b.add_theme_stylebox_override("hover", _pad(box(GOLD_HI, BLACK, 1, 0, 0.2), pad))
		b.add_theme_stylebox_override("pressed", _pad(box(GOLD_HI, BLACK, 1, 0, 0.2), pad))
		b.add_theme_stylebox_override("focus", _pad(box(Color.TRANSPARENT, CANVAS, 2, 0, 0.2), pad))
		b.add_theme_stylebox_override("disabled", _pad(box(Color("#3a3226"), BLACK, 1, 0, 0.2), pad))
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(state, Color("#120c02"))
	else:
		b.add_theme_stylebox_override("normal", _pad(box(Color(0, 0, 0, 0.6), STEEL, 2, 0, 0.2), pad))
		b.add_theme_stylebox_override("hover", _pad(box(Color(0, 0, 0, 0.6), GOLD_HI, 2, 0, 0.2), pad))
		b.add_theme_stylebox_override("pressed", _pad(box(Color("#2a2110"), GOLD_HI, 2, 0, 0.2), pad))
		b.add_theme_stylebox_override("focus", _pad(box(Color.TRANSPARENT, GOLD_HI, 2, 0, 0.2), pad))
		b.add_theme_stylebox_override("disabled", _pad(box(Color(0, 0, 0, 0.4), LINE, 2, 0, 0.2), pad))
		b.add_theme_color_override("font_color", CANVAS)
		b.add_theme_color_override("font_hover_color", GOLD_HI)
		b.add_theme_color_override("font_pressed_color", GOLD_HI)
		b.add_theme_color_override("font_focus_color", CANVAS)
	b.add_theme_color_override("font_disabled_color", Color("#6d665e"))
	return b


static func _pad(s: StyleBoxFlat, pad: int) -> StyleBoxFlat:
	s.content_margin_left = pad * 1.6
	s.content_margin_right = pad * 1.6
	s.content_margin_top = pad * 0.55
	s.content_margin_bottom = pad * 0.5
	return s


## A slanted meter. Returns the ProgressBar; set .value 0..100.
static func meter(color: Color, height: int = 14) -> ProgressBar:
	var p := ProgressBar.new()
	p.show_percentage = false
	p.min_value = 0.0
	p.max_value = 100.0
	p.custom_minimum_size = Vector2(120, height)
	p.add_theme_stylebox_override("background", box(Color("#231d19"), Color.TRANSPARENT, 0, 0, 0.2))
	p.add_theme_stylebox_override("fill", box(color, Color.TRANSPARENT, 0, 0, 0.2))
	return p


static func set_meter_color(p: ProgressBar, color: Color) -> void:
	(p.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = color


static func panel(color: Color = PANEL, border_color: Color = LINE, border: int = 1, pad: int = 20) -> PanelContainer:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", box(color, border_color, border, pad))
	return c
