import type { Snapshot, StageState, Unit } from '../types'
import { totals } from './parse'

// The elements of the surface that draws the pane ($.ui.resolve(e)).
// eslint-disable-next-line @typescript-eslint/no-explicit-any
type UI = { Box: any; Text: any }

const STAGES = ['E', 'S', 'P', 'T', 'B', 'R', 'D'] as const

/** Symbol and color of a stage state (legend: ● OK, ◐ STALE/DRAFT, ○ MISSING, × INVALID, ■ BLOCKED). */
export function stageMark(state: StageState): { mark: string; color: string } {
  switch (state) {
    case 'OK':
      return { mark: '●', color: 'success' }
    case 'STALE':
    case 'DRAFT':
      return { mark: '◐', color: 'warning' }
    case 'INVALID':
      return { mark: '×', color: 'error' }
    case 'BLOCKED':
      return { mark: '■', color: 'error' }
    default:
      return { mark: '○', color: 'inactive' }
  }
}

/** Label and color of a unit's health (machine values from check.sh, words in pt-BR). */
export function healthLabel(h: Unit['health']): { text: string; color: string } {
  switch (h) {
    case 'ready':
      return { text: '✓ pronto', color: 'success' }
    case 'blocked':
      return { text: '■ bloqueado', color: 'error' }
    case 'attention':
      return { text: '! atenção', color: 'warning' }
    default:
      return { text: '… andamento', color: 'suggestion' }
  }
}

function hhmm(at: number): string {
  const d = new Date(at)
  const p = (n: number) => String(n).padStart(2, '0')
  return `${p(d.getHours())}:${p(d.getMinutes())}`
}

/** Which optional columns fit: they leave in the order BR, TS, FR, REVIEW. */
export function columnsFor(width: number, nameWidth: number) {
  const base = 6 + nameWidth + 16 + 10 + 13
  const cols = { review: true, fr: true, ts: true, br: true }
  let need = base + 8 + 6 + 6 + 6
  const drop: (keyof typeof cols)[] = ['br', 'ts', 'fr', 'review']
  const size = { br: 6, ts: 6, fr: 6, review: 8 }
  for (const c of drop) {
    if (need <= width) break
    cols[c] = false
    need -= size[c]
  }
  return cols
}

function Header({ ui, snap }: { ui: UI; snap: Snapshot }) {
  const { Box, Text } = ui
  const p = snap.project
  const right = p
    ? `pin ${p.sha7 === '-' ? p.pin : p.sha7}  ·  prazo ${p.deadline}${p.days !== '-' ? ` (${p.days}d)` : ''}  ·  fonte check.sh  ·  ${hhmm(snap.at)}`
    : `fonte check.sh  ·  ${hhmm(snap.at)}`
  return (
    <Box flexDirection="row" justifyContent="space-between">
      <Text>
        <Text color="claude" bold>
          ◆ Migração
        </Text>
        <Text dimColor>{'   /migrate status'}</Text>
      </Text>
      <Text color={p?.overdue ? 'warning' : undefined} dimColor={!p?.overdue}>
        {right}
      </Text>
    </Box>
  )
}

