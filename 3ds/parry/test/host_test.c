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
static void t_text(void *ud, float x, float y, float s, uint32_t c, int a, const char *str)
{
	(void)ud; (void)c; (void)a;
	draw_calls++;
	if (!isfinite(x) || !isfinite(y) || !isfinite(s) || str == NULL) bad_draws++;
}

static float wdx(float a, float b) { float d = fabsf(a - b); return d < WORLD_W - d ? d : WORLD_W - d; }

typedef struct { bool parry; bool perfect_launch; } BotMode;

// What the bot does this frame.
static GameInput bot(const Game *g, BotMode m)
{
	GameInput in;
	memset(&in, 0, sizeof(in));
	in.has_tilt = true;
	if (g->run == RUN_WAITING && g->meter_running && g->meter_age > 0.35f) {
		float want = m.perfect_launch ? 0.015f : 0.25f;
		if (fabsf(g->needle - 0.5f) < want) in.tap_pressed = true;
	}
	if (g->run == RUN_OVER) in.tap_pressed = true;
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
	Renderer r = { t_rect, t_text, NULL };
	static Game g;

	// 1. A perfect launch with no parries should climb about 1000 pixels (v squared over 2 g).
	{
		BotMode m = { false, true };
		game_init(&g, 7);
		float apex = 0.0f; bool seen = false;
		for (int f = 0; f < 60 * 20 && !seen; f++) {
			GameInput in = bot(&g, m);
			game_update(&g, &in, 1.0f / 60.0f);
			if (g.run == RUN_FLYING && g.vy >= 0.0f && g.left_ground) { apex = g.max_rise; seen = true; }
		}
		printf("perfect launch apex: %.1f px (power %.2f)\n", apex, g.launch_power);
		CHECK(seen, "never reached the top of the launch");
		CHECK(g.launch_power > 0.999f, "the bot did not get a perfect launch (%.2f)", g.launch_power);
		CHECK(apex > 985.0f && apex < 1030.0f, "perfect launch should climb about 1012 px, got %.1f", apex);
	}

	// 2. Meter numbers: green in the middle, fumble at the ends, weaker in between.
	{
		game_init(&g, 1);
		GameInput in; memset(&in, 0, sizeof(in));
		in.has_tilt = true;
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
			game_init(&g, seed * 7919u);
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
		printf("40 bot runs: %d ended, %ld parries, %ld hits, best climb %.0f px (%d m)\n", ended, total_parries, total_hits, best, (int)(best / 10.0f));
		CHECK(ended == 40, "not every run ended");
		CHECK(total_parries > 40, "the bot should land parries (%ld)", total_parries);
	}

	// 4. Rules: rising cannot be hurt, and an enemy touching his body cannot be parried.
	{
		game_init(&g, 3);
		GameInput in; memset(&in, 0, sizeof(in)); in.has_tilt = true;
		g.run = RUN_FLYING; g.grounded = false; g.left_ground = true; g.vy = -300.0f; g.py = 0.0f; g.ground_y = 270.0f;
		for (int i = 0; i < MAX_ENEMIES; i++) g.enemies[i].active = false;
		g.enemies[0] = (Enemy){ .active = true, .kind = KIND_BIRD, .x = g.px, .y = -2.0f, .spot_y = 0.0f, .awake = false, .dir = 1.0f };
		int hearts = g.hearts;
		game_update(&g, &in, 1.0f / 60.0f);
		CHECK(g.hearts == hearts, "rising through an enemy must not hurt");

		// falling onto the body with a parry already active: not "completely below", so it is a hit
		game_init(&g, 3);
		for (int i = 0; i < MAX_ENEMIES; i++) g.enemies[i].active = false;
		g.run = RUN_FLYING; g.grounded = false; g.left_ground = true; g.vy = 100.0f; g.py = 0.0f;
		g.pstate = PS_PARRY; g.ptimer = 0.15f;
		g.enemies[0] = (Enemy){ .active = true, .kind = KIND_BIRD, .x = g.px, .y = 4.0f, .spot_y = 5.0f, .dir = 1.0f };
		game_update(&g, &in, 1.0f / 60.0f);
		CHECK(g.hearts == 2 && g.stat_parries == 0, "an enemy on his body should hurt, not parry (hearts %d, parries %d)", g.hearts, g.stat_parries);

		// an enemy fully below during a perfect parry window: a perfect parry
		game_init(&g, 3);
		for (int i = 0; i < MAX_ENEMIES; i++) g.enemies[i].active = false;
		g.run = RUN_FLYING; g.grounded = false; g.left_ground = true; g.vy = 100.0f; g.py = 0.0f;
		g.pstate = PS_PARRY; g.ptimer = 0.15f;
		g.enemies[0] = (Enemy){ .active = true, .kind = KIND_BIRD, .x = g.px, .y = 22.0f, .spot_y = 27.0f, .dir = 1.0f };
		game_update(&g, &in, 1.0f / 60.0f);
		CHECK(g.stat_perfects == 1 && g.vy < -400.0f, "an enemy below should parry perfectly (perfects %d, vy %.0f)", g.stat_perfects, g.vy);
	}

	CHECK(bad_draws == 0, "%ld bad draw calls out of %ld", bad_draws, draw_calls);
	printf("%ld draw calls checked\n", draw_calls);
	printf(failures ? "\n%d FAILURES\n" : "\nALL PASSED\n", failures);
	return failures ? 1 : 0;
}
