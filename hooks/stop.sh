#!/usr/bin/env bash
# paper-trail Stop hook.
# Blocks the agent from ending its turn when it changed the repo but PROGRESS.md is older than
# those changes. One nudge per stop: if Claude Code says a stop hook already fired, let it go.
set -u

input="$(cat 2>/dev/null || true)"
case "$input" in
  *'"stop_hook_active":true'* | *'"stop_hook_active": true'*) exit 0 ;;
esac
[ "${PAPER_TRAIL_OFF:-}" = "1" ] && exit 0

cd "${CLAUDE_PROJECT_DIR:-.}" 2>/dev/null || exit 0
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0

PROGRESS="PROGRESS.md"
STATE=".claude/paper-trail/state"
stale=""
count=0

note() {
  count=$((count + 1))
  [ "$count" -le 10 ] && stale="${stale}
  - $1"
}

check() {
  case "$1" in
    PROGRESS.md | DECISIONS.md | .claude/paper-trail/state/*) return ;;
  esac
  [ -f "$1" ] || return
  if [ ! -f "$PROGRESS" ] || [ "$1" -nt "$PROGRESS" ]; then note "$1"; fi
}

# 1) Uncommitted work (tracked changes vs HEAD, plus new untracked files) newer than PROGRESS.md.
if git rev-parse --verify -q HEAD >/dev/null; then
  while IFS= read -r -d '' f; do check "$f"; done < <(git diff --name-only -z HEAD --)
fi
while IFS= read -r -d '' f; do check "$f"; done < <(git ls-files -z --others --exclude-standard)

# 2) Commits made this session (HEAD moved since SessionStart) with no PROGRESS.md update after.
if [ -f "$STATE/session-head" ] && git rev-parse --verify -q HEAD >/dev/null; then
  start_head="$(cat "$STATE/session-head")"
  now_head="$(git rev-parse HEAD)"
  if [ -n "$start_head" ] && [ "$start_head" != "$now_head" ]; then
    if [ ! -f "$PROGRESS" ] || [ "$STATE/session-head" -nt "$PROGRESS" ]; then
      note "commits since this session started ($(git rev-list --count "$start_head..$now_head" 2>/dev/null || echo '?'))"
    fi
  fi
fi

[ "$count" -eq 0 ] && exit 0

more=""
[ "$count" -gt 10 ] && more="
  ...and $((count - 10)) more"

cat >&2 <<EOF
paper-trail: you changed the repo but PROGRESS.md has not been updated since.${stale}${more}

Before stopping, update PROGRESS.md: what you did and why, current state, the next step, and
anything you're unsure about. Put anything that needs a human call in DECISIONS.md under "Open",
with options and your recommendation. Then stop.
EOF
exit 2
