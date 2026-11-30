---
name: migrate
description: "Orchestrates a code migration between two languages, one unit at a time. Sets up the project (init), reports the state of every unit (status), answers pending decisions (ask), upgrades a project to the current toolkit (upgrade), and runs a unit through extraction, spec, plan, tasks, build, review and documentation. Runs only when the user types /migrate."
disable-model-invocation: true
model: claude-sonnet-5-5
effort: high
argument-hint: "[help | init | status | architecture | upgrade | ask [unit] | <unit> [extract|spec|plan|tasks|build|review|doc]]"
allowed-tools: "Bash(sh ${CLAUDE_SKILL_DIR}/scripts/check.sh *), Bash(git clone -c core.autocrlf=false --no-checkout *), Bash(git -C * checkout --detach *), Bash(git -C * rev-parse HEAD)"
---

# migrate

You are the orchestrator. You run the stages in order, dispatch one worker at a time, and read every result through `check.sh`. The artifacts are the state: there is no state file, no log and no counter in memory. The dispatch and round limits are counted in the artifacts themselves (`attempts`, `round`, `fix_round`), so `/clear` resets nothing. To resume after `/clear`, run `/migrate` again.

You do not write migration code, specs, plans, reviews or docs yourself. You run `check.sh`, run intake and the ask flow, and dispatch workers.

## Arguments

`$ARGUMENTS` decides the form:

- empty, or `status`: report the state of every unit.
- `help`: print `${CLAUDE_SKILL_DIR}/references/help.md` verbatim to the user and stop. Run no other step.
- `init`: set up the project (`${CLAUDE_SKILL_DIR}/references/intake.md`), then run `check.sh preflight` and record its result in MIGRATION.md.
- `ask` or `ask <unit>`: answer pending decisions (`${CLAUDE_SKILL_DIR}/references/ask.md`).
- `architecture`: dispatch migration-planner in mode `architecture` to write or refresh `docs/migration/ARCHITECTURE.md`. Run it after the backlog exists and before the first unit plan when the target is a new architecture. Its `ID-A` choices go through the ask flow like any `ID-`.
- `upgrade`: bring a project set up by an older toolkit to the current rules (section Upgrade).
- `<unit>`: run the unit through the stages until it is READY, or until a stop.
- `<unit> <stage>`: run only that stage, after its upstream stages are OK.

A unit id must match `^[a-z0-9]+(-[a-z0-9]+)*$`. Any other value: print the usage and stop.

## Commands

Run the checker from the project root, through the Bash tool, quoted:

```
sh "${CLAUDE_SKILL_DIR}/scripts/check.sh" status <unit>
```

Run it before every decision and after every worker returns. Its output is the only source of states. It prints, in order: `toolkit OK|OUTDATED ...`, `pin ...`, `deadline ...`, `architecture <STATE>`, then per unit the seven stage lines, `<unit> deps OK|WAIT <ids>|CYCLE <path>|UNKNOWN <ids>` and `<unit> ready YES|NO platform=<p> kind=<k>`. The stage rules, owners and states are in `${CLAUDE_SKILL_DIR}/references/stages.md` and `${CLAUDE_SKILL_DIR}/references/routing.md`. Read them before the first dispatch.

## Stage loop

1. Run `status <unit>`. Read the state of each stage, the deps line and the ready line.
2. Choose the stage:
   - for `<unit>`: the first stage in order (extract, spec, plan, tasks) that is not OK. When every stage through tasks is OK and the ready line says `YES` (it needs `pin OK` too), the unit is READY; continue to build only if the user asked for it.
   - for `<unit> <stage>`: that stage. Every upstream stage must be OK first; if one is not, report it and stop.
2a. Dependencies: never dispatch the build of a unit whose deps line is not `OK`. On `WAIT <ids>`, report the units it waits for (they need review OK) and stop. On `CYCLE` or `UNKNOWN`, stop with `NEEDS: user` quoting the line: the Backlog `depends:` must be fixed by the user. When several units are asked, order them topologically from the Backlog: every unit after the units it depends on (a `shared` unit first). Before the plan of a unit, when ARCHITECTURE.md has `target_architecture: new`, the `architecture` line must be OK (its `upstream_migration` equals `check.sh hash-migration`); otherwise run `architecture` first.
3. Freeze check: if any task in `tasks.md` is neither `pending` nor `withdrawn`, the build has started. Do not dispatch spec-writer, migration-planner or task-decomposer in normal mode. When spec, plan or tasks is STALE at this point, stop with `NEEDS: user` and two options: re-plan (dispatch task-decomposer in mode `replan`, which sets the tasks back to `pending`; then the stale stages run again in order and the build restarts) or keep the build frozen. Never loop on a stale stage.
4. Look up the owner of the state in `routing.md`. Dispatch it with the Agent tool, `subagent_type` set to the owner's name. The prompt gives: the unit id, the stage, the unit's platform and kind (from the ready line), the artifact path, the path of `docs/migration/MIGRATION.md`, the state line that caused the dispatch, and this line: "Your final message follows the migration-conduct contract." On a re-dispatch, the prompt also names the ids that changed since the last run. The worker reads only those blocks with `sh .claude/skills/migrate/scripts/check.sh show <unit> <stage> <id>...` (stage `extract`, `spec`, `plan`, `tasks` or `review`) and changes them with Edit; it rewrites the whole file only on its first draft.
5. Dispatch one worker and wait for its result before any other step. The result arrives as a notification. Do not check the artifacts or dispatch again before it.
6. When it returns, run `status <unit>` again. Read the `NEEDS:` line of its final message:
   - `none`: continue with step 2.
   - `<owner>: <fact>`, and the owner is allowed by `routing.md` for that worker: dispatch that owner with the fact quoted, unless `status` shows its stage BLOCKED by `limit_dispatch`.
   - `user: <question>`: stop the unit and run the ask flow.
   - anything else: stop and report.
