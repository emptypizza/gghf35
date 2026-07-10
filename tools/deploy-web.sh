#!/usr/bin/env bash
# Export the Web (HTML5) build and deploy it to Netlify.
#
# Usage:  tools/deploy-web.sh            # export + prod deploy
#         tools/deploy-web.sh --draft    # export + draft deploy (preview URL)
#
# Site: https://magrous-story.netlify.app (team "starofdark", manual deploys only —
# no git link, so the repo-root netlify.toml that pins the design-site publish dir
# never interferes). Deploy runs from inside build/web for the same reason.
#
# Uses the non-mono Godot (mono has no web export templates) and --export-release,
# so the --export-debug APK-upload hook never fires.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="/opt/homebrew/bin/godot"
SITE_ID="06539568-b907-481c-8532-780e48acb681"   # magrous-story
OUT="$ROOT/Game/build/web"

# Validate arguments before exporting/deploying: exactly zero args (prod deploy)
# or the single literal --draft (preview). Anything else — a typo like --dratf or
# a bare "draft" — must fail here rather than silently deploy to production.
PROD_FLAG="--prod"
if [ "$#" -eq 1 ] && [ "$1" = "--draft" ]; then
  PROD_FLAG=""
elif [ "$#" -ne 0 ]; then
  echo "usage: tools/deploy-web.sh [--draft]" >&2
  exit 1
fi

# 1) Clean export — an emptied dir guarantees no stale files ride along.
rm -rf "$OUT"
mkdir -p "$OUT"
"$GODOT" --headless --path "$ROOT/Game" --export-release "Web" build/web/index.html

# 2) Sanity check (dlink layout: index.wasm is the stub, index.side.wasm the engine).
for f in index.html index.js index.wasm index.side.wasm index.pck; do
  [ -s "$OUT/$f" ] || { echo "deploy-web: missing $f — export failed?" >&2; exit 1; }
done

# 3) Keep the prototype out of search engines.
printf '/*\n  X-Robots-Tag: noindex\n' > "$OUT/_headers"

# 4) Deploy from inside build/web — fully isolated from the repo-root netlify.toml.
( cd "$OUT" && netlify deploy $PROD_FLAG --dir . --site "$SITE_ID" )
