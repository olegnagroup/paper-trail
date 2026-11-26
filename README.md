# paper-trail

**Make long-running AI agents keep their own record, so you can catch up in two minutes after hours away.**

A drop-in protocol for [Claude Code](https://claude.com/claude-code): a progress file, a decision queue, two small hooks and a `/zoomout` command. Plain markdown and bash. No dependencies, no service, nothing leaves your machine.

```bash
# from the root of your repo
curl -fsSL https://raw.githubusercontent.com/olegnagroup/paper-trail/main/install.sh | bash
```

---

## The problem

Give a frontier model a few hours of autonomous work and the output is often good. Understanding what happened is the hard part.

The usual fix is to ask the model to "zoom out" and explain. That helps, but by then the model is working from a context window that has filled up, degraded and probably been compacted. Compaction keeps conclusions and drops the reasoning: the options it rejected, why it changed course, what it wasn't sure about. You get a confident summary of a story the model only partly remembers.

Agents also fail in two predictable ways on long tasks: they declare the job done too early, and they stop halfway and leave the next session to guess where things stand.

## The fix

Move memory out of the context window, and make the agent write it while the facts are fresh.

| Piece | What it does |
| --- | --- |
| `PROGRESS.md` | Goal, current state, next step, open questions, and a log of what changed, why, and how it was verified. Updated during the work. |
| `DECISIONS.md` | One queue for anything that needs a human. Each item has context, options, a recommendation and what it blocks. You answer inline; the agent keeps working on everything else. |
| SessionStart hook | Feeds the progress file, open decisions and recent commits into every new session, **including right after compaction**. The agent restarts from the record instead of from a lossy summary. |
| Stop hook | If the agent changed files or made commits but `PROGRESS.md` is older than that work, it can't end its turn. It gets sent back once to write things down, then it's allowed to stop. |
| `/zoomout` | A two-minute brief built from the files and git, not from the model's memory of the conversation. If something isn't written down, it says so. |
| `PROTOCOL.md` | Eight short rules, imported into your `CLAUDE.md`, that tell the agent how to use all of the above. |

The Stop hook is what makes this work. Instructions alone drift over a long session; a gate that checks the files on disk doesn't.

## Why it's sound

Each piece maps to a published result.

**Context degrades as it grows.** Chroma tested 18 models, including GPT-4.1, Claude 4, Gemini 2.5 and Qwen3, and found that "model performance varies significantly as input length changes, even on simple tasks" ([Context Rot](https://www.trychroma.com/research/context-rot)). Earlier work showed models use information in the middle of long contexts worse than information at the start or end ([Lost in the Middle](https://arxiv.org/abs/2307.03172)). A late zoom-out runs on exactly the context that is least reliable.

**Notes outside the window beat memory inside it.** Anthropic's context engineering guidance describes structured note-taking, where "the agent regularly writes notes persisted to memory outside of the context window", with examples like a `NOTES.md` file and Claude playing Pokémon across thousands of steps ([Effective context engineering for AI agents](https://www.anthropic.com/research/effective-context-engineering-for-ai-agents)).

**Long-running harnesses start each session from a progress file.** Anthropic's harness for multi-session agents has the model "commit its progress to git with descriptive commit messages and to write summaries of its progress in a progress file", and every new session begins by reading "the git logs and progress files to get up to speed". The same work names the failure modes this protects against: an agent that sees progress and "declare[s] the job done", or leaves "a feature half-implemented and undocumented" ([Effective harnesses for long-running agents](https://www.anthropic.com/research/effective-harnesses-for-long-running-agents)).

**Rewriting the plan keeps the goal in view.** Manus has its agent rewrite a `todo.md` as it works, "reciting its objectives into the end of the context" to avoid lost-in-the-middle problems and goal drift, and treats the file system as memory that is "unlimited in size, persistent by nature" ([Context Engineering for AI Agents](https://manus.im/blog/Context-Engineering-for-AI-Agents-Lessons-from-Building-Manus)).

**This matters more every quarter.** METR measured the length of tasks frontier agents can complete doubling roughly every 7 months ([Measuring AI Ability to Complete Long Tasks](https://metr.org/blog/2025-03-19-measuring-ai-ability-to-complete-long-tasks/)). Longer runs mean more compactions between you and the work.

paper-trail packages those ideas into something you can install in one line, and adds the two pieces aimed at the human: a decision queue so your judgment goes where it's needed, and a gate so the record is current whenever the agent stops.

## How a session runs

1. **Start or resume.** The SessionStart hook prints `PROGRESS.md`, any open decisions and the last 10 commits into context.
2. **Work.** The agent logs each meaningful step in `PROGRESS.md` as it goes. Anything that needs you goes into `DECISIONS.md`, and the agent moves on to unblocked work.
3. **Compaction.** The hook fires again, so the agent carries on from the record.
4. **Stop.** The Stop hook compares your working tree and any new commits against `PROGRESS.md`. Out of date means one trip back to update it.
5. **You return.** Run `/zoomout`, answer the open decisions in `DECISIONS.md`, and let it continue.

## What gets installed

```
CLAUDE.md                              + one import line for the protocol
PROGRESS.md                            created if missing
DECISIONS.md                           created if missing
.claude/settings.json                  SessionStart + Stop hooks merged in (existing settings kept)
.claude/commands/zoomout.md
.claude/paper-trail/PROTOCOL.md
.claude/paper-trail/hooks/session-start.sh
.claude/paper-trail/hooks/stop.sh
```

The installer is idempotent and never overwrites your progress, decisions or settings. Commit `PROGRESS.md` and `DECISIONS.md`: they are the project's memory, and they're useful to teammates too. If the repo has an `AGENTS.md`, it gets a pointer to the protocol so other coding agents follow the same rules (the hooks are Claude Code specific).

## Options

- `PAPER_TRAIL_OFF=1` turns both hooks off for a session.
- `PAPER_TRAIL_MAX_LINES` limits how much of `PROGRESS.md` is loaded at session start (default 150). Prune old log entries once the file gets long.
- The Stop hook only runs inside a git repository.

## Test

```bash
bash test/run.sh
```

Installs into a scratch repo and drives both hooks the way Claude Code does: clean tree, stale progress, new files, commits, the second-nudge escape and the kill switch.

## License

MIT. Built by [Olegna Group](https://olegnagroup.com).
