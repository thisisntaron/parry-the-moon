extends Node2D

const ENEMY_SCENE := preload("res://enemy.tscn")
const LEDGE_WIDTH := 48.0 * Metrics.ART
const LEDGE_COLOR := Palette.NAVY

@export var gap_min := 55.0 * Metrics.K            # closest two enemies can be, up and down, in pixels
@export var gap_max := 110.0 * Metrics.K           # farthest apart two enemies can be, up and down
@export var first_ledge_height := 140.0 * Metrics.K   # how far above the start the first enemy sits
@export var spawn_ahead := 400.0 * Metrics.K       # keep enemies this far above him
@export var spawn_below := 550.0 * Metrics.K       # while he falls, keep enemies this far below him
@export var refill_margin := 300.0 * Metrics.K     # new enemies below appear at least this far down, out of sight
@export var clean_behind := 1200.0 * Metrics.K     # remove enemies this far below him
@export var spread_tries := 8          # how many places to try for each enemy; it takes the roomiest one
@export var spread_range := 220.0 * Metrics.K      # only enemies this close up or down count as neighbors
@export var spread_room := 75.0 * Metrics.K        # a place with this much room around it is good enough
@export var altitude_scale := 1.0      # above 1 reaches the later zones sooner (for testing)

var next_y := 0.0
var ground_y := 0.0
var floor_y := 0.0       # the lowest an enemy may ever be, so none sit in the ground
var ledges: Array = []   # every spot we made, with or without a ledge plate
var sky: ColorRect


func _ready() -> void:
	var player = get_tree().get_first_node_in_group("player")
	ground_y = player.global_position.y
	floor_y = ground_y - first_ledge_height
	next_y = floor_y

	# The ground takes the palette's color too.
	var ground_rect = get_parent().get_node_or_null("ground/ColorRect")
	if ground_rect != null:
		ground_rect.color = Palette.DEEP
	
	# The sky is a color layer behind everything, and it changes with altitude.
	var layer := CanvasLayer.new()
	layer.layer = -10
	add_child(layer)
	sky = ColorRect.new()
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	sky.color = Zones.sky_color(0.0)
	layer.add_child(sky)


func _physics_process(_delta: float) -> void:
	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		return

	sky.color = Zones.sky_color(_altitude(player.global_position.y, player))

	# Make enemies until there are enough above him.
	while next_y > player.global_position.y - spawn_ahead:
		_make_spot(next_y, player)
		next_y -= randf_range(gap_min, gap_max)

	# While he falls, keep enemies coming below him, so there is always something to land on.
	if player.is_falling() and player.hearts > 0:
		_refill_below(player)

	# Remove spots far below him, and any spot whose enemy is gone.
	for ledge in ledges.duplicate():
		if not is_instance_valid(ledge):
			ledges.erase(ledge)
		elif ledge.global_position.y > player.global_position.y + clean_behind or not is_instance_valid(ledge.get_meta("enemy")):
			ledge.queue_free()
			ledges.erase(ledge)


func _altitude(y: float, player) -> float:
	return Zones.altitude(y, ground_y, player.pixels_per_meter) * altitude_scale


# Fill any too-big gap between enemies in the band below him, out of sight.
func _refill_below(player) -> void:
	var py: float = player.global_position.y
	var top := py + refill_margin
	var bottom := minf(py + spawn_below, floor_y)
	if bottom <= top:
		return
	var ys: Array = [top - gap_min, bottom + gap_max]
	for l in ledges:
		if is_instance_valid(l):
			ys.append(l.position.y)
	ys.sort()
	for i in range(ys.size() - 1):
		var a: float = ys[i]
		var b: float = ys[i + 1]
		if b - a <= gap_max:
			continue
		var y := a + randf_range(gap_min, gap_max)
		if y >= top and y <= bottom and y <= b - gap_min:
			_make_spot(y, player)


# One try at a left-right spot for this kind of enemy.
func _candidate_x(kind: int, width: float) -> float:
	match kind:
		Enemy.Kind.IMP, Enemy.Kind.JET:
			return 24.0 * Metrics.K if randf() < 0.5 else width - 24.0 * Metrics.K   # shooters sit at the sides
		Enemy.Kind.ALIEN:
			return randf_range(50.0 * Metrics.K, width - 50.0 * Metrics.K)            # room to swing both ways
	return randf_range(30.0 * Metrics.K, width - 30.0 * Metrics.K)


# How far this spot is from its nearest neighbor. Bigger means more room.
# The screen wraps sideways, so the left and right edges count as neighbors.
func _room_at(x: float, y: float, width: float) -> float:
	var nearest := 1000000.0
	for l in ledges:
		if not is_instance_valid(l):
			continue
		var dy: float = l.position.y - y
		if absf(dy) > spread_range:
			continue
		var dx := absf(l.position.x - x)
		dx = minf(dx, width - dx)
		nearest = minf(nearest, sqrt(dx * dx + dy * dy))
	return nearest


# Makes one enemy (with its ledge, if it needs one). It tries a few places and keeps the one
# with the most room around it, so the spread looks scattered instead of layered.
func _make_spot(y: float, player) -> void:
	var kind := Zones.pick_kind(_altitude(y, player))
	var width: float = player.world_width
	var x := _candidate_x(kind, width)
	var best_room := _room_at(x, y, width)
	for attempt in spread_tries - 1:
		if best_room >= spread_room:
			break   # roomy enough, so no need to keep searching (this keeps it from hugging the edges)
		var cx := _candidate_x(kind, width)
		var room := _room_at(cx, y, width)
		if room > best_room:
			best_room = room
			x = cx

	var spot := Node2D.new()
	spot.position = Vector2(x, y)

	# Ground enemies stand on a ledge. Everything else hangs in the sky.
	if kind in [Enemy.Kind.CRITTER, Enemy.Kind.FROG, Enemy.Kind.IMP]:
		var plate := ColorRect.new()
		plate.color = LEDGE_COLOR
		plate.size = Vector2(LEDGE_WIDTH, 6.0 * Metrics.ART)
		plate.position = Vector2(-LEDGE_WIDTH / 2.0, 0.0)
		spot.add_child(plate)

	var enemy = ENEMY_SCENE.instantiate()
	enemy.kind = kind
	enemy.dir = 1.0 if x < width / 2.0 else -1.0   # birds and ships go around the screen
	enemy.position = Vector2(0.0, -Enemy.SIZES[kind].y / 2.0)
	spot.add_child(enemy)
	spot.set_meta("enemy", enemy)   # so the ledge can go when its enemy does

	add_child(spot)
	ledges.append(spot)
