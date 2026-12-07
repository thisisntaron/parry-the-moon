class_name Enemy
extends Area2D

enum Kind { CRITTER, FROG, IMP, ROCK, BIRD, JET, ROCKET, ALIEN, SHIP, BALLOON }
enum Phase { SLEEP, WINDUP, LEAP }

# Placeholder look for each kind. Your pixel art replaces these later.
const SIZES := {
	Kind.CRITTER: Vector2(12, 12) * Metrics.ART,
	Kind.FROG: Vector2(12, 12) * Metrics.ART,
	Kind.IMP: Vector2(11, 13) * Metrics.ART,
	Kind.ROCK: Vector2(8, 8) * Metrics.ART,
	Kind.BIRD: Vector2(13, 9) * Metrics.ART,
	Kind.JET: Vector2(26, 16) * Metrics.ART,
	Kind.ROCKET: Vector2(10, 5) * Metrics.ART,
	Kind.ALIEN: Vector2(26, 20) * Metrics.ART,
	Kind.SHIP: Vector2(28, 18) * Metrics.ART,
	Kind.BALLOON: Vector2(9, 9) * Metrics.ART,
}
const COLORS := {
	Kind.CRITTER: Palette.TEAL,
	Kind.FROG: Palette.MAROON,
	Kind.IMP: Palette.CRIMSON,
	Kind.ROCK: Palette.DEEP,
	Kind.BIRD: Palette.PINK,
	Kind.JET: Palette.BLUSH,
	Kind.ROCKET: Palette.ROSE,
	Kind.ALIEN: Palette.ICE,
	Kind.SHIP: Palette.WHITE,
	Kind.BALLOON: Palette.ROSE,
}

# Real art for the kinds that have it. Kinds not listed here keep their colored square.
const TEXTURES := {
	Kind.ROCK: preload("res://art/rock.png"),
	Kind.ROCKET: preload("res://art/rocket.png"),
	Kind.FROG: preload("res://art/frog.png"),
	Kind.CRITTER: preload("res://art/critter.png"),
	Kind.BIRD: preload("res://art/bird.png"),
	Kind.IMP: preload("res://art/imp.png"),
	Kind.BALLOON: preload("res://art/balloon.png"),
	Kind.JET: preload("res://art/jet.png"),
	Kind.ALIEN: preload("res://art/alien.png"),
	Kind.SHIP: preload("res://art/ship.png"),
}
# Art that holds several frames: how many columns and rows the sheet has. Frames are numbered
# left to right, then top to bottom (0 is the top left).
const FRAMES := {
	Kind.FROG: Vector2i(3, 1),     # chilling, getting ready, jumping (one per phase)
	Kind.CRITTER: Vector2i(3, 1),  # idle, then two walking frames that take turns
	Kind.BIRD: Vector2i(2, 1),     # wings up, wings down
	Kind.IMP: Vector2i(2, 2),      # idle, wind up (rock in hand), throw
	Kind.BALLOON: Vector2i(2, 2),  # slight left, further left, full right, slight right
	Kind.SHIP: Vector2i(2, 1),     # the two flame poses, which take turns
}
# Art whose hit area is not in the middle of its canvas: how far to slide the art so the
# part that can hurt him sits on the hitbox. The balloon's body and the saucer sit above their
# canvas middles.
const ART_OFFSETS := {
	Kind.BALLOON: Vector2(0, 3) * Metrics.ART,
	Kind.ALIEN: Vector2(0, 4) * Metrics.ART,   # doubled with the art
}

# Art drawn bigger than its canvas: the jet and the ship are shown at twice their size. Whole
# numbers keep the pixels square. The hitboxes in SIZES above are doubled to match.
const ART_SCALE := {
	Kind.JET: 2.0,
	Kind.SHIP: 2.0,
	Kind.ALIEN: 2.0,
}

