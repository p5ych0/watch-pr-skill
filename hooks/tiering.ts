import type { EngineInterface, Register } from 'claude-code'

const MODELS = ['haiku', 'sonnet', 'opus', 'fable'] as const
const EFFORTS = ['low', 'medium', 'high', 'xhigh', 'max'] as const
const TIERS = ['small', 'medium', 'large'] as const

type Kind = 'review' | 'fix' | 'implement'
type Choice = { model?: (typeof MODELS)[number]; effort: (typeof EFFORTS)[number] }
type Tier = (typeof TIERS)[number]
type Size = { text: string } & ({ count: number } | { tier: Tier })

const PROBE_MS = 10_000
const REMOTES = 'refs/remotes/'
const STATED = /^review-fix:\s*(?:([a-z]+)|(\d+))(?![\w-])/i
// A count states findings, and an implementation pass has none.
const PLANNED = /^implement:\s*([a-z]+)(?![\w-])/i
const MARKED = /\(plugin pick\)\s*$/i
const RECOMMENDED: Record<Tier, Choice> = {
  small: { effort: 'medium' },
  medium: { effort: 'high' },
  large: { effort: 'high' },
}
const RECOMMENDED_REVIEW: Record<Tier, Choice> = { ...RECOMMENDED, large: { effort: 'xhigh' } }

const counted = (count: number, noun: string) => `${count} ${noun}${count === 1 ? '' : 's'}`

const isOneOf = <T extends string>(list: readonly T[], value: string | undefined): value is T =>
  list.some(item => item === value)

function pickOf(value: unknown): Choice | undefined {
  const [model, effort] = String(value).split('/')
  if (!isOneOf(EFFORTS, effort)) return undefined
  if (model === 'default') return { effort }
  return isOneOf(MODELS, model) ? { model, effort } : undefined
}

export function chooseFor(configured: unknown, recommended: Choice): Choice | undefined {
  return configured === 'ask' ? recommended : pickOf(configured)
}

function kindOf(type: string | undefined, description: string): Kind | undefined {
  // A fork inherits its parent's model and effort whatever the call says.
  if (type === 'fork') return undefined
  if (type === 'cold-reviewer' || type?.endsWith(':cold-reviewer')) return 'review'
  if (/^review-fix\b/i.test(description)) return 'fix'
  return /^implement:/i.test(description) ? 'implement' : undefined
}

async function git($: EngineInterface, args: readonly string[], emptyAt?: number): Promise<string | undefined> {
  const ran = await $.process.run(['git', '-c', 'core.fsmonitor=false', ...args], {
    env: { GIT_OPTIONAL_LOCKS: '0' },
    timeoutMs: PROBE_MS,
  })
  if (ran.exitCode === emptyAt) return ''
  return ran.exitCode === 0 && !ran.isStdoutTruncated ? ran.stdout : undefined
}

// Text cannot say where a ref's name ends and the prose after it begins, so the names are git's.
function namedRef(listed: string, prompt: string): string | undefined {
  let named: { at: number; ref: string } | undefined
  for (const line of listed.split('\n')) {
    const ref = line.startsWith(REMOTES) ? line.slice(REMOTES.length) : ''
    const at = ref === '' ? -1 : prompt.indexOf(ref)
    if (at === -1) continue
    if (named === undefined || at < named.at || (at === named.at && ref.length > named.ref.length)) {
      named = { at, ref }
    }
  }
  return named?.ref
}

async function changed($: EngineInterface, prompt: string): Promise<Size | undefined> {
  // The reviewer reads untracked files, and the numstat below counts none of them.
  if ((await git($, ['ls-files', '--others', '--exclude-standard', '--', ':/'])) !== '') return undefined
  const listed = await git($, ['for-each-ref', '--format=%(refname)', `${REMOTES}origin/`])
  if (listed === undefined) return undefined
  for (const ref of new Set([namedRef(listed, prompt) ?? 'origin/HEAD', 'origin/HEAD'])) {
    // Status 1 is git's answer that the two share no ancestor; any other failure is an error.
    const base = (await git($, ['merge-base', `${REMOTES}${ref}`, 'HEAD'], 1))?.trim()
    if (base === '') continue
    if (base === undefined || !/^[0-9a-f]{40,64}$/.test(base)) return undefined
    const stat = await git($, ['diff', '--numstat', '--no-renames', '--no-ext-diff', '--no-textconv', base])
    if (stat === undefined) return undefined
    const rows = stat.split('\n').filter(row => row !== '')
    const lines = rows.reduce((sum, row) => {
      const [added, deleted] = row.split('\t')
      return sum + (Number(added) || 0) + (Number(deleted) || 0)
    }, 0)
    return { count: lines, text: `${counted(lines, 'changed line')} in ${counted(rows.length, 'file')}` }
  }
  return undefined
}

