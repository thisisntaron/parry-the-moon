// Parry the Moon, the game itself.
//
// This file and game.c know nothing about the 3DS. They only know about the game: where the
// swordsman is, where the enemies are, what happens when you press a button. The 3DS side (main.c)
// feeds in the buttons and touches, draws the rectangles and sprites the game asks for, and reads
// and writes the save file. That split means we can test the game on a normal computer with a bot
// before it ever reaches your console.

#ifndef GAME_H
#define GAME_H

#include <stdbool.h>
#include <stdint.h>

// The world is measured in the same units as the Godot game (320 wide), so every number carries over.
#define WORLD_W 320.0f

// The two 3DS screens act as one tall play area, 320 pixels wide.
#define VIEW_SCALE   1.0f                // one world unit is one screen pixel, so the art is perfectly even
#define SCREEN_W     320
#define SCREEN_H     240
#define SCREEN_GAP   40                  // pixels skipped between the screens, about the width of the hinge
#define TALL_H       (SCREEN_H * 2 + SCREEN_GAP)
#define BOTTOM_Y     (SCREEN_H + SCREEN_GAP)   // where the touchscreen starts in the tall area

#define MAX_ENEMIES  128
#define MAX_BITS     96
#define SHOP_ITEMS   4

typedef enum {
	KIND_CRITTER, KIND_FROG, KIND_IMP, KIND_ROCK, KIND_BIRD,
	KIND_JET, KIND_ROCKET, KIND_ALIEN, KIND_SHIP, KIND_BALLOON, KIND_COUNT
} Kind;

typedef enum { SCENE_TITLE, SCENE_SHOP, SCENE_CHEATS, SCENE_PLAY } Scene;
typedef enum { RUN_WAITING, RUN_FLYING, RUN_OVER } RunState;
typedef enum { PS_READY, PS_PARRY, PS_GUARD, PS_COOLDOWN } ParryState;
typedef enum { PHASE_SLEEP, PHASE_WINDUP, PHASE_LEAP } FrogPhase;

// The art files, in the same order as 3ds/parry/gfx/sprites.t3s.
typedef enum {
	ART_SWORDSMAN, ART_SWORD, ART_SMEAR, ART_FROG, ART_CRITTER, ART_BIRD, ART_IMP,
	ART_BALLOON, ART_JET, ART_ALIEN, ART_SHIP, ART_ROCK, ART_ROCKET, ART_COUNT
} Art;

// What the player is doing this frame.
typedef struct {
	float keys_x;        // -1 to 1 from the d-pad or circle pad
	bool  tap_pressed;   // any parry button (A, B, X, Y, L, R) or the touchscreen went down this frame
	bool  tap_held;      // a parry button or the touchscreen is down right now
	// for the menus:
	bool  nav_up, nav_down;   // d-pad up or down went down this frame
	bool  confirm;            // A went down this frame
	bool  back;               // B went down this frame
	bool  select;             // SELECT went down this frame (ends a godmode run)
	bool  touch_pressed;      // the touchscreen was touched this frame
	float touch_x, touch_y;   // where, in the tall play area
} GameInput;

// How the game draws. Positions are in the tall 320-pixel-wide play area.
typedef struct {
	void (*rect)(void *ud, float x, float y, float w, float h, uint32_t rgba);
	// align: 0 = x is the left edge, 1 = x is the center, 2 = x is the right edge
	void (*text)(void *ud, float x, float y, float scale, uint32_t rgba, int align, const char *s);
	// One frame of an art sheet, centered at (cx, cy). scale is screen pixels per art pixel.
	// angle is in radians. flip: 1 mirrors left-right, 2 mirrors up-down.
	// tint_amount 0 shows the art as drawn, 1 paints every pixel tint_rgba.
	void (*sprite)(void *ud, int art, int frame, float cx, float cy, float scale, float angle,
	               int flip, uint32_t tint_rgba, float tint_amount);
	void *ud;
} Renderer;

typedef struct {
	bool  active;
	bool  spot;          // made by the spawner (shots from imps and jets are not)
	bool  awake;
	bool  resolved;      // parried, guarded or hit: flashing white, about to burst
	float resolve_t;
	uint32_t resolve_color;   // the burst's main color, which says how it ended
	bool  resolve_perfect;    // a perfect parry gets a bigger burst
	int   kind;
	int   phase;         // frog
	float x, y;          // center, in world units
	float spot_y;        // where it was made (the ledge a critter stands on)
	float home_y;        // balloon: the middle of its bobbing
	float home_x;        // alien: the middle of its swing
	float dir;           // bird, jet, ship, balloon: 1 goes right, -1 goes left
	float weave_t;
	float timer;
	float throw_left;    // imp: how long the throw pose still shows
	float vx, vy;        // frog while leaping, shots
	int   frame;
	bool  flip;
	float angle;         // ship and rocket: how the art is turned
	float tint;          // jet: brightness flicker before it fires
} Enemy;

typedef struct { bool on; float x, y, vx, vy, life; uint32_t color; } Bit;

typedef struct {
	int coins, best_height, runs;
	int levels[SHOP_ITEMS];
} SaveData;

typedef struct {
	uint32_t rng;

	// everything below this line is kept between runs
	Scene    scene;
	int      cursor;          // which menu button is picked
	SaveData save;
	bool     save_dirty;      // main.c writes the save file when this is set, then clears it
	bool     godmode;         // cheat: no damage, no gravity

	// the player
	RunState run;
	ParryState pstate;
	float px, py, vx, vy;
	float ptimer;
	int   hearts, max_hearts;
	bool  grounded, left_ground, just_launched;
	float start_y, max_rise;
	float blink_timer, flash_timer, over_timer, disarmed_fall;
	float parry_coins;
	float launch_power;
	float launch_speed, parry_window;
	float zone_w, zone_h, zone_center;
	bool  new_best, cheated;

	// the launch meter
	bool  meter_running, meter_done;
	float meter_t, needle, meter_age, meter_result_timer;
	float green_half, sweep_time;
	char  meter_text[24];

	// the world
	float ground_y, floor_y, next_y;
	float cam_off, cam_y;
	Enemy enemies[MAX_ENEMIES];
	Bit   bits[MAX_BITS];

	// numbers the tests look at
	int   stat_parries, stat_perfects, stat_hits;
} Game;

void game_init(Game *g, uint32_t seed);
void game_update(Game *g, const GameInput *in, float dt);
void game_draw(const Game *g, const Renderer *r);

int  game_height_m(const Game *g);   // how high he got, in meters
int  game_run_coins(const Game *g);  // coins earned so far this run

// The save file is a short line of text. main.c reads and writes it; the game makes and reads the text.
void game_load_save(Game *g, const char *text);
int  game_save_text(const Game *g, char *out, int size);
#endif
