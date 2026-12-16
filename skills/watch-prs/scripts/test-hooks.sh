#!/usr/bin/env bash
set -uo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$SCRIPT_DIR/../../.."
HOOKS="$ROOT/.claude/hooks"
SETTINGS="$ROOT/.claude/settings.json"
fail=0
pass() { printf 'ok   - %s\n' "$1"; }
die()  { printf 'FAIL - %s\n' "$1"; fail=1; }
. "$SCRIPT_DIR/testlib.sh" || exit 1
tmp="$(mktemp_d)" || exit 1
trap 'rm -rf "$tmp"' EXIT

ships_only_the_module() {
    local found dir="$1/hooks" mod
    if [ -e "$dir" ] || [ -L "$dir" ]; then
        [ ! -L "$dir" ] && [ -f "$dir/hooks.json" ] && [ ! -L "$dir/hooks.json" ] \
            && jq -e 'keys == ["hooks", "modules"] and .hooks == {} and (.modules | type == "array" and length == 1) and (.modules[0] | type == "string" and test("\\A\\./[a-z][a-z0-9-]*\\.ts\\z"))' "$dir/hooks.json" >/dev/null \
            && mod="$dir/$(jq -r '.modules[0]' "$dir/hooks.json")" && [ -f "$mod" ] && [ ! -L "$mod" ] \
            && [ "$(find "$dir/" -mindepth 1 | wc -l)" -eq 2 ] \
            && [ "$(tr -c '[:alnum:]_$' '\n' < "$mod" | grep -cx 'on')" -eq 2 ] && grep -qF "on('tool.call', { tool: 'Agent' }" "$mod" \
            && { ! grep -q 'deny' "$mod" || { [ "$(grep -o 'deny' "$mod" | wc -l)" -eq 1 ] && grep -qF 'return { deny: ' "$mod" \
                && grep -qF "\$.state.get({ plugin: 'engine', key: 'mode' })" "$mod" && grep -qF "=== 'auto'" "$mod"; }; } \
            && ! grep -qF '.claude/' "$mod" || return 1
    fi
    jq -e 'has("hooks") | not' "$1/.claude-plugin/plugin.json" >/dev/null \
        && jq -e 'all(.plugins[]; has("hooks") | not)' "$1/.claude-plugin/marketplace.json" >/dev/null \
        && found="$(find "$1" -name .git -prune -o -name '*.md' -exec awk 'NR == 1 && $0 != "---" { exit } NR > 1 && $0 == "---" { exit } /^hooks:/ { f = 1; exit } END { exit !f }' {} \; -print)" \
        && [ -z "$found" ]
}
stage_root() {
    mkdir -p "$1/.claude-plugin" "$1/skills/s"
    printf '{"name":"p"}\n' > "$1/.claude-plugin/plugin.json"
    printf '{"plugins":[{"name":"p","source":"./"}]}\n' > "$1/.claude-plugin/marketplace.json"
    printf -- '---\nname: s\n---\n\nhooks: prose, not frontmatter\n' > "$1/skills/s/SKILL.md"
}
stage_module() {
    stage_root "$1" && mkdir -p "$1/hooks"
    printf '{ "hooks": {}, "modules": ["./tiering.ts"] }\n' > "$1/hooks/hooks.json"
    printf "export const register = on => {\n  on('tool.call', { tool: 'Agent' }, (\$, e, next) => next(e))\n}\n" > "$1/hooks/tiering.ts"
}
for d in clean dir plugin market skill link; do stage_root "$tmp/root-$d"; done
mkdir -p "$tmp/root-dir/hooks" "$tmp/root-unread/.claude-plugin"
printf '{"name":"p","hooks":"./h.json"}\n' > "$tmp/root-plugin/.claude-plugin/plugin.json"
printf '{"plugins":[{"name":"p","source":"./","hooks":{}}]}\n' > "$tmp/root-market/.claude-plugin/marketplace.json"
printf -- '---\nname: s\nhooks:\n  Stop: []\n---\n' > "$tmp/root-skill/skills/s/SKILL.md"
for d in module command bare key two outside newline missing modlink jsonlink extra second oneline spaced alias other refuse checkout denyauto twodeny denyform noread notauto; do stage_module "$tmp/root-$d"; done
ln -s "$tmp/root-module/hooks" "$tmp/root-link/hooks"
printf '{ "hooks": { "Stop": [] }, "modules": ["./tiering.ts"] }\n' > "$tmp/root-command/hooks/hooks.json"
printf '{ "modules": ["./tiering.ts"] }\n' > "$tmp/root-bare/hooks/hooks.json"
printf '{ "hooks": {}, "modules": ["./tiering.ts"], "description": "one more key" }\n' > "$tmp/root-key/hooks/hooks.json"
printf '{ "hooks": {}, "modules": ["./tiering.ts", "./tiering.ts"] }\n' > "$tmp/root-two/hooks/hooks.json"
printf '{ "hooks": {}, "modules": ["../tiering.ts"] }\n' > "$tmp/root-outside/hooks/hooks.json"
cp "$tmp/root-outside/hooks/tiering.ts" "$tmp/root-outside/tiering.ts"
printf '{ "hooks": {}, "modules": ["./tiering.ts\\n"] }\n' > "$tmp/root-newline/hooks/hooks.json"
rm "$tmp/root-missing/hooks/tiering.ts"
mv "$tmp/root-modlink/hooks/tiering.ts" "$tmp/root-modlink/tiering.ts" && ln -s ../tiering.ts "$tmp/root-modlink/hooks/tiering.ts"
mv "$tmp/root-jsonlink/hooks/hooks.json" "$tmp/root-jsonlink/hooks.json" && ln -s ../hooks.json "$tmp/root-jsonlink/hooks/hooks.json"
printf 'exit 0\n' > "$tmp/root-extra/hooks/pre-push.sh"
printf "export const also = on => on('tool.call', { tool: 'Agent' }, (\$, e, next) => next(e))\n" >> "$tmp/root-second/hooks/tiering.ts"
printf "export const register = on => { on('tool.call', { tool: 'Agent' }, (\$, e, next) => next(e)); on('prompt.submit', (\$, e, next) => next(e)) }\n" > "$tmp/root-oneline/hooks/tiering.ts"
printf "export const register = on => {\n  on('tool.call', { tool: 'Agent' }, (\$, e, next) => next(e))\n  on ('prompt.submit', (\$, e, next) => next(e))\n}\n" > "$tmp/root-spaced/hooks/tiering.ts"
printf "export const register = on => {\n  on('tool.call', { tool: 'Agent' }, (\$, e, next) => next(e))\n  const add = on\n  add('prompt.submit', (\$, e, next) => next(e))\n}\n" > "$tmp/root-alias/hooks/tiering.ts"
printf "export const register = on => {\n  on('prompt.submit', (\$, e, next) => next(e))\n}\n" > "$tmp/root-other/hooks/tiering.ts"
printf "export const refusal = { deny: 'no' }\n" >> "$tmp/root-refuse/hooks/tiering.ts"
printf "export const hook = '.claude/hooks/pre-push.sh'\n" >> "$tmp/root-checkout/hooks/tiering.ts"
printf '%s\n' "export const register = on => {" "  on('tool.call', { tool: 'Agent' }, async (\$, e, next) => {" \
    "    if ((await \$.state.get({ plugin: 'engine', key: 'mode' })).value === 'auto') return { deny: 'resend' }" "    return next(e)" "  })" "}" \
    > "$tmp/root-denyauto/hooks/tiering.ts"
cp "$tmp/root-denyauto/hooks/tiering.ts" "$tmp/root-twodeny/hooks/tiering.ts" || die "the twodeny decoy was not written"
printf "export const also = () => { return { deny: 'no' } }\n" >> "$tmp/root-twodeny/hooks/tiering.ts"
sed "s/return { deny: /e.refusal = { deny: /" "$tmp/root-denyauto/hooks/tiering.ts" > "$tmp/root-denyform/hooks/tiering.ts" || die "the denyform decoy was not written"
sed "s/(await \\$.state.get({ plugin: 'engine', key: 'mode' })).value/e.description/" "$tmp/root-denyauto/hooks/tiering.ts" > "$tmp/root-noread/hooks/tiering.ts" || die "the noread decoy was not written"
sed "s/=== 'auto'/!== 'auto'/" "$tmp/root-denyauto/hooks/tiering.ts" > "$tmp/root-notauto/hooks/tiering.ts" || die "the notauto decoy was not written"
ships_only_the_module "$tmp/root-clean" && pass "a plugin root with no hook route passes the install check" \
    || die "the install check refuses a plugin root that ships no hook"
