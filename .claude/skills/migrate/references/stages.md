# Stages

Read this when you need the criteria of a stage, or the order of the stages.

## Order and states

Order: extract → spec → plan → tasks (READY) → build → review → doc.

Every artifact has a frontmatter `status`: `draft`, `ok` or `blocked`. `check.sh` turns it into a state:

| State | Meaning |
|---|---|
| MISSING | the file does not exist |
| DRAFT | status draft, or work still pending |
| BLOCKED | status blocked, an open blocking decision, a blocked task, or a limit passed (`attempts` over `limit_dispatch`; `round` or `fix_round` over its limit) |
| INVALID | a structural check failed (ids, coverage, citations, missing keys) |
| STALE | an upstream or the code changed after this artifact was written |
| OK | status ok and every check passed |

Priority when several apply: INVALID, then STALE, then BLOCKED, then DRAFT, then OK.

READY means extract, spec, plan and tasks are OK and the pin is OK (`<unit> ready YES`). Build, review and doc come after READY.

`check.sh status [unit]` prints, in order: `toolkit OK|OUTDATED ...`, `pin ...`, `deadline ...`, `architecture <STATE>`, then for each unit its seven stage lines, `<unit> deps OK|WAIT <ids>|CYCLE <path>|UNKNOWN <ids>` and `<unit> ready YES|NO platform=<p> kind=<k>`. The build of a unit runs only when its deps line is OK (every unit it depends on has review OK). Units run in dependency order: a unit before the units that depend on it.

## Stage criteria

| Stage | Owner | Input | Output | OK when |
|---|---|---|---|---|
| extract | behavior-extractor | snapshot, unit entry point | `<unit>/extraction.md` | every entry point traced; every rule `BR-` has a citation; the closure checklist is ticked; gaps are listed; `cites` has no bad citation; the legacy decisions section lists each `DEC-` with a citation, or `none found` |
| spec | spec-writer | extraction OK | `<unit>/spec.md` | every `BR-` is covered by an `FR-`; target requirements `TS-`; non-goals `NG-`; open decisions `PEND-` with `blocking`; no open blocking `PEND-` |
| plan | migration-planner | spec OK | `<unit>/plan.md` and `docs/migration/adr/ADR-NNN-<slug>.md` for each `DEC-` | target design; construct mapping; every dependency with a version and its source; decisions `ID-`; every `FR-` appears in the trace; conventions of MIGRATION.md respected; `check.sh adr <unit>` OK (an ADR for each `DEC-`) |
| tasks | task-decomposer | plan OK | `<unit>/tasks.md` | tasks `T-` in dependency order, each with kind, depends, files, spec refs and a validation command; every `FR-` covered by a task |
| build | implementer | tasks OK, deps OK | code, tests, task status and evidence | every task `done` with `evidence:` (a `withdrawn` task is closed and out of the count); every listed file exists |
| review | parity-reviewer | build OK | `<unit>/review.md` | status ok only with no open or blocked `RV-`, `verify: pass` and `evidence_level` L2 or L3; `scope_hash` equals the current code scope |
| doc | doc-writer | review OK | `<doc_root>/<unit>.md` | the sources table matches the current artifacts and the scope hash; the sections of the unit's platform and kind exist; `status: ok` needs the review OK (else STALE `review-not-ok`) |

## Rules that apply to every stage

- An artifact is rewritten in place. Ids stay stable.
- A stage writes only its own artifact. Code is written only by build.
- A stage that finds a problem owned by an upstream stage stops with a `NEEDS` line and does not work around it.
- Freeze: once any task is neither `pending` nor `withdrawn`, spec, plan and tasks do not run again. When one of them turns STALE after that point, the orchestrator stops with `NEEDS: user` and two options: re-plan (task-decomposer in mode `replan` sets the tasks back to `pending`, then the stale stages run again in order and the build restarts) or keep the build frozen. It never loops.
- Headings and labels that `check.sh` reads are machine keys, accepted in English or in their pt-BR alias (Machine headings in `templates.md`).
- Border gaps (`deferred-capture <id>` in the extraction Gaps, migration-conduct section 1a) do not block extract, spec, plan or tasks. The task that captures each one runs in build: the implementer records the source output with the command the plan names, in `docs/migration/<unit>/captures.md`, and parity-reviewer compares it. A capture that contradicts the assumed behavior is an addendum there; it does not reopen an earlier stage.
