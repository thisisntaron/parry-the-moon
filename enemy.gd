extends Area2D

@export var fall_speed := 60.0      # pixels per second, downward
@export var spawn_height := 200.0   # how far above the player it respawns
@export var respawn_delay := 1.0    # seconds before it comes back

var resolved := false
var grace := 0          # physics frames to wait after a respawn
var base_color := Color.RED

@onready var rect: ColorRect = $ColorRect


func _ready() -> void:
	base_color = rect.color
	_respawn()


func _physics_process(delta: float) -> void:
	# Only move while a run is in progress.
	var player = get_tree().get_first_node_in_group("player")
	if player != null and not player.is_flying():
		return
	if resolved:
		return
	if grace > 0:
		grace -= 1      # let Godot's overlap list catch up
		return
	position.y += fall_speed * delta
	_check_contact()


func _check_contact() -> void:
	var player = null
	for area in get_overlapping_areas():
		if area.is_in_group("parry_zone"):
			player = area.get_parent()

	if player != null and player.state == player.State.PARRY:
		if player.parry_is_perfect():
			player.boost(player.perfect_boost)
			_resolve("Perfect parry!", Color("6fe07a"))
		else:
			player.boost(player.normal_boost)
			_resolve("Parried", Color("e8c547"))
	elif player != null and player.state == player.State.GUARD:
		player.guard_hit()
		_resolve("Guarded", Color("4f8fd6"))
	else:
		for body in get_overlapping_bodies():
			if body.is_in_group("player"):
				body.take_hit()
				_resolve("Hit!", Color.WHITE)


func _resolve(message: String, color: Color) -> void:
	resolved = true
	rect.color = color
	print(message)
	await get_tree().create_timer(respawn_delay).timeout
	_respawn()


func _respawn() -> void:
	resolved = false
	grace = 3
	rect.color = base_color
	var player = get_tree().get_first_node_in_group("player")
	if player != null:
		global_position = player.global_position + Vector2(0, -spawn_height)
