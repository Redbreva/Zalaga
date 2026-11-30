# SWARMFALL

An original fixed-screen formation shooter for macOS, in the spirit of the 8-bit home-micro shooters of the
early 1980s but built to current standards: Retina Metal rendering with HDR bloom, a parallax space backdrop,
particle effects, haptics and full controller support.

Alien squadrons sweep in along curving flight paths and lock into a breathing formation, then peel off in
diving attack runs. Hold the bottom of the screen with your Lancer cannon ship.

![Title](docs/00_title.png)
![Combat](docs/04_combat.png)

## Features

- **Original invaders**, 40 per stage:

  | Invader | Formation / diving | Notes |
  |---|---|---|
  | **Skitters** | 50 / 100 | |
  | **Raptors** | 80 / 160 | |
  | **Splitters** | 100 / 200 | From stage 3; burst into three shards when shot mid-dive |
  | **Carriers** | 150 / 400 | Take two hits, dive with escorts, may drop salvage capsules |

- **Salvage capsules**: **T** gives twin cannons for 20 seconds; **S** gives a deflector shield that absorbs
  one hit.
- **Challenge stages**: every fourth stage (3, 7, 11 …) the squadrons fly display routes without firing.
  Score 100 a hit, or 10,000 for a perfect 40.
- **Stage flow**: five squadrons enter per stage, the formation sways then breathes, and dives speed up and
  fire more as the stages climb. Stage badges and a hit ratio show on the side panels.
- **Renderer** (Metal, everything drawn in code):
  - A procedural space backdrop: nebulae, three parallax star layers that stretch into warp streaks between
    stages, and a banded gas giant.
  - Glowing arena rails, HDR bloom with ACES tone mapping.
  - Three display modes (`G`): **Modern HD**, **Arcade CRT** and **8-Colour Micro**.
- **Art**: the Lancer, skitters, raptors, carriers (with a damaged state), splitters, shards and capsules are
  original top-down designs drawn with Core Graphics at high resolution.
- **Sound**: a real-time chip synthesiser (square waves and LFSR noise) with filtering and reverb. It plays shots,
  dive whistles, carrier clanks, capsule chimes, an original title theme, a stage fanfare and jingles.
- **High scores**: top 8 with initials, saved to `~/Library/Application Support/Swarmfall/highscores.json`.

## Controls

| Action | Keyboard | Mouse / trackpad | DualSense | Xbox |
|---|---|---|---|---|
| Move | `←` / `→` or `A` / `D` | The cannon follows the pointer | Left stick or D-pad | Left stick or D-pad |
| Fire | `Space`, `Z`, `Return`, `J` or `↑` | Click (or Force Click) | `✕`, `□`, `R2` or `R1` | `A`, `X`, `RT` or `RB` |
| Pause | `Esc` or `P` | | Options | Menu |

Holding fire repeats; tapping fires instantly. Also: `M` mute, `G` display mode, `F` (or `⌃⌘F`) full screen.

## Installing a release

1. Download `Swarmfall-v1.0-macOS-arm64.dmg` (or the `.zip`) from the
   [Releases](https://github.com/Redbreva/Zalaga/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Swarmfall** into **Applications**.
3. The app is ad-hoc signed, not notarised, so macOS blocks it the first time. Try to open it once, then go to
   **System Settings → Privacy & Security** and click **Open Anyway**. Or run
   `xattr -dr com.apple.quarantine /Applications/Swarmfall.app` in Terminal.

## Building and running

Needs macOS 14 or later and Xcode (Swift 5.10+).

```zsh
./bundle_app.sh
open Swarmfall.app
```

Run the tests (flight paths, entry and formation, dives, carriers, scoring, stage clears, challenge stages):

```zsh
swift test
```

Render the screenshot set without opening a window:

```zsh
.build/release/SwarmfallApp --snapshot snapshots
```

Make release packages (DMG, zip, checksums in `dist/`):

```zsh
./package_release.sh 1.0
```

## Layout

| Path | What |
|---|---|
| `Sources/SwarmfallCore/Game.swift` | Bezier flight paths, formation, dives, salvage, challenge stages, scoring |
| `Sources/SwarmfallApp/Renderer.swift`, `Shaders.swift` | Metal pipeline and the space backdrop shader |
| `Sources/SwarmfallApp/Art.swift`, `Atlas.swift`, `IconRenderer.swift` | Procedural sprite art, glyphs, app icon |
| `Sources/SwarmfallApp/GameScene.swift`, `Effects.swift`, `Batch.swift` | Screens, side panels, HUD, particles |
| `Sources/SwarmfallApp/Audio.swift` | Chip synthesiser and music |
| `Sources/SwarmfallApp/Input.swift`, `main.swift` | Keyboard, mouse, trackpad, controllers, window |
