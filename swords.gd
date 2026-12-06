class_name Swords
extends RefCounted
# Every sword in the game is one entry here: its art plus what it changes.
# A new sword is just a new art file and a few numbers.
#   window_bonus: extra seconds added to the parry window (a longer window is easier to time)
#   smear:        optional art that fills the parry zone while a parry is active (draw it the size of the zone)
#   zone_scale:   multiplies the parry zone's size (1.2 reaches 20 percent further and wider)

const LIST := {
	"basic": {
		"name": "Basic Sword",
		"art": "res://art/sword_basic.png",
		"smear": "res://art/smear_basic.png",
		"window_bonus": 0.0,
		"zone_scale": 1.0,
	},
}

static var equipped := "basic"

static func current() -> Dictionary:
	return LIST[equipped]
