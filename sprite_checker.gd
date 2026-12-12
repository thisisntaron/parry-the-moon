extends Node2D

# The sprite checker: a test room for trying the hero and a few enemies. It is not part of a level.
# Everything is built here in code, so the scene file only needs this script.
#
# Rules being tested (Dec 2026): he has a normal jump. Pressing jump on the ground shows a quick
# crouch (the pre jump frame), then he takes off. Let go of jump early for a shorter hop. Landing
# shows the same crouch frame for a moment as a squash.
# Parry an enemy while airborne and the parry kicks him up, always to the same height (a perfect
# parry, early in the window, still counts and bursts bigger, but gives no extra height for now). A ground parry still defeats things but does not launch him. Miss and you eat a
# short cooldown (he greys out). Get touched while not parrying and you get knocked back.
#
# Parry rule (old, still here until enemies get wind ups): on the ground, a parry catches anything
# its box touches. In the air, it only catches enemies that are completely below his feet.
#
# Plant shooters (Dec 12 2026): potted plants on the ground that wind up (two charge frames) and
# spit a PINK ball at him. The plant itself can never be parried. Parry the ball (ground or air) and
# it flies back at the plant that shot it; that is the only way to beat a plant. An air parry of a
# ball launches him like any other air parry. The ball hurts him if it touches him unparried.
#
# Picker (Dec 12 2026): tabs along the top (HERO, BALLOON, CRITTER, BIRD, PLANT). An enemy tab clears
# the room, spawns only that kind, and shows only its tuners. HERO shows the hero's tuners and keeps
# whatever enemy is in the room. It starts on HERO with the balloon ladder.
#
# Controls: arrow keys or A and D to run. Jump: Space, Up or W. Parry: Z, X or J.
# Gamepad: D-pad or left stick to run, A (bottom face button) to jump, B or X to parry.
# On a phone, use the four pads at the bottom. They read touches directly, so you can hold a
# run pad with one thumb and tap JUMP or PARRY with the other.

# The hero's art (body, sword layer, hand, smear) and its frame numbers live in hero_rig.gd.
const FRAME_DEAD := HeroRig.FRAME_DEAD
const FRAME_IDLE := HeroRig.FRAME_IDLE
const FRAME_GROUND_PARRY := HeroRig.FRAME_GROUND_PARRY
const FRAME_HURT := HeroRig.FRAME_HURT
const FRAME_PRE_JUMP := HeroRig.FRAME_PRE_JUMP
const FRAME_JUMP := HeroRig.FRAME_JUMP
const FRAME_FALL := HeroRig.FRAME_FALL
const FRAME_AIR_PARRY := HeroRig.FRAME_AIR_PARRY
const FRAME_RUN_FIRST := HeroRig.FRAME_RUN_FIRST
const RUN_FRAMES := HeroRig.RUN_FRAMES
const HERO_HEIGHT := 32.0
const HURT_TIME := 0.6        # how long he blinks and cannot be hit again
const HURT_POSE_TIME := 0.3   # how long the hurt frame shows after a hit (the blinking lasts longer)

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
@export var parry_boost := 300.0 * Metrics.K   # launch speed of an air parry (perfect or not, for predictable platforming)
@export var rise_gravity := 400.0 * Metrics.K   # while going up
@export var fall_weight := 1.5   # falling gravity as a multiple of rising gravity (higher falls faster, less floaty)
@export var jump_height := 1.0       # multiplies how high a parry sends him (1.0 is the real game's number)
# The normal jump. Height is in pixels (his feet rise this far on a full, held jump; he is 32 tall).
@export var hop_height := 112.0
@export var prejump_time := 0.05     # seconds of crouch before takeoff (0.05 is 3 ticks at 60 fps)
@export var land_time := 0.08        # seconds the crouch frame shows as a squash after landing
@export var jump_cut := 0.55         # letting go of jump while rising keeps this much of his upward speed
@export var jump_buffer := 0.1       # a jump pressed this long before landing still happens on landing
@export var min_land_fall := 60.0    # only falls faster than this (pixels per second) show the landing squash
@export var air_control := 1.0       # multiplies his speed and steering while in the air (1.0 matches the ground)
@export var hit_pop := 120.0                     # small hop when something hits him
@export var hit_push := 160.0                    # sideways shove when something hits him
# Plant shooter numbers (all tunable live except range, the charge split and reflect speed).
@export var plant_rest := 1.6         # seconds of idle between shots
@export var plant_charge := 0.7       # seconds of wind up (split evenly over the two charge frames)
@export var plant_release := 0.25     # seconds the release (mouth open) frame shows; the ball comes out at its start
@export var plant_range := 260.0      # only shoots while he is within this many pixels sideways
@export var shot_speed := 120.0       # pixels per second of the plant's ball
@export var reflect_speed := 1.6      # a parried ball flies back this many times faster
@export var critter_speed := 70.0     # pixels per second a critter walks
@export var bird_speed := 90.0        # pixels per second a bird flies
@export var balloon_gap := 130.0      # height between balloons on the ladder

