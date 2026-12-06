#include "game.h"

#include <math.h>
#include <stdio.h>
#include <string.h>

// ---------- tuning: the same numbers as the Godot game ----------

#define GRAVITY          400.0f   // slowing down while rising
#define FALL_GRAVITY     260.0f   // speeding up while falling
#define LAUNCH_SPEED     900.0f   // at full power
#define MAX_FALL_SPEED   420.0f
#define PLUMMET_SPEED    1000.0f  // once disarmed
#define PLUMMET_GRAVITY  1200.0f
#define PARRY_WINDOW     0.15f
#define PERFECT_WINDOW   0.06f
#define COOLDOWN_TIME    0.25f
#define PERFECT_BOOST    500.0f
#define NORMAL_BOOST     300.0f
#define STEER_SPEED      260.0f
#define MAX_HEARTS       3
#define BLINK_TIME       0.5f
#define FLASH_TIME       0.15f
#define HIT_POP          220.0f
#define PIXELS_PER_METER 10.0f
#define COINS_PER_METER  0.1f
#define COIN_RATE        0.6f
#define NORMAL_PARRY_COINS  1.0f
#define PERFECT_PARRY_COINS 2.0f
#define RESTART_DELAY    0.6f
#define RISE_LOOK        (-75.0f)
#define FALL_LOOK        75.0f
#define LOOK_SPEED       5.0f
#define PLAYER_HALF      8.0f     // the swordsman is 16 x 16
#define ZONE_W           40.0f    // the parry zone under his feet
#define ZONE_H           40.0f
#define ZONE_CENTER      12.0f

// tilt: the 3DS reading that counts as a full lean, and how much near level counts as level
#define TILT_FULL        200.0f
#define TILT_DEAD        14.0f

// the launch meter
#define SWEEP_TIME       0.9f
#define GREEN_HALF       0.09f
#define FUMBLE_HALF      0.06f
#define MIN_POWER        0.4f
#define FUMBLE_POWER     0.12f
#define METER_GRACE      0.3f
#define METER_SHOW_TIME  0.8f

// enemies
#define WAKE_DISTANCE    400.0f
#define DRIFT_SPEED      30.0f    // critter floats up
#define BIRD_SPEED       70.0f
#define BALLOON_SPEED    22.0f
#define BALLOON_BOB      8.0f

// the spawner
#define GAP_MIN          55.0f
#define GAP_MAX          110.0f
#define FIRST_LEDGE      140.0f
#define SPAWN_AHEAD      400.0f
#define SPAWN_BELOW      550.0f
#define REFILL_MARGIN    300.0f
#define CLEAN_BEHIND     1200.0f
#define SPREAD_TRIES     8
#define SPREAD_RANGE     220.0f
#define SPREAD_ROOM      75.0f
#define LEDGE_W          48.0f

// ---------- the 12 colors ----------

#define C_MAROON  0x710042FFu
#define C_CRIMSON 0xAE2850FFu
#define C_ROSE    0xE5587BFFu
#define C_PINK    0xEC8DA1FFu
#define C_BLUSH   0xFBCCDCFFu
#define C_WHITE   0xFFFFFFFFu
#define C_ICE     0x95EEF4FFu
#define C_AQUA    0x78D3D8FFu
#define C_TEAL    0x00B5AEFFu
#define C_DEEP    0x017C83FFu
#define C_NAVY    0x005465FFu
#define C_BLACK   0x000000FFu

static const float    KIND_W[KIND_COUNT]     = {18.0f, 16.0f, 14.0f};
static const float    KIND_H[KIND_COUNT]     = {12.0f, 10.0f, 18.0f};
static const uint32_t KIND_COLOR[KIND_COUNT] = {C_TEAL, C_PINK, C_ROSE};

// ---------- small helpers ----------

static float rnd01(Game *g)
{
	g->rng ^= g->rng << 13;
	g->rng ^= g->rng >> 17;
	g->rng ^= g->rng << 5;
	return (float)(g->rng >> 8) / 16777216.0f;
}

static float rnd_range(Game *g, float a, float b) { return a + (b - a) * rnd01(g); }

static float clampf(float v, float lo, float hi) { return v < lo ? lo : (v > hi ? hi : v); }
static float minf2(float a, float b) { return a < b ? a : b; }
static float maxf2(float a, float b) { return a > b ? a : b; }

