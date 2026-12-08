extends Node2D

# The sprite checker: a flat patch of ground where you can run the new hero left and right and
# see how his art feels in motion. It is a test room, not part of a level. Everything is built
# here in code, so the scene file only needs this script.
#
# Controls: arrow keys or A and D, or the two big buttons at the bottom (for a phone).
# The - and + buttons at the top change his run speed and how fast the run frames swap, live.

const HERO_SHEET := "res://art/hero.png"   # 5 frames of 32x32: idle, then 4 run frames
const FRAME_IDLE := 0
const FRAME_RUN_FIRST := 1   # the run cycle is frames 1 to 4
const RUN_FRAMES := 4

const WORLD_WIDTH := 1280.0    # wider than the screen, so the camera has something to follow
const GROUND_Y := 420.0        # where the ground starts (the top edge of it)

@export var run_speed := 150.0   # top speed in pixels per second
@export var accel := 900.0       # how fast he speeds up (pixels per second, per second)
@export var brake := 1200.0      # how fast he slows down when you let go
@export var frame_time := 0.15   # seconds each run frame shows

var hero: Sprite2D
var camera: Camera2D
var velocity_x := 0.0
var facing := 1.0          # 1 looks right, -1 looks left (the art is drawn facing right)
var anim_time := 0.0
var holding_left := false  # the on-screen buttons set these
var holding_right := false
var speed_label: Label
var frame_label: Label
var state_label: Label


func _ready() -> void:
	_build_world()
	_build_hero()
	_build_hud()
	_refresh_labels()


# ---------- the room

func _build_world() -> void:
	var sky := ColorRect.new()
	sky.color = Palette.ICE
	sky.position = Vector2(-200.0, -400.0)
	sky.size = Vector2(WORLD_WIDTH + 400.0, 1400.0)
	add_child(sky)
	var ground := ColorRect.new()
	ground.color = Palette.DEEP
	ground.position = Vector2(-200.0, GROUND_Y)
	ground.size = Vector2(WORLD_WIDTH + 400.0, 400.0)
	add_child(ground)
	# Posts every 160 pixels, so you can see how fast he is going. Every fifth one is taller.
	var x := 0.0
	var count := 0
	while x <= WORLD_WIDTH:
		var tall := count % 5 == 0
		var post := ColorRect.new()
		post.color = Palette.NAVY if tall else Palette.TEAL
		var h := 56.0 if tall else 28.0
		post.size = Vector2(8.0, h)
		post.position = Vector2(x - 4.0, GROUND_Y - h)
		Palette.add_outline(post)
		add_child(post)
		x += 160.0
		count += 1


func _build_hero() -> void:
	hero = Sprite2D.new()
	hero.texture = load(HERO_SHEET)
	hero.hframes = 5
	hero.position = Vector2(160.0, GROUND_Y - 16.0)   # the art is 32 tall, so his feet sit on the ground
	add_child(hero)
	camera = Camera2D.new()
	camera.limit_left = 0
	camera.limit_right = int(WORLD_WIDTH)
	camera.limit_bottom = 568
	camera.position_smoothing_enabled = false
	hero.add_child(camera)
	camera.position = Vector2(0.0, 0.0)