var hero: Node2D          # sits at his feet; holds the camera and the art rig
var rig: HeroRig          # the art; its x scale flips to -1 when he faces left
var camera: Camera2D
var debug: Node2D
var velocity := Vector2.ZERO
var feet_y := GROUND_Y      # his feet; hero.position is the center of the art, set from this each tick
var facing := 1.0           # 1 looks right, -1 looks left (the art is drawn facing right)
var anim_time := 0.0
var state := State.READY
var timer := 0.0
var hurt_timer := 0.0
var prejump_timer := 0.0    # above 0 while crouching before takeoff
var land_timer := 0.0       # above 0 while the landing squash shows
var buffer_timer := 0.0     # above 0 while a jump press is waiting to happen
var hopping := false        # true while rising from a normal jump (so letting go can cut it short)
var holding_left := false
var holding_right := false
var show_boxes := false
var parries := 0
var perfects := 0
var hits := 0
var touches := {}           # which pad each finger is on: touch index -> pad
enum Pad { NONE, LEFT, RIGHT, JUMP, PARRY }
var pad_rects := {}
var speed_label: Label
var frame_label: Label
var window_label: Label
var jump_label: Label
var hop_label: Label
var crouch_label: Label
var land_label: Label
var fall_label: Label
var air_label: Label
var stats_label: Label
var state_label: Label
var enemies: Array = []     # each: {node, kind, half (hit box half size), vel, home, alive, respawn, phase}
var spawn_timer := 1.0
var plants: Array = []      # each: {node, state, timer, alive, dying, respawn}
var shots: Array = []       # each: {node, vel, reflected, owner (the plant that shot it)}
var shot_label: Label
var rest_label: Label
var charge_label: Label
var critter_label: Label
var bird_label: Label
var gap_label: Label
# The picker along the top. "view" is the tab that is open (its tuners show). "spawn" is the one
# enemy kind in the room; picking an enemy tab spawns only that kind, picking HERO keeps it.
const TABS := ["hero", "balloon", "critter", "bird", "plant"]
var view := "hero"
var spawn := "balloon"
var tab_buttons := {}       # tab name -> Button
var tab_rows := {}          # tab name -> Array of the row controls that belong to it
var elapsed := 0.0


func _ready() -> void:
	_build_world()
	_build_hero()
	_build_hud()
	_set_spawn(spawn)
	_set_view(view)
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
	hero = Node2D.new()
	hero.position = Vector2(160.0, GROUND_Y)
	hero.z_index = 1
	add_child(hero)
	rig = HeroRig.new()
	hero.add_child(rig)
	camera = Camera2D.new()
	camera.limit_left = 0
	camera.limit_right = int(WORLD_WIDTH)
	camera.limit_bottom = 568
	camera.limit_top = int(SKY_TOP)
	hero.add_child(camera)
	camera.position = Vector2(0.0, -HERO_HEIGHT / 2.0)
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
	# a zigzag ladder up the sky: jump up onto the first one, then a normal parry reaches the next one
	# (every air parry launches the same height). The first sits low enough that a full jump clears its top.
	var xs := [110.0, 215.0, 120.0, 210.0, 130.0, 200.0, 150.0]
	for i in xs.size():
		_make_enemy("balloon", Vector2(xs[i], GROUND_Y - 60.0 - balloon_gap * i))


