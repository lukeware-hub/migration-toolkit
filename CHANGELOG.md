# Changelog

Versions follow [Semantic Versioning](https://semver.org). The toolkit and the `migrate-dashboard` mod share one
version line and one release.

## 1.1.0 (2026-12-04)

- Renamed: the repo and marketplace are now `mod-migration-toolkit`, the mod is `mod-migrate-dashboard`.
  Install with `claude plugin marketplace add lukeware-hub/mod-migration-toolkit` and
  `claude plugin install mod-migrate-dashboard@mod-migration-toolkit`. The `install.sh` and `install.ps1` scripts use the new names.
- README rewritten (EN and pt-BR).

## 0.1.0 (2026-11-30)

First public release as **Migration-Toolkit**, in `lukeware-hub/migration-toolkit` (formerly
`diego-dm-morais/agents-migration`; the earlier `v1.0.0` pre-release was withdrawn and versioning restarts here).

### Added

- `migrate-dashboard` mod 0.1.0: a pane with units migrated, the seven stages per unit, tasks, review rounds, open
  findings, FR/TS/BR counts, health and a legend; status line entry; `/migrate-dashboard` command. The repository is
  a Claude Code plugin marketplace (`.claude-plugin/marketplace.json`).
- `check.sh dashboard` (tab-separated, format `v1`), `check.sh upgrade`, `check.sh hash-migration`, `check.sh version`.
- `/migrate upgrade`: brings a project set up by an older toolkit to the current rules.
- `generic-language` skill: the fallback for any language or framework without a dedicated skill.
- Platforms `cli`, `batch`, `library`, `data`; unit kinds `job`, `consumer`, `command`, `library`, `sql`, `shared`,
  set per unit in the backlog, so one migration may mix platforms.
- Dependencies between units: `deps OK | WAIT | CYCLE | UNKNOWN`, topological order.
- `architecture` state in `check.sh status`; `toolkit OK | OUTDATED` line.
- Preflight reads Java, .NET, Rust, Dart/Flutter, PHP, Ruby, Elixir, Swift and `.tool-versions` manifests and every
  Dockerfile `FROM`.
- `install.sh` and `install.ps1`; install guide with steps for agents; flow diagram.

### Changed

- Every agent and the orchestrator run on `claude-sonnet-5-5` at effort `high` (was `claude-haiku-5-5` / `medium`).
- Headings and labels read by `check.sh` accept their pt-BR alias, so artifacts and docs stay in their configured
  language.
- Limits are counted in the artifacts (`attempts`, `round`, `fix_round`); `/clear` no longer resets them.
- Review `status: ok` needs evidence level L2 or L3; doc `status: ok` needs the review OK; READY needs the pin OK.
- Hooks moved from `.claude/settings.local.json` to the versioned `.claude/settings.json` and also run on resume and
  clear.
- Tasks may be `withdrawn` (closed, out of the denominator).
- Build MISSING routes to the task-decomposer; a stale upstream after the build started asks to re-plan instead of
  looping; extraction questions persist as `PEND` blocks.

### Fixed

- `check.sh` ran differently on macOS/BSD (GNU `date -d`, `sed`), and hashes could depend on the locale.
- Files checked out with CRLF on Windows broke the format gate (`.gitattributes` now forces LF).
- Citations of paths with `[ ] ( ) @ + ~` (route folders) were rejected.
- `check.sh show` refused the stage name `extract`; `check.sh hash` of a missing file printed a fake stamp.
- Six language skills were not listed or tested; `swift` had no library registry; only `golang` had version deltas.

### Upgrade from earlier versions

Install 0.1.0 over the old files, then run `/migrate upgrade` in Claude Code. Expect these items:

- `toolkit_version` missing in `MIGRATION.md` (set at the end of the upgrade).
- Reviews with `status: ok` and `evidence_level` L0 or L1 become INVALID: the parity-reviewer runs a new round.
- Docs with `status: ok` whose review is not OK become STALE.
- `ARCHITECTURE.md` stamped with the old `hash` of `MIGRATION.md` becomes STALE: the planner re-stamps it with
  `hash-migration`.
- Backlog lines in the old `- <unit>` form keep working with the project-wide `unit_platform` and `unit_kind`;
  rewrite them as `N. <unit> | <platform> | <kind> | <entry> | depends: <ids|none> | service: <s>` to use per-unit
  platforms and dependencies.