@export var kind := Kind.CRITTER
@export var wake_distance := 400.0 * Metrics.K   # how close he must be (up or down) for it to notice him
@export var drift_speed := 30.0 * Metrics.K      # critter: how fast it floats up
@export var walk_frame_time := 0.25  # critter: seconds each walking frame shows
@export var windup_time := 0.6       # frog: pause before the leap
@export var leap_speed := 260.0 * Metrics.K      # frog: how fast it leaves the ground
@export var leap_gravity := 220.0 * Metrics.K    # frog: how hard it is pulled back down, so every leap has an apex
@export var throw_interval := 1.6    # imp: seconds between rocks
@export var warning_time := 0.4      # imp: seconds of wind up pose before the throw
@export var throw_pose_time := 0.25  # imp: seconds the throw pose shows after the rock leaves
@export var rock_speed := 110.0 * Metrics.K      # imp: how fast a rock flies
@export var bird_speed := 70.0 * Metrics.K       # bird: how fast it flies across
@export var flap_time := 0.2         # bird: seconds each wing pose shows
@export var ship_speed := 130.0 * Metrics.K      # rocket ship: how fast it flies across
@export var flame_time := 0.1        # rocket ship: seconds each flame pose shows
@export var weave_width := 40.0 * Metrics.K      # alien: how far it swings left and right
@export var weave_speed := 2.0       # alien: how fast it swings
@export var balloon_speed := 22.0 * Metrics.K     # balloon: how fast it drifts sideways
@export var balloon_bob := 8.0 * Metrics.K        # balloon: how far it bobs up and down
@export var jet_interval := 2.4      # jet: seconds between rockets
@export var jet_speed := 40.0 * Metrics.K        # jet: how fast it cruises across while it shoots
@export var rocket_speed := 130.0 * Metrics.K    # jet's rocket: how fast it flies
@export var rocket_turn := 1.6       # jet's rocket: how fast it can turn toward him (radians per second)

var resolved := false
var awake := false
var phase := Phase.SLEEP
var timer := 0.0
var velocity := Vector2.ZERO
var base_color := Color.WHITE
var dir := 1.0           # bird and ship: 1 flies right, -1 flies left
var home_x := 0.0        # alien: the middle of its swing
var weave_t := 0.0
var home_y := 0.0        # balloon: the middle of its bobbing
var sprite: Sprite2D = null   # the art, when this kind has some
var throw_pose_left := 0.0    # imp: counts down while the throw pose shows

@onready var rect: ColorRect = $ColorRect


func _ready() -> void:
	var size: Vector2 = SIZES[kind]
	base_color = COLORS[kind]
	rect.color = base_color
	rect.size = size
	rect.position = -size / 2.0
	Palette.add_outline(rect)
	var shape := RectangleShape2D.new()
	shape.size = size
	$CollisionShape2D.shape = shape
	if TEXTURES.has(kind):
		sprite = Sprite2D.new()
		sprite.texture = TEXTURES[kind]
		var grid: Vector2i = FRAMES.get(kind, Vector2i(1, 1))
		sprite.hframes = grid.x
		sprite.vframes = grid.y
		sprite.position = ART_OFFSETS.get(kind, Vector2.ZERO)
		sprite.scale = Vector2.ONE * ART_SCALE.get(kind, 1.0) * Metrics.ART
		add_child(sprite)
		rect.visible = false   # the square only comes back for the hit flash
	if kind == Kind.BIRD:
		timer = randf() * flap_time * 2.0   # so a flock does not flap in step
	if kind == Kind.IMP:
		timer = throw_interval * 0.5   # the first rock comes sooner
	if kind == Kind.JET:
		timer = jet_interval * 0.5     # so does the first rocket
	if kind == Kind.BALLOON:
		home_y = global_position.y
		weave_t = randf() * TAU           # so a group of balloons does not bob in step
	if kind == Kind.ROCKET:
		rotation = velocity.angle()    # the art points right, so turn it the way it flies

func _physics_process(delta: float) -> void:
	if resolved:
		return
	var player = get_tree().get_first_node_in_group("player")
	if player == null or not player.is_flying():
		return

	var below: float = player.global_position.y - global_position.y   # positive when he is under it
	var falling: bool = player.is_falling()
	# Enemies only notice him while he is coming down and close.
	var alert: bool = absf(below) < wake_distance
	match kind:
		Kind.CRITTER:
			_critter(delta, alert)
		Kind.FROG:
			_frog(delta, alert, player)
		Kind.IMP:
			_shooter(delta, alert, player, throw_interval, Kind.ROCK, rock_speed)
		Kind.JET:
			_shooter(delta, alert, player, jet_interval, Kind.ROCKET, rocket_speed)
		Kind.ROCK:
			_rock(delta, player)
		Kind.ROCKET:
			_rocket(delta, player)
		Kind.BIRD:
			_flyer(delta, alert, player, bird_speed)
		Kind.SHIP:
			_flyer(delta, alert, player, ship_speed)
		Kind.ALIEN:
			_alien(delta, alert)
		Kind.BALLOON:
			_balloon(delta, player)

	# Going up he can parry or guard what he touches, but nothing can hurt him.
	# A disarmed him just plummets: nothing can touch him any more.
	if not resolved and player.hearts > 0:
		_check_contact(falling)


