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

# How much longer every zone lasts. 1.0 is the old length, 2.0 doubles every zone (and the sky
# colors with them). It is the one number to change to make zones longer or shorter.
const ZONE_STRETCH := 1.75

# What each zone is made of. Each mix adds up to 1.
const MIX := {
	"ground": {Enemy.Kind.CRITTER: 0.5, Enemy.Kind.FROG: 0.3, Enemy.Kind.IMP: 0.2},
	"bird": {Enemy.Kind.BIRD: 1.0},
	"jet": {Enemy.Kind.JET: 0.4, Enemy.Kind.BIRD: 0.3, Enemy.Kind.BALLOON: 0.3},
	"space": {Enemy.Kind.ALIEN: 0.6, Enemy.Kind.SHIP: 0.4},
}

# Sky color at an altitude: light blue near the ground, black in space.
const SKY := [
	[0.0, Palette.ICE],
	[100.0, Palette.AQUA],
	[200.0, Palette.TEAL],
	[320.0, Palette.DEEP],
	[420.0, Palette.NAVY]   # space stops at NAVY so the black outlines still show
]


# Altitude in meters of a spot, measured up from the ground.
static func altitude(y: float, ground_y: float, pixels_per_meter: float) -> float:
	return maxf((ground_y - y) / pixels_per_meter, 0.0)


# How present a zone is at an altitude, from 0 to 1.
static func weight(r: Array, alt: float) -> float:
	alt /= ZONE_STRETCH   # the ranges above are the old lengths, so shrink the altitude to match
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
	alt /= ZONE_STRETCH
	var color: Color = SKY[0][1]
	for band in SKY:
		if alt >= band[0]:
			color = band[1]
	return color
