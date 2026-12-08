extends Node2D

# The sprite checker: a test room for trying the hero and a few enemies. It is not part of a level.
# Everything is built here in code, so the scene file only needs this script.
#
# The rule being tested: he can only jump by parrying. Parry an enemy and the parry kicks him up
# (a perfect parry, early in the window, kicks harder). Miss and you eat a short cooldown. Get
# touched while not parrying and you get knocked back.
#
# Parry rule: on the ground, a parry catches anything its box touches. In the air, it only catches
# enemies that are completely below his feet (so you stomp down on them to climb).
#
# Controls: arrow keys or A and D to run. Space, Up or Z to parry.
# On a phone, use the three pads at the bottom. They read touches directly, so you can hold a
# run pad with one thumb and tap PARRY with the other.

const HERO_SHEET := "res://art/hero.png"
# One row of 6 frames, each 53 wide and 44 tall: idle, parry (with the sword smear), then 4 run frames.
const HERO_HFRAMES := 6
const FRAME_IDLE := 0
const FRAME_PARRY := 1
const FRAME_RUN_FIRST := 2   # the run cycle is frames 2 to 5
const RUN_FRAMES := 4
# His feet are on row 32 of the 44 tall frame, so the art is slid up to put them on the node.
const FEET_ROW := 32.0
const FRAME_HEIGHT := 44.0

const WORLD_WIDTH := 1280.0    # wider than the screen, so the camera has something to follow
const GROUND_Y := 420.0        # the top edge of the ground
const SKY_TOP := -3000.0       # how high the sky goes

enum State { READY, PARRY, COOLDOWN }

# Where the parry hits, as a box relative to his feet. This covers the smear art in the parry frame.
const ZONE := Rect2(-26.0, -30.0, 52.0, 41.0)
# The part of him that can get hit, relative to his feet.
const BODY := Rect2(-9.0, -30.0, 18.0, 30.0)

@export var run_speed := 150.0   # top speed in pixels per second
@export var accel := 900.0       # how fast he speeds up (pixels per second, per second)
@export var brake := 1200.0      # how fast he slows down when you let go
@export var frame_time := 0.15   # seconds each run frame shows
# These three are the same numbers the real game uses for its flying run.
@export var parry_window := 0.15      # seconds a parry stays active
@export var perfect_window := 0.06    # the first slice of the window that counts as perfect
@export var cooldown_time := 0.25     # lockout after a parry that hit nothing
@export var perfect_boost := 500.0 * Metrics.K
@export var normal_boost := 300.0 * Metrics.K
@export var rise_gravity := 400.0 * Metrics.K   # while going up
@export var fall_gravity := 260.0 * Metrics.K   # while going down (lower is floatier)
@export var jump_height := 1.0       # multiplies how high a parry sends him (1.0 is the real game's number)
@export var air_control := 1.0       # multiplies his speed and steering while in the air (1.0 matches the ground)
@export var hit_pop := 120.0                     # small hop when something hits him
@export var hit_push := 160.0                    # sideways shove when something hits him

var hero: Sprite2D
var camera: Camera2D
var debug: Node2D
var velocity := Vector2.ZERO
var feet_y := GROUND_Y      # his feet; hero.position is the center of the art, set from this each tick
var facing := 1.0           # 1 looks right, -1 looks left (the art is drawn facing right)
var anim_time := 0.0
var state := State.READY
var timer := 0.0
var hurt_timer := 0.0
var holding_left := false
var holding_right := false
var show_boxes := false
var parries := 0
var perfects := 0
var hits := 0
var touches := {}           # which pad each finger is on: touch index -> pad
enum Pad { NONE, LEFT, RIGHT, PARRY }
var pad_rects := {}
var speed_label: Label
var frame_label: Label
var window_label: Label
var jump_label: Label
var air_label: Label
var stats_label: Label
var state_label: Label
var enemies: Array = []     # each: {node, kind, half (hit box half size), vel, home, alive, respawn, phase}
var spawn_timer := 1.0
var elapsed := 0.0


func _ready() -> void:
	_build_world()
	_build_hero()
	_build_balloons()
	_build_hud()
	_refresh_labels()


# ---------- the room

