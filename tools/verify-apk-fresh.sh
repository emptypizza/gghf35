#!/usr/bin/env bash
# verify-apk-fresh.sh — verify an APK is a fresh, unique, signed build.
#
# Usage: verify-apk-fresh.sh [--wait N] <apk> [max-age-minutes]
#   --wait N          (must be FIRST arg) poll up to N seconds for the file to
#                     exist and its size to be stable for 5 consecutive seconds
#                     before verifying (for async/background builds).
#   max-age-minutes   maximum allowed mtime age (default 15).
#
# Checks (each failure prints "APK-VERIFY FAIL: <reason>" to stderr, exit 2):
#   1) file exists
#   2) mtime age <= max-age-minutes (stale build detection)
#   3) anti-copy: sha256 differs from every OTHER *.apk in the same directory
#   4) signature: apksigner verify (skipped with a WARN if apksigner absent)
#
# On success prints one line:
#   APK-VERIFY PASS: <path> (<size>, sha256 <16 chars>…, age <N>min, signed|unsigned-check-skipped)
#
# Targets macOS/BSD userland (stat -f, shasum) and bash 3.2.

set -u

fail() {
    echo "APK-VERIFY FAIL: $1" >&2
    exit 2
}

usage() {
    echo "Usage: $(basename "$0") [--wait N] <apk> [max-age-minutes]" >&2
    exit 2
}

# --- argument parsing -------------------------------------------------------

WAIT_SECS=0
if [ "${1:-}" = "--wait" ]; then
    [ "$#" -ge 2 ] || usage
    WAIT_SECS="$2"
    case "$WAIT_SECS" in
        ''|*[!0-9]*) fail "--wait requires a non-negative integer, got '$WAIT_SECS'" ;;
    esac
    shift 2
fi

[ "$#" -ge 1 ] || usage
APK="$1"
MAX_AGE_MIN="${2:-15}"
case "$MAX_AGE_MIN" in
    ''|*[!0-9]*) fail "max-age-minutes must be a non-negative integer, got '$MAX_AGE_MIN'" ;;
esac

# --- optional wait: file exists + size stable for 5 consecutive seconds ------

if [ "$WAIT_SECS" -gt 0 ]; then
    elapsed=0
    stable=0
    last_size="-1"
    while :; do
        if [ -f "$APK" ]; then
            size="$(stat -f %z "$APK" 2>/dev/null || echo -1)"
            if [ "$size" = "$last_size" ] && [ "$size" != "-1" ]; then
                stable=$((stable + 1))
            else
                stable=0
            fi
            last_size="$size"
            [ "$stable" -ge 5 ] && break
        else
            stable=0
            last_size="-1"
        fi
        [ "$elapsed" -ge "$WAIT_SECS" ] && break
        sleep 1
        elapsed=$((elapsed + 1))
    done
    if [ "$stable" -lt 5 ]; then
        echo "APK-VERIFY WARN: --wait timed out after ${WAIT_SECS}s without a stable file; verifying anyway" >&2
    fi
fi

# --- check 1: file exists -----------------------------------------------------

[ -f "$APK" ] || fail "file not found: $APK"

# --- check 2: mtime age -------------------------------------------------------

now="$(date +%s)"
mtime="$(stat -f %m "$APK" 2>/dev/null)"
[ -n "$mtime" ] || fail "cannot stat mtime of: $APK"
age_sec=$((now - mtime))
[ "$age_sec" -lt 0 ] && age_sec=0
age_min=$((age_sec / 60))
if [ "$age_sec" -gt $((10#$MAX_AGE_MIN * 60)) ]; then
    fail "stale build: $APK is ${age_min}min old (max ${MAX_AGE_MIN}min) — rebuild before verifying"
fi

# --- check 3: anti-copy (sha256 must differ from every sibling *.apk) --------

sha="$(shasum -a 256 "$APK" | awk '{print $1}')"
[ -n "$sha" ] || fail "sha256 computation failed for: $APK"

apk_dir="$(dirname "$APK")"
apk_base="$(basename "$APK")"
for sibling in "$apk_dir"/*.apk; do
    [ -e "$sibling" ] || continue          # glob matched nothing
    # Skip only the target's own path (same dir, same basename). Comparing by
    # path instead of inode (-ef) keeps hardlinked duplicates subject to the
    # anti-copy check.
    [ "$(basename "$sibling")" = "$apk_base" ] && continue
    sib_sha="$(shasum -a 256 "$sibling" | awk '{print $1}')"
    [ -n "$sib_sha" ] || fail "sha256 computation failed for sibling: $sibling"
    if [ "$sib_sha" = "$sha" ]; then
        fail "byte-identical sibling: $sibling has the same sha256 — looks like a copy passed off as a fresh build"
    fi
done

# --- check 4: signature via apksigner (skip with WARN if absent) --------------

apksigner=""
for cand in "$HOME/Library/Android/sdk/build-tools"/*/apksigner; do
    [ -f "$cand" ] && [ -x "$cand" ] && apksigner="$cand"  # glob is sorted; keep the last match
done

signed_status="unsigned-check-skipped"
if [ -n "$apksigner" ]; then
    sig_out="$("$apksigner" verify "$APK" 2>&1)" || fail "signature verification failed: $sig_out"
    signed_status="signed"
else
    echo "APK-VERIFY WARN: apksigner not found, skipping signature check" >&2
fi

# --- success ------------------------------------------------------------------

bytes="$(stat -f %z "$APK")"
human_size="$(awk -v b="$bytes" 'BEGIN {
    split("B KB MB GB TB", u, " ")
    i = 1
    while (b >= 1024 && i < 5) { b /= 1024; i++ }
    if (i == 1) printf "%d%s", b, u[i]
    else        printf "%.1f%s", b, u[i]
}')"

printf 'APK-VERIFY PASS: %s (%s, sha256 %s…, age %smin, %s)\n' \
    "$APK" "$human_size" "${sha:0:16}" "$age_min" "$signed_status"
