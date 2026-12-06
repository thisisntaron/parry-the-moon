class_name LaunchMeter
extends Control

# A needle sweeps back and forth across a bar. Tapping stops it, and where it stops
# decides how hard he is launched. The middle is green (full power), the sides fade to red,
# and the very ends are a fumble.

signal finished(power: float, fumbled: bool)

@export var sweep_time := 0.9        # seconds for the needle to cross the bar once
@export var green_half := 0.09       # half the width of the green zone, as a share of the bar
@export var fumble_half := 0.06      # width of each fumble zone at the ends, as a share of the bar
@export var min_power := 0.4         # power at the edge of the fumble zone (the weakest normal launch)
@export var fumble_power := 0.12     # power when the needle is in a fumble zone
@export var grace_time := 0.3        # taps are ignored this long after the needle starts
@export var show_result_time := 0.8  # how long the result stays up after the tap

const FUMBLE_COLOR := Palette.MAROON

var running := false
var done := false
var needle_t := 0.0     # keeps counting up, the needle position bounces between 0 and 1
var needle := 0.0       # where the needle is: 0 is the left end, 1 is the right end
var age := 0.0
var result_timer := 0.0
var label: Label


func _ready() -> void:
	label = Label.new()
	label.add_theme_font_size_override("font_size", 16)
	Palette.outline(label)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(size.x, 20.0)
	label.position = Vector2(0.0, -26.0)
	label.visible = false
	add_child(label)
	visible = false


func start() -> void:
	running = true
	done = false
	needle_t = 0.0
	needle = 0.0
	age = 0.0
	visible = true
	label.visible = false
	queue_redraw()


# Is this spot a fumble? The two ends of the bar are.
func is_fumble(pos: float) -> bool:
	return absf(pos - 0.5) >= 0.5 - fumble_half


# Power from 0 to 1 for a needle spot.
func power_at(pos: float) -> float:
	if is_fumble(pos):
		return fumble_power
	var d := absf(pos - 0.5)
	if d <= green_half:
		return 1.0
	var frac := (d - green_half) / ((0.5 - fumble_half) - green_half)
	return lerpf(1.0, min_power, clampf(frac, 0.0, 1.0))


# Stops the needle. Returns false if it is too early (or not running).
func stop() -> bool:
	if not running or age < grace_time:
		return false
	running = false
	done = true
	result_timer = show_result_time
	var fumbled := is_fumble(needle)
	var power := power_at(needle)
	label.visible = true
	if fumbled:
		label.text = "FUMBLE!"
	elif power >= 0.999:
		label.text = "PERFECT!"
	elif power >= 0.7:
		label.text = "Good  %d%%" % int(power * 100.0)
	else:
		label.text = "Weak  %d%%" % int(power * 100.0)
	queue_redraw()
	finished.emit(power, fumbled)
	return true


func _physics_process(delta: float) -> void:
	if running:
		age += delta
		needle_t += delta / sweep_time
		needle = pingpong(needle_t, 1.0)
		queue_redraw()
	elif done:
		result_timer -= delta
		if result_timer <= 0.0:
			visible = false


# Power to a bar color: dark red when weak, through pinks, to teal for full power.
func _color_for(power: float) -> Color:
	if power >= 0.999:
		return Palette.TEAL
	if power >= 0.85:
		return Palette.BLUSH
	if power >= 0.7:
		return Palette.PINK
	if power >= 0.55:
		return Palette.ROSE
	return Palette.CRIMSON


func _draw() -> void:
	var w := size.x
	var h := size.y
	# the colored zones, built from the same numbers that decide the power
	draw_rect(Rect2(0.0, 0.0, w, h), Palette.BLACK)
	var steps := 24
	for i in steps:
		var pos := (i + 0.5) / steps
		var col: Color
		if is_fumble(pos):
			col = FUMBLE_COLOR
		else:
			col = _color_for(power_at(pos))
		draw_rect(Rect2(1.0 + (w - 2.0) * i / steps, 1.0, (w - 2.0) / steps + 0.5, h - 2.0), col)
	# the needle, taller than the bar so it is easy to follow
	var x := 1.0 + (w - 2.0) * needle
	draw_rect(Rect2(x - 2.0, -3.0, 4.0, h + 6.0), Palette.BLACK)
	draw_rect(Rect2(x - 1.0, -2.0, 2.0, h + 4.0), Palette.WHITE)