function Summary({ ui, units }: { ui: UI; units: Unit[] }) {
  const { Box, Text } = ui
  const t = totals(units)
  const allBackend = units.length > 0 && units.every(u => u.platform === 'backend')
  const filled = t.units === 0 ? 0 : Math.round((t.ready / t.units) * 6)
  const ok = t.units > 0 && t.ready === t.units
  return (
    <Box flexDirection="row" columnGap={6}>
      <Box flexDirection="column">
        <Text dimColor>{allBackend ? 'ENDPOINTS MIGRADOS' : 'UNIDADES MIGRADAS'}</Text>
        <Text>
          <Text color="success">{'▬'.repeat(filled)}</Text>
          <Text dimColor>{'▬'.repeat(6 - filled)}</Text>
          <Text color={ok ? 'success' : undefined} bold>{` ${t.ready}/${t.units} prontos`}</Text>
        </Text>
      </Box>
      <Box flexDirection="column">
        <Text dimColor>TAREFAS</Text>
        <Text>
          <Text color="success" bold>{String(t.done)}</Text>
          <Text>{' done   '}</Text>
          <Text bold>{String(t.withdrawn)}</Text>
          <Text>{' withdrawn   '}</Text>
          <Text color={t.open > 0 ? 'warning' : 'success'} bold>{String(t.open)}</Text>
          <Text>{' abertas'}</Text>
        </Text>
      </Box>
      <Box flexDirection="column">
        <Text dimColor>SPECS</Text>
        <Text>
          <Text bold>{String(t.fr)}</Text>
          <Text>{' FR'}</Text>
        </Text>
      </Box>
      <Box flexDirection="column">
        <Text dimColor>TOTAIS</Text>
        <Text>
          <Text bold>{String(t.br)}</Text>
          <Text>{' BR   '}</Text>
          <Text bold>{String(t.fr)}</Text>
          <Text>{' FR   '}</Text>
          <Text bold>{String(t.ts)}</Text>
          <Text>{' TS'}</Text>
        </Text>
      </Box>
    </Box>
  )
}

function Table({ ui, units, width }: { ui: UI; units: Unit[]; width: number }) {
  const { Box, Text } = ui
  const allBackend = units.every(u => u.platform === 'backend')
  const nameWidth = Math.min(44, Math.max(12, ...units.map(u => u.name.length + 1)))
  const cols = columnsFor(width, nameWidth)
  const cell = (w: number, children: unknown, right = false) => (
    <Box width={w} justifyContent={right ? 'flex-end' : 'flex-start'} paddingRight={right ? 2 : 0}>
      {children}
    </Box>
  )
  return (
    <Box flexDirection="column">
      <Box flexDirection="row">
        {cell(6 + nameWidth, <Text dimColor>{allBackend ? 'ENDPOINT' : 'UNIDADE'}</Text>)}
        {cell(16, <Text dimColor>{STAGES.join(' ')}</Text>)}
        {cell(10, <Text dimColor>TAREFAS</Text>)}
        {cols.review && cell(8, <Text dimColor>REVIEW</Text>)}
        {cols.fr && cell(6, <Text dimColor>FR</Text>, true)}
        {cols.ts && cell(6, <Text dimColor>TS</Text>, true)}
        {cols.br && cell(6, <Text dimColor>BR</Text>, true)}
        {cell(13, <Text dimColor>STATUS</Text>)}
      </Box>
      {units.map(u => {
        const hl = healthLabel(u.health)
        const tasksDone = u.tasksTotal > 0 && u.tasksDone === u.tasksTotal
        return (
          <Box key={u.id} flexDirection="row">
            {cell(
              6 + nameWidth,
              <Text wrap="truncate-end">
                <Text color="suggestion" bold>
                  {(u.method || (allBackend ? '' : u.kind.slice(0, 5))).padEnd(6)}
                </Text>
                <Text>{u.name}</Text>
              </Text>,
            )}
            {cell(
              16,
              <Text>
                {u.stages.map((s, i) => {
                  const m = stageMark(s)
                  return <Text color={m.color}>{m.mark + (i < 6 ? ' ' : '')}</Text>
                })}
              </Text>,
            )}
            {cell(
              10,
              <Text color={tasksDone ? 'success' : undefined}>
                {u.tasksTotal > 0 ? `${u.tasksDone}/${u.tasksTotal}` : '-'}
              </Text>,
            )}
            {cols.review &&
              cell(
                8,
                <Text>
                  <Text>{u.round === '-' ? '-' : `r${u.round}`}</Text>
                  {u.openFindings > 0 && <Text color="error" bold>{` ${u.openFindings}!`}</Text>}
                </Text>,
              )}
            {cols.fr && cell(6, <Text>{String(u.fr)}</Text>, true)}
            {cols.ts && cell(6, <Text>{String(u.ts)}</Text>, true)}
            {cols.br && cell(6, <Text>{String(u.br)}</Text>, true)}
            {cell(13, <Text color={hl.color}>{hl.text}</Text>)}
          </Box>
        )
      })}
    </Box>
  )
}

