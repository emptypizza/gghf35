# Nordic — Grail Escort (Godot prototype)

A real-time grid escort game. A sword-wielding warrior protects an auto-advancing
sacred grail across a 4-directional grid board. Engine: **Godot (GDScript), 3D** (Godot 4.7).

Official title: **"길건너용사들"** (English: **"Crossy Heroes"**), subtitle
**"메그러스스토리"** (**"Magrous Story"**). "Nordic / Grail Escort" is the internal
codename only — use the official title in all player-facing text.

## Project layout

- **The Godot project lives in `Game/`** — treat it as the Godot project root and open
  that folder in the editor. The repo root holds meta/config (this file, shared tooling).
- Docs policy (location, language, sync rules): see `.claude/rules/docs.md`.

## Collaboration

- Multiple people work on this repo. Keep design, plans, and code self-contained here.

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
