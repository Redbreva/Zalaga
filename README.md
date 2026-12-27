# Zalaga — v1.7

An original fixed-screen formation shooter for macOS, in the spirit of the 8-bit home-micro shooters of the
early 1980s but built to current standards: Retina Metal rendering with HDR bloom, a parallax space backdrop,
particle effects, haptics and full controller support.

Alien squadrons sweep in along curving flight paths and lock into a breathing formation, then peel off in
diving attack runs. Hold the bottom of the screen with your Lancer cannon ship.

The game is played in a fixed 4:3 picture over a strip of twelve red BBC Micro function keys, in sharp
**Hi-Res** or as a **BBC Micro** MODE 2 picture.

## Gallery

| Title page | Combat (Hi-Res) |
|---|---|
| ![Title page](docs/00_title.png) | ![Combat (Hi-Res)](docs/04_combat.png) |
| **Squadrons arriving** | **Dive attack** |
| ![Squadrons arriving](docs/02_entry.png) | ![Dive attack](docs/03_dive_attack.png) |
| **BBC Micro (MODE 2) title page** | **BBC Micro (MODE 2)** |
| ![BBC Micro title page](docs/07_micro_title.png) | ![BBC Micro](docs/11_micro.png) |
| **High scores (F5)** | **Controls (F6)** |
| ![High scores](docs/01_high_scores.png) | ![Controls](docs/05_controls.png) |

## Downloads

| Release | What | Files |
|---|---|---|
| **v1.7** | Click to start with the mouse (this code) | `Zalaga-v1.7-macOS-arm64.dmg`, `Zalaga-v1.7-macOS-arm64.zip` |
| **v1.6** | Clearer title page and a clean start | `Zalaga-v1.6-macOS-arm64.dmg`, `Zalaga-v1.6-macOS-arm64.zip` |
| **v1.5** | Remembered display | `Zalaga-v1.5-macOS-arm64.dmg`, `Zalaga-v1.5-macOS-arm64.zip` |
| **v1.4** | Controller pause and low-battery warning | `Zalaga-v1.4-macOS-arm64.dmg`, `Zalaga-v1.4-macOS-arm64.zip` |
| **v1.3** | The BBC frame and function-key strip | `Zalaga-v1.3-macOS-arm64.dmg`, `Zalaga-v1.3-macOS-arm64.zip` |
| **v1.2** | BBC Micro and Arcade CRT modes, tractor beam and Dual Ship | `Zalaga-v1.2-macOS-arm64.dmg`, `Zalaga-v1.2-macOS-arm64.zip` |
| **v1.1** | Earlier release | `Zalaga-v1.1-macOS-arm64.dmg`, `Zalaga-v1.1-macOS-arm64.zip` |
| **v1.0** | First release, as Swarmfall | `Swarmfall-v1.0-macOS-arm64.dmg`, `Swarmfall-v1.0-macOS-arm64.zip` |

