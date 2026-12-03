extends Node2D

const ENEMY_SCENE := preload("res://enemy.tscn")
const LEDGE_WIDTH := 48.0
const LEDGE_COLOR := Color("6b5b4b")

@export var gap_min := 150.0            # closest two ledges can be, in pixels
@export var gap_max := 230.0           # farthest apart two ledges can be
@export var first_ledge_height := 140.0   # how far above the start the first ledge sits
@export var spawn_ahead := 400.0       # keep ledges this far above him
@export var clean_behind := 1200.0      # remove ledges this far below him
@export var critter_chance := 0.5      # share of ledges with a critter
@export var frog_chance := 0.3         # share with a frog; the rest get an imp

var next_y := 0.0
var ledges: Array = []


func _ready() -> void:
	var player = get_tree().get_first_node_in_group("player")
	next_y = player.global_position.y - first_ledge_height


func _physics_process(_delta: float) -> void:
	var player = get_tree().get_first_node_in_group("player")
	if player == null:
		return

	# Make ledges until there are enough above him.
	while next_y > player.global_position.y - spawn_ahead:
		_make_ledge(next_y)
		next_y -= randf_range(gap_min, gap_max)

	# Remove ledges far below him.
	for ledge in ledges.duplicate():
		if not is_instance_valid(ledge):
			ledges.erase(ledge)
		elif ledge.global_position.y > player.global_position.y + clean_behind:
			ledge.queue_free()
			ledges.erase(ledge)


func _make_ledge(y: float) -> void:
	var kind := _pick_kind()
	var width: float = get_tree().get_first_node_in_group("player").world_width
	var x := randf_range(30.0, width - 30.0)
	if kind == Enemy.Kind.IMP:
		x = 24.0 if randf() < 0.5 else width - 24.0   # imps sit at the sides and throw across


	var ledge := Node2D.new()
	ledge.position = Vector2(x, y)

	var plate := ColorRect.new()
	plate.color = LEDGE_COLOR
	plate.size = Vector2(LEDGE_WIDTH, 6.0)
	plate.position = Vector2(-LEDGE_WIDTH / 2.0, 0.0)
	ledge.add_child(plate)

	var enemy = ENEMY_SCENE.instantiate()
	enemy.kind = kind
	enemy.position = Vector2(0.0, -Enemy.SIZES[kind].y / 2.0)   # stand on top of the ledge
	ledge.add_child(enemy)

	add_child(ledge)
	ledges.append(ledge)


func _pick_kind() -> int:
	var roll := randf()
	if roll < critter_chance:
		return Enemy.Kind.CRITTER
	if roll < critter_chance + frog_chance:
		return Enemy.Kind.FROG
	return Enemy.Kind.IMP
