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
  - Parry color DECIDED: PINK (ec8da1) is reserved for parryable attacks and projectiles only.
    Everything else (enemies, world, UI) stays in the blues (ICE, AQUA, TEAL, DEEP, NAVY). Keep this in mind while remaking enemies.
    Exception (Aaron, Dec 12 2026): a projectile being charged may show PINK as a tell (the plant's charge frame 1).
    Small non-blue accents like the plant's crimson pot are fine if they cannot be confused with PINK.
  - A parry launches him upward only if he is already airborne. Ground parry still defeats/deflects, no launch.
  - Every air parry launches to the SAME height (Dec 12 2026): a perfect parry gives no extra height for now,
    because predictable platforming needs a consistent height. Perfect still counts and bursts bigger. May rework later.
  - Falling is heavier than rising for everything (fall_weight), so jumps feel less floaty.
  - A whiffed parry (hit nothing) has a recovery window where he is vulnerable.
- Sprite checker (Dec 12 2026): has a real JUMP button now. Pressing jump on the ground shows the pre jump frame
  as a quick crouch, then he takes off; letting go early gives a short hop. Landing reuses the pre jump frame as a squash.
  Only an AIR parry launches him; a ground parry defeats without launching. The parry hit test is still the old one
  (parry anything in the box, in the air only things below his feet) until enemies get wind ups.
  Every hero frame except dead is wired (no death yet, on purpose while testing).
- Sprite checker PICKER (Dec 12 2026, Aaron's ask, to cut clutter): tabs HERO, BALLOON, CRITTER, BIRD, PLANT along the top.
  An enemy tab clears the room, spawns only that kind, and shows only its tuners. HERO shows the hero tuners and keeps
  whatever enemy is in the room. Starts on HERO with the balloon ladder. New tuners: balloon gap, critter speed, bird speed.
- First new-rules enemy (Dec 12 2026): the PLANT SHOOTER, in the sprite checker only (PLANT tab; two plants on the ground at x 460 and 900).
  Art: art/plant.png (Aaron's, 5 frames 32x32, faces left: idle, charge 1, charge 2, release, hurt) and
  art/plant_shot.png (4 frame 16x16 PINK ball). Cycle: rest 1.6 s, wind up 0.7 s (half on each charge frame),
  release 0.25 s with the ball fired at its start, straight along the ground at 120 px/s. Only shoots when he is
  within 260 px sideways. It turns to face him only while resting. The plant body is never parryable and walking into
  it hurts (it survives). Parry the ball (ground or air, any height, no "below feet" rule) and it flies back at that
  plant 1.6x faster; that beats it (hurt frame 0.5 s, then pops, grows back after 3 s). Air parry of a ball launches
  like any air parry. An unparried ball hurts him. Tuners: plant shot speed, plant rest, plant wind up.
  Aaron: the flat ground shot is fine for a starter enemy (no aiming).
- Hero art (Dec 12 2026): new 32x32 body sheet with the sword as its own layer (see Numbers). Pink skin is fine (Aaron decided).
- ARCADE MODE (decided Dec 12 2026): the original endless mode (main.tscn, enemies, zones, upgrades, shop, cheats)
  stays as a just-for-fun arcade mode with the OLD rules (jump only by parrying, perfect parry boost, old gravity).
  The home screen button is now ARCADE. New rules and tuning do not apply to it.
  Arcade hero uses the NEW hero art (Dec 12 2026): crouch (pre jump) while the launch meter runs, jump rising, fall,
  air parry with the new smear, hurt, dead on the ground after a run. He faces his steering direction.
  His parry zone is still the old one (sized from smear_basic, reaches further below him than the new smear shows).
  All other arcade art (enemies, platforms, smear_basic as zone size, shop sword stats) is old and gets redone later.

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
- Web: GitHub Pages, https://thisisntaron.github.io/parry-the-moon/ . Cache bust with ?v=N (last told: ?v=61).
  The Godot project and the web export both live at the repo root. Export web to a temp dir, then copy ONLY index.pck into
  the repo (Aaron's custom index.html, index.js, index.wasm with the tilt shell stay as they are). Commit source plus pck, push.
- Android: .github/workflows/build-android.yml builds a debug signed APK on every push that changes game files and
  uploads it to a rolling release: https://github.com/thisisntaron/parry-the-moon/releases/download/android-latest/parry.apk
  First APK is only a delivery test (portrait game centered, bars on the sides). Untested on a device.
- Commits end with the attribution lines the session gives. Aaron sometimes commits too (import files); always `git pull --rebase` first.

## Numbers that matter
- Viewport 320x568 (stretch mode viewport), window override 360x640. Android uses aspect "keep" and landscape orientation.
- metrics.gd: `K = 320/225` scales speeds, gravity, distances. `ART = 2.0` scales old 16x16 art up 2x.
  New art is 32x32. When a piece is redrawn at 32, set its art scale to 1
  and adjust its hitbox and offsets.
- Palette (12): MAROON 710042, CRIMSON ae2850, ROSE e5587b, PINK ec8da1, BLUSH fbccdc, WHITE ffffff, ICE 95eef4,
  AQUA 78d3d8, TEAL 00b5ae, DEEP 017c83, NAVY 005465, BLACK 000000.
- Pixel art rules: no small angle rotation (jaggies); 90 degree turns and flips are clean; hitboxes a bit smaller than art.
- Hero: layered, built in code in hero_rig.gd (class HeroRig), shared by the sprite checker and arcade. art/hero_body.png is 32x32 frames, 8 across and 2 down:
  dead, idle, ground parry, hurt, pre jump, jump, fall, air parry, then 4 run frames. Feet on the bottom row.
  art/sword.png (32x32, blade right) is its own sprite, only turned in 90 degree steps. SWORD_POSE in hero_rig.gd
  holds its spot, turn and front/behind per frame (measured from Aaron's with-sword sheet, kept in art/source/).
  art/hero_hand.png draws the gripping hand over the hilt. art/hero_air_smear.png is the air parry smear (it draws the blade).
  Hitbox stays BODY (18x30) no matter what the sword does. The old art/hero.png (53x44) is no longer used.
- Controls (sprite checker): run = arrows / A D / D-pad / left stick. Jump = Space, Up, W, gamepad A, JUMP pad.
  Parry = Z, X, J, gamepad B or X, PARRY pad. Retroid mapping still to confirm when it arrives.
- Jump numbers (sprite checker, all tunable live except the last three): jump height 112 px (full held jump, he is 32 tall),
  pre jump crouch 0.05 s, landing squash 0.08 s, fall weight 1.5x, jump_cut 0.55 (a tap is about 32 px),
  jump buffer 0.1 s, squash only on falls faster than 60 px/s. Gravity: rise 400K (about 569 px/s2), fall = rise x
  fall weight. A full jump is about 1.13 s in the air. Air parry launch: parry_boost 300K (about 427 px/s), about 160 px
  of rise at 100% (perfect or not). First balloon 60 px up; ladder spacing 130 px, climbable with normal parries.

## Where things are
- Home screen: menu.gd (title, shop, cheats, TESTS pages built in code). TESTS is a list of name and scene pairs, one line per test.
- Sprite checker: sprite_checker.gd and .tscn. Hero run and parry-jump test room with critters, birds and a balloon ladder.
  Live tuners, per picker tab: HERO (run speed, frame time, parry window, parry launch, air control, jump height, pre jump,
  land squash, fall weight), BALLOON (gap), CRITTER (speed), BIRD (speed), PLANT (shot speed, rest, wind up). BOXES button shows hitboxes.
  Aaron's chosen values so far: run speed 150, frame time 0.15 (set as defaults).
- Real game: main.tscn, player.gd, enemy.gd (10 kinds), spawner.gd, zones.gd, upgrades.gd, cheats.gd (godmode and END button).
- Tests: no formal suite for Godot. Headless scripts under /tmp (may be gone), run with `--headless -s script.gd`.
  3DS host tests live in 3ds/parry/test (frozen).

## To do: hero frames (Aaron is drawing these)
- [x] Idle, run cycle (4), jump, fall, air parry (with smear), ground parry, hurt, death, pre jump (all in, Dec 12 2026)
- [ ] Whiff recovery (missed parry). For now cooldown just greys him out.
- Not shown yet: dead (no death in the sprite checker yet; Aaron wants to keep testing without dying).

## Open questions and ideas
- What is the ground parry for, beyond defeating enemies? (No launch on the ground.) Brainstorm later.
- Parry numbers: wind up length per enemy, parry window, whiff recovery time.
- Enemies all need remaking with wind up and attack frames in the parry color. Plant shooter is the first (done).
- Pick final numbers once Aaron finishes tuning: jump height, pre jump, land squash, parry launch, air control.
- Full jump airtime is now mostly the rise (0.63 s). If it still feels floaty, raise rise gravity and jump speed together.
- Controls for the Retroid: D-pad, hall sticks, face buttons, shoulders. Not yet mapped.
- Real layout for a vertical climb on a landscape screen (camera design).
- Redraw all old art at 32x32, piece by piece (swordsman first). Disarmed frame, jet firing frame, logo still to do.
- A mystery white strip Aaron saw popping up while running right in the first sprite checker. Could not reproduce.
  Possibly an iPhone long-press popup on the old button pad. Ask if it still happens.

## Android signing
- All Android builds are signed with the committed debug key tools/debug.keystore (password android, alias androiddebugkey).
  It is not a secret. Keeping it the same means new APKs install over old ones and keep save data.
  Do not regenerate it. (Before this fix, every build had a new key and updating would have needed an uninstall.)
