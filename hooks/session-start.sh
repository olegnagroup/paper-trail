#!/usr/bin/env bash
# paper-trail SessionStart hook.
# Runs on startup, resume, /clear and after compaction. Whatever it prints becomes context, so the
# agent starts every session (and every post-compaction stretch) from the written record.
set -u
[ "${PAPER_TRAIL_OFF:-}" = "1" ] && exit 0
cd "${CLAUDE_PROJECT_DIR:-.}" 2>/dev/null || exit 0

STATE=".claude/paper-trail/state"
MAX_LINES="${PAPER_TRAIL_MAX_LINES:-150}"

# Remember where HEAD was, so the Stop hook can tell whether this session made commits.
input="$(cat 2>/dev/null || true)"
case "$input" in
  *'"source":"compact"'* | *'"source": "compact"'*) ;; # same session continuing: keep the marker
  *)
    if git rev-parse --verify -q HEAD >/dev/null 2>&1; then
      mkdir -p "$STATE"
      git rev-parse HEAD >"$STATE/session-head"
    fi
    ;;
esac

echo "## paper-trail: the written record for this repo"
echo "Read this before doing anything else. It is more reliable than your memory of earlier turns."
echo

if [ -f PROGRESS.md ]; then
  echo "### PROGRESS.md"
  head -n "$MAX_LINES" PROGRESS.md
  lines=$(wc -l <PROGRESS.md | tr -d ' ')
  [ "$lines" -gt "$MAX_LINES" ] && echo "...(truncated, $lines lines total; read the file for the rest)"
  echo
else
  echo "No PROGRESS.md yet. Create it before your first change."
  echo
fi

if [ -f DECISIONS.md ]; then
  # The Open section, minus HTML comments (the template's example lives in one).
  open="$(awk '
    /<!--/ { c = 1 }
    !c && /^## / { on = ($0 ~ /^## Open/) }
    !c && on { print }
    /-->/ { c = 0 }
  ' DECISIONS.md)"
  if [ -n "$(printf '%s' "$open" | grep '^### ' || true)" ]; then
    echo "### Open decisions (DECISIONS.md)"
    echo "Check each for an answer. Act on answered ones and move them to Resolved."
    printf '%s\n\n' "$open"
  fi
fi

if git rev-parse --verify -q HEAD >/dev/null 2>&1; then
  echo "### Recent commits"
  git log --oneline -10
fi
exit 0