func _build_world() -> void:
	var sky := ColorRect.new()
	sky.color = Palette.ICE
	sky.position = Vector2(-200.0, SKY_TOP)
	sky.size = Vector2(WORLD_WIDTH + 400.0, GROUND_Y - SKY_TOP + 200.0)
	add_child(sky)
	var ground := ColorRect.new()
	ground.color = Palette.DEEP
	ground.position = Vector2(-200.0, GROUND_Y)
	ground.size = Vector2(WORLD_WIDTH + 400.0, 400.0)
	add_child(ground)
	# Posts every 160 pixels, so you can see how fast he is going. Every fifth one is taller.
	# Height marks every 100 pixels up the sky, so you can read how high a parry sends him.
	var x := 0.0
	var count := 0
	while x <= WORLD_WIDTH:
		var tall := count % 5 == 0
		var post := ColorRect.new()
		post.color = Palette.NAVY if tall else Palette.TEAL
		var h := 56.0 if tall else 28.0
		post.size = Vector2(8.0, h)
		post.position = Vector2(x - 4.0, GROUND_Y - h)
		add_child(post)
		x += 160.0
		count += 1
	for i in range(1, 30):
		var mark := ColorRect.new()
		mark.color = Palette.AQUA
		mark.size = Vector2(WORLD_WIDTH, 1.0)
		mark.position = Vector2(0.0, GROUND_Y - 100.0 * i)
		add_child(mark)
		var tag := Label.new()
		tag.text = "%d" % (100 * i)
		tag.add_theme_font_size_override("font_size", 8)
		tag.position = Vector2(4.0, GROUND_Y - 100.0 * i - 12.0)
		add_child(tag)


func _build_hero() -> void:
	hero = Sprite2D.new()
	hero.texture = load(HERO_SHEET)
	hero.hframes = HERO_HFRAMES
	hero.offset = Vector2(0.0, -(FEET_ROW - FRAME_HEIGHT / 2.0))   # puts the feet row on the node
	hero.position = Vector2(160.0, GROUND_Y)
	hero.z_index = 1
	add_child(hero)
	camera = Camera2D.new()
	camera.limit_left = 0
	camera.limit_right = int(WORLD_WIDTH)
	camera.limit_bottom = 568
	camera.limit_top = int(SKY_TOP)
	hero.add_child(camera)
	camera.position = Vector2(0.0, -FRAME_HEIGHT / 2.0)
	debug = Node2D.new()
	debug.z_index = 5
	debug.draw.connect(_draw_boxes)
	add_child(debug)


# ---------- enemies, built from the real game art at the same 2x scale the game uses

# kind: "critter" walks on the ground toward him, "bird" flies across at a set height,
# "balloon" floats in place (a ladder to climb by parrying).
func _make_enemy(kind: String, at: Vector2) -> Dictionary:
	var s := Sprite2D.new()
	var half := Vector2(12.0, 12.0)
	match kind:
		"critter":
			s.texture = load("res://art/critter.png")
			s.hframes = 3
			half = Vector2(12.0, 12.0)
		"bird":
			s.texture = load("res://art/bird.png")
			s.hframes = 2
			half = Vector2(13.0, 9.0)
		"balloon":
			s.texture = load("res://art/balloon.png")
			s.hframes = 2
			s.vframes = 2
			half = Vector2(9.0, 9.0)
	s.scale = Vector2(Metrics.ART, Metrics.ART)
	s.position = at
	add_child(s)
	var e := {"node": s, "kind": kind, "half": half, "vel": Vector2.ZERO, "home": at, "alive": true, "respawn": 0.0, "phase": randf() * TAU}
	enemies.append(e)
	return e


func _build_balloons() -> void:
	# a zigzag ladder up the sky: a normal parry reaches the next one or two, a perfect parry skips ahead
	var xs := [110.0, 215.0, 120.0, 210.0, 130.0, 200.0, 150.0]
	for i in xs.size():
		_make_enemy("balloon", Vector2(xs[i], GROUND_Y - 150.0 - 130.0 * i))


