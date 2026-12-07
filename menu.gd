extends Control

# The title screen and the shop. Everything is built here in code, so the scene only needs this script.

const MAIN_SCENE := "res://main.tscn"

var home: Control
var shop: Control
var cheats: Control
var godmode_button: Button
var home_coins: Label
var shop_coins: Label
var rows := {}     # upgrade id -> {"title": Label, "button": Button}


func _ready() -> void:
	Save.ensure_loaded()
	theme = UITheme.make()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var screen := get_viewport_rect().size

	# Sky, ground, and a placeholder swordsman standing on it.
	_rect(Vector2.ZERO, screen, Palette.ICE)
	_rect(Vector2(0.0, screen.y * 0.8), Vector2(screen.x, screen.y * 0.2), Palette.DEEP)
	_rect(Vector2(screen.x / 2.0 - 10.0, screen.y * 0.8 - 20.0), Vector2(20.0, 20.0), Palette.BLUSH)

	home = _build_home(screen)
	shop = _build_shop(screen)
	cheats = _build_cheats(screen)
	add_child(home)
	add_child(shop)
	add_child(cheats)
	_show(shop if Save.open_shop else home)
	Save.open_shop = false


# The pixel font looks right at multiples of 8, so every size is rounded to one.
func _snap(font_size: int) -> int:
	if font_size <= 12:
		return 8
	if font_size <= 20:
		return 16
	return int(round(font_size / 8.0)) * 8


func _unhandled_input(event: InputEvent) -> void:
	if home.visible and event.is_action_pressed("launch"):
		_play()


func _rect(pos: Vector2, rect_size: Vector2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = rect_size
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r


func _label(text: String, pos: Vector2, label_size: Vector2, font_size: int, parent: Node) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.size = label_size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", _snap(font_size))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	l.size = label_size   # set again after wrapping is on, or the label can shrink and run off screen
	return l


# A small left aligned note. The lines are broken by hand (\n), so it never depends on auto wrapping.
func _note(text: String, pos: Vector2, parent: Node) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(text: String, pos: Vector2, button_size: Vector2, parent: Node) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = button_size
	parent.add_child(b)
	return b


func _show(which: Control) -> void:
	home.visible = (which == home)
	shop.visible = (which == shop)
	cheats.visible = (which == cheats)
	_refresh()


# ---------- the title screen

func _build_home(screen: Vector2) -> Control:
	var c := Control.new()
	c.size = screen
	_label("PARRY\nTHE MOON", Vector2(0.0, 36.0), Vector2(screen.x, 70.0), 24, c)
	home_coins = _label("", Vector2(0.0, 130.0), Vector2(screen.x, 40.0), 16, c)
	var play := _button("PLAY", Vector2(screen.x / 2.0 - 70.0, 190.0), Vector2(140.0, 40.0), c)
	play.add_theme_font_size_override("font_size", 24)
	play.pressed.connect(_play)
	var shop_button := _button("SHOP", Vector2(screen.x / 2.0 - 70.0, 240.0), Vector2(140.0, 32.0), c)
	shop_button.pressed.connect(func(): _show(shop))
	var cheats_button := _button("CHEATS", Vector2(screen.x / 2.0 - 70.0, 280.0), Vector2(140.0, 28.0), c)
	cheats_button.pressed.connect(func(): _show(cheats))
	return c


func _play() -> void:
	get_tree().change_scene_to_file(MAIN_SCENE)


# ---------- the cheat menu

func _build_cheats(screen: Vector2) -> Control:
	var c := Control.new()
	c.size = screen
	_label("CHEATS", Vector2(0.0, 8.0), Vector2(screen.x, 20.0), 16, c)
	_note("Runs with a cheat on\nnever save coins or height.", Vector2(10.0, 34.0), c)
	godmode_button = _button("", Vector2(12.0, 70.0), Vector2(screen.x - 24.0, 30.0), c)
	godmode_button.pressed.connect(func():
		Cheats.godmode = not Cheats.godmode
		_refresh())
	_note("Godmode: enemies can't hurt\nyou and you fly up with no\ngravity. Tap END to finish.", Vector2(10.0, 106.0), c)
	var back := _button("BACK", Vector2(screen.x / 2.0 - 50.0, 170.0), Vector2(100.0, 26.0), c)
	back.pressed.connect(func(): _show(home))
	return c


# ---------- the shop

func _build_shop(screen: Vector2) -> Control:
	var c := Control.new()
	c.size = screen
	_label("SHOP", Vector2(0.0, 4.0), Vector2(screen.x, 20.0), 16, c)
	shop_coins = _label("", Vector2(0.0, 26.0), Vector2(screen.x, 20.0), 16, c)

	var y := 50.0
	for def in Upgrades.CATALOG:
		var id: String = def["id"]
		var panel := Panel.new()
		panel.position = Vector2(8.0, y)
		panel.size = Vector2(screen.x - 16.0, 72.0)
		c.add_child(panel)
		var title := _label("", Vector2(4.0, 1.0), Vector2(panel.size.x - 8.0, 20.0), 16, panel)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var desc := _label(def["desc"], Vector2(4.0, 21.0), Vector2(panel.size.x - 8.0, 22.0), 8, panel)
		desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var buy := _button("", Vector2(4.0, 44.0), Vector2(panel.size.x - 8.0, 22.0), panel)
		buy.pressed.connect(_on_buy.bind(id))
		rows[id] = {"title": title, "button": buy}
		y += 78.0

	var back := _button("BACK", Vector2(screen.x / 2.0 - 50.0, y + 4.0), Vector2(100.0, 26.0), c)
	back.pressed.connect(func(): _show(home))
	return c


func _on_buy(id: String) -> void:
	Upgrades.buy(id)
	_refresh()


func _refresh() -> void:
	var line := "Coins: %d\nBest: %d m" % [Save.coins, Save.best_height]
	home_coins.text = line
	shop_coins.text = "Coins: %d" % Save.coins
	godmode_button.text = "GODMODE: %s" % ("ON" if Cheats.godmode else "OFF")
	for def in Upgrades.CATALOG:
		var id: String = def["id"]
		var row: Dictionary = rows[id]
		row["title"].text = "%s   %d/%d" % [def["name"], Upgrades.level(id), def["max"]]
		var button: Button = row["button"]
		if Upgrades.is_maxed(id):
			button.text = "MAXED"
			button.disabled = true
		else:
			button.text = "Buy for %d" % Upgrades.cost(id)
			button.disabled = not Upgrades.can_buy(id)
