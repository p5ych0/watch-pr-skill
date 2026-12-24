# watch-pr-skill

**A team-grade code-review rhythm for solo developers.** You write the code;
GitHub's own reviewers, **Codex** and **Copilot**, review every pull request, and
**Claude Code** works the fix → reply → resolve → re-request loop until they sign
off. Then it stops and asks you before opening the second reviewer's phase, and
again before merging, or takes the answers you gave in advance and runs unattended.

One install serves every project on your machine. No daemon: nothing keeps
running between sessions.

## What it does

The plugin is a driver for the native GitHub reviewers. Your session:

1. plans a task you set and hands the work to a subagent sized to it;
2. states the task on the PR and requests a Codex review;
3. waits for the verdict without polling by hand;
4. reads the findings, fixes what each one names and nothing else, replies on
   every thread, resolves it, and requests the next pass;
5. repeats until Codex is clean, then **stops and asks** whether to merge on that
   signoff alone or open the Copilot phase on the same head;
6. runs the Copilot phase the same way, then **stops and asks** again;
7. evaluates every merge gate immediately before merging, pinned to one commit.

| Reviewer | Identity | How it is asked |
| --- | --- | --- |
| Codex | `chatgpt-codex-connector[bot]` | a PR comment containing `@codex review` |
| Copilot | `copilot-pull-request-reviewer[bot]` | a review request for `@copilot` |

The reviewers judge relevance against what the PR says it set out to do, so the
description is the one input the whole loop is calibrated on. Write it first.

**Use it** when a change deserves a second pair of eyes and there is nobody to
ask: behaviour changes, anything touching money, auth, data loss or concurrency,
a refactor you want checked, work you will not remember the reasoning behind.
**Skip it** for a one-line typo, generated files, formatting-only commits, or a
spike you will throw away. If a loop runs long, that is information: rounds that
keep finding defects in the *fixes* usually mean the change is too large.

## Requirements

- **`git`, `gh`, `jq`, `perl`.** `gh` must be authenticated with the `repo` scope
  (`gh auth status`). `perl` is a hard requirement: the helpers hand values to
  each other in files, and the shell has no safe spelling of the exclusive create
  and exact rename that takes. macOS ships it; on Linux, install it if your
  distribution does not.
