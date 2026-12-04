extends CharacterBody2D

enum State { READY, PARRY, GUARD, COOLDOWN }
enum Run { WAITING, FLYING, OVER }

const GRAY := Color("555566")

@export var gravity := 400.0        # how fast he slows down while rising
@export var fall_gravity := 260.0   # how fast he speeds up while falling (lower is floatier)
@export var launch_speed := 900.0   # how fast he leaves the ground
@export var max_fall_speed := 420.0 # he never falls faster than this, so landings stay possible
@export var plummet_speed := 650.0  # once disarmed, he drops this fast (nothing can touch him)
@export var parry_window := 0.15    # seconds a parry stays active
@export var perfect_window := 0.06  # the first slice of the window that counts as perfect
@export var cooldown_time := 0.25   # lockout after a missed parry or a guard
@export var perfect_boost := 500.0  # upward speed from a perfect parry
@export var normal_boost := 300.0   # upward speed from a late parry
@export var steer_speed := 260.0    # top sideways speed in pixels per second
@export var max_tilt := 8.0        # degrees of lean (past the dead zone) for full speed
@export var dead_zone := 1.5        # degrees of lean near level that count as level
@export var max_hearts := 3         # hits he can take before he is disarmed
@export var blink_time := 0.5       # seconds he blinks after a hit
@export var flash_time := 0.15      # seconds he is solid white right after a hit
@export var hit_pop := 220.0        # upward kick from a hit (about 60 px of height)
@export var ground_bounce := 500.0  # upward kick when he hits the ground with hearts left (costs one)
@export var pixels_per_meter := 10.0   # how many pixels of climbing count as 1 m
@export var restart_delay := 0.6    # seconds after landing before a tap restarts
@export var rise_look := -75.0      # camera sits this far above him while he rises (negative is up)
@export var fall_look := 75.0       # camera sits this far below him while he falls
@export var zone_size := Vector2(40, 40)   # the parry zone: wide and tall, centered a bit below him
@export var zone_center := 12.0     # how far below his middle the zone's center sits
@export var look_speed := 5.0       # how quickly the camera swings between the two

static var best_height := 0         # best height this session, survives restarts

var world_width := 180.0  # screen width, read from Project Settings, used for wrapping
var state := State.READY
var run := Run.WAITING
var timer := 0.0
var base_color := Color.WHITE
var tilt = null           # the browser's window.ptmTilt object, or null when not in a browser
var tilt_zero := 0.0      # the lean angle that counts as level
var just_launched := false
var hearts := 3
var start_y := 0.0        # his height on the ground, to measure the climb from
var max_rise := 0.0       # the highest he has climbed this run, in pixels
var left_ground := false  # becomes true once he is off the ground after launch
var blink_timer := 0.0
var flash_timer := 0.0
var over_timer := 0.0
var heart_icons: Array = []

@onready var square: ColorRect = $ColorRect
@onready var arc: ColorRect = $Arc
@onready var camera: Camera2D = $Camera2D
@onready var hint: Label = $Hint
@onready var heart1: ColorRect = $HUD/Heart1
@onready var heart2: ColorRect = $HUD/Heart2
@onready var heart3: ColorRect = $HUD/Heart3
@onready var height_label: Label = $HUD/HeightLabel
@onready var message: Label = $HUD/Message