func _spawn_walkers(delta: float) -> void:
	if spawn != "critter" and spawn != "bird":
		return
	spawn_timer -= delta
	if spawn_timer > 0.0:
		return
	spawn_timer = randf_range(1.8, 3.0)
	var side := -1.0 if randf() < 0.5 else 1.0
	var cam_x := camera.get_screen_center_position().x
	if spawn == "critter":
		var e := _make_enemy("critter", Vector2(cam_x + side * 190.0, GROUND_Y - 16.0))
		e["vel"] = Vector2(-side * critter_speed, 0.0)
	else:
		var heights := [60.0, 120.0, 190.0, 260.0]
		var e := _make_enemy("bird", Vector2(cam_x + side * 190.0, GROUND_Y - heights[randi() % heights.size()]))
		e["vel"] = Vector2(-side * bird_speed, 0.0)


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

	# the picker: one tab per sprite
	var names := {"hero": "HERO", "balloon": "BALLOON", "critter": "CRITTER", "bird": "BIRD", "plant": "PLANT"}
	var widths := {"hero": 50.0, "balloon": 70.0, "critter": 70.0, "bird": 50.0, "plant": 60.0}
	var tx := 6.0
	for t in TABS:
		var b := _button(names[t], Vector2(tx, 36.0), Vector2(widths[t], 24.0), root)
		b.add_theme_font_size_override("font_size", 8)
		b.pressed.connect(_pick_tab.bind(t))
		tab_buttons[t] = b
		tab_rows[t] = []
		tx += widths[t] + 2.0

	# rows of  [-]  label  [+], grouped by tab. Each tab's rows start at the same height,
	# and only the open tab's rows show.
	var rows := [
		["hero", "speed", func(d): _change_speed(d * 10.0)],
		["hero", "frame", func(d): _change_frame_time(-d * 0.01)],      # a longer time is a slower animation
		["hero", "window", func(d): _change_window(d * 0.01)],
		["hero", "jump", func(d): _change_jump(d * 0.1)],
		["hero", "air", func(d): _change_air(d * 0.25)],
		["hero", "hop", func(d): _change_hop(d * 8.0)],
		["hero", "crouch", func(d): _change_crouch(d * 0.01)],
		["hero", "land", func(d): _change_land(d * 0.01)],
		["hero", "fall", func(d): _change_fall(d * 0.1)],
		["balloon", "gap", func(d): _change_gap(d * 10.0)],
		["critter", "critter", func(d): _change_critter(d * 10.0)],
		["bird", "bird", func(d): _change_bird(d * 10.0)],
		["plant", "shot", func(d): _change_shot(d * 20.0)],
		["plant", "rest", func(d): _change_rest(d * 0.2)],
		["plant", "charge", func(d): _change_charge(d * 0.1)],
	]
	var next_y := {}
	for r in rows:
		var tab: String = r[0]
		var y: float = next_y.get(tab, 66.0)
		next_y[tab] = y + 28.0
		var change: Callable = r[2]
		var minus := _button("-", Vector2(6.0, y), Vector2(28.0, 24.0), root)
		var lab := _label(Vector2(38.0, y + 1.0), Vector2(130.0, 22.0), root)
		var plus := _button("+", Vector2(172.0, y), Vector2(28.0, 24.0), root)
		minus.pressed.connect(func(): change.call(-1.0))
		plus.pressed.connect(func(): change.call(1.0))
		tab_rows[tab].append_array([minus, lab, plus])
		match r[1]:
			"speed": speed_label = lab
			"frame": frame_label = lab
			"window": window_label = lab
			"jump": jump_label = lab
			"air": air_label = lab
			"hop": hop_label = lab
			"crouch": crouch_label = lab
			"land": land_label = lab
			"fall": fall_label = lab
			"shot": shot_label = lab
			"rest": rest_label = lab
			"charge": charge_label = lab
			"gap": gap_label = lab
			"critter": critter_label = lab
			"bird": bird_label = lab

	state_label = _label(Vector2(0.0, screen.y - 142.0), Vector2(screen.x, 22.0), root)

	# The three pads. They are only drawn here; touches on them are read in _input so that two
	# fingers can work at once.
	var top := screen.y - 112.0
	pad_rects[Pad.LEFT] = Rect2(8.0, top, 70.0, 96.0)
	pad_rects[Pad.RIGHT] = Rect2(82.0, top, 70.0, 96.0)
	pad_rects[Pad.JUMP] = Rect2(160.0, top, 74.0, 96.0)
	pad_rects[Pad.PARRY] = Rect2(238.0, top, 74.0, 96.0)
	var pad_names := {Pad.LEFT: "<", Pad.RIGHT: ">", Pad.JUMP: "JUMP", Pad.PARRY: "PARRY"}
	for p in pad_rects:
		var b := _button(pad_names[p], pad_rects[p].position, pad_rects[p].size, root)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_theme_font_size_override("font_size", 24 if p == Pad.LEFT or p == Pad.RIGHT else 14)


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


