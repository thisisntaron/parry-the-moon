extends CharacterBody2D

enum State { READY, PARRY, GUARD, COOLDOWN }

@export var gravity := 400.0        # how fast he speeds up downward
@export var launch_speed := 600.0   # how fast he leaves the ground
@export var parry_window := 0.15    # seconds a parry stays active
@export var perfect_window := 0.06  # the first slice of the window that counts as perfect
@export var cooldown_time := 0.25   # lockout after a missed parry or a guard
@export var perfect_boost := 500.0  # upward speed from a perfect parry
@export var normal_boost := 300.0   # upward speed from a late parry
@export var steer_speed := 260.0    # top sideways speed in pixels per second
@export var max_tilt := 15.0        # degrees of lean (past the dead zone) for full speed
@export var dead_zone := 4.0        # degrees of lean near level that count as level
@export var world_width := 180.0    # screen width, used to wrap around the edges

var state := State.READY
var timer := 0.0
var base_color := Color.WHITE
var tilt = null           # the browser's window.ptmTilt object, or null when not in a browser
var tilt_zero := 0.0      # the lean angle that counts as level
var just_launched := false

@onready var square: ColorRect = $ColorRect
@onready var arc: ColorRect = $Arc
@onready var hint: Label = $Hint

func _ready() -> void:
	add_to_group("player")
	$ParryZone.add_to_group("parry_zone")
	base_color = square.color
	hint.add_theme_font_size_override("font_size", 10)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.size = Vector2(150, 40)
	hint.position = Vector2(-75, -100)
	if OS.has_feature("web"):
		tilt = JavaScriptBridge.get_interface("ptmTilt")
	_set_state(State.READY, 0.0)

func _physics_process(delta: float) -> void:
	just_launched = false
	if not is_on_floor():
		velocity.y += gravity * delta
		velocity.x = _get_steer() * steer_speed
	else:
		velocity.x = 0.0
		var wants_launch := Input.is_action_just_pressed("launch") or Input.is_action_just_pressed("parry")
		if wants_launch and _controls_ready():
			_launch()

	move_and_slide()
	position.x = wrapf(position.x, 0.0, world_width)
	_update_state(delta)
	_update_hint()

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
	if tilt != null:
		tilt_zero = float(tilt.gamma)   # however he holds the phone now is "level"

func _update_state(delta: float) -> void:
	timer -= delta
	match state:
		State.READY:
			if Input.is_action_just_pressed("parry") and not just_launched:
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
	match state:
		State.READY:
			square.color = base_color
		State.PARRY:
			square.color = Color("e8c547")
		State.GUARD:
			square.color = Color("4f8fd6")
		State.COOLDOWN:
			square.color = Color("555566")

# True while we are in the first slice of the parry window.
func parry_is_perfect() -> bool:
	return state == State.PARRY and (parry_window - timer) <= perfect_window

# Kick him upward, but never slow him down if he is already rising faster.
func boost(strength: float) -> void:
	velocity.y = minf(velocity.y, -strength)

# The message above his head while he stands on the ground.
func _update_hint() -> void:
	hint.visible = is_on_floor()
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
