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

# Drift gate: levels.html hard-codes game-rule constants (COLS/ROWS, RIVER_BANDS/
# PATH_ROWS, BRIDGE_HALF) that must mirror the GDScript source of truth. Extract
# the values from GridUtil.gd/LaneConfig.gd, rebuild the exact JS lines levels.html
# is expected to contain, and fail the build on any mismatch. To re-sync after a
# game-rule change: edit the "게임 규칙 상수" block at the top of levels.html's
# <script> to the values printed in the error, then re-run this script.
GRID_GD="$ROOT/Game/scripts/GridUtil.gd"
LANE_GD="$ROOT/Game/scripts/LaneConfig.gd"
LV_HTML="$SRC/levels.html"
GD_COLS="$(sed -n 's/^const COLS := \([0-9][0-9]*\).*/\1/p' "$GRID_GD")"
GD_ROWS="$(sed -n 's/^const ROWS := \([0-9][0-9]*\).*/\1/p' "$GRID_GD")"
GD_BRIDGE_HALF="$(sed -n 's/^const BRIDGE_HALF := \([0-9][0-9]*\).*/\1/p' "$LANE_GD")"
gd_vec_pairs() { # print "a b" per Vector2i(a, b) on the named const's line
  grep "^const $1 :=" "$2" | grep -o 'Vector2i([0-9][0-9]*, [0-9][0-9]*)' \
    | sed 's/Vector2i(\([0-9]*\), \([0-9]*\))/\1 \2/'
}
GD_RIVER_JS="$(gd_vec_pairs RIVER_BANDS "$LANE_GD" \
  | awk '{o=o (o?",":"") "["$1","$2"]"} END{if(o)print "["o"]"}')"
GD_PATH_ROWS_JS="$(gd_vec_pairs PATH_BANDS "$LANE_GD" \
  | awk '{for(i=$1;i<=$2;i++)o=o (o?",":"") i} END{if(o)print "["o"]"}')"
[ -n "$GD_COLS" ] && [ -n "$GD_ROWS" ] && [ -n "$GD_BRIDGE_HALF" ] \
  && [ -n "$GD_RIVER_JS" ] && [ -n "$GD_PATH_ROWS_JS" ] || {
  echo "ERROR: levels.html game-rule constants drift gate: failed to extract" \
       "constants from GridUtil.gd/LaneConfig.gd (GDScript format changed?)" >&2
  exit 1
}
DRIFT=0
expect_js() { # $1 = exact JS text levels.html must contain
  grep -qF "$1" "$LV_HTML" || {
    echo "ERROR: levels.html game-rule constants drift — expected '$1' (derived" \
         "from Game/scripts). Re-sync the constants block in levels.html." >&2
    DRIFT=1
  }
}
expect_js "const COLS=$GD_COLS, ROWS=$GD_ROWS;"
expect_js "const RIVER_BANDS=$GD_RIVER_JS, PATH_ROWS=$GD_PATH_ROWS_JS;"
expect_js "const BRIDGE_CENTER=Math.floor(COLS/2), BRIDGE_HALF=$GD_BRIDGE_HALF;"
[ "$DRIFT" -eq 0 ] || exit 1

# Level design tool: static editor page + the live level data it edits.
# levels.html fetches ./levels.json at load, so ship the current game data with the site.
# The OUTPUT copy additionally gets Game/levels/levels.json spliced between the
# __DEFAULT_DATA_START/END__ markers so the built-in fallback matches the game.
# The source levels.html keeps its own valid literal (works via file://) and is
# never modified — the build stays idempotent.
if command -v python3 >/dev/null 2>&1; then
  python3 -m json.tool "$ROOT/Game/levels/levels.json" >/dev/null || {
    echo "ERROR: Game/levels/levels.json is not valid JSON; refusing to splice" >&2
    exit 1
  }
fi
awk -v jsonfile="$ROOT/Game/levels/levels.json" '
  /__DEFAULT_DATA_START__/ { print
    while ((getline l < jsonfile) > 0) print l
    close(jsonfile); skip = 1; next }
  /__DEFAULT_DATA_END__/ { skip = 0 }
  skip { next }
  { print }
' "$SRC/levels.html" > "$OUT/levels.html"
MARKS="$(grep -c '__DEFAULT_DATA_' "$OUT/levels.html" || true)"
[ -s "$OUT/levels.html" ] && [ "$MARKS" -eq 2 ] && grep -qF '"levels"' "$OUT/levels.html" || {
  echo "ERROR: DEFAULT_DATA splice failed in $OUT/levels.html (markers=$MARKS)" >&2
  exit 1
}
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
