#include "game.h"

#include <math.h>
#include <stdio.h>
#include <string.h>

// ---------- tuning: the same numbers as the Godot game ----------

#define GRAVITY          (400.0f * K)   // slowing down while rising
#define FALL_GRAVITY     (260.0f * K)   // speeding up while falling
#define LAUNCH_SPEED     (900.0f * K)   // at full power
#define MAX_FALL_SPEED   (420.0f * K)
#define PLUMMET_SPEED    (1000.0f * K)  // once disarmed
#define PLUMMET_GRAVITY  (1200.0f * K)
#define DISARMED_END     1.2f     // disarmed and falling this long ends the run
#define PARRY_WINDOW     0.15f
#define PERFECT_WINDOW   0.06f
#define COOLDOWN_TIME    0.25f
#define PERFECT_BOOST    (500.0f * K)
#define NORMAL_BOOST     (300.0f * K)
#define STEER_SPEED      (260.0f * K)
#define GODMODE_CLIMB    (250.0f * K)   // cheat: how fast he rises with godmode on
#define MAX_HEARTS       3
#define BLINK_TIME       0.5f
#define FLASH_TIME       0.15f
#define HIT_POP          (220.0f * K)
#define PIXELS_PER_METER (10.0f * K)
#define COINS_PER_METER  0.1f
#define COIN_RATE        0.6f
#define NORMAL_PARRY_COINS  1.0f
#define PERFECT_PARRY_COINS 2.0f
#define RESTART_DELAY    0.6f
#define RISE_LOOK        (-75.0f * K)
#define FALL_LOOK        (75.0f * K)
#define LOOK_SPEED       5.0f
#define PLAYER_HALF      (8.0f * ART)     // the swordsman is 16 x 16

// The basic sword: its smear art is 28 x 27 and that is the parry zone. The zone's top edge is
// 5 below his middle (his hands). A longer sword later just changes these numbers.
#define ZONE_W           (28.0f * ART)
#define ZONE_H           (27.0f * ART)
#define ZONE_TOP         (5.0f * ART)

// the launch meter
#define SWEEP_TIME       0.9f
#define GREEN_HALF       0.09f
#define FUMBLE_HALF      0.06f
#define MIN_POWER        0.4f
#define FUMBLE_POWER     0.12f
#define METER_GRACE      0.3f
#define METER_SHOW_TIME  0.8f

// the shop
#define GREEN_STEP       0.015f
#define NEEDLE_STEP      0.12f
#define LAUNCH_STEP      (60.0f * K)

// enemies
#define WAKE_DISTANCE    (400.0f * K)
#define DRIFT_SPEED      (30.0f * K)    // critter floats up
#define WALK_FRAME_TIME  0.25f
#define WINDUP_TIME      0.6f     // frog
#define LEAP_SPEED       (260.0f * K)
#define LEAP_GRAVITY     (220.0f * K)
#define THROW_INTERVAL   1.6f     // imp
#define WARNING_TIME     0.4f
#define THROW_POSE_TIME  0.25f
#define ROCK_SPEED       (110.0f * K)
#define BIRD_SPEED       (70.0f * K)
#define FLAP_TIME        0.2f
#define SHIP_SPEED       (130.0f * K)
#define FLAME_TIME       0.1f
#define WEAVE_SPEED      2.0f     // alien
#define WEAVE_WIDTH      (40.0f * K)
#define BALLOON_SPEED    (22.0f * K)
#define BALLOON_BOB      (8.0f * K)
#define JET_INTERVAL     2.4f
#define JET_SPEED        (40.0f * K)
#define ROCKET_SPEED     (130.0f * K)
#define ROCKET_TURN      1.6f
#define LEDGE_W          (48.0f * ART)

// the spawner
#define GAP_MIN          (55.0f * K)
#define GAP_MAX          (110.0f * K)
#define FIRST_LEDGE      (140.0f * K)
#define SPAWN_AHEAD      (400.0f * K)
#define SPAWN_BELOW      (550.0f * K)
#define REFILL_MARGIN    (300.0f * K)
#define CLEAN_BEHIND     (1200.0f * K)
#define SPREAD_TRIES     8
#define SPREAD_RANGE     (220.0f * K)
#define SPREAD_ROOM      (75.0f * K)
#define ZONE_STRETCH     1.75f    // how much longer every zone lasts than its base length

// The two scale factors from the Godot game's metrics.gd. K is how much bigger the world got (it was
// 225 wide, now 320) and ART is how much bigger the art pixels are (old 16x16 art is shown at 2x).
#define K    (320.0f / 225.0f)
#define ART  2.0f

#define PI_F  3.14159265f
#define TAU_F 6.2831853f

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

// How big each kind's hit box is (the art is drawn around it).
static const float KIND_W[KIND_COUNT] = {12*ART, 12*ART, 11*ART, 8*ART, 13*ART, 26*ART, 10*ART, 26*ART, 28*ART, 9*ART};
static const float KIND_H[KIND_COUNT] = {12*ART, 12*ART, 13*ART, 8*ART, 9*ART, 16*ART, 5*ART, 20*ART, 18*ART, 9*ART};

// Art for each kind. The jet, alien and ship are drawn at twice their size.
static const int   KIND_ART[KIND_COUNT]   = {ART_CRITTER, ART_FROG, ART_IMP, ART_ROCK, ART_BIRD,
                                              ART_JET, ART_ROCKET, ART_ALIEN, ART_SHIP, ART_BALLOON};
static const float KIND_SCALE[KIND_COUNT] = {1, 1, 1, 1, 1, 2, 1, 2, 2, 1};
// Art whose hurtful part is not in the middle of its canvas: how far to slide it.
static const float KIND_ART_DY[KIND_COUNT] = {0, 0, 0, 0, 0, 0, 0, 4*ART, 0, 3*ART};

// His five poses are the five frames of swordsman.png.
enum { POSE_IDLE, POSE_UP, POSE_DOWN, POSE_PARRY, POSE_HURT };
static const float SWORD_HAND_X[5] = {13, 13, 13, 0, 14};
static const float SWORD_HAND_Y[5] = {11, 13, 9, 0, 7};
static const bool  SWORD_FLIP[5]   = {true, false, true, false, true};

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

// The four numbers of a zone: starts appearing, fully present, starts leaving, gone.
static float zone_weight(const float r[4], float alt)
{
	alt /= ZONE_STRETCH;
	if (alt < r[0] || alt >= r[3]) return 0.0f;
	if (alt < r[1]) return (alt - r[0]) / (r[1] - r[0]);
	if (alt <= r[2]) return 1.0f;
	return 1.0f - (alt - r[2]) / (r[3] - r[2]);
}

static float altitude_m(const Game *g, float y)
{
	return maxf2((g->ground_y - y) / PIXELS_PER_METER, 0.0f);
}

