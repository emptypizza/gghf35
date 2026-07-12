#!/usr/bin/env bash
# Send a built APK to a Telegram chat (DM).
#
# The Telegram Bot API `sendDocument` endpoint caps uploads at 50MB. This game's APK is
# ~100MB (dominated by the Godot engine binary, not game resources), so a file over the
# cap is delivered as a `sendMessage` with the GitHub release download link instead of the
# raw file. A file under the cap is sent directly.
#
# Secrets come from the environment or a gitignored `.telegram.env` at the repo root:
#   TELEGRAM_BOT_TOKEN   from @BotFather
#   TELEGRAM_CHAT_ID     your numeric chat id (see .telegram.env.example)
#
# Usage:
#   tools/telegram-send-apk.sh <path-to-apk> [caption]
#   tools/telegram-send-apk.sh --whoami        # list chat ids that have messaged the bot
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# Load secrets (never committed). Values already in the environment win.
if [ -f "$ROOT/.telegram.env" ]; then set -a; . "$ROOT/.telegram.env"; set +a; fi
: "${TELEGRAM_BOT_TOKEN:?set TELEGRAM_BOT_TOKEN (env or .telegram.env — see .telegram.env.example)}"
API="https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}"

# --whoami: help discover the chat id after you've messaged the bot once.
if [ "${1:-}" = "--whoami" ]; then
  echo "Chat ids that have messaged this bot (send it /start first if empty):"
  curl -sf "$API/getUpdates" \
    | grep -oE '"chat":\{"id":-?[0-9]+' | grep -oE '\-?[0-9]+' | sort -u
  exit 0
fi

APK="${1:?usage: telegram-send-apk.sh <apk> [caption]  |  --whoami}"
CAPTION="${2:-길건너용사들 (Crossy Heroes) 새 빌드}"
: "${TELEGRAM_CHAT_ID:?set TELEGRAM_CHAT_ID (env or .telegram.env — run: tools/telegram-send-apk.sh --whoami)}"
[ -f "$APK" ] || { echo "telegram-send: no such apk: $APK" >&2; exit 1; }

# Stable public download link (upload-apk.sh mirrors every build to latest.apk).
RELEASE_URL="https://github.com/emptypizzaa/gghf3/releases/download/apk-builds/latest.apk"
LIMIT=$((49 * 1024 * 1024))   # stay just under the 50MB bot upload cap

size=$(stat -f%z "$APK")
mb=$(awk "BEGIN{printf \"%.1f\", $size/1048576}")
sha=$(shasum -a 256 "$APK" | cut -c1-16)

if [ "$size" -le "$LIMIT" ]; then
  curl -sf -X POST "$API/sendDocument" \
    -F chat_id="$TELEGRAM_CHAT_ID" \
    -F document=@"$APK" \
    -F caption="${CAPTION} — ${mb}MB, sha ${sha}" >/dev/null
  echo "telegram-send: sent file $(basename "$APK") (${mb}MB) to chat ${TELEGRAM_CHAT_ID}"
else
  text="🎮 ${CAPTION}
크기 ${mb}MB — Telegram 봇 파일 전송 한도(50MB)를 넘어 다운로드 링크로 전달합니다.
sha256 ${sha}
⬇️ ${RELEASE_URL}"
  curl -sf -G "$API/sendMessage" \
    --data-urlencode chat_id="$TELEGRAM_CHAT_ID" \
    --data-urlencode text="$text" >/dev/null
  echo "telegram-send: ${mb}MB > 50MB cap — sent download link to chat ${TELEGRAM_CHAT_ID}"
fi
