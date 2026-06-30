#!/usr/bin/env bash
# 인게임 픽셀아트 에셋 후처리 헬퍼 (마젠타 chroma-key → 투명 PNG → destination 복사).
#
# 사용법: higgsfield generate_image 결과 raw PNG를 RUN/<asset>/raw-sheet.png 로 저장한 뒤,
#   ./process_all.sh <asset> [RUN_DIR]
# 예: ./process_all.sh goblin /tmp/assets
# <asset> 생략 시 사용 가능한 타깃 목록 출력.
#
# 파이프라인은 합성 마젠타 시트로 end-to-end 검증됨(코너 alpha=0 / 바디 alpha=255 / 마젠타 잔류 0).
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"   # → /Users/choimarc/gghf3
PY="$REPO/.claude/skills/.venv/bin/python"
PROC="$REPO/.claude/skills/generate2dsprite/scripts/generate2dsprite.py"
RUN="${2:-$REPO/Game/scripts/gen/_raw}"   # raw-sheet.png 들이 있는 작업 루트

run() {  # run <asset> <dest_rel> <process args...>
  local asset="$1"; shift
  local dest="$1"; shift
  local indir="$RUN/$asset"
  local raw="$indir/raw-sheet.png"
  if [[ ! -f "$raw" ]]; then echo "  ! $raw 없음 — 먼저 generate_image 결과를 저장하세요"; return 1; fi
  echo "== $asset =="
  "$PY" "$PROC" process --input "$raw" --output-dir "$indir" "$@"
  cp "$indir/sheet-transparent.png" "$REPO/$dest"
  echo "  → $dest"
}

asset="${1:-}"
case "$asset" in
  cart)     run cart     Game/scripts/gen/props/cart.png   --target asset --mode single --rows 1 --cols 1 --align bottom --component-mode largest ;;
  portal)   run portal   Game/scripts/gen/props/portal.png --target asset --mode single --rows 1 --cols 1 --align bottom --component-mode largest ;;
  tree)     run tree     Game/scripts/gen/props/tree.png   --target asset --mode single --rows 1 --cols 1 --align bottom --component-mode largest ;;
  log)      run log      Game/scripts/gen/props/log.png    --target asset --mode single --rows 1 --cols 1 --align center --component-mode largest ;;
  goblin)   run goblin   Game/scripts/gen/goblin/sheet-transparent.png   --target creature --mode idle  --rows 2 --cols 2 --shared-scale --align center --component-mode largest ;;
  slime)    run slime    Game/scripts/gen/slime/sheet-transparent.png    --target creature --mode idle  --rows 2 --cols 2 --shared-scale --align center --component-mode largest ;;
  skeleton) run skeleton Game/scripts/gen/skeleton/sheet-transparent.png --target creature --mode idle  --rows 2 --cols 2 --shared-scale --align center --component-mode largest ;;
  bat)      run bat      Game/scripts/gen/bat/sheet-transparent.png      --target creature --mode hover --rows 2 --cols 2 --shared-scale --align center --component-mode largest ;;
  all)      for a in cart portal tree log goblin slime skeleton bat; do "$0" "$a" "${2:-}" || true; done ;;
  *)        echo "usage: $0 {cart|portal|tree|log|goblin|slime|skeleton|bat|all} [RUN_DIR]"
            echo "raw 시트를 RUN_DIR/<asset>/raw-sheet.png 로 저장 후 실행 (RUN_DIR 기본: Game/scripts/gen/_raw)";;
esac
