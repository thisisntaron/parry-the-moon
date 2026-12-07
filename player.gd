extends CharacterBody2D

enum State { READY, PARRY, GUARD, COOLDOWN }
enum Run { WAITING, FLYING, OVER }

@export var gravity := 400.0 * Metrics.K        # how fast he slows down while rising
@export var fall_gravity := 260.0 * Metrics.K   # how fast he speeds up while falling (lower is floatier)
@export var launch_speed := 900.0 * Metrics.K   # how fast he leaves the ground at full power
@export var use_meter := true       # launching is a timing game; turn off to launch at full power on a tap
@export var max_fall_speed := 420.0 * Metrics.K # he never falls faster than this, so landings stay possible
@export var plummet_speed := 1000.0 * Metrics.K # once disarmed, he drops this fast (nothing can touch him)
@export var plummet_gravity := 1200.0 * Metrics.K # and he speeds up this hard while disarmed
@export var parry_window := 0.15    # seconds a parry stays active
@export var perfect_window := 0.06  # the first slice of the window that counts as perfect
@export var cooldown_time := 0.25   # lockout after a missed parry or a guard
@export var perfect_boost := 500.0 * Metrics.K  # upward speed from a perfect parry
@export var normal_boost := 300.0 * Metrics.K   # upward speed from a late parry
@export var steer_speed := 260.0 * Metrics.K    # top sideways speed in pixels per second
@export var max_tilt := 10.0        # degrees of lean (past the dead zone) for full speed
@export var dead_zone := 2.0        # degrees of lean near level that count as level
@export var godmode_climb := 250.0 * Metrics.K  # cheat: how fast he rises with godmode on
@export var max_hearts := 3         # hits he can take before he is disarmed
@export var blink_time := 0.5       # seconds he blinks after a hit
@export var flash_time := 0.15      # seconds he is solid white right after a hit
@export var hit_pop := 220.0 * Metrics.K        # upward kick from a hit (about 60 px of height)
@export var pixels_per_meter := 10.0 * Metrics.K   # how many pixels of climbing count as 1 m
@export var coins_per_meter := 0.1  # coins for height (0.1 is 1 coin per 10 m)
@export var coin_rate := 0.6        # multiplies all coins earned in a run (lower means slower)
@export var normal_parry_coins := 1   # coins for a late parry
@export var perfect_parry_coins := 2  # coins for a perfect parry
@export var restart_delay := 0.6    # seconds after the run ends before the game over buttons appear
@export var disarmed_end_delay := 1.2   # with no hearts left, the run ends after falling this long
@export var rise_look := -75.0 * Metrics.K      # camera sits this far above him while he rises (negative is up)
@export var fall_look := 75.0 * Metrics.K       # camera sits this far below him while he falls
@export var zone_size := Vector2(40, 40) * Metrics.ART   # the parry zone: wide and tall, centered a bit below him
@export var zone_center := 12.0 * Metrics.ART     # how far below his middle the zone's center sits (used when the sword has no smear art)
@export var zone_top := 5.0 * Metrics.ART         # with smear art: how far below his middle the zone's top edge is (his hands)
@export var look_speed := 5.0       # how quickly the camera swings between the two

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
var meter: LaunchMeter
var launch_power := 1.0   # how hard the last launch was, from 0 to 1
var parry_coins := 0      # coins earned from parries this run
var coin_label: Label
var disarmed_fall := 0.0   # how long he has been falling with no hearts
var menu_button: Button    # game over: back to the title screen
var cheat_label: Label     # says CHEATS ON while a cheat is active
var end_button: Button     # godmode never ends a run by itself, so this ends it
var over_panel: Control   # the game over buttons
var over_dim: ColorRect   # darkens the screen behind the game over text
var retry_button: Button
var shop_button: Button
var sprite: Sprite2D      # the swordsman's art, a child of the square so it blinks with it
var sword_sprite: Sprite2D   # the sword he holds, drawn in front of him
var smear_sprite: Sprite2D   # the sword's smear, shown while a parry is active (optional art)