# ---------- the buttons and words on top

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.theme = UITheme.make()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	var screen := get_viewport_rect().size

	var back := _button("BACK", Vector2(6.0, 6.0), Vector2(64.0, 26.0), root)
	back.pressed.connect(_back)

	# two rows of  [-]  label  [+]
	var minus_speed := _button("-", Vector2(6.0, 40.0), Vector2(28.0, 26.0), root)
	speed_label = _label(Vector2(38.0, 42.0), Vector2(130.0, 22.0), root)
	var plus_speed := _button("+", Vector2(172.0, 40.0), Vector2(28.0, 26.0), root)
	minus_speed.pressed.connect(func(): _change_speed(-20.0))
	plus_speed.pressed.connect(func(): _change_speed(20.0))

	var minus_frame := _button("-", Vector2(6.0, 72.0), Vector2(28.0, 26.0), root)
	frame_label = _label(Vector2(38.0, 74.0), Vector2(130.0, 22.0), root)
	var plus_frame := _button("+", Vector2(172.0, 72.0), Vector2(28.0, 26.0), root)
	minus_frame.pressed.connect(func(): _change_frame_time(0.02))     # a longer time is a slower animation
	plus_frame.pressed.connect(func(): _change_frame_time(-0.02))

	state_label = _label(Vector2(0.0, screen.y - 150.0), Vector2(screen.x, 22.0), root)
	state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var left := _button("<", Vector2(8.0, screen.y - 112.0), Vector2(screen.x / 2.0 - 12.0, 96.0), root)
	var right := _button(">", Vector2(screen.x / 2.0 + 4.0, screen.y - 112.0), Vector2(screen.x / 2.0 - 12.0, 96.0), root)
	left.add_theme_font_size_override("font_size", 32)
	right.add_theme_font_size_override("font_size", 32)
	left.button_down.connect(func(): holding_left = true)
	left.button_up.connect(func(): holding_left = false)
	right.button_down.connect(func(): holding_right = true)
	right.button_up.connect(func(): holding_right = false)
	for b in [left, right]:
		b.focus_mode = Control.FOCUS_NONE


func _button(text: String, pos: Vector2, button_size: Vector2, parent: Node) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = button_size
	b.focus_mode = Control.FOCUS_NONE   # so the arrow keys keep steering him instead of moving a focus box
	parent.add_child(b)
	return b


func _label(pos: Vector2, label_size: Vector2, parent: Node) -> Label:
	var l := Label.new()
	Palette.outline(l)
	l.add_theme_font_size_override("font_size", 8)
	l.position = pos
	l.size = label_size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _change_speed(amount: float) -> void:
	run_speed = clampf(run_speed + amount, 40.0, 400.0)
	_refresh_labels()


func _change_frame_time(amount: float) -> void:
	frame_time = clampf(snappedf(frame_time + amount, 0.01), 0.04, 0.4)
	_refresh_labels()


func _refresh_labels() -> void:
	speed_label.text = "Run speed: %d" % int(run_speed)
	frame_label.text = "Frame time: %.2f s" % frame_time


func _back() -> void:
	Save.open_tests = true
	get_tree().change_scene_to_file("res://menu.tscn")


# ---------- running around

# -1 for left, 1 for right, 0 for neither (both at once cancel out).
func _steer() -> float:
	var left := holding_left or Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)
	var right := holding_right or Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)
	return float(int(right) - int(left))


func _physics_process(delta: float) -> void:
	var steer := _steer()
	if steer != 0.0:
		facing = steer
		# turning around brakes first, then speeds up the other way
		var rate := brake if signf(velocity_x) == -steer else accel
		velocity_x = move_toward(velocity_x, steer * run_speed, rate * delta)
	else:
		velocity_x = move_toward(velocity_x, 0.0, brake * delta)
	hero.position.x = clampf(hero.position.x + velocity_x * delta, 16.0, WORLD_WIDTH - 16.0)
	if hero.position.x <= 16.0 or hero.position.x >= WORLD_WIDTH - 16.0:
		velocity_x = 0.0   # hitting the end of the room stops him

	hero.flip_h = facing < 0.0
	if absf(velocity_x) > 8.0:
		# the four run frames take turns in order, faster the closer he is to top speed
		anim_time += delta * clampf(absf(velocity_x) / run_speed, 0.4, 1.0)
		hero.frame = FRAME_RUN_FIRST + int(anim_time / frame_time) % RUN_FRAMES
		state_label.text = "RUN"
	else:
		anim_time = 0.0
		hero.frame = FRAME_IDLE
		state_label.text = "IDLE"