func _change_hop(amount: float) -> void:
	hop_height = clampf(hop_height + amount, 16.0, 320.0)
	_refresh_labels()


func _change_crouch(amount: float) -> void:
	prejump_time = clampf(snappedf(prejump_time + amount, 0.01), 0.0, 0.2)
	_refresh_labels()


func _change_land(amount: float) -> void:
	land_time = clampf(snappedf(land_time + amount, 0.01), 0.0, 0.3)
	_refresh_labels()


func _change_fall(amount: float) -> void:
	fall_weight = clampf(snappedf(fall_weight + amount, 0.1), 0.5, 4.0)
	_refresh_labels()


# ---------- the picker

func _pick_tab(t: String) -> void:
	if t != "hero":
		_set_spawn(t)
	_set_view(t)


# Opens a tab: shows its tuners, hides the rest, and lights up its button.
func _set_view(t: String) -> void:
	view = t
	for k in TABS:
		for c in tab_rows[k]:
			(c as Control).visible = k == t
		# the open tab is bright, the enemy in the room is a little dimmer, the rest are dim
		var b: Button = tab_buttons[k]
		b.modulate = Color(1, 1, 1) if k == t else (Color(0.8, 0.8, 0.8) if k == spawn else Color(0.65, 0.65, 0.65))


# Clears the room and fills it with one kind of enemy.
func _set_spawn(kind: String) -> void:
	spawn = kind
	for e in enemies:
		(e["node"] as Node).queue_free()
	enemies.clear()
	for p in plants:
		(p["node"] as Node).queue_free()
	plants.clear()
	for b in shots:
		(b["node"] as Node).queue_free()
	shots.clear()
	match kind:
		"balloon": _build_balloons()
		"plant": _build_plants()
		_: spawn_timer = 0.3   # critters and birds start walking in soon


func _change_gap(amount: float) -> void:
	balloon_gap = clampf(balloon_gap + amount, 60.0, 300.0)
	if spawn == "balloon":
		_set_spawn("balloon")   # rebuild the ladder at the new spacing
	_refresh_labels()


func _change_critter(amount: float) -> void:
	critter_speed = clampf(critter_speed + amount, 10.0, 300.0)
	_refresh_labels()


func _change_bird(amount: float) -> void:
	bird_speed = clampf(bird_speed + amount, 10.0, 300.0)
	_refresh_labels()


func _change_shot(amount: float) -> void:
	shot_speed = clampf(shot_speed + amount, 40.0, 400.0)
	_refresh_labels()


