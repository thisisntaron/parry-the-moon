extends Node2D

@export var max_tilt := 30.0     # degrees of lean that sends the marker to the edge
@export var edge_margin := 14.0  # keep the marker this far from the screen edges

var tilt = null   # the browser's window.ptmTilt object (web export only)

@onready var marker: ColorRect = $Marker
@onready var status: Label = $Status
@onready var numbers: Label = $Numbers


func _ready() -> void:
	for label: Label in [status, numbers]:
		label.add_theme_font_size_override("font_size", 10)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size = Vector2(168, 60)
	status.position = Vector2(6, 8)
	numbers.position = Vector2(6, 90)
	marker.position.y = 240.0

	if OS.has_feature("web"):
		tilt = JavaScriptBridge.get_interface("ptmTilt")


func _process(_delta: float) -> void:
	if tilt == null:
		status.text = "Not in a browser. Tilt only works in the web export."
		numbers.text = ""
		return

	var gamma: float = tilt.gamma
	var beta: float = tilt.beta
	var count := int(tilt.count)

	var amount := clampf(gamma / max_tilt, -1.0, 1.0)
	marker.position.x = 90.0 + amount * (90.0 - edge_margin) - 8.0

	match str(tilt.state):
		"needs-tap":
			status.text = "Tap the screen to turn on tilt"
		"granted":
			if count == 0:
				status.text = "Allowed. Waiting for the sensor..."
			else:
				status.text = "Tilt is working. Lean the phone left and right."
		"denied":
			status.text = "Denied. Fully close the browser, reopen, and tap again."
		"unsupported":
			status.text = "This browser has no tilt sensor."
		_:
			status.text = "Error: " + str(tilt.error)

	numbers.text = "left-right: %.1f\nfront-back: %.1f\nevents: %d" % [gamma, beta, count]
