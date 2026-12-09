---
title: Zalaga
subtitle: An original formation shooter for macOS, version 1.3
cover: ../07_micro_title.png
cover_alt: The title page, BBC Micro MODE 2
palette: 1A237E 3F51B5 E8EAF6
---
An original fixed-screen formation shooter for macOS, in the spirit of the 8-bit home-micro shooters of the early 1980s, built in Swift with AppKit, Metal, AVFoundation, GameController and CoreHaptics — zero external dependencies.

You hold the bottom of the screen in your Lancer starfighter while alien squadrons sweep in along curving flight paths, lock into a breathing formation and then peel off in diving attack runs. The game is played in a fixed 4:3 picture over a strip of twelve red BBC Micro function keys: in sharp **Hi-Res** with PS5-ready 3D sprites, or as a crisp **BBC Micro** MODE 2 picture.

# Gallery

| ![Title page (Hi-Res)](../00_title.png) | ![Combat (Hi-Res)](../04_combat.png) |
|---|---|
| ![Title page (BBC Micro)](../07_micro_title.png) | ![BBC Micro (MODE 2)](../11_micro.png) |

# What's new in version 1.3
- **The BBC frame**: a fixed 4:3 picture over a strip of twelve red BBC function keys. The side panels, the grid and the in-game menus have gone.
- **Function keys** for everything (F1 to F12), clicked on the strip or pressed on the keyboard.
- **F8 chooses the control**: KEYS, MOUSE or JOYSTICK. The keyboard only, to start with.
- **A new title page**, High scores, Controls and Scoring pages, and a plain PAUSED screen.
- **Two pictures**: the Arcade CRT mode has gone; F12 switches between Hi-Res and BBC Micro.
- **Fixed**: page backgrounds are solid, and the streaks behind the title logo have gone.

# The screen

The game is drawn in a fixed 4:3 picture (1024 × 768 points) with the function-key strip under it, so the window is 1024 × 832. It keeps that shape when you resize it or go full screen, with black bars round it if need be.

- **The score line** runs along the top of the picture: **SCORE** on the left, **HIGH** in the middle and **STAGE** on the right.
- **Your spare ships** are along the bottom left, the twin-cannon or shield time in the middle while you have one, and your **HIT** ratio on the right.
- **The function-key strip** is under the picture. Click a key or press it on the keyboard. Keys that can't be used just now are dimmed; a key that is on (the page you are looking at, PLAYING, PAUSE, HI-RES) is blue.
- **The mouse pointer** is always shown, and a click never starts a game: Space, Return or F1 do.

# The function keys

| Key | Name | What it does |
|---|---|---|
| F1 | PLAY | Starts a game from the title page (shows PLAYING during a game, and RESUME when paused) |
| F2 | PAUSE | Pauses the game, and carries on |
| F3 | SOUND | Sound on or off |
| F4 | MUSIC | Music on or off |
| F5 | HI-SCORES | The high-score table (title page) |
| F6 | CONTROLS | The controls page (title page) |
| F7 | SCORING | What each alien is worth (title page) |
| F8 | CONTROL | KEYS, MOUSE or JOYSTICK (title page, or when paused) |
| F9 | | Not used |
| F10 | FULLSCRN | Full screen on or off |
| F11 | TITLE | Ends the game and goes back to the title page |
| F12 | HI-RES | Hi-Res on, or off for the BBC Micro picture |

# Controls

| Action | Keyboard | Mouse / trackpad (F8 MOUSE) | DualSense (F8 JOYSTICK) | Xbox (F8 JOYSTICK) |
|---|---|---|---|---|
| Move | ← / → or A / D | The cannon follows the pointer | Left stick or D-pad | Left stick or D-pad |
| Fire | Space, Z, Return, J or ↑ | Click (or Force Click) | ✕, □, R2 or R1 | A, X, RT or RB |
| Pause | F2, Esc or P |  | Options | Menu |

Holding fire repeats; tapping fires instantly. Full screen is also ⌃⌘F.

# Choosing the control (F8)

The game starts with the keyboard only. Press **F8** on the title page, or when paused, to step through **KEYS**, **MOUSE** and **JOYSTICK**; the strip shows the one chosen, and it is remembered next time. The mouse and a controller only play when they are chosen, so a stray click or a controller on the desk does nothing.

# The title page and its pages

The title page shows the logo, the aliens, **PRESS SPACE OR F1 TO PLAY** and the top three scores. From it:

- **F5** shows the whole high-score table: the top 8, with initials and the stage reached.
- **F6** shows the keyboard, mouse and controller controls, and which control F8 has chosen.
- **F7** shows the scoring: what each alien is worth in formation and diving.

Press the same key again, or Esc, to close a page; Space plays from any of them.

