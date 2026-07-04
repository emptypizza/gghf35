# 길건너용사들 (Crossy Heroes) — Magrous Story

> A real-time grid **escort** game built in **Godot 4.7 (GDScript, 3D)**.
> A sword-wielding warrior guards an auto-advancing sacred grail-cart across a
> lane-based board — dodge rivers, ride logs, body-check beasts, and reach the
> glowing portal. Official title **"길건너용사들"** (English: **"Crossy Heroes"**),
> subtitle **"메그러스스토리"** (**"Magrous Story"** — also the Android app label).
> *Nordic / Grail Escort* is the internal codename.

![In-game mockup](mokup1.png)

---

## What is this

Crossy Heroes (codename Nordic) reimplements the escort core loop of the original *Galapagos: Escort Mission*
(`game00nordic`) — but rebuilt from C# into **GDScript** and reframed as a
Crossy-Road-style lane crawler. The grail no longer waits for you: it rolls
forward on its own like a cart, and your job is to keep it alive long enough to
reach the goal.

- **Engine:** Godot 4.7, GDScript, 3D (orthographic top-down-ish chase camera)
- **Target:** mobile portrait `1080×1920` (also runs windowed on desktop)
- **Status:** playable prototype — single stage, real-time, no turn waiting

## Gameplay

- A **grail-cart** auto-advances at a steady pace toward the top of the board.
- You play the **warrior**, hopping one tile at a time in 4 directions to
  intercept beasts before they reach the cart.
- **Clear:** the cart reaches the glowing **portal** on the final row.
- **Game over:** the grail's HP hits 0.
- **Score** = rows advanced · **Best** = session high · **Coins** = enemies slain.

### Board & lanes

The board is **19 × 30** tiles, laid out in deterministic **lane bands** (no RNG,
so headless tests and replays stay stable):

| Lane | Behaviour |
|---|---|
| **Grass** | Safe ground. Start zone and the area around the portal are always grass. |
| **River** | Deadly water. Cross on the central **log bridge**, or hop onto a drifting **log** (Frogger-style). Step into open water off the bridge → **drown**, splash back to the nearest safe row (no HP loss). |
| **Path** | Sunken dirt road — cosmetic lane variety. |

Logs drift left/right at per-lane speeds; ride them across, but don't let one
carry you off the edge.

### Combat

- **Enemy ↔ grail:** on contact the grail takes 1 damage (1s invulnerability +
  blink); the attacker is destroyed. While the grail is invulnerable, hits are
  ignored and the enemy is knocked back instead.
- **Enemy ↔ warrior:** body-checking a non-stunned enemy deals 1 damage. Both
  sides take a **symmetric 1-tile knockback**; the enemy is also stunned ~0.5s.
- Enemies chase on a strict grid (Pac-Man-ghost style) — **continuous slide,
  right-angle turns only, never diagonal.** Mobs have 1 HP; stronger foes are
  bigger, slower, and take 2–3 hits.

### Heroes

Three selectable heroes — **Rabbi (Warrior) / Sohee (Healer) / Aaron (Wizard)** —
swappable live from the HUD cards. Active hero and levels persist across sessions.

## Controls

| Platform | Input |
|---|---|
| **Desktop** | WASD / arrow keys — each press = one tile hop (hold to repeat). |
| **Mobile** | Swipe / drag on the HUD — short drag = tap = move forward, longer drag = move in that direction. |

> The chase camera looks toward `+z`, so screen-left/right are mapped to feel
> natural (A/◀ = screen left) regardless of world-axis orientation.

## Screen flow

`Title` → `Stage Select` → `Play` → result panel (`ARRIVED!` / `MISSION FAILED`)
with **Retry** (same run) or **Stage Select**. Menus are built in code at
`_ready()` — scenes don't store UI children.

## Project layout