async function modeOf($: EngineInterface): Promise<string | undefined> {
  return (await $.state.get({ plugin: 'engine', key: 'mode' })).value
}

function stated(kind: Kind, description: string): Size | undefined {
  const [, word, digits] = (kind === 'implement' ? PLANNED : STATED).exec(description) ?? []
  const tier = word?.toLowerCase()
  if (isOneOf(TIERS, tier)) return { tier, text: 'tier named by the session' }
  const count = Number(digits)
  return count > 0 ? { count, text: counted(count, 'finding') } : undefined
}

export const register: Register = (on, options) => {
  const fix = {
    name: 'review fix',
    smallMax: Number(options.fixSmallFindings),
    largeMin: Number(options.fixLargeFindings),
    small: options.fixSmall,
    medium: options.fixMedium,
    large: options.fixLarge,
    recommended: RECOMMENDED,
  }
  const ladder = {
    review: {
      name: 'cold review',
      smallMax: Number(options.reviewSmallLines),
      largeMin: Number(options.reviewLargeLines),
      small: options.reviewSmall,
      medium: options.reviewMedium,
      large: options.reviewLarge,
      recommended: RECOMMENDED_REVIEW,
    },
    fix,
    implement: { ...fix, name: 'implementation' },
  }

  on('tool.call', { tool: 'Agent' }, async ($, e, next) => {
    const kind = kindOf(e.subagent_type, e.description)
    if (kind === undefined) return next(e)

    const rung = ladder[kind]
    if (e.model !== undefined || e.effort !== undefined) {
      $.ui.log(`${$.plugin.name}: ${rung.name} left as called, the call sets its own model or effort`)
      return next(e)
    }
    if (!MARKED.test(e.description)) {
      $.ui.log(`${$.plugin.name}: ${rung.name} left as called, not marked for a plugin pick`)
      return next(e)
    }

    // A git that cannot run, or outlives its bound, ends the sizing: the next probe would wait as long.
    const size = kind === 'review' ? await changed($, e.prompt).catch(() => undefined) : stated(kind, e.description)
    if (size === undefined) {
      $.ui.log(`${$.plugin.name}: ${rung.name} left as called, its size could not be measured`)
      return next(e)
    }

    const tier =
      'tier' in size ? size.tier : size.count <= rung.smallMax ? 'small' : size.count >= rung.largeMin ? 'large' : 'medium'
    const pick = chooseFor(rung[tier], rung.recommended[tier])
    if (pick === undefined) {
      $.ui.log(`${$.plugin.name}: ${rung.name}, ${size.text} (${tier}): left as called, no pick chosen`)
      return next(e)
    }

    const chosen = pick.model === undefined ? `${pick.effort} effort` : `${pick.model} at ${pick.effort} effort`
    const sized = `${$.plugin.name}: ${rung.name}, ${size.text} (${tier})`
    // Auto mode refuses a call this hook rewrites and runs one its caller set, so the pick goes back in words.
    if ((await modeOf($).catch(() => undefined)) === 'auto') {
      const values = pick.model === undefined ? `effort: '${pick.effort}'` : `model: '${pick.model}' and effort: '${pick.effort}'`
      $.ui.log(`${sized}: ${chosen}, sent back to the caller in auto mode`)
      return { deny: `${sized}: auto mode refuses a call this hook rewrites. Send the same call again with ${values} set and without ' (plugin pick)'.` }
    }
    $.ui.log(`${sized}: ${chosen}`)
    return next({ ...e, ...pick })
  })
}