func _spawn_walkers(delta: float) -> void:
	spawn_timer -= delta
	if spawn_timer > 0.0:
		return
	spawn_timer = randf_range(1.8, 3.0)
	var side := -1.0 if randf() < 0.5 else 1.0
	var cam_x := camera.get_screen_center_position().x
	if randf() < 0.65:
		var e := _make_enemy("critter", Vector2(cam_x + side * 190.0, GROUND_Y - 16.0))
		e["vel"] = Vector2(-side * 70.0, 0.0)
	else:
		var heights := [60.0, 120.0, 190.0, 260.0]
		var e := _make_enemy("bird", Vector2(cam_x + side * 190.0, GROUND_Y - heights[randi() % heights.size()]))
		e["vel"] = Vector2(-side * 90.0, 0.0)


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

	var back := _button("BACK", Vector2(6.0, 6.0), Vector2(56.0, 26.0), root)
	back.pressed.connect(_back)
	var boxes := _button("BOXES", Vector2(66.0, 6.0), Vector2(60.0, 26.0), root)
	boxes.pressed.connect(func(): show_boxes = not show_boxes)
	stats_label = _label(Vector2(130.0, 8.0), Vector2(186.0, 22.0), root)

	# rows of  [-]  label  [+]
	var rows := [
		["speed", 38.0, func(d): _change_speed(d * 10.0)],
		["frame", 66.0, func(d): _change_frame_time(-d * 0.01)],      # a longer time is a slower animation
		["window", 94.0, func(d): _change_window(d * 0.01)],
		["jump", 122.0, func(d): _change_jump(d * 0.1)],
		["air", 150.0, func(d): _change_air(d * 0.25)],
	]
	for r in rows:
		var y: float = r[1]
		var change: Callable = r[2]
		var minus := _button("-", Vector2(6.0, y), Vector2(28.0, 24.0), root)
		var lab := _label(Vector2(38.0, y + 1.0), Vector2(130.0, 22.0), root)
		var plus := _button("+", Vector2(172.0, y), Vector2(28.0, 24.0), root)
		minus.pressed.connect(func(): change.call(-1.0))
		plus.pressed.connect(func(): change.call(1.0))
		match r[0]:
			"speed": speed_label = lab
			"frame": frame_label = lab
			"window": window_label = lab
			"jump": jump_label = lab
			"air": air_label = lab

	state_label = _label(Vector2(0.0, screen.y - 142.0), Vector2(screen.x, 22.0), root)

	# The three pads. They are only drawn here; touches on them are read in _input so that two
	# fingers can work at once.
	var top := screen.y - 112.0
	pad_rects[Pad.LEFT] = Rect2(8.0, top, 70.0, 96.0)
	pad_rects[Pad.RIGHT] = Rect2(82.0, top, 70.0, 96.0)
	pad_rects[Pad.PARRY] = Rect2(160.0, top, 152.0, 96.0)
	var names := {Pad.LEFT: "<", Pad.RIGHT: ">", Pad.PARRY: "PARRY"}
	for p in pad_rects:
		var b := _button(names[p], pad_rects[p].position, pad_rects[p].size, root)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_theme_font_size_override("font_size", 24 if p != Pad.PARRY else 20)


func _button(text: String, pos: Vector2, button_size: Vector2, parent: Node) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = button_size
	b.focus_mode = Control.FOCUS_NONE   # so the keys keep steering him instead of moving a focus box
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


func _change_window(amount: float) -> void:
	parry_window = clampf(snappedf(parry_window + amount, 0.01), 0.05, 0.5)
	_refresh_labels()


func _change_jump(amount: float) -> void:
	jump_height = clampf(snappedf(jump_height + amount, 0.1), 0.3, 3.0)
	_refresh_labels()


func _change_air(amount: float) -> void:
	air_control = clampf(snappedf(air_control + amount, 0.25), 0.25, 4.0)
	_refresh_labels()


func _refresh_labels() -> void:
	speed_label.text = "Run speed: %d" % int(run_speed)
	frame_label.text = "Frame time: %.2f s" % frame_time
	window_label.text = "Parry window: %.2f s" % parry_window
	jump_label.text = "Jump height: %d%%" % int(jump_height * 100.0)
	air_label.text = "Air control: %d%%" % int(air_control * 100.0)
	stats_label.text = "Parries %d  Perfect %d  Hits %d" % [parries, perfects, hits]


func _back() -> void:
	Save.open_tests = true
	get_tree().change_scene_to_file("res://menu.tscn")


# ---------- input

func _pad_at(pos: Vector2) -> int:
	for p in pad_rects:
		if (pad_rects[p] as Rect2).has_point(pos):
			return p
	return Pad.NONE


func _touch(index: int, pressed: bool, pos: Vector2) -> void:
	if pressed:
		var p := _pad_at(pos)
		touches[index] = p
		if p == Pad.PARRY:
			_start_parry()
	else:
		touches.erase(index)
	_read_pads()