// Sky color bands, by meters of altitude. Space stops at NAVY so black outlines still show.
static uint32_t sky_color(float alt)
{
	alt /= ZONE_STRETCH;
	if (alt >= 420.0f) return C_NAVY;
	if (alt >= 320.0f) return C_DEEP;
	if (alt >= 200.0f) return C_TEAL;
	if (alt >= 100.0f) return C_AQUA;
	return C_ICE;
}

// Picks a zone by how present each is, then a kind by that zone's mix.
static int pick_from(Game *g, const int *kinds, const float *shares, int n)
{
	float pick = rnd01(g);
	int last = kinds[n - 1];
	for (int i = 0; i < n; i++) {
		last = kinds[i];
		pick -= shares[i];
		if (pick <= 0.0f) return kinds[i];
	}
	return last;
}

static int pick_kind(Game *g, float alt)
{
	static const float ground[4] = {0.0f, 0.0f, 60.0f, 200.0f};
	static const float bird[4]   = {20.0f, 80.0f, 200.0f, 350.0f};
	static const float jet[4]    = {150.0f, 250.0f, 400.0f, 550.0f};
	static const float space[4]  = {450.0f, 600.0f, 100000.0f, 100001.0f};
	static const int   gk[3] = {KIND_CRITTER, KIND_FROG, KIND_IMP};
	static const float gs[3] = {0.5f, 0.3f, 0.2f};
	static const int   bk[1] = {KIND_BIRD};
	static const float bs[1] = {1.0f};
	static const int   jk[3] = {KIND_JET, KIND_BIRD, KIND_BALLOON};
	static const float js[3] = {0.4f, 0.3f, 0.3f};
	static const int   sk[2] = {KIND_ALIEN, KIND_SHIP};
	static const float ss[2] = {0.6f, 0.4f};

	float wg = zone_weight(ground, alt), wb = zone_weight(bird, alt);
	float wj = zone_weight(jet, alt), ws = zone_weight(space, alt);
	float total = wg + wb + wj + ws;
	if (total <= 0.0f) return KIND_CRITTER;
	float roll = rnd01(g) * total;
	if (wg > 0.0f && roll < wg) return pick_from(g, gk, gs, 3);
	roll -= wg;
	if (wb > 0.0f && roll < wb) return pick_from(g, bk, bs, 1);
	roll -= wb;
	if (wj > 0.0f && roll < wj) return pick_from(g, jk, js, 3);
	return pick_from(g, sk, ss, 2);
}

// ---------- the spawner ----------

static bool needs_ledge(int kind) { return kind == KIND_CRITTER || kind == KIND_FROG || kind == KIND_IMP; }

// One try at a left-right spot for this kind of enemy.
static float candidate_x(Game *g, int kind)
{
	if (kind == KIND_IMP || kind == KIND_JET) return rnd01(g) < 0.5f ? 24.0f * K : WORLD_W - 24.0f * K;   // shooters sit at the sides
	if (kind == KIND_ALIEN) return rnd_range(g, 50.0f * K, WORLD_W - 50.0f * K);                          // room to swing both ways
	return rnd_range(g, 30.0f * K, WORLD_W - 30.0f * K);
}

// How far this spot is from its nearest neighbor. Bigger means more room.
static float room_at(const Game *g, float x, float y)
{
	float nearest = 1000000.0f;
	for (int i = 0; i < MAX_ENEMIES; i++) {
		const Enemy *e = &g->enemies[i];
		if (!e->active || !e->spot) continue;
		float dy = e->spot_y - y;
		if (fabsf(dy) > SPREAD_RANGE) continue;
		float dx = wrap_dx(e->x, x);
		float d = sqrtf(dx * dx + dy * dy);
		if (d < nearest) nearest = d;
	}
	return nearest;
}

static Enemy *free_slot(Game *g)
{
	for (int i = 0; i < MAX_ENEMIES; i++) {
		if (!g->enemies[i].active) return &g->enemies[i];
	}
	return NULL;
}

// Makes one enemy at height y. It tries a few places and keeps the one with the most room.
static void make_spot(Game *g, float y)
{
	Enemy *slot = free_slot(g);
	if (slot == NULL) return;

	int kind = pick_kind(g, altitude_m(g, y));
	float x = candidate_x(g, kind);
	float best = room_at(g, x, y);
	for (int attempt = 0; attempt < SPREAD_TRIES - 1; attempt++) {
		if (best >= SPREAD_ROOM) break;
		float cx = candidate_x(g, kind);
		float room = room_at(g, cx, y);
		if (room > best) { best = room; x = cx; }
	}

	memset(slot, 0, sizeof(*slot));
	slot->active = true;
	slot->spot = true;
	slot->kind = kind;
	slot->x = x;
	slot->spot_y = y;
	slot->y = y - KIND_H[kind] / 2.0f;
	slot->home_y = slot->y;
	slot->dir = x < WORLD_W / 2.0f ? 1.0f : -1.0f;
	slot->weave_t = rnd01(g) * TAU_F;
	// so a flock does not move in step, and the first shot comes sooner
	if (kind == KIND_BIRD) slot->timer = rnd01(g) * FLAP_TIME * 2.0f;
	if (kind == KIND_IMP) slot->timer = THROW_INTERVAL * 0.5f;
	if (kind == KIND_JET) slot->timer = JET_INTERVAL * 0.5f;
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
		if (g->enemies[i].active && g->enemies[i].spot) ys[n++] = g->enemies[i].spot_y;
	}
	for (int i = 1; i < n; i++) {   // a plain sort: n is small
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

static bool is_falling(const Game *g) { return g->run == RUN_FLYING && g->vy >= 0.0f && !g->godmode; }

static void update_spawner(Game *g)
{
	while (g->next_y > g->py - SPAWN_AHEAD) {
		make_spot(g, g->next_y);
		g->next_y -= rnd_range(g, GAP_MIN, GAP_MAX);
	}
	if (is_falling(g) && g->hearts > 0) refill_below(g);

	for (int i = 0; i < MAX_ENEMIES; i++) {
		Enemy *e = &g->enemies[i];
		if (e->active && e->y > g->py + CLEAN_BEHIND) e->active = false;
	}
}

// ---------- the burst of bits when an enemy is gone ----------

static void spawn_burst(Game *g, float x, float y, const uint32_t *colors, int ncolors, int count, float speed)
{
	int made = 0;
	for (int i = 0; i < MAX_BITS && made < count; i++) {
		Bit *b = &g->bits[i];
		if (b->on) continue;
		float angle = TAU_F * ((float)made + rnd01(g) * 0.6f) / (float)count;
		float fast = speed * rnd_range(g, 0.5f, 1.0f);
		b->on = true;
		b->x = x;
		b->y = y;
		b->vx = cosf(angle) * fast;
		b->vy = sinf(angle) * fast;
		b->life = 0.35f * rnd_range(g, 0.7f, 1.0f);
		b->color = colors[(int)(rnd01(g) * (float)ncolors) % ncolors];
		made++;
	}
}

static void update_bits(Game *g, float dt)
{
	float slow = powf(0.92f, dt * 60.0f);   // they slow down as they go
	for (int i = 0; i < MAX_BITS; i++) {
		Bit *b = &g->bits[i];
		if (!b->on) continue;
		b->life -= dt;
		b->x += b->vx * dt;
		b->y += b->vy * dt;
		b->vx *= slow;
		b->vy *= slow;
		if (b->life <= 0.0f) b->on = false;
	}
}

// ---------- the player ----------

int game_height_m(const Game *g) { return (int)(g->max_rise / PIXELS_PER_METER); }

int game_run_coins(const Game *g)
{
	return (int)((g->parry_coins + g->max_rise / PIXELS_PER_METER * COINS_PER_METER) * COIN_RATE);
}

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
	return g->pstate == PS_PARRY && (g->parry_window - g->ptimer) <= PERFECT_WINDOW;
}