# His four poses are the four frames of art/swordsman.png, in this order.
const POSE_IDLE := 0
const POSE_UP := 1
const POSE_DOWN := 2
const POSE_PARRY := 3
const POSE_HURT := 4
# Where his sword hand is in each frame (the pixel boundary at the middle of his 2x2 fist),
# and whether the sword is drawn flipped upside down (blade up) in that pose.
const SWORD_HANDS := [Vector2(13, 11), Vector2(13, 13), Vector2(13, 9), Vector2(), Vector2(14, 7)]
const SWORD_FLIPS := [true, false, true, false, true]   # the parry slot is unused (the smear replaces the sword)
var sprite_mat: ShaderMaterial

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
	Upgrades.apply_to_player(self)   # shop upgrades: more hearts, stronger launch
	var sword := Swords.current()    # the equipped sword can change the parry window and zone
	parry_window += sword["window_bonus"]
	zone_size *= sword["zone_scale"]
	# If the sword has smear art, the art IS the parry zone: its canvas size is the hit area.
	var smear_path: String = sword.get("smear", "")
	if smear_path != "" and ResourceLoader.exists(smear_path):
		zone_size = (load(smear_path) as Texture2D).get_size() * Metrics.ART
		zone_center = zone_top + zone_size.y / 2.0
	hearts = max_hearts
	square.color = Palette.BLUSH
	base_color = square.color
	_setup_sprite()
	move_child(arc, 0)   # the see-through parry box draws behind him, so it never washes out his sword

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
	arc.color = Color(1.0, 1.0, 1.0, 0.45)
	arc.position = Vector2(-zone_size.x / 2.0, 8.0 * Metrics.ART)
	arc.size = Vector2(zone_size.x, zone_bottom - 8.0 * Metrics.ART)

	Palette.outline(hint)
	hint.add_theme_font_size_override("font_size", 16)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.size = Vector2(200, 80)
	hint.add_theme_constant_override("line_spacing", -4)
	hint.position = Vector2(-100, -150)

	heart_icons = [heart1, heart2, heart3]
	while heart_icons.size() < max_hearts:   # extra hearts from the shop get their own icons
		var extra := ColorRect.new()
		$HUD.add_child(extra)
		heart_icons.append(extra)
	for i in heart_icons.size():
		var icon: ColorRect = heart_icons[i]
		icon.color = Palette.ROSE
		icon.size = Vector2(10, 10)
		icon.position = Vector2(6 + i * 14, 6)
	Palette.outline(height_label)
	height_label.add_theme_font_size_override("font_size", 16)
	height_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	height_label.size = Vector2(90, 20)
	height_label.position = Vector2(screen.x - 96.0, 2)
	Palette.outline(message)
	message.add_theme_font_size_override("font_size", 16)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.size = Vector2(210, 110)
	message.position = Vector2((screen.x - 210.0) / 2.0, screen.y * 0.07)
	message.add_theme_constant_override("line_spacing", -6)
	message.visible = false

	# A dark layer behind the game over text, so it can be read over anything.
	over_dim = ColorRect.new()
	over_dim.color = Color(0.0, 0.0, 0.0, 0.55)
	over_dim.size = screen
	over_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over_dim.visible = false
	$HUD.add_child(over_dim)
	$HUD.move_child(over_dim, message.get_index())   # sits just under the message text

	# The two buttons on the game over screen. They stay hidden until the run ends.
	over_panel = Control.new()
	over_panel.theme = UITheme.make()
	over_panel.size = screen
	over_panel.visible = false
	$HUD.add_child(over_panel)
	retry_button = Button.new()
	retry_button.text = "TRY AGAIN"
	retry_button.size = Vector2(140, 30)
	retry_button.position = Vector2((screen.x - 140.0) / 2.0, screen.y * 0.52)
	retry_button.pressed.connect(_on_retry)
	over_panel.add_child(retry_button)
	shop_button = Button.new()
	shop_button.text = "SHOP"
	shop_button.size = Vector2(140, 30)
	shop_button.position = Vector2((screen.x - 140.0) / 2.0, screen.y * 0.52 + 38.0)
	shop_button.pressed.connect(_on_shop)
	over_panel.add_child(shop_button)
	menu_button = Button.new()
	menu_button.text = "MAIN MENU"
	menu_button.size = Vector2(140, 30)
	menu_button.position = Vector2((screen.x - 140.0) / 2.0, screen.y * 0.52 + 76.0)
	menu_button.pressed.connect(_on_main_menu)
	over_panel.add_child(menu_button)

	# Coins and best height, top left under the hearts.
	Save.ensure_loaded()
	coin_label = Label.new()
	Palette.outline(coin_label)
	coin_label.add_theme_font_size_override("font_size", 16)
	coin_label.position = Vector2(6.0, 20.0)
	coin_label.size = Vector2(150.0, 40.0)
	$HUD.add_child(coin_label)

	# While a cheat is on: a reminder, and (with godmode) a button to end the run.
	if Cheats.any_on():
		cheat_label = Label.new()
		Palette.outline(cheat_label)
		cheat_label.text = "CHEATS ON"
		cheat_label.add_theme_font_size_override("font_size", 16)
		cheat_label.position = Vector2(6.0, 66.0)
		cheat_label.size = Vector2(150.0, 20.0)
		cheat_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		$HUD.add_child(cheat_label)
	if Cheats.godmode:
		end_button = Button.new()
		end_button.theme = UITheme.make()
		end_button.text = "END"
		end_button.size = Vector2(56.0, 22.0)
		end_button.position = Vector2(screen.x - 62.0, 26.0)
		end_button.pressed.connect(_end_run)
		$HUD.add_child(end_button)

	# The launch meter lives on the HUD, near the bottom of the screen.
	meter = LaunchMeter.new()
	meter.size = Vector2(120.0, 12.0)
	meter.position = Vector2((screen.x - 120.0) / 2.0, screen.y - 44.0)
	Upgrades.apply_to_meter(meter)   # shop upgrades: wider green zone, slower needle
	meter.finished.connect(_on_meter_finished)
	$HUD.add_child(meter)

	if OS.has_feature("web"):
		tilt = JavaScriptBridge.get_interface("ptmTilt")
	_set_state(State.READY, 0.0)

