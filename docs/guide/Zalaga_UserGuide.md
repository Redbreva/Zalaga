---
title: Zalaga
subtitle: An original formation shooter for macOS, version 1.2
cover: ../11_micro.png
cover_alt: BBC Micro MODE 2
palette: 1A237E 3F51B5 E8EAF6
---
An original fixed-screen formation shooter for macOS, in the spirit of the 8-bit home-micro shooters of the early 1980s, built in Swift with AppKit, Metal, AVFoundation, GameController and CoreHaptics — zero external dependencies.

You hold the bottom of the screen in your Lancer starfighter while alien squadrons sweep in along curving flight paths, lock into a breathing formation and then peel off in diving attack runs across a unified 4:3 arcade playfield. Play in crisp **BBC Micro** MODE 2, switch to **Arcade CRT**, or unleash **Modern HD** with PS5-ready hi-res 3D sprites.

# Gallery

| ![Title screen](../00_title.png) | ![Combat (Modern HD)](../04_combat.png) |
|---|---|
| ![Arcade CRT](../10_crt.png) | ![BBC Micro (MODE 2)](../11_micro.png) |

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
- **Stage flow**: five squadrons enter per stage, the formation sways then breathes, and dives speed up and fire more as the stages climb. Stage badges and a hit ratio show on the side panels.
- **Renderer** (Metal, unified 4:3 arcade playfield):
  - Procedural space backdrop with nebulae and three parallax star layers that accelerate cleanly between stages.
  - HDR bloom with ACES tone mapping.
  - Three display modes (G): **Modern HD**, **Arcade CRT** (authentic 4:3 BBC Model B MODE 2 pixel art with CRT scanlines, subtle curvature and phosphor bloom), and **BBC Micro** (authentic Aardvark BBC Model B MODE 2 8-colour sprites, 2-frame wing animation, crisp pixel starbursts and retro HUD).
- **Art**: high-resolution PS5-ready 3D CG sprites (`SpriteBankData.swift` and `Art.swift`) for Modern HD, paired with authentic BBC Model B MODE 2 pixel art (`RetroArt.swift`) and a matching hi-res app icon (`IconRenderer.swift`).
- **Sound & Haptics**: a real-time warm chip synthesiser (square waves and LFSR noise) with filtering, BBC Micro chiptune cues and reverb, plus controller haptics and DualSense adaptive trigger feedback.
- **High scores**: top 8 with initials, saved to `~/Library/Application Support/Zalaga/highscores.json`.

# Controls

| Action | Keyboard | Mouse / trackpad | DualSense | Xbox |
|---|---|---|---|---|
| Move | ← / → or A / D | The cannon follows the pointer | Left stick or D-pad | Left stick or D-pad |
| Fire | Space, Z, Return, J or ↑ | Click (or Force Click) | ✕, □, R2 or R1 | A, X, RT or RB |
| Pause | Esc or P |  | Options | Menu |

Holding fire repeats; tapping fires instantly. Also: M mute, G display mode, F (or ⌃⌘F) full screen.

# Installing a release
1. Download Zalaga-v1.2-macOS-arm64.dmg (or the .zip) from the [Releases](https://github.com/Redbreva/Zalaga/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Zalaga** into **Applications**.
3. The app is ad-hoc signed, not notarised, so macOS blocks it the first time. Try to open it once, then go to **System Settings → Privacy & Security** and click **Open Anyway**. Or run `xattr -dr com.apple.quarantine /Applications/Zalaga.app` in Terminal.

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
./package_release.sh 1.2
```

\pagebreak

# Layout

| Path | What |
|---|---|
| `Sources/ZalagaCore/Game.swift` | Bezier flight paths, formation, dives, tractor beam & Dual Ship, salvage, challenge stages, scoring |
| `Sources/ZalagaApp/Renderer.swift`, `Shaders.swift` | Metal pipeline, CRT post-process, and the space backdrop shader |
| `Sources/ZalagaApp/Art.swift`, `SpriteBankData.swift`, `RetroArt.swift`, `Atlas.swift`, `IconRenderer.swift` | Hi-res 3D CG sprites, BBC Model B MODE 2 art, glyphs, app icon |
| `Sources/ZalagaApp/GameScene.swift`, `Effects.swift`, `Batch.swift` | Screens, 4:3 HUD panels, particles |
| `Sources/ZalagaApp/Audio.swift` | Warm synth & BBC Micro chiptune audio |
| `Sources/ZalagaApp/Input.swift`, `main.swift` | Keyboard, mouse, trackpad, controllers, haptics, window |