func _ready() -> void:
	add_to_group("player")
	$ParryZone.add_to_group("parry_zone")
	hearts = max_hearts
	base_color = square.color

	# Everything about the screen size comes from Project Settings, so resizing is one change.
	var screen := get_viewport_rect().size
	world_width = screen.x
	position.x = world_width / 2.0
	start_y = position.y
	camera.limit_left = 0
	camera.limit_right = int(world_width)

	# The parry zone sits below his feet, with a see-through box that shows it while active.
	var zone_shape := RectangleShape2D.new()
	zone_shape.size = zone_size
	$ParryZone/CollisionShape2D.shape = zone_shape
	$ParryZone/CollisionShape2D.position = Vector2(0.0, zone_center)
	var zone_bottom := zone_center + zone_size.y / 2.0
	arc.color = Color(1.0, 0.9, 0.4, 0.5)
	arc.position = Vector2(-zone_size.x / 2.0, 8.0)
	arc.size = Vector2(zone_size.x, zone_bottom - 8.0)

	hint.add_theme_font_size_override("font_size", 10)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.size = Vector2(150, 40)
	hint.position = Vector2(-75, -100)

	heart_icons = [heart1, heart2, heart3]
	for i in heart_icons.size():
		var icon: ColorRect = heart_icons[i]
		icon.color = Color("e0405a")
		icon.size = Vector2(10, 10)
		icon.position = Vector2(6 + i * 14, 6)
	height_label.add_theme_font_size_override("font_size", 10)
	height_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	height_label.size = Vector2(70, 14)
	height_label.position = Vector2(screen.x - 76.0, 4)
	message.add_theme_font_size_override("font_size", 12)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.size = Vector2(160, 90)
	message.position = Vector2((screen.x - 160.0) / 2.0, screen.y * 0.31)
	message.visible = false

	if OS.has_feature("web"):
		tilt = JavaScriptBridge.get_interface("ptmTilt")
	_set_state(State.READY, 0.0)

func _physics_process(delta: float) -> void:
	just_launched = false
	var tapped := Input.is_action_just_pressed("launch") or Input.is_action_just_pressed("parry")

	# After landing: wait a moment, then a tap starts a fresh run.
	if run == Run.OVER:
		over_timer -= delta
		if tapped and over_timer <= 0.0:
			get_tree().reload_current_scene()
		_update_hud()
		return

	if not is_on_floor():
		var pull := gravity if velocity.y < 0.0 else fall_gravity
		var cap := max_fall_speed if hearts > 0 else plummet_speed
		velocity.y = minf(velocity.y + pull * delta, cap)
		velocity.x = _get_steer() * steer_speed
	else:
		velocity.x = 0.0
		if run == Run.WAITING and tapped and _controls_ready():
			_launch()

	move_and_slide()
	position.x = wrapf(position.x, 0.0, world_width)

	if run == Run.FLYING:
		max_rise = maxf(max_rise, start_y - position.y)
		if not left_ground:
			left_ground = not is_on_floor()
		elif is_on_floor():
			if hearts > 0:
				_hurt(ground_bounce)   # the ground counts as a hit, but he gets thrown back up
				left_ground = false
			else:
				_end_run()

	_update_state(delta)
	_update_blink(delta)
	_update_camera(delta)
	_update_hint()
	_update_hud()

# Sideways input from -1 (full left) to 1 (full right). Keys win over tilt.
func _get_steer() -> float:
	var keys := Input.get_axis("ui_left", "ui_right")
	if keys != 0.0:
		return keys
	if tilt == null:
		return 0.0
	var lean := float(tilt.gamma) - tilt_zero
	lean = move_toward(lean, 0.0, dead_zone)
	return clampf(lean / max_tilt, -1.0, 1.0)

# On a phone, wait until tilt is allowed and the sensor is sending data.
func _controls_ready() -> bool:
	if tilt == null:
		return true
	return str(tilt.state) == "granted" and int(tilt.count) > 0

func _launch() -> void:
	velocity.y = -launch_speed
	just_launched = true
	run = Run.FLYING
	left_ground = false
	max_rise = 0.0
	start_y = position.y
	if tilt != null:
		tilt_zero = float(tilt.gamma)   # however he holds the phone now is "level"

func _end_run() -> void:
	run = Run.OVER
	over_timer = restart_delay
	velocity = Vector2.ZERO
	blink_timer = 0.0
	flash_timer = 0.0
	_apply_color()
	square.visible = true
	arc.visible = false
	var height := int(max_rise / pixels_per_meter)
	var new_best := height > best_height
	if new_best:
		best_height = height
	message.text = "Run over\nHeight: %d m\nBest: %d m%s\nTap to go again" % [height, best_height, " (new!)" if new_best else ""]
	message.visible = true

func is_flying() -> bool:
	return run == Run.FLYING

