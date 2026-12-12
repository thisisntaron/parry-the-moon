class_name HeroRig
extends Node2D
# The new hero's art, built from layers: sword (when behind), body, sword (when in front), hand, air smear.
# Both the sprite checker and arcade mode use this, so a pose fix in SWORD_POSE shows up in both.
# The node sits at his FEET. Flip him with scale.x = -1 (the art is drawn facing right).

# The hero is built from layers, so the sword is its own sprite and can be swapped or flashed later.
# hero_body.png: 32x32 frames in a grid of 8 across, 2 down (his feet are on the bottom row of each frame).
const HERO_BODY := "res://art/hero_body.png"
const SWORD_ART := "res://art/sword.png"            # 32x32, blade pointing right; turned in 90 degree steps only
const HAND_ART := "res://art/hero_hand.png"         # same grid as the body: just the hand pixels that grip the hilt
const AIR_SMEAR_ART := "res://art/hero_air_smear.png"
const BODY_HFRAMES := 8
const BODY_VFRAMES := 2
# Frame numbers in hero_body.png, in the order Aaron drew them.
const FRAME_DEAD := 0
const FRAME_IDLE := 1
const FRAME_GROUND_PARRY := 2
const FRAME_HURT := 3
const FRAME_PRE_JUMP := 4
const FRAME_JUMP := 5
const FRAME_FALL := 6
const FRAME_AIR_PARRY := 7
const FRAME_RUN_FIRST := 8   # the run cycle is frames 8 to 11 (second row)
const RUN_FRAMES := 4
# Where the sword goes in each body frame, measured from Aaron's with-sword sheet.
# [center x, center y] from his feet, turn in degrees (clockwise), and whether it sits in front of the body.
# An empty entry hides the sword (in the air parry the blade is part of the smear).
const SWORD_POSE := [
	[Vector2(10, -12), 90, false],    # dead: stuck in the ground
	[Vector2(0, -12), 0, true],       # idle
	[Vector2(9, -21), 270, true],     # ground parry: blade up
	[Vector2(-3, -16), 0, true],      # hurt
	[Vector2(0, -26), 270, true],     # pre jump
	[Vector2(-10, -30), 180, false],  # jump: held overhead, pointing back
	[Vector2(-14, -8), 90, false],    # fall: pointing down
	[],                               # air parry: hidden, the smear draws the blade
	[Vector2(-1, -20), 0, true],      # run 1
	[Vector2(2, -12), 0, true],       # run 2
	[Vector2(13, -28), 270, false],   # run 3
	[Vector2(0, -13), 0, true],       # run 4
]
# Top left corner of the air parry smear, from his feet.
const AIR_SMEAR_AT := Vector2(-28, -28)

var body_sprite: Sprite2D
var sword_sprite: Sprite2D
var hand_sprite: Sprite2D
var smear_sprite: Sprite2D
var frame := -1


# material: optional, put on the body, sword and hand (arcade uses it to tint him one flat color).
func _init(material_for_body: Material = null) -> void:
	sword_sprite = Sprite2D.new()
	sword_sprite.texture = load(SWORD_ART)   # centered, so a 90 degree turn keeps every pixel on the grid
	add_child(sword_sprite)
	body_sprite = Sprite2D.new()
	body_sprite.texture = load(HERO_BODY)
	body_sprite.hframes = BODY_HFRAMES
	body_sprite.vframes = BODY_VFRAMES
	body_sprite.centered = false
	body_sprite.offset = Vector2(-16.0, -32.0)   # feet (bottom middle of the frame) on the node
	add_child(body_sprite)
	hand_sprite = Sprite2D.new()
	hand_sprite.texture = load(HAND_ART)
	hand_sprite.hframes = BODY_HFRAMES
	hand_sprite.vframes = BODY_VFRAMES
	hand_sprite.centered = false
	hand_sprite.offset = body_sprite.offset
	hand_sprite.z_index = 2
	add_child(hand_sprite)
	smear_sprite = Sprite2D.new()
	smear_sprite.texture = load(AIR_SMEAR_ART)
	smear_sprite.centered = false
	smear_sprite.position = AIR_SMEAR_AT
	smear_sprite.z_index = 3
	smear_sprite.visible = false
	add_child(smear_sprite)
	for sp in [sword_sprite, body_sprite, hand_sprite, smear_sprite]:
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if material_for_body != null:
		for sp in [sword_sprite, body_sprite, hand_sprite]:
			sp.material = material_for_body
	set_frame(FRAME_IDLE)


# Shows one body frame and puts the sword, hand and smear where that frame needs them.
func set_frame(f: int) -> void:
	frame = f
	body_sprite.frame = f
	hand_sprite.frame = f
	smear_sprite.visible = f == FRAME_AIR_PARRY
	var pose: Array = SWORD_POSE[f]
	sword_sprite.visible = not pose.is_empty()
	if pose.is_empty():
		return
	sword_sprite.position = pose[0]
	sword_sprite.rotation_degrees = pose[1]
	sword_sprite.z_index = 1 if pose[2] else -1
