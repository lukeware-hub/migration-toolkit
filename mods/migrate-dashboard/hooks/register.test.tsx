import { expect, test } from 'claude-code/testing'

import { parseDashboard, statusLine, totals } from './parse'
import { columnsFor, stageMark } from './view'

const T = '\t'
const unit = (id: string, extra: string) =>
  ['unit', id, ...extra.split(' ')].join(T)

const FIXTURE = [
  ['dashboard', 'v1', '0.1.0'].join(T),
  ['project', 'pin=OK', 'sha7=7c73686', 'deadline=none', 'days=-', 'overdue=0', 'toolkit=0.1.0', 'architecture=MISSING'].join(T),
  unit(
    'get-applications-id',
    'name=applications-id method=GET platform=backend kind=endpoint E=OK S=OK P=OK T=OK B=OK R=OK D=OK tasks_done=89 tasks_withdrawn=4 tasks_open=0 tasks_total=89 round=33 open_findings=0 fr=48 ts=13 br=43 deps=OK ready=YES health=ready',
  ),
  unit(
    'post-applications-preview',
    'name=applications-preview method=POST platform=backend kind=endpoint E=OK S=OK P=OK T=OK B=DRAFT R=MISSING D=MISSING tasks_done=10 tasks_withdrawn=0 tasks_open=127 tasks_total=137 round=- open_findings=0 fr=106 ts=8 br=109 deps=OK ready=YES health=progress',
  ),
  unit(
    'post-products-preview',
    'name=products-preview method=POST platform=backend kind=endpoint E=OK S=BLOCKED P=MISSING T=MISSING B=MISSING R=MISSING D=MISSING tasks_done=0 tasks_withdrawn=0 tasks_open=0 tasks_total=0 round=- open_findings=2 fr=3 ts=0 br=5 deps=OK ready=NO health=blocked',
  ),
  ['end', 'units=3'].join(T),
  '',
].join('\n')

test('parses the dashboard format v1', async () => {
  const p = parseDashboard(FIXTURE)
  expect(p.kind).toBe('ok')
  if (p.kind !== 'ok') return
  expect(p.project.sha7).toBe('7c73686')
  expect(p.project.script).toBe('0.1.0')
  expect(p.units.length).toBe(3)
  expect(p.units[0]?.method).toBe('GET')
  expect(p.units[0]?.stages).toEqual(['OK', 'OK', 'OK', 'OK', 'OK', 'OK', 'OK'])
  expect(p.units[2]?.health).toBe('blocked')
  const t = totals(p.units)
  expect(t.done).toBe(99)
  expect(t.withdrawn).toBe(4)
  expect(t.open).toBe(127)
  expect(t.br).toBe(157)
  expect(statusLine(p.units)).toBe('Migração 1/3 prontos · 1 bloqueada')
})

test('refuses an unknown format and reads a missing project', async () => {
  expect(parseDashboard('usage: sh check.sh status').kind).toBe('error')
  expect(parseDashboard(['dashboard', 'v9'].join(T)).kind).toBe('error')
  expect(parseDashboard(['dashboard', 'v1', '0.1.0'].join(T) + '\nproject\tMISSING\nend\tunits=0\n').kind).toBe('no-project')
})

test('stage marks follow the legend, columns leave BR first', async () => {
  expect(stageMark('OK').mark).toBe('●')
  expect(stageMark('STALE').mark).toBe('◐')
  expect(stageMark('DRAFT').mark).toBe('◐')
  expect(stageMark('MISSING').mark).toBe('○')
  expect(stageMark('INVALID').mark).toBe('×')
  expect(stageMark('BLOCKED').mark).toBe('■')
  expect(columnsFor(200, 30)).toEqual({ review: true, fr: true, ts: true, br: true })
  expect(columnsFor(95, 30).br).toBe(false)
  expect(columnsFor(95, 30).review).toBe(true)
})

const PANE = {
  plugin: 'mod-migrate-dashboard',
  component: 'Pane',
  requestId: 'migrate-dashboard',
  props: {
    title: 'Migração',
    isFocused: false,
    bodyColumns: 150,
    placement: 'dock',
    scroll: { offset: 0, bodyRows: 40 },
    view: {},
  },
} as const

test('the pane draws the units of check.sh dashboard, on every surface', async ($, on) => {
  // Nothing sits beneath the plugin: each hook here stands for the engine.
  on('command.register', () => ({ value: { command: 'migrate-dashboard' } }))
  on('ui.open', () => ({ value: { isPlaced: true } }))
  on('ui.status', () => ({ value: undefined }))
  on('clock.every', () => ({ value: undefined }))
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('env.get', () => ({ value: undefined }))
  on('fs.stat', () => ({ value: { kind: 'file', size: 1, mtimeMs: 1, isLink: false } }))
  on('fs.list', () => ({ value: [] }))
  const ran = (stdout: string) => ({
    value: { exitCode: 0, stdout, stderr: '', isStdoutTruncated: false, isStderrTruncated: false },
  })
  on('process.run', (_, e) => ran(e.argv.includes('dashboard') ? FIXTURE : ''))

  await $.session.start({ cwd: '/work/project', surface: 'terminal', isInteractive: true })

  for (const surface of ['terminal', 'desktop'] as const) {
    const ui = await $.ui.mount({ ...PANE, surface })
    expect((await ui.find({ type: 'Text', text: /applications-id/ }))?.text).toContain('applications-id')
    expect((await ui.find({ type: 'Text', text: /pronto$/ }))?.text).toContain('pronto')
    expect((await ui.find({ type: 'Text', text: /bloqueado/ }))?.text).toContain('bloqueado')
    expect((await ui.find({ type: 'Text', text: /LEGENDA/ }))?.text).toBe('LEGENDA')
    await ui.unmount()
  }
})
