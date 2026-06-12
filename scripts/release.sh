#!/usr/bin/env bash
# Release file leases taken with claim.sh.
#
# Usage: release.sh [-s session-name] [file...]   (no files = release ALL
# leases held by the session)
set -u

SESSION="${GIT_SYNC_SESSION:-$(whoami)@$(hostname)}"
while getopts "s:" opt; do
  case $opt in
    s) SESSION="$OPTARG" ;;
    *) ;;
  esac
done
shift $((OPTIND - 1))

GIT_DIR=$(git rev-parse --git-dir 2>/dev/null) || { echo "not a git repo" >&2; exit 1; }
LEASES="$GIT_DIR/sync-leases"
[ -f "$LEASES" ] || { echo "[git-sync] no leases recorded"; exit 0; }
NOW=$(date +%s)
TMP="$LEASES.tmp.$$"

if [ $# -eq 0 ]; then
  awk -F'\t' -v now="$NOW" -v sess="$SESSION" 'NF==3 && $1+0 > now && $2 != sess' "$LEASES" > "$TMP" || true
  echo "[git-sync] released all leases held by '$SESSION'"
else
  cp "$LEASES" "$TMP"
  for f in "$@"; do
    awk -F'\t' -v sess="$SESSION" -v file="$f" '!($2==sess && $3==file)' "$TMP" > "$TMP.2" && mv "$TMP.2" "$TMP"
  done
  awk -F'\t' -v now="$NOW" 'NF==3 && $1+0 > now' "$TMP" > "$TMP.2" && mv "$TMP.2" "$TMP"
  echo "[git-sync] released $# file(s) from '$SESSION'"
fi

mv "$TMP" "$LEASES"