# A finger that slides from one run pad to the other changes direction. Sliding onto PARRY does not parry.
func _drag(index: int, pos: Vector2) -> void:
	if touches.has(index):
		var p := _pad_at(pos)
		touches[index] = p if p != Pad.PARRY else Pad.NONE
		_read_pads()


func _read_pads() -> void:
	holding_left = touches.values().has(Pad.LEFT)
	holding_right = touches.values().has(Pad.RIGHT)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_touch(event.index, event.pressed, event.position)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_touch(-1, event.pressed, event.position)
	elif event is InputEventMouseMotion and touches.has(-1):
		_drag(-1, event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_SPACE, KEY_UP, KEY_Z]:
			_start_parry()


# -1 for left, 1 for right, 0 for neither (both at once cancel out).
func _steer() -> float:
	var left := holding_left or Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)
	var right := holding_right or Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)
	return float(int(right) - int(left))


# ---------- the parry

func _start_parry() -> void:
	if state == State.READY:
		state = State.PARRY
		timer = parry_window


func _parry_is_perfect() -> bool:
	return state == State.PARRY and (parry_window - timer) <= perfect_window


func _grounded() -> bool:
	return feet_y >= GROUND_Y and velocity.y >= 0.0


# The box that parries, in the room's coordinates. It flips to the side he is facing.
func _zone_rect() -> Rect2:
	var z := ZONE
	if facing < 0.0:
		z.position.x = -ZONE.position.x - ZONE.size.x
	z.position += Vector2(hero.position.x, feet_y)
	return z


# True when the enemy's box sits completely under his feet.
func _is_below_feet(e: Dictionary) -> bool:
	return _enemy_rect(e).position.y >= feet_y - 1.0


func _body_rect() -> Rect2:
	var b := BODY
	b.position += Vector2(hero.position.x, feet_y)
	return b


func _enemy_rect(e: Dictionary) -> Rect2:
	var c: Vector2 = (e["node"] as Node2D).position
	var h: Vector2 = e["half"] * Metrics.ART
	return Rect2(c - h, h * 2.0)


func _update_parry(delta: float) -> void:
	match state:
		State.PARRY:
			timer -= delta
			var zone := _zone_rect()
			for e in enemies:
				if e["alive"] and zone.intersects(_enemy_rect(e)) and (_grounded() or _is_below_feet(e)):
					_parried(e)
			if timer <= 0.0:
				# the window closed; if it hit something the boost already happened, and either way he cools down
				state = State.COOLDOWN
				timer = cooldown_time
		State.COOLDOWN:
			timer -= delta
			if timer <= 0.0:
				state = State.READY


func _parried(e: Dictionary) -> void:
	var perfect := _parry_is_perfect()
	# a jump's height goes with its launch speed squared, so the height setting scales speed by its square root
	velocity.y = minf(velocity.y, -(perfect_boost if perfect else normal_boost) * sqrt(jump_height))
	parries += 1
	if perfect:
		perfects += 1
	_kill(e, Palette.TEAL if perfect else Palette.BLUSH, perfect)
	_refresh_labels()


func _kill(e: Dictionary, color: Color, big: bool) -> void:
	e["alive"] = false
	(e["node"] as Node2D).visible = false
	Burst.spawn(self, (e["node"] as Node2D).position, [color, Palette.WHITE, Palette.ICE] if big else [color, Palette.WHITE], 10 if big else 6, 110.0 * Metrics.K if big else 70.0 * Metrics.K)
	if e["kind"] == "balloon":
		e["respawn"] = 2.5
	else:
		e["respawn"] = -1.0   # walkers and birds do not come back; the spawner makes new ones