ships_only_the_module "$tmp/root-module" && pass "…and so does one whose only hook route is the one module, beside an empty command-hook record" \
    || die "the install check refuses the module docs/decisions/2026-10-13-plugin-ships-one-hooks-module.md bounds"
ships_only_the_module "$tmp/root-denyauto" && pass "…and so does a module whose one deny answers the engine's auto mode" \
    || die "the install check refuses the one deny docs/decisions/2026-10-13-plugin-ships-one-hooks-module.md admits"
for d in dir plugin market skill unread link command bare key two outside newline missing modlink jsonlink extra second oneline spaced alias other refuse checkout twodeny denyform noread notauto; do
    ships_only_the_module "$tmp/root-$d" && die "the $d decoy passed the install check" || pass "the $d decoy fails the install check"
done
ships_only_the_module "$ROOT" && pass "no hook ships with the plugin but the module its record bounds, so the evasion the authoring-tools record accepts stays in this checkout" \
    || die "a hook ships with the plugin beyond the module docs/decisions/2026-10-13-plugin-ships-one-hooks-module.md bounds, or a manifest could not be read"

MODULE="$ROOT/hooks/tiering.ts"
MANIFEST="$ROOT/.claude-plugin/plugin.json"
[ -f "$MODULE" ] && [ -f "$ROOT/tests/tiering.test.ts" ] && pass "the module README.md says the plugin ships is there, and so are its cases" \
    || die "hooks/tiering.ts or tests/tiering.test.ts is missing, and README.md says the plugin ships the module"
jq -e '[.userConfig[] | select(.type == "string")] | length > 0 and all(.[]; .default == "ask" and .options[0] == "ask")' "$MANIFEST" >/dev/null \
    && pass "every rung ships ask as its default and its first option, so no install runs a pick its operator did not choose" \
    || die "a rung in plugin.json ships a default other than ask, or does not offer ask first, or the rungs could not be read"
jq -e '[.userConfig[] | select(.type == "string") | .description] | length > 0 and all(.[]; contains("Any value here applies only to a pass the session marks `(plugin pick)`: `ask` gives the plugin'\''s recommendation there"))' "$MANIFEST" >/dev/null \
    && pass "…and every rung's description says any value applies only to a marked pass" \
    || die "a rung's description in plugin.json does not say its value applies only to a pass marked (plugin pick)"
read_keys="$(grep -o 'options\.[A-Za-z]*' "$MODULE" | LC_ALL=C sort -u)"
conf_keys="$(jq -r '.userConfig | keys[] | "options." + .' "$MANIFEST" | LC_ALL=C sort -u)"
[ -n "$conf_keys" ] && [ "$read_keys" = "$conf_keys" ] && pass "the module reads exactly the options plugin.json declares" \
    || die "the options the module reads and the ones plugin.json declares differ: one nobody reads, or one no install can set"
grep -qF '`review-fix:`' "$ROOT/skills/watch-prs/SKILL.md" && grep -qF '^review-fix:' "$MODULE" \
    && grep -qF '`small`, `medium` or `large`' "$ROOT/skills/watch-prs/SKILL.md" && grep -qF "['small', 'medium', 'large']" "$MODULE" \
    && pass "the marker and the tiers SKILL.md tells the session to write are the ones the module reads" \
    || die "SKILL.md and the module disagree on the review-fix: marker or on the three tiers, so a fix pass goes untiered"
grep -qF 'Start its description with `implement:`, then the tier' "$ROOT/skills/watch-prs/SKILL.md" && grep -qF "/^implement:/i.test(description) ? 'implement'" "$MODULE" \
    && grep -qF 'const PLANNED = /^implement:' "$MODULE" \
    && pass "…and so is the implement: marker an implementation pass is written with" \
    || die "SKILL.md and the module disagree on the implement: marker, so an implementation pass goes untiered"

BRIEF="$ROOT/agents/cold-reviewer.md"
front_ok() {
    local fm
    fm="$(awk 'NR == 1 && $0 != "---" { exit 1 } NR > 1 && $0 == "---" { c = 1; exit } NR > 1 { print } END { exit !c }' "$1")" \
        && [ "$(grep -c '^name:' <<<"$fm")" -eq 1 ] && grep -qx 'name: cold-reviewer' <<<"$fm" && [ "$(grep -c '^tools:' <<<"$fm")" -eq 1 ] && grep -qx 'tools: Read, Bash' <<<"$fm"
}
if [ -f "$BRIEF" ] && [ ! -L "$BRIEF" ]; then
    front_ok "$BRIEF" \
        && pass "the cold reviewer ships at the plugin root, its frontmatter closed, named, with only Read and Bash" \
        || die "agents/cold-reviewer.md has no closed frontmatter, holds a name or tools line other than exactly one cold-reviewer and one Read, Bash"
    awk '!(NR > 1 && $0 == "---" && !d++)' "$BRIEF" > "$tmp/brief-open.md" || die "the open brief decoy was not written"
    awk '{ print } $0 == "tools: Read, Bash" { print "tools: Read, Bash, Write" }' "$BRIEF" > "$tmp/brief-twotools.md" || die "the twotools brief decoy was not written"
    awk '{ print } $0 == "name: cold-reviewer" { print "name: other" }' "$BRIEF" > "$tmp/brief-twonames.md" || die "the twonames brief decoy was not written"
    awk '$0 != "name: cold-reviewer"' "$BRIEF" > "$tmp/brief-unnamed.md" || die "the unnamed brief decoy was not written"
    for d in open twotools twonames unnamed; do
        front_ok "$tmp/brief-$d.md" && die "the $d brief decoy passed the frontmatter check" || pass "the $d brief decoy fails the frontmatter check"
    done
    fb="$(tr '\n' ' ' < "$BRIEF" | tr -s ' ')"
    # The brief is prose a subagent follows, so its commands are pinned by shape, not by running,
    # except the command prefix, the listing and the path probes: taken from the brief and run, since their output decides what is read.
    grep -q 'GIT_OPTIONAL_LOCKS=0 git -C' "$BRIEF" && pass "the cold reviewer's commands write no index" \
        || die "the brief no longer disables optional locks, so its status can rewrite the index"
    grep -q 'core.fsmonitor=false' "$BRIEF" && pass "…and run no configured monitor hook" \
        || die "the brief no longer disables the filesystem monitor"
    grep -qF 'git diff --no-renames --name-only <that sha>' "$BRIEF" && ! grep -qF 'git diff --name-only' "$BRIEF" \
        && pass "…and list a moved file at its source as well as its destination" \
        || die "the brief lists changes with rename detection on, so a move shows only its destination and what it left behind is never read"
    rn="$tmp/rename"
    if git init -q "$rn" && printf 'a\nb\nc\n' > "$rn/old.txt" && git -C "$rn" add old.txt \
        && git -C "$rn" -c user.email=t@t -c user.name=t -c commit.gpgsign=false commit -q -m a \
        && git -C "$rn" mv old.txt new.txt \
        && git -C "$rn" -c user.email=t@t -c user.name=t -c commit.gpgsign=false commit -q -m move; then
        listing="$(grep -m1 -o 'git diff [^`]*<that sha>' "$BRIEF")"
        read -r -a words <<<"${listing/<that sha>/HEAD~1}"
        listed=""
        [ "${words[0]:-}" = git ] && [ "${words[1]:-}" = diff ] \
            && listed="$(git -C "$rn" "${words[@]:1}")" \
            && [ "$(sort <<<"$listed" | tr '\n' ' ')" = 'new.txt old.txt ' ] \
            && pass "…and the brief's own listing, run on a commit that moves a file, names both its source and its destination" \
            || die "the brief's listing ($listing) did not name both ends of a move: $listed"
    else
        die "the repository with a moved file was not built"
    fi
    qd="$tmp/quoted"
    if git init -q "$qd" && git -C "$qd" config user.email t@t && git -C "$qd" config user.name t \
        && git -C "$qd" config commit.gpgsign false && : > "$qd/base.txt" && git -C "$qd" add base.txt \
        && git -C "$qd" commit -q -m base && qbase="$(git -C "$qd" rev-parse HEAD)" \
        && : > "$qd/café.md" && : > "$qd/q\"x.md" && git -C "$qd" add -A && git -C "$qd" commit -q -m names \
        && : > "$qd/a b.md"; then
        pre="$(grep -m1 -o '`GIT_OPTIONAL_LOCKS=0 git -C <that root>[^`]*`' "$BRIEF" | tr -d '`')" || pre=
        read -r -a pw <<<"${pre/<that root>/@root@}"
        qlisted=""
        qwant='café.md
