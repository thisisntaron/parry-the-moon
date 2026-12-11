# Parry the Moon: project notes

Read this first in any new chat. It holds what the code can't say: direction, decisions, and how we work.
Keep it short and update it when something important changes. Do NOT update the slide deck or the design doc.

## What this is
A Flash-style pixel game in Godot 4.7.2 (GDScript, Compatibility renderer). The hero is a swordsman who
parries everything. Aaron draws all the art himself on an iPad (12 color palette, below).

## Direction (changed Dec 2026)
- Old plan: endless high score climb. New plan: separate levels you climb, each ending in a boss.
- Level 1 is climbing a mountain. Lots of new systems will be needed.
- Combat rules (changed again Dec 11 2026, replaces "can only jump by parrying" and the pogo style parry):
  - The hero has a normal jump.
  - Parrying is the ONLY way to defeat an enemy. No normal attack.
  - Enemies telegraph: each has a wind up, then an attack. Only the attack frame or its projectile can be parried.
    Parrying the enemy body at any other time does nothing (it was a pogo attack, not a parry).
  - Everything parryable uses one dedicated color so it reads at a glance. Leaning pink (ROSE or PINK), not final.
    Keep it in mind while remaking the enemies; that color should then be avoided everywhere else.
  - A parry launches him upward only if he is already airborne. Ground parry still defeats/deflects, no launch.
  - A whiffed parry (hit nothing) has a recovery window where he is vulnerable.
- The sprite checker code still uses the OLD rules (parry to jump, parry anything in the box). Needs a rework.
- Current hero art (art/hero.png, the one live on GitHub) is fine as a starter character for practice.
- The old endless mode (main.tscn, enemies, zones, upgrades, shop, cheats) still exists and works.
  It has not been ported to the new hero or the new rules.

## Target hardware (changed Dec 2026)
- Main target: Retroid Pocket Duo Lite Plus (Android dual screen clamshell). Aaron has ordered it, not yet arrived.
- Plan: game on the top screen, extras (HUD, map, tuners) on the bottom screen.
- Screen sizes are NOT confirmed for the Lite Plus. Sources suggest top 5.5in 1080p 16:9, bottom ~4.2in 4:3
  (1280x960). Both divide by 4, so a 480x270 top view and 320x240 bottom view could scale at exact 4x.
  Ask Aaron for the real numbers (About Device) when it arrives. Then: controls, layout, bottom screen.
- Open: whether Godot can drive the second display on Android. Keep the game fully playable on the top screen alone.
- Also still supported for testing: web (GitHub Pages) on Aaron's iPhone (Chrome) and his MacBook.
- 3DS port (3ds/parry, C and citro2d) is FROZEN. Its workflow only runs by hand. Do not maintain it.

## How we work
- Claude edits the repo directly (attach with add_repo push access, then clone), tests headless, exports, pushes to main.
- Aaron tests and tunes by feel. Explain each change: what code, what it does, why.
- Aaron's preferences: ask clarifying questions before detailed answers, offer several choices, challenge him if he is wrong,
  no em or en dashes, emoticons are fine outside school and work.

## Deploying
- Web: GitHub Pages, https://thisisntaron.github.io/parry-the-moon/ . Cache bust with ?v=N (last told: ?v=55).
  The Godot project and the web export both live at the repo root. Export web to a temp dir, then copy ONLY index.pck into
  the repo (Aaron's custom index.html, index.js, index.wasm with the tilt shell stay as they are). Commit source plus pck, push.
- Android: .github/workflows/build-android.yml builds a debug signed APK on every push that changes game files and
  uploads it to a rolling release: https://github.com/thisisntaron/parry-the-moon/releases/download/android-latest/parry.apk
  First APK is only a delivery test (portrait game centered, bars on the sides). Untested on a device.
- Commits end with the attribution lines the session gives. Aaron sometimes commits too (import files); always `git pull --rebase` first.

## Numbers that matter
- Viewport 320x568 (stretch mode viewport), window override 360x640. Android uses aspect "keep" and landscape orientation.
- metrics.gd: `K = 320/225` scales speeds, gravity, distances. `ART = 2.0` scales old 16x16 art up 2x.
  New art is 32x32 (hero cells are 53x44 with the sword smear). When a piece is redrawn at 32, set its art scale to 1
  and adjust its hitbox and offsets.
- Palette (12): MAROON 710042, CRIMSON ae2850, ROSE e5587b, PINK ec8da1, BLUSH fbccdc, WHITE ffffff, ICE 95eef4,
  AQUA 78d3d8, TEAL 00b5ae, DEEP 017c83, NAVY 005465, BLACK 000000.
- Pixel art rules: no small angle rotation (jaggies); 90 degree turns and flips are clean; hitboxes a bit smaller than art.
- Hero sheet art/hero.png: 6 frames of 53x44 in a row: idle, parry (with smear), 4 run frames. Feet on row 32.

## Where things are
- Home screen: menu.gd (title, shop, cheats, TESTS pages built in code). TESTS is a list of name and scene pairs, one line per test.
- Sprite checker: sprite_checker.gd and .tscn. Hero run and parry-jump test room with critters, birds and a balloon ladder.
  Live tuners: run speed, frame time, parry window, jump height, air control. BOXES button shows hitboxes.
  Aaron's chosen values so far: run speed 150, frame time 0.15 (set as defaults).
- Real game: main.tscn, player.gd, enemy.gd (10 kinds), spawner.gd, zones.gd, upgrades.gd, cheats.gd (godmode and END button).
- Tests: no formal suite for Godot. Headless scripts under /tmp (may be gone), run with `--headless -s script.gd`.
  3DS host tests live in 3ds/parry/test (frozen).

## To do: hero frames (Aaron is drawing these)
- [ ] Idle
- [ ] Walk cycle
- [ ] Jump
- [ ] Fall
- [ ] Airborne parry
- [ ] Ground parry
- [ ] Hurt
- [ ] Death
- [ ] Whiff recovery (missed parry)

## Open questions and ideas
- What is the ground parry for, beyond defeating enemies? (No launch on the ground.) Brainstorm later.
- Exact parry color, and its numbers: wind up length per enemy, parry window, whiff recovery time.
- Enemies all need remaking with wind up and attack frames in the parry color.
- Pick final jump height and air control numbers once Aaron finishes tuning (he should send the values).
- Controls for the Retroid: D-pad, hall sticks, face buttons, shoulders. Not yet mapped.
- Real layout for a vertical climb on a landscape screen (camera design).
- Redraw all old art at 32x32, piece by piece (swordsman first). Disarmed frame, jet firing frame, logo still to do.
- A mystery white strip Aaron saw popping up while running right in the first sprite checker. Could not reproduce.
  Possibly an iPhone long-press popup on the old button pad. Ask if it still happens.

## Android signing
- All Android builds are signed with the committed debug key tools/debug.keystore (password android, alias androiddebugkey).
  It is not a secret. Keeping it the same means new APKs install over old ones and keep save data.
  Do not regenerate it. (Before this fix, every build had a new key and updating would have needed an uninstall.)
