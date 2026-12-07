class_name Cheats
extends RefCounted

# Test cheats. They are plain on/off switches that the rest of the game checks, so a new cheat
# is one more variable here plus one more check where it matters. They only last until the
# page is closed, and a run with any cheat on never saves coins or best height.

static var godmode := false   # enemies cannot hurt him, and he flies up with no gravity


static func any_on() -> bool:
	return godmode
