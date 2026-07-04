# ONIGIRL00 asset library

Graphic assets and audio imported 1:1 from the `ONIGIRL00` project
("Lightning Rider Lana", Phaser 4 prototype — git: `gitlab.com/gghf2/prjonigirl`,
canonical source `public/assets/` + `public/audio/`). 680 files, ~31 MB.

## Contents

- `enemy/` — 11 Spine skeletal enemy characters (wraith_male with elemental skins,
  boss_wolf_b (+`[cn]` variant), demonwarrior (generic RPG hero pack, 150+ animations),
  ghost_evilguard_male, lava_slime, bat_a, slime family). Includes `.psd` source art
  (Git LFS) and `.spine` editor projects.
- `onigirl/export2/` — player character, 3 facings (front/side/back).
- `ui/`, `ui/v2/` — illustrated UI (webp/png). `explo/` — bomb effect frames.
- `audio/` — 15 WAV (2 BGM + 13 SFX; several are synthesized placeholders).

## Spine runtime (all skeletal data is Spine **4.2.43**)

Played via the **spine-godot GDExtension 4.2** installed at `Game/bin/`
(build `4.2/4.6.1-stable`, loads fine in Godot 4.7 — `compatibility_minimum 4.1`;
Android/iOS/desktop/web binaries included, bundled into APK automatically).

File extensions were renamed from the Phaser convention to what the GDExtension's
resource loaders recognize (atlas-internal `.png` references are untouched):

| origin | here |
|---|---|
| `*.skel.bytes` | `*.spskel` |
| `*.atlas.txt` (and bare `.atlas`) | `*.spatlas` |
| skeleton `*.json` | `*.spjson` |

Loading (verified headless in `LogicTests.gd` — `spine-onigirl-loads`):

```gdscript
var atlas: Object = ClassDB.instantiate("SpineAtlasResource")
atlas.load_from_atlas_file("res://assets/onigirl/onigirl/export2/onigirl_front.spatlas")
var skel: Object = ClassDB.instantiate("SpineSkeletonFileResource")
skel.load_from_file("res://assets/onigirl/onigirl/export2/onigirl_front.spskel")
var data: Object = ClassDB.instantiate("SpineSkeletonDataResource")
data.set_atlas_res(atlas)
data.set_skeleton_file_res(skel)
data.update_skeleton_data()  # required; plain load("*.spatlas") leaves textures empty in headless
var sprite: Node = ClassDB.instantiate("SpineSprite")  # 2D node
sprite.set("skeleton_data_res", data)
sprite.get_animation_state().set_animation("idle", true, 0)
```

Note: `SpineSprite` is a **Node2D** — to place characters on the 3D board, render it
into a `SubViewport` and billboard the viewport texture (same pattern as the pixel
sprite sheets in `Enemy.gd`).

## ⚠ Licensing

- **Spine Runtimes License**: shipping software that embeds the Spine runtime requires
  a valid Spine editor license at integration time. Confirm the team holds one before
  any public release.
- **Asset provenance is undocumented**: the origin repo has no LICENSE/CREDITS.
  `demonwarrior` looks like a marketplace Spine pack; one UI image is ChatGPT-generated
  (`ui/v2/ChatGPT Image….png`). Verify rights before shipping these assets publicly.
- `.psd` / `.spine` / `.gif` files are source/preview material — Godot neither imports
  nor exports them (they never reach the APK).
