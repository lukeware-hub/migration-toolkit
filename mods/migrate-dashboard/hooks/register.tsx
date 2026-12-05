import { atom, read, update } from 'claude-code'
import type { EngineInterface, PluginOptions, Register } from 'claude-code'

import type { Snapshot } from '../types'
import { parseDashboard, statusLine } from './parse'
import { Dashboard } from './view'

const PANE = 'migrate-dashboard'
const TITLE = 'Migração'
const CHECK = '.claude/skills/migrate/scripts/check.sh'
const EMPTY: Snapshot = { kind: 'empty', message: '', project: null, units: [], dir: '', at: 0 }

// Change a shape tag when its value's fields change: an older stored value is then declined.
const snapshot = atom({ plugin: 'mod-migrate-dashboard', key: 'snapshot' } as const, EMPTY, { shape: 'snapshot-2' })
const dirOverride = atom({ plugin: 'mod-migrate-dashboard', key: 'dirOverride' } as const, '', { shape: 'dir-1' })

// Tools whose calls can change the migration files or the target code.
const WRITERS = new Set(['Write', 'Edit', 'MultiEdit', 'NotebookEdit', 'Bash', 'PowerShell', 'Agent', 'Task'])

// Module state: it starts over on each reload, which also runs session.start again.
const mod = {
  options: {} as PluginOptions,
  sessionDir: '',
  sh: null as string | null,
  running: false,
  dirty: true,
  lastPrint: '',
  lastFull: 0,
}

function join(a: string, b: string): string {
  return a.endsWith('/') || a.endsWith('\\') ? a + b : `${a}/${b}`
}

function fullEvery(): number {
  return Math.max(30, Number(mod.options.refreshSeconds ?? 120)) * 1000
}

async function projectDir($: EngineInterface): Promise<string> {
  const forced = await read($, dirOverride)
  if (forced) return forced
  const opt = String(mod.options.projectDir ?? '').trim()
  return opt || mod.sessionDir
}

async function exists($: EngineInterface, path: string): Promise<boolean> {
  try {
    await $.fs.stat(path)
    return true
  } catch {
    return false
  }
}

/** A POSIX sh: the option, then sh on the PATH, then Git Bash in its usual Windows places. */
async function findSh($: EngineInterface): Promise<string | null> {
  if (mod.sh) return mod.sh
  const candidates: string[] = []
  const opt = String(mod.options.shPath ?? '').trim()
  if (opt) candidates.push(opt)
  candidates.push('sh')
  const pf = (await $.env.get('ProgramFiles')) ?? 'C:\\Program Files'
  const lad = await $.env.get('LOCALAPPDATA')
  candidates.push(`${pf}\\Git\\bin\\sh.exe`, `${pf}\\Git\\usr\\bin\\sh.exe`)
  if (lad) candidates.push(`${lad}\\Programs\\Git\\bin\\sh.exe`)
  for (const c of candidates) {
    try {
      const r = await $.process.run([c, '-c', 'exit 0'], { timeoutMs: 5000 })
      if (r.exitCode === 0) {
        mod.sh = c
        return c
      }
    } catch {
      // not runnable here: try the next one
    }
  }
  return null
}

/** Cheap fingerprint of the migration files: names, sizes and modification times under docs/. */
async function fingerprint($: EngineInterface, dir: string): Promise<string> {
  const parts: string[] = []
  const queue: { path: string; depth: number }[] = [{ path: join(dir, 'docs'), depth: 2 }]
  while (queue.length > 0) {
    const { path, depth } = queue.shift()!
    let entries: Awaited<ReturnType<EngineInterface['fs']['list']>> = []
    try {
      entries = await $.fs.list(path)
    } catch {
      continue
    }
    for (const en of entries) {
      parts.push(`${path}/${en.name}:${en.size}:${en.mtimeMs}`)
      if (en.kind === 'dir' && depth > 0) queue.push({ path: join(path, en.name), depth: depth - 1 })
    }
  }
  return parts.sort().join('|')
}

async function setSnap($: EngineInterface, s: Partial<Snapshot>): Promise<void> {
  await update($, snapshot, () => ({ ...EMPTY, at: Date.now(), ...s }))
}