// Wraps a sideways position into the screen, like wrapf in Godot.
static float wrap_x(float x)
{
	x = fmodf(x, WORLD_W);
	if (x < 0.0f) x += WORLD_W;
	return x;
}

// Sideways distance, counting the screen edges as touching.
static float wrap_dx(float a, float b)
{
	float d = fabsf(a - b);
	return minf2(d, WORLD_W - d);
}

static float pingpong1(float t)
{
	float m = fmodf(t, 2.0f);
	return m > 1.0f ? 2.0f - m : m;
}

// ---------- zones: which enemies live at which altitude ----------

static float zone_weight(const float r[4], float alt)
{
	if (alt < r[0] || alt >= r[3]) return 0.0f;
	if (alt < r[1]) return (alt - r[0]) / (r[1] - r[0]);
	if (alt <= r[2]) return 1.0f;
	return 1.0f - (alt - r[2]) / (r[3] - r[2]);
}

static float altitude_m(const Game *g, float y)
{
	return maxf2((g->ground_y - y) / PIXELS_PER_METER, 0.0f);
}

// Sky color bands, by meters of altitude.
static uint32_t sky_color(float alt)
{
	if (alt >= 520.0f) return C_BLACK;
	if (alt >= 420.0f) return C_NAVY;
	if (alt >= 320.0f) return C_DEEP;
	if (alt >= 200.0f) return C_TEAL;
	if (alt >= 100.0f) return C_AQUA;
	return C_ICE;
}

// Only three kinds exist so far, so the zones borrow from them:
// the ground zone is critters, then birds, then a mix of birds and balloons that goes on up.
static int pick_kind(Game *g, float alt)
{
	static const float ground[4] = {0.0f, 0.0f, 60.0f, 200.0f};
	static const float bird[4]   = {20.0f, 80.0f, 200.0f, 350.0f};
	static const float jet[4]    = {150.0f, 250.0f, 400.0f, 550.0f};
	static const float space[4]  = {450.0f, 600.0f, 100000.0f, 100001.0f};
	float wg = zone_weight(ground, alt), wb = zone_weight(bird, alt);
	float wj = zone_weight(jet, alt), ws = zone_weight(space, alt);
	float total = wg + wb + wj + ws;
	if (total <= 0.0f) return KIND_CRITTER;
	float roll = rnd01(g) * total;
	if (roll < wg) return KIND_CRITTER;
	roll -= wg;
	if (roll < wb) return KIND_BIRD;
	roll -= wb;
	if (roll < wj) return rnd01(g) < 0.5f ? KIND_BIRD : KIND_BALLOON;
	return rnd01(g) < 0.5f ? KIND_BALLOON : KIND_BIRD;
}

// ---------- the spawner ----------

// How far this spot is from its nearest neighbor. Bigger means more room.
static float room_at(const Game *g, float x, float y)
{
	float nearest = 1000000.0f;
	for (int i = 0; i < MAX_ENEMIES; i++) {
		const Enemy *e = &g->enemies[i];
		if (!e->active) continue;
		float dy = e->spot_y - y;
		if (fabsf(dy) > SPREAD_RANGE) continue;
		float dx = wrap_dx(e->x, x);
		float d = sqrtf(dx * dx + dy * dy);
		if (d < nearest) nearest = d;
	}
	return nearest;
}

// Makes one enemy at height y. It tries a few places and keeps the one with the most room.
static void make_spot(Game *g, float y)
{
	Enemy *slot = NULL;
	for (int i = 0; i < MAX_ENEMIES; i++) {
		if (!g->enemies[i].active) { slot = &g->enemies[i]; break; }
	}
	if (slot == NULL) return;

	int kind = pick_kind(g, altitude_m(g, y));
	float x = rnd_range(g, 30.0f, WORLD_W - 30.0f);
	float best = room_at(g, x, y);
	for (int attempt = 0; attempt < SPREAD_TRIES - 1; attempt++) {
		if (best >= SPREAD_ROOM) break;
		float cx = rnd_range(g, 30.0f, WORLD_W - 30.0f);
		float room = room_at(g, cx, y);
		if (room > best) { best = room; x = cx; }
	}

	memset(slot, 0, sizeof(*slot));
	slot->active = true;
	slot->kind = kind;
	slot->x = x;
	slot->spot_y = y;
	slot->y = y - KIND_H[kind] / 2.0f;
	slot->home_y = slot->y;
	slot->dir = x < WORLD_W / 2.0f ? 1.0f : -1.0f;
	slot->weave_t = rnd01(g) * 6.2831853f;
}

