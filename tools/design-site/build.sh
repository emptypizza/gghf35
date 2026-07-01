#!/usr/bin/env bash
# Build the internal design-manual static site from Game/docs/features markdown.
#
# Usage:  tools/design-site/build.sh
# Output: Game/build/design-site/  (untracked build artifact; deployed to Netlify)
#
# Sources in this directory:
#   manifest.tsv     ordered doc list: slug <TAB> group <TAB> nav title <TAB> md path
#   overview.md      hand-written overview/status section (keep its numbers current)
#   _headers         Netlify headers, copied verbatim
#   template/        page shell (head.html ends at <div class="layout">)
#
# Requires: pandoc, sips (macOS). Compatible with the stock bash 3.2.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SRC="$ROOT/tools/design-site"
OUT="$ROOT/Game/build/design-site"
PANDOC="${PANDOC:-pandoc}"
BUILD_DATE="$(date +%Y-%m-%d)"

# 1. Clean rebuild; this also purges stale Godot *.import sidecars.
rm -rf "$OUT"
mkdir -p "$OUT/assets"
touch "$ROOT/Game/build/.gdignore" # keep Godot from importing build artifacts

# 2. Site-only asset copies; the originals stay untouched.
#    mokup1.png (2.3MB) is re-encoded as JPEG for the web copy (~-82%).
sips -s format jpeg -s formatOptions 80 "$ROOT/mokup1.png" \
  --out "$OUT/assets/mokup1.jpg" >/dev/null
cp "$ROOT/Game/docs/features/260627-gilgeonneo-yongsadeul-mockup/mockup-ingame.png" "$OUT/assets/"
cp "$SRC"/diagrams/*.svg "$OUT/assets/" # pre-rendered mermaid infographics (source: wiki/*.md)
cp "$SRC/_headers" "$OUT/_headers"

# 3. Overview section, then manifest-driven doc sections + sidebar nav.
TAB="$(printf '\t')"
NAV='<div class="nt">문서</div><a href="#overview">개요 · 현황</a>'
SECTIONS="<section class=\"doc\" id=\"overview\"><h1>개요 · 현황</h1>$("$PANDOC" -f markdown -t html --wrap=none "$SRC/overview.md")</section>"
GROUP=""
while IFS="$TAB" read -r slug group title path; do
  case "$slug" in ''|'#'*) continue ;; esac
  if [ "$group" != "$GROUP" ]; then
    NAV="$NAV<div class=\"nt\">$group</div>"
    GROUP="$group"
  fi
  body="$("$PANDOC" -f markdown -t html --wrap=none --id-prefix="${slug}-" "$ROOT/$path")"
  # Sidebar sublinks from the doc's h2 headings (inline tags stripped from titles).
  subs="$(printf '%s\n' "$body" \
    | grep -o '<h2 id="[^"]*"[^>]*>.*</h2>' \
    | sed -E 's|<h2 id="([^"]*)"[^>]*>(.*)</h2>|\1'"$TAB"'\2|' \
    | sed -E 's|<[^>]+>||g' \
    | awk -F'\t' '{printf "<a class=\"sub\" href=\"#%s\">%s</a>", $1, $2}' || true)"
  NAV="$NAV<a href=\"#$slug\">$title</a>$subs"
  banner=""
  if [ "$group" = "아카이브" ]; then
    banner='<p class="notice">이 문서는 작성 시점의 핸드오프 기록(아카이브)입니다. 현재 상태는 <a href="#overview">개요 · 현황</a>을 보세요.</p>'
  fi
  SECTIONS="$SECTIONS<section class=\"doc\" id=\"$slug\">$banner$body</section>"
done < "$SRC/manifest.tsv"

# 4. Drift check: every feature doc must be listed in the manifest.
find "$ROOT/Game/docs/features" -name '*.md' | sort | while read -r md; do
  rel="${md#"$ROOT"/}"
  grep -qF "$rel" "$SRC/manifest.tsv" \
    || echo "WARN: doc missing from manifest: $rel" >&2
done

# 5. Assemble the page.
{
  cat "$SRC/template/head.html"
  printf '  <nav class="side">%s</nav>\n  <main>\n%s\n' "$NAV" "$SECTIONS"
  sed "s|{{BUILD_DATE}}|$BUILD_DATE|" "$SRC/template/foot.html"
} > "$OUT/index.html"

# Belt and braces: never ship Godot sidecars.
find "$OUT" -name '*.import' -delete

echo "OK: $OUT/index.html ($(wc -c < "$OUT/index.html") bytes)"
