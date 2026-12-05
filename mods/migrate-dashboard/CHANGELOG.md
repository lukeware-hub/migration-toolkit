# Changelog

## 1.1.0 (2026-12-04)

- Renamed: the repo and marketplace are now `mod-migration-toolkit`, the mod is `mod-migrate-dashboard`.
  Install with `claude plugin marketplace add lukeware-hub/mod-migration-toolkit` and
  `claude plugin install mod-migrate-dashboard@mod-migration-toolkit`. The `install.sh` and `install.ps1` scripts use the new names.
- README rewritten (EN and pt-BR).

## 0.1.0 (2026-11-30)

First release.

- Pane "Migração": units migrated, tasks (done, withdrawn, open), FR/TS/BR totals, one row per unit with the
  seven stage dots, tasks, review round and open findings, counts and status, and the legend.
- Status line entry with ready, blocked and attention counts.
- `/migrate-dashboard [refresh | close | <folder>]`.
- Reads `check.sh dashboard` (format v1); runs it only when the migration files change, after writing tools,
  or every `refreshSeconds`.
- Finds Git Bash on Windows; options `projectDir`, `shPath`, `refreshSeconds`, `autoOpen`.