# Shell critter: sleeps on its ledge, then drifts slowly upward.
func _critter(delta: float, alert: bool) -> void:
	if not awake and alert:
		awake = true
	if awake:
		position.y -= drift_speed * delta
		# Frames 1 and 2 are the two walking poses: swap between them as time passes.
		timer += delta
		sprite.frame = 1 + int(timer / walk_frame_time) % 2


# Spring frog: wakes, flickers while it crouches, then leaps where he is heading.
func _frog(delta: float, alert: bool, player) -> void:
	# Frame 0 chilling, 1 getting ready, 2 jumping. The first two face right, so flip them
	# when he is on the frog's left. The jump frame is a front view, so it never flips.
	sprite.flip_h = player.global_position.x < global_position.x and phase != Phase.LEAP
	match phase:
		Phase.SLEEP:
			sprite.frame = 0
			if alert:
				phase = Phase.WINDUP
				timer = windup_time
		Phase.WINDUP:
			sprite.frame = 1
			timer -= delta
			if timer <= 0.0:
				phase = Phase.LEAP
				sprite.frame = 2
				sprite.flip_h = false
				velocity = _aim_at(player, leap_speed) * leap_speed
				timer = 12.0
		Phase.LEAP:
			# A real jump: gravity bends the path, so it rises, reaches an apex, and falls back.
			velocity.y += leap_gravity * delta
			global_position += velocity * delta
			global_position.x = wrapf(global_position.x, 0.0, player.world_width)   # leaves one edge, comes back the other
			timer -= delta
			# It is gone once it has fallen well below him (or after a long time, as a backstop).
			if timer <= 0.0 or global_position.y > player.global_position.y + 450.0 * Metrics.K:
				queue_free()


# Imp and jet: while he is falling nearby, shoot something at him now and then.
func _shooter(delta: float, alert: bool, player, interval: float, shot_kind: int, shot_speed: float) -> void:
	if kind == Kind.JET:
		# A jet cruises across the sky (around the screen edge like birds) while it shoots.
		if not awake and alert:
			awake = true
		if awake:
			global_position.x = wrapf(global_position.x + dir * jet_speed * delta, 0.0, player.world_width)
	if sprite != null:
		# The art faces right. The imp turns to face him, but a jet faces the way it flies.
		if kind == Kind.JET:
			sprite.flip_h = dir < 0.0
		else:
			sprite.flip_h = player.global_position.x < global_position.x
		throw_pose_left -= delta
	if not alert:
		rect.color = base_color
		if kind == Kind.IMP:
			sprite.frame = 0   # idle
		return
	timer -= delta
	var warning: bool = timer < 0.3
	rect.color = base_color.lightened(0.5) if warning else base_color   # warning flash (squares)
	if kind == Kind.IMP:
		# 2 throw (just let go), 1 wind up (the warning), 0 idle in between.
		sprite.frame = 2 if throw_pose_left > 0.0 else (1 if timer < warning_time else 0)
	elif sprite != null:
		# A jet has one frame, so its warning is a flicker of brightness before it fires.
		sprite.modulate = Color(2.0, 2.0, 2.0) if warning and int(timer * 20.0) % 2 == 0 else Color.WHITE
	if timer <= 0.0:
		timer = interval
		throw_pose_left = throw_pose_time
		var shot = load("res://enemy.tscn").instantiate()
		shot.kind = shot_kind
		shot.velocity = _aim_at(player, shot_speed) * shot_speed
		get_tree().current_scene.add_child(shot)
		shot.global_position = global_position


# A rock just flies straight until it leaves the screen.
func _rock(delta: float, player) -> void:
	global_position += velocity * delta
	timer += delta
	if timer > 4.0 or global_position.x < -20.0 or global_position.x > player.world_width + 20.0:
		queue_free()


# A rocket bends toward him, but only so fast, so a sideways dodge can shake it.
func _rocket(delta: float, player) -> void:
	var want: Vector2 = (player.global_position - global_position).normalized()
	var heading := velocity.normalized()
	var turn := clampf(heading.angle_to(want), -rocket_turn * delta, rocket_turn * delta)
	velocity = heading.rotated(turn) * rocket_speed
	rotation = velocity.angle()   # nose follows the heading, and the hitbox turns with it
	global_position += velocity * delta
	timer += delta
	if timer > 4.0 or global_position.x < -20.0 or global_position.x > player.world_width + 20.0:
		queue_free()