1. Download `Zalaga-v1.7-macOS-arm64.dmg` (or the `.zip`) from the
   [Releases](https://github.com/Redbreva/Zalaga/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Zalaga** into **Applications**.
3. The app is ad-hoc signed, not notarised, so macOS blocks it the first time. Try to open it once, then go to
   **System Settings → Privacy & Security** and click **Open Anyway**. Or run
   `xattr -dr com.apple.quarantine /Applications/Zalaga.app` in Terminal.

## What's New in v1.7

- **Click to start**: with MOUSE chosen on `F8`, a click on the picture now starts the game, and closes the High scores, Controls and Scoring pages. The title page says so. With KEYS or JOYSTICK, a click still does nothing.

## What Was New in v1.6

- **A clearer title page**: the lettering stands on dark panels, so the scene no longer shows through it.
- **A clean start**: the key or button that starts a game is no longer also taken as your first move or shot in it.

## What Was New in v1.5

- **The game remembers your display**: it now starts in the BBC Micro picture the first time (it always started in Hi-Res), then in whichever you last chose with `F12`.

The game is unchanged.

## What Was New in v1.4

- **Losing the controller pauses the game**, and the pause screen says when it has reconnected. `Space` or `F1` carries on with the keyboard.
- **Low-battery warning** for the controller.
- **A clearer pause screen**, showing which controls are chosen and that `F11` ends the game.
- **A BBC Micro title page**: in the BBC Micro picture, the title is built from blocky character cells in BBC colours.

## What Was New in v1.3

- **The BBC frame**: a fixed 4:3 picture (1024 × 768) over a strip of twelve red BBC function keys. The window is
  1024 × 832 and keeps its shape when resized, with black bars round it. The side panels, the grid and the in-game
  menus have gone.
- **Score line and lives**: SCORE, HIGH and STAGE along the top of the picture, spare ships along the bottom left.
- **Function keys**: **F1** Play / Resume, **F2** Pause, **F3** Sound, **F4** Music, **F5** High scores, **F6** Controls,
  **F7** Scoring, **F8** Control, **F10** Full screen, **F11** Title, **F12** Hi-Res on/off. Keys that can't be used are
  dimmed; a key that is on is blue. Click them on the strip or press them on the keyboard.
- **F8 chooses the control: KEYS, MOUSE or JOYSTICK**. Keyboard only to start with; the choice is remembered. Change it on
  the title page or when paused. The mouse and a controller only play when chosen.
- **The pointer always stays visible**, and a click never starts a game: Space, Return or F1 do.
- **A new title page** (logo, PRESS SPACE OR F1 TO PLAY, the top three scores), **High scores**, **Controls** and **Scoring**
  pages on F5, F6 and F7, and a plain **PAUSED** screen.
- **Two pictures, not three**: the Arcade CRT mode has gone; F12 switches between Hi-Res and the BBC Micro MODE 2 picture.
- **Fixed**: page backgrounds are solid (rectangles no longer fade at their edges), and the streaks behind the title logo
  have gone.

## Key Features

- **Original invaders**, 40 per stage:

  | Invader | Formation / diving | Notes |
  |---|---|---|
  | **Guards** | 50 / 100 | |
  | **Drones** | 80 / 160 | |
  | **Splitters** | 100 / 200 | From stage 3; burst into three shards when shot mid-dive |
  | **Queens** | 150 / 400 | Take two hits, dive with escorts, may drop salvage capsules |

- **Queen tractor beam & Buddy Boxed Dual Ship**: Queens drop down with a multi-colour tractor beam; catching it buddy-boxes your starfighter into a twin-hulled **Dual Ship** with double firepower that absorbs one hit.
- **Salvage capsules**: **T** gives twin cannons for 20 seconds; **S** gives a deflector shield that absorbs
  one hit.
- **Challenge stages**: every fourth stage (3, 7, 11 …) the squadrons fly display routes without firing.
  Score 100 a hit, or 10,000 for a perfect 40.
- **Stage flow**: five squadrons enter per stage, the formation sways then breathes, and dives speed up and
  fire more as the stages climb. The stage shows on the score line, and the hit ratio along the bottom.
- **Renderer** (Metal, a fixed **4:3 picture** over the function-key strip):
  - Procedural space backdrop with nebulae and three parallax star layers that accelerate cleanly between stages.
  - HDR bloom with ACES tone mapping.
  - Two pictures (`F12`): **Hi-Res**, and **BBC Micro** (crisp Aardvark BBC Model B MODE 2 8-colour sprites with 2-frame wing animation, crisp pixel starbursts, and authentic retro score line).
- **Art**: high-resolution PS5-ready 3D CG character sprites (`SpriteBankData.swift` & `Art.swift`) for Hi-Res, paired with authentic BBC Model B MODE 2 pixel art (`RetroArt.swift`) for the BBC Micro picture and a matching hi-res macOS app icon (`IconRenderer.swift`).
- **Sound & Haptics**: a real-time warm chip synthesiser (square waves and LFSR noise) with filtering, BBC Micro chiptune cues, and reverb, plus controller haptics and DualSense R2 adaptive trigger feedback.
- **High scores**: top 8 with initials, on the title page (top three) and the F5 page, saved to `~/Library/Application Support/Zalaga/highscores.json`.

## Controls

The game starts with the keyboard only. **F8** (on the title page or when paused) chooses **KEYS**, **MOUSE** or
**JOYSTICK**; the choice is remembered between runs, and the mouse and the controller only play when chosen.

| Action | Keyboard | Mouse / trackpad (F8 MOUSE) | DualSense (F8 JOYSTICK) | Xbox (F8 JOYSTICK) |
|---|---|---|---|---|
| Move | `←` / `→` or `A` / `D` | The cannon follows the pointer | Left stick or D-pad | Left stick or D-pad |
| Fire | `Space`, `Z`, `Return`, `J` or `↑` | Click (or Force Click) | `✕`, `□`, `R2` or `R1` | `A`, `X`, `RT` or `RB` |
| Pause | `F2`, `Esc` or `P` | | Options | Menu |

Holding fire repeats; tapping fires instantly. Space, Return or F1 start a game. With MOUSE chosen, so does a click on the picture; with KEYS or JOYSTICK, a click never does.

The function keys (press them, or click them on the strip):

| Key | What | Key | What |
|---|---|---|---|
| `F1` | Play (Resume when paused) | `F7` | Scoring page (title page) |
| `F2` | Pause | `F8` | Control: KEYS / MOUSE / JOYSTICK (title page or paused) |
| `F3` | Sound on/off | `F9` | Not used |
| `F4` | Music on/off | `F10` | Full screen (also `⌃⌘F`) |
| `F5` | High scores page (title page) | `F11` | Back to the title page |
| `F6` | Controls page (title page) | `F12` | Hi-Res on/off (off is the BBC Micro picture) |

Keys that can't be used are dimmed; a key that is on is blue.

## User Guide

The illustrated user guide, `Zalaga_UserGuide.pdf`, is packed beside the app in the release downloads (from the next release on).

It is built from `docs/guide/Zalaga_UserGuide.md` by `python3 docs/guide/build_guide.py` (it needs `wordcraft-cli`, and Swift to check the page layout). Edit the Markdown, not the PDF: the PDF is not kept in the repository, and `./package_release.sh` rebuilds it.

## Building & Testing

Everything builds outside iCloud Drive, in `~/Developer/Builds/Zalaga` (`ZALAGA_BUILD_DIR` to change it).

Needs macOS 14 or later and Xcode (Swift 5.10+).

```zsh
./bundle_app.sh
open ~/Developer/Builds/Zalaga/Zalaga.app
```

Run the tests (flight paths, entry and formation, dives, queens, scoring, stage clears, challenge stages):

```zsh
./run_tests.sh
```

Render the screenshot set without opening a window:

```zsh
~/Developer/Builds/Zalaga/.build/release/ZalagaApp --snapshot ~/Developer/Builds/Zalaga/snapshots
```

Make release packages (DMG, zip, checksums in `~/Developer/Builds/Zalaga/dist/`):

```zsh
./package_release.sh 1.7
```

### In a browser

`Web` builds the same game for a web browser, from the same source: see [Web/README.md](Web/README.md). It is not part of the
Mac downloads, and the Mac app doesn't need it.

## Project Structure

| Path | What |
|---|---|
| `Web/` | The browser version: its own shaders and settings; the rest is shared, in BBCGameKit |
| `Sources/ZalagaCore/Game.swift` | Bezier flight paths, formation, dives, tractor beam & Dual Ship, salvage, challenge stages, scoring |
| `Sources/ZalagaApp/Renderer.swift`, `Shaders.swift` | Metal pipeline, the picture and strip compositing, and the space backdrop shader |
| `Sources/ZalagaApp/Art.swift`, `SpriteBankData.swift`, `RetroArt.swift`, `Atlas.swift`, `IconRenderer.swift` | Hi-res 3D CG sprites, BBC Model B MODE 2 pixel art, glyphs, app icon |
| `Sources/ZalagaApp/GameScene.swift`, `Effects.swift`, `Batch.swift` | Title page, F5/F6/F7 pages, score line, particles |
| `Sources/ZalagaApp/BBCFrame.swift` | The 4:3 picture and the function-key strip |
| `Sources/ZalagaApp/Audio.swift` | Warm synth & BBC Micro chiptune audio |
| `Sources/ZalagaApp/Input.swift`, `main.swift` | Keyboard, mouse, trackpad, controllers, haptics, window |