func _change_rest(amount: float) -> void:
	plant_rest = clampf(snappedf(plant_rest + amount, 0.1), 0.2, 5.0)
	_refresh_labels()


func _change_charge(amount: float) -> void:
	plant_charge = clampf(snappedf(plant_charge + amount, 0.1), 0.2, 2.0)
	_refresh_labels()


func _refresh_labels() -> void:
	speed_label.text = "Run speed: %d" % int(run_speed)
	frame_label.text = "Frame time: %.2f s" % frame_time
	window_label.text = "Parry window: %.2f s" % parry_window
	jump_label.text = "Parry launch: %d%%" % int(jump_height * 100.0)
	hop_label.text = "Jump height: %d px" % int(hop_height)
	crouch_label.text = "Pre jump: %.2f s" % prejump_time
	land_label.text = "Land squash: %.2f s" % land_time
	fall_label.text = "Fall weight: %.1fx" % fall_weight
	air_label.text = "Air control: %d%%" % int(air_control * 100.0)
	shot_label.text = "Plant shot: %d px/s" % int(shot_speed)
	rest_label.text = "Plant rest: %.1f s" % plant_rest
	charge_label.text = "Plant wind up: %.1f s" % plant_charge
	gap_label.text = "Balloon gap: %d px" % int(balloon_gap)
	critter_label.text = "Critter speed: %d" % int(critter_speed)
	bird_label.text = "Bird speed: %d" % int(bird_speed)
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
		elif p == Pad.JUMP:
			_press_jump()
	else:
		touches.erase(index)
	_read_pads()


# A finger that slides from one run pad to the other changes direction. Sliding onto PARRY or JUMP
# does not press them, but a finger that started on JUMP keeps holding it while it stays there.
func _drag(index: int, pos: Vector2) -> void:
	if touches.has(index):
		var p := _pad_at(pos)
		if p == Pad.PARRY or (p == Pad.JUMP and touches[index] != Pad.JUMP):
			p = Pad.NONE
		touches[index] = p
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
		if event.keycode in JUMP_KEYS:
			_press_jump()
		elif event.keycode in PARRY_KEYS:
			_start_parry()
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_A:
			_press_jump()
		elif event.button_index in [JOY_BUTTON_B, JOY_BUTTON_X]:
			_start_parry()


const JUMP_KEYS := [KEY_SPACE, KEY_UP, KEY_W]
const PARRY_KEYS := [KEY_Z, KEY_X, KEY_J]


# -1 for left, 1 for right, 0 for neither (both at once cancel out).
func _steer() -> float:
	var stick := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	var left := holding_left or Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A) \
		or Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_LEFT) or stick < -0.5
	var right := holding_right or Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D) \
		or Input.is_joy_button_pressed(0, JOY_BUTTON_DPAD_RIGHT) or stick > 0.5
	return float(int(right) - int(left))


# True while any jump input is held down (used to cut a jump short when you let go early).
func _jump_held() -> bool:
	if touches.values().has(Pad.JUMP) or Input.is_joy_button_pressed(0, JOY_BUTTON_A):
		return true
	for k in JUMP_KEYS:
		if Input.is_key_pressed(k):
			return true
	return false


# ---------- the jump

# A press only asks for a jump. It happens on the next tick he is on the ground (right away, or
# when he lands within the buffer time).
func _press_jump() -> void:
	buffer_timer = jump_buffer


# The launch speed that makes his feet rise hop_height pixels: height = speed squared / (2 * gravity).
func _hop_speed() -> float:
	return sqrt(2.0 * rise_gravity * hop_height)


func _update_jump(delta: float) -> void:
	buffer_timer = maxf(buffer_timer - delta, 0.0)
	if prejump_timer > 0.0:
		prejump_timer -= delta
		if prejump_timer <= 0.0:
			_take_off()
	elif buffer_timer > 0.0 and _grounded():
		buffer_timer = 0.0
		land_timer = 0.0
		if prejump_time > 0.0:
			prejump_timer = prejump_time
		else:
			_take_off()
	# let go while rising from a normal jump: keep only part of the upward speed, for a short hop
	if hopping and velocity.y < 0.0 and not _jump_held():
		velocity.y *= jump_cut
		hopping = false
	if velocity.y >= 0.0:
		hopping = false


