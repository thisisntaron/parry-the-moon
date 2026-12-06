class_name Palette
extends RefCounted

# The 12 colors picked for the game. Everything on screen should come from this list.
const MAROON := Color("710042")
const CRIMSON := Color("ae2850")
const ROSE := Color("e5587b")
const PINK := Color("ec8da1")
const BLUSH := Color("fbccdc")
const WHITE := Color("ffffff")
const ICE := Color("95eef4")
const AQUA := Color("78d3d8")
const TEAL := Color("00b5ae")
const DEEP := Color("017c83")
const NAVY := Color("005465")
const BLACK := Color("000000")


# White text with a black outline, so it can be read on any sky color.
static func outline(label: Label, outline_size: int = 1) -> void:
	label.add_theme_color_override("font_color", WHITE)
	label.add_theme_color_override("font_outline_color", BLACK)
	label.add_theme_constant_override("outline_size", outline_size)

# Draws a thin black border around a ColorRect by putting a slightly bigger black one behind it.
# It follows the rect if the rect changes size, and hides with it (so blinking still works).
static func add_outline(rect: ColorRect, thickness: float = 1.0) -> void:
	var o := ColorRect.new()
	o.color = BLACK
	o.show_behind_parent = true
	o.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.add_child(o)
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.offset_left = -thickness
	o.offset_top = -thickness
	o.offset_right = thickness
	o.offset_bottom = thickness
