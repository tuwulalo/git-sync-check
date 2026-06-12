#!/usr/bin/env bash
# Claim files you are about to edit so parallel sessions route around them.
# Leases live in .git/sync-leases (one per line: expires<TAB>session<TAB>path),
# expire automatically (default 30m) and are advisory — preflight.sh shows
# them to every session before each turn.
#
# Usage: claim.sh [-s session-name] [-t ttl-seconds] file...
set -u

SESSION="${GIT_SYNC_SESSION:-$(whoami)@$(hostname)}"
TTL="${GIT_SYNC_LEASE_TTL:-1800}"
while getopts "s:t:" opt; do
  case $opt in
    s) SESSION="$OPTARG" ;;
    t) TTL="$OPTARG" ;;
    *) ;;
  esac
done
shift $((OPTIND - 1))
[ $# -ge 1 ] || { echo "usage: claim.sh [-s session] [-t ttl-seconds] file..." >&2; exit 1; }

GIT_DIR=$(git rev-parse --git-dir 2>/dev/null) || { echo "not a git repo" >&2; exit 1; }
LEASES="$GIT_DIR/sync-leases"
NOW=$(date +%s)
TMP="$LEASES.tmp.$$"
touch "$LEASES"

# keep only unexpired leases
awk -F'\t' -v now="$NOW" 'NF==3 && $1+0 > now' "$LEASES" > "$TMP" || true

for f in "$@"; do
  # replace our own previous lease on the same path
  awk -F'\t' -v sess="$SESSION" -v file="$f" '!($2==sess && $3==file)' "$TMP" > "$TMP.2" && mv "$TMP.2" "$TMP"
  printf '%s\t%s\t%s\n' "$((NOW + TTL))" "$SESSION" "$f" >> "$TMP"
done

mv "$TMP" "$LEASES"
echo "[git-sync] leased $# file(s) to '$SESSION' for $((TTL / 60))m"