func _take_off() -> void:
	prejump_timer = 0.0
	velocity.y = -_hop_speed()
	feet_y -= 0.01   # lift off the ground so _grounded() is false from this tick on
	hopping = true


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
	var h: Vector2 = e["half"] * e.get("art", Metrics.ART)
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
	# Only an air parry launches him. A ground parry (or one during the pre jump crouch) just defeats it.
	# A jump's height goes with its launch speed squared, so the height setting scales speed by its square root.
	if not _grounded():
		velocity.y = minf(velocity.y, -parry_boost * sqrt(jump_height))
		hopping = false   # a parry launch is not cut short by letting go of jump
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
	hurt_timer = HURT_TIME
	var away := signf(hero.position.x - (e["node"] as Node2D).position.x)
	velocity.x = (away if away != 0.0 else -facing) * hit_push
	velocity.y = minf(velocity.y, -hit_pop)
	prejump_timer = 0.0   # getting hit cancels a jump that was about to happen
	hopping = false
	feet_y = minf(feet_y, GROUND_Y - 0.01)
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

	# gravity: rise_gravity on the way up, heavier (times fall_weight) on the way down, none on the ground
	if not _grounded():
		velocity.y += (rise_gravity if velocity.y < 0.0 else rise_gravity * fall_weight) * delta
	hero.position.x = clampf(hero.position.x + velocity.x * delta, 16.0, WORLD_WIDTH - 16.0)
	if hero.position.x <= 16.0 or hero.position.x >= WORLD_WIDTH - 16.0:
		velocity.x = 0.0   # hitting the end of the room stops him
	var was_airborne := feet_y < GROUND_Y
	feet_y += velocity.y * delta
	if feet_y >= GROUND_Y and velocity.y >= 0.0:
		feet_y = GROUND_Y
		# landing: show the crouch frame for a moment as a squash (skip tiny drops)
		if was_airborne and velocity.y > min_land_fall:
			land_timer = land_time
		velocity.y = 0.0
	hero.position.y = feet_y
	land_timer = maxf(land_timer - delta, 0.0)

	_update_jump(delta)
	_update_parry(delta)
	_update_enemies(delta)
	_update_plants(delta)
	_update_shots(delta)
	hurt_timer = maxf(hurt_timer - delta, 0.0)
	hero.visible = hurt_timer <= 0.0 or int(hurt_timer * 20.0) % 2 == 0
	_animate(delta)
	debug.visible = show_boxes
	if show_boxes:
		debug.queue_redraw()


func _animate(delta: float) -> void:
	rig.scale.x = -1.0 if facing < 0.0 else 1.0   # mirrors body, sword and smear together
	rig.modulate = Color(1, 1, 1, 1) if state != State.COOLDOWN else Color(0.7, 0.7, 0.7, 1)
	var label := ""
	var grounded := _grounded()
	if hurt_timer > HURT_TIME - HURT_POSE_TIME:
		rig.set_frame(FRAME_HURT)
		label = "HURT"
	elif state == State.PARRY:
		rig.set_frame(FRAME_GROUND_PARRY if grounded else FRAME_AIR_PARRY)
		label = ("GROUND " if grounded else "AIR ") + ("PARRY (perfect)" if _parry_is_perfect() else "PARRY")
	elif prejump_timer > 0.0:
		rig.set_frame(FRAME_PRE_JUMP)
		label = "PRE JUMP"
	elif not grounded:
		rig.set_frame(FRAME_JUMP if velocity.y < 0.0 else FRAME_FALL)
		label = "RISING" if velocity.y < 0.0 else "FALLING"
	elif land_timer > 0.0:
		rig.set_frame(FRAME_PRE_JUMP)
		label = "LAND"
	elif absf(velocity.x) > 8.0:
		# the four run frames take turns in order, faster the closer he is to top speed
		anim_time += delta * clampf(absf(velocity.x) / run_speed, 0.4, 1.0)
		rig.set_frame(FRAME_RUN_FIRST + int(anim_time / frame_time) % RUN_FRAMES)
		label = "RUN"
	else:
		anim_time = 0.0
		rig.set_frame(FRAME_IDLE)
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
	for p in plants:
		if p["alive"]:
			debug.draw_rect(_enemy_rect(p), Color(1, 0.4, 0.4, 0.8), false, 1.0)
	for b in shots:
		debug.draw_rect(_enemy_rect(b), Color(1, 1, 0, 0.9), false, 1.0)