// While he falls, fill any too-big gap between enemies in the band below him, out of sight.
static void refill_below(Game *g)
{
	float top = g->py + REFILL_MARGIN;
	float bottom = minf2(g->py + SPAWN_BELOW, g->floor_y);
	if (bottom <= top) return;

	float ys[MAX_ENEMIES + 2];
	int n = 0;
	ys[n++] = top - GAP_MIN;
	ys[n++] = bottom + GAP_MAX;
	for (int i = 0; i < MAX_ENEMIES; i++) {
		if (g->enemies[i].active) ys[n++] = g->enemies[i].spot_y;
	}
	// a plain sort: n is small
	for (int i = 1; i < n; i++) {
		float v = ys[i];
		int j = i - 1;
		while (j >= 0 && ys[j] > v) { ys[j + 1] = ys[j]; j--; }
		ys[j + 1] = v;
	}
	for (int i = 0; i + 1 < n; i++) {
		float a = ys[i], b = ys[i + 1];
		if (b - a <= GAP_MAX) continue;
		float y = a + rnd_range(g, GAP_MIN, GAP_MAX);
		if (y >= top && y <= bottom && y <= b - GAP_MIN) make_spot(g, y);
	}
}

static void update_spawner(Game *g)
{
	while (g->next_y > g->py - SPAWN_AHEAD) {
		make_spot(g, g->next_y);
		g->next_y -= rnd_range(g, GAP_MIN, GAP_MAX);
	}
	bool falling = g->run == RUN_FLYING && g->vy >= 0.0f;
	if (falling && g->hearts > 0) refill_below(g);

	for (int i = 0; i < MAX_ENEMIES; i++) {
		Enemy *e = &g->enemies[i];
		if (e->active && e->spot_y > g->py + CLEAN_BEHIND) e->active = false;
	}
}

// ---------- popups ----------

static void add_popup(Game *g, float x, float y, const char *text, uint32_t color)
{
	for (int i = 0; i < MAX_POPUPS; i++) {
		if (!g->popups[i].on) {
			Popup *p = &g->popups[i];
			p->on = true;
			p->x = x;
			p->y = y;
			p->t = 0.7f;
			p->color = color;
			snprintf(p->text, sizeof(p->text), "%s", text);
			return;
		}
	}
}

static void update_popups(Game *g, float dt)
{
	for (int i = 0; i < MAX_POPUPS; i++) {
		Popup *p = &g->popups[i];
		if (!p->on) continue;
		p->t -= dt;
		p->y -= 20.0f * dt;
		if (p->t <= 0.0f) p->on = false;
	}
}

// ---------- the player ----------

int game_height_m(const Game *g) { return (int)(g->max_rise / PIXELS_PER_METER); }

int game_run_coins(const Game *g)
{
	return (int)((g->parry_coins + g->max_rise / PIXELS_PER_METER * COINS_PER_METER) * COIN_RATE);
}

static bool is_falling(const Game *g) { return g->run == RUN_FLYING && g->vy >= 0.0f; }

static void hurt(Game *g, float pop)
{
	if (g->hearts > 0) g->hearts--;
	g->blink_timer = BLINK_TIME;
	g->flash_timer = FLASH_TIME;
	if (-pop < g->vy) g->vy = -pop;
}

static void boost(Game *g, float strength)
{
	if (-strength < g->vy) g->vy = -strength;
}

static bool parry_is_perfect(const Game *g)
{
	return g->pstate == PS_PARRY && (PARRY_WINDOW - g->ptimer) <= PERFECT_WINDOW;
}

static void set_pstate(Game *g, ParryState s, float duration)
{
	g->pstate = s;
	g->ptimer = duration;
}

static void launch(Game *g, float power)
{
	g->launch_power = power;
	g->vy = -LAUNCH_SPEED * power;
	g->just_launched = true;
	g->run = RUN_FLYING;
	g->left_ground = false;
	g->max_rise = 0.0f;
	g->start_y = g->py;
}

