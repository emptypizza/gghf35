#!/usr/bin/env bash
# Build the internal design-manual static site from Game/docs/features markdown.
#
# Usage:  tools/design-site/build.sh
# Output: Game/build/design-site/  (untracked build artifact; deployed to Netlify)
#
# Sources in this directory:
#   manifest.tsv     ordered doc list: slug <TAB> group <TAB> nav title <TAB> md path
#                    (includes wiki/*.md summary pages; their ```mermaid blocks are
#                    swapped for the pre-rendered diagrams/*.svg — see svgs_for_slug)
#   overview.md      hand-written overview/status section (keep its numbers current)
#   diagrams/*.svg   pre-rendered mermaid (source: wiki/*.md; re-render on change:
#                    npx -y @mermaid-js/mermaid-cli -i block.mmd -o diagrams/X.svg -t dark -b transparent)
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

# Level design tool: static editor page + the live level data it edits.
# levels.html fetches ./levels.json at load, so ship the current game data with the site.
cp "$SRC/levels.html" "$OUT/levels.html"
cp "$ROOT/Game/levels/levels.json" "$OUT/levels.json"

# Wiki summary pages embed mermaid diagrams; the site ships them as the
# pre-rendered SVGs above. One SVG per ```mermaid block, in document order.
svgs_for_slug() {
  case "$1" in
    wiki-design)     echo "core-loop.svg board-lanes.svg" ;;
    wiki-arch)       echo "architecture.svg signals.svg" ;;
    wiki-milestones) echo "timeline.svg" ;;
    wiki-backlog)    echo "backlog-quadrant.svg" ;;
    *)               echo "" ;;
  esac
}

# 3. Overview section, then manifest-driven doc sections + sidebar nav.
TAB="$(printf '\t')"

# Cross-doc links: any href pointing at a manifest'd markdown file becomes that
# doc's section anchor, so docs link within the single page instead of 404ing.
LINKSED=""
while IFS="$TAB" read -r slug group title path; do
  case "$slug" in ''|'#'*) continue ;; esac
  suffix="$(basename "$(dirname "$path")")/$(basename "$path")"
  LINKSED="$LINKSED -e s|href=\"[^\"]*${suffix}\"|href=\"#${slug}\"|g"
  case "$path" in wiki/*) # wiki pages link to siblings by bare filename
    LINKSED="$LINKSED -e s|href=\"$(basename "$path")\"|href=\"#${slug}\"|g" ;;
  esac
done < "$SRC/manifest.tsv"
LINKSED="$LINKSED -e s|href=\"[^\"]*Home\.md\"|href=\"#overview\"|g" # merged into overview

NAV='<div class="nt">도구</div><a href="levels.html">레벨 에디터 ↗</a>'
NAV="$NAV"'<div class="nt">문서</div><a href="#overview">개요 · 현황</a>'
SECTIONS="<section class=\"doc\" id=\"overview\"><h1>개요 · 현황</h1>$("$PANDOC" -f markdown -t html --wrap=none "$SRC/overview.md")</section>"
GROUP=""
while IFS="$TAB" read -r slug group title path; do
  case "$slug" in ''|'#'*) continue ;; esac
  if [ "$group" != "$GROUP" ]; then
    NAV="$NAV<div class=\"nt\">$group</div>"
    GROUP="$group"
  fi
  src_md="$ROOT/$path"
  svgs="$(svgs_for_slug "$slug")"
  if [ -n "$svgs" ]; then
    tmp_md="$(mktemp -t design-site-doc)"
    awk -v svgs="$svgs" '
      BEGIN { n = split(svgs, S, " ") }
      /^```mermaid/ { inm = 1; i++
        if (i <= n) printf "<img src=\"assets/%s\" alt=\"인포그래픽 다이어그램\" style=\"width:100%%;height:auto\">\n", S[i]
        next }
      inm && /^```/ { inm = 0; next }
      inm { next }
      { print }
      END { if (i != n) {
        printf "ERROR: %s: %d mermaid block(s) but %d mapped SVG(s)\n", FILENAME, i, n > "/dev/stderr"
        exit 1 } }
    ' "$src_md" > "$tmp_md"
    src_md="$tmp_md"
  fi
  body="$("$PANDOC" -f markdown -t html --wrap=none --id-prefix="${slug}-" "$src_md" | sed $LINKSED)"
  [ -n "$svgs" ] && rm -f "$tmp_md"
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

# 4. Drift check: every feature doc and wiki page must be listed in the manifest.
#    (wiki/Home.md is exempt: its content is merged into the overview section.)
find "$ROOT/Game/docs/features" "$ROOT/wiki" -name '*.md' | sort | while read -r md; do
  rel="${md#"$ROOT"/}"
  [ "$rel" = "wiki/Home.md" ] && continue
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