# ---------- plant shooters (Aaron's 32x32 art, drawn at 1x)

# art/plant.png: 5 frames, 32x32. The art faces LEFT (mouth opens to the left).
const PLANT_IDLE := 0
const PLANT_CHARGE_1 := 1     # sucks in, the ball shows in its mouth
const PLANT_CHARGE_2 := 2     # puffed up, mouth shut
const PLANT_RELEASE := 3      # mouth open, the ball comes out
const PLANT_HURT := 4         # hit by its own ball, then it pops
const PLANT_HURT_TIME := 0.5  # how long the hurt frame shows before it pops
const PLANT_RESPAWN := 3.0    # seconds until a beaten plant grows back
# The ball leaves from the mouth: this far in front of the plant's center, and this far up.
const MOUTH := Vector2(14.0, -6.0)
enum Plant { REST, CHARGE, RELEASE }


func _build_plants() -> void:
	# two plants on the ground, away from the balloon ladder so they do not crowd it
	for x in [460.0, 900.0]:
		var s := Sprite2D.new()
		s.texture = load("res://art/plant.png")
		s.hframes = 5
		s.position = Vector2(x, GROUND_Y - 16.0)   # feet (pot bottom) on the ground
		add_child(s)
		# hitbox: the stem and head, a bit smaller than the art
		plants.append({"node": s, "half": Vector2(8.0, 13.0), "art": 1.0, "state": Plant.REST,
			"timer": randf_range(0.5, plant_rest), "alive": true, "dying": 0.0, "respawn": 0.0})


# 1 when the plant should face right (he is to its right), -1 for left. The art faces left.
func _plant_dir(p: Dictionary) -> float:
	return 1.0 if hero.position.x > (p["node"] as Node2D).position.x else -1.0


func _update_plants(delta: float) -> void:
	var body := _body_rect()
	for p in plants:
		var n: Sprite2D = p["node"]
		if not p["alive"]:
			if p["dying"] > 0.0:
				# show the hurt frame for a moment, then pop
				p["dying"] -= delta
				if p["dying"] <= 0.0:
					n.visible = false
					Burst.spawn(self, n.position, [Palette.TEAL, Palette.DEEP, Palette.WHITE], 10, 110.0 * Metrics.K)
					p["respawn"] = PLANT_RESPAWN
			else:
				p["respawn"] -= delta
				if p["respawn"] <= 0.0:
					p["alive"] = true
					p["state"] = Plant.REST
					p["timer"] = plant_rest
					n.visible = true
					n.frame = PLANT_IDLE
			continue
		# it turns to face him, but only while resting, so a wind up cannot be dodged by walking past it
		if p["state"] == Plant.REST:
			n.flip_h = _plant_dir(p) > 0.0
		p["timer"] -= delta
		match p["state"]:
			Plant.REST:
				n.frame = PLANT_IDLE
				if p["timer"] <= 0.0:
					if absf(hero.position.x - n.position.x) <= plant_range:
						p["state"] = Plant.CHARGE
						p["timer"] = plant_charge
					else:
						p["timer"] = 0.2   # he is too far; look again soon
			Plant.CHARGE:
				n.frame = PLANT_CHARGE_1 if p["timer"] > plant_charge / 2.0 else PLANT_CHARGE_2
				if p["timer"] <= 0.0:
					p["state"] = Plant.RELEASE
					p["timer"] = plant_release
					n.frame = PLANT_RELEASE
					_fire(p)
			Plant.RELEASE:
				n.frame = PLANT_RELEASE
				if p["timer"] <= 0.0:
					p["state"] = Plant.REST
					p["timer"] = plant_rest
		# walking into a plant hurts, but does not beat it (only its own ball can)
		if hurt_timer <= 0.0 and body.intersects(_enemy_rect(p)):
			_hurt_by(n.position)


