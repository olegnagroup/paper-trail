#!/usr/bin/env bash
# paper-trail installer. Run from the root of the repo you want to add it to:
#   curl -fsSL https://raw.githubusercontent.com/olegnagroup/paper-trail/main/install.sh | bash
# or, from a clone:  /path/to/paper-trail/install.sh
# Safe to re-run: it never overwrites PROGRESS.md, DECISIONS.md or your existing settings.
set -euo pipefail

RAW="${PAPER_TRAIL_RAW:-https://raw.githubusercontent.com/olegnagroup/paper-trail/main}"
SRC="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)"
DEST="$(pwd)"
say() { printf '  %s\n' "$*"; }

# Copy a file from the clone if we're running from one, otherwise download it.
fetch() { # fetch <repo path> <dest path>
  mkdir -p "$(dirname "$2")"
  if [ -n "$SRC" ] && [ -f "$SRC/$1" ]; then cp "$SRC/$1" "$2"
  else curl -fsSL "$RAW/$1" -o "$2"; fi
}

echo "paper-trail: installing into $DEST"
git -C "$DEST" rev-parse --is-inside-work-tree >/dev/null 2>&1 || say "note: not a git repo. The Stop hook only checks git repos, so run 'git init' to turn it on."

PT=".claude/paper-trail"
fetch hooks/session-start.sh "$PT/hooks/session-start.sh"
fetch hooks/stop.sh "$PT/hooks/stop.sh"
chmod +x "$PT/hooks/"*.sh
fetch templates/PROTOCOL.md "$PT/PROTOCOL.md"
printf 'state/\n' >"$PT/.gitignore"
fetch commands/zoomout.md ".claude/commands/zoomout.md"
say "hooks, protocol and /zoomout installed in .claude/"

for f in PROGRESS.md DECISIONS.md; do
  if [ -f "$f" ]; then say "$f exists, left as is"; else fetch "templates/$f" "$f"; say "created $f"; fi
done

IMPORT="@.claude/paper-trail/PROTOCOL.md"
if [ -f CLAUDE.md ] && grep -qF "$IMPORT" CLAUDE.md; then say "CLAUDE.md already imports the protocol"
else printf '\n%s\n' "$IMPORT" >>CLAUDE.md; say "CLAUDE.md now imports the protocol"; fi
if [ -f AGENTS.md ] && ! grep -qF ".claude/paper-trail/PROTOCOL.md" AGENTS.md; then
  printf '\nFollow the progress protocol in .claude/paper-trail/PROTOCOL.md.\n' >>AGENTS.md
  say "AGENTS.md now points at the protocol"
fi

# Register both hooks in .claude/settings.json without clobbering what's there.
SETTINGS=".claude/settings.json"
START_CMD='"$CLAUDE_PROJECT_DIR"/.claude/paper-trail/hooks/session-start.sh'
STOP_CMD='"$CLAUDE_PROJECT_DIR"/.claude/paper-trail/hooks/stop.sh'
MERGE_PY='
import json, os, sys
path, start, stop = sys.argv[1:4]
cfg = json.load(open(path)) if os.path.exists(path) and os.path.getsize(path) else {}
hooks = cfg.setdefault("hooks", {})
def add(event, cmd):
    groups = hooks.setdefault(event, [])
    if any(h.get("command") == cmd for g in groups for h in g.get("hooks", [])): return
    groups.append({"hooks": [{"type": "command", "command": cmd}]})
add("SessionStart", start); add("Stop", stop)
json.dump(cfg, open(path, "w"), indent=2); open(path, "a").write("\n")
'
mkdir -p .claude
if command -v python3 >/dev/null 2>&1; then
  python3 -c "$MERGE_PY" "$SETTINGS" "$START_CMD" "$STOP_CMD"
  say "hooks registered in $SETTINGS"
elif [ ! -f "$SETTINGS" ]; then
  fetch templates/settings.json "$SETTINGS"
  say "created $SETTINGS"
else
  say "python3 not found and $SETTINGS already exists. Add the hooks from templates/settings.json by hand:"
  say "$RAW/templates/settings.json"
fi

echo
echo "Done. Start a Claude Code session in this repo, then try /zoomout."
echo "Turn it off for one session with PAPER_TRAIL_OFF=1."
