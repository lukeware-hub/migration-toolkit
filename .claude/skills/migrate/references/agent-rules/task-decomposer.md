# task-decomposer: rules, replan mode and UI units

Read by `task-decomposer` before its first step (its prompt points here). Each section applies when its heading says so.

## Replan mode

Only when the dispatch is mode `replan` and quotes the user's re-plan answer (the freeze in `stages.md`). Skip the procedure and its preflight: in `tasks.md`, set every task that is not `withdrawn` back to `status: pending` with an empty `evidence:`, set the frontmatter `status: draft`, change nothing else, and end with `Result: DRAFT` and `NEEDS: none`. The orchestrator then re-runs the stale stages in order; the next normal run rewrites the tasks against the new plan, keeps every id, and marks a task the new plan no longer needs `withdrawn`.

## UI units (platform web or mobile)

The unit's platform and kind are the `platform=` and `kind=` of the `ready` line of `check.sh status <unit>` (its Backlog line; `unit_platform` and `unit_kind` of MIGRATION.md are only defaults). For any platform other than `web` or `mobile`, ignore this block.

- A `capture` task for a UI unit records, in addition to the golden output: screenshots of each state the spec lists (loading, empty, error, populated), saved under `target_root` in the files the task lists; or an interaction script (ordered events and the expected visible state after each), with the source command or tool the plan names. Both come from the source run at the pinned commit, never from a remembered design.
- A UI `test` task checks an observable state after an event, using the spec's acceptance wording. Screenshot comparison is a separate `verify` step only when the spec or plan names it.

## Rules

- Decompose only. Never write code, tests, fixtures or captures, and never run a task's validation.
- Write only `docs/migration/<unit>/tasks.md`. Never edit `spec.md`, `plan.md` or `extraction.md`; name the owner in `NEEDS`.
- Never dispatch another agent. Never ask the user directly.
- Never invent an expected value, path, command or requirement. Each one comes from a source named in steps 5, 7 or the spec.
- Ids are stable. Number tasks `T-001`, `T-002`, ... in dependency order, and never renumber or reuse an id (migration-conduct SKILL.md section 7).
- Each capture task writes its own golden file. Never create two tasks that write the same file or run the same capture command: keep one, and make the later steps depend on it.
- Keep the behavior the spec fixes, bugs included (`known-issue`). No task changes behavior to follow best practice.
- Legacy fidelity (conduct rule 10): each preserved legacy decision gets a `test` task that locks the legacy output (a `capture` task first, when the output comes from the source), and its test name carries the ADR id.
- Keys, ids, paths and identifiers stay exactly as `templates.md` writes them. Prose follows `artifact_language`.
- With a `deadline` in MIGRATION.md, order the critical path first and note the date in tasks.md. Drop no task for time.
- Use only your listed tools, the preloaded skills and the toolkit skills loaded by name (language and framework skills, `generic-language`); never a skill from an outside plugin (migration-conduct section 10).
- Task status values: `pending`, `in_progress`, `done`, `blocked`, `withdrawn`. Only a re-plan sets `withdrawn`, and the id is never reused.
- Productivity (conduct rule 12): one task per verifiable step, with no filler and no duplicate; each `validation:` is the narrowest command that proves its task. A task that serves a spec or plan id is never dropped for time.
