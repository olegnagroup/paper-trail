#!/usr/bin/env bash
# paper-trail installer. Run from the root of the repo you want to add it to:
#   curl -fsSL https://raw.githubusercontent.com/olegnagroup/paper-trail/main/install.sh | bash
# or, from a clone:  /path/to/paper-trail/install.sh
# Safe to re-run: it never overwrites PROGRESS.md, DECISIONS.md or your existing settings.
# Re-running does refresh the hook scripts, protocol and /zoomout to the latest version.
set -euo pipefail

# Everything lives in main(), so a download cut off midway runs nothing.
main() {
  local RAW="${PAPER_TRAIL_RAW:-https://raw.githubusercontent.com/olegnagroup/paper-trail/main}"
  local DEST SRC=""
  DEST="$(pwd)"

  # Use local files only when this script is a real file inside a paper-trail clone.
  # Piped through bash, BASH_SOURCE is empty and everything is downloaded instead.
  local self="${BASH_SOURCE[0]:-}"
  if [ -n "$self" ] && [ -f "$self" ]; then
    local dir
    dir="$(cd "$(dirname "$self")" && pwd)"
    if [ -f "$dir/templates/PROTOCOL.md" ] && [ -f "$dir/hooks/stop.sh" ] && [ "$dir" != "$DEST" ]; then
      SRC="$dir"
    fi
  fi
  [ -z "$SRC" ] && [ -z "${PAPER_TRAIL_RAW:-}" ] && printf '  using the published version from %s\n' "$RAW"

  say() { printf '  %s\n' "$*"; }
  fetch() { # fetch <repo path> <dest path>
    mkdir -p "$(dirname "$2")"
    if [ -n "$SRC" ]; then cp "$SRC/$1" "$2"
    else curl -fsSL "$RAW/$1" -o "$2"; fi
  }

  echo "paper-trail: installing into $DEST"
  git -C "$DEST" rev-parse --is-inside-work-tree >/dev/null 2>&1 \
    || say "note: not a git repo. The Stop hook only checks git repos, so run 'git init' to turn it on."

  local PT=".claude/paper-trail"
  fetch hooks/session-start.sh "$PT/hooks/session-start.sh"
  fetch hooks/stop.sh "$PT/hooks/stop.sh"
  chmod +x "$PT/hooks/"*.sh
  fetch templates/PROTOCOL.md "$PT/PROTOCOL.md"
  printf 'state/\n' >"$PT/.gitignore"
  fetch commands/zoomout.md ".claude/commands/zoomout.md"
  say "hooks, protocol and /zoomout installed in .claude/"

  # Register the hooks before touching any of your files, so a settings problem shows up early.
  local SETTINGS=".claude/settings.json"
  local START_CMD='"$CLAUDE_PROJECT_DIR"/.claude/paper-trail/hooks/session-start.sh'
  local STOP_CMD='"$CLAUDE_PROJECT_DIR"/.claude/paper-trail/hooks/stop.sh'
  local MERGE_PY='
import json, os, sys, tempfile
path, start, stop = sys.argv[1:4]
try:
    cfg = json.load(open(path)) if os.path.exists(path) and os.path.getsize(path) else {}
    if not isinstance(cfg, dict): raise ValueError("not a JSON object")
except Exception as e:
    print("  could not parse %s (%s)" % (path, e)); sys.exit(3)
def add(event, cmd):
    groups = cfg.setdefault("hooks", {}).setdefault(event, [])
    if any(h.get("command") == cmd for g in groups for h in g.get("hooks", [])): return
    groups.append({"hooks": [{"type": "command", "command": cmd}]})
try:
    add("SessionStart", start); add("Stop", stop)
except Exception as e:
    print("  unexpected hooks layout in %s (%s)" % (path, e)); sys.exit(3)
target = os.path.realpath(path)
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(target), prefix=".settings.")
try:
    with os.fdopen(fd, "w") as f:
        json.dump(cfg, f, indent=2); f.write("\n")
    os.chmod(tmp, os.stat(target).st_mode & 0o777 if os.path.exists(target) else 0o644)
    os.replace(tmp, target)
except BaseException:
    os.path.exists(tmp) and os.unlink(tmp); raise
'
  local manual="Add the two hooks from templates/settings.json to $SETTINGS by hand: $RAW/templates/settings.json"
  mkdir -p .claude
  if command -v python3 >/dev/null 2>&1; then
    if python3 -I -c "$MERGE_PY" "$SETTINGS" "$START_CMD" "$STOP_CMD"; then
      say "hooks registered in $SETTINGS"
    else
      say "$manual"
    fi
  elif [ ! -f "$SETTINGS" ]; then
    fetch templates/settings.json "$SETTINGS"
    say "created $SETTINGS"
  else
    say "python3 not found and $SETTINGS already exists."
    say "$manual"
  fi

  local f
  for f in PROGRESS.md DECISIONS.md; do
    if [ -f "$f" ]; then say "$f exists, left as is"; else fetch "templates/$f" "$f"; say "created $f"; fi
  done

  local IMPORT="@.claude/paper-trail/PROTOCOL.md"
  if [ -f CLAUDE.md ] && grep -qF "$IMPORT" CLAUDE.md; then say "CLAUDE.md already imports the protocol"
  else printf '\n%s\n' "$IMPORT" >>CLAUDE.md; say "CLAUDE.md now imports the protocol"; fi
  if [ -f AGENTS.md ] && ! grep -qF ".claude/paper-trail/PROTOCOL.md" AGENTS.md; then
    printf '\nFollow the progress protocol in .claude/paper-trail/PROTOCOL.md.\n' >>AGENTS.md
    say "AGENTS.md now points at the protocol"
  fi

  echo
  echo "Done. Start a Claude Code session in this repo, then try /zoomout."
  echo "Turn it off for one session with PAPER_TRAIL_OFF=1."
}

main "$@"
