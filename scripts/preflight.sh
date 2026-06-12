#!/usr/bin/env bash
# git-sync pre-flight for Claude Code UserPromptSubmit hooks (POSIX).
# Prints a compact repo status that the harness injects into model context.
# Throttles `git fetch` to once per 60s so prompts stay fast.
#
# Usage: preflight.sh [repo-path]   (defaults to current directory)
set -u

REPO="${1:-$(pwd)}"
git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1 || exit 0

GIT_DIR=$(git -C "$REPO" rev-parse --git-dir 2>/dev/null)
case "$GIT_DIR" in
  /*|[A-Za-z]:*) FETCH_HEAD="$GIT_DIR/FETCH_HEAD" ;;
  *)             FETCH_HEAD="$REPO/$GIT_DIR/FETCH_HEAD" ;;
esac

NOW=$(date +%s)
DO_FETCH=1
if [ -f "$FETCH_HEAD" ]; then
  MTIME=$(date -r "$FETCH_HEAD" +%s 2>/dev/null || stat -c %Y "$FETCH_HEAD" 2>/dev/null || echo 0)
  AGE=$((NOW - MTIME))
  [ "$AGE" -lt 60 ] && DO_FETCH=0
fi
[ "$DO_FETCH" -eq 1 ] && git -C "$REPO" fetch origin --quiet 2>/dev/null

BRANCH=$(git -C "$REPO" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's|^origin/||')
[ -z "$BRANCH" ] && BRANCH=main

# --ignore-submodules=none so a dirty submodule working tree shows up too
STATUS=$(git -C "$REPO" status --short --ignore-submodules=none 2>/dev/null)
COUNTS=$(git -C "$REPO" rev-list --left-right --count "HEAD...origin/$BRANCH" 2>/dev/null)
AHEAD=$(printf '%s' "$COUNTS" | awk '{print $1+0}')
BEHIND=$(printf '%s' "$COUNTS" | awk '{print $2+0}')
DIRTY=$(printf '%s' "$STATUS" | grep -c . 2>/dev/null || echo 0)

if [ "${DIRTY:-0}" -eq 0 ] && [ "${AHEAD:-0}" -eq 0 ] && [ "${BEHIND:-0}" -eq 0 ]; then
  echo "[git-sync] clean, synced with origin/$BRANCH"
else
  echo "[git-sync] ahead:${AHEAD:-?} behind:${BEHIND:-?} dirty:${DIRTY:-?}"
  printf '%s\n' "$STATUS" | head -12 | sed 's/^/  /'
  [ "${DIRTY:-0}" -gt 12 ] && echo "  ... and $((DIRTY - 12)) more"
  echo "[git-sync] before editing: classify foreign uncommitted files (a parallel session may be mid-work); rebase if behind; commit only your own files, never 'git add -A'"
fi

# Active file leases (claim.sh / release.sh) — advisory multi-session locks
LEASES_FILE="$GIT_DIR/sync-leases"
case "$LEASES_FILE" in
  /*|[A-Za-z]:*) : ;;
  *) LEASES_FILE="$REPO/$LEASES_FILE" ;;
esac
if [ -f "$LEASES_FILE" ]; then
  ACTIVE=$(awk -F'\t' -v now="$NOW" 'NF==3 && $1+0 > now {printf "  %s  (leased by %s, %dm left)\n", $3, $2, int(($1-now)/60)+1}' "$LEASES_FILE" 2>/dev/null)
  if [ -n "$ACTIVE" ]; then
    echo "[git-sync] active file leases — do not edit files leased by OTHER sessions:"
    printf '%s\n' "$ACTIVE"
  fi
fi

# Multiple worktrees = parallel writers may be isolated already; good signal
WT_COUNT=$(git -C "$REPO" worktree list 2>/dev/null | grep -c . || echo 1)
[ "${WT_COUNT:-1}" -gt 1 ] && echo "[git-sync] $WT_COUNT worktrees of this repo exist (git worktree list)"

exit 0