```
.
├── CLAUDE.md                  # contributor/agent instructions
├── README.md                  # you are here
└── Game/                      # ← the Godot project root (open this folder)
    ├── project.godot          # main scene: res://Title.tscn
    ├── Title.tscn / StageSelect.tscn / Main.tscn / Tests.tscn
    ├── audio/                 # SFX + (muted) BGM WAVs
    ├── docs/features/         # design & plan docs (single source of truth)
    └── scripts/
        ├── GameManager.gd     # game state, spawning, water checks, score/HP
        ├── GridUtil.gd · LaneConfig.gd · Board.gd   # grid, lanes, tiles, props
        ├── Player.gd · Enemy.gd · Grail.gd · Log.gd # actors
        ├── CharacterMesh.gd · MoveGuide.gd          # visuals & ground shadows
        ├── Hud.gd · MenuUI.gd · HeroRoster.gd       # UI
        ├── Save/StageState/Audio/WindowFit (autoloads)
        ├── shaders/water.gdshader                   # flowing-river spatial shader
        └── LogicTests.gd                            # headless self-tests
```

**Autoloads (order matters):** `SaveManager` → `StageState` → `AudioManager` → `WindowFit`.

## Getting started

### Requirements

- **Godot 4.7** (stable) — GDScript only, no .NET/Mono needed to run or test.
- **Git LFS** — `.glb` voxel meshes and `.png` sprites under `Game/scripts/` are
  tracked via LFS. Run `git lfs install` before cloning so assets fetch correctly.

### Run in the editor

1. Open Godot 4.7 and import the **`Game/`** folder (not the repo root).
2. Press **Play** — the main scene is `res://Title.tscn`.

### Run the test suite (headless)

```bash
godot --headless --path Game res://Tests.tscn
```

Expect **45/45 PASS** ending in `[selftest] ALL PASS`. The suite covers grid
math, lane/river/log logic, sprite loading, the water shader, the move guide,
hero roster, board determinism, and HUD cards.

### Android build

Export uses the Android preset in `export_presets.cfg` (app label
**"Magrous Story"**, package `org.godotengine.nordic`). The signed APK lands at
`Game/build/nordic.apk`. Build artifacts (`/Game/android/`, `/Game/build/`,
`*.apk`) are git-ignored.

## Rendering notes

- **Lighting:** procedural midday sky + warm sun + Filmic tonemap, tuned to a
  natural afternoon tone (post-2026-06-28 pass) with a cool fill light so shaded
  sides don't crush to black.
- **Shadows:** sun shadows + SSAO are gated to the **forward+** renderer. On
  phones (`gl_compatibility`) directional shadows aren't drawn anyway, so every
  actor also gets a **silhouette / blob ground shadow** drawn manually — these
  render identically on desktop, mobile, and headless.
- **Billboard layering (Crossy-Road):** the warrior and river logs render in the
  blend queue with an explicit draw order (`CharacterMesh.PRIORITY_*`), so the hero
  always draws *above* the log he rides. Everything that should occlude the hero by
  real depth — trees, cart, portal, and enemy sprites — writes depth
  (`ALPHA_CUT_OPAQUE_PREPASS`), so a nearer enemy still correctly covers him.
- **Frame pacing:** `Engine.max_fps = 60` + vsync across platforms; battle FX
  meshes/materials are built once and reused to avoid mid-combat allocation spikes.

## Docs & design

Planning and design docs live **in the repo**, not in any personal vault:
`Game/docs/features/YYMMDD-title/`. The **single source of truth** is
[`Game/docs/features/260614-grail-escort-prototype/design.md`](Game/docs/features/260614-grail-escort-prototype/design.md) —
read it before starting work, and keep it in sync when behaviour or structure changes.

## Contributing

This is a shared, multi-contributor repo. Keep design, plans, and code
self-contained here so collaborators see everything in the repository.

- External-facing text (README, CLAUDE, commits, PRs, code comments): **English**.
- Planning/design docs may be in **Korean** to match the team.

## Credits

Escort core loop adapted from *Galapagos: Escort Mission* (`game00nordic`),
rebuilt in Godot/GDScript with a Crossy-Road-inspired lane presentation.
