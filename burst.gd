class_name Burst
extends Node2D
# A little puff of square bits that fly outward and shrink away. One node draws all the bits,
# so a burst is cheap. Used when an enemy is parried, guarded or hits him.

const LIFE := 0.35

var bits: Array = []   # each bit: {pos, vel, life, color}


# Makes a burst at a spot. colors is the list of colors to pick from for the bits.
static func spawn(parent: Node, at: Vector2, colors: Array, count: int, speed: float) -> void:
	var burst := Burst.new()
	parent.add_child(burst)
	burst.global_position = at
	burst.z_index = 10   # in front of everything
	for i in count:
		var angle := TAU * (float(i) + randf() * 0.6) / float(count)
		var fast := speed * randf_range(0.5, 1.0)
		burst.bits.append({
			"pos": Vector2.ZERO,
			"vel": Vector2(cos(angle), sin(angle)) * fast,
			"life": LIFE * randf_range(0.7, 1.0),
			"color": colors[randi() % colors.size()],
		})


func _process(delta: float) -> void:
	var alive := false
	for bit in bits:
		bit["life"] -= delta
		bit["pos"] += bit["vel"] * delta
		bit["vel"] *= 0.92   # they slow down as they go
		if bit["life"] > 0.0:
			alive = true
	queue_redraw()
	if not alive:
		queue_free()


func _draw() -> void:
	for bit in bits:
		if bit["life"] <= 0.0:
			continue
		var s := (3.0 if bit["life"] > LIFE * 0.4 else 1.0) * Metrics.ART   # big bits shrink to small ones
		draw_rect(Rect2(bit["pos"] - Vector2(s, s) / 2.0, Vector2(s, s)), bit["color"])