static void end_run(Game *g)
{
	g->run = RUN_OVER;
	g->over_timer = RESTART_DELAY;
	g->vx = g->vy = 0.0f;
	g->blink_timer = 0.0f;
	g->flash_timer = 0.0f;
}

// Is this needle spot a fumble? The two ends of the bar are.
static bool is_fumble(float pos) { return fabsf(pos - 0.5f) >= 0.5f - FUMBLE_HALF; }

static float power_at(float pos)
{
	if (is_fumble(pos)) return FUMBLE_POWER;
	float d = fabsf(pos - 0.5f);
	if (d <= GREEN_HALF) return 1.0f;
	float frac = (d - GREEN_HALF) / ((0.5f - FUMBLE_HALF) - GREEN_HALF);
	return 1.0f + (MIN_POWER - 1.0f) * clampf(frac, 0.0f, 1.0f);
}

static void meter_stop(Game *g)
{
	if (!g->meter_running || g->meter_age < METER_GRACE) return;
	g->meter_running = false;
	g->meter_done = true;
	g->meter_result_timer = METER_SHOW_TIME;
	bool fumbled = is_fumble(g->needle);
	float power = power_at(g->needle);
	if (fumbled)             snprintf(g->meter_text, sizeof(g->meter_text), "FUMBLE!");
	else if (power >= 0.999f) snprintf(g->meter_text, sizeof(g->meter_text), "PERFECT!");
	else if (power >= 0.7f)  snprintf(g->meter_text, sizeof(g->meter_text), "Good  %d%%", (int)(power * 100.0f));
	else                     snprintf(g->meter_text, sizeof(g->meter_text), "Weak  %d%%", (int)(power * 100.0f));
	launch(g, power);
}

static float get_steer(Game *g, const GameInput *in)
{
	if (in->keys_x != 0.0f) return clampf(in->keys_x, -1.0f, 1.0f);
	if (!in->has_tilt) return 0.0f;
	float lean = in->tilt_x - g->tilt_zero;
	float mag = fabsf(lean);
	if (mag <= TILT_DEAD) return 0.0f;
	float s = (mag - TILT_DEAD) / (TILT_FULL - TILT_DEAD);
	s = clampf(s, 0.0f, 1.0f);
	return lean < 0.0f ? -s : s;
}

static void update_parry_state(Game *g, const GameInput *in, float dt)
{
	g->ptimer -= dt;
	switch (g->pstate) {
	case PS_READY: {
		bool can = g->run == RUN_FLYING && g->hearts > 0 && !g->just_launched;
		if (can && in->tap_pressed) set_pstate(g, PS_PARRY, PARRY_WINDOW);
		break;
	}
	case PS_PARRY:
		if (g->ptimer <= 0.0f) {
			if (in->tap_held) set_pstate(g, PS_GUARD, 0.0f);
			else set_pstate(g, PS_COOLDOWN, COOLDOWN_TIME);
		}
		break;
	case PS_GUARD:
		if (!in->tap_held) set_pstate(g, PS_COOLDOWN, COOLDOWN_TIME);
		break;
	case PS_COOLDOWN:
		if (g->ptimer <= 0.0f) set_pstate(g, PS_READY, 0.0f);
		break;
	}
}

// ---------- enemies ----------

static void enemy_move(Game *g, Enemy *e, float dt)
{
	float below = g->py - e->y;
	bool alert = fabsf(below) < WAKE_DISTANCE;
	switch (e->kind) {
	case KIND_CRITTER:
		if (!e->awake && alert) e->awake = true;
		if (e->awake) e->y -= DRIFT_SPEED * dt;
		break;
	case KIND_BIRD:
		if (!e->awake && alert) e->awake = true;
		if (e->awake) e->x = wrap_x(e->x + e->dir * BIRD_SPEED * dt);
		break;
	case KIND_BALLOON:
		e->weave_t += dt * 1.5f;
		e->x = wrap_x(e->x + e->dir * BALLOON_SPEED * dt);
		e->y = e->home_y + sinf(e->weave_t) * BALLOON_BOB;
		break;
	}
}