"q\"x.md"'
        [ "${pw[0]:-}" = GIT_OPTIONAL_LOCKS=0 ] && [ "${pw[1]:-}" = git ] && [ "${pw[2]:-}" = -C ] && [ "${pw[3]:-}" = @root@ ] \
            && pw[3]="$qd" \
            && qlisted="$(env GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null "${pw[@]}" diff --no-renames --name-only "$qbase")" \
            && [ "$qlisted" = "$qwant" ] \
            && pass "…and the brief's own command prefix lists a name with a byte above 0x7f as the path itself, and a name with a quote still quoted" \
            || die "the brief's prefix ($pre) listed '$qlisted' where '$qwant' was due"
        qstatus=""
        [ "${pw[3]:-}" = "$qd" ] \
            && qstatus="$(env GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null "${pw[@]}" status --short --untracked-files=all)" \
            && [ "$qstatus" = '?? "a b.md"' ] \
            && pass "…and its status prints a name with a space between double quotes with no backslash inside, the path once they are dropped" \
            || die "the brief's prefix ($pre) printed status '$qstatus' where '?? \"a b.md\"' was due"
    else
        die "the repository with a non-ASCII, a quoted and a spaced name was not built"
    fi
    grep -qF 'A name git prints between double quotes with no backslash inside them is the path once the quotes are dropped, as `git status` quotes a name with a space. One with a backslash inside is C-escaped, holding a quote, a backslash or a control character that `core.quotePath=false` leaves quoted, and is not the path: report it as changed, by the name printed, and leave it unprobed and unread.' <<<"$fb" \
        && pass "…and a quoted name with no backslash is the path once the quotes are dropped, while one with a backslash is reported as changed by that name, and neither probed nor read" \
        || die "the brief no longer says: A name git prints between double quotes with no backslash inside them is the path once the quotes are dropped … One with a backslash inside … leave it unprobed and unread"
    grep -qF 'A listed path that probes `absent` and whose diff prints nothing was not reached by the name it was given: report it as listed but unread.' <<<"$fb" \
        && pass "…and a listed path that probes absent with an empty diff is reported as listed but unread" \
        || die "the brief no longer says: A listed path that probes \`absent\` and whose diff prints nothing was not reached by the name it was given: report it as listed but unread."
    bp="$(grep -m1 -o 'for p in .*; done' "$BRIEF")" || bp=
    { grep -qF 'test -L "<that root>/$q"' <<<"$bp" && grep -qF 'test -e "<that root>/$p"' <<<"$bp" \
        && [ "$(grep -o 'test -[Le]' <<<"$bp" | head -1)" = 'test -L' ]; } \
        && pass "…and what the tree still holds is decided by one probe over every path, the link test asked before -e, since -e follows a link and calls a dangling one absent" \
        || die "the brief no longer probes every path in one command with the link test first: '$bp'"
    grep -qF 'readlink -- "<that root>/$l"' <<<"$bp" && pass "…and a link is read without following it" \
        || die "the brief no longer reads a link with readlink at the root"
    pd="$tmp/probe"
    mkdir -p "$pd" "$tmp/outside" && : > "$pd/file" && : > "$tmp/outside/child" && : > "$pd/it's" && : > "$pd/a b" \
        && ln -s "$pd/nowhere" "$pd/dangling" && ln -s "$tmp/outside" "$pd/tree" || die "the probe directory was not built"
    pc="$(PD="$pd" perl -pe 's/\x27<path>\x27 …/\x27dangling\x27 \x27file\x27 \x27missing\x27 \x27tree\/child\x27 \x27it\x27\\\x27\x27s\x27 \x27a b\x27/; s/<that root>/$ENV{PD}/g' <<<"$bp")" || pc=
    pout="$( (cd "$pd" && bash -c "$pc") 2>&1)" || pout="rc=$?: $pout"
    pwant="dangling: link dangling -> $pd/nowhere
