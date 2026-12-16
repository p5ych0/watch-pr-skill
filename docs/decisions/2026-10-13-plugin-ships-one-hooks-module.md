# Decision: the plugin ships one hooks module, and it gates nothing

**Date:** 2026-10-13
**Status:** accepted
**Decided by:** the repository operator, in session, on the measurements below
**Raised in:** #365
**Amended:** 2026-10-24, #415, so that its purpose names the implementation pass 2.17.0
added, and the marked-only rule 2.15.0 set
**Amended:** 2026-12-16, #426, so that the module may answer one call with
a refusal: in the permission mode `auto` the engine refuses a call a hook rewrites, so every
marked pass failed there, and the module now names its pick in a refusal instead

The plugin may ship one function-hooks module at its root, named by `hooks/hooks.json`. It
exists to pick the model and effort of the loop's own subagents, the cold reviewer, a
delegated fix pass and an implementation pass, from the size of the work, on a call the
session marks `(plugin pick)`. It runs in the session of every operator who installs the
plugin, which is what `docs/decisions/2026-09-07-authoring-tools-not-boundaries.md` ruled
out when it said no hook installs. That rule was written about the checkout's hooks and
still holds for them. This record is the one exception to it, and the exception's bounds.

## What is accepted

- **A hook runs in every installing session.** It is the plugin's own module, not one of the
  checkout's authoring hooks. Nothing under `.claude/hooks/` ships, so the text match the
  2026-09-07 record accepts as evadable stays in this checkout.
- **It fails open.** The module rewrites two arguments of an Agent call, `model` and
  `effort`, and gates nothing: every proof, mutation and gate of the loop is a privileged
  helper's. A hook that throws is skipped and the call goes through as its caller made it,
  and so does a call the module cannot size, the session did not mark, or that sets its own
  model or effort. Losing the module costs a subagent run at the model and effort it would
  have had with no module, which is what every run cost before one existed. A module that
  failed closed would stop a cold read on a fault that is not the change's.
- **In auto mode it tells instead of rewriting.** Where the engine's permission mode reads
  exactly `auto`, a marked call the module can size and pick for is refused, and the reason
  names the pass, its size and tier, and the values to send the same call again with,
  without the mark. The call sent again sets its own values, so the module
  leaves it as called. This is the one deny the module may answer. It never refuses an
  unmarked call, a call that sets its own model or effort, or a call it cannot size, and a
  mode it cannot read is not `auto`: the call is rewritten as in any other mode. The refusal
  costs the session one more call, where the rewrite cost every marked pass in auto mode.
- **The API under it is early access.** Function hooks may change between releases of the
  CLI. A module that no longer loads is the fail-open case above, and the loop runs untiered.
- **The suite pins its shape, not its behaviour.** The module is TypeScript run by the CLI's
  own engine. It needs nothing installed on the operator's machine, and CI has no CLI to run
  it with. `test-hooks.sh` holds the bounds below as source assertions, and the module's own
  cases run under `claude plugin test` wherever the CLI is present.

## The bounds, each held by `test-hooks.sh`

- `hooks/` is a directory, not a link, holding `hooks.json` and the one module it names and
  nothing else.
- `hooks.json` is exactly an empty `hooks` record and one `modules` entry, a `.ts` file
  beside it. No command hook can ship through it.
- The module registers one hook, `tool.call` for `Agent`, and names nothing under
  `.claude/`. Its text holds at most one `deny`, the engine's spelling of a refusal. Where it
  holds one, that one is spelled `return { deny: `, and the text also reads the engine's mode
  as `$.state.get({ plugin: 'engine', key: 'mode' })` and compares it `=== 'auto'`.
- Neither manifest declares hooks, and no Markdown file's frontmatter does.

A plugin root with no `hooks/` at all passes too.

The suite asks these of the module's text and parses nothing. The registrar's name, `on`,
appears in it twice, where it is received and where it is called, so a second call is caught
whatever its spacing, and so is an alias; the one call is spelled for `tool.call` and
`Agent`. A module written to walk past a question, through `arguments` or a renamed
parameter, is an author evading the fixture, and no question asked of text withstands that.
It is review's to catch, in a module short enough to read whole, and `claude plugin
validate` prints what the engine itself reads the module to hook.

That the module refuses only a marked call it can size, and only in auto mode, is a
behaviour, and text cannot hold it. Nor can text hold that the one deny sits in the auto-mode
branch. The module's own cases hold both under `claude plugin test`: in any other mode, and
where the mode cannot be read, every call they stage reaches the tool; in auto mode every
call but a marked one they size does.

## What it cost to learn

The empty `hooks` record is not decoration. A staged plugin root, validated by four builds
of the CLI:

| `hooks/hooks.json` | 2.0.76 | 2.1.100 | 2.1.200 | 2.1.296 |
| --- | --- | --- | --- | --- |
| `{ "modules": ["./tiering.ts"] }` | not read | fails, `hooks: Invalid input: expected record, received undefined` | fails, the same | passes |
| `{ "hooks": {}, "modules": ["./tiering.ts"] }` | not read | passes | passes | passes, and the module is read |

Without the record, every install on a build that predates function hooks carries a hooks
file that build rejects. With it those builds read an empty record and run no module.

Staged under `claude plugin test` on 2.1.296, a hook that throws is skipped and the call
reaches the tool with the model and effort its caller set.

On the same staged root, `claude plugin validate` on 2.1.296 prints the engine's own reading
of the module, one line for what it hooks: `./tiering.ts hooks: tool.call{tool=Agent}`.

On 2.1.348, in the permission mode `auto`, a script made an Agent call that the module
rewrote with `next({ ...e, ...pick })`. The engine refused it: "Permission denied for Agent:
This Agent call was NOT run. Auto mode checks each piece of code as a whole before it starts,
and that check does not cover this call." The same call, unmarked and with its own effort
set, ran. An allow rule `Agent` in `permissions.allow` did not change the refusal.

## What does not change

- No command hook installs, from this checkout or anywhere else. A `hooks` key in either
  manifest, a `hooks` record in `hooks.json` that is not empty, or a `hooks:` line in a
  Markdown file's frontmatter is a finding.
- A second module, a second hook in the module, a hook on anything but an Agent call, or a
  hook that refuses one other than the auto-mode answer above, is outside this record and
  needs its own.
- The helpers stay the only thing that proves, mutates or gates. A change that moves a
  decision of the loop into the module is a finding whatever this record says.
