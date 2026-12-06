// Parry the Moon, 3DS version.
// This file only talks to the 3DS: it reads the buttons, touchscreen and tilt, hands them to the
// game, and draws the rectangles and text the game asks for. The game itself is in game.c.

#include <3ds.h>
#include <citro2d.h>
#include <stdio.h>
#include <string.h>

#include "game.h"

// If leaning the 3DS to the right steers him left, change this to -1.0f.
#define TILT_SIGN (-1.0f)

static C2D_TextBuf text_buf;
static float off_x = 0.0f, off_y = 0.0f;   // moves the tall play area onto whichever screen is being drawn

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

int main(void)
{
	gfxInitDefault();
	C3D_Init(C3D_DEFAULT_CMDBUF_SIZE);
	C2D_Init(C2D_DEFAULT_MAX_OBJECTS);
	C2D_Prepare();

	C3D_RenderTarget *top = C2D_CreateScreenTarget(GFX_TOP, GFX_LEFT);
	C3D_RenderTarget *bottom = C2D_CreateScreenTarget(GFX_BOTTOM, GFX_LEFT);
	text_buf = C2D_TextBufNew(8192);

	HIDUSER_EnableAccelerometer();

	static Game game;
	game_init(&game, (uint32_t)osGetTime());

	Renderer renderer = { plat_rect, plat_text, NULL };
	const u32 tap_keys = KEY_A | KEY_B | KEY_X | KEY_Y | KEY_L | KEY_R | KEY_TOUCH;
	u32 black = C2D_Color32(0, 0, 0, 255);

	while (aptMainLoop())
	{
		hidScanInput();
		u32 down = hidKeysDown();
		u32 held = hidKeysHeld();
		if (down & KEY_START)
			break;

		accelVector accel;
		hidAccelRead(&accel);
		circlePosition pad;
		hidCircleRead(&pad);

		GameInput in;
		memset(&in, 0, sizeof(in));
		in.has_tilt = true;
		in.tilt_x = (float)accel.x * TILT_SIGN;
		if (held & KEY_DLEFT) in.keys_x -= 1.0f;
		if (held & KEY_DRIGHT) in.keys_x += 1.0f;
		if (in.keys_x == 0.0f && (pad.dx > 25 || pad.dx < -25)) in.keys_x = (float)pad.dx / 150.0f;
		in.tap_pressed = (down & tap_keys) != 0;
		in.tap_held = (held & tap_keys) != 0;

		game_update(&game, &in, 1.0f / 60.0f);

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

	HIDUSER_DisableAccelerometer();
	C2D_TextBufDelete(text_buf);
	C2D_Fini();
	C3D_Fini();
	gfxExit();
	return 0;
}