/** Runs check.sh dashboard when something may have changed (or when forced) and stores the reading. */
async function refresh($: EngineInterface, force: boolean): Promise<void> {
  if (mod.running) return
  mod.running = true
  let dir = ''
  try {
    dir = await projectDir($)
    if (!dir) return
    const now = Date.now()
    const print = await fingerprint($, dir)
    // Re-run when the migration files changed, when a writing tool ran (at most every 20 s: the target
    // code may have changed), or at the full interval.
    const due = print !== mod.lastPrint || (mod.dirty && now - mod.lastFull > 20000) || now - mod.lastFull >= fullEvery()
    if (!force && !due) return
    mod.lastPrint = print
    mod.lastFull = now
    mod.dirty = false

    if (!(await exists($, join(dir, 'docs/migration/MIGRATION.md')))) {
      await setSnap($, { kind: 'no-project', dir })
      $.ui.status(undefined)
      return
    }
    if (!(await exists($, join(dir, CHECK)))) {
      await setSnap($, { kind: 'no-toolkit', dir })
      return
    }
    const bin = await findSh($)
    if (!bin) {
      await setSnap($, { kind: 'no-sh', dir, message: 'Nenhum sh POSIX encontrado para rodar o check.sh.' })
      return
    }
    const r = await $.process.run([bin, CHECK, 'dashboard'], { cwd: dir, timeoutMs: 120000 })
    const parsed = parseDashboard(r.stdout)
    if (parsed.kind === 'ok') {
      await setSnap($, { kind: 'ok', dir, project: parsed.project, units: parsed.units })
      $.ui.status(statusLine(parsed.units))
    } else if (parsed.kind === 'no-project') {
      await setSnap($, { kind: 'no-project', dir })
    } else {
      const why = r.exitCode !== 0 && r.stderr ? r.stderr.split('\n')[0] : parsed.message
      await setSnap($, { kind: 'error', dir, message: `check.sh dashboard: ${why}` })
    }
  } catch (err) {
    await setSnap($, {
      kind: 'error',
      dir,
      message: `check.sh dashboard falhou: ${err instanceof Error ? err.message : String(err)}`,
    })
  } finally {
    mod.running = false
  }
}

export const register: Register = (on, options) => {
  mod.options = options

  on('session.start', async ($, e, next) => {
    const started = await next(e)
    mod.sessionDir = e.cwd
    await $.command.register({
      name: 'migrate-dashboard',
      description: 'Painel da migração: /migrate-dashboard [refresh | close | <pasta do projeto>]',
    })
    await refresh($, true)
    const snap = await read($, snapshot)
    if (mod.options.autoOpen !== false && snap.kind !== 'no-project' && snap.kind !== 'empty') {
      void $.ui.open({ id: PANE, title: TITLE })
    }
    $.clock.every(5000, () => {
      void refresh($, false)
    })
    return started
  })

  on('command.run', { command: 'migrate-dashboard' }, async ($, e) => {
    const arg = e.args.trim()
    if (arg === 'close') {
      await $.ui.close({ id: PANE })
      return { text: 'Painel da migração fechado.' }
    }
    if (arg && arg !== 'refresh') {
      if (!(await exists($, arg))) return { text: `Pasta não encontrada: ${arg}` }
      await update($, dirOverride, () => arg)
    }
    mod.dirty = true
    await refresh($, true)
    await $.ui.open({ id: PANE, title: TITLE })
    const snap = await read($, snapshot)
    return { text: `Painel da migração aberto (${snap.dir}).` }
  })

  // Observes only: a failure here must never change a tool call, so the catch replays the call's result.
  on('tool.call', async ($, e, next) => {
    const ran = await next(e)
    if (WRITERS.has(e.tool)) mod.dirty = true
    return ran
  }).catch(($, e, next) => next(e))

  on('ui.render', { component: 'Pane', requestId: PANE }, async ($, e) => {
    const ui = $.ui.resolve(e)
    const snap = await read($, snapshot)
    const width = Number((e.props as { bodyColumns?: number }).bodyColumns ?? 120)
    return <Dashboard ui={ui} snap={snap} width={width} />
  })
}
