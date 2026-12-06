// Parry the Moon, the game itself.
//
// This file and game.c know nothing about the 3DS. They only know about the game: where the
// swordsman is, where the enemies are, what happens when you tap. The 3DS side (main.c) feeds in
// the buttons and tilt, and draws the rectangles this code asks for. That split means we can
// test the game on a normal computer with a bot before it ever reaches your console.

#ifndef GAME_H
#define GAME_H

#include <stdbool.h>
#include <stdint.h>

// The world is measured in the same units as the Godot game (225 wide), so every number carries over.
#define WORLD_W 225.0f

// The two 3DS screens act as one tall play area, 320 pixels wide.
#define VIEW_SCALE   (320.0f / 225.0f)   // one world unit is this many screen pixels
#define SCREEN_W     320
#define SCREEN_H     240
#define SCREEN_GAP   40                  // pixels skipped between the screens, about the width of the hinge
#define TALL_H       (SCREEN_H * 2 + SCREEN_GAP)

#define MAX_ENEMIES  96
#define MAX_POPUPS   8

typedef enum { KIND_CRITTER, KIND_BIRD, KIND_BALLOON, KIND_COUNT } Kind;
typedef enum { RUN_WAITING, RUN_FLYING, RUN_OVER } RunState;
typedef enum { PS_READY, PS_PARRY, PS_GUARD, PS_COOLDOWN } ParryState;

// What the player is doing this frame.
typedef struct {
	bool  has_tilt;      // the 3DS always has tilt sensors
	float tilt_x;        // raw accelerometer left/right reading, about 200 for a comfortable full lean
	float keys_x;        // -1 to 1 from the d-pad or circle pad (wins over tilt when not zero)
	bool  tap_pressed;   // a button or the touchscreen went down this frame
	bool  tap_held;      // a button or the touchscreen is down right now
} GameInput;

// How the game draws. Positions are in the tall 320-pixel-wide play area.
typedef struct {
	void (*rect)(void *ud, float x, float y, float w, float h, uint32_t rgba);
	// align: 0 = x is the left edge, 1 = x is the center, 2 = x is the right edge
	void (*text)(void *ud, float x, float y, float scale, uint32_t rgba, int align, const char *s);
	void *ud;
} Renderer;

typedef struct {
	bool  active;
	bool  awake;
	int   kind;
	float x, y;          // center, in world units
	float spot_y;        // where it was made (the ledge a critter stands on)
	float home_y;        // balloon: the middle of its bobbing
	float dir;           // bird and balloon: 1 goes right, -1 goes left
	float weave_t;
} Enemy;

typedef struct {
	bool     on;
	float    x, y, t;
	char     text[24];
	uint32_t color;
} Popup;

typedef struct {
	uint32_t rng;

	// the player
	RunState run;
	ParryState pstate;
	float px, py, vx, vy;
	float ptimer;
	int   hearts;
	bool  grounded, left_ground, just_launched;
	float start_y, max_rise;
	float blink_timer, flash_timer, over_timer;
	float tilt_zero;
	bool  tilt_zeroed;
	float parry_coins;
	float launch_power;

	// the launch meter
	bool  meter_running, meter_done;
	float meter_t, needle, meter_age, meter_result_timer;
	char  meter_text[24];

	// the world
	float ground_y, floor_y, next_y;
	float cam_off, cam_y;
	Enemy enemies[MAX_ENEMIES];
	Popup popups[MAX_POPUPS];

	// numbers the tests look at
	int   stat_parries, stat_perfects, stat_hits;
} Game;

void game_init(Game *g, uint32_t seed);
void game_update(Game *g, const GameInput *in, float dt);
void game_draw(const Game *g, const Renderer *r);

int  game_height_m(const Game *g);   // how high he got, in meters
int  game_run_coins(const Game *g);  // coins earned so far this run
#endif
