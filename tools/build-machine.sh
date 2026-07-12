#!/usr/bin/env bash
# 빌드 머신 — 한 커맨드로 "커밋 → 신선 APK 빌드 → 검증 → 릴리스 업로드 → Telegram DM 전송".
#
# 단계:
#   1. 셀프테스트 게이트 (non-mono godot, res://Tests.tscn → ALL PASS 아니면 중단)
#   2. 커밋 (Game/·tools/ 변경분만 스테이징 → 루트 잡파일 제외; 변경 없으면 건너뜀)
#   3. 신선 APK 빌드 (mono `--export-release` "Android", 디버그 키스토어로 서명, 리소스 정리 반영)
#      - 엔진 바이너리(~68MB)가 용량 대부분이라 리소스 정리로는 50MB 아래로 못 내림(설계상 한계)
#   4. 신선도·안티카피·서명 검증 (tools/verify-apk-fresh.sh)
#   5. GitHub 릴리스 업로드 (tools/upload-apk.sh → latest.apk 고정 URL 갱신)
#   6. Telegram DM 전송 (tools/telegram-send-apk.sh → 50MB 초과라 다운로드 링크로 전달)
#
# Usage: tools/build-machine.sh ["commit message"] [apk-basename]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
MSG="${1:-chore(build): build-machine commit}"
BASENAME="${2:-gghf-$(date +%Y%m%d-%H%M)}"
APK="$ROOT/Game/build/${BASENAME}.apk"

GODOT="/opt/homebrew/bin/godot"                                  # non-mono: 셀프테스트용
MONO="/Applications/Godot_mono.app/Contents/MacOS/Godot"         # mono: Android export용
export DOTNET_ROOT="${DOTNET_ROOT:-/opt/homebrew/opt/dotnet/libexec}"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
# release 서명: 디버그 키스토어 재사용(사이드로드용). env로 덮어쓸 수 있음.
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-$HOME/.android/debug.keystore}"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="${GODOT_ANDROID_KEYSTORE_RELEASE_USER:-androiddebugkey}"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-android}"

say() { printf '\n=== [build-machine] %s ===\n' "$1"; }

say "1/6 selftest gate"
# grep the whole stream (not `tail -1`): Godot can emit trailing shutdown/warning lines to
# stderr after the pass banner, which would otherwise be the last line and false-fail the gate.
if ! "$GODOT" --headless --path Game res://Tests.tscn 2>&1 | tee /tmp/bm_selftest.log | grep -q "\[selftest\] ALL PASS"; then
  echo "build-machine: selftest FAILED — aborting (see /tmp/bm_selftest.log)" >&2
  exit 1
fi

say "2/6 commit (Game/ + tools/ only)"
git add -A -- Game tools
if git diff --cached --quiet; then
  echo "build-machine: no staged changes under Game/ or tools/ — skipping commit"
else
  git commit -m "$MSG" -m "Co-Authored-By: Claude Mythos 5 <noreply@anthropic.com>" >/dev/null
  echo "build-machine: committed $(git rev-parse --short HEAD)"
fi

say "3/6 fresh APK build (mono --export-release)"
"$MONO" --headless --path Game --import >/dev/null 2>&1 || true
"$MONO" --headless --path Game --export-release "Android" "$APK" 2>&1 | grep -viE "EditorSettings not instantiated" | tail -4
[ -f "$APK" ] || { echo "build-machine: export produced no $APK" >&2; exit 1; }

say "4/6 freshness + signature verify"
bash tools/verify-apk-fresh.sh "$APK"

say "5/6 upload to GitHub release"
tools/upload-apk.sh "$APK"

say "6/6 Telegram DM"
if [ -f "$ROOT/.telegram.env" ] || [ -n "${TELEGRAM_BOT_TOKEN:-}" ]; then
  tools/telegram-send-apk.sh "$APK" "길건너용사들 새 빌드 ($(git rev-parse --short HEAD))"
else
  echo "build-machine: .telegram.env 없음 → Telegram 전송 건너뜀."
  echo "  .telegram.env.example를 복사해 토큰/chat_id를 채우면 다음 실행부터 자동 전송됩니다."
fi

say "done: $APK"
