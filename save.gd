class_name Save
extends RefCounted

# Everything the game remembers between visits: coins, best height, number of runs.
# It is all static, so it is the same everywhere in the game and survives scene restarts.
# On the web this lands in the browser's own storage.

const VERSION := 1

static var path := "user://parry_save.json"   # tests point this somewhere else
static var coins := 0
static var best_height := 0
static var runs := 0
static var levels := {}   # shop upgrade levels, like {"green": 2}
static var loaded := false
static var open_shop := false   # the game over screen sets this so the menu opens on the shop
static var open_tests := false  # the sprite checker sets this so the menu opens on the test list again


# Reads the save file the first time anything needs it. A missing or broken file means a fresh start.
static func ensure_loaded() -> void:
	if loaded:
		return
	loaded = true
	if not FileAccess.file_exists(path):
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var data = JSON.parse_string(file.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return
	coins = maxi(int(data.get("coins", 0)), 0)
	best_height = maxi(int(data.get("best_height", 0)), 0)
	runs = maxi(int(data.get("runs", 0)), 0)
	var saved_levels = data.get("levels", {})
	if typeof(saved_levels) == TYPE_DICTIONARY:
		for id in saved_levels:
			levels[str(id)] = maxi(int(saved_levels[id]), 0)


static func save_game() -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("Could not save the game")
		return
	file.store_string(JSON.stringify({"version": VERSION, "coins": coins, "best_height": best_height, "runs": runs, "levels": levels}))


# Call once when a run ends. Adds the coins, updates the best, saves. Returns true on a new best.
static func record_run(height: int, earned: int) -> bool:
	ensure_loaded()
	runs += 1
	coins += maxi(earned, 0)
	var new_best := height > best_height
	if new_best:
		best_height = height
	save_game()
	return new_best


# Takes coins for a purchase. Returns false (and takes nothing) if there are not enough.
static func spend(cost: int) -> bool:
	ensure_loaded()
	if cost < 0 or coins < cost:
		return false
	coins -= cost
	save_game()
	return true
