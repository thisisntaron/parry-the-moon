extends Node2D

const ENEMY_SCENE := preload("res://enemy.tscn")
const LEDGE_WIDTH := 48.0
const LEDGE_COLOR := Color("6b5b4b")

@export var gap_min := 90.0            # closest two rows can be, in pixels
@export var gap_max := 150.0           # farthest apart two rows can be
@export var first_ledge_height := 140.0   # how far above the start the first row sits
@export var spawn_ahead := 400.0       # keep rows this far above him
@export var spawn_below := 550.0       # while he falls, keep rows this far below him
@export var refill_margin := 300.0     # new rows below appear at least this far down, out of sight
@export var clean_behind := 1200.0     # remove rows this far below him
@export var double_chance := 0.35      # share of rows that get a second enemy beside the first
@export var min_separation := 60.0     # how far apart two enemies on one row must be
@export var altitude_scale := 1.0      # above 1 reaches the later zones sooner (for testing)

var next_y := 0.0
var ground_y := 0.0
var floor_y := 0.0       # the lowest a row may ever be, so none sit in the ground
var ledges: Array = []   # every spot we made, with or without a ledge plate
var sky: ColorRect


func _ready() -> void:
	var player = get_tree().get_first_node_in_group("player")
	ground_y = player.global_position.y
	floor_y = ground_y - first_ledge_height
	next_y = floor_y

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

	# Make rows until there are enough above him.
	while next_y > player.global_position.y - spawn_ahead:
		_make_row(next_y, player)
		next_y -= randf_range(gap_min, gap_max)

	# While he falls, keep rows coming below him, so there is always something to land on.
	if player.is_falling() and player.hearts > 0:
		_refill_below(player)

	# Remove rows far below him, and any row whose enemy is gone.
	for ledge in ledges.duplicate():
		if not is_instance_valid(ledge):
			ledges.erase(ledge)
		elif ledge.global_position.y > player.global_position.y + clean_behind or not is_instance_valid(ledge.get_meta("enemy")):
			ledge.queue_free()
			ledges.erase(ledge)


func _altitude(y: float, player) -> float:
	return Zones.altitude(y, ground_y, player.pixels_per_meter) * altitude_scale


# Fill any too-big gap between rows in the band below him, out of sight.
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
			_make_row(y, player)


# One row: an enemy, and sometimes a second one beside it.
func _make_row(y: float, player) -> void:
	var first_x := _make_spot(y, player, [])
	if first_x >= 0.0 and randf() < double_chance:
		_make_spot(y, player, [first_x])


# A left-right spot for this kind of enemy that keeps clear of the ones in "taken".
# Returns -1 if it cannot find room.
func _pick_x(kind: int, width: float, taken: Array) -> float:
	for attempt in 12:
		var x := randf_range(30.0, width - 30.0)
		match kind:
			Enemy.Kind.IMP, Enemy.Kind.JET:
				x = 24.0 if randf() < 0.5 else width - 24.0   # shooters sit at the sides
			Enemy.Kind.ALIEN:
				x = randf_range(50.0, width - 50.0)           # room to swing both ways
		var clear := true
		for t in taken:
			if absf(x - t) < min_separation:
				clear = false
		if clear:
			return x
	return -1.0


# Makes one enemy (with its ledge, if it needs one). Returns where it went, or -1 if it did not fit.
func _make_spot(y: float, player, taken: Array) -> float:
	var kind := Zones.pick_kind(_altitude(y, player))
	var width: float = player.world_width
	var x := _pick_x(kind, width, taken)
	if x < 0.0:
		return -1.0

	var spot := Node2D.new()
	spot.position = Vector2(x, y)

	# Ground enemies stand on a ledge. Everything else hangs in the sky.
	if kind in [Enemy.Kind.CRITTER, Enemy.Kind.FROG, Enemy.Kind.IMP]:
		var plate := ColorRect.new()
		plate.color = LEDGE_COLOR
		plate.size = Vector2(LEDGE_WIDTH, 6.0)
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
	return x