# True while he is coming down. Enemies only matter then: going up, he passes through them.
func is_falling() -> bool:
	return run == Run.FLYING and velocity.y >= 0.0

# Look up while he climbs, look down while he falls so he can see what he is landing on.
func _update_camera(delta: float) -> void:
	var target := fall_look if is_falling() else rise_look
	camera.position.y = lerpf(camera.position.y, target, minf(look_speed * delta, 1.0))

func _update_state(delta: float) -> void:
	timer -= delta
	match state:
		State.READY:
			var can_parry := run == Run.FLYING and hearts > 0 and not just_launched
			if can_parry and Input.is_action_just_pressed("parry"):
				_set_state(State.PARRY, parry_window)
		State.PARRY:
			if timer <= 0.0:
				if Input.is_action_pressed("parry"):
					_set_state(State.GUARD, 0.0)
				else:
					_set_state(State.COOLDOWN, cooldown_time)
		State.GUARD:
			if not Input.is_action_pressed("parry"):
				_set_state(State.COOLDOWN, cooldown_time)
		State.COOLDOWN:
			if timer <= 0.0:
				_set_state(State.READY, 0.0)

func _set_state(new_state: State, duration: float) -> void:
	state = new_state
	timer = duration
	arc.visible = (state == State.PARRY)
	_apply_color()

# The color his state calls for.
func _state_color() -> Color:
	match state:
		State.PARRY:
			return Color("e8c547")
		State.GUARD:
			return Color("4f8fd6")
		State.COOLDOWN:
			return GRAY
	return base_color if hearts > 0 else GRAY   # gray means disarmed

# Solid white during the hit flash, otherwise the color of his state.
func _apply_color() -> void:
	square.color = Color.WHITE if flash_timer > 0.0 else _state_color()

# True while we are in the first slice of the parry window.
func parry_is_perfect() -> bool:
	return state == State.PARRY and (parry_window - timer) <= perfect_window

# Kick him upward, but never slow him down if he is already rising faster.
func boost(strength: float) -> void:
	velocity.y = minf(velocity.y, -strength)

# Called by an enemy that got through: lose a heart, flash white, and pop upward.
# Rising means he passes through enemies, so the pop is also a short safe moment.
func take_hit() -> void:
	if run != Run.FLYING:
		return
	_hurt(hit_pop)

# Lose a heart, flash white, blink, and get kicked upward at this speed.
func _hurt(pop: float) -> void:
	hearts = maxi(hearts - 1, 0)
	blink_timer = blink_time
	flash_timer = flash_time
	velocity.y = minf(velocity.y, -pop)
	_apply_color()

# Called by an enemy that landed on his guard: he keeps the heart but gets no bounce.
func guard_hit() -> void:
	pass

func _update_blink(delta: float) -> void:
	if flash_timer > 0.0:
		flash_timer -= delta
		if flash_timer <= 0.0:
			_apply_color()
	if blink_timer > 0.0:
		blink_timer -= delta
		square.visible = blink_timer <= 0.0 or int(blink_timer * 20.0) % 2 == 0

func _update_hud() -> void:
	for i in heart_icons.size():
		heart_icons[i].visible = i < hearts
	var rise := maxf(start_y - position.y, 0.0) if run == Run.FLYING else 0.0
	height_label.text = "%d m" % int(rise / pixels_per_meter)

# The message above his head while he waits on the ground.
func _update_hint() -> void:
	hint.visible = (run == Run.WAITING)
	if tilt == null:
		hint.text = "Tap or press Up to launch\nArrow keys steer"
		return
	match str(tilt.state):
		"needs-tap":
			hint.text = "Tap to turn on tilt"
		"denied":
			hint.text = "Tilt denied. Close the browser, reopen, and tap again."
		"unsupported":
			hint.text = "This browser has no tilt sensor."
		"granted":
			if int(tilt.count) == 0:
				hint.text = "Waiting for the sensor..."
			else:
				hint.text = "Tap to launch\nLean to steer"
		_:
			hint.text = "Tilt error: " + str(tilt.error)
