class_name UIStyle
extends RefCounted
## Shared UI look: panels, fonts and label helpers so every screen matches.

const FONT_UI := "res://assets/ui/font_ui.tres"
const FONT_BOLD := "res://assets/ui/font_ui_bold.tres"
const FONT_AR := "res://assets/ui/font_arabic.tres"

const INK := Color(0.97, 0.95, 0.9)
const MUTED := Color(0.78, 0.75, 0.7)
const ACCENT := Color(0.95, 0.72, 0.36)
const PANEL := Color(0.06, 0.055, 0.05, 0.78)


static func panel(radius := 10, color := PANEL) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


static func label(text := "", size := 18, color := INK, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", load(FONT_BOLD if bold else FONT_UI))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	# The Arabic fallback font is tall, and Godot sizes every line for it:
	# pull wrapped Latin lines back together.
	l.add_theme_constant_override("line_spacing", -int(size * 0.42))
	return l


static func arabic_label(text := "", size := 24, color := INK) -> Label:
	var l := label(text, size, color)
	l.add_theme_font_override("font", load(FONT_AR))
	l.text_direction = Control.TEXT_DIRECTION_RTL
	l.add_theme_constant_override("line_spacing", -int(size * 0.12))
	return l


static func button(text: String, size := 18) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", load(FONT_UI))
	b.add_theme_font_size_override("font_size", size)
	var normal := panel(8, Color(0.12, 0.11, 0.1, 0.85))
	var hover := panel(8, Color(0.3, 0.22, 0.12, 0.95))
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.add_theme_color_override("font_color", INK)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return b