| ![High scores (F5)](../01_high_scores.png) | ![Controls (F6)](../05_controls.png) |
|---|---|

# Pausing

Press **F2**, **Esc** or **P** (Options or Menu on a controller) to pause. The game stops under a plain **PAUSED** sign. Press F2 or Esc again, or F1 (RESUME), to carry on, or **F11** to end the game and go back to the title page. F8 can change the control while paused.

# Hi-Res and BBC Micro (F12)

- **Hi-Res**: high-resolution, PS5-ready 3D CG sprites over a procedural space backdrop with nebulae and three parallax star layers, with HDR bloom and ACES tone mapping.
- **BBC Micro**: authentic Aardvark BBC Model B MODE 2 8-colour sprites with 2-frame wing animation, crisp pixel starbursts and a retro score line.

# Features
- **Original invaders**, 40 per stage:

| Invader | Formation / diving | Notes |
|---|---|---|
| **Skitters** | 50 / 100 |  |
| **Raptors** | 80 / 160 |  |
| **Splitters** | 100 / 200 | From stage 3; burst into three shards when shot mid-dive |
| **Carriers** | 150 / 400 | Take two hits, dive with escorts, may drop salvage capsules |
- **Queen tractor beam & Buddy Boxed Dual Ship**: Queens drop down with a multi-colour tractor beam; catching it buddy-boxes your starfighter into a twin-hulled **Dual Ship** with double firepower that absorbs one hit.
- **Salvage capsules**: **T** gives twin cannons for 20 seconds; **S** gives a deflector shield that absorbs one hit.
- **Challenge stages**: every fourth stage (3, 7, 11 …) the squadrons fly display routes without firing. Score 100 a hit, or 10,000 for a perfect 40.
- **Stage flow**: five squadrons enter per stage, the formation sways then breathes, and dives speed up and fire more as the stages climb.
- **Art**: high-resolution PS5-ready 3D CG sprites (`SpriteBankData.swift` and `Art.swift`) for Hi-Res, paired with authentic BBC Model B MODE 2 pixel art (`RetroArt.swift`) and a matching hi-res app icon (`IconRenderer.swift`).
- **Sound & Haptics**: a real-time warm chip synthesiser (square waves and LFSR noise) with filtering, BBC Micro chiptune cues and reverb, plus controller haptics and DualSense adaptive trigger feedback.
- **High scores**: top 8 with initials, saved to `~/Library/Application Support/Zalaga/highscores.json`.

# Installing a release
1. Download Zalaga-v1.3-macOS-arm64.dmg (or the .zip) from the [Releases](https://github.com/Redbreva/Zalaga/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Zalaga** into **Applications**.
3. The app is ad-hoc signed, not notarised, so macOS blocks it the first time. Try to open it once, then go to **System Settings → Privacy & Security** and click **Open Anyway**. Or run `xattr -dr com.apple.quarantine /Applications/Zalaga.app` in Terminal.

\pagebreak

# Building and running

Everything builds outside iCloud Drive, in `~/Developer/Builds/Zalaga` (`ZALAGA_BUILD_DIR` to change it).

Needs macOS 14 or later and Xcode (Swift 5.10+).

```
./bundle_app.sh
open ~/Developer/Builds/Zalaga/Zalaga.app
```

Run the tests (flight paths, entry and formation, dives, carriers, scoring, stage clears, challenge stages):

```
./run_tests.sh
```

Render the screenshot set without opening a window:

```
~/Developer/Builds/Zalaga/.build/release/ZalagaApp --snapshot ~/Developer/Builds/Zalaga/snapshots
```

Make release packages (DMG, zip, checksums in `~/Developer/Builds/Zalaga/dist/`):

```
./package_release.sh 1.3
```

# Layout

| Path | What |
|---|---|
| `Sources/ZalagaCore/Game.swift` | Bezier flight paths, formation, dives, tractor beam & Dual Ship, salvage, challenge stages, scoring |
| `Sources/ZalagaApp/Renderer.swift`, `Shaders.swift` | Metal pipeline, the picture and strip compositing, and the space backdrop shader |
| `Sources/ZalagaApp/Art.swift`, `SpriteBankData.swift`, `RetroArt.swift`, `Atlas.swift`, `IconRenderer.swift` | Hi-res 3D CG sprites, BBC Model B MODE 2 art, glyphs, app icon |
| `Sources/ZalagaApp/BBCFrame.swift` | The 4:3 picture and the function-key strip |
| `Sources/ZalagaApp/GameScene.swift`, `Effects.swift`, `Batch.swift` | Title page, F5/F6/F7 pages, score line, particles |
| `Sources/ZalagaApp/Audio.swift` | Warm synth & BBC Micro chiptune audio |
| `Sources/ZalagaApp/Input.swift`, `main.swift` | Keyboard, mouse, trackpad, controllers, haptics, window |