// What happens when an enemy touches him.
//  - Parry and guard only count for an enemy completely below his feet.
//  - Only a falling him can be hit. Going up he passes through everything.
static void enemy_contact(Game *g, Enemy *e, bool falling)
{
	float w = KIND_W[e->kind], h = KIND_H[e->kind];
	float zone_cy = g->py + ZONE_CENTER;
	bool in_zone = wrap_dx(e->x, g->px) < (ZONE_W + w) / 2.0f && fabsf(e->y - zone_cy) < (ZONE_H + h) / 2.0f;
	float feet = g->py + PLAYER_HALF;
	float top = e->y - h / 2.0f;
	bool under = in_zone && top >= feet - 1.0f;

	if (under && g->pstate == PS_PARRY) {
		if (parry_is_perfect(g)) {
			boost(g, PERFECT_BOOST);
			g->parry_coins += PERFECT_PARRY_COINS;
			g->stat_perfects++;
			add_popup(g, e->x, e->y, "Perfect parry!", C_TEAL);
		} else {
			boost(g, NORMAL_BOOST);
			g->parry_coins += NORMAL_PARRY_COINS;
			add_popup(g, e->x, e->y, "Parried", C_BLUSH);
		}
		g->stat_parries++;
		e->active = false;
	} else if (under && g->pstate == PS_GUARD) {
		add_popup(g, e->x, e->y, "Guarded", C_AQUA);
		e->active = false;
	} else if (falling) {
		bool hit = wrap_dx(e->x, g->px) < (PLAYER_HALF * 2.0f + w) / 2.0f && fabsf(e->y - g->py) < (PLAYER_HALF * 2.0f + h) / 2.0f;
		if (hit) {
			hurt(g, HIT_POP);
			g->stat_hits++;
			add_popup(g, e->x, e->y, "Hit!", C_WHITE);
			e->active = false;
		}
	}
}

// ---------- the main update ----------

void game_init(Game *g, uint32_t seed)
{
	memset(g, 0, sizeof(*g));
	g->rng = seed ? seed : 0x1234567u;
	g->run = RUN_WAITING;
	g->pstate = PS_READY;
	g->hearts = MAX_HEARTS;
	g->px = WORLD_W / 2.0f;
	g->ground_y = 270.0f;          // his height standing on the ground
	g->py = g->ground_y;
	g->start_y = g->py;
	g->grounded = true;
	g->floor_y = g->ground_y - FIRST_LEDGE;
	g->next_y = g->floor_y;
	g->cam_off = RISE_LOOK;
	g->cam_y = g->py + g->cam_off;
	update_spawner(g);
}

void game_update(Game *g, const GameInput *in, float dt)
{
	g->just_launched = false;

	// After landing: wait a moment, then a tap starts over.
	if (g->run == RUN_OVER) {
		g->over_timer -= dt;
		update_popups(g, dt);
		if (in->tap_pressed && g->over_timer <= 0.0f) {
			uint32_t next = g->rng * 2654435761u + 12345u;
			game_init(g, next);
		}
		return;
	}

	// Moving
	if (!g->grounded) {
		float pull = g->vy < 0.0f ? GRAVITY : (g->hearts > 0 ? FALL_GRAVITY : PLUMMET_GRAVITY);
		float cap = g->hearts > 0 ? MAX_FALL_SPEED : PLUMMET_SPEED;
		g->vy = minf2(g->vy + pull * dt, cap);
		g->vx = get_steer(g, in) * STEER_SPEED;
	} else {
		g->vx = 0.0f;
		if (g->run == RUN_WAITING) {
			if (!g->tilt_zeroed && in->has_tilt) {
				g->tilt_zero = in->tilt_x;   // however he holds the 3DS at the start is "level"
				g->tilt_zeroed = true;
			}
			if (!g->meter_running && !g->meter_done) {
				g->meter_running = true;
				g->meter_t = 0.0f;
				g->needle = 0.0f;
				g->meter_age = 0.0f;
			} else if (in->tap_pressed) {
				meter_stop(g);
			}
		}
	}

	g->px = wrap_x(g->px + g->vx * dt);
	g->py += g->vy * dt;
	g->grounded = false;
	if (g->py >= g->ground_y) {
		g->py = g->ground_y;
		if (g->vy > 0.0f) g->vy = 0.0f;
		g->grounded = true;
	}

	// The needle keeps sweeping while the player decides.
	if (g->meter_running) {
		g->meter_age += dt;
		g->meter_t += dt / SWEEP_TIME;
		g->needle = pingpong1(g->meter_t);
	} else if (g->meter_done) {
		g->meter_result_timer -= dt;
	}

	if (g->run == RUN_FLYING) {
		g->max_rise = maxf2(g->max_rise, g->start_y - g->py);
		if (!g->left_ground) g->left_ground = !g->grounded;
		else if (g->grounded) end_run(g);
	}

	update_parry_state(g, in, dt);

	if (g->blink_timer > 0.0f) g->blink_timer -= dt;
	if (g->flash_timer > 0.0f) g->flash_timer -= dt;

	// The camera looks up while he climbs and down while he falls.
	float target = is_falling(g) ? FALL_LOOK : RISE_LOOK;
	g->cam_off += (target - g->cam_off) * minf2(LOOK_SPEED * dt, 1.0f);
	g->cam_y = g->py + g->cam_off;

	// The enemies only move and notice him while he is flying.
	if (g->run == RUN_FLYING) {
		bool falling = is_falling(g);
		for (int i = 0; i < MAX_ENEMIES; i++) {
			Enemy *e = &g->enemies[i];
			if (!e->active) continue;
			enemy_move(g, e, dt);
			// A disarmed him just plummets: nothing can touch him any more.
			if (e->active && g->hearts > 0) enemy_contact(g, e, falling);
		}
	}

	update_spawner(g);
	update_popups(g, dt);
}