func _update_enemies(delta: float) -> void:
	elapsed += delta
	_spawn_walkers(delta)
	var body := _body_rect()
	var i := enemies.size() - 1
	while i >= 0:
		var e: Dictionary = enemies[i]
		var n: Node2D = e["node"]
		if not e["alive"]:
			if e["respawn"] < 0.0:
				n.queue_free()
				enemies.remove_at(i)
			else:
				e["respawn"] -= delta
				if e["respawn"] <= 0.0:
					e["alive"] = true
					n.visible = true
			i -= 1
			continue
		match e["kind"]:
			"balloon":
				n.position.y = (e["home"] as Vector2).y + sin(elapsed * 2.0 + e["phase"]) * 4.0
				(n as Sprite2D).frame = int(elapsed / 0.4) % 4
			"critter":
				n.position += (e["vel"] as Vector2) * delta
				(n as Sprite2D).flip_h = e["vel"].x > 0.0
				(n as Sprite2D).frame = 1 + int(elapsed / 0.2) % 2
			"bird":
				n.position += (e["vel"] as Vector2) * delta
				(n as Sprite2D).flip_h = e["vel"].x > 0.0
				(n as Sprite2D).frame = int(elapsed / 0.15) % 2
		# anything that wandered far off screen goes away
		if e["kind"] != "balloon" and absf(n.position.x - hero.position.x) > 400.0:
			n.queue_free()
			enemies.remove_at(i)
			i -= 1
			continue
		if hurt_timer <= 0.0 and body.intersects(_enemy_rect(e)):
			_hurt(e)
		i -= 1


func _hurt(e: Dictionary) -> void:
	hits += 1
	hurt_timer = 0.6
	var away := signf(hero.position.x - (e["node"] as Node2D).position.x)
	velocity.x = (away if away != 0.0 else -facing) * hit_push
	velocity.y = minf(velocity.y, -hit_pop)
	_kill(e, Palette.WHITE, false)
	_refresh_labels()


# ---------- the hero each tick

func _physics_process(delta: float) -> void:
	var steer := _steer()
	# in the air, the air control setting scales both his top speed and how fast he steers
	var air := 1.0 if _grounded() else air_control
	if steer != 0.0:
		facing = steer
		# turning around brakes first, then speeds up the other way
		var rate := (brake if signf(velocity.x) == -steer else accel) * air
		velocity.x = move_toward(velocity.x, steer * run_speed * air, rate * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, brake * air * delta)

	# gravity: lighter on the way up, floatier on the way down, nothing while standing on the ground
	if not _grounded():
		velocity.y += (rise_gravity if velocity.y < 0.0 else fall_gravity) * delta
	hero.position.x = clampf(hero.position.x + velocity.x * delta, 16.0, WORLD_WIDTH - 16.0)
	if hero.position.x <= 16.0 or hero.position.x >= WORLD_WIDTH - 16.0:
		velocity.x = 0.0   # hitting the end of the room stops him
	feet_y += velocity.y * delta
	if feet_y >= GROUND_Y and velocity.y >= 0.0:
		feet_y = GROUND_Y
		velocity.y = 0.0
	hero.position.y = feet_y

	_update_parry(delta)
	_update_enemies(delta)
	hurt_timer = maxf(hurt_timer - delta, 0.0)
	hero.visible = hurt_timer <= 0.0 or int(hurt_timer * 20.0) % 2 == 0
	_animate(delta)
	debug.visible = show_boxes
	if show_boxes:
		debug.queue_redraw()


func _animate(delta: float) -> void:
	hero.flip_h = facing < 0.0
	hero.modulate = Color(1, 1, 1, 1) if state != State.COOLDOWN else Color(0.7, 0.7, 0.7, 1)
	var label := ""
	if state == State.PARRY:
		hero.frame = FRAME_PARRY
		label = "PARRY (perfect)" if _parry_is_perfect() else "PARRY"
	elif not _grounded():
		hero.frame = FRAME_IDLE
		label = "RISING" if velocity.y < 0.0 else "FALLING"
	elif absf(velocity.x) > 8.0:
		# the four run frames take turns in order, faster the closer he is to top speed
		anim_time += delta * clampf(absf(velocity.x) / run_speed, 0.4, 1.0)
		hero.frame = FRAME_RUN_FIRST + int(anim_time / frame_time) % RUN_FRAMES
		label = "RUN"
	else:
		anim_time = 0.0
		hero.frame = FRAME_IDLE
		label = "IDLE"
	if state == State.COOLDOWN:
		label += " (cooldown)"
	state_label.text = label


func _draw_boxes() -> void:
	debug.draw_rect(_body_rect(), Color(1, 0, 0, 0.5), false, 1.0)
	debug.draw_rect(_zone_rect(), Color(1, 1, 1, 0.9 if state == State.PARRY else 0.3), false, 1.0)
	for e in enemies:
		if e["alive"]:
			debug.draw_rect(_enemy_rect(e), Color(1, 0.4, 0.4, 0.8), false, 1.0)