# Bird and rocket ship: hang in the sky until he comes near, then fly around the screen forever.
func _flyer(delta: float, alert: bool, player, speed: float) -> void:
	if not awake and alert:
		awake = true
	if kind == Kind.BIRD:
		# Flap all the time (a bird hovering still looks alive), and face the way it flies.
		# The art faces right, so flip it when it flies left.
		timer += delta
		sprite.frame = int(timer / flap_time) % 2
		sprite.flip_h = dir < 0.0
	if kind == Kind.SHIP:
		# The ship art points up. Turn it a quarter turn (exact for pixel art) so the nose leads,
		# and swap the two flame poses so the exhaust flickers.
		sprite.rotation = dir * PI / 2.0
		timer += delta
		sprite.frame = int(timer / flame_time) % 2
	if awake:
		global_position.x = wrapf(global_position.x + dir * speed * delta, 0.0, player.world_width)


# Alien: hangs in the sky until he comes near, then swings left and right.
func _alien(delta: float, alert: bool) -> void:
	if not awake and alert:
		awake = true
		home_x = global_position.x
	if awake:
		weave_t += delta * weave_speed
		global_position.x = home_x + sin(weave_t) * weave_width


# Balloon: always drifting sideways around the screen, bobbing gently up and down.
func _balloon(delta: float, player) -> void:
	weave_t += delta * 1.5
	global_position.x = wrapf(global_position.x + dir * balloon_speed * delta, 0.0, player.world_width)
	global_position.y = home_y + sin(weave_t) * balloon_bob
	# Lean with the sway. The sheet's frames: 0 slight left, 1 further left, 2 full right,
	# 3 slight right. Going through one sway they play 3, 2, 3, 0, 1, 0 and around again.
	var lean := cos(weave_t)
	if lean > 0.66:
		sprite.frame = 2
	elif lean > 0.0:
		sprite.frame = 3
	elif lean > -0.66:
		sprite.frame = 0
	else:
		sprite.frame = 1


# Direction toward where he will be when something of this speed arrives.
func _aim_at(player, speed: float) -> Vector2:
	var distance := global_position.distance_to(player.global_position)
	var predicted: Vector2 = player.global_position + player.velocity * (distance / speed)
	return (predicted - global_position).normalized()


func _check_contact(falling: bool = true) -> void:
	var player = null
	for area in get_overlapping_areas():
		if area.is_in_group("parry_zone"):
			player = area.get_parent()

	# Parry and guard only count for enemies completely below his feet.
	var under := false
	if player != null:
		var feet: float = player.square.global_position.y + player.square.size.y
		var top: float = global_position.y - (SIZES[kind] as Vector2).y / 2.0
		under = top >= feet - 1.0

	if under and player.state == player.State.PARRY:
		if player.parry_is_perfect():
			player.boost(player.perfect_boost)
			player.parry_reward(true)
			_resolve("Perfect parry!", Palette.TEAL)
		else:
			player.boost(player.normal_boost)
			player.parry_reward(false)
			_resolve("Parried", Palette.BLUSH)
	elif under and player.state == player.State.GUARD:
		player.guard_hit()
		_resolve("Guarded", Palette.AQUA)
	elif falling and not Cheats.godmode:
		for body in get_overlapping_bodies():
			if body.is_in_group("player"):
				body.take_hit()
				_resolve("Hit!", Palette.WHITE)


# Flash white for a blink, then burst into bits and vanish for good.
# The color says how it ended: a perfect parry gets a bigger, brighter burst.
func _resolve(message: String, color: Color) -> void:
	resolved = true
	print(message)
	if sprite != null:
		sprite.material = _flash_material()   # the art goes solid white
	else:
		rect.visible = true
		rect.color = Palette.WHITE   # kinds without art yet flash their square
	await get_tree().create_timer(0.08).timeout
	var perfect := message == "Perfect parry!"
	var colors: Array = [color, Palette.WHITE, Palette.ICE] if perfect else [color, Palette.WHITE]
	Burst.spawn(get_tree().current_scene, global_position, colors, 10 if perfect else 6, 110.0 * Metrics.K if perfect else 70.0 * Metrics.K)
	queue_free()


# A material that paints every pixel of the art white.
func _flash_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	COLOR = vec4(1.0, 1.0, 1.0, c.a);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat
