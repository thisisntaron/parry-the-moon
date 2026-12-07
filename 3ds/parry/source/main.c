// Parry the Moon, 3DS version.
// This file only talks to the 3DS: it reads the buttons and touchscreen, hands them to the game,
// draws the rectangles, art and text the game asks for, and reads and writes the save file.
// The game itself is in game.c.

#include <3ds.h>
#include <citro2d.h>
#include <stdio.h>
#include <string.h>

#include "game.h"

#define SAVE_PATH "sdmc:/3ds/parry_save.txt"

static C2D_TextBuf text_buf;
static C2D_SpriteSheet sheets[ART_COUNT];   // one file per art sheet; NULL if it did not load
static bool art_ok = false;
static const char *ART_FILES[ART_COUNT] = {"swordsman", "sword_basic", "smear_basic", "frog", "critter", "bird", "imp",
                                            "balloon", "jet", "alien", "ship", "rock", "rocket"};
static float off_x = 0.0f, off_y = 0.0f;   // moves the tall play area onto whichever screen is being drawn

// How many frames each art sheet holds across and down. Same order as the Art list in game.h.
static const int ART_COLS[ART_COUNT] = {5, 1, 1, 3, 3, 2, 2, 2, 1, 1, 2, 1, 1};
static const int ART_ROWS[ART_COUNT] = {1, 1, 1, 1, 1, 1, 2, 2, 1, 1, 1, 1, 1};

static u32 to_color(uint32_t rgba)
{
	return C2D_Color32((rgba >> 24) & 255, (rgba >> 16) & 255, (rgba >> 8) & 255, rgba & 255);
}

static void plat_rect(void *ud, float x, float y, float w, float h, uint32_t rgba)
{
	(void)ud;
	C2D_DrawRectSolid(x + off_x, y + off_y, 0.0f, w, h, to_color(rgba));
}

static void plat_text(void *ud, float x, float y, float scale, uint32_t rgba, int align, const char *s)
{
	(void)ud;
	C2D_Text t;
	C2D_TextParse(&t, text_buf, s);
	C2D_TextOptimize(&t);
	float tw, th;
	C2D_TextGetDimensions(&t, scale, scale, &tw, &th);
	float x0 = x;
	if (align == 1) x0 = x - tw / 2.0f;
	else if (align == 2) x0 = x - tw;
	u32 black = C2D_Color32(0, 0, 0, 255);
	// a black outline first, so the words can be read on any sky
	for (int dx = -1; dx <= 1; dx += 2) {
		for (int dy = -1; dy <= 1; dy += 2) {
			C2D_DrawText(&t, C2D_WithColor, x0 + off_x + dx, y + off_y + dy, 0.5f, scale, scale, black);
		}
	}
	C2D_DrawText(&t, C2D_WithColor, x0 + off_x, y + off_y, 0.5f, scale, scale, to_color(rgba));
}

// Draws one frame of an art sheet. Flipping is done by swapping the picture's edges, and the
// frame is cut out of the sheet by working out its share of the whole picture.
static void plat_sprite(void *ud, int art, int frame, float cx, float cy, float scale, float angle,
                        int flip, uint32_t tint_rgba, float tint_amount)
{
	(void)ud;
	int cols = ART_COLS[art], rows = ART_ROWS[art];
	if (!art_ok) {
		// no art loaded: a pink square stands in, so the game is still playable
		float s = 16.0f * scale;
		C2D_DrawRectSolid(cx - s / 2.0f + off_x, cy - s / 2.0f + off_y, 0.0f, s, s, C2D_Color32(229, 88, 123, 255));
		return;
	}
	C2D_Image img = C2D_SpriteSheetGetImage(sheets[art], 0);
	const Tex3DS_SubTexture *whole = img.subtex;
	int col = frame % cols, row = frame / cols;
	float u0 = whole->left + (whole->right - whole->left) * (float)col / (float)cols;
	float u1 = whole->left + (whole->right - whole->left) * (float)(col + 1) / (float)cols;
	float v0 = whole->top + (whole->bottom - whole->top) * (float)row / (float)rows;
	float v1 = whole->top + (whole->bottom - whole->top) * (float)(row + 1) / (float)rows;
	if (flip & 1) { float t = u0; u0 = u1; u1 = t; }
	if (flip & 2) { float t = v0; v0 = v1; v1 = t; }
	float fw = (float)whole->width / (float)cols, fh = (float)whole->height / (float)rows;

	Tex3DS_SubTexture sub;
	sub.width = (u16)fw;
	sub.height = (u16)fh;
	sub.left = u0;
	sub.right = u1;
	sub.top = v0;
	sub.bottom = v1;
	C2D_Image frame_img = { img.tex, &sub };

	float w = fw * scale, h = fh * scale;
	C2D_DrawParams params = { { cx - w / 2.0f + off_x, cy - h / 2.0f + off_y, w, h }, { w / 2.0f, h / 2.0f }, 0.0f, angle };
	if (tint_amount > 0.001f) {
		C2D_ImageTint tint;
		C2D_PlainImageTint(&tint, to_color(tint_rgba), tint_amount);
		C2D_DrawImage(frame_img, &params, &tint);
	} else {
		C2D_DrawImage(frame_img, &params, NULL);
	}
}

static void load_save(Game *g)
{
	FILE *f = fopen(SAVE_PATH, "r");
	if (f == NULL) return;
	char line[128] = {0};
	if (fgets(line, sizeof(line), f) != NULL) game_load_save(g, line);
	fclose(f);
}

static void write_save(const Game *g)
{
	char text[128];
	game_save_text(g, text, sizeof(text));
	FILE *f = fopen(SAVE_PATH, "w");
	if (f == NULL) return;
	fputs(text, f);
	fclose(f);
}

int main(void)
{
	gfxInitDefault();
	C3D_Init(C3D_DEFAULT_CMDBUF_SIZE);
	C2D_Init(C2D_DEFAULT_MAX_OBJECTS);
	C2D_Prepare();
	romfsInit();

	C3D_RenderTarget *top = C2D_CreateScreenTarget(GFX_TOP, GFX_LEFT);
	C3D_RenderTarget *bottom = C2D_CreateScreenTarget(GFX_BOTTOM, GFX_LEFT);
	text_buf = C2D_TextBufNew(8192);

	// The art, made by tex3ds from the png files in the art folder.
	art_ok = true;
	for (int i = 0; i < ART_COUNT; i++) {
		char path[64];
		snprintf(path, sizeof(path), "romfs:/gfx/%s.t3x", ART_FILES[i]);
		sheets[i] = C2D_SpriteSheetLoad(path);
		if (sheets[i] == NULL || C2D_SpriteSheetCount(sheets[i]) < 1) {
			art_ok = false;
			continue;
		}
		// pixel art wants hard edges, not smoothing
		C3D_TexSetFilter(C2D_SpriteSheetGetImage(sheets[i], 0).tex, GPU_NEAREST, GPU_NEAREST);
	}

	static Game game;
	game_init(&game, (uint32_t)osGetTime());
	load_save(&game);

	Renderer renderer = { plat_rect, plat_text, plat_sprite, NULL };
	const u32 tap_keys = KEY_A | KEY_B | KEY_X | KEY_Y | KEY_L | KEY_R | KEY_TOUCH;
	u32 black = C2D_Color32(0, 0, 0, 255);

	while (aptMainLoop())
	{
		hidScanInput();
		u32 down = hidKeysDown();
		u32 held = hidKeysHeld();
		if (down & KEY_START)
			break;

		circlePosition pad;
		hidCircleRead(&pad);
		touchPosition touch;
		hidTouchRead(&touch);

		GameInput in;
		memset(&in, 0, sizeof(in));
		if (held & KEY_DLEFT) in.keys_x -= 1.0f;
		if (held & KEY_DRIGHT) in.keys_x += 1.0f;
		if (in.keys_x == 0.0f && (pad.dx > 25 || pad.dx < -25)) in.keys_x = (float)pad.dx / 150.0f;
		in.tap_pressed = (down & tap_keys) != 0;
		in.tap_held = (held & tap_keys) != 0;
		in.nav_up = (down & KEY_DUP) != 0;
		in.nav_down = (down & KEY_DDOWN) != 0;
		in.confirm = (down & KEY_A) != 0;
		in.back = (down & KEY_B) != 0;
		in.select = (down & KEY_SELECT) != 0;
		in.touch_pressed = (down & KEY_TOUCH) != 0;
		in.touch_x = (float)touch.px;
		in.touch_y = (float)touch.py + (float)BOTTOM_Y;   // the touchscreen is the bottom of the tall play area

		game_update(&game, &in, 1.0f / 60.0f);
		if (game.save_dirty) {
			write_save(&game);
			game.save_dirty = false;
		}

		C3D_FrameBegin(C3D_FRAME_SYNCDRAW);
		C2D_TextBufClear(text_buf);

		// The top screen shows the upper part of the tall play area, centered (it is 40 pixels wider).
		C2D_TargetClear(top, black);
		C2D_SceneBegin(top);
		off_x = 40.0f;
		off_y = 0.0f;
		game_draw(&game, &renderer);

		// The bottom screen shows the lower part, below the gap.
		C2D_TargetClear(bottom, black);
		C2D_SceneBegin(bottom);
		off_x = 0.0f;
		off_y = -(float)(SCREEN_H + SCREEN_GAP);
		game_draw(&game, &renderer);

		C3D_FrameEnd(0);
	}

	for (int i = 0; i < ART_COUNT; i++) {
		if (sheets[i] != NULL) C2D_SpriteSheetFree(sheets[i]);
	}
	C2D_TextBufDelete(text_buf);
	romfsExit();
	C2D_Fini();
	C3D_Fini();
	gfxExit();
	return 0;
}