# The square stays as an invisible stand-in (it carries the size, the blinking and the state color).
# The art is a child of it, so it blinks together with it.
func _setup_sprite() -> void:
	square.self_modulate = Color(1, 1, 1, 0)
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform vec4 tint : source_color = vec4(1.0);
uniform float amount = 0.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float outline = step(c.r + c.g + c.b, 0.01);
	c.rgb = mix(c.rgb, tint.rgb, amount * (1.0 - outline));
	COLOR = c;
}
"""
	sprite_mat = ShaderMaterial.new()
	sprite_mat.shader = shader
	# The art is a sheet of five 16x16 frames side by side: idle, going up, going down, parry, hurt.
	sprite = Sprite2D.new()
	sprite.texture = preload("res://art/swordsman.png")
	sprite.hframes = 5
	sprite.frame = POSE_IDLE
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.material = sprite_mat
	sprite.position = square.size / 2.0
	sprite.scale = Vector2.ONE * Metrics.ART
	square.add_child(sprite)

	# The sword is its own sprite, drawn in front of him and moved to his hand for each pose.
	# Its art is 10 wide with a 2 pixel grip in the top 3 rows. The tint material is shared.
	sword_sprite = Sprite2D.new()
	sword_sprite.texture = load(Swords.current()["art"])
	sword_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sword_sprite.material = sprite_mat
	sword_sprite.centered = false
	sword_sprite.scale = Vector2.ONE * Metrics.ART
	square.add_child(sword_sprite)

	# Optional: if the equipped sword has smear art, it fills the parry zone while a parry is active.
	var smear_path: String = Swords.current().get("smear", "")
	if smear_path != "" and ResourceLoader.exists(smear_path):
		smear_sprite = Sprite2D.new()
		smear_sprite.texture = load(smear_path)
		smear_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		smear_sprite.position = Vector2(0.0, zone_center)   # the zone is centered here, relative to him
		smear_sprite.visible = false
		smear_sprite.scale = Vector2.ONE * Metrics.ART
		add_child(smear_sprite)
		move_child(smear_sprite, 0)   # behind him, so his hands stay on top
	_update_pose()
	_apply_color()

func _physics_process(delta: float) -> void:
	just_launched = false
	var tapped := Input.is_action_just_pressed("launch") or Input.is_action_just_pressed("parry")

	# When the run is over: wait a moment, then show the buttons.
	# The wait means a late tap cannot hit one by accident. On a keyboard, Up tries again.
	if run == Run.OVER:
		over_timer -= delta
		if over_timer <= 0.0:
			over_panel.visible = true
			if Input.is_action_just_pressed("launch"):
				_on_retry()
		_update_hud()
		return

	if Cheats.godmode and run == Run.FLYING:
		# Cheat: no gravity. He climbs at a steady speed and steers like normal.
		velocity.y = -godmode_climb
		velocity.x = _get_steer() * steer_speed
	elif not is_on_floor():
		var pull := gravity if velocity.y < 0.0 else (fall_gravity if hearts > 0 else plummet_gravity)
		var cap := max_fall_speed if hearts > 0 else plummet_speed
		velocity.y = minf(velocity.y + pull * delta, cap)
		velocity.x = _get_steer() * steer_speed
	else:
		velocity.x = 0.0
		if run == Run.WAITING:
			_waiting(tapped)

	move_and_slide()
	_update_pose()
	position.x = wrapf(position.x, 0.0, world_width)

	if run == Run.FLYING:
		max_rise = maxf(max_rise, start_y - position.y)
		if not left_ground:
			left_ground = not is_on_floor()
		elif is_on_floor():
			_end_run()   # touching the ground ends the run
		# With no hearts left, he plummets, and after a moment of that the run is over.
		if run == Run.FLYING and hearts <= 0 and is_falling():
			disarmed_fall += delta
			if disarmed_fall >= disarmed_end_delay:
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

# On the ground before the launch: run the meter, and a tap stops it. Without a meter, a tap launches.
func _waiting(tapped: bool) -> void:
	if not _controls_ready():
		return
	if not use_meter:
		if tapped:
			_launch(1.0)
	elif not meter.running and not meter.done:
		meter.start()    # starts once the controls are ready, so the first tap on a phone only turns on tilt
	elif tapped:
		meter.stop()     # sends "finished", which launches him

func _on_meter_finished(power: float, _fumbled: bool) -> void:
	_launch(power)

func _launch(power: float = 1.0) -> void:
	launch_power = power
	velocity.y = -launch_speed * power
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
	var earned := run_coins()
	if end_button != null:
		end_button.visible = false
	if cheat_label != null:
		cheat_label.visible = false
	if Cheats.any_on():
		# Cheat runs do not count, so nothing is saved.
		message.text = "Run over\nHeight: %d m\nCheats were on,\nnothing saved" % height
	else:
		var new_best := Save.record_run(height, earned)
		message.text = "Run over\nHeight: %d m\nBest: %d m%s\nCoins: +%d\nTotal: %d" % [height, Save.best_height, " (new!)" if new_best else "", earned, Save.coins]
	message.visible = true
	over_dim.visible = true

func _on_retry() -> void:
	get_tree().reload_current_scene()

func _on_main_menu() -> void:
	get_tree().change_scene_to_file("res://menu.tscn")

func _on_shop() -> void:
	Save.open_shop = true
	get_tree().change_scene_to_file("res://menu.tscn")

# Coins earned so far this run: parries plus height.
func run_coins() -> int:
	return int((parry_coins + max_rise / pixels_per_meter * coins_per_meter) * coin_rate)

# Called by an enemy he parried. Perfect parries pay more.
func parry_reward(perfect: bool) -> void:
	parry_coins += perfect_parry_coins if perfect else normal_parry_coins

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

# Picks his frame and puts the sword in his hand. Runs every physics frame and on every state change.
func _update_pose() -> void:
	if sprite == null:
		return
	var pose := POSE_IDLE
	if state == State.PARRY:
		pose = POSE_PARRY
	elif blink_timer > 0.0:
		pose = POSE_HURT   # the half second after a hit, while he blinks
	elif run == Run.FLYING and not is_on_floor():
		pose = POSE_UP if velocity.y < 0.0 else POSE_DOWN
	sprite.frame = pose
	if smear_sprite != null:
		smear_sprite.visible = (pose == POSE_PARRY)
	sword_sprite.visible = (pose != POSE_PARRY)   # during a parry the smear replaces the sword
	if pose != POSE_PARRY:
		var flipped: bool = SWORD_FLIPS[pose]
		sword_sprite.flip_v = flipped
		# The sword's grip is at x 5, and y 2 from the top (or 18 when flipped upside down).
		var grip := Vector2(5, 18) if flipped else Vector2(5, 2)
		sword_sprite.position = (SWORD_HANDS[pose] - grip) * Metrics.ART

func _set_state(new_state: State, duration: float) -> void:
	state = new_state
	timer = duration
	arc.visible = (state == State.PARRY) and smear_sprite == null   # the box is only a stand-in until smear art exists
	_update_pose()
	_apply_color()

# The color his state calls for.
func _state_color() -> Color:
	match state:
		State.PARRY:
			return Palette.WHITE
		State.GUARD:
			return Palette.AQUA
		State.COOLDOWN:
			return Palette.DEEP
	return base_color if hearts > 0 else Palette.DEEP   # dark teal means disarmed

# Solid white during the hit flash, otherwise the color of his state.
func _apply_color() -> void:
	square.color = Palette.WHITE if flash_timer > 0.0 else _state_color()
	if sprite_mat != null:
		# His normal look is the art itself. Any other state paints him one flat color (the outline stays black).
		var plain: bool = flash_timer <= 0.0 and (square.color == base_color or state == State.PARRY)
		sprite_mat.set_shader_parameter("tint", square.color)
		sprite_mat.set_shader_parameter("amount", 0.0 if plain else 1.0)

# True while we are in the first slice of the parry window.
func parry_is_perfect() -> bool:
	return state == State.PARRY and (parry_window - timer) <= perfect_window

# Kick him upward, but never slow him down if he is already rising faster.
func boost(strength: float) -> void:
	velocity.y = minf(velocity.y, -strength)

# Called by an enemy that got through: lose a heart, flash white, and pop upward.
# Rising means he passes through enemies, so the pop is also a short safe moment.
func take_hit() -> void:
	if run != Run.FLYING or Cheats.godmode:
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
	if run == Run.WAITING:
		coin_label.text = "Coins: %d\nBest: %d m" % [Save.coins, Save.best_height]
	elif run == Run.FLYING:
		coin_label.text = "+%d coins" % run_coins()
	else:
		coin_label.text = ""
	var rise := maxf(start_y - position.y, 0.0) if run == Run.FLYING else 0.0
	height_label.text = "%d m" % int(rise / pixels_per_meter)
	height_label.visible = (run != Run.OVER)

# The message above his head while he waits on the ground.
func _update_hint() -> void:
	hint.visible = (run == Run.WAITING)
	if tilt == null:
		hint.text = "Tap or press Up\nto stop the needle\nArrow keys steer" if use_meter else "Tap or press Up\nto launch\nArrow keys steer"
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
				hint.text = "Tap to stop the\nneedle in green\nLean to steer" if use_meter else "Tap to launch\nLean to steer"
		_:
			hint.text = "Tilt error: " + str(tilt.error)
