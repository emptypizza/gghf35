# Nordic — Grail Escort (Godot prototype)

A real-time grid escort game. A sword-wielding warrior protects an auto-advancing
sacred grail across a 4-directional grid board. Engine: **Godot (GDScript), 3D** (Godot 4.7).

Official title: **"길건너용사들"** (English: **"Crossy Heroes"**), subtitle
**"메그러스스토리"** (**"Magrous Story"**). "Nordic / Grail Escort" is the internal
codename only — use the official title in all player-facing text.

## Project layout

- The repo root holds meta/config (this file, shared tooling).
- **The Godot project lives in `Game/`** — `Game/project.godot`, the scene files at the
  `Game/` root (`Title.tscn`, `StageSelect.tscn`, `Main.tscn`, `Tests.tscn`), and
  `Game/scripts/`. Treat `Game/` as the Godot project root; open that folder in the editor.

## Docs policy (OVERRIDES the global vault policy)

- Planning / design / feature docs live **in the repo, NOT in the Obsidian vault**.
- Path: **`Game/docs/features/YYMMDD-title/`** — one folder per feature
  (e.g. `Game/docs/features/260614-grail-escort-prototype/`).
- Rationale: this is a shared, multi-contributor project — docs must travel with the
  code so every collaborator sees them in the repo, not in a personal vault.

## Collaboration

- Multiple people work on this repo. Keep design, plans, and code self-contained here.
- External-facing text (README, CLAUDE, CHANGELOG, commits, PRs, code comments) in English;
  planning/design docs may be in Korean to match the team.

## Build & verification discipline

- **Fresh builds only.** After any APK/web export, verify the artifact is a fresh build:
  new mtime and a sha256 that differs from prior artifacts. Never present a copy of an
  existing file as a new build. For APKs run `tools/verify-apk-fresh.sh <apk>`
  (freshness + anti-copy + signature check).
- **Verify in the running game.** Visual verification (screenshots, emulator checks) must
  capture the game actually running in play state — not an editor view or a stale frame.
  Clear stale console/log errors before capturing evidence.
- **Long outputs go to files.** Write long analyses and code-review findings to a file
  incrementally (e.g. `review.md`) as they are produced, so a session interruption never
  loses the whole pass; keep chat summaries short.
- **Model claims.** Never assert which AI model is serving based on local config alone —
  verify empirically. `/model` can only be run by the user, never by Claude.