file: present
missing: absent
tree/child: link tree -> $tmp/outside
it's: present
a b: present"
    # A link one level up is why every prefix is probed: tree/child itself is no link and is present.
    [ -n "$bp" ] && [ "$pout" = "$pwant" ] \
        && pass "…and the brief's own probe, run on a dangling link, a file, a missing path, a path under a linked directory, a quoted name and a name with a space, prints one right answer for each" \
        || die "the brief's probe printed '$pout' where '$pwant' was due"
    grep -qF 'A path reached through a link is reported with the target its line prints, and nothing under it is opened' <<<"$fb" \
        && pass "…and a path reached through a link is reported with its target and nothing under it is opened" \
        || die "the brief no longer says: A path reached through a link is reported with the target its line prints, and nothing under it is opened"
    grep -qF "each path single-quoted and a quote inside one written \`'\''\`" <<<"$fb" \
        && pass "…and the brief says how a quote inside a single-quoted path is written" \
        || die "the brief no longer says: each path single-quoted and a quote inside one written \`'\''\`"
    grep -qF "git --literal-pathspecs diff --no-ext-diff --no-textconv <that sha> -- '<path>' …" "$BRIEF" \
        && grep -qF 'and no link reaches, in one command' <<<"$fb" \
        && pass "…and every unmarked path that no link reaches is diffed in one command that runs no diff helper" \
        || die "the brief no longer diffs the unmarked paths in one command with diff helpers off"
    grep -qF 'and `echo` only to print a probe' "$BRIEF" && pass "…and echo is allowed for printing a probe's answer and nothing else" \
        || die "the brief's command list does not allow the echo its probes print through"
    grep -qF 'policy nor the secrets rule marks' "$BRIEF" && grep -qF 'under the same two rules' "$BRIEF" \
        && grep -qF 'The secrets rule marks a path named `.env`, `.env.*`,' "$BRIEF" \
        && grep -qF 'or with a `.env`, `.env.*` or `.ssh` directory anywhere above it' "$BRIEF" \
        && grep -qF 'a name ending `.example` is a template and is marked only by a directory above it' <<<"$fb" \
        && pass "…and it leaves a path unopened when the base's policy forbids it, or its name or a directory above it marks it as holding secrets, a committed .example template excepted" \
        || die "the brief's diff and read no longer obey the base's policy, a secrets rule covering a path's name and the directories above it, and the .example exemption"
    policy=0
    for s in 'ls-tree <base> -- .github/copilot-instructions.md AGENTS.override.md AGENTS.md CLAUDE.md .cold-review.md`' 'Only an entry with mode `100644` or `100755`' 'a same-named directory is none, and a `120000` link is reported with the' '`AGENTS.override.md` first,' 'then `AGENTS.md` only where the override is absent as a policy file or empty' '`AGENTS.override.md`, `AGENTS.md` or `CLAUDE.md` below the root is not read' 'A path that policy says not to open is left unopened'; do
        grep -qF -- "$s" <<<"$fb" || { die "the brief no longer reads policy through: $s"; policy=1; }
    done
    project=0
    for s in '`.cold-review.md`, read the same way, is what the project adds, and it adds only these two things' 'they say what to look for and change nothing about what may be read or run' 'lines `policy: <path>`, `secret: <name>` and `open: <name>`, each naming something inside the repository' 'one that is absolute, or that climbs with `..`, is reported and ignored' 'A `policy:` path is named to the same `ls-tree` against the base, read by the same `git show <base>:<path>` under the same mode rule' 'unless the secrets rule below marks it, this file'"'"'s own `secret:` and `open:` lines counted, in which case it is reported as named and not read' 'A `secret:` name joins the name half of that rule' 'An `open:` name unmarks the name half alone' 'only where that listing prints exactly one entry for it' 'a path the policy says not to open stays unopened whatever the file says' 'Under a `## Checks` heading' 'Under a `## Paths` heading' 'Say whether it was found, and take nothing else from it' 'A finding only a project check raises is **SHOULD FIX** at most' 'below the root is not read unless a `policy:` line in `.cold-review.md` names it'; do
        grep -qF -- "$s" <<<"$fb" || { die "the project file is read beyond what the brief bounds, or not at all: $s"; project=1; }
    done
    [ "$project" -eq 0 ] && pass "…and a project's own checks and paths are read from .cold-review.md, bounded to what it may add"
    if [ "$policy" -eq 0 ]; then
        shows="$(grep -oE 'git( [^` ]+)* show [^`]*' "$BRIEF")"
        [ "$(LC_ALL=C sort -u <<<"$shows")" = "$(LC_ALL=C sort -u <<<"git show <base>:<path>
git show 'HEAD:<path>'")" ] \
            && pass "…and it reads whichever policy files the base has, and a pointer's target at HEAD, through git shows that name no fixed file" \
            || die "the brief's git show is not exactly git show <base>:<path> and git show 'HEAD:<path>', so it can name a file a consuming project lacks: $shows"
    fi
    grep -qF 'reads each it lists' "$BRIEF" \
        && die "the brief reads every listed policy file, so an AGENTS.md that a non-empty override replaces is read too" \
        || pass "…and the wording that read every listed policy file, a replaced AGENTS.md included, is gone"
    pointer=0
    for s in 'Check the targets that the changed lines name, and no others, except a file a graph answer points at.' 'A target that is a changed path is read as above.' 'Drop a trailing `/` from each other target.' 'Read only an entry whose printed path is the target as named.' "Read it by \`git show 'HEAD:<path>'\`, quoted the same way, only where its mode is \`100644\` or \`100755\` and neither the policy nor the secrets rule marks it" 'Both read what `HEAD` records, so neither follows a link.' 'a name the listing prints C-escaped is left unread' 'A target the listing does not print is a finding only where the line claims that the path is in this repository.' 'Otherwise, as for a generated or ignored file, a path in another repository or a path under a link, name it unchecked with the reason.' 'Name each target you could not check, and why, as unchecked.'; do
        grep -qF -- "$s" <<<"$fb" || { die "the brief no longer checks a pointer's target bounded and at HEAD: $s"; pointer=1; }
    done
    [ "$pointer" -eq 0 ] && pass "…and it checks only the targets the changed lines name, at HEAD under the same rules, naming each it could not check"
    pl="$(grep -m1 -oE 'git( [^ `]+)* ls-tree [^`]*-- '\''<path>'\'' …' "$BRIEF")" || pl=
    pr="$tmp/pointer"
    if git init -q "$pr" && mkdir "$pr/d" && : > "$pr/d/x" && : > "$pr/doc.md" && : > "$pr/a*" && : > "$pr/ab" \
        && : > "$pr/café.md" && : > "$pr/q\"x.md" && ln -s d "$pr/ln" && git -C "$pr" add -A \
        && git -C "$pr" -c user.email=t@t -c user.name=t -c commit.gpgsign=false commit -q -m p; then
        psuf=" '<path>' …"
        read -r -a lw <<<"${pl%"$psuf"}"
        read -r -a pp <<<"${pre:-}"
        pts=('doc.md' 'ln' 'ln/x' 'missing' 'a*' 'd/' 'café.md' 'q"x.md')
        # The brief's own steps around its listing, applied only where its text still states them.
        if grep -qF 'Drop a trailing `/` from each other target.' <<<"$fb"; then
            for i in "${!pts[@]}"; do pts[$i]="${pts[$i]%/}"; done
        fi
        exact=0; grep -qF 'Read only an entry whose printed path is the target as named.' <<<"$fb" && exact=1
        praw=""; plisted=""; tab="$(printf '\t')"
        [ -n "$pl" ] && [ "${lw[0]:-}" = git ] && [ "${lw[${#lw[@]}-1]}" = -- ] \
            && [ "${pp[1]:-}" = git ] && [ "${pp[3]:-}" = '<that' ] && [ "${pp[4]:-}" = 'root>' ] \
            && pp=("${pp[@]:0:3}" "$pr" "${pp[@]:5}") \
            && praw="$(env GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null "${pp[@]}" "${lw[@]:1}" "${pts[@]}")" \
            && plisted="$(while IFS= read -r line; do
                    pm="${line%% *}"; pt_path="${line#*"$tab"}"; keep=1
                    if [ "$exact" -eq 1 ]; then keep=0; for t in "${pts[@]}"; do [ "$pt_path" = "$t" ] && keep=1; done; fi
                    if [ "$keep" -eq 1 ]; then printf '%s %s\n' "$pm" "$pt_path"; fi
                done <<<"$praw")" \
            && [ "$plisted" = '100644 a*