func _fire(p: Dictionary) -> void:
	var n: Sprite2D = p["node"]
	var dir := 1.0 if n.flip_h else -1.0
	var s := Sprite2D.new()
	s.texture = load("res://art/plant_shot.png")
	s.hframes = 4
	s.position = n.position + Vector2(MOUTH.x * dir, MOUTH.y)
	s.z_index = 2
	add_child(s)
	# straight out along the ground: jump over it, or parry it
	shots.append({"node": s, "half": Vector2(6.0, 6.0), "art": 1.0, "vel": Vector2(dir * shot_speed, 0.0),
		"reflected": false, "owner": p})


func _update_shots(delta: float) -> void:
	var body := _body_rect()
	var i := shots.size() - 1
	while i >= 0:
		var b: Dictionary = shots[i]
		var n: Sprite2D = b["node"]
		n.position += (b["vel"] as Vector2) * delta
		n.frame = int(elapsed / 0.1) % 4
		var gone := false
		var owner: Dictionary = b["owner"]
		if b["reflected"]:
			# a parried ball only cares about the plant that shot it
			if owner["alive"] and _enemy_rect(b).intersects(_enemy_rect(owner)):
				owner["alive"] = false
				owner["dying"] = PLANT_HURT_TIME
				(owner["node"] as Sprite2D).frame = PLANT_HURT
				Burst.spawn(self, n.position, [Palette.PINK, Palette.WHITE], 6, 70.0 * Metrics.K)
				gone = true
		elif state == State.PARRY and _zone_rect().intersects(_enemy_rect(b)):
			# parried: send it back at the plant's middle, faster. Any height counts, ground or air.
			var perfect := _parry_is_perfect()
			var target: Vector2 = (owner["node"] as Node2D).position
			b["vel"] = (target - n.position).normalized() * shot_speed * reflect_speed
			b["reflected"] = true
			if not _grounded():
				velocity.y = minf(velocity.y, -parry_boost * sqrt(jump_height))
				hopping = false
			parries += 1
			if perfect:
				perfects += 1
			Burst.spawn(self, n.position, [Palette.PINK, Palette.WHITE, Palette.ICE] if perfect else [Palette.PINK, Palette.WHITE], 10 if perfect else 6, 110.0 * Metrics.K if perfect else 70.0 * Metrics.K)
			_refresh_labels()
		elif hurt_timer <= 0.0 and body.intersects(_enemy_rect(b)):
			_hurt_by(n.position)
			Burst.spawn(self, n.position, [Palette.PINK, Palette.WHITE], 6, 70.0 * Metrics.K)
			gone = true
		if absf(n.position.x - hero.position.x) > 400.0 or n.position.x < -50.0 or n.position.x > WORLD_WIDTH + 50.0:
			gone = true
		if gone:
			n.queue_free()
			shots.remove_at(i)
		i -= 1


# Like _hurt, but nothing gets destroyed (for plants and their balls).
func _hurt_by(from: Vector2) -> void:
	hits += 1
	hurt_timer = HURT_TIME
	var away := signf(hero.position.x - from.x)
	velocity.x = (away if away != 0.0 else -facing) * hit_push
	velocity.y = minf(velocity.y, -hit_pop)
	prejump_timer = 0.0
	hopping = false
	feet_y = minf(feet_y, GROUND_Y - 0.01)
	_refresh_labels()