static void set_pstate(Game *g, ParryState s, float duration)
{
	g->pstate = s;
	g->ptimer = duration;
}

static void launch(Game *g, float power)
{
	g->launch_power = power;
	g->vy = -g->launch_speed * power;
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
	g->cursor = 0;
	g->new_best = false;
	// A run with a cheat on never counts: no coins, no best height.
	if (!g->godmode) {
		int height = game_height_m(g);
		g->save.runs++;
		g->save.coins += game_run_coins(g);
		if (height > g->save.best_height) {
			g->save.best_height = height;
			g->new_best = true;
		}
		g->save_dirty = true;
	}
}

// Is this needle spot a fumble? The two ends of the bar are.
static bool is_fumble(float pos) { return fabsf(pos - 0.5f) >= 0.5f - FUMBLE_HALF; }

static float power_at(const Game *g, float pos)
{
	if (is_fumble(pos)) return FUMBLE_POWER;
	float d = fabsf(pos - 0.5f);
	if (d <= g->green_half) return 1.0f;
	float frac = (d - g->green_half) / ((0.5f - FUMBLE_HALF) - g->green_half);
	return 1.0f + (MIN_POWER - 1.0f) * clampf(frac, 0.0f, 1.0f);
}

static void meter_stop(Game *g)
{
	if (!g->meter_running || g->meter_age < METER_GRACE) return;
	g->meter_running = false;
	g->meter_done = true;
	g->meter_result_timer = METER_SHOW_TIME;
	bool fumbled = is_fumble(g->needle);
	float power = power_at(g, g->needle);
	if (fumbled)              snprintf(g->meter_text, sizeof(g->meter_text), "FUMBLE!");
	else if (power >= 0.999f) snprintf(g->meter_text, sizeof(g->meter_text), "PERFECT!");
	else if (power >= 0.7f)   snprintf(g->meter_text, sizeof(g->meter_text), "Good  %d%%", (int)(power * 100.0f));
	else                      snprintf(g->meter_text, sizeof(g->meter_text), "Weak  %d%%", (int)(power * 100.0f));
	launch(g, power);
}

// Sideways input from -1 (full left) to 1 (full right). The 3DS has no tilt now: buttons only.
static float get_steer(const GameInput *in) { return clampf(in->keys_x, -1.0f, 1.0f); }

