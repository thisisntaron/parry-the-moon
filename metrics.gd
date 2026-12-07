class_name Metrics
extends RefCounted

# The two scale factors that came with the move to 32x32 art.
#
# K is how much bigger the world got (225 wide before, 320 wide now). Speeds, gravity, distances
# and spacing are multiplied by it, so a jump takes the same time as before and covers K times as
# much ground. A meter is still a meter (pixels_per_meter is scaled too).
#
# ART is how much bigger the art pixels are. The old 16x16 art is drawn at ART times its size
# until it is redrawn at 32x32 (then the art scale for that piece goes back to 1). Hitboxes and
# the parry zone are tied to the art, so they are multiplied by ART.
const K := 320.0 / 225.0
const ART := 2.0
