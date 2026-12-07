// Plays the game with a bot on a normal computer, so we can catch mistakes before the 3DS ever runs it.
#include "../source/game.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int failures = 0;
#define CHECK(cond, ...) do { if (!(cond)) { failures++; printf("FAIL: "); printf(__VA_ARGS__); printf("\n"); } } while (0)

// A renderer that draws nothing but checks the numbers are sane.
static long draw_calls = 0, bad_draws = 0;
static void t_rect(void *ud, float x, float y, float w, float h, uint32_t c)
{
	(void)ud; (void)c;
	draw_calls++;
	if (!isfinite(x) || !isfinite(y) || !isfinite(w) || !isfinite(h) || w < 0.0f || h < 0.0f) bad_draws++;
}
static void t_sprite(void *ud, int art, int frame, float cx, float cy, float scale, float angle, int flip, uint32_t tint, float amount)
{
	(void)ud; (void)tint; (void)flip;
	draw_calls++;
	if (art < 0 || art >= ART_COUNT || frame < 0 || frame > 4 || !isfinite(cx) || !isfinite(cy) || !isfinite(scale) || !isfinite(angle) || !isfinite(amount)) bad_draws++;
}
static void t_text(void *ud, float x, float y, float s, uint32_t c, int a, const char *str)
{
	(void)ud; (void)c; (void)a;
	draw_calls++;
	if (!isfinite(x) || !isfinite(y) || !isfinite(s) || str == NULL) bad_draws++;
}

// Starts a run the way the game does: out of the title screen, into the play scene.
static void start_play(Game *g, uint32_t seed)
{
	game_init(g, seed);
	g->scene = SCENE_PLAY;
}

static float wdx(float a, float b) { float d = fabsf(a - b); return d < WORLD_W - d ? d : WORLD_W - d; }

typedef struct { bool parry; bool perfect_launch; } BotMode;

// What the bot does this frame.
static GameInput bot(const Game *g, BotMode m)
{
	GameInput in;
	memset(&in, 0, sizeof(in));
	if (g->run == RUN_WAITING && g->meter_running && g->meter_age > 0.35f) {
		float want = m.perfect_launch ? 0.015f : 0.25f;
		if (fabsf(g->needle - 0.5f) < want) in.tap_pressed = true;
	}
	if (g->run == RUN_OVER) in.confirm = true;
	if (g->run == RUN_FLYING && m.parry && g->vy >= 0.0f && g->hearts > 0) {
		float best = 1e9f; float dirx = 0.0f;
		for (int i = 0; i < MAX_ENEMIES; i++) {
			const Enemy *e = &g->enemies[i];
			if (!e->active) continue;
			float dy = e->y - g->py;
			if (dy < 10.0f || dy > 260.0f) continue;
			float dx = e->x - g->px;
			if (dx > WORLD_W / 2.0f) dx -= WORLD_W;
			if (dx < -WORLD_W / 2.0f) dx += WORLD_W;
			if (dy < best) { best = dy; dirx = dx; }
			if (dy > 24.0f && dy < 44.0f && wdx(e->x, g->px) < 26.0f) in.tap_pressed = true;
		}
		if (best < 1e8f) in.keys_x = fabsf(dirx) < 4.0f ? 0.0f : (dirx > 0 ? 1.0f : -1.0f);
	}
	in.tap_held = in.tap_pressed;
	return in;
}

static void check_sane(const Game *g, const char *where)
{
	CHECK(isfinite(g->px) && isfinite(g->py) && isfinite(g->vx) && isfinite(g->vy), "%s: position went bad", where);
	CHECK(g->px >= 0.0f && g->px < WORLD_W, "%s: x out of range (%f)", where, g->px);
	CHECK(g->py <= g->ground_y + 0.01f, "%s: below the ground (%f)", where, g->py);
	CHECK(g->hearts >= 0 && g->hearts <= 3, "%s: hearts %d", where, g->hearts);
}

