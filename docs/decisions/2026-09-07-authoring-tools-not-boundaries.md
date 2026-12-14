# Decision: the checkout's authoring tools are not boundaries

**Date:** 2026-09-07
**Status:** accepted
**Decided by:** the repository operator, in session, on the measurement below
**Raised in:** #314
**Amended:** 2026-09-11, #340, so that the acceptance covers an installed copy of the cold
reviewer before #339 ships one; 2026-10-13, #365, so that its last rule names the hooks it
was written about, the checkout's, and leaves the plugin's own module to
`docs/decisions/2026-10-13-plugin-ships-one-hooks-module.md`; 2026-12-14, #419, so that
the acceptance covers a cold reviewer that queries a code graph its caller names and reads
a path a changed line points at

`.claude/hooks/` and the cold reviewer's brief run inside the operator's own Claude Code
session, on the operator's own checkout: this one for the hooks, and for an installed copy
of the brief, the project that installed the plugin. They exist to make a mistake
expensive, not to withstand an adversary: the pre-push hook runs the self-check before a
push, the post-edit hook parses a shell file that was just written, and the cold reviewer
reads a change before a review round is bought.

## What is accepted

- **A spelling built to evade the hook's match is the session evading its own guard.** The
  match is a text match on the command, with quotes and backslashes removed. A command
  constructed to miss it — through an expansion the hook cannot evaluate, a name assembled
  at run time, an interpreter invoked by another name — is not defended against. This rests
  on the argument `docs/decisions/2026-09-05-driving-shell-trusted.md` already carries: the
  operator owns the session, and a session hostile enough to construct such a spelling can
  edit the hook on disk.
- **The cold reviewer sees what the session sees.** It is a subagent of the same session,
  with the same filesystem. Its brief keeps it away from a path whose name marks it as
  holding secrets, and that is a guard against an accident, not a containment: a copy of
  such a file under another name, a link, an ignored original, all remain readable by the
  session itself whether the subagent reads them or not, and an `open:` line in a project's
  own `.cold-review.md` unmarks a name deliberately, which is the project saying that name
  holds no secret. **The cost is a disclosure, not a
  wasted round.** A secret reached by one of those routes enters the subagent's transcript,
  which is a real cost the name filter does not bound, and it is accepted here: the session
  that runs the subagent can already read the same bytes, and no filter written in prose
  distinguishes a copy from an original. An operator who needs that bound does not run the
  cold reviewer on a checkout holding live credentials.
- **A code graph's answer is one more such route.** Where its caller names a code graph,
  the cold reviewer runs that graph's read-only query commands in the session, and it
  reads a pointer target that is not a changed path, from a changed line or a graph
  answer, from what `HEAD` records. The name filter applies to each path it reads, and not
  to the text a graph prints: a graph built from the checkout can print text from a file
  whose name marks it. That disclosure is accepted on the argument above. The session runs
  the same commands for a fix pass, and the graph holds nothing the session cannot read.
  The caller names a graph only where the session's permissions already allow its
  commands.
- **The hooks are not installed; the cold reviewer may be.** Nothing under `.claude/hooks/`
  ships with the plugin, so no user of the skill inherits either hook. An installed copy of
  the brief runs in the installing operator's own session on their own checkout, and the
  disclosure above is accepted there on the same argument: the subagent reads nothing that
  session cannot. Installing changes who the cost reaches, not what it is.

## What it cost to learn

Nineteen review rounds on #314, sixteen to thirty-four, narrowed the cold reviewer's brief case by case — rename
endpoints, then copies, then ignored files, then devices and queues, then a missing source,
then the shape of every record those enumerations return. The brief reached ninety-nine
lines, each narrowing one fact behind the next, which is the shape
`CLAUDE.md` § Already paid for names: *do not build a text scanner for shell semantics;
every narrowing was one fact about shell syntax behind*. The brief is twenty-three lines
again.

## What does not change

- The hooks still fail closed on everything they can see: an unreadable envelope, a missing
  or unparseable self-check, a bound outside the deadline, a run the deadline cut short.
  A regression in one of those is a defect, not an accepted limit.
- `test-hooks.sh` stays in the suite and runs on both CI jobs, once #314 lands it; until
  then this record accepts a limit of tools that are not yet on this branch, and if that
  change does not land there is nothing here to accept.
- `test-hooks.sh` pins the graph commands the cold reviewer's brief names, `graphify query`,
  `trail callers` and `trail ask` and no other, once the cold-reviewer change of #419
  lands; until then the code-graph bullet above accepts a limit of a brief that is not yet
  on this branch, and if that change does not land there is nothing in it to accept.
- A finding that names a fail-closed guard going open, in a hook or anywhere else, is still
  a finding whatever this record says.
- None of the checkout's hooks installs, and no command hook does. `test-hooks.sh` fails if
  either manifest declares hooks, a Markdown file's frontmatter holds a line starting
  `hooks:`, or the plugin root's `hooks/` holds anything but the one module
  `docs/decisions/2026-10-13-plugin-ships-one-hooks-module.md` bounds, since the evasion
  accepted above would then reach every project that installs the plugin.
