class_name UITheme
extends RefCounted

# One look for every button, panel and label in the menus, built from the palette.

static func _box(fill: Color, border: Color = Palette.BLACK) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.set_border_width_all(2)
	b.border_color = border
	b.set_corner_radius_all(0)
	b.content_margin_left = 6.0
	b.content_margin_right = 6.0
	b.content_margin_top = 3.0
	b.content_margin_bottom = 3.0
	return b


static func make() -> Theme:
	var t := Theme.new()
	t.default_font_size = 16
	t.set_color("font_color", "Label", Palette.WHITE)
	t.set_color("font_outline_color", "Label", Palette.BLACK)
	t.set_constant("outline_size", "Label", 3)
	t.set_stylebox("panel", "Panel", _box(Palette.NAVY))
	t.set_stylebox("normal", "Button", _box(Palette.ROSE))
	t.set_stylebox("hover", "Button", _box(Palette.PINK))
	t.set_stylebox("pressed", "Button", _box(Palette.CRIMSON))
	t.set_stylebox("disabled", "Button", _box(Palette.DEEP))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(state, "Button", Palette.WHITE)
	t.set_color("font_disabled_color", "Button", Palette.AQUA)
	t.set_color("font_outline_color", "Button", Palette.BLACK)
	t.set_constant("outline_size", "Button", 2)
	return t
