extends CharacterBody2D

@export var gravity := 400.0       # how fast he speeds up downward
@export var launch_speed := 600.0  # how fast he leaves the ground

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y += gravity * delta
	elif Input.is_action_just_pressed("parry"):
		velocity.y = -launch_speed

	move_and_slide()
