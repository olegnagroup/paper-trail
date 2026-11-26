# paper-trail protocol

This repo keeps its state in files, not in the chat. Your context window will be compacted and
eventually reset; anything not written down is lost. Follow these rules on every task.

1. **Start from the record.** At the start of a session, read `PROGRESS.md`, the open items in
   `DECISIONS.md`, and recent `git log`. Trust them over your memory of earlier turns.
2. **Write as you go.** After each meaningful step, update `PROGRESS.md`: what changed, why, and
   how you verified it. Update "Now" (goal, state, next step) so a fresh session could pick up
   cold. Do this during the work, not only at the end.
3. **Record the why.** Rejected options, surprises and assumptions are the first things
   compaction loses. One line each is enough.
4. **Queue decisions; don't stall.** If something needs a human call, add it to `DECISIONS.md`
   under "Open" with context, options and your recommendation. Then keep working on everything
   it doesn't block.
5. **Pick up answers.** When an open decision has an answer, act on it and move it to "Resolved".
6. **Verify before "done".** Never mark something done without running it or testing it. Say how
   you verified it in the log.
7. **Commit in small steps** with messages that say what and why.
8. **Leave a clean handoff.** Before you stop, `PROGRESS.md` must reflect reality. A Stop hook
   checks this and will send you back if it doesn't.