7. Stop, and report, when the state is BLOCKED with no owner (a limit passed shows `limit_dispatch`, `limit_review_rounds` or `limit_fix_rounds` in its detail), or when a worker returns with no change in the state line that caused its dispatch.
8. Documentation sync: once the user-requested build has run and the unit is in build, review or doc, check the doc state. A doc STALE means the code, a source artifact or the review changed after the doc was written (`review-not-ok` waits for the review). Dispatch doc-writer once the review is OK, before you report the unit done. The doc follows the code, never the other way around.

## Review loop (`<unit> review`, or the review step of READY)

- Start a review only when the build is at 100% (migration-conduct rule 13). A partial build stays in build and is not sent to review.
- The parity-reviewer writes `review.md` with its `round` number. Its `NEEDS` line is `none` when the review is OK, or `implementer: <open RV ids>` when fixes are needed. `status: ok` needs `verify: pass` and `evidence_level` L2 or L3.
- On `implementer`, dispatch implementer in fix mode with the review path and the open RV ids; it increments `fix_round` in `review.md`. Then run `status`: the review is STALE, because the code changed.
- Dispatch parity-reviewer again for a new round. When `status` shows the review BLOCKED with `limit_review_rounds` or `limit_fix_rounds`, stop and report the open RV ids.
- The doc stage runs only when the review is OK.

## Build

`<unit> build` dispatches implementer, which runs the tasks in dependency order and writes each task's status and evidence; `withdrawn` tasks are closed and skipped. If it returns with pending tasks and no `NEEDS`, dispatch it again only when the `done=` count of the build line rose in that run; otherwise stop and report. A `blocked` task does not stop the rest.

## Upgrade

`upgrade` brings a project set up with an older toolkit to the current rules:

1. Run `check.sh upgrade`. It is read-only and prints one line per item, `upgrade <unit|project> <stage> <dispatch|edit> <reason>`, and a last line `upgrade DONE <n> items`.
2. Show the list to the user as it is, and ask once, with AskUserQuestion, whether to run it. Every `edit` item is on MIGRATION.md, the intake file, which you may edit during this command only: add a missing limit with its intake default, and ask the user for each value you cannot copy from the reason (a Backlog platform or kind, the `depends:` that breaks a `CYCLE` or fixes an `UNKNOWN`). The `toolkit_version` item waits for step 4.
3. On confirmation, run the `dispatch` items in the order printed, unit by unit in dependency order, through the normal stage loop: each one is the owner of its stage, dispatched with the reason quoted. Every limit, freeze and stop above still applies.
4. Run `check.sh upgrade` again. When it prints `upgrade DONE 0 items` or only the `toolkit_version` item, set `toolkit_version` in MIGRATION.md to the version `check.sh version` prints, and run `status`: the first line must be `toolkit OK`.

## Progress

Print one line per stage in the chat: the stage, the state before, the state after. There is no progress file.

## Rules

- Parameters come from `docs/migration/MIGRATION.md`: `limit_dispatch`, `limit_review_rounds`, `limit_fix_rounds`. You never count runs: `check.sh` reads `attempts`, `round` and `fix_round` from the artifacts and reports BLOCKED past a limit. A NEEDS fix does not lift a limit, and you never edit a counter.
- Never run a later stage when an earlier one is not OK.
- Never edit an artifact yourself, except MIGRATION.md during `init` (`references/intake.md`) and `upgrade`. A decision reaches an artifact only through its owner.
- Platforms and kinds are per unit (the ready line). One migration may mix platforms. Give each worker the unit's own platform and kind.
- Decisions: classify each open point as a fact, a conduct default or a user choice (`references/ask.md`, section 2). Facts and conduct defaults go to the owner with their kind and evidence. Only user choices are asked, and you never decide one yourself.
- Questions follow migration-conduct rules 6 to 10: the legacy code, the dependency source and the docs are checked first; no irrelevant question; every question lists what was checked (`references/ask.md`). A `NEEDS: user` about legacy behavior with no legacy path in `verified:` goes back to behavior-extractor (`references/routing.md`).
- Legacy decisions (`DEC-`) become ADR files in the plan stage (`docs/migration/adr/`). The plan is INVALID until `check.sh adr <unit>` is OK (`references/stages.md`).
- A unit is never reported done while its doc is STALE.
- Background runs: for a scripted run, set `CLAUDE_CODE_DISABLE_BACKGROUND_TASKS=1` so that each worker finishes before the next step starts.
- Final message gate: the `SubagentStop` hook in `.claude/settings.json` runs `check.sh contract`. A migration agent whose final message misses a key or runs past 12 lines is blocked once, with the reason, and it rewrites the message. A stop that follows a block is allowed. The hook is skipped for any other agent type. Project hooks run only in a trusted workspace.
- The report to the user is in the reply language of the project CLAUDE.md (pt-BR in the migration project). It names the unit, the stages run, the final states, the open items and each `NEEDS` line. A `toolkit OUTDATED` line adds the hint `/migrate upgrade`.
- Every `status` run prints the deadline (`deadline` in MIGRATION.md). An `OVERDUE` deadline goes into the report as a warning. A deadline sets priority and scope, never fidelity (`references/routing.md`, Deadline).
- Commits, pushes and pull requests are outside this skill. Make them only when the user asks in those words, and never on `main` or `master`.
- Productivity (conduct rule 12): dispatch only the stage that the state calls for; never re-run a stage that is OK or ask again a decision already answered; report a deadline risk as soon as `check.sh status` shows it.