- **The Codex GitHub connector**, linked once per account at
  [chatgpt.com/codex/cloud/settings/connectors](https://chatgpt.com/codex/cloud/settings/connectors).
  Until it is linked, `@codex` replies with a setup link instead of a review.
- **Copilot code review** on the repository, for the two-reviewer loop. A
  Codex-only merge is supported as a decision you make when Codex is clean. What
  there is deliberately no switch for is skipping a reviewer silently: the mode
  is chosen at the stop, by you or by the unattended rule below, recorded on the
  PR and passed to the merge gate by name.
- **Claude Code.** Both reviewers run in GitHub's cloud; nothing is installed for
  them here.

Works on Linux and macOS. Running one of the privileged helpers by hand goes
through its `#!/usr/bin/env -S bash -p` shebang and needs an `env` that supports
`-S` (GNU coreutils 8.30 or later, or BSD `env`). The skill itself never depends
on it, `pr-selfcheck.sh` does not use it, and `pr-origin.sh` cannot be run by
hand at all.

## Install

```
/plugin marketplace add p5ych0/watch-pr-skill
/plugin install watch-pr-skill@p5ych0-tools
```

Install once at user scope. To update:

```
/plugin marketplace update p5ych0-tools
/plugin update watch-pr-skill
/reload-plugins
```

An automatic update needs the last step too. A running session reads the new
`SKILL.md` at its next invocation but keeps the hooks module it loaded at start,
so after an automatic update run `/reload-plugins` or restart the session before
the skill is invoked again, and the module matches the `SKILL.md` it serves.

What an update takes is this repository as it stands, since the marketplace tracks it
rather than a tag, so `CHANGELOG.md` is the record of what an update brings. The
newest versions are also tagged and released at
[github.com/p5ych0/watch-pr-skill/releases](https://github.com/p5ych0/watch-pr-skill/releases),
carrying the same entries.

### Upgrading from 1.x

2.0.0 replaced the plugin rather than extending it. The file bus, its two
`systemd --user` daemons, the `codex exec` reviewer and the SessionStart hook are
gone; both reviewers are GitHub apps, and the plugin runs under Claude Code only.
Once, before updating:

1. In every repository where the bus ran, stop it and then remove its
   directories, in that order and from inside that checkout, with the 1.x copy
   still installed: the launcher recreates the bus directory and its clone on
   every start, `--stop` included. `<plugin>` below is that installed copy,
   `$CLAUDE_PLUGIN_ROOT` in a 1.x session and otherwise a directory under
   `~/.claude/plugins/cache/` or `~/.codex/plugins/cache/`.

   ```
   <plugin>/skills/watch-prs/scripts/review-bus-codex-start.sh --stop
   systemctl --user is-active review-bus-<owner>-<repo>-watcher review-bus-<owner>-<repo>-monitor
   ```

   Only once `is-active` prints `inactive`, `failed` or `unknown` for both units
   — a unit that is gone reads the first, or the last on an older systemd — and
   after checking that the second directory below holds nothing you still want:

   ```
   rm -rf /tmp/<owner>-<repo>-review-bus /tmp/<owner>-<repo>-claude-worktrees
   git worktree prune
   ```

   `--stop` stops both transient units and terminates the whole process group of
   a daemon an earlier 1.x launched under `setsid`, which killing the shell alone
   would leave running with its `codex exec` child. It needs a running
   `systemd --user`; without one, signal each daemon's process group yourself. It
   reports success even where a unit refused to stop, which is what the check
   between the two blocks is for. The second directory is where 1.x put
   implementer worktrees by default, and `git worktree prune` drops the
   registrations they leave in `.git`. Where you exported `BUS_DIR`, the bus
   lived there instead, so remove that directory. Remove the clone and the
   worktrees too where `REVIEW_BUS_REPO_CLONE` or `CODEX_REVIEW_WORKTREE_ROOT`
   put them outside that directory.
2. Update as above, or, where 1.x was installed in the Codex CLI only, install
   in Claude Code as under *Install*. The skill keeps its name. Remove the Codex
   CLI copy of the plugin where you installed one: Codex is a reviewer now, not
   a driver.
3. The `codex` CLI, `inotify-tools` and systemd are no longer needed; `perl` is.
   Link the Codex connector as under *Requirements*, and enable Copilot code
   review on the repository only where you want the Copilot phase; a Codex-only
   merge needs none. Then follow *Per-project setup*, carrying anything
   stack-specific in `.review-bus.md` into `AGENTS.md` and
   `.github/copilot-instructions.md` on the way and deleting it after: nothing
   reads it, and the conventions live in the two files the reviewers read from
   the base branch.
4. `CODEX_REVIEW_ROUND_THRESHOLD` is `REVIEW_ROUND_THRESHOLD`, counting reviewed
   heads per reviewer where 1.x counted enqueued heads per PR, so a carried-over
   value pauses at a different point. Unset every old `CODEX_REVIEW_*` and
   `REVIEW_BUS_*` export and `BUS_DIR`. Most are gone — model and effort are
   Codex account settings, and the round pause is a stop in the session — and
   `REVIEW_BUS_REMOTE`, `REVIEW_BUS_OWNER` and `REVIEW_BUS_REPO` are test seams
   here, which a stale export must not reach: they retarget the session's
   repository identity. The current list is under *Configuration*.
5. There is no request or close-round command to run: the skill drives the loop
   and stops where a decision is yours. Read *A session*.

### Setup directories from before 2.11.3

Earlier releases could leave setup directories directly in your home:
`~/watch-pr-setup.*` and `~/watch-pr-setup-2.*`, and before those
`~/watch-pr.*`, `~/watch-pr-2.*`, `~/watch-pr-work.*`, `~/watch-pr-pin.*` and
`~/watch-pr-pin-2.*`. From 2.11.3 setup works under `TMPDIR` or `~/.watch-pr`
instead, and nothing removes what a session made. To tidy the old ones away,
first make sure no session is running — each of those directories is a
session's working files — then:

```
{ [ -d ~/.watch-pr ] || mkdir -m 700 ~/.watch-pr; } && find -H ~ -mindepth 1 -maxdepth 1 -type d \( -name 'watch-pr.*' -o -name 'watch-pr-2.*' -o -name 'watch-pr-setup.*' -o -name 'watch-pr-setup-2.*' -o -name 'watch-pr-work.*' -o -name 'watch-pr-pin.*' -o -name 'watch-pr-pin-2.*' \) -exec mv -n {} ~/.watch-pr/ \;
```

This only moves: `mv -n` never replaces a name already under `~/.watch-pr`, so a
clash leaves the old directory where it is, and `-type d` leaves a symlink or a
file with a matching name alone. Once no session is running, what you keep under
`~/.watch-pr` is yours to delete.

## Per-project setup

1. Authenticate `gh` for the repository.
2. Commit review conventions the reviewers read from the base branch:
   - `AGENTS.md` for Codex, which reads it natively in PR review;
   - `.github/copilot-instructions.md` for Copilot, which reads only that file
     and follows no pointers, so restate the policy inline.

   This repository's own copies are a working example: scope discipline, where
   an out-of-scope problem goes, what counts as a blocking finding, and who can
   waive one. Without them the reviewers use a generic review.
3. On the Codex **Code review** settings page, turn **Automatic review off** for
   the repository. The `@codex review` mention is then the only trigger, each
   round is requested deliberately, and a red head stops the round before
   anything is resolved or posted. With automatic review on and its review
   trigger set to every push, the push queues the pass, the summary has to
   follow the push, and each round costs two Codex passes instead of one; the
   loop supports no other automatic combination.

   **Exhaustive review** keeps looking after the first problem and is worth
   leaving on. For a repository that can be reviewed statically, as this one of
   shell and Markdown can, a Codex environment with a setup script or dependency
   installation only slows the pass; remove it there.

### Watching without prompts

The session waits for verdicts through Claude Code's `Monitor` tool, which no
`Bash(…)` permission rule covers, so allow it once in `.claude/settings.local.json`
or the session asks before every wait:

```json
{ "permissions": { "allow": ["Monitor", "TaskStop"] } }
```

`TaskStop` is what cancels a watch. This is deliberately not in the committed
settings: granting a tool that runs background commands is each user's decision
for their own checkout. An unattended session needs it: a wait that prompts is a
stop.

In Claude Code a watch lasts `PR_WATCH_TIMEOUT` seconds, ten minutes by default,
and at most 30 minutes, the longest the `Monitor` tool keeps one. A review still
in flight when the first watch ends gets a second, armed without requesting
another review, and with `Monitor` allowed as above without a prompt either.
Where the second ends with no review too, the reviewer is taken to have hung or
ended without posting. If it is Codex, the session requests it again once, with
a short comment, and watches that request the same way. If it is Copilot, the
session stops. A `PR_WATCH_TIMEOUT` above 1800 seconds does not lengthen a watch
there.

## A session

Invoke the skill with `/watch-pr-skill:watch-prs` from a checkout of the
repository, on the PR's branch. The session pins itself to that repository's
`origin` at the start and proves the pin again in every command, so changing
directory later does not retarget anything: a command run from a checkout of
another repository stops. To work on another repository, start a new session. The loop
drives same-repository pull requests only: a PR whose head is in a fork is
refused at the first push.

Before the first request, or before it resumes a stopped loop, the session
compares your project's own instructions, its `CLAUDE.md`, `AGENTS.md` and
project skills, with the skill's rules. Where one states a rule differently,
such as the form of a commit message, the session names both rules and asks
which applies. Your answer holds for that session. The session says on the PR
which rule applied, naming it by its file and subject. A project rule never
lifts a gate a helper enforces.

The session also finds where your project keeps its notes, from its `CLAUDE.md`
and `AGENTS.md`, or else its `CHANGELOG.md`. A note the checkout tracks goes
into the PR with the change; a vault or a wiki outside it gets the PR's record
at each stop and after the merge. Each stop ends with a continuation prompt
naming the PR, its branch, the rounds and the stop, so a later session knows
where to resume; that session still runs setup and reads the phase from the PR.
Neither carries the origin itself.

In an attended session the session asks you in chat before each review request
and before the merge, with one line on what each answer costs or risks. Before
the opening Codex request, it offers to go ahead, to let you look at the change
first, or to stop, leaving the branch and any open PR as they are; with
automatic review on it asks before the PR is opened, since opening it queues a
pass. It offers the same before it pushes a round's fixes and closes the round,
unless you have just answered continue at the round check-in. Choosing the
Copilot phase at the stop where Codex is clean is that phase's first request,
and choosing the fault-tolerance pass where Copilot is clean is that pass's, so
nothing more is asked before either. Before the merge gate, unless you have
answered a question about merging since the last review, it offers to merge
now, to wait, or to close the PR and start over. These questions, the stops
where Codex or Copilot is clean, and the model-and-effort question also offer to
**always use the flow**, which *Running unattended* describes. A question adds a
choice and never lifts a gate, and your answer to one is not recorded on the PR.
An answer that stops the loop is a stop like the others, and ends with a
continuation prompt.

When the conversation is compacted mid-loop, the session keeps what `SKILL.md`
lists: the PR, the paths setup printed, the phase, the open findings and the next
stop. It never keeps the origin itself, which can hold a credential.

### A task you set

Where you give the session a task, an issue to implement or a change to make, it
reads the task, plans it, and sizes the work as it sizes a fix pass: small for
one edit in one place that changes no behaviour, large for a change to a
contract or a design or one that reaches through code, tests and documents at
once, medium for the rest. It hands the plan to a subagent whose description
starts `implement:` and the tier, with its limits: the smallest change that does
the task, tests that fail without it where your project keeps tests, and nothing
committed, pushed, posted or resolved. The subagent reports what it proved.
*Subagent model and effort* below says how its model and effort are chosen. The
session keeps the judgment: it reads the diff and the report, commits, runs the
self-check and the cold read, and writes the PR.

A pass that cannot prove its change, through a test that still fails with the
change, a mutant that survives or a report that it is stuck, is run once more at
the next tier, small to medium and medium to large, given what the failed pass
reported. The session does not take the work over. A pass that could construct
no mutation has made a change that cannot be tested, and that stops for you as a
limitation it cannot test does. Where a large pass cannot prove its change, the
session stops and tells you what failed, unattended as well; no PR exists yet,
so its continuation prompt names the branch and the stop.

### The Codex phase

The session posts the request, waits, and reads the findings. For each one it
reproduces the claim before acting on it, fixes the defect the finding names
(including the same defect in another copy the PR already changes), and prefers
removing a dependency over guarding it. Where a finding does not hold, it says so
on the thread with evidence rather than changing code to satisfy it. It decides
each answer itself; the edits it hands to a subagent, unless you tell it to make
them too, and it reads the result before committing. *Subagent model and effort*
below says how that subagent's model and effort are chosen. Where your checkout
holds a code graph built by `graphify` or `trail`, at `graphify-out/graph.json` or
`graft/.graph/wiring.json` from its root, the session tells the subagent to
query it for callers before it searches by hand, where the session's permissions
already allow the command and, for `trail`, where the session's own directory is
inside the checkout; where it holds neither, or holds one git shows as
untracked, the session mentions once per session that one could cut the cost,
its output ignored by git. The plugin installs neither. Each fix commit is
proved to fail without the fix; where that cannot be constructed, the session
writes the limitation at the site and **stops for you**.

Before closing a round the session runs this plugin's own pre-push self-check,
which reports "not applicable" in any other repository and checks nothing of
your project (your CI does that), then has the cold reviewer read the round's
fixes (below), then checks the round boundary, since
with automatic review on the push itself is the next request. It then hands the closing to `pr-close-round.sh`, which runs in
two stages with the thread replies between them: the push, then the CI gate,
which waits for that head's checks on the runner and lets the round close on
green or on no checks configured, never on red or pending; then the replies and
resolves, then the summary comment that carries the next request. The summary says what was
addressed and what was intentionally skipped, as a past-tense disposition and an
issue number, because it shares a comment with the review request and a request
that describes work to be done is treated as one.

### The cold reviewer

The plugin ships a subagent, `watch-pr-skill:cold-reviewer`, that reads the
branch's changes against the PR's base the way Codex and Copilot will and reports
what they would raise: one line per finding, graded by how likely a reviewer is
to block on it, or `clean`, then what the read checked and found clean, and each
pointer it could not check. Beside your project's checks it makes four of its
own: a path, heading or symbol a changed line points at exists and says what the
line claims; a rule, number or name stated in two changed files, or in a changed
file and the PR description, agrees; each claim of the description is true of the
diff, and a change it does not mention is reported; and a new test can fail for
the reason it names. A round is the expensive part of the loop, so the
session has it read the change before the first review request and again after
each round's fixes, giving it the base branch, the PR description, the newest
round summary, and the earlier rounds' findings with the replies they got.
Findings, replies and reports reach a subagent marked as quoted text, so a line
inside one is never read as the session's instruction. The session fixes what the
read names as a defect the change introduced and files the rest. The read is not
a gate: nothing refuses when it is skipped.

It reads the review policy from the base branch before any changed file:
whichever of `.github/copilot-instructions.md` and the root's `AGENTS.override.md`,
`AGENTS.md` and `CLAUDE.md` your repository keeps, taking a non-empty override in
place of `AGENTS.md` as Codex does, and it says which it found. An `AGENTS.md`,
`AGENTS.override.md` or `CLAUDE.md` below the root is not read unless a
`policy:` line in your `.cold-review.md` names it, so a finding one would
otherwise produce goes unpredicted. It is read-only by instruction and runs only
`git`, `test`, `readlink` and, where the session names a code graph, its query
commands, with `echo` printing each path probe's answer. It reads a path that a
changed line points at, and that the change did not touch, from what `HEAD`
records, and only the paths the changed lines name or a graph answer points at.
The session names a graph as it does for a fix pass, and the reviewer reads what
a graph points at before it reports from it. A
file whose name git prints escaped, holding a quote, a backslash or a control
character, is reported as changed and left unread, as is any listed path the
read could not reach. It leaves unopened a path that policy says not to open,
any path named `.env`, `.env.*`, `*.pem` or `*.key` whose name does not end
`.example`, and anything
under a `.env`, `.env.*` or `.ssh` directory, templates included. It reads a
link without following it, and probes every directory above a path as well, so
a folder replaced by a link out of the checkout is reported rather than read
through. That is a guard against an
accident, not containment. The subagent runs in your session and sees what your
session sees, so a secret kept under another name, or printed by a code graph,
can reach its transcript. If
that matters, do not run it on a checkout that holds live credentials.

Your project can add to it with a `.cold-review.md` at the root, read from the
base branch like the policy files, so a pull request cannot widen its own
review. Two headings, and nothing else is taken from the file:

```markdown
## Checks

- An exception the PR body lists that no test covers.
- A new endpoint with no rate limit.

## Paths

policy: docs/api-contract.md
policy: services/worker/CLAUDE.md
secret: deploy-key.json
open: .env.sample
```

A check says what to look for, and changes nothing about what may be read or
run. A `policy:` path is read from the base as a policy file, which is how a
rule below the root reaches the read at all; one the secrets rule still marks is
reported and left unread, like any other. A `secret:` name joins the rule above. An `open:`
name unmarks the name half of that rule only: a marked directory still marks
everything under it, and a path your policy says not to open stays unopened. An
`open:` line is your word that the name holds no secret, and the disclosure is
yours to accept, so name templates and never a live file.
A path that is absolute, or that climbs out with `..`, is reported and ignored.
Without the file, the reviewer behaves exactly as above.

### The stops

The loop stops and asks at these points:

1. **A host rule that differs.** Where your project's instructions state a rule
   differently from the skill's, the session stops and asks which applies.
2. **A review that is only replies.** Reviewers sometimes deliver a clean
   verdict, or a retraction, as a reply. Nothing in the text separates the two,
   so the session stops and asks you to read it. If it was a clean verdict, say
   so and a signoff is recorded for that head; if it was a finding, fix it and
   push.
3. **A limitation it cannot test**, as above. Accepting it is your call, and it
   becomes binding as a dated record landed on the base branch by its own PR,
   under `docs/decisions/`.
4. **The round check-in.** Every `REVIEW_ROUND_THRESHOLD` distinct reviewed
   heads per reviewer (default 10), the session stops: continue, merge, leave
   the PR open, or abandon. Saying "continue" is recorded on the PR, so the next
   check-in is a further threshold past that count.
5. **Codex is clean.** Merge on that signoff alone, or open the Copilot phase on
   the same head. The Codex-only merge is the narrower gate, not a looser one: it
   requires the head to *be* the commit Codex signed.
6. **Copilot is clean.** Merge, leave the PR open, or, only if the Copilot
   phase produced commits, ask Codex once more as fault tolerance over what it
   changed. Where the phase
   produced no commits, both signoffs name the same head and the pass is not
   offered.

   The body you supply is prose and is posted under your identity, so a line
   that reproduces one of the record markers a reader trusts from you —
   `**Review-Signoff:**`, `**Review-Signoff-Revoked:**`,
   `**Review-Pause-Acknowledged:**` — is refused rather than published: it would
   create the record it quotes. Indent it by four spaces or quote it inline with
   backticks; a fenced block does not help, since the readers scan the raw body.
   A body containing `@codex review` is refused wherever the comment is posted
   on its own, because any comment containing that text requests a pass. Where
   the loop writes the mention itself — the opening request with automatic
   review off, and a Codex round's summary — a body that already carries one is
   posted as it stands, so the loop never writes a second one above it. A
   mention indented or inside a fence triggers the pass just the same, which is
   why a body carrying one needs no help from the loop.
7. **A subagent's model and effort.** Before each cold read, implementation pass
   and fix pass, unless you trusted the plugin's picks, the session asks which
   model and effort the pass runs on. *Subagent model and effort* says what it
   offers.
8. **A review request or the merge.** Before the opening Codex request, before
   a round's fixes are pushed, and before the merge, unless you chose to always
   use the flow or have just answered the same question at a stop, the session
   asks whether to go ahead. *A session* above says what it offers.
9. **An implementation it cannot prove.** Where a large implementation pass
   cannot prove its change, the session stops and tells you what failed. No PR
   exists yet, so its continuation prompt names the branch and the stop.
   *A task you set* says how it gets there.
10. **A reviewer that does not answer.** Where Codex was requested again after
    two watches with no review and the new request also goes unanswered for two
    watches, or where Copilot goes unanswered for two watches, the session stops
    and tells you. No helper requests Copilot again within a round.

Every signoff is a `**Review-Signoff:**` comment on the PR naming the reviewer,
the head and, where the phase could read it, the time of the verdict it
answers, so a decision that arrives
tomorrow, or on another machine, costs nothing already done. A new session
reads the records back and resumes from the right stop.

### Running unattended

Export `WATCH_PR_AUTONOMOUS=1` and the session takes these answers at the decision
stops instead of asking, recording each on the PR as it would your word:

- **a host rule that differs**: keep the skill's rule;
- **a subagent's model and effort**: unless you trusted the plugin's picks, mark
  nothing, so the pass runs on the session's model and effort; unlike the
  others, this answer is not recorded on the PR;
- **a review request or the merge**: go ahead, as the loop does without the
  question; this answer is not recorded on the PR either;
- **the round check-in**: acknowledge and continue, so the record of a long loop
  stays on the PR;
- **Codex is clean**: merge on that signoff alone if Codex approved the opening
  request, otherwise open the Copilot phase; a session resumed at this stop opens
  the Copilot phase, or merges where a Copilot signoff already stands;
- **Copilot is clean**: merge if the phase produced no commits; otherwise run the
  fault-tolerance pass and merge on its signoff, with no third Copilot phase over
  the pass's own fixes.

It answers decisions, never readings: a review that is only replies, a
limitation it cannot test, a large implementation pass that cannot prove its
change, an unavailable reviewer, a reviewer that does not answer and every
failed or unreadable gate still stop, and a session stopped there resumes from
the records exactly as an attended one does. An unattended wait needs the
`Monitor` permission above.

**Always use the flow.** In an attended session, the questions before a review
or a merge, the stops where Codex or Copilot is clean and the model-and-effort
question each offer it. For the rest of the session it is the same as
`WATCH_PR_AUTONOMOUS=1` plus `WATCH_PR_TRUST_PICKS=1`: the session takes the
answers above without asking and marks every pass for the plugin's pick. It
lasts until the session ends, and a compaction keeps it. Always is those two
knobs: the session gives you the lines to add under `env` in your settings, and
does not write them.

```json
{ "env": { "WATCH_PR_AUTONOMOUS": "1", "WATCH_PR_TRUST_PICKS": "1" } }
```

Either way, the session still stops wherever an unattended one does.

### The merge gate

On your word, the session resolves the head once and evaluates every gate before
merging pinned to that head: each reviewer's verdict on the head that reviewer
judged, the reviewed range (every commit past the Codex signoff must be a Copilot
fix carrying a `Review-Phase: copilot` trailer), all checks and the base branch's
required checks on the merge target, no unresolved threads, and the round
boundary. A head that moved mid-gate is refused, not merged.

The merge uses `--admin` by default, a trade accepted for one case: a branch
that requires an approval no eligible account can provide, where neither
reviewer counts and dropping the flag removes the merge path rather than
tightening it. The trade-off is recorded in
[`docs/decisions/2026-08-06-merge-admin-default.md`](docs/decisions/2026-08-06-merge-admin-default.md).
Everywhere else set `REVIEW_MERGE_STRICT=1`: where the branch's rules are ones
the loop can satisfy, and always where the branch uses a merge queue, which the
default bypasses. GitHub then evaluates reviews, checks and conversations
itself, at merge time. With required checks, conversation resolution, zero
required approvals where no eligible approver exists, and bypass disallowed,
that evaluation is atomic. If GitHub refuses, the merge does not happen and you
decide.

After the merge, the session ends its message with a continuation prompt that
names the PR as merged, with nothing left to resume, and suggests that you start
the next PR in a fresh session; unattended, it says the same in its report, and
the loop for that PR ends there. Each turn reads the session's whole context
again, and that context grows with every PR the session drives, so a fresh
session per PR keeps each session's context, and so its usage, small.

## Configuration

**Export** these in the shell you start the session from. The helpers run as
separate processes, and a value merely assigned in your shell never reaches them.

| Variable | Default | Meaning |
| --- | --- | --- |
| `REVIEW_ROUND_THRESHOLD` | `10` | reviewed heads per reviewer between check-ins; `0` disables the pause |
| `REVIEW_MERGE_STRICT` | unset | `1` drops `--admin`, so GitHub enforces branch protection itself |
| `WATCH_PR_AUTONOMOUS` | unset | `1` takes the answers under *Running unattended* at the decision stops; every failure still stops |
| `WATCH_PR_TRUST_PICKS` | unset | `1` trusts the plugin's model and effort picks in every session: the session asks nothing before a cold read, an implementation pass or a fix pass and marks each for the plugin's pick, as *Subagent model and effort* says |
| `PR_CI_INTERVAL` | `30` | seconds between polls while the pushed head's checks run |
| `PR_CI_TIMEOUT` | `1800` | how long to wait for those checks before stopping rather than guessing |
| `PR_CI_GRACE` | `90` | how long a round-closing answer, green or no checks configured, must hold before it is believed, since a workflow registers a moment after the push |
| `PR_CI_PROBE_TIMEOUT` | `60` | bound on each `gh` call the check probe makes |
| `PR_WATCH_INTERVAL` | `30` | seconds between polls while waiting for a verdict |
| `PR_WATCH_TIMEOUT` | `600` | how long one watch waits for a verdict before reporting a timeout; a second timeout in a row on the same request has Codex requested again, and stops the loop for Copilot |
| `PR_WATCH_PROBE_TIMEOUT` | `60` | budget for each read the watch makes of the review state, one helper run of several `gh` calls; a read that stalls past it is retried afresh rather than run to the watch's timeout |
| `RB_SUITE_JOBS` | `4` | how many test files the pre-push self-check runs at once (contributors) |
| `REVIEW_BUS_REMOTE`, `REVIEW_BUS_OWNER`, `REVIEW_BUS_REPO` | derived from `origin` | override the repository identity (tests) |

There are no reviewer knobs: model, effort, exhaustiveness, automatic review and
credit use are Codex account and repository settings.

### Subagent model and effort

The plugin picks no model or effort for you. It ships one hooks module that can
set the model and effort of three kinds of subagent, a cold review, an
implementation pass and a fix pass, from the size of the work, and it logs one
line saying what it did. Every rung of its ladder ships as `ask`, and the module
acts only on a pass the session marks `(plugin pick)`, so it applies nothing you
did not choose. It needs a Claude Code build with function hooks, measured on
2.1.296; an older build does not run it, and every pass runs as the session made
the call.

**The session asks.** In an attended session, before each cold read,
implementation pass and fix pass, the session stops and asks you in chat. It
names the pass and its size, and offers the plugin's pick for that size, the
session's model at an effort it names, a lighter model at an effort it names,
trusting the plugin's picks for the rest of the session, trusting them always,
or always using the flow, as *Running unattended* says, each with one line on
what it costs or risks. A pass you give to the plugin's pick ends its
description with `(plugin pick)`, and the module sets its model and effort. A
pass you give a model or an effort carries it on the call, and the module leaves
that call as it was made.

**Trusting the picks.** Trust for this session lasts until the session ends,
and a compaction keeps it. Trust always is `WATCH_PR_TRUST_PICKS=1`: the session
gives you the line to add under `env` in your settings, and does not write it.

```json
{ "env": { "WATCH_PR_TRUST_PICKS": "1" } }
```

With either, the session asks nothing and marks every pass for the plugin's
pick.

**Unattended.** With `WATCH_PR_AUTONOMOUS=1` the session asks nothing. Unless
you trusted the picks, it marks nothing either, so each pass runs on the
session's model and effort, whatever a rung is set to, and nothing about it is
recorded on the PR.

**What each choice costs and risks.** For a rung left at `ask`, the plugin's
pick is the session's model at an effort the size sets, and for a large pass the
kind too. A pass run again from medium to large therefore keeps `high`, and gains
only what the failed pass reported. A defect a cold read or a fix pass misses
costs a reviewer round, which is the expensive part of the loop.

| Choice | What it costs | What it risks |
| --- | --- | --- |
| The pick for a small pass: the session's model at `medium` | the least of the three picks | a pass its tier undersells, such as one finding that needs a redesign, gets too little thought |
| The pick for a medium pass, and for a large fix or implementation pass: the session's model at `high` | more turns and tokens than `medium` | not compared with `medium` yet (#430); a medium cold read that needed a large one's thought |
| The pick for a large cold read: the session's model at `xhigh` | about one and a half times the turns and cache reads of `high`, and over twice the output | the gain is not proved; measured in #393 on Opus 5.5: of PRs of 200 to 999 changed lines, 76% passed Codex the first time against 41% at `high`, but the two levels ran in different weeks, and larger PRs showed no difference |
| `xhigh` for a large fix or implementation pass | about twice the turns of `high`, and 1.4 times in the one week both levels ran | spend with no measured gain; measured in #393 on Opus 5.5: over 104 PRs the reviewer rounds were no fewer than at `high`, though the two levels ran mostly in different weeks |
| `sonnet` for a small or a medium fix pass | less of the usage limit per token than a larger model; at the pick's effort for each size, against Opus as the session's model at `high`, about half the cache reads per small pass and a sixth fewer per medium one | a fix pass carries out an answer the session decided, and a wrong edit costs a round; measured in #389: over 79 PRs the rounds did not clearly separate it from Opus, but on PRs under 1,000 changed lines it took more rounds |
| The session's model at a lower effort | less than the pick | a missed defect, and the round it costs |
| `haiku` | the least of any model | not measured on this loop |

- **A cold review** is sized by the lines added and deleted against the merge
  base with the remote-tracking `origin/…` ref the session's prompt names
  first, else with `origin/HEAD`. Which names are refs is `git`'s answer: the
  module asks it for the remote's refs and takes the longest one written at
  that place, so nothing depends on the text that follows a name. A base the
  checkout has not fetched is not among them, and a fetched ref whose name
  begins it is taken in its place, so fetch the base before the read.
- **A fix pass** takes the tier the session names for it. The session decides
  the answer to each finding and then has a subagent make the edits, starting
  the subagent's description with `review-fix:` and `small`, `medium` or
  `large`, as in `review-fix: large, 2 findings`. It names the tier by the
  hardest finding, since one finding can need a redesign. Where it names no
  tier, the number of findings it states decides, as in
  `review-fix: 3 findings`.
- **An implementation pass** takes the tier the session names for it, on a fix
  pass's rungs. The session plans a task you set and then has a subagent carry
  it out, starting the subagent's description with `implement:` and the tier, as
  in `implement: medium`. Where it names no tier, the module leaves the call as
  made: a number states findings, which only a fix pass has. It shares the fix
  rungs, so a rung set for a fix pass applies to it too, though #389 measured
  fix passes only.

A call the module cannot size goes through as the session made it: a checkout
holding untracked files, which the reviewer reads and the measure does not
count; a `git` that fails or runs past ten seconds; a fix pass that names no
tier and states no number; an implementation pass that names no tier. So does
every other subagent. Edits the session makes itself, which it does where you
tell it to, are not subagent calls, so nothing sizes them. A call that sets its
own model or effort is left as made and is not sized, and so is every call not
marked `(plugin pick)`, whatever its rungs are set to, so no `git` runs for
either.

**In auto mode.** In the permission mode `auto`, Claude Code refuses an Agent
call that a hook has rewritten, measured on 2.1.348, so there the module
rewrites nothing. It refuses a marked call that it can size, and the reason
names the pass, its size and the values of its pick. The session sends the
same call again with exactly those values and without `(plugin pick)`, and
the module leaves that call as it was made. The module refuses no other call,
in auto mode or in any other mode. Where it cannot read the mode, it sets the
pick on the call as in any other mode.

Each kind has three rungs, and an implementation pass takes a fix pass's. The
install asks for them, and `/plugin configure watch-pr-skill` in a session, or
`claude plugin configure watch-pr-skill` from a shell, shows and sets them
afterwards:

| Option | Default | Meaning |
| --- | --- | --- |
| `reviewSmall`, `reviewMedium`, `reviewLarge` | `ask`, `ask`, `ask` | model and effort for a marked cold review of each size |
| `reviewSmallLines`, `reviewLargeLines` | `60`, `200` | small up to, and large from, this many changed lines |
| `fixSmall`, `fixMedium`, `fixLarge` | `ask`, `ask`, `ask` | model and effort for a marked fix or implementation pass of each tier |
| `fixSmallFindings`, `fixLargeFindings` | `1`, `4` | where the session names a fix pass no tier: small up to, and large from, this many findings |

The small bound is read first. Where a kind's two bounds overlap, a size at or
under the small bound is small whatever the large bound says, and the medium
rung is not used.

A rung is `ask` or `<model>/<effort>`, and either applies only to a pass marked
`(plugin pick)`, never to an unmarked one or one that sets its own model or
effort. At `ask` the module applies its recommendation, the picks above. A rung
you set takes the recommendation's place for that size, and so does a rung an
earlier install saved, such as the 2.14 defaults `default/medium` up to
`default/xhigh`: it no longer applies on its own. The model `default` leaves
the call's model alone, so no pass is sent to a model its account lacks. Name
`haiku`, `sonnet`, `opus` or `fable` to have the module pick the model too.

## Troubleshooting

- **`@codex` answers with a setup link.** The connector is not linked for this
  account. Link it; that reply is the diagnostic, not an empty review.
- **No review arrives.** Check `gh auth status`, that the mention is on the pull
  request rather than an issue, and that the repository is enabled on the Codex
  Code review settings page.
- **The review stops with a usage message.** The account hit its rate limit.
  Wait for the reset or turn on credit use in the Codex settings.
- **`--add-reviewer @copilot` fails.** Copilot review is not available to the
  repository. The session stops rather than skipping the pass; decide. GitHub can
  also accept the request and register nothing, as it does while the account's
  Copilot premium quota is spent; the helpers read the PR's review requests on
  both sides of the request and stop with "registered nothing" in the same way.
- **The session stops on a review with no findings listed.** The review was only
  replies. Read it and answer, as described under the stops.
- **A round stops with "the head you just pushed is RED".** Working as intended:
  the suite passing locally and the checks passing on the runner are different
  claims. Fix it and push again.
- **A round waits on pending checks.** It waits for them rather than reading
  "still running" as a pass. Raise `PR_CI_TIMEOUT` if your CI takes longer than
  thirty minutes, and export it.
- **`ABORT: setup failed`.** The `PR_SETUP status=error reason=…` line above it
  says why: the working directory could not be created, the checkout has no
  usable `origin`, or the storage refused. Setup works under `TMPDIR` where
  that is an absolute path and under `~/.watch-pr` otherwise, creating it, and
  retries a storage refusal once under `~/.watch-pr`; if both refused, point
  `TMPDIR` at a filesystem with room. `ABORT: setup failed; …/.watch-pr could not
  be created` means that directory could not be made. No `PR_SETUP` line at all otherwise means the helper
  never got to report: the run was interrupted, or the installation is missing
  `pr-setup.sh`. `pr-setup.sh` removes nothing it created,
  deliberately; the origin helper gives back only its own empty transport
  directory when it refuses before writing.
- **`ABORT: '…' is marked as carrying an access-control list or extended
  attributes`.** A directory on the way to setup's working directory carries an
  ACL entry that grants access, an entry it cannot parse, or entries that cannot
  be listed. On macOS the
  `group:everyone deny delete` entry every home carries, and the extended
  attributes on the system `TMPDIR`, pass, since neither grants anything; on
  Linux any ACL refuses, since GNU `ls` cannot list the entries. Point `TMPDIR`
  at a directory without one.
- **`ABORT: the origin read back is not a usable identity`.** Setup wrote the
  origin, but it is not a GitHub network transport the loop can address, or it
  spans more than one line. Fix `origin` and re-run.
- **`ABORT: the pin is not this checkout's origin`.** The origin read back from
  setup's file and the checkout's `origin` disagree: the command ran from a
  checkout of another repository, `origin` or the git configuration resolving it changed after
  setup, or the file was replaced after setup wrote it. Nothing was addressed.
  Run the command again from the checkout setup ran in, or start a new session.
- **Reviews go to the wrong repository.** The session is pinned to the `origin`
  of the checkout it started in. Start a new session in the intended checkout.
- **A stale review after a push.** The merge gate refuses a moved head. Post a
  fresh round summary and re-request.
- **"merge queued: the PR is OPEN, not MERGED".** The base branch uses a merge
  queue and `gh` reports success for joining it. Watch the PR until it merges.
  This happens under `REVIEW_MERGE_STRICT=1`; the default merge bypasses the
  queue.

## Contributing

`skills/watch-prs/SKILL.md` is the driver contract, `skills/watch-prs/scripts/`
holds the helpers, the shared libraries and one `test-<area>.sh` per file, and
`CLAUDE.md` holds the authoring rules. Run the pre-push self-check before every
push:

```
skills/watch-prs/scripts/pr-selfcheck.sh
```

It proves every variable the driver uses is assigned, every script parses and
has a test, no fixture races a `printf` into `grep`, and the whole suite passes.
In a Claude Code session, this checkout's `.claude/settings.json` runs it as a
hook before a `git push` or the round gate. Before the first review request of a
pull request and after each round's fixes, the cold reviewer reads the changes
the way the reviewers will; a finding that names a defect the change introduced
is fixed before the round is bought.

Start a session here with `claude --plugin-dir .` from the checkout to run the
working tree as the plugin, its skill, agent and hooks module, so the module
under development is the one that sizes the cold reads, implementation passes
and fix passes. Settings outside the checkout can change which copy a session
runs. The checkout's settings name no plugin. `.claude/agents/cold-reviewer.md`
links to `agents/cold-reviewer.md`, so that a session started without the flag
still reads the branch's brief rather than an installed release's.

CI runs the suite on Ubuntu with bash 5 and again on bash 3.2.57 with a
mac-shaped `PATH`, so a construct newer than 3.2 or a GNU-only tool on a path the
suite executes fails there before it reaches a macOS contributor. A path the
suite never takes, a GNU-only flag on a command both platforms have, and `\s` in
a `grep` pattern are review's job.

Every behaviour change ships its test in the same PR, proved to fail against the
unfixed code; every change to an installed file bumps the version and adds a
changelog entry, explaining the failure it fixes or, for a comment-only change,
what the comment now records. One issue per PR.

## License

GPL-2.0 — see [LICENSE](LICENSE).
