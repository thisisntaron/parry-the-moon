class_name Zones
extends RefCounted

# Altitude in meters. Each zone fades in, holds, then fades out, so one blends into the next.
# The four numbers: starts appearing, fully present, starts leaving, gone.
const RANGES := {
	"ground": [0.0, 0.0, 60.0, 200.0],
	"bird": [20.0, 80.0, 200.0, 350.0],
	"jet": [150.0, 250.0, 400.0, 550.0],
	"space": [450.0, 600.0, 100000.0, 100001.0],
}

# What each zone is made of. Each mix adds up to 1.
const MIX := {
	"ground": {Enemy.Kind.CRITTER: 0.5, Enemy.Kind.FROG: 0.3, Enemy.Kind.IMP: 0.2},
	"bird": {Enemy.Kind.BIRD: 1.0},
	"jet": {Enemy.Kind.JET: 1.0},
	"space": {Enemy.Kind.ALIEN: 0.6, Enemy.Kind.SHIP: 0.4},
}

# Sky color at an altitude: light blue near the ground, black in space.
const SKY := [
	[0.0, Color("4a86c4")],
	[150.0, Color("3a6fb0")],
	[300.0, Color("2a3f80")],
	[450.0, Color("1a1a4a")],
	[600.0, Color("0b0b1f")],
]


# Altitude in meters of a spot, measured up from the ground.
static func altitude(y: float, ground_y: float, pixels_per_meter: float) -> float:
	return maxf((ground_y - y) / pixels_per_meter, 0.0)


# How present a zone is at an altitude, from 0 to 1.
static func weight(r: Array, alt: float) -> float:
	if alt < r[0] or alt >= r[3]:
		return 0.0
	if alt < r[1]:
		return (alt - r[0]) / (r[1] - r[0])
	if alt <= r[2]:
		return 1.0
	return 1.0 - (alt - r[2]) / (r[3] - r[2])


# Pick an enemy kind for a spot at this altitude: first a zone, then a kind inside it.
static func pick_kind(alt: float) -> int:
	var total := 0.0
	for zone in RANGES:
		total += weight(RANGES[zone], alt)
	var roll := randf() * total
	var chosen := "ground"
	for zone in RANGES:
		var w := weight(RANGES[zone], alt)
		if w <= 0.0:
			continue
		chosen = zone
		roll -= w
		if roll <= 0.0:
			break
	var mix: Dictionary = MIX[chosen]
	var pick := randf()
	var last := 0
	for k in mix:
		last = k
		pick -= mix[k]
		if pick <= 0.0:
			return k
	return last


static func sky_color(alt: float) -> Color:
	if alt <= SKY[0][0]:
		return SKY[0][1]
	for i in range(1, SKY.size()):
		if alt <= SKY[i][0]:
			var a: float = SKY[i - 1][0]
			var b: float = SKY[i][0]
			return (SKY[i - 1][1] as Color).lerp(SKY[i][1], (alt - a) / (b - a))
	return SKY[SKY.size() - 1][1]