static void update_parry_state(Game *g, const GameInput *in, float dt)
{
	g->ptimer -= dt;
	switch (g->pstate) {
	case PS_READY: {
		bool can = g->run == RUN_FLYING && g->hearts > 0 && !g->just_launched;
		if (can && in->tap_pressed) set_pstate(g, PS_PARRY, g->parry_window);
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

// Makes a shot (an imp's rock or a jet's rocket) at a spot, flying at this velocity.
static void spawn_shot(Game *g, int kind, float x, float y, float vx, float vy)
{
	Enemy *s = free_slot(g);
	if (s == NULL) return;
	memset(s, 0, sizeof(*s));
	s->active = true;
	s->kind = kind;
	s->x = x;
	s->y = y;
	s->vx = vx;
	s->vy = vy;
	s->angle = atan2f(vy, vx);   // a rocket's art points right, so turn it the way it flies
}

// Direction toward where he will be when something of this speed arrives.
static void aim_at(const Game *g, const Enemy *e, float speed, float *ax, float *ay)
{
	float dx = g->px - e->x, dy = g->py - e->y;
	float distance = sqrtf(dx * dx + dy * dy);
	float tx = g->px + g->vx * (distance / speed);
	float ty = g->py + g->vy * (distance / speed);
	float ddx = tx - e->x, ddy = ty - e->y;
	float len = sqrtf(ddx * ddx + ddy * ddy);
	if (len < 0.0001f) { *ax = 0.0f; *ay = -1.0f; return; }
	*ax = ddx / len;
	*ay = ddy / len;
}

// Imp and jet: while he is nearby, shoot something at him now and then.
static void enemy_shooter(Game *g, Enemy *e, bool alert, float dt)
{
	bool jet = e->kind == KIND_JET;
	float interval = jet ? JET_INTERVAL : THROW_INTERVAL;
	if (jet) {
		// A jet cruises across the sky (around the screen edge like birds) while it shoots.
		if (!e->awake && alert) e->awake = true;
		if (e->awake) e->x = wrap_x(e->x + e->dir * JET_SPEED * dt);
		e->flip = e->dir < 0.0f;   // it faces the way it flies
	} else {
		e->flip = g->px < e->x;    // the imp faces him
	}
	e->throw_left -= dt;
	e->tint = 0.0f;
	if (!alert) {
		if (!jet) e->frame = 0;
		return;
	}
	e->timer -= dt;
	bool warning = e->timer < 0.3f;
	if (!jet) {
		// 2 throw (just let go), 1 wind up (the warning), 0 idle in between
		e->frame = e->throw_left > 0.0f ? 2 : (e->timer < WARNING_TIME ? 1 : 0);
	} else if (warning && ((int)(e->timer * 20.0f)) % 2 == 0) {
		e->tint = 0.5f;            // a jet has one frame, so its warning is a flicker of brightness
	}
	if (e->timer <= 0.0f) {
		e->timer = interval;
		e->throw_left = THROW_POSE_TIME;
		float speed = jet ? ROCKET_SPEED : ROCK_SPEED;
		float ax, ay;
		aim_at(g, e, speed, &ax, &ay);
		spawn_shot(g, jet ? KIND_ROCKET : KIND_ROCK, e->x, e->y, ax * speed, ay * speed);
	}
}

static bool off_sides(const Enemy *e) { return e->x < -20.0f || e->x > WORLD_W + 20.0f; }

static void enemy_move(Game *g, Enemy *e, float dt)
{
	float below = g->py - e->y;
	bool alert = fabsf(below) < WAKE_DISTANCE;
	switch (e->kind) {
	case KIND_CRITTER:
		if (!e->awake && alert) e->awake = true;
		if (e->awake) {
			e->y -= DRIFT_SPEED * dt;
			// frames 1 and 2 are the two walking poses, taking turns
			e->timer += dt;
			e->frame = 1 + (int)(e->timer / WALK_FRAME_TIME) % 2;
		}
		break;
	case KIND_FROG:
		// frame 0 chilling, 1 getting ready, 2 jumping. The jump frame is a front view: never flipped.
		e->flip = g->px < e->x && e->phase != PHASE_LEAP;
		if (e->phase == PHASE_SLEEP) {
			e->frame = 0;
			if (alert) { e->phase = PHASE_WINDUP; e->timer = WINDUP_TIME; }
		} else if (e->phase == PHASE_WINDUP) {
			e->frame = 1;
			e->timer -= dt;
			if (e->timer <= 0.0f) {
				float ax, ay;
				e->phase = PHASE_LEAP;
				e->frame = 2;
				e->flip = false;
				aim_at(g, e, LEAP_SPEED, &ax, &ay);
				e->vx = ax * LEAP_SPEED;
				e->vy = ay * LEAP_SPEED;
				e->timer = 12.0f;
			}
		} else {
			// A real jump: gravity bends the path, so it rises, reaches an apex, and falls back.
			e->vy += LEAP_GRAVITY * dt;
			e->x = wrap_x(e->x + e->vx * dt);
			e->y += e->vy * dt;
			e->timer -= dt;
			if (e->timer <= 0.0f || e->y > g->py + 450.0f * K) e->active = false;
		}
		break;
	case KIND_IMP:
	case KIND_JET:
		enemy_shooter(g, e, alert, dt);
		break;
	case KIND_ROCK:
		e->x += e->vx * dt;
		e->y += e->vy * dt;
		e->timer += dt;
		if (e->timer > 4.0f || off_sides(e)) e->active = false;
		break;
	case KIND_ROCKET: {
		// A rocket bends toward him, but only so fast, so a sideways dodge can shake it.
		float hl = sqrtf(e->vx * e->vx + e->vy * e->vy);
		float hx = hl > 0.0001f ? e->vx / hl : 1.0f, hy = hl > 0.0001f ? e->vy / hl : 0.0f;
		float wx = g->px - e->x, wy = g->py - e->y;
		float wl = sqrtf(wx * wx + wy * wy);
		if (wl > 0.0001f) { wx /= wl; wy /= wl; } else { wx = hx; wy = hy; }
		float turn = clampf(atan2f(hx * wy - hy * wx, hx * wx + hy * wy), -ROCKET_TURN * dt, ROCKET_TURN * dt);
		float c = cosf(turn), s = sinf(turn);
		float nx = hx * c - hy * s, ny = hx * s + hy * c;
		e->vx = nx * ROCKET_SPEED;
		e->vy = ny * ROCKET_SPEED;
		e->angle = atan2f(e->vy, e->vx);
		e->x += e->vx * dt;
		e->y += e->vy * dt;
		e->timer += dt;
		if (e->timer > 4.0f || off_sides(e)) e->active = false;
		break;
	}
	case KIND_BIRD:
		if (!e->awake && alert) e->awake = true;
		e->timer += dt;
		e->frame = (int)(e->timer / FLAP_TIME) % 2;   // flaps all the time, and faces the way it flies
		e->flip = e->dir < 0.0f;
		if (e->awake) e->x = wrap_x(e->x + e->dir * BIRD_SPEED * dt);
		break;
	case KIND_SHIP:
		if (!e->awake && alert) e->awake = true;
		e->angle = e->dir * PI_F / 2.0f;   // the art points up: a quarter turn puts the nose first
		e->timer += dt;
		e->frame = (int)(e->timer / FLAME_TIME) % 2;
		if (e->awake) e->x = wrap_x(e->x + e->dir * SHIP_SPEED * dt);
		break;
	case KIND_ALIEN:
		if (!e->awake && alert) { e->awake = true; e->home_x = e->x; }
		if (e->awake) {
			e->weave_t += dt * WEAVE_SPEED;
			e->x = e->home_x + sinf(e->weave_t) * WEAVE_WIDTH;
		}
		break;
	case KIND_BALLOON: {
		e->weave_t += dt * 1.5f;
		e->x = wrap_x(e->x + e->dir * BALLOON_SPEED * dt);
		e->y = e->home_y + sinf(e->weave_t) * BALLOON_BOB;
		// Lean with the sway: the sheet's frames are 0 slight left, 1 further left, 2 full right, 3 slight right.
		float lean = cosf(e->weave_t);
		e->frame = lean > 0.66f ? 2 : (lean > 0.0f ? 3 : (lean > -0.66f ? 0 : 1));
		break;
	}
	}
}

// How wide and tall an enemy's hit box is right now. A rocket turns, so its box is the one around its turned shape.
static void enemy_box(const Enemy *e, float *w, float *h)
{
	*w = KIND_W[e->kind];
	*h = KIND_H[e->kind];
	if (e->kind == KIND_ROCKET) {
		float c = fabsf(cosf(e->angle)), s = fabsf(sinf(e->angle));
		*w = c * KIND_W[KIND_ROCKET] + s * KIND_H[KIND_ROCKET];
		*h = s * KIND_W[KIND_ROCKET] + c * KIND_H[KIND_ROCKET];
	}
}

// Flash white for a blink, then burst into bits. The color says how it ended.
static void resolve(Enemy *e, uint32_t color, bool perfect)
{
	e->resolved = true;
	e->resolve_t = 0.08f;
	e->resolve_color = color;   // the burst is made when the flash ends, so remember how it ended
	e->resolve_perfect = perfect;
}

// What happens when an enemy touches him.
//  - Parry and guard only count for an enemy completely below his feet.
//  - Only a falling him can be hit. Going up he passes through everything.
static void enemy_contact(Game *g, Enemy *e, bool falling)
{
	float w, h;
	enemy_box(e, &w, &h);
	float zone_cy = g->py + g->zone_center;
	bool in_zone = wrap_dx(e->x, g->px) < (g->zone_w + w) / 2.0f && fabsf(e->y - zone_cy) < (g->zone_h + h) / 2.0f;
	float feet = g->py + PLAYER_HALF;
	float top = e->y - h / 2.0f;
	bool under = in_zone && top >= feet - 1.0f;

	if (under && g->pstate == PS_PARRY) {
		if (parry_is_perfect(g)) {
			boost(g, PERFECT_BOOST);
			g->parry_coins += PERFECT_PARRY_COINS;
			g->stat_perfects++;
			resolve(e, C_TEAL, true);
		} else {
			boost(g, NORMAL_BOOST);
			g->parry_coins += NORMAL_PARRY_COINS;
			resolve(e, C_BLUSH, false);
		}
		g->stat_parries++;
	} else if (under && g->pstate == PS_GUARD) {
		resolve(e, C_AQUA, false);
	} else if (falling && !g->godmode) {
		bool hit = wrap_dx(e->x, g->px) < (PLAYER_HALF * 2.0f + w) / 2.0f && fabsf(e->y - g->py) < (PLAYER_HALF * 2.0f + h) / 2.0f;
		if (hit) {
			hurt(g, HIT_POP);
			g->stat_hits++;
			resolve(e, C_WHITE, false);
		}
	}
}

// Resolved enemies flash for a moment, then burst and are gone.
static void update_resolved(Game *g, Enemy *e, float dt)
{
	e->resolve_t -= dt;
	if (e->resolve_t > 0.0f) return;
	uint32_t colors[3] = {e->resolve_color, C_WHITE, C_ICE};
	if (e->resolve_perfect) spawn_burst(g, e->x, e->y, colors, 3, 10, 110.0f * K);
	else         spawn_burst(g, e->x, e->y, colors, 2, 6, 70.0f * K);
	e->active = false;
}

// ---------- starting over, and the save ----------

static void apply_upgrades(Game *g)
{
	g->max_hearts = MAX_HEARTS + g->save.levels[3];
	g->launch_speed = LAUNCH_SPEED + LAUNCH_STEP * (float)g->save.levels[2];
	g->green_half = GREEN_HALF + GREEN_STEP * (float)g->save.levels[0];
	g->sweep_time = SWEEP_TIME + NEEDLE_STEP * (float)g->save.levels[1];
}

// Resets everything about a run. The save, cheats and menu state are kept.
static void begin_run(Game *g, uint32_t seed)
{
	Scene scene = g->scene;
	int cursor = g->cursor;
	SaveData save = g->save;
	bool dirty = g->save_dirty, god = g->godmode;
	memset(g, 0, sizeof(*g));
	g->scene = scene;
	g->cursor = cursor;
	g->save = save;
	g->save_dirty = dirty;
	g->godmode = god;

	g->rng = seed ? seed : 0x1234567u;
	g->run = RUN_WAITING;
	g->pstate = PS_READY;
	apply_upgrades(g);
	g->hearts = g->max_hearts;
	g->parry_window = PARRY_WINDOW;
	g->zone_w = ZONE_W;
	g->zone_h = ZONE_H;
	g->zone_center = ZONE_TOP + ZONE_H / 2.0f;
	g->px = WORLD_W / 2.0f;
	g->ground_y = 380.0f;          // his height standing on the ground
	g->py = g->ground_y;
	g->start_y = g->py;
	g->grounded = true;
	g->floor_y = g->ground_y - FIRST_LEDGE;
	g->next_y = g->floor_y;
	g->cam_off = RISE_LOOK;
	g->cam_y = g->py + g->cam_off;
	update_spawner(g);
}

void game_init(Game *g, uint32_t seed)
{
	memset(g, 0, sizeof(*g));
	g->scene = SCENE_TITLE;
	begin_run(g, seed);
}

// The save is one line: "PTM1 coins best runs level0 level1 level2 level3".
void game_load_save(Game *g, const char *text)
{
	int v[3 + SHOP_ITEMS];
	if (sscanf(text, "PTM1 %d %d %d %d %d %d %d", &v[0], &v[1], &v[2], &v[3], &v[4], &v[5], &v[6]) != 7) return;
	g->save.coins = v[0] < 0 ? 0 : v[0];
	g->save.best_height = v[1] < 0 ? 0 : v[1];
	g->save.runs = v[2] < 0 ? 0 : v[2];
	for (int i = 0; i < SHOP_ITEMS; i++) g->save.levels[i] = v[3 + i] < 0 ? 0 : v[3 + i];
	apply_upgrades(g);
	if (g->run == RUN_WAITING) g->hearts = g->max_hearts;
}

int game_save_text(const Game *g, char *out, int size)
{
	return snprintf(out, (size_t)size, "PTM1 %d %d %d %d %d %d %d\n", g->save.coins, g->save.best_height, g->save.runs,
	                g->save.levels[0], g->save.levels[1], g->save.levels[2], g->save.levels[3]);
}

// ---------- the shop ----------

typedef struct { const char *name, *desc; int max; float base, growth; } ShopDef;
static const ShopDef SHOP[SHOP_ITEMS] = {
	{"Wide Green",  "A bigger green zone on the launch meter.", 5, 15.0f, 1.7f},
	{"Slow Needle", "The meter needle sweeps more slowly.",     4, 20.0f, 1.7f},
	{"Power Launch","A perfect launch goes higher.",            5, 25.0f, 1.8f},
	{"Extra Heart", "Start every run with one more heart.",     3, 40.0f, 2.2f},
};

// Price of the next level, or -1 if it is already maxed.
static int shop_cost(const Game *g, int i)
{
	if (g->save.levels[i] >= SHOP[i].max) return -1;
	return (int)roundf(SHOP[i].base * powf(SHOP[i].growth, (float)g->save.levels[i]));
}

static void shop_buy(Game *g, int i)
{
	int cost = shop_cost(g, i);
	if (cost < 0 || g->save.coins < cost) return;
	g->save.coins -= cost;
	g->save.levels[i]++;
	g->save_dirty = true;
	apply_upgrades(g);
	g->hearts = g->max_hearts;
}

// ---------- the menus ----------

typedef struct { float x, y, w, h; } Rect;

static bool rect_has(Rect r, float x, float y) { return x >= r.x && x < r.x + r.w && y >= r.y && y < r.y + r.h; }

// The buttons sit on the bottom screen, the only one that feels touches.
static const Rect TITLE_BTNS[3] = {{60, BOTTOM_Y + 18, 200, 46}, {60, BOTTOM_Y + 72, 200, 46}, {60, BOTTOM_Y + 126, 200, 46}};
static const Rect OVER_BTNS[3]  = {{60, BOTTOM_Y + 18, 200, 40}, {60, BOTTOM_Y + 64, 200, 40}, {60, BOTTOM_Y + 110, 200, 40}};
static const Rect CHEAT_BTNS[2] = {{20, BOTTOM_Y + 18, 280, 46}, {100, BOTTOM_Y + 170, 120, 40}};
static const Rect END_BTN       = {SCREEN_W - 72, TALL_H - 38, 66, 30};

static Rect shop_rect(int i)
{
	if (i < SHOP_ITEMS) return (Rect){10, BOTTOM_Y + 4 + 48 * (float)i, 300, 44};
	return (Rect){100, BOTTOM_Y + 4 + 48 * SHOP_ITEMS + 2, 120, 34};
}

// Moves the pick with the d-pad and returns the button chosen by A or a touch, or -1.
static int menu_pick(Game *g, const GameInput *in, int count, Rect (*rect_of)(int, const void *), const void *ctx)
{
	if (in->nav_down) g->cursor = (g->cursor + 1) % count;
	if (in->nav_up) g->cursor = (g->cursor + count - 1) % count;
	if (in->touch_pressed) {
		for (int i = 0; i < count; i++) {
			if (rect_has(rect_of(i, ctx), in->touch_x, in->touch_y)) { g->cursor = i; return i; }
		}
	}
	if (in->confirm) return g->cursor;
	return -1;
}

static Rect rects_from_array(int i, const void *ctx) { return ((const Rect *)ctx)[i]; }
static Rect rects_from_shop(int i, const void *ctx) { (void)ctx; return shop_rect(i); }

static void go_to(Game *g, Scene s)
{
	g->scene = s;
	g->cursor = 0;
}

static void update_title(Game *g, const GameInput *in)
{
	int hit = menu_pick(g, in, 3, rects_from_array, TITLE_BTNS);
	if (hit == 0) {
		g->scene = SCENE_PLAY;
		begin_run(g, g->rng * 2654435761u + 12345u);
	} else if (hit == 1) {
		go_to(g, SCENE_SHOP);
	} else if (hit == 2) {
		go_to(g, SCENE_CHEATS);
	}
}

static void update_shop(Game *g, const GameInput *in)
{
	int hit = menu_pick(g, in, SHOP_ITEMS + 1, rects_from_shop, NULL);
	if (hit >= 0 && hit < SHOP_ITEMS) shop_buy(g, hit);
	else if (hit == SHOP_ITEMS || in->back) go_to(g, SCENE_TITLE);
}

static void update_cheats(Game *g, const GameInput *in)
{
	int hit = menu_pick(g, in, 2, rects_from_array, CHEAT_BTNS);
	if (hit == 0) g->godmode = !g->godmode;
	else if (hit == 1 || in->back) go_to(g, SCENE_TITLE);
}

// The three buttons on the game over screen.
static void update_over_buttons(Game *g, const GameInput *in)
{
	if (g->over_timer > 0.0f) return;   // the wait means a late tap cannot hit one by accident
	int hit = menu_pick(g, in, 3, rects_from_array, OVER_BTNS);
	if (hit == 0) {
		begin_run(g, g->rng * 2654435761u + 12345u);
	} else if (hit == 1) {
		go_to(g, SCENE_SHOP);
	} else if (hit == 2) {
		go_to(g, SCENE_TITLE);
	}
}

// ---------- the main update ----------

void game_update(Game *g, const GameInput *in, float dt)
{
	if (g->scene == SCENE_TITLE) { update_title(g, in); return; }
	if (g->scene == SCENE_SHOP)  { update_shop(g, in); return; }
	if (g->scene == SCENE_CHEATS) { update_cheats(g, in); return; }

	g->just_launched = false;
	update_bits(g, dt);

	// After landing: wait a moment, then the buttons work.
	if (g->run == RUN_OVER) {
		g->over_timer -= dt;
		update_over_buttons(g, in);
		return;
	}

	// Moving
	if (g->godmode && g->run == RUN_FLYING) {
		// Cheat: no gravity. He climbs at a steady speed and steers like normal.
		g->vy = -GODMODE_CLIMB;
		g->vx = get_steer(in) * STEER_SPEED;
	} else if (!g->grounded) {
		float pull = g->vy < 0.0f ? GRAVITY : (g->hearts > 0 ? FALL_GRAVITY : PLUMMET_GRAVITY);
		float cap = g->hearts > 0 ? MAX_FALL_SPEED : PLUMMET_SPEED;
		g->vy = minf2(g->vy + pull * dt, cap);
		g->vx = get_steer(in) * STEER_SPEED;
	} else {
		g->vx = 0.0f;
		if (g->run == RUN_WAITING) {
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
		g->meter_t += dt / g->sweep_time;
		g->needle = pingpong1(g->meter_t);
	} else if (g->meter_done) {
		g->meter_result_timer -= dt;
	}

	if (g->run == RUN_FLYING) {
		g->max_rise = maxf2(g->max_rise, g->start_y - g->py);
		if (!g->left_ground) g->left_ground = !g->grounded;
		else if (g->grounded) end_run(g);   // touching the ground ends the run
		// With no hearts left he plummets, and after a moment of that the run is over.
		if (g->run == RUN_FLYING && g->hearts <= 0 && is_falling(g)) {
			g->disarmed_fall += dt;
			if (g->disarmed_fall >= DISARMED_END) end_run(g);
		}
		// Godmode never ends a run by itself: SELECT or the END button does.
		if (g->run == RUN_FLYING && g->godmode &&
		    (in->select || (in->touch_pressed && rect_has(END_BTN, in->touch_x, in->touch_y)))) end_run(g);
	}
	if (g->run == RUN_OVER) return;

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
			if (e->resolved) { update_resolved(g, e, dt); continue; }
			enemy_move(g, e, dt);
			// A disarmed him just plummets: nothing can touch him any more.
			if (e->active && g->hearts > 0) enemy_contact(g, e, falling);
		}
	}

	update_spawner(g);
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
		uint32_t col = is_fumble(pos) ? C_MAROON : meter_color(power_at(g, pos));
		r->rect(r->ud, mx + 1.0f + (mw - 2.0f) * i / steps, my + 1.0f, (mw - 2.0f) / steps + 0.5f, mh - 2.0f, col);
	}
	float nx = mx + 1.0f + (mw - 2.0f) * g->needle;
	r->rect(r->ud, nx - 2.0f, my - 3.0f, 4.0f, mh + 6.0f, C_BLACK);
	r->rect(r->ud, nx - 1.0f, my - 2.0f, 2.0f, mh + 4.0f, C_WHITE);
	if (g->meter_done) r->text(r->ud, SCREEN_W / 2.0f, my - 24.0f, 0.5f, C_WHITE, 1, g->meter_text);
}

// Which of his five frames he is showing.
static int pose_of(const Game *g)
{
	if (g->pstate == PS_PARRY) return POSE_PARRY;
	if (g->blink_timer > 0.0f) return POSE_HURT;   // the half second after a hit, while he blinks
	if (g->run == RUN_FLYING && !g->grounded) return g->vy < 0.0f ? POSE_UP : POSE_DOWN;
	return POSE_IDLE;
}

// Draws him standing at a screen spot: the smear (behind), then him, then his sword.
// tint_color and tint_amount are his state color (see below).
static void draw_swordsman(const Game *g, const Renderer *r, float cx, float cy, int pose,
                           uint32_t tint_color, float tint_amount)
{
	if (pose == POSE_PARRY) {
		r->sprite(r->ud, ART_SMEAR, 0, cx, cy + g->zone_center * VIEW_SCALE, VIEW_SCALE * ART, 0.0f, 0, C_WHITE, 0.0f);
	}
	r->sprite(r->ud, ART_SWORDSMAN, pose, cx, cy, VIEW_SCALE * ART, 0.0f, 0, tint_color, tint_amount);
	if (pose != POSE_PARRY) {
		// The sword's grip is at x 5, and y 2 from the top (or 18 when it is flipped upside down).
		bool flipped = SWORD_FLIP[pose];
		float gripx = 5.0f, gripy = flipped ? 18.0f : 2.0f;
		float topleft_x = SWORD_HAND_X[pose] - gripx, topleft_y = SWORD_HAND_Y[pose] - gripy;
		// from the top left of his square to the sword's middle, then to his middle
		float mx = topleft_x + 5.0f - 8.0f, my = topleft_y + 10.0f - 8.0f;   // in art pixels
		r->sprite(r->ud, ART_SWORD, 0, cx + mx * ART * VIEW_SCALE, cy + my * ART * VIEW_SCALE, VIEW_SCALE * ART, 0.0f,
		          flipped ? 2 : 0, tint_color, tint_amount);
	}
}

static void draw_enemy(const Game *g, const Renderer *r, const Enemy *e)
{
	float cx = to_x(e->x), cy = to_y(g, e->y);
	if (cy < -60.0f || cy > TALL_H + 60.0f) return;
	if (e->spot && needs_ledge(e->kind)) {
		float lx = to_x(e->x), ly = to_y(g, e->spot_y);
		orect(r, lx, ly + 3.0f * ART, LEDGE_W * VIEW_SCALE, 6.0f * ART, C_NAVY);
	}
	float tint = e->resolved ? 1.0f : e->tint;
	r->sprite(r->ud, KIND_ART[e->kind], e->frame, cx, cy + KIND_ART_DY[e->kind] * VIEW_SCALE,
	          VIEW_SCALE * ART * KIND_SCALE[e->kind], e->angle, e->flip ? 1 : 0, C_WHITE, tint);
}

static void draw_button(const Renderer *r, Rect b, const char *label, bool picked, bool grey)
{
	if (picked) r->rect(r->ud, b.x - 4.0f, b.y - 4.0f, b.w + 8.0f, b.h + 8.0f, C_WHITE);
	r->rect(r->ud, b.x - 2.0f, b.y - 2.0f, b.w + 4.0f, b.h + 4.0f, C_BLACK);
	r->rect(r->ud, b.x, b.y, b.w, b.h, grey ? C_DEEP : (picked ? C_PINK : C_ROSE));
	r->text(r->ud, b.x + b.w / 2.0f, b.y + (b.h - 20.0f) / 2.0f, 0.55f, C_WHITE, 1, label);
}

static void draw_backdrop(const Renderer *r, bool with_swordsman, const Game *g)
{
	r->rect(r->ud, -60.0f, 0.0f, SCREEN_W + 120.0f, (float)TALL_H, C_ICE);
	float ground = SCREEN_H - 24.0f;
	r->rect(r->ud, -60.0f, ground, SCREEN_W + 120.0f, 24.0f, C_DEEP);
	if (with_swordsman) draw_swordsman(g, r, SCREEN_W / 2.0f, ground - PLAYER_HALF * VIEW_SCALE, POSE_IDLE, C_WHITE, 0.0f);
	r->rect(r->ud, -60.0f, 0.0f, 60.0f, (float)TALL_H, C_BLACK);
	r->rect(r->ud, (float)SCREEN_W, 0.0f, 60.0f, (float)TALL_H, C_BLACK);
}

static void draw_title(const Game *g, const Renderer *r)
{
	char buf[64];
	draw_backdrop(r, true, g);
	r->text(r->ud, SCREEN_W / 2.0f, 24.0f, 0.9f, C_WHITE, 1, "PARRY");
	r->text(r->ud, SCREEN_W / 2.0f, 66.0f, 0.9f, C_WHITE, 1, "THE MOON");
	snprintf(buf, sizeof(buf), "Coins: %d", g->save.coins);
	r->text(r->ud, SCREEN_W / 2.0f, 124.0f, 0.5f, C_WHITE, 1, buf);
	snprintf(buf, sizeof(buf), "Best: %d m", g->save.best_height);
	r->text(r->ud, SCREEN_W / 2.0f, 148.0f, 0.5f, C_WHITE, 1, buf);
	draw_button(r, TITLE_BTNS[0], "PLAY", g->cursor == 0, false);
	draw_button(r, TITLE_BTNS[1], "SHOP", g->cursor == 1, false);
	draw_button(r, TITLE_BTNS[2], "CHEATS", g->cursor == 2, false);
}

static void draw_shop(const Game *g, const Renderer *r)
{
	char buf[64];
	draw_backdrop(r, false, g);
	r->text(r->ud, SCREEN_W / 2.0f, 24.0f, 0.8f, C_WHITE, 1, "SHOP");
	snprintf(buf, sizeof(buf), "Coins: %d", g->save.coins);
	r->text(r->ud, SCREEN_W / 2.0f, 70.0f, 0.55f, C_WHITE, 1, buf);
	r->text(r->ud, SCREEN_W / 2.0f, 110.0f, 0.38f, C_WHITE, 1, "D-pad to pick, A or touch to buy");
	if (g->cursor < SHOP_ITEMS) r->text(r->ud, SCREEN_W / 2.0f, 140.0f, 0.38f, C_WHITE, 1, SHOP[g->cursor].desc);
	for (int i = 0; i < SHOP_ITEMS; i++) {
		Rect b = shop_rect(i);
		bool picked = g->cursor == i;
		int cost = shop_cost(g, i);
		bool afford = cost >= 0 && g->save.coins >= cost;
		if (picked) r->rect(r->ud, b.x - 3.0f, b.y - 3.0f, b.w + 6.0f, b.h + 6.0f, C_WHITE);
		r->rect(r->ud, b.x - 2.0f, b.y - 2.0f, b.w + 4.0f, b.h + 4.0f, C_BLACK);
		r->rect(r->ud, b.x, b.y, b.w, b.h, afford ? (picked ? C_PINK : C_ROSE) : C_DEEP);
		snprintf(buf, sizeof(buf), "%s  %d/%d", SHOP[i].name, g->save.levels[i], SHOP[i].max);
		r->text(r->ud, b.x + 8.0f, b.y + 4.0f, 0.5f, C_WHITE, 0, buf);
		r->text(r->ud, b.x + 8.0f, b.y + 24.0f, 0.34f, C_WHITE, 0, SHOP[i].desc);
		if (cost < 0) snprintf(buf, sizeof(buf), "MAXED");
		else snprintf(buf, sizeof(buf), "%d", cost);
		r->text(r->ud, b.x + b.w - 8.0f, b.y + 4.0f, 0.5f, C_WHITE, 2, buf);
	}
	draw_button(r, shop_rect(SHOP_ITEMS), "BACK", g->cursor == SHOP_ITEMS, false);
}

static void draw_cheats(const Game *g, const Renderer *r)
{
	char buf[64];
	draw_backdrop(r, false, g);
	r->text(r->ud, SCREEN_W / 2.0f, 24.0f, 0.8f, C_WHITE, 1, "CHEATS");
	r->text(r->ud, SCREEN_W / 2.0f, 80.0f, 0.4f, C_WHITE, 1, "Runs with a cheat on never");
	r->text(r->ud, SCREEN_W / 2.0f, 100.0f, 0.4f, C_WHITE, 1, "save coins or height.");
	r->text(r->ud, SCREEN_W / 2.0f, 140.0f, 0.38f, C_WHITE, 1, "Godmode: enemies cannot hurt you and");
	r->text(r->ud, SCREEN_W / 2.0f, 158.0f, 0.38f, C_WHITE, 1, "you fly up with no gravity.");
	r->text(r->ud, SCREEN_W / 2.0f, 176.0f, 0.38f, C_WHITE, 1, "SELECT or END finishes a run.");
	snprintf(buf, sizeof(buf), "GODMODE: %s", g->godmode ? "ON" : "OFF");
	draw_button(r, CHEAT_BTNS[0], buf, g->cursor == 0, false);
	draw_button(r, CHEAT_BTNS[1], "BACK", g->cursor == 1, false);
}

static void draw_play(const Game *g, const Renderer *r)
{
	char buf[64];

	// sky, and the ground
	float alt = altitude_m(g, g->py);
	r->rect(r->ud, -60.0f, 0.0f, SCREEN_W + 120.0f, (float)TALL_H, sky_color(alt));
	float ground_top = to_y(g, g->ground_y + PLAYER_HALF);
	if (ground_top < TALL_H) r->rect(r->ud, -60.0f, ground_top, SCREEN_W + 120.0f, (float)TALL_H, C_DEEP);

	// enemies, with a navy ledge under the ones that stand
	for (int i = 0; i < MAX_ENEMIES; i++) {
		if (g->enemies[i].active) draw_enemy(g, r, &g->enemies[i]);
	}

	// bursts of bits
	for (int i = 0; i < MAX_BITS; i++) {
		const Bit *b = &g->bits[i];
		if (!b->on) continue;
		float s = (b->life > 0.35f * 0.4f ? 3.0f : 1.0f) * ART * VIEW_SCALE;
		r->rect(r->ud, to_x(b->x) - s / 2.0f, to_y(g, b->y) - s / 2.0f, s, s, b->color);
	}

	// the swordsman, who blinks after a hit. His art is his normal look; other states paint him one color.
	bool visible = g->blink_timer <= 0.0f || ((int)(g->blink_timer * 20.0f)) % 2 == 0;
	if (visible) {
		uint32_t color = g->hearts > 0 ? C_BLUSH : C_DEEP;
		float amount = g->hearts > 0 ? 0.0f : 0.65f;   // dark teal means disarmed
		if (g->pstate == PS_GUARD)    { color = C_AQUA; amount = 0.65f; }
		if (g->pstate == PS_COOLDOWN) { color = C_DEEP; amount = 0.65f; }
		if (g->pstate == PS_PARRY)    { amount = 0.0f; }
		if (g->flash_timer > 0.0f)    { color = C_WHITE; amount = 1.0f; }
		draw_swordsman(g, r, to_x(g->px), to_y(g, g->py), pose_of(g), color, amount);
	}

	// The sides of the top screen are wider than the play area, so cover them.
	r->rect(r->ud, -60.0f, 0.0f, 60.0f, (float)TALL_H, C_BLACK);
	r->rect(r->ud, (float)SCREEN_W, 0.0f, 60.0f, (float)TALL_H, C_BLACK);

	// HUD
	for (int i = 0; i < g->hearts; i++) orect(r, 11.0f + i * 14.0f, 11.0f, 10.0f, 10.0f, C_ROSE);
	if (g->run == RUN_FLYING) {
		float rise = maxf2(g->start_y - g->py, 0.0f);
		snprintf(buf, sizeof(buf), "%d m", (int)(rise / PIXELS_PER_METER));
		r->text(r->ud, SCREEN_W - 6.0f, 2.0f, 0.45f, C_WHITE, 2, buf);
		snprintf(buf, sizeof(buf), "+%d coins", game_run_coins(g));
		r->text(r->ud, 6.0f, 20.0f, 0.4f, C_WHITE, 0, buf);
	} else if (g->run == RUN_WAITING) {
		snprintf(buf, sizeof(buf), "Coins: %d", g->save.coins);
		r->text(r->ud, 6.0f, 20.0f, 0.4f, C_WHITE, 0, buf);
		snprintf(buf, sizeof(buf), "Best: %d m", g->save.best_height);
		r->text(r->ud, 6.0f, 36.0f, 0.4f, C_WHITE, 0, buf);
	}
	if (g->godmode && g->run != RUN_OVER) {
		r->text(r->ud, 6.0f, 54.0f, 0.4f, C_WHITE, 0, "CHEATS ON");
		if (g->run == RUN_FLYING) draw_button(r, END_BTN, "END", false, false);
	}

	if (g->run == RUN_WAITING) {
		r->text(r->ud, SCREEN_W / 2.0f, TALL_H - 100.0f, 0.4f, C_WHITE, 1, "Press A or touch to stop the needle");
		r->text(r->ud, SCREEN_W / 2.0f, TALL_H - 82.0f, 0.4f, C_WHITE, 1, "D-pad or circle pad to steer");
	}
	draw_meter(g, r);

	if (g->run == RUN_OVER) {
		r->rect(r->ud, 0.0f, 0.0f, (float)SCREEN_W, (float)TALL_H, 0x0000008Cu);   // darkens the play area behind the text
		r->text(r->ud, SCREEN_W / 2.0f, 24.0f, 0.65f, C_WHITE, 1, "Run over");
		snprintf(buf, sizeof(buf), "Height: %d m", game_height_m(g));
		r->text(r->ud, SCREEN_W / 2.0f, 70.0f, 0.5f, C_WHITE, 1, buf);
		if (g->godmode) {
			r->text(r->ud, SCREEN_W / 2.0f, 100.0f, 0.45f, C_WHITE, 1, "Cheats were on,");
			r->text(r->ud, SCREEN_W / 2.0f, 124.0f, 0.45f, C_WHITE, 1, "nothing saved");
		} else {
			snprintf(buf, sizeof(buf), "Best: %d m%s", g->save.best_height, g->new_best ? " (new!)" : "");
			r->text(r->ud, SCREEN_W / 2.0f, 100.0f, 0.45f, C_WHITE, 1, buf);
			snprintf(buf, sizeof(buf), "Coins: +%d", game_run_coins(g));
			r->text(r->ud, SCREEN_W / 2.0f, 124.0f, 0.45f, C_WHITE, 1, buf);
			snprintf(buf, sizeof(buf), "Total: %d", g->save.coins);
			r->text(r->ud, SCREEN_W / 2.0f, 148.0f, 0.45f, C_WHITE, 1, buf);
		}
		if (g->over_timer <= 0.0f) {
			draw_button(r, OVER_BTNS[0], "TRY AGAIN", g->cursor == 0, false);
			draw_button(r, OVER_BTNS[1], "SHOP", g->cursor == 1, false);
			draw_button(r, OVER_BTNS[2], "MAIN MENU", g->cursor == 2, false);
		}
	}
}

void game_draw(const Game *g, const Renderer *r)
{
	switch (g->scene) {
	case SCENE_TITLE:  draw_title(g, r); break;
	case SCENE_SHOP:   draw_shop(g, r); break;
	case SCENE_CHEATS: draw_cheats(g, r); break;
	case SCENE_PLAY:   draw_play(g, r); break;
	}
}
