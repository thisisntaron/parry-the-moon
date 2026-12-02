extends CharacterBody2D

enum State { READY, PARRY, GUARD, COOLDOWN }

@export var gravity := 400.0        # how fast he speeds up downward
@export var launch_speed := 600.0   # how fast he leaves the ground
@export var parry_window := 0.15    # seconds a parry stays active
@export var perfect_window := 0.05  # the first slice of the window that counts as perfect
@export var cooldown_time := 0.25   # lockout after a missed parry or a guard
@export var perfect_boost := 400.0  # upward speed from a perfect parry
@export var normal_boost := 200.0   # upward speed from a late parry

var state := State.READY
var timer := 0.0
var base_color := Color.WHITE

@onready var square: ColorRect = $ColorRect
@onready var arc: ColorRect = $Arc

func _ready() -> void:
	add_to_group("player")
	$ParryZone.add_to_group("parry_zone")
	base_color = square.color
	_set_state(State.READY, 0.0)

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	elif Input.is_action_just_pressed("launch"):
		velocity.y = -launch_speed

	move_and_slide()
	_update_state(delta)

func _update_state(delta: float) -> void:
	timer -= delta
	match state:
		State.READY:
			if Input.is_action_just_pressed("parry"):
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