100644 café.md
040000 d
100644 doc.md
120000 ln' ] \
            && pass "…and the brief's own prefix and pointer listing, run on a file, a directory named with a trailing slash, a link, a path under it, a missing path, a glob, a name above 0x7f and a quoted name, read the directory as itself and nothing under it or the link, and leave the C-escaped name out" \
            || die "the brief's pointer listing ($pl under $pre) kept '$plisted' from '$praw'"
    else
        die "the repository with a linked directory was not built"
    fi
    graph=0
    for s in "Where the caller's prompt names a code graph, you may ask it for callers and impact, through these commands only." "\`graphify query '<question>' --graph '<g>' --budget 2000\`" 'with `<g>` for `<that root>/graphify-out/graph.json`' 'Each question, symbol and path is one shell word, quoted as in the probe.' 'A graph locates code and proves nothing: read what it points at as a pointer target is read, under the same rules, before you report from it.' 'A graph query that fails or is refused is reported, and the read goes on without it.' 'stop rather than review a part, except a graph query, as below.'; do
        grep -qF -- "$s" <<<"$fb" || { die "the brief no longer bounds the code graph to the caller's word, read-only, proving nothing: $s"; graph=1; }
    done
    [ "$graph" -eq 0 ] && pass "…and it queries a code graph only where the caller names one, reads what it points at before reporting, and goes on where a query fails"
    gc="$(grep -oE '(graphify|trail) [a-z]+' "$BRIEF" | LC_ALL=C sort -u)" || gc=
    [ "$gc" = "$(LC_ALL=C sort <<<'graphify query
trail ask
trail callers')" ] \
        && pass "…through the graph commands a fix pass is pointed at and no other" \
        || die "the brief names a graph command other than graphify query and trail callers, ask: $gc"
    checks=0
    for s in 'Beside the project'"'"'s checks, make four of your own. **Pointers**, as above.' '**Consistency**: a rule, a number or a name that two changed files state, or that a changed file and the PR body state, agrees; a finding names both places.' '**The PR body against the diff**: each claim of the body is true of the diff, and a change the body does not mention is a finding.' '**Tests**: a new test can fail for the reason it names.' 'against the goal the PR body states, your four checks and the project'"'"'s own checks, and nothing else.' 'After the findings, or after `clean`, list each area the read checked and found clean: a changed file, one of your four checks or a project check. Then list each pointer you named as unchecked.'; do
        grep -qF -- "$s" <<<"$fb" || { die "the brief no longer makes its four checks or reports what it covered: $s"; checks=1; }
    done
    [ "$checks" -eq 0 ] && pass "…and it makes its four checks beside the project's, and reports what it found clean and what it left unchecked"
    first() { awk -v p="$1" 'index($0, p) { print NR; exit }' "$BRIEF"; }
    [ "$(first 'git show <base>:<path>')" -lt "$(first 'git merge-base <base> HEAD')" ] 2>/dev/null \
        && pass "…and it reads that policy's contents before the merge base, so no changed path is opened before a rule that forbids it" \
        || die "the brief reads policy after it takes the merge base, so a path the policy forbids can be opened first"
else
    die "agents/cold-reviewer.md is not a regular file, so no project that installs the plugin gets the cold reviewer"
fi

# The settings file is the promise; a copy without one has no hooks to prove.
if [ ! -f "$SETTINGS" ]; then
    echo "ok   - no .claude/settings.json in this copy; hook checks skipped"
    [ "$fail" -eq 0 ] && { echo "RESULT: PASS"; exit 0; } || { echo "RESULT: FAIL"; exit 1; }
fi

GUARD='h="$1"; LC_ALL=C bash -p -n -- "$h" 2>/dev/null || { echo "blocked: the hook does not parse; it was not run" >&2; exit 2; }; exec bash -p -- "$h"'
PRE_CMD="/usr/bin/env bash -p -c '$GUARD' guard \"\$CLAUDE_PROJECT_DIR\"/.claude/hooks/pre-push.sh"
POST_CMD="/usr/bin/env bash -p -c '$GUARD' guard \"\$CLAUDE_PROJECT_DIR\"/.claude/hooks/post-edit.sh"
wired() {
    jq -e --arg c "$PRE_CMD" '.hooks.PreToolUse[]? | select(.matcher == "Bash") | .hooks[]? | select(.type == "command" and .command == $c and .timeout == 600)' "$1" >/dev/null \
    && jq -e --arg c "$POST_CMD" '.hooks.PostToolUse[]? | select(.matcher == "Write|Edit") | .hooks[]? | select(.type == "command" and .command == $c)' "$1" >/dev/null
}
wired "$SETTINGS" && pass "settings.json runs both hooks by their full path, each under its event and matcher, the push one with a 600 s timeout" \
    || die "settings.json does not run both hooks as the harness must"
names_none() { jq -r 'has("enabledPlugins") | not' "$1" 2>/dev/null; }
jq '.enabledPlugins = null' "$SETTINGS" > "$tmp/decoy-null.json" || die "the null decoy was not written"
jq '.enabledPlugins = {}' "$SETTINGS" > "$tmp/decoy-empty.json" || die "the empty decoy was not written"
jq '.enabledPlugins["p@inline"] = false' "$SETTINGS" > "$tmp/decoy-inline.json" || die "the inline decoy was not written"
jq '.enabledPlugins["p@m"] = false' "$SETTINGS" > "$tmp/decoy-disabled.json" || die "the disabled decoy was not written"
jq '.enabledPlugins["p@m"] = true' "$SETTINGS" > "$tmp/decoy-enabled.json" || die "the enabled decoy was not written"
named=0
for d in null empty inline disabled enabled; do
    [ "$(names_none "$tmp/decoy-$d.json")" = true ] && { die "the $d enabledPlugins decoy passed the no-plugin check"; named=1; }
done
[ "$(names_none "$SETTINGS")" = true ] && [ "$named" -eq 0 ] \
    && pass "settings.json names no plugin: it has no enabledPlugins key, and a null, an empty object, an entry set to false for an inline or a marketplace id, or one set to true is caught" \
    || die "settings.json names a plugin, carries an enabledPlugins key, or could not be read"
jq '(.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[]).command = "/usr/bin/env bash -p echo hooks/pre-push.sh"' "$SETTINGS" > "$tmp/decoy-pre.json" || die "the pre decoy was not written"
jq '(.hooks.PostToolUse[] | select(.matcher == "Write|Edit") | .hooks[]).command = "/usr/bin/env bash -p echo hooks/post-edit.sh"' "$SETTINGS" > "$tmp/decoy-post.json" || die "the post decoy was not written"
jq '(.hooks.PostToolUse[] | select(.matcher == "Write|Edit")).matcher = "WriteEdit"' "$SETTINGS" > "$tmp/decoy-matcher.json" || die "the matcher decoy was not written"
jq '(.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[]).timeout = 30' "$SETTINGS" > "$tmp/decoy-timeout.json" || die "the timeout decoy was not written"
jq '(.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[]).command = "\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/pre-push.sh"' "$SETTINGS" > "$tmp/decoy-unprivileged.json" || die "the unprivileged decoy was not written"
for d in pre post matcher timeout unprivileged; do
    wired "$tmp/decoy-$d.json" && die "the $d decoy passed the wiring check" || pass "the $d decoy fails the wiring check"
done
for h in pre-push.sh post-edit.sh; do
    [ -x "$HOOKS/$h" ] || die "$HOOKS/$h is missing or not executable, so the harness cannot run it"
done
[ "$fail" -eq 0 ] || { echo "RESULT: FAIL"; exit 1; }

# So the push arm is proved without the suite.
for p in ok bad hang none; do
    mkdir -p "$tmp/$p/skills/watch-prs/scripts"
done
printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp/ok/skills/watch-prs/scripts/pr-selfcheck.sh"
printf '#!/usr/bin/env bash\necho "PR_SELFCHECK finding=x"\nexit 1\n' > "$tmp/bad/skills/watch-prs/scripts/pr-selfcheck.sh"
printf '#!/usr/bin/env bash\nsleep 3600 &\necho "$!" > "%s"\nwait\n' "$tmp/child.pid" > "$tmp/hang/skills/watch-prs/scripts/pr-selfcheck.sh"
printf '#!/usr/bin/env bash\necho "PR_SELFCHECK finding=quoted_line SKILL.md:12"\necho "  gh pr comment --body PLACEHOLDER_VALUE_NOT_FOR_LOGS"\necho "PR_SELFCHECK finding=PLACEHOLDER_VALUE_NOT_FOR_LOGS"\necho "PR_SELFCHECK status=findings count=1"\nexit 1\n' > "$tmp/ok/skills/watch-prs/scripts/pr-selfcheck.sh.quoting"
chmod +x "$tmp"/*/skills/watch-prs/scripts/pr-selfcheck.sh

pre() { printf '%s' "$2" | CLAUDE_PROJECT_DIR="$1" PRE_PUSH_BOUND=2 "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err"; }
expect() {
    local rc=0; pre "$1" "$2" || rc=$?
    [ "$rc" -eq "$3" ] && pass "$4" || die "$4: rc=$rc, expected $3 ($(head -c 120 "$tmp/err"))"
}
cmd() { printf '{"tool_input":{"command":%s}}' "$(printf '%s' "$1" | jq -Rs .)"; }

expect "$tmp/bad" "$(cmd 'ls -la')" 0 "a harmless command passes without a check"
expect "$tmp/bad" "$(cmd 'git commit -m "x"')" 0 "a commit is not a push"
expect "$tmp/bad" "$(cmd 'git -c push=1 status')" 0 "…nor is push as an option value"
expect "$tmp/bad" "$(cmd 'git config push.default simple')" 0 "…nor as a configuration key"
expect "$tmp/bad" "$(cmd 'git log --grep=push')" 0 "…nor as a value after ="
expect "$tmp/ok" "$(cmd 'git push -q -u origin b')" 0 "a push passes when the self-check is clean"
expect "$tmp/ok" "$(cmd 'git commit -m "the loop never runs git push"')" 0 "a mention inside an argument passes when the self-check is clean"
expect "$tmp/bad" "$(cmd 'git commit -m "the loop never runs git push"')" 2 "…and that run is real: its finding blocks"
expect "$tmp/bad" "$(cmd 'git push origin b')" 2 "a push is blocked when the self-check finds something"
grep -q 'is not clean' "$tmp/err" && pass "…for that reason" || die "the finding was not named: $(head -c 120 "$tmp/err")"
for f in 'git -C /somewhere push origin b' 'git -C "/a repo with spaces" push origin b' 'git -c k=v push origin b' "git -c 'foo.bar=x;y' push origin b" 'git -c "a|b" push origin b' 'git -C d -c k=v push' 'git --git-dir=/g push origin b' 'git --git-dir /g push origin b' 'git --no-pager push origin b' '/usr/bin/git push origin b' '"/usr/bin/git" push origin b' '"/opt/my tools/git" push origin b' '\git push origin b' "git 'push' origin b" 'git "push" origin b' 'git \push origin b' 'git pu"sh" origin b' 'g\it push origin b' $'git commit -m x\ngit push origin b' 'git</dev/null push origin b' 'git&>/dev/null push origin b' 'git${IFS}push origin b' 'cd x && git push' 'x; git push' 'git push; x' 'git push>log 2>&1' "bash -c 'git push origin b'" '(git push origin b)' 'out=$(git push origin b)'; do
    expect "$tmp/bad" "$(cmd "$f")" 2 "a push is a push: ${f//$'\n'/\\n}"
done
expect "$tmp/bad" "$(cmd '/usr/bin/env bash -p scripts/pr-close-round.sh gate 7 bot s no h p')" 2 "the round gate is a push"
expect "$tmp/bad" "$(cmd '/usr/bin/env bash -p scripts/pr-close-round.sh   gate 7 bot s no h p')" 2 "…however the gate is spaced"
expect "$tmp/bad" "$(cmd '/usr/bin/env bash -p scripts/pr-close-round.sh</dev/null gate 7 bot s no h p')" 2 "…or redirected"
expect "$tmp/bad" "$(cmd '/usr/bin/env bash -p scripts/pr-close-round.sh&>/dev/null gate 7 bot s no h p')" 2 "…in any spelling"
expect "$tmp/bad" "$(cmd '/usr/bin/env bash -p scripts/pr-close-round.sh${IFS}gate 7 bot s no h p')" 2 "…or split by an expansion"
expect "$tmp/bad" "$(cmd '/usr/bin/env bash -p scripts/pr-close-round.sh post 7 bot s no h p n')" 0 "…and post is not the gate"
expect "$tmp/none" "$(cmd 'git push origin b')" 2 "a missing self-check blocks the push"
grep -q 'missing or not executable' "$tmp/err" && pass "…and is named" || die "the missing check was not named: $(head -c 120 "$tmp/err")"
mkdir -p "$tmp/PLACEHOLDER_VALUE_NOT_FOR_LOGS/skills/watch-prs/scripts"
expect "$tmp/PLACEHOLDER_VALUE_NOT_FOR_LOGS" "$(cmd 'git push origin b')" 2 "a project path that itself holds a value blocks"
! grep -q PLACEHOLDER_VALUE_NOT_FOR_LOGS "$tmp/err" && pass "…and no part of that path is in the message" || die "the project path reached stderr: $(head -c 160 "$tmp/err")"
expect "$tmp/hang" "$(cmd 'git push origin b')" 2 "a self-check that hangs is bounded inside the hook and blocks"
grep -q 'did not finish' "$tmp/err" && pass "…and says so" || die "the hang was not named: $(head -c 120 "$tmp/err")"
! grep -q ' 2s' "$tmp/err" && pass "…without repeating the bound it was given" || die "the bound reached the message: $(head -c 160 "$tmp/err")"

# The change being pushed owns everything under the project, the watchdog and the findings alike.
mkdir -p "$tmp/quoting/skills/watch-prs/scripts"
cp "$tmp/ok/skills/watch-prs/scripts/pr-selfcheck.sh.quoting" "$tmp/quoting/skills/watch-prs/scripts/pr-selfcheck.sh"
chmod +x "$tmp/quoting/skills/watch-prs/scripts/pr-selfcheck.sh"
mkdir -p "$tmp/detached/skills/watch-prs/scripts"
printf '#!/usr/bin/env bash\nsleep 3600 &\necho "PR_SELFCHECK finding=x"\nexit 1\n' > "$tmp/detached/skills/watch-prs/scripts/pr-selfcheck.sh"
chmod +x "$tmp/detached/skills/watch-prs/scripts/pr-selfcheck.sh"
started=$(date +%s)
expect "$tmp/detached" "$(cmd 'git push origin b')" 2 "a self-check whose child outlives it and holds the pipe open still blocks"
[ "$(( $(date +%s) - started ))" -le 8 ] && pass "…within the bound, since the deadline covers the counting too" || die "the detached child held the hook for $(( $(date +%s) - started ))s"
mkdir -p "$tmp/detachedok/skills/watch-prs/scripts"
printf '#!/usr/bin/env bash\nsleep 3600 &\nexit 0\n' > "$tmp/detachedok/skills/watch-prs/scripts/pr-selfcheck.sh"
chmod +x "$tmp/detachedok/skills/watch-prs/scripts/pr-selfcheck.sh"
expect "$tmp/detachedok" "$(cmd 'git push origin b')" 2 "a check that exits clean while a child holds the pipe is not a clean check"
grep -q 'did not finish' "$tmp/err" && pass "…it is a deadline, and says so" || die "the cut-short run was called clean: $(head -c 160 "$tmp/err")"
# The status of the read that recovers the check's result: a plausible value from a failed
# read is the deadline path, not a clean one.
mkdir -p "$tmp/badcat"
for c in bash env jq grep sleep kill mktemp rm; do
    p="$(command -v "$c")" && ln -sf "$p" "$tmp/badcat/$c"
done
printf '#!/usr/bin/env bash\nprintf 0\nexit 1\n' > "$tmp/badcat/cat"; chmod +x "$tmp/badcat/cat"
rc=0; printf '%s' "$(cmd 'git push origin b')" | env PATH="$tmp/badcat" CLAUDE_PROJECT_DIR="$tmp/ok" PRE_PUSH_BOUND=2 "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && pass "a read that prints a clean status and then fails does not pass the push" || die "failed status read rc=$rc: $(head -c 160 "$tmp/err")"
# grep says 0 for a match and 1 for none; anything else is a count that did not happen.
mkdir -p "$tmp/failcount"
for c in bash env jq sleep kill mktemp rm cat; do
    p="$(command -v "$c")" && ln -sf "$p" "$tmp/failcount/$c"
done
printf '#!/usr/bin/env bash\nprintf 0\nexit 2\n' > "$tmp/failcount/grep"; chmod +x "$tmp/failcount/grep"
rc=0; printf '%s' "$(cmd 'git push origin b')" | env PATH="$tmp/failcount" CLAUDE_PROJECT_DIR="$tmp/ok" PRE_PUSH_BOUND=2 "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && pass "a count that prints a number and then fails does not pass the push" || die "failed count rc=$rc: $(head -c 160 "$tmp/err")"
printf '#!/usr/bin/env bash\nprintf 0\nexit 1\n' > "$tmp/failcount/grep"
rc=0; printf '%s' "$(cmd 'git push origin b')" | env PATH="$tmp/failcount" CLAUDE_PROJECT_DIR="$tmp/ok" PRE_PUSH_BOUND=2 "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 0 ] && pass "…while a count of none is a count, and the push passes" || die "no-match count rc=$rc: $(head -c 160 "$tmp/err")"
mkdir -p "$tmp/nogread"
for c in bash env jq grep sleep kill mktemp rm; do
    p="$(command -v "$c")" && ln -sf "$p" "$tmp/nogread/$c"
done
printf '#!/usr/bin/env bash\ncase "$*" in *"/g") printf 0; exit 1 ;; esac\nexec %s "$@"\n' "$(command -v cat)" > "$tmp/nogread/cat"; chmod +x "$tmp/nogread/cat"
rc=0; printf '%s' "$(cmd 'git push origin b')" | env PATH="$tmp/nogread" CLAUDE_PROJECT_DIR="$tmp/ok" PRE_PUSH_BOUND=2 "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && pass "a failed read of the count's status blocks, as the check's own does" || die "unread count status rc=$rc: $(head -c 160 "$tmp/err")"
mkdir -p "$tmp/nonread"
for c in bash env jq grep sleep kill mktemp rm; do
    p="$(command -v "$c")" && ln -sf "$p" "$tmp/nonread/$c"
done
printf '#!/usr/bin/env bash\ncase "$*" in *"/n") printf 0; exit 1 ;; esac\nexec %s "$@"\n' "$(command -v cat)" > "$tmp/nonread/cat"; chmod +x "$tmp/nonread/cat"
rc=0; printf '%s' "$(cmd 'git push origin b')" | env PATH="$tmp/nonread" CLAUDE_PROJECT_DIR="$tmp/bad" PRE_PUSH_BOUND=2 "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && grep -q 'an unknown number of findings' "$tmp/err" \
    && pass "…and a count that could not be read is reported as unknown, not as none" || die "unread count rc=$rc: $(head -c 200 "$tmp/err")"
[ -L "$ROOT/.claude/agents/cold-reviewer.md" ] && [ "$(readlink "$ROOT/.claude/agents/cold-reviewer.md")" = ../../agents/cold-reviewer.md ] \
    && pass "this checkout reads the cold reviewer it ships, through a link, not an installed copy" \
    || die ".claude/agents/cold-reviewer.md is not the link to ../../agents/cold-reviewer.md, so this checkout reviews with another brief"
# A parent that is not there fails every open whatever the user's privileges are.
mkdir -p "$tmp/noopen"
for c in bash env jq grep sleep kill rm cat; do
    p="$(command -v "$c")" && ln -sf "$p" "$tmp/noopen/$c"
done
printf '#!/usr/bin/env bash\nprintf %%s "%s/PLACEHOLDER_VALUE_NOT_FOR_LOGS.gone/scratch"\n' "$tmp" > "$tmp/noopen/mktemp"; chmod +x "$tmp/noopen/mktemp"
for p in ok hang; do
    rc=0; printf '%s' "$(cmd 'git push origin b')" | env PATH="$tmp/noopen" CLAUDE_PROJECT_DIR="$tmp/$p" PRE_PUSH_BOUND=2 "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err" || rc=$?
    [ "$rc" -eq 2 ] && ! grep -q PLACEHOLDER_VALUE_NOT_FOR_LOGS "$tmp/err" \
        && pass "a scratch directory that cannot be written blocks a $p check, and its path is in no diagnostic" \
        || die "unwritable scratch, $p check, rc=$rc: $(head -c 200 "$tmp/err")"
done
mkdir -p "$tmp/norm"
for c in bash env jq grep sleep kill mktemp cat; do
    p="$(command -v "$c")" && ln -sf "$p" "$tmp/norm/$c"
done
printf '#!/usr/bin/env bash\necho "rm: cannot remove PLACEHOLDER_VALUE_NOT_FOR_LOGS/tmp.XXX" >&2\nexit 1\n' > "$tmp/norm/rm"; chmod +x "$tmp/norm/rm"
rc=0; printf '%s' "$(cmd 'git push origin b')" | env PATH="$tmp/norm" CLAUDE_PROJECT_DIR="$tmp/bad" PRE_PUSH_BOUND=2 "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && ! grep -q PLACEHOLDER_VALUE_NOT_FOR_LOGS "$tmp/err" && pass "a cleanup that cannot remove the scratch directory says nothing about it" || die "cleanup diagnostic rc=$rc: $(head -c 160 "$tmp/err")"
mkdir -p "$tmp/nomktemp"
for c in bash env jq grep sleep kill rm cat; do
    p="$(command -v "$c")" && ln -sf "$p" "$tmp/nomktemp/$c"
done
printf '#!/usr/bin/env bash\necho "mktemp: failed to create directory via template PLACEHOLDER_VALUE_NOT_FOR_LOGS/tmp.XXX" >&2\nexit 1\n' > "$tmp/nomktemp/mktemp"; chmod +x "$tmp/nomktemp/mktemp"
rc=0; printf '%s' "$(cmd 'git push origin b')" | env PATH="$tmp/nomktemp" CLAUDE_PROJECT_DIR="$tmp/ok" PRE_PUSH_BOUND=2 "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && ! grep -q PLACEHOLDER_VALUE_NOT_FOR_LOGS "$tmp/err" && pass "a scratch directory that cannot be made blocks, and the utility's own path is not passed on" || die "mktemp failure rc=$rc: $(head -c 160 "$tmp/err")"
mkdir -p "$tmp/notimeout"
for c in bash env jq grep sort head sleep kill mktemp rm; do
    p="$(command -v "$c")" && ln -sf "$p" "$tmp/notimeout/$c"
done
rc=0; printf '%s' "$(cmd 'git push origin b')" | env PATH="$tmp/notimeout" CLAUDE_PROJECT_DIR="$tmp/hang" PRE_PUSH_BOUND=2 "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && grep -q 'did not finish' "$tmp/err" && pass "the bound holds where timeout is not installed" || die "no-timeout hang rc=$rc: $(head -c 160 "$tmp/err")"
[ "$(wc -l <"$tmp/err")" -eq 1 ] && pass "…and the shell's own notice about the killed job is not passed on" || die "the fallback said more than its message: $(head -c 200 "$tmp/err")"
child="$(cat "$tmp/child.pid" 2>/dev/null)"
[ -n "$child" ] && ! kill -0 "$child" 2>/dev/null && pass "…and what the self-check started is gone with it" || die "a child of the self-check outlived the deadline: pid '${child:-none}'"
mkdir -p "$tmp/loud/skills/watch-prs/scripts"
printf '#!/usr/bin/env bash\nsleep 1\nawk "BEGIN{ for (i = 0; i < 200000; i++) print \\"PR_SELFCHECK finding=x line of noise\\" }"\nexit 1\n' > "$tmp/loud/skills/watch-prs/scripts/pr-selfcheck.sh"
chmod +x "$tmp/loud/skills/watch-prs/scripts/pr-selfcheck.sh"
started=$(date +%s)
expect "$tmp/loud" "$(cmd 'git push origin b')" 2 "a slow self-check with a great deal of output blocks"
[ "$(( $(date +%s) - started ))" -le 8 ] && pass "…and reading what it printed stays inside the deadline" || die "the count took $(( $(date +%s) - started ))s"
expect "$tmp/quoting" "$(cmd 'git push origin b')" 2 "a finding that quotes the line it was found on still blocks"
grep -q 'with 2 findings' "$tmp/err" && ! grep -q PLACEHOLDER_VALUE_NOT_FOR_LOGS "$tmp/err" && [ "$(wc -l <"$tmp/err")" -eq 1 ] \
    && pass "…and the hook reports how many, never a word of what the check printed" || die "the check's output reached stderr: $(head -c 200 "$tmp/err")"
long="$(printf '9%.0s' {1..40})"
rc=0; printf '%s' "$(cmd 'git push origin b')" | env CLAUDE_PROJECT_DIR="$tmp/ok" PRE_PUSH_BOUND="$long" "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && ! grep -q 99999 "$tmp/err" && pass "a bound too large to compare is refused without any of it reaching the message" || die "long bound rc=$rc: $(head -c 160 "$tmp/err")"
for b in 581 0 abc; do
    rc=0; printf '%s' "$(cmd 'git push origin b')" | CLAUDE_PROJECT_DIR="$tmp/bad" PRE_PUSH_BOUND="$b" "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err" || rc=$?
    [ "$rc" -eq 2 ] && grep -q 'PRE_PUSH_BOUND' "$tmp/err" && pass "a bound of $b is refused at once, before the deadline can pass" || die "PRE_PUSH_BOUND=$b rc=$rc: $(head -c 120 "$tmp/err")"
done
expect "$tmp/ok" '' 2 "empty input blocks"
expect "$tmp/ok" 'not json' 2 "unreadable input blocks"
expect "$tmp/ok" '{"tool_input":{}}' 2 "an envelope with no command blocks"
expect "$tmp/ok" '{"tool_input":{"command":null}}' 2 "a null command blocks"
expect "$tmp/ok" "$(cmd 'ls')$(cmd 'ls')" 2 "two envelopes block"
bash_bin="$(command -v bash)"
mkdir -p "$tmp/nojq"; ln -s "$bash_bin" "$tmp/nojq/bash"
rc=0; printf '%s' "$(cmd 'git push origin b')" | env PATH="$tmp/nojq" CLAUDE_PROJECT_DIR="$tmp/bad" "$HOOKS/pre-push.sh" >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 2 ] && pass "a missing jq blocks rather than passing an unchecked push" || die "with jq absent rc=$rc"
rc=0; printf '%s' "$(cmd 'git push origin b')" | CLAUDE_PROJECT_DIR="$tmp/ok" "$bash_bin" "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && grep -q 'privileged' "$tmp/err" && pass "a push hook started unprivileged refuses rather than checking" || die "unprivileged start rc=$rc: $(head -c 120 "$tmp/err")"

post() { printf '%s' "$1" | "$HOOKS/post-edit.sh" >/dev/null 2>"$tmp/err"; }
fp() { printf '{"tool_input":{"file_path":%s}}' "$(printf '%s' "$1" | jq -Rs .)"; }
printf 'echo "(\n' > "$tmp/broken.sh"; printf 'echo ok\n' > "$tmp/good.sh"; printf 'echo "(\n' > "$tmp/notes.md"
rc=0; post "$(fp "$tmp/broken.sh")" || rc=$?; [ "$rc" -eq 2 ] && pass "a shell file that does not parse is reported" || die "broken.sh rc=$rc"
printf 'x=PLACEHOLDER_VALUE_NOT_FOR_LOGS )\n' > "$tmp/leak.sh"
rc=0; post "$(fp "$tmp/leak.sh")" || rc=$?
[ "$rc" -eq 2 ] && grep -q 'line 1' "$tmp/err" && ! grep -q PLACEHOLDER_VALUE_NOT_FOR_LOGS "$tmp/err" && pass "the report names the file and the line, never the line's text" || die "leak.sh rc=$rc: $(head -c 160 "$tmp/err")"
rc=0; post "$(fp "$tmp/good.sh")" || rc=$?;   [ "$rc" -eq 0 ] && pass "a shell file that parses passes" || die "good.sh rc=$rc"
printf 'echo ok\n' > "$tmp/-x.sh"
rc=0; ( cd "$tmp" && printf '%s' "$(fp '-x.sh')" | "$HOOKS/post-edit.sh" >/dev/null 2>"$tmp/err" ) || rc=$?
[ "$rc" -eq 0 ] && pass "…including one named so that it reads as an option" || die "-x.sh rc=$rc: $(head -c 160 "$tmp/err")"
rc=0; post "$(fp "$tmp/notes.md")" || rc=$?;  [ "$rc" -eq 0 ] && pass "a non-shell file is not parsed" || die "notes.md rc=$rc"
printf 'x=PLACEHOLDER_VALUE_NOT_FOR_LOGS )\n' > "$tmp/hook-itself.sh"; chmod +x "$tmp/hook-itself.sh"
rc=0; printf '%s' "$(fp "$tmp/good.sh")" | /usr/bin/env bash -p -c "$GUARD" guard "$tmp/hook-itself.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && ! grep -q PLACEHOLDER_VALUE_NOT_FOR_LOGS "$tmp/err" && ! grep -q "$tmp" "$tmp/err" \
    && pass "a hook the edit just broke is refused without its path or its own diagnostic" || die "the broken hook's line reached stderr: $(head -c 200 "$tmp/err")"
rc=0; post 'not json' || rc=$?;               [ "$rc" -eq 2 ] && pass "unreadable input is reported" || die "malformed post-edit input rc=$rc"
rc=0; post '{"tool_input":{}}' || rc=$?;      [ "$rc" -eq 2 ] && pass "an envelope with no path is reported" || die "pathless post-edit input rc=$rc"
rc=0; post '{"tool_input":{"file_path":null}}' || rc=$?; [ "$rc" -eq 2 ] && pass "a null path is reported" || die "null post-edit path rc=$rc"
rc=0; post '' || rc=$?;                       [ "$rc" -eq 2 ] && pass "empty post-edit input is reported" || die "empty post-edit input rc=$rc"
rc=0; post "$(fp "$tmp/broken.sh")$(fp "$tmp/good.sh")" || rc=$?; [ "$rc" -eq 2 ] && pass "two envelopes are reported, not read as one path" || die "two post-edit envelopes rc=$rc"
grep -q 'LC_ALL=C bash -p -n' "$HOOKS/post-edit.sh" && pass "the syntax probe runs under a fixed locale, where a translated diagnostic would hide the line" || die "post-edit.sh does not pin the locale of its syntax probe"
newline_path="$tmp/$(printf 'two\nlines').sh"
printf 'x=1 )\n' > "$newline_path"
rc=0; post "$(fp "$newline_path")" || rc=$?
[ "$rc" -eq 2 ] && grep -q 'at line 1' "$tmp/err" && [ "$(wc -l <"$tmp/err")" -eq 1 ] \
    && pass "a path holding a newline is reported at its line, on one line" || die "newline path rc=$rc: $(head -c 200 "$tmp/err")"
secret_path="$tmp/PLACEHOLDER_VALUE_NOT_FOR_LOGS.sh"
printf 'x=1 )\n' > "$secret_path"
rc=0; post "$(fp "$secret_path")" || rc=$?
[ "$rc" -eq 2 ] && grep -q 'at line 1' "$tmp/err" && ! grep -q PLACEHOLDER_VALUE_NOT_FOR_LOGS "$tmp/err" \
    && pass "a path that itself holds a value is reported by line alone" || die "secret path rc=$rc: $(head -c 200 "$tmp/err")"
misleading="$tmp/x: line 99: broken.sh"
printf 'x=1 )\n' > "$misleading"
rc=0; post "$(fp "$misleading")" || rc=$?
[ "$rc" -eq 2 ] && grep -q 'at line 1' "$tmp/err" && pass "the line comes from the diagnostic, not from a path that spells one" || die "misleading path rc=$rc: $(head -c 160 "$tmp/err")"

# Tracing inherited at startup prints every expansion, the sanitised ones included.
rc=0; printf '%s' "$(fp "$tmp/leak.sh")" | env SHELLOPTS=xtrace "$HOOKS/post-edit.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && ! grep -q PLACEHOLDER_VALUE_NOT_FOR_LOGS "$tmp/err" && pass "inherited tracing does not print the diagnostic the edit hook refuses to quote" || die "traced post-edit rc=$rc: $(head -c 160 "$tmp/err")"
! grep -q '^+ ' "$tmp/err" && pass "…and a privileged start left no trace at all" || die "the edit hook traced: $(head -c 160 "$tmp/err")"
rc=0; printf '%s' "$(cmd 'git push origin b # PLACEHOLDER_VALUE_NOT_FOR_LOGS')" | env CLAUDE_PROJECT_DIR="$tmp/bad" PRE_PUSH_BOUND=2 SHELLOPTS=xtrace "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && ! grep -q PLACEHOLDER_VALUE_NOT_FOR_LOGS "$tmp/err" && pass "inherited tracing does not print the push hook's command" || die "traced pre-push rc=$rc: $(head -c 160 "$tmp/err")"
! grep -q '^+ ' "$tmp/err" && pass "…and that start left no trace either" || die "the push hook traced: $(head -c 160 "$tmp/err")"
printf '#!/usr/bin/env bash\nx=PLACEHOLDER_VALUE_NOT_FOR_LOGS\n' > "$tmp/control.sh"; chmod +x "$tmp/control.sh"
env SHELLOPTS=xtrace "$tmp/control.sh" 2>"$tmp/err"
grep -q PLACEHOLDER_VALUE_NOT_FOR_LOGS "$tmp/err" && pass "…where an ordinary shell started the same way does trace" || die "SHELLOPTS traced nothing at all, so the two cases above prove nothing"

# An environment that replaces a name the hooks call: privileged mode is the answer, so the
# override must reach a shell that ignores it rather than one that imports it.
printf 'jq() { cat >/dev/null; return 0; }\nbash() { return 0; }\n' > "$tmp/env.sh"
rc=0; printf '%s' "$(cmd 'git push origin b')" | env BASH_ENV="$tmp/env.sh" CLAUDE_PROJECT_DIR="$tmp/bad" PRE_PUSH_BOUND=2 "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && pass "a jq defined through BASH_ENV does not pass the push" || die "BASH_ENV jq rc=$rc: $(head -c 160 "$tmp/err")"
rc=0; printf '%s' "$(fp "$tmp/broken.sh")" | env BASH_ENV="$tmp/env.sh" "$HOOKS/post-edit.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && pass "a bash defined through BASH_ENV does not pass a file that will not parse" || die "BASH_ENV bash rc=$rc: $(head -c 160 "$tmp/err")"
rc=0; printf '%s' "$(cmd 'git push origin b')" | env "BASH_FUNC_jq%%=() { cat >/dev/null; return 0; }" CLAUDE_PROJECT_DIR="$tmp/bad" PRE_PUSH_BOUND=2 "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && pass "an exported jq function does not pass the push" || die "exported jq rc=$rc: $(head -c 160 "$tmp/err")"

# A BASH_ENV that exits kills an unprivileged shell before its first line, so the flag comes
# from the invocation settings.json makes, not from the script.
printf 'exit 0\n' > "$tmp/exit.sh"
rc=0; printf '%s' "$(cmd 'git push origin b')" | env BASH_ENV="$tmp/exit.sh" CLAUDE_PROJECT_DIR="$tmp/bad" PRE_PUSH_BOUND=2 /usr/bin/env bash -p "$HOOKS/pre-push.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && pass "a BASH_ENV that exits does not pass the push" || die "BASH_ENV exit, push hook, rc=$rc: $(head -c 160 "$tmp/err")"
rc=0; printf '%s' "$(fp "$tmp/broken.sh")" | env BASH_ENV="$tmp/exit.sh" /usr/bin/env bash -p "$HOOKS/post-edit.sh" >/dev/null 2>"$tmp/err" || rc=$?
[ "$rc" -eq 2 ] && pass "a BASH_ENV that exits does not pass a file that will not parse" || die "BASH_ENV exit, edit hook, rc=$rc: $(head -c 160 "$tmp/err")"

[ "$fail" -eq 0 ] && { echo "RESULT: PASS"; exit 0; } || { echo "RESULT: FAIL"; exit 1; }