int main(void)
{
	Renderer r = { t_rect, t_text, t_sprite, NULL };
	static Game g;

	// 1. A perfect launch with no parries should climb about 1000 pixels (v squared over 2 g).
	{
		BotMode m = { false, true };
		start_play(&g, 7);
		float apex = 0.0f; bool seen = false;
		for (int f = 0; f < 60 * 20 && !seen; f++) {
			GameInput in = bot(&g, m);
			game_update(&g, &in, 1.0f / 60.0f);
			if (g.run == RUN_FLYING && g.vy >= 0.0f && g.left_ground) { apex = g.max_rise; seen = true; }
		}
		printf("perfect launch apex: %.1f px (power %.2f)\n", apex, g.launch_power);
		CHECK(seen, "never reached the top of the launch");
		CHECK(g.launch_power > 0.999f, "the bot did not get a perfect launch (%.2f)", g.launch_power);
		CHECK(apex > 985.0f * (320.0f/225.0f) && apex < 1030.0f * (320.0f/225.0f), "perfect launch should climb about 1012 px, got %.1f", apex);
	}

	// 2. Meter numbers: green in the middle, fumble at the ends, weaker in between.
	{
		start_play(&g, 1);
		GameInput in; memset(&in, 0, sizeof(in));
			game_update(&g, &in, 1.0f / 60.0f);       // starts the meter
		CHECK(g.meter_running, "the meter should start by itself");
		g.meter_age = 1.0f; g.needle = 0.02f;
		in.tap_pressed = true;
		game_update(&g, &in, 0.0f);
		CHECK(g.run == RUN_FLYING && fabsf(g.launch_power - 0.12f) < 0.001f, "a tap on the very end should fumble (power %.2f)", g.launch_power);
	}

	// 3. Many full runs with a parry bot: the game never breaks, runs end, parries happen.
	{
		BotMode m = { true, true };
		int ended = 0; long total_parries = 0, total_hits = 0; float best = 0.0f;
		for (uint32_t seed = 1; seed <= 40; seed++) {
			start_play(&g, seed * 7919u);
			int frames = 0; bool done = false;
			while (frames < 60 * 240 && !done) {
				GameInput in = bot(&g, m);
				RunState before = g.run;
				game_update(&g, &in, 1.0f / 60.0f);
				if (frames % 30 == 0) check_sane(&g, "run");
				if (frames % 20 == 0) game_draw(&g, &r);
				int active = 0;
				for (int i = 0; i < MAX_ENEMIES; i++) active += g.enemies[i].active;
				CHECK(active <= MAX_ENEMIES, "too many enemies");
				if (before == RUN_FLYING && g.run == RUN_OVER) {
					done = true; ended++;
					total_parries += g.stat_parries; total_hits += g.stat_hits;
					if (g.max_rise > best) best = g.max_rise;
					CHECK(game_run_coins(&g) >= 0, "coins went negative");
				}
				frames++;
			}
			CHECK(done, "seed %u: the run never ended in four minutes", seed);
		}
		printf("40 bot runs: %d ended, %ld parries, %ld hits, best climb %.0f px (%d m)\n", ended, total_parries, total_hits, best, (int)(best / (10.0f * 320.0f / 225.0f)));
		CHECK(ended == 40, "not every run ended");
		CHECK(total_parries > 40, "the bot should land parries (%ld)", total_parries);
	}

	// 4. Rules: rising cannot be hurt, and an enemy touching his body cannot be parried.
	{
		start_play(&g, 3);
		GameInput in; memset(&in, 0, sizeof(in));
		g.run = RUN_FLYING; g.grounded = false; g.left_ground = true; g.vy = -300.0f; g.py = 0.0f; g.ground_y = 270.0f;
		for (int i = 0; i < MAX_ENEMIES; i++) g.enemies[i].active = false;
		g.enemies[0] = (Enemy){ .active = true, .kind = KIND_BIRD, .x = g.px, .y = -2.0f, .spot_y = 0.0f, .awake = false, .dir = 1.0f };
		int hearts = g.hearts;
		game_update(&g, &in, 1.0f / 60.0f);
		CHECK(g.hearts == hearts, "rising through an enemy must not hurt");

		// falling onto the body with a parry already active: not "completely below", so it is a hit
		start_play(&g, 3);
		for (int i = 0; i < MAX_ENEMIES; i++) g.enemies[i].active = false;
		g.run = RUN_FLYING; g.grounded = false; g.left_ground = true; g.vy = 100.0f; g.py = 0.0f;
		g.pstate = PS_PARRY; g.ptimer = 0.15f;
		g.enemies[0] = (Enemy){ .active = true, .kind = KIND_BIRD, .x = g.px, .y = 4.0f, .spot_y = 5.0f, .dir = 1.0f };
		game_update(&g, &in, 1.0f / 60.0f);
		CHECK(g.hearts == 2 && g.stat_parries == 0, "an enemy on his body should hurt, not parry (hearts %d, parries %d)", g.hearts, g.stat_parries);

		// an enemy fully below during a perfect parry window: a perfect parry
		start_play(&g, 3);
		for (int i = 0; i < MAX_ENEMIES; i++) g.enemies[i].active = false;
		g.run = RUN_FLYING; g.grounded = false; g.left_ground = true; g.vy = 100.0f; g.py = 0.0f;
		g.pstate = PS_PARRY; g.ptimer = 0.15f;
		g.enemies[0] = (Enemy){ .active = true, .kind = KIND_BIRD, .x = g.px, .y = 40.0f, .spot_y = 49.0f, .dir = 1.0f };
		game_update(&g, &in, 1.0f / 60.0f);
		CHECK(g.stat_perfects == 1 && g.vy < -400.0f, "an enemy below should parry perfectly (perfects %d, vy %.0f)", g.stat_perfects, g.vy);
	}


	// 5. The 3DS has no tilt: a tilt-free input steers only with buttons.
	{
		start_play(&g, 9);
		GameInput in; memset(&in, 0, sizeof(in));
		g.run = RUN_FLYING; g.grounded = false; g.left_ground = true; g.vy = -300.0f; g.py = 0.0f;
		float x0 = g.px;
		in.keys_x = 1.0f;
		for (int i = 0; i < 30; i++) game_update(&g, &in, 1.0f / 60.0f);
		CHECK(g.px != x0, "the d-pad should steer");
	}

	// 6. Frogs leap in an arc: they rise, reach an apex, and fall back until they are gone.
	{
		start_play(&g, 11);
		for (int i = 0; i < MAX_ENEMIES; i++) g.enemies[i].active = false;
		GameInput in; memset(&in, 0, sizeof(in));
		g.run = RUN_FLYING; g.grounded = false; g.left_ground = true; g.hearts = 0 + 3;
		g.enemies[0] = (Enemy){ .active = true, .spot = true, .kind = KIND_FROG, .x = 100.0f, .y = -100.0f, .spot_y = -94.0f };
		float top = 1e9f, start = -100.0f; int frames = 0; bool gone = false;
		for (; frames < 60 * 20; frames++) {
			g.py = start - 400.0f; g.vy = 0.0f; g.px = 100.0f; g.cam_y = g.py;   // hold him above the frog
			game_update(&g, &in, 1.0f / 60.0f);
			if (!g.enemies[0].active) { gone = true; break; }
			if (g.enemies[0].y < top) top = g.enemies[0].y;
		}
		printf("frog rose %.0f px, gone after %d frames\n", start - top, frames);
		CHECK(gone, "the frog should fall away and vanish");
		CHECK(start - top > 140.0f && start - top < 280.0f, "the frog should rise about 195 px, rose %.0f", start - top);
	}

	// 7. Godmode: no damage, climbs without gravity, and nothing is saved.
	{
		start_play(&g, 21);
		g.godmode = true;
		BotMode m = { false, true };
		bool kinds[KIND_COUNT] = {0};
		int hearts_min = 99; int frames = 0;
		float best = 0.0f;
		for (; frames < 60 * 120; frames++) {
			GameInput in = bot(&g, m);
			game_update(&g, &in, 1.0f / 60.0f);
			if (g.run == RUN_FLYING) {
				if (g.hearts < hearts_min) hearts_min = g.hearts;
				for (int i = 0; i < MAX_ENEMIES; i++) if (g.enemies[i].active) kinds[g.enemies[i].kind] = true;
				if (g.max_rise > best) best = g.max_rise;
				if (frames % 20 == 0) game_draw(&g, &r);
			}
			if (g.run == RUN_FLYING && g.max_rise > 28000.0f) break;
		}
		int seen = 0; for (int k = 0; k < KIND_COUNT; k++) seen += kinds[k];
		printf("godmode: climbed %.0f m, hearts never below %d, %d of %d enemy kinds seen\n", best / (10.0f * 320.0f / 225.0f), hearts_min, seen, KIND_COUNT);
		CHECK(hearts_min == 3, "godmode took damage");
		CHECK(best > 22000.0f, "godmode should keep climbing (%.0f)", best);
		CHECK(seen == KIND_COUNT, "every enemy kind should show up on the way up (%d of %d)", seen, KIND_COUNT);
		GameInput in; memset(&in, 0, sizeof(in)); in.select = true;
		game_update(&g, &in, 1.0f / 60.0f);
		CHECK(g.run == RUN_OVER, "SELECT should end a godmode run");
		CHECK(g.save.coins == 0 && g.save.best_height == 0 && g.save.runs == 0, "a cheat run must not save anything");
	}

	// 8. Menus and the shop: buttons work by touch and by d-pad, buying costs coins, the save round trips.
	{
		game_init(&g, 5);
		CHECK(g.scene == SCENE_TITLE, "the game starts on the title screen");
		GameInput in; memset(&in, 0, sizeof(in));
		in.nav_down = true; game_update(&g, &in, 1.0f / 60.0f);
		in.nav_down = false; in.confirm = true; game_update(&g, &in, 1.0f / 60.0f);
		CHECK(g.scene == SCENE_SHOP, "down then A should open the shop");
		g.save.coins = 100;
		memset(&in, 0, sizeof(in)); in.touch_pressed = true; in.touch_x = 150.0f; in.touch_y = BOTTOM_Y + 20.0f;
		game_update(&g, &in, 1.0f / 60.0f);
		CHECK(g.save.levels[0] == 1 && g.save.coins == 85 && g.save_dirty, "touching the first row should buy Wide Green for 15 (coins %d)", g.save.coins);
		char text[96];
		game_save_text(&g, text, sizeof(text));
		Game h; game_init(&h, 1); game_load_save(&h, text);
		CHECK(h.save.coins == 85 && h.save.levels[0] == 1, "the save should round trip (%s)", text);
		memset(&in, 0, sizeof(in)); in.back = true; game_update(&g, &in, 1.0f / 60.0f);
		CHECK(g.scene == SCENE_TITLE, "B should go back");
		// cheats page toggles godmode
		memset(&in, 0, sizeof(in)); in.touch_pressed = true; in.touch_x = 160.0f; in.touch_y = BOTTOM_Y + 150.0f;
		game_update(&g, &in, 1.0f / 60.0f);
		CHECK(g.scene == SCENE_CHEATS, "touching CHEATS should open it");
		memset(&in, 0, sizeof(in)); in.confirm = true; game_update(&g, &in, 1.0f / 60.0f);
		CHECK(g.godmode, "A on the first cheat should turn godmode on");
		for (int s = 0; s < 4; s++) { g.scene = (Scene)s; game_draw(&g, &r); }
	}

	// 9. A normal run saves coins and the best height, and game over has its three buttons.
	{
		start_play(&g, 33);
		BotMode m = { true, true };
		for (int f = 0; f < 60 * 240 && g.run != RUN_OVER; f++) {
			GameInput in = bot(&g, m);
			game_update(&g, &in, 1.0f / 60.0f);
		}
		CHECK(g.run == RUN_OVER && g.save.runs == 1 && g.save.coins == game_run_coins(&g) && g.save.best_height == game_height_m(&g) && g.save_dirty,
		      "a normal run should save (runs %d, coins %d)", g.save.runs, g.save.coins);
		GameInput in; memset(&in, 0, sizeof(in));
		for (int f = 0; f < 60; f++) game_update(&g, &in, 1.0f / 60.0f);
		in.nav_down = true; game_update(&g, &in, 1.0f / 60.0f);
		in.nav_down = false; in.nav_down = true; game_update(&g, &in, 1.0f / 60.0f);
		in.nav_down = false; in.confirm = true; game_update(&g, &in, 1.0f / 60.0f);
		CHECK(g.scene == SCENE_TITLE, "the third game over button is MAIN MENU");
	}

	CHECK(bad_draws == 0, "%ld bad draw calls out of %ld", bad_draws, draw_calls);
	printf("%ld draw calls checked\n", draw_calls);
	printf(failures ? "\n%d FAILURES\n" : "\nALL PASSED\n", failures);
	return failures ? 1 : 0;
}