// ---------- drawing ----------

static float to_x(float wx) { return wx * VIEW_SCALE; }
static float to_y(const Game *g, float wy) { return (wy - g->cam_y) * VIEW_SCALE + TALL_H / 2.0f; }

// A rectangle with a 1 pixel black border, given its center in screen pixels.
static void orect(const Renderer *r, float cx, float cy, float w, float h, uint32_t color)
{
	r->rect(r->ud, cx - w / 2.0f - 1.0f, cy - h / 2.0f - 1.0f, w + 2.0f, h + 2.0f, C_BLACK);
	r->rect(r->ud, cx - w / 2.0f, cy - h / 2.0f, w, h, color);
}

static uint32_t meter_color(float power)
{
	if (power >= 0.999f) return C_TEAL;
	if (power >= 0.85f) return C_BLUSH;
	if (power >= 0.7f) return C_PINK;
	if (power >= 0.55f) return C_ROSE;
	return C_CRIMSON;
}

static void draw_meter(const Game *g, const Renderer *r)
{
	if (!g->meter_running && !(g->meter_done && g->meter_result_timer > 0.0f)) return;
	float mx = (SCREEN_W - 170.0f) / 2.0f, my = TALL_H - 44.0f, mw = 170.0f, mh = 16.0f;
	r->rect(r->ud, mx, my, mw, mh, C_BLACK);
	int steps = 24;
	for (int i = 0; i < steps; i++) {
		float pos = (i + 0.5f) / steps;
		uint32_t col = is_fumble(pos) ? C_MAROON : meter_color(power_at(pos));
		r->rect(r->ud, mx + 1.0f + (mw - 2.0f) * i / steps, my + 1.0f, (mw - 2.0f) / steps + 0.5f, mh - 2.0f, col);
	}
	float nx = mx + 1.0f + (mw - 2.0f) * g->needle;
	r->rect(r->ud, nx - 2.0f, my - 3.0f, 4.0f, mh + 6.0f, C_BLACK);
	r->rect(r->ud, nx - 1.0f, my - 2.0f, 2.0f, mh + 4.0f, C_WHITE);
	if (g->meter_done) r->text(r->ud, SCREEN_W / 2.0f, my - 24.0f, 0.5f, C_WHITE, 1, g->meter_text);
}

