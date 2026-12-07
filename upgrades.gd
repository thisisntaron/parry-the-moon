class_name Upgrades
extends RefCounted

# The things you can buy in the shop. Each one has levels, and each level costs more.
# "base" is the price of level 1, and every level after costs "growth" times the one before.

const CATALOG := [
	{"id": "green", "name": "Wide Green", "desc": "A bigger green zone on the launch meter.", "max": 5, "base": 15, "growth": 1.7},
	{"id": "needle", "name": "Slow Needle", "desc": "The meter needle sweeps more slowly.", "max": 4, "base": 20, "growth": 1.7},
	{"id": "launch", "name": "Power Launch", "desc": "A perfect launch goes higher.", "max": 5, "base": 25, "growth": 1.8},
	{"id": "hearts", "name": "Extra Heart", "desc": "Start every run with one more heart.", "max": 3, "base": 40, "growth": 2.2},
]

const GREEN_STEP := 0.015     # added to the meter's green_half per level
const NEEDLE_STEP := 0.12     # seconds added to the needle's sweep time per level
const LAUNCH_STEP := 60.0 * Metrics.K     # launch speed added per level


static func get_def(id: String) -> Dictionary:
	for d in CATALOG:
		if d["id"] == id:
			return d
	return {}


static func level(id: String) -> int:
	Save.ensure_loaded()
	return int(Save.levels.get(id, 0))


static func is_maxed(id: String) -> bool:
	return level(id) >= int(get_def(id).get("max", 0))


# Price of the next level, or -1 if it is already maxed.
static func cost(id: String) -> int:
	if is_maxed(id):
		return -1
	var d := get_def(id)
	return int(round(float(d["base"]) * pow(float(d["growth"]), level(id))))


static func can_buy(id: String) -> bool:
	return not is_maxed(id) and Save.coins >= cost(id)


# Spends the coins and raises the level. Returns false if it could not.
static func buy(id: String) -> bool:
	Save.ensure_loaded()
	if get_def(id).is_empty() or is_maxed(id):
		return false
	if not Save.spend(cost(id)):
		return false
	Save.levels[id] = level(id) + 1
	Save.save_game()
	return true


# The upgrades that change the player and the launch meter, applied when a run starts.
static func apply_to_player(p) -> void:
	p.max_hearts += level("hearts")
	p.launch_speed += LAUNCH_STEP * level("launch")


static func apply_to_meter(m) -> void:
	m.green_half += GREEN_STEP * level("green")
	m.sweep_time += NEEDLE_STEP * level("needle")
