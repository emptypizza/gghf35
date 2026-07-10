---
name: ship
description: "Full ship loop for the Godot game: headless selftest, fresh signed APK build, freshness+signature verification, commit, and incremental code-review findings written to a file. Use when the user asks to ship, build an APK, or run the build-verify-commit flow."
---

# Ship

Run the full build-verify-commit loop for the Godot game. Execute the steps in order from the repo root (`/Users/choimarc/gghf3`). Each step gates the next — abort the whole flow on any failure.

## Steps

1. **Selftest first.** Run the headless import, then the selftest scene. If either fails, abort the entire flow.

   ```sh
   DOTNET_ROOT=/opt/homebrew/opt/dotnet/libexec /Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path Game --import
   DOTNET_ROOT=/opt/homebrew/opt/dotnet/libexec /Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path Game res://Tests.tscn
   ```

   The selftest output must contain `ALL PASS`. Anything else is a failure.

2. **Fresh APK build.** NEVER reuse or copy an existing APK as the deliverable. First record the sha256 of every existing `.apk` in `Game/build/` (to compare freshness later) — macOS has no `sha256sum`, use:

   ```sh
   shasum -a 256 Game/build/*.apk 2>/dev/null || true
   ```

   Then run:

   ```sh
   DOTNET_ROOT=/opt/homebrew/opt/dotnet/libexec ANDROID_HOME=$HOME/Library/Android/sdk /Applications/Godot_mono.app/Contents/MacOS/Godot --headless --path Game --export-debug "Android" /Users/choimarc/gghf3/Game/build/nordic.apk
   ```

   Notes:
   - MUST use the mono editor binary. The installed Android template is 4.7.stable.mono; the non-mono binary fails with "Android build version mismatch".
   - Keep the literal `.apk` output path on the SAME first line as `--export-debug` — the auto-upload PostToolUse hook extracts the first `.apk` token from line 1 of the command.
   - Trap: if the exit code is 0 but the output path is missing, the gradle artifact is at `Game/android/build/build/outputs/apk/standard/debug/android_debug.apk` — copy it to the output path.

3. **Verify.** Run `tools/verify-apk-fresh.sh <apk>`. It must PASS: fresh mtime, sha256 differs from sibling APKs, and a valid apksigner v2 signature. If an emulator check is requested: `adb install -r` the APK, launch the app, and take a screenshot showing the game actually running in play state.

4. **Commit.** Commit the source changes with an English conventional-commit message. Push only when the user explicitly asks.

5. **Review.** Run `/code-review` at high effort. Append each verified finding to `review.md` incrementally (one finding at a time) so progress survives an interruption. Then summarize the top findings in chat.