void game_draw(const Game *g, const Renderer *r)
{
	char buf[64];

	// sky, and the ground
	float alt = altitude_m(g, g->py);
	r->rect(r->ud, -60.0f, 0.0f, SCREEN_W + 120.0f, (float)TALL_H, sky_color(alt));
	float ground_top = to_y(g, g->ground_y + PLAYER_HALF);
	if (ground_top < TALL_H) r->rect(r->ud, -60.0f, ground_top, SCREEN_W + 120.0f, (float)TALL_H, C_DEEP);

	// enemies, with a navy ledge under the critters
	for (int i = 0; i < MAX_ENEMIES; i++) {
		const Enemy *e = &g->enemies[i];
		if (!e->active) continue;
		float cx = to_x(e->x), cy = to_y(g, e->y);
		if (cy < -40.0f || cy > TALL_H + 40.0f) continue;
		if (e->kind == KIND_CRITTER) {
			orect(r, cx, to_y(g, e->spot_y) + 3.0f, LEDGE_W * VIEW_SCALE, 6.0f, C_NAVY);
		}
		orect(r, cx, cy, KIND_W[e->kind] * VIEW_SCALE, KIND_H[e->kind] * VIEW_SCALE, KIND_COLOR[e->kind]);
	}

	// the swordsman, who blinks after a hit
	bool visible = g->blink_timer <= 0.0f || ((int)(g->blink_timer * 20.0f)) % 2 == 0;
	if (visible) {
		uint32_t color;
		if (g->flash_timer > 0.0f) color = C_WHITE;
		else switch (g->pstate) {
			case PS_PARRY: color = C_WHITE; break;
			case PS_GUARD: color = C_AQUA; break;
			case PS_COOLDOWN: color = C_DEEP; break;
			default: color = g->hearts > 0 ? C_BLUSH : C_DEEP; break;   // dark teal means disarmed
		}
		float pcx = to_x(g->px), pcy = to_y(g, g->py);
		orect(r, pcx, pcy, PLAYER_HALF * 2.0f * VIEW_SCALE, PLAYER_HALF * 2.0f * VIEW_SCALE, color);
		if (g->pstate == PS_PARRY) {
			// a see-through box shows the parry zone under his feet
			r->rect(r->ud, pcx - ZONE_W / 2.0f * VIEW_SCALE, pcy + 8.0f * VIEW_SCALE, ZONE_W * VIEW_SCALE, 24.0f * VIEW_SCALE, 0xFFFFFF73u);
		}
	}

	// floating words
	for (int i = 0; i < MAX_POPUPS; i++) {
		const Popup *p = &g->popups[i];
		if (p->on) r->text(r->ud, to_x(p->x), to_y(g, p->y) - 8.0f, 0.4f, p->color, 1, p->text);
	}

	// The sides of the top screen are wider than the play area, so cover them.
	r->rect(r->ud, -60.0f, 0.0f, 60.0f, (float)TALL_H, C_BLACK);
	r->rect(r->ud, (float)SCREEN_W, 0.0f, 60.0f, (float)TALL_H, C_BLACK);

	// HUD
	for (int i = 0; i < g->hearts; i++) orect(r, 11.0f + i * 14.0f, 11.0f, 10.0f, 10.0f, C_ROSE);
	if (g->run == RUN_FLYING) {
		snprintf(buf, sizeof(buf), "%d m", game_height_m(g));
		r->text(r->ud, SCREEN_W - 6.0f, 2.0f, 0.45f, C_WHITE, 2, buf);
		snprintf(buf, sizeof(buf), "+%d coins", game_run_coins(g));
		r->text(r->ud, 6.0f, 20.0f, 0.4f, C_WHITE, 0, buf);
	}

	if (g->run == RUN_WAITING) {
		r->text(r->ud, SCREEN_W / 2.0f, TALL_H - 90.0f, 0.4f, C_WHITE, 1, "Tap to stop the needle in the green");
		r->text(r->ud, SCREEN_W / 2.0f, TALL_H - 74.0f, 0.4f, C_WHITE, 1, "Tilt or d-pad to steer");
	}
	draw_meter(g, r);

	if (g->run == RUN_OVER) {
		r->text(r->ud, SCREEN_W / 2.0f, 60.0f, 0.6f, C_WHITE, 1, "Run over");
		snprintf(buf, sizeof(buf), "Height: %d m", game_height_m(g));
		r->text(r->ud, SCREEN_W / 2.0f, 96.0f, 0.5f, C_WHITE, 1, buf);
		snprintf(buf, sizeof(buf), "Coins: +%d", game_run_coins(g));
		r->text(r->ud, SCREEN_W / 2.0f, 120.0f, 0.5f, C_WHITE, 1, buf);
		r->text(r->ud, SCREEN_W / 2.0f, 156.0f, 0.4f, C_WHITE, 1, "Tap to go again");
	}
}
