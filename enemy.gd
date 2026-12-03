class_name Enemy
extends Area2D

enum Kind { CRITTER, FROG, IMP, ROCK }
enum Phase { SLEEP, WINDUP, LEAP }

# Placeholder look for each kind. Your pixel art replaces these later.
const SIZES := {
	Kind.CRITTER: Vector2(18, 12),
	Kind.FROG: Vector2(14, 14),
	Kind.IMP: Vector2(12, 16),
	Kind.ROCK: Vector2(8, 8),
}
const COLORS := {
	Kind.CRITTER: Color("7a9a3a"),
	Kind.FROG: Color("9b59d0"),
	Kind.IMP: Color("d94040"),
	Kind.ROCK: Color("8a8a8a"),
}

@export var kind := Kind.CRITTER
@export var wake_distance := 260.0   # how close he must be (up or down) for it to notice him
@export var drift_speed := 30.0      # critter: how fast it floats up
@export var windup_time := 0.6       # frog: pause before the leap
@export var leap_speed := 200.0      # frog: how fast it leaps
@export var throw_interval := 1.6    # imp: seconds between rocks
@export var rock_speed := 110.0      # imp: how fast a rock flies

var resolved := false
var awake := false
var phase := Phase.SLEEP
var timer := 0.0
var velocity := Vector2.ZERO
var base_color := Color.WHITE

@onready var rect: ColorRect = $ColorRect


func _ready() -> void:
	var size: Vector2 = SIZES[kind]
	base_color = COLORS[kind]
	rect.color = base_color
	rect.size = size
	rect.position = -size / 2.0
	var shape := RectangleShape2D.new()
	shape.size = size
	$CollisionShape2D.shape = shape
	if kind == Kind.IMP:
		timer = throw_interval * 0.5   # the first rock comes sooner


func _physics_process(delta: float) -> void:
	if resolved:
		return
	var player = get_tree().get_first_node_in_group("player")
	if player == null or not player.is_flying():
		return

	var below: float = player.global_position.y - global_position.y   # positive when he is under it
	var falling: bool = player.is_falling()
	# Enemies only notice him while he is coming down and close.
	var alert: bool = falling and absf(below) < wake_distance
	match kind:
		Kind.CRITTER:
			_critter(delta, alert)
		Kind.FROG:
			_frog(delta, alert, player)
		Kind.IMP:
			_imp(delta, alert, player)
		Kind.ROCK:
			_rock(delta, player)

	# Going up he passes through everything. Only a falling him can land on or get hit by them.
	if not resolved and falling:
		_check_contact()


# Shell critter: sleeps on its ledge, then drifts slowly upward.
func _critter(delta: float, alert: bool) -> void:
	if not awake and alert:
		awake = true
	if awake:
		position.y -= drift_speed * delta


# Spring frog: wakes, flickers while it crouches, then leaps where he is heading.
func _frog(delta: float, alert: bool, player) -> void:
	match phase:
		Phase.SLEEP:
			if alert:
				phase = Phase.WINDUP
				timer = windup_time
		Phase.WINDUP:
			timer -= delta
			rect.color = base_color.lightened(0.5) if int(timer * 10.0) % 2 == 0 else base_color
			if timer <= 0.0:
				rect.color = base_color
				phase = Phase.LEAP
				velocity = _aim_at(player, leap_speed) * leap_speed
				timer = 3.0
		Phase.LEAP:
			global_position += velocity * delta
			timer -= delta
			if timer <= 0.0:
				queue_free()


# Slingshot imp: while he is falling nearby, throws a rock now and then.
func _imp(delta: float, alert: bool, player) -> void:
	if not alert:
		rect.color = base_color
		return
	timer -= delta
	rect.color = base_color.lightened(0.5) if timer < 0.3 else base_color   # warning flash
	if timer <= 0.0:
		timer = throw_interval
		_throw_rock(player)


func _throw_rock(player) -> void:
	var rock = load("res://enemy.tscn").instantiate()
	rock.kind = Kind.ROCK
	rock.velocity = _aim_at(player, rock_speed) * rock_speed
	get_tree().current_scene.add_child(rock)
	rock.global_position = global_position


# A rock just flies straight until it leaves the screen.
func _rock(delta: float, player) -> void:
	global_position += velocity * delta
	timer += delta
	if timer > 4.0 or global_position.x < -20.0 or global_position.x > player.world_width + 20.0:
		queue_free()



# Direction toward where he will be when something of this speed arrives.
func _aim_at(player, speed: float) -> Vector2:
	var distance := global_position.distance_to(player.global_position)
	var predicted: Vector2 = player.global_position + player.velocity * (distance / speed)
	return (predicted - global_position).normalized()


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


# Flash a color for a moment, then vanish for good.
func _resolve(message: String, color: Color) -> void:
	resolved = true
	rect.color = color
	print(message)
	await get_tree().create_timer(0.25).timeout
	queue_free()