function Legend({ ui }: { ui: UI }) {
  const { Box, Text } = ui
  const pair = (key: string, desc: string, color?: string) => (
    <Box flexDirection="column" marginRight={3}>
      <Text bold color={color}>
        {key}
      </Text>
      <Text dimColor>{desc}</Text>
    </Box>
  )
  return (
    <Box flexDirection="column">
      <Text dimColor>LEGENDA</Text>
      <Box flexDirection="row" flexWrap="wrap">
        {pair('E', 'extract')}
        {pair('S', 'spec')}
        {pair('P', 'plan')}
        {pair('T', 'tasks')}
        {pair('B', 'build')}
        {pair('R', 'review')}
        {pair('D', 'doc')}
        {pair('FR', 'requisitos')}
        {pair('TS', 'requisitos de alvo')}
        {pair('BR', 'regras de negócio')}
        {pair('STATUS', 'pronto: E S P T B R D OK')}
      </Box>
      <Box flexDirection="row" flexWrap="wrap">
        {pair('●', 'OK', 'success')}
        {pair('◐', 'STALE / DRAFT', 'warning')}
        {pair('○', 'MISSING', 'inactive')}
        {pair('×', 'INVALID', 'error')}
        {pair('■', 'BLOCKED', 'error')}
        {pair('rN', 'rodada de review')}
        {pair('N!', 'achados abertos', 'error')}
      </Box>
    </Box>
  )
}

/** The whole pane body for a snapshot. */
export function Dashboard({ ui, snap, width }: { ui: UI; snap: Snapshot; width: number }) {
  const { Box, Text } = ui
  const notice = (text: string, hint?: string) => (
    <Box flexDirection="column">
      <Header ui={ui} snap={snap} />
      <Text> </Text>
      <Text color="warning">{text}</Text>
      {hint && <Text dimColor>{hint}</Text>}
    </Box>
  )
  switch (snap.kind) {
    case 'empty':
      return notice('Lendo a migração…')
    case 'no-project':
      return notice(
        `Nenhuma migração em ${snap.dir || 'esta pasta'}.`,
        'Rode /migrate init, ou aponte a pasta com /migrate-dashboard <pasta>.',
      )
    case 'no-toolkit':
      return notice(
        `Toolkit não encontrado em ${snap.dir}: falta .claude/skills/migrate/scripts/check.sh.`,
        'Instale o Migration-Toolkit: github.com/lukeware-hub/mod-migration-toolkit',
      )
    case 'no-sh':
      return notice(snap.message, 'Instale o Git (Git Bash) ou defina shPath nas opções do mod.')
    case 'error':
      return notice(snap.message)
  }
  const units = snap.units
  const p = snap.project
  return (
    <Box flexDirection="column">
      <Header ui={ui} snap={snap} />
      <Text> </Text>
      <Summary ui={ui} units={units} />
      <Text> </Text>
      {units.length === 0 ? (
        <Text dimColor>Nenhuma unidade no backlog ainda. Rode /migrate init.</Text>
      ) : (
        <Table ui={ui} units={units} width={width} />
      )}
      {p && (p.pin !== 'OK' || (p.script !== '' && p.toolkit !== p.script)) && (
        <Box flexDirection="column" marginTop={1}>
          {p.pin !== 'OK' && <Text color="error">{`pin ${p.pin}: o snapshot da origem não bate com source_sha.`}</Text>}
          {p.script !== '' && p.toolkit !== p.script && (
            <Text color="warning">{`projeto no toolkit ${p.toolkit}, check.sh ${p.script}: rode /migrate upgrade.`}</Text>
          )}
        </Box>
      )}
      <Text> </Text>
      <Legend ui={ui} />
    </Box>
  )
}
