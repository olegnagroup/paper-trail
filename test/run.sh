#!/usr/bin/env bash
# End-to-end test: install into a scratch repo, then drive both hooks the way Claude Code would.
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
fail=0
ok() { printf 'ok   %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; fail=$((fail + 1)); }
expect() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (got $2, want $3)"; fi; }

cd "$T"
git init -q
git config user.email t@example.com
git config user.name test
echo seed >seed.txt
git add . && git commit -qm seed
echo "# Existing rules" >CLAUDE.md

"$ROOT/install.sh" >/dev/null
expect "progress created" "$(test -f PROGRESS.md && echo y)" y
expect "decisions created" "$(test -f DECISIONS.md && echo y)" y
expect "zoomout installed" "$(test -f .claude/commands/zoomout.md && echo y)" y
expect "claude.md keeps old content" "$(head -1 CLAUDE.md)" "# Existing rules"
expect "claude.md imports protocol" "$(grep -c '@.claude/paper-trail/PROTOCOL.md' CLAUDE.md)" 1

"$ROOT/install.sh" >/dev/null
expect "re-run: import not duplicated" "$(grep -c '@.claude/paper-trail/PROTOCOL.md' CLAUDE.md)" 1
expect "re-run: hooks not duplicated" "$(grep -c 'stop.sh' .claude/settings.json)" 1

# A repo with its own hooks/ and templates/ dirs must not be used as the install source.
P="$(mktemp -d)"
mkdir -p "$P/hooks" "$P/templates"
echo "echo not-paper-trail" >"$P/hooks/stop.sh"
(cd "$P" && PAPER_TRAIL_RAW="file://$ROOT" bash <"$ROOT/install.sh" >/dev/null 2>&1)
expect "piped install ignores user's own hooks dir" "$(grep -q 'paper-trail Stop hook' "$P/.claude/paper-trail/hooks/stop.sh" 2>/dev/null && echo real)" real
rm -rf "$P"

# Broken settings.json: install keeps going and leaves the file untouched.
B="$(mktemp -d)"
mkdir -p "$B/.claude"
printf '{"a": 1,}\n' >"$B/.claude/settings.json"
(cd "$B" && "$ROOT/install.sh" >/dev/null 2>&1); expect "bad settings.json: install exits 0" $? 0
expect "bad settings.json: left untouched" "$(cat "$B/.claude/settings.json")" '{"a": 1,}'
rm -rf "$B"

git add -A && git commit -qm install
export CLAUDE_PROJECT_DIR="$T"
START=.claude/paper-trail/hooks/session-start.sh
STOP=.claude/paper-trail/hooks/stop.sh

out="$(echo '{"source":"startup"}' | $START)"
expect "session start prints progress" "$(printf '%s' "$out" | grep -c '### PROGRESS.md')" 1
expect "template example not shown as a decision" "$(printf '%s' "$out" | grep -c 'Open decisions')" 0
expect "session start records head" "$(cat .claude/paper-trail/state/session-head)" "$(git rev-parse HEAD)"
expect "state dir ignored by git" "$(git status --porcelain | grep -c state)" 0

echo '{}' | $STOP 2>/dev/null; expect "clean tree: allowed to stop" $? 0

sleep 1; echo change >>seed.txt
echo '{}' | $STOP 2>/dev/null; expect "edit after progress: blocked" $? 2
echo '{"stop_hook_active":true}' | $STOP 2>/dev/null; expect "second nudge: let it stop" $? 0

sleep 1; echo "- updated" >>PROGRESS.md
echo '{}' | $STOP 2>/dev/null; expect "progress updated: allowed" $? 0

sleep 1; echo new >new.txt
echo '{}' | $STOP 2>/dev/null; expect "new untracked file: blocked" $? 2
rm new.txt

git add -A && git commit -qm work
sleep 1; echo '{"source":"startup"}' | $START >/dev/null
sleep 1; echo more >>seed.txt; git commit -qam "silent commit"
echo '{}' | $STOP 2>/dev/null; expect "commit without progress update: blocked" $? 2
sleep 1; echo "- logged" >>PROGRESS.md
echo '{}' | $STOP 2>/dev/null; expect "commit then progress update: allowed" $? 0

awk '/^## Resolved/{print "### D-001: Postgres or SQLite?\n- Recommendation: SQLite\n- Answer:\n"} {print}' DECISIONS.md >d.tmp && mv d.tmp DECISIONS.md
out="$(echo '{"source":"resume"}' | $START)"
expect "open decision surfaced" "$(printf '%s' "$out" | grep -c 'D-001')" 1

PAPER_TRAIL_OFF=1 bash -c "echo change >>seed.txt; echo '{}' | $STOP" 2>/dev/null; expect "kill switch" $? 0

echo
[ "$fail" -eq 0 ] && echo "all passed" || { echo "$fail failed"; exit 1; }
