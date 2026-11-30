import type { Health, Project, Unit } from '../types'

/** The dashboard format this mod reads. check.sh prints it on the first line. */
export const FORMAT = 'v1'

export type Parsed =
  | { kind: 'ok'; project: Project; units: Unit[] }
  | { kind: 'no-project' }
  | { kind: 'error'; message: string }

const HEALTH: readonly Health[] = ['ready', 'progress', 'blocked', 'attention']

function fields(cols: readonly string[]): Record<string, string> {
  const out: Record<string, string> = {}
  for (const col of cols) {
    const at = col.indexOf('=')
    if (at > 0) out[col.slice(0, at)] = col.slice(at + 1)
  }
  return out
}

function num(v: string | undefined): number {
  const n = Number(v)
  return Number.isFinite(n) ? n : 0
}

/** Parses the tab-separated output of `check.sh dashboard`. Pure: no I/O. */
export function parseDashboard(text: string): Parsed {
  const lines = text.replace(/\r/g, '').split('\n').filter(l => l.length > 0)
  const head = lines[0]?.split('\t') ?? []
  if (head[0] !== 'dashboard') {
    return { kind: 'error', message: 'check.sh has no dashboard command: update the toolkit (0.1.0 or later).' }
  }
  if (head[1] !== FORMAT) {
    return { kind: 'error', message: `dashboard format ${head[1] ?? '?'} is not ${FORMAT}: update the mod or the toolkit.` }
  }
  let project: Project | null = null
  const units: Unit[] = []
  for (const line of lines.slice(1)) {
    const cols = line.split('\t')
    if (cols[0] === 'project') {
      if (cols[1] === 'MISSING') return { kind: 'no-project' }
      const f = fields(cols.slice(1))
      project = {
        pin: f.pin ?? '-',
        sha7: f.sha7 ?? '-',
        deadline: f.deadline ?? 'none',
        days: f.days ?? '-',
        overdue: f.overdue === '1',
        toolkit: f.toolkit ?? 'absent',
        script: head[2] ?? '',
        architecture: f.architecture ?? 'MISSING',
      }
    } else if (cols[0] === 'unit' && cols[1]) {
      const f = fields(cols.slice(2))
      const health = (HEALTH as readonly string[]).includes(f.health ?? '') ? (f.health as Health) : 'progress'
      units.push({
        id: cols[1],
        name: f.name ?? cols[1],
        method: f.method && f.method !== '-' ? f.method : '',
        platform: f.platform ?? '',
        kind: f.kind ?? '',
        stages: ['E', 'S', 'P', 'T', 'B', 'R', 'D'].map(k => f[k] ?? 'MISSING'),
        tasksDone: num(f.tasks_done),
        tasksWithdrawn: num(f.tasks_withdrawn),
        tasksOpen: num(f.tasks_open),
        tasksTotal: num(f.tasks_total),
        round: f.round ?? '-',
        openFindings: num(f.open_findings),
        fr: num(f.fr),
        ts: num(f.ts),
        br: num(f.br),
        deps: f.deps ?? 'OK',
        ready: f.ready === 'YES',
        health,
      })
    }
  }
  if (!project) return { kind: 'error', message: 'check.sh dashboard printed no project line.' }
  return { kind: 'ok', project, units }
}

/** Totals for the summary row. */
export function totals(units: readonly Unit[]) {
  const sum = (pick: (u: Unit) => number) => units.reduce((acc, u) => acc + pick(u), 0)
  return {
    units: units.length,
    ready: units.filter(u => u.health === 'ready').length,
    blocked: units.filter(u => u.health === 'blocked').length,
    attention: units.filter(u => u.health === 'attention').length,
    done: sum(u => u.tasksDone),
    withdrawn: sum(u => u.tasksWithdrawn),
    open: sum(u => u.tasksOpen),
    fr: sum(u => u.fr),
    ts: sum(u => u.ts),
    br: sum(u => u.br),
    findings: sum(u => u.openFindings),
  }
}

/** One line for the status bar. */
export function statusLine(units: readonly Unit[]): string {
  if (units.length === 0) return 'Migração: sem unidades'
  const t = totals(units)
  const parts = [`Migração ${t.ready}/${t.units} prontos`]
  if (t.blocked > 0) parts.push(`${t.blocked} bloqueada${t.blocked > 1 ? 's' : ''}`)
  if (t.attention > 0) parts.push(`${t.attention} com atenção`)
  return parts.join(' · ')
}
