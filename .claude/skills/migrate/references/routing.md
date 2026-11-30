# Routing

Read this when a stage returns a state or a `NEEDS` line and you must choose the next owner.

## Owner by state

| State from `check.sh` | Dispatch | Notes |
|---|---|---|
| extract MISSING, DRAFT, INVALID | behavior-extractor | INVALID usually means a citation or a duplicate id |
| extract STALE | behavior-extractor | `source_sha` in MIGRATION.md changed after the extraction; re-extract before any later stage |
| extract BLOCKED | none | the ask flow; the question is a `PEND-` block under `## Gaps` of `extraction.md` |
| spec MISSING, DRAFT, INVALID | spec-writer | |
| spec STALE | spec-writer | the extraction changed after the spec |
| spec BLOCKED | none | an open blocking decision: run the ask flow |
| plan MISSING, DRAFT, INVALID, STALE | migration-planner | |
| plan BLOCKED | none | the ask flow; a `NEEDS` to another owner follows step 6 of the stage loop |
| tasks MISSING, DRAFT, INVALID, STALE | task-decomposer | |
| tasks BLOCKED | none | the ask flow |
| build MISSING | task-decomposer | `tasks.md` is absent; the tasks stage runs first |
| build DRAFT | implementer | only after the user asked for the build (`<unit> build`, or `<unit>` with a build request), and only when the unit's `deps` line is OK |
| build INVALID | implementer | a done task has no evidence, or a listed file is missing |
| build BLOCKED | none | report each blocked task id, its reason, and the owner who can unblock it |
| review MISSING | parity-reviewer | round 1 |
| review DRAFT | implementer | fix round for the RV ids with `status: open` in `review.md` |
| review STALE | parity-reviewer | new round; code changed since the last review |
| review INVALID | parity-reviewer | a finding is open while the status says ok |
| review BLOCKED | none | report; the user decides. With `limit_review_rounds` or `limit_fix_rounds` in the detail, the round limit was passed |
| doc MISSING, DRAFT, INVALID, STALE | doc-writer | only when the review is OK; STALE `review-not-ok` waits for the review |
| any stage BLOCKED with `limit_dispatch` in the detail | none | the `attempts` in the artifact passed `limit_dispatch`: report and stop; the user decides |
| spec, plan or tasks STALE after a task left `pending` | none | freeze: `NEEDS: user` with two options, re-plan (task-decomposer mode `replan`, then the stale stages in order) or keep the build frozen. Never loop |
| deps WAIT | none | build waits for the named units; run them first |
| deps CYCLE, deps UNKNOWN | none | `NEEDS: user`: fix the Backlog `depends:` |
| architecture MISSING, DRAFT, INVALID, STALE (only when the target is a new architecture) | migration-planner (mode `architecture`) | before the first unit plan |
| architecture BLOCKED | none | the ask flow for its `ID-A` |
| toolkit OUTDATED | none | report the hint `/migrate upgrade`; never blocks a unit by itself |

## Allowed `NEEDS` owners by worker

| Worker | May request |
|---|---|
| behavior-extractor | user |
| spec-writer | behavior-extractor (missing technical fact), user |
| migration-planner | spec-writer, behavior-extractor, user |
| task-decomposer | migration-planner, spec-writer (requirement gap), behavior-extractor (missing technical fact), user |
| implementer | task-decomposer (only while no task has started), migration-planner (only while no task has started), spec-writer (only while no task has started), user |
| parity-reviewer | implementer (fix round) |
| doc-writer | user |

Any other owner is reported and the unit stops.

A `NEEDS: user` about legacy behavior whose `verified:` field lists no legacy path and line is not sent to the user. The orchestrator returns it to behavior-extractor, which investigates the legacy code first (conduct rule 10). A library or version question lists its dependency source or URL in `verified:` instead.

## Deadline

`check.sh status` prints the project deadline on its own line (`deadline none` or `deadline <date> days=<n>`). A deadline with `OVERDUE` is a warning in the report and never blocks a unit. When a deadline cannot cover the unit's scope, the worker that finds it ends with `NEEDS: user: <question, quoted>`, and the question offers three options: reduce the scope, extend the deadline, or keep both. The orchestrator stops the unit and runs the ask flow. No worker chooses among the three.

## Dispatch limits

The limits are counted in the artifacts, never in memory, so `/clear` does not reset them:

- Each run of the extract, spec, plan or tasks worker increments `attempts` in its artifact. Past `limit_dispatch`, `check.sh` reports the stage BLOCKED `limit_dispatch` while it is not OK.
- parity-reviewer sets `round` in `review.md`; past `limit_review_rounds`, the review is BLOCKED.
- The implementer's fix mode increments `fix_round` in `review.md`; past `limit_fix_rounds`, the review is BLOCKED.
- The build has no counter: dispatch implementer again only while the `done=` count of the build line rose in its last run.
- When a limit is reached, stop and report the state and the open items. Do not raise the limit or edit a counter yourself.
