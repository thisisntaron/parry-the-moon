// Parry the Moon, 3DS tilt test.
// Shows the 3DS accelerometer and gyroscope on the top screen so we can see
// how tilt steering will behave. Press START to quit.

#include <3ds.h>
#include <stdio.h>

// Turns a raw reading into a little text bar from -1 (left) to +1 (right).
static void draw_bar(int value, int full_scale)
{
	const int width = 21;           // characters in the bar, odd so there is a center
	int mid = width / 2;
	int pos = mid + (value * mid) / full_scale;
	if (pos < 0) pos = 0;
	if (pos > width - 1) pos = width - 1;
	printf("[");
	for (int i = 0; i < width; i++)
		putchar(i == pos ? '#' : (i == mid ? '|' : '-'));
	printf("]");
}

int main(void)
{
	gfxInitDefault();
	consoleInit(GFX_TOP, NULL);

	// The motion sensors are off until we ask for them.
	HIDUSER_EnableAccelerometer();
	HIDUSER_EnableGyroscope();

	while (aptMainLoop())
	{
		hidScanInput();
		if (hidKeysDown() & KEY_START)
			break;

		accelVector accel;
		angularRate gyro;
		hidAccelRead(&accel);
		hidGyroRead(&gyro);

		// Move the cursor home and redraw, so the numbers update in place.
		printf("\x1b[1;1H");
		printf("PARRY THE MOON  tilt test\n");
		printf("Tilt the 3DS left and right.\n\n");
		printf("Accelerometer (raw)\n");
		printf("  x: %6d   y: %6d   z: %6d\n\n", accel.x, accel.y, accel.z);
		printf("Left/right lean (x)\n  ");
		draw_bar(accel.x, 512);
		printf("\n\nGyroscope (raw)\n");
		printf("  x: %6d   y: %6d   z: %6d\n\n", gyro.x, gyro.y, gyro.z);
		printf("START to quit\n");

		gfxFlushBuffers();
		gfxSwapBuffers();
		gspWaitForVBlank();
	}

	HIDUSER_DisableGyroscope();
	HIDUSER_DisableAccelerometer();
	gfxExit();
	return 0;
}
