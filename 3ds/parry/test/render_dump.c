// Prints what the game would draw, so a script can paint it with the real art and we can look at it.
// Usage: render_dump <scene>   (title, shop, cheats, wait, god<meters>, parry, over)
#include "../source/game.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void p_rect(void *ud, float x, float y, float w, float h, uint32_t c) { (void)ud; printf("R %f %f %f %f %u\n", x, y, w, h, c); }
static void p_text(void *ud, float x, float y, float s, uint32_t c, int a, const char *t) { (void)ud; printf("T %f %f %f %u %d %s\n", x, y, s, c, a, t); }
static void p_sprite(void *ud, int art, int frame, float cx, float cy, float sc, float ang, int flip, uint32_t tint, float amt)
{ (void)ud; printf("S %d %d %f %f %f %f %d %u %f\n", art, frame, cx, cy, sc, ang, flip, tint, amt); }

int main(int argc, char **argv)
{
	static Game g;
	Renderer r = { p_rect, p_text, p_sprite, NULL };
	GameInput in; memset(&in, 0, sizeof(in));
	const char *s = argc > 1 ? argv[1] : "title";
	game_init(&g, 12345);
	g.save.coins = 57; g.save.best_height = 312; g.save.levels[0] = 2;
	if (!strcmp(s, "shop")) { g.scene = SCENE_SHOP; g.cursor = 1; }
	else if (!strcmp(s, "cheats")) { g.scene = SCENE_CHEATS; g.godmode = true; }
	else if (strcmp(s, "title")) {
		g.scene = SCENE_PLAY;
		if (!strncmp(s, "god", 3)) {
			g.godmode = true;
			float target = (float)atoi(s + 3) * 10.0f;
			// launch at once, then climb with godmode until we are at the wanted height
			for (int f = 0; f < 60 * 400; f++) {
				memset(&in, 0, sizeof(in));
				if (g.run == RUN_WAITING && g.meter_running && g.meter_age > 0.4f) in.tap_pressed = true;
				game_update(&g, &in, 1.0f / 60.0f);
				if (g.run == RUN_FLYING && g.max_rise >= target) break;
			}
		}
		if (!strcmp(s, "wait")) game_update(&g, &in, 1.0f / 60.0f);
		if (!strcmp(s, "parry")) {
			g.godmode = false;
			g.run = RUN_FLYING; g.grounded = false; g.left_ground = true; g.py = 0; g.vy = 60; g.start_y = 100;
			g.pstate = PS_PARRY; g.ptimer = 0.1f;
		}
		if (!strcmp(s, "over")) {
			g.run = RUN_OVER; g.over_timer = 0; g.max_rise = 2345; g.parry_coins = 12; g.new_best = true;
		}
	}
	game_update(&g, &in, 1.0f / 60.0f);
	game_draw(&g, &r);
	return 0;
}
