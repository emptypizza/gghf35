#!/usr/bin/env bash
# Upload a locally exported APK to the rolling "apk-builds" GitHub Release.
#
# Usage:  tools/upload-apk.sh <path-to-apk>
# Called automatically by a local Claude Code PostToolUse hook after any
# Godot `--export-debug` run; safe to run by hand too.
#
# Uploads two assets per build (both --clobber):
#   <name>-<YYYYMMDD-HHMM>-<shortsha>.apk   build history
#   latest.apk                              always the newest upload
set -euo pipefail

REPO="emptypizzaa/gghf3"
TAG="apk-builds"
APK="${1:?usage: upload-apk.sh <path-to-apk>}"

# The hook passes whatever path appeared in the export command, which is
# usually relative to the Godot project dir (e.g. "build/sada.apk" with
# --path Game). Resolve against the repo root and Game/ before giving up.
if [ ! -f "$APK" ] && [ "${APK#/}" = "$APK" ]; then
  root="$(cd "$(dirname "$0")/.." && pwd)"
  for cand in "$root/$APK" "$root/Game/$APK"; do
    if [ -f "$cand" ]; then APK="$cand"; break; fi
  done
fi

# The hook may fire while a backgrounded export is still writing (or before it
# starts overwriting a stale file). If the APK's mtime is old, wait up to 15min
# for a fresh write, then wait until the file size is stable for 5s.
start=$(date +%s)
while :; do
  if [ -f "$APK" ] && [ $(( $(date +%s) - $(stat -f%m "$APK") )) -le 300 ]; then
    break
  fi
  if [ $(( $(date +%s) - start )) -ge 900 ]; then
    echo "upload-apk: timed out waiting for a fresh $APK" >&2
    exit 1
  fi
  sleep 10
done
last=-1
while :; do
  size=$(stat -f%z "$APK")
  [ "$size" -gt 0 ] && [ "$size" = "$last" ] && break
  last="$size"
  sleep 5
done

# Rolling release; create once. --latest=false keeps real releases (if any) on top.
if ! gh release view "$TAG" -R "$REPO" >/dev/null 2>&1; then
  gh release create "$TAG" -R "$REPO" --title "APK builds (auto-upload)" --latest=false \
    --notes "Debug APKs auto-uploaded from local Godot exports (tools/upload-apk.sh). latest.apk always mirrors the newest upload."
fi

base="$(basename "$APK" .apk)"
sha="$(git -C "$(cd "$(dirname "$0")/.." && pwd)" rev-parse --short HEAD 2>/dev/null || echo nogit)"
stamp="$(date +%Y%m%d-%H%M)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cp "$APK" "$tmp/${base}-${stamp}-${sha}.apk"
cp "$APK" "$tmp/latest.apk"
gh release upload "$TAG" -R "$REPO" "$tmp/${base}-${stamp}-${sha}.apk" "$tmp/latest.apk" --clobber
echo "upload-apk: uploaded ${base}-${stamp}-${sha}.apk (+latest.apk) -> https://github.com/$REPO/releases/tag/$TAG"
