---
title: Zalaga
subtitle: macOS Native Edition — Version 1.7
cover: ../04_combat.png
cover_alt: Zalaga combat in Hi-Res
palette: 1A237E 3F51B5 E8EAF6
---
Hold the bottom of the screen in your **Lancer** starfighter as alien squadrons sweep in along curving flight paths, lock into a breathing formation, and peel off in diving attack runs.

Play in sharp **2027 Hi-Res** with 3D-shaded sprites, parallax starfields, and HDR bloom, or switch live (**F12**) to the authentic **BBC Micro** MODE 2 8-colour picture. Supports keyboard, mouse, and DualSense / Xbox game controllers.

# Background

Inspired by classic fixed-screen formation shooters like Aardvark's BBC Micro hit *Zalaga* and Namco's *Galaga*, this edition pairs sweeping Bezier entry squadrons, Queen tractor-beam capture, and Dual Ship double firepower with crisp modern feel.

All combat runs inside the collection's standard BBC function-key frame, with warm stereo chiptune synthesis, haptic feedback, and instant switching between Hi-Res and BBC Micro modes.

# Gallery

| ![Title page (Hi-Res)](../00_title.png) | ![Combat (Hi-Res)](../04_combat.png) |
|---|---|
| ![Title page (BBC Micro)](../07_micro_title.png) | ![BBC Micro (MODE 2)](../11_micro.png) |

# How to Play

- **Goal:** Defeat all **40 invaders** arriving in five curving squadrons per stage. As stages climb, formations breathe faster and diving attacks become bolder.
- **Queen Tractor Beam & Dual Ship:** **Queens** swoop down projecting a glowing tractor beam. Catching it buddy-boxes your starfighter into a twin-hulled **Dual Ship** with double firepower that absorbs one hit.
- **Salvage Capsules:** Defeated Queens may drop **`T`** (twin cannons for **20 seconds**) or **`S`** (deflector shield absorbing one hit).
- **Challenge Stages:** Every fourth stage (3, 7, 11 …) brings display squadrons that do not fire — score **100 pts** per hit, or **10,000 pts** for a perfect **40/40**.

## Invaders & Scoring

| Invader | Formation / Diving | Notes |
|---|---|---|
| **Guards** | 50 / 100 | Agile frontline swarmers |
| **Drones** | 80 / 160 | Mid-formation strikers |
| **Splitters** | 100 / 200 | From Stage 3 — burst into 3 shards when hit mid-dive |
| **Queens** | 150 / 400 | Two hits; dive with escorts and may drop salvage capsules |

| ![High scores (F5)](../01_high_scores.png) | ![Controls (F6)](../05_controls.png) |
|---|---|

\pagebreak

# The Screen & Function Keys

The game fills a fixed **4:3 picture (1024 × 768)** above a strip of twelve red BBC function keys, inside an aspect-locked window that letterboxes cleanly in full screen.

- **Top bar:** your **SCORE** (left), the **HIGH** score (centre), and the current **STAGE** (right).
- **Bottom bar:** spare ships (left), active twin-cannon or shield timer (centre), and your live **HIT** ratio (right).
- **Function-key strip:** press a function key or click it directly. Blue keys are active; dimmed keys are unavailable right now. The arrow cursor stays visible. Clicking the picture starts a game only when **MOUSE** is chosen with F8.

## Function Keys

| Key | What It Does |
|---|---|
| F1 | **PLAY** from the title screen; **RESUME** when paused |
| F2 | **PAUSE** and resume gameplay |
| F3 | **SOUND** effects on / off (also **M**) |
| F4 | **MUSIC** on / off |
| F5 | **HI-SCORES:** view the top 8 scores and stage reached (title screen) |
| F6 | **CONTROLS:** view keyboard, mouse, and controller bindings (title screen) |
| F7 | **SCORING:** view invader point values (title screen) |
| F8 | **CONTROL:** switch between **KEYS**, **MOUSE**, and **JOYSTICK** (title screen or paused) |
| F9 | Not used |
| F10 | **FULLSCRN:** toggle full screen (also **⌃⌘F**) |
| F11 | **END GAME / TITLE:** end the current run and return to the title screen |
| F12 | **HI-RES:** switch live between **2027 Hi-Res** and **BBC Micro** modes (also **G**) |

\pagebreak

# Controls & Game Controllers

The keyboard always works. On the title screen or while paused, press **F8** to choose **KEYS**, **MOUSE**, or **JOYSTICK** (DualSense / Xbox). Your preference is remembered between runs. If a controller disconnects or runs flat mid-game, **Zalaga pauses automatically** — reconnect to resume on controller, or keep playing on keyboard. A non-blocking low-battery banner appears at **20% or below**. You can also pause or end a game from the **Game** menu in the macOS menu bar.

| Action | Keyboard | Mouse / Trackpad (F8 MOUSE) | DualSense / Xbox (F8 JOYSTICK) |
|---|---|---|---|
| Start | Space, Return, or F1 | Click the picture | ✕ / A |
| Move | ← / → or A / D | Cannon follows the pointer | Left stick or D-pad |
| Fire (hold to repeat) | Space, Z, Return, J, or ↑ | Click (or Force Click) | ✕, □, R2, or R1 / A, X, RT, or RB |
| Pause / Resume | F2, Esc, or P | — | Options / Menu |

# Display, Audio & Saves

- **Display Modes:** Press **F12** (or **⌘G**) at any time to switch between **Hi-Res** (3D CG sprites, procedural nebula backdrop, three parallax star layers, HDR bloom, ACES tone mapping) and **BBC Micro** (authentic Model B MODE 2 8-colour sprites, 2-frame wing animation, pixel starbursts). The first time you play, the game starts in the BBC Micro picture; after that it starts in whichever you used last.
- **Audio:** Real-time warm chip synthesis with filtered noise, BBC Micro chiptune cues, reverb, plus DualSense adaptive trigger feedback and rumble.
- **High Scores:** Top 8 scores with initials are saved automatically to `~/Library/Application Support/Zalaga/highscores.json`.

# Credits

- **Original inspiration:** *Zalaga* (Aardvark Software, BBC Micro) and *Galaga* (1981, Namco).
- **macOS Edition:** Native Swift, AppKit, Metal, AVFoundation, GameController, and CoreHaptics build with zero external runtime dependencies.
