// State contract of the migrate-dashboard mod.

/** State of one stage, as check.sh prints it. */
export type StageState = 'OK' | 'DRAFT' | 'STALE' | 'MISSING' | 'INVALID' | 'BLOCKED' | string

export type Health = 'ready' | 'progress' | 'blocked' | 'attention'

export type Unit = {
  id: string
  name: string
  method: string
  platform: string
  kind: string
  stages: StageState[]
  tasksDone: number
  tasksWithdrawn: number
  tasksOpen: number
  tasksTotal: number
  round: string
  openFindings: number
  fr: number
  ts: number
  br: number
  deps: string
  ready: boolean
  health: Health
}

export type Project = {
  pin: string
  sha7: string
  deadline: string
  days: string
  overdue: boolean
  /** toolkit_version of the project's MIGRATION.md */
  toolkit: string
  /** version of the check.sh that printed the dashboard */
  script: string
  architecture: string
}

/** What the pane draws: a reading of check.sh dashboard, or why there is none. */
export type Snapshot = {
  kind: 'empty' | 'ok' | 'no-project' | 'no-toolkit' | 'no-sh' | 'error'
  message: string
  project: Project | null
  units: Unit[]
  dir: string
  at: number
}

declare module 'claude-code' {
  interface PluginState {
    'mod-migrate-dashboard': { snapshot: Shaped<Snapshot>; dirOverride: Shaped<string> }
  }
}
