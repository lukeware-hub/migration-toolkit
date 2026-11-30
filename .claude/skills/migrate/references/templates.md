# Templates

Read this when you create an artifact. Keep the frontmatter keys and ids exactly. Write the labels and prose in `artifact_language` (docs in `doc_language`), and keep identifiers, paths, ids and literals as they are. Each template starts with `status: draft`. Set `ok` only when the stage's criteria hold (`stages.md`).

Attempts: the worker of extraction, spec, plan and tasks increments the frontmatter `attempts` once per run (1 on the first run). The count lives in the artifact, so `/clear` does not reset it: past `limit_dispatch`, `check.sh` reports a stage that is not OK as BLOCKED `limit_dispatch`. In `review.md`, parity-reviewer sets `round` and the implementer's fix mode increments `fix_round`, checked against `limit_review_rounds` and `limit_fix_rounds`.

## Machine headings

`check.sh` reads these headings and labels as machine keys. Each one is accepted in English or in its pt-BR alias, exactly as written here (function `heading_alts`). Any other translation is not recognized: with an `artifact_language` or `doc_language` other than English or pt-BR, use the English key.

| English | pt-BR alias |
|---|---|
| Gaps | Lacunas |
| Closure checklist | Checklist de fechamento |
| Notes | Notas |
| Open items | Itens em aberto |
| Legacy decisions contrary to best practice | Decisões legadas contrárias às boas práticas |
| Decision | Decisão |
| Legacy evidence | Evidência legada |
| Reason to keep the legacy behavior | Motivo para manter o comportamento legado |
| Best practice contradicted | Boa prática contrariada |
| Justification | Justificativa |
| Consequences | Consequências |
| Route and params | Rota e parâmetros |
| Screen | Tela |
| UI states | Estados da UI |
| Interactions and events | Interações e eventos |
| Navigation in and out | Navegação de entrada e saída |
| Strings and i18n | Textos e i18n |
| Accessibility | Acessibilidade |
| Command line | Linha de comando |
| Messages and delivery | Mensagens e entrega |
| Schedule | Agendamento |
| Public API | API pública |
| Data objects | Objetos de dados |
| Backlog | Backlog |
| Class | Classe |
| Probe | Sonda |
| Source | Fonte |
| blocking | bloqueante |
| resolution | resolução |

The doc's Sources table rows also accept `extração`, `plano` and `tarefas` for `extraction`, `plan` and `tasks`.

Hashes: `upstream_*` values come from `sh "${CLAUDE_SKILL_DIR}/scripts/check.sh" hash <file>`, and `upstream_migration` from `check.sh hash-migration`. `scope_hash` comes from `sh "${CLAUDE_SKILL_DIR}/scripts/check.sh" scope <unit>`. Never compute them by hand.

## docs/migration/MIGRATION.md

```markdown
---
toolkit_version: 0.1.0
source_language:
source_version:
source_framework:
source_repo:
source_ref:
source_sha:
source_snapshot:
source_root: .
target_language:
target_version:
target_framework:
target_root: .
doc_root: docs
unit_platform: backend | web | mobile | cli | batch | library | data
unit_kind: endpoint | feature | screen | job | consumer | command | library | sql | shared
artifact_language:
doc_language:
limit_dispatch: 2
limit_review_rounds: 3
limit_fix_rounds: 2
deadline: none
---

# Migration: <source> to <target>

## Target conventions
- Layout:
- Allowed libraries (name, version, URL that confirms the version):
- Forbidden libraries or patterns:
- Naming:

## Non-functional requirements
- NFR-001: <latency, throughput, observability, security or deployment requirement>; set by: <user, date>
(Only requirements the user states. The source's own limits are facts in the extraction, not NFRs.)

## Backlog
1. <unit-id> | <platform> | <kind> | <entry point> | depends: none | service: <target service from ARCHITECTURE.md, or none>
2. <unit-id> | <platform> | <kind> | <entry point> | depends: <unit-id>, <unit-id> | service: <service, or none>
```

`unit_platform` and `unit_kind` are only the defaults for a Backlog line that leaves its column empty: each unit has its own platform and kind, so one migration may mix platforms (full-stack). `source_framework` and `target_framework` are empty when the language skill alone covers them (`migration-conduct` section 10). Platforms: `backend`, `web`, `mobile`, `cli`, `batch`, `library`, `data`. Kinds: `endpoint` (HTTP operation), `feature`, `screen`, `job`, `consumer`, `command`, `library`, `sql`, `shared` (code that several units reuse: models, auth middleware, schema; the units that reuse it list it in `depends:`). `depends:` names Backlog ids only; `check.sh status` prints `deps UNKNOWN` for an id missing from the Backlog and `deps CYCLE` for a cycle.

## docs/migration/ARCHITECTURE.md

Written by migration-planner in `architecture` mode, after the backlog and before the first unit plan. Optional when the target keeps the source structure (`target_architecture: same` in the frontmatter).

```markdown
---
stage: architecture
status: draft
target_architecture: same | new
upstream_migration: <check.sh hash-migration>
---

# Target architecture

## Contexts and services
- <service>: responsibility; units: <unit-id>, ...; owns data: <tables or stores>

## Unit mapping
| Unit | Target service | Shape (1:1, split, merge) | Source evidence |
|---|---|---|---|

## Shared domain
- <type or rule shared across units>: owner service; `<path>:<line> @<sha7>`

## Data ownership and migration
- <store>: source schema `<path>:<line> @<sha7>`; target owner; strategy: shared DB | copy + backfill | dual-write | sync (ID-NNN)

## Integrations and events
- <external system or event>: contract `<path>:<line> @<sha7>`; target producer/consumer

## Cutover
- Shape: strangler facade | branch by abstraction | parallel run (ID-NNN)
- Order: <unit or service order, following Backlog depends>
- Rollback: <how traffic returns to the legacy>
- Legacy decommission criterion: <observable check>

## Decisions
### ID-A001 <title>
- status: proposed | accepted | withdrawn
- reason:
```

## <unit>/extraction.md

```markdown
---
unit: <unit-id>
stage: extract
status: draft
attempts: 1
source_sha: <source_sha of MIGRATION.md at extraction time>
---

# <unit-id>

## Entry points
- `<path>:<line> @<sha7>` <symbol>

## Flow
1. <step> — `<path>:<line> @<sha7>`

### BR-<SLUG>-001 <short title>
- Class: none | numeric | serialization | encoding
- Statement:
- Trigger or condition:
- Effect:
- Error or status:
- Evidence: `<path>:<line> @<sha7>` "<exact snippet of one source line inside that range>"
- Probe: <command run on the pinned runtime, with its version> -> <decisive output>. Required when Class is numeric, serialization or encoding.

## Numeric and type semantics
- <fact> — `<path>:<line> @<sha7>`
(rounding, precision, overflow, encoding, time zone, ordering, null handling)

## Legacy decisions contrary to best practice
- DEC-001: <decision>; contrary to: <practice>; source: <official URL or dependency source at the pinned version>; `<path>:<line> @<sha7>`
- none found: <the search that was run, with the paths read>

## Data structures
- <type>: fields, types, defaults, nullability, `<path>:<line> @<sha7>`

## Shared dependencies
- <dependency>: how the unit uses it, `<path>:<line> @<sha7>`

## Gaps
- <symbol or question>: <reason>
- deferred-capture DC-NNN: <behavior the golden capture settles at build> — `<path>:<line> @<sha7>` (a border behavior, see migration-conduct section 1a)

### PEND-001 <question for the user that the source does not settle>
- blocking: yes
- verified: <paths, lines and URLs checked>
- resolution:

## Closure checklist
- [ ] every entry point traced
- [ ] every unresolved symbol resolved or listed under Gaps
- [ ] `check.sh symbols` reviewed: every listed symbol fixed or explained
- [ ] every response path mapped (success, each error, each exception) — backend; for `web` or `mobile`, every UI state mapped instead (loading, empty, each error, success) with its route or screen transition. For an HTTP operation, the trace covers input binding and validation, each error response, persistence, and the border items (start-up, log, configuration) as `deferred-capture` entries
- [ ] `check.sh cites` passes, quotes included (every rule's snippet is inside its cited range)
- [ ] every rule has evidence and a quoted snippet
- [ ] every legacy decision listed under `## Legacy decisions contrary to best practice`, with its evidence, or `none found` with the search that was run
- [ ] by kind (keep only the line of the unit's kind): `consumer` message contract (fields, format, headers), ack or nack, retry and dead-letter, idempotency; `job` schedule or cron expression with its time zone, overlap and missed runs; `command` arguments and flags with defaults, exit codes, stdout and stderr; `library` public API surface (exported symbols, signatures) and versioning; `sql` procedures, triggers, transactions, isolation and locks; `shared` every unit that uses it and the contract it relies on
```

A question that blocks the extraction is a `PEND-` block under `## Gaps`, so it survives `/clear`; the ask flow collects it, and behavior-extractor writes the resolution there with its kind.

## <unit>/spec.md

```markdown
---
unit: <unit-id>
stage: spec
status: draft
attempts: 1
upstream_extraction: <check.sh hash of extraction.md>
---

# <unit-id> specification

## Scope
- NG-001: <non-goal>
- AG-001: <anti-goal>

## Functional requirements

### FR-001 <title>
- Source: BR-<SLUG>-001
- Acceptance: <observable check>

## Target requirements

### TS-001 <title>
- Source: FR-001, or `path:line @sha7`, or the MIGRATION.md convention it follows
- Acceptance: <observable check>

## Pending decisions

### PEND-001 <question>
- blocking: yes | no
- options: <a>; <b>
- recommendation: <option>
- default: <what you would use, and its kind>
- resolution:
```

## <unit>/plan.md

```markdown
---
unit: <unit-id>
stage: plan
status: draft
attempts: 1
upstream_spec: <check.sh hash of spec.md>
---

# <unit-id> plan

## Target design

## Construct mapping
| Source construct | Target construct | Parity risk |
|---|---|---|

## Dependencies
| Name | Version | Source of the version (URL) |
|---|---|---|

## Decisions

### ID-001 <title>
- status: proposed | accepted | withdrawn
- reason:

## Legacy decisions (ADR)
- ADR-001: `docs/migration/adr/ADR-001-<slug>.md` (candidate DEC-001)

## Data migration
- none, or per store the unit writes: schema change, backfill, dual-write or sync, reconciliation check (from ARCHITECTURE.md)

## Cutover
- Route: <how traffic reaches the target for this unit: facade rule, feature flag>
- Rollback: <how it returns to the legacy>

## Parity harness
- Golden capture: <command that records source output on the pinned runtime, outside the snapshot>
- Differential (L3): <command that runs source and target on the same inputs and compares>, or `NOT AVAILABLE: <reason>`
- Golden comparison (L2): <command that compares the target output with the golden files>

## Border captures (deferred-capture)
- deferred-capture DC-NNN: <border behavior> — capture command: <command on the pinned runtime>; record: `docs/migration/<unit>/captures.md`, section <id>

## Validation
- <step>: <validation command from the target gate>
- coverage: <command and threshold, from ID-NNN, or `90% (toolkit default)`>

First pass rule: the layout, the golden paths, the capture and comparison commands, the coverage command and every library version are written in this stage. All library choices go to the user in one NEEDS batch. A command that cannot run on this machine is written `NOT RUN: <reason>`, never left out.

## Trace
- FR-001 -> <construct rows, TS- ids or ID- ids>
```

## <unit>/tasks.md

```markdown
---
unit: <unit-id>
stage: tasks
status: draft
attempts: 1
upstream_spec: <check.sh hash of spec.md>
upstream_plan: <check.sh hash of plan.md>
---

# <unit-id> tasks

### T-001 <title>
status: pending
kind: capture | setup | test | impl | verify
depends: none
files: <paths relative to target_root, comma separated>
spec: FR-001
validation: <command>
evidence:
```

Task status: `pending`, `in_progress`, `done`, `blocked` or `withdrawn`. `withdrawn` is set only by a re-plan for a task the new plan no longer needs: it is closed, needs no evidence, leaves the build count (`done=<n>/<total>`), and its id is never reused. Kinds: `capture` records golden output from the source; `setup` prepares the target; `test` writes a failing test; `impl` makes tests pass; `verify` runs the whole gate. `evidence:` is empty until the task is done; then it holds the command and its decisive result.

Granularity: one `test` task per cluster of FR ids, with a table of cases inside it; one `capture` task per corpus of inputs, never one per case. A border capture (plan section Border captures) is one `capture` task whose `spec:` names its deferred id (`DC-NNN`); it runs in build, not before. A task whose validation is `NOT RUN: <reason>` because of a waiver is valid; it is never marked `done`.

## <unit>/review.md

```markdown
---
unit: <unit-id>
stage: review
status: draft
round: 1
fix_round: 0
scope_hash: <check.sh scope <unit>>
evidence_level: L0 | L1 | L2 | L3
verify: pass | fail | NOT RUN
---

`status: ok` requires `verify: pass` and `evidence_level` L2 or L3 (`check.sh` marks L0 or L1 with `status: ok` INVALID); below L2 the status stays `draft` or `blocked` and the review states `parity not proven`. `round` is set by parity-reviewer; `fix_round` is incremented only by the implementer's fix mode, and parity-reviewer keeps it when it rewrites the file.

# <unit-id> review

### RV-001 <title>
status: open | fixed | dismissed | blocked
severity: high | medium | low
evidence: `<target path>:<line>` and `<source path>:<line> @<sha7>`
finding: <what differs>
fix: <what the code must do>
```

## docs/migration/adr/ADR-NNN-<slug>.md

One file per legacy decision (`DEC-NNN`) that contradicts best practice and must be kept. The id is global and never reused. `check.sh adr <unit>` validates the sections, the citations and the coverage.

```markdown
---
id: ADR-001
status: accepted
unit: <unit-id>
candidate: DEC-001
source_sha: <full source_sha from MIGRATION.md>
---

# ADR-001 <decision title>

## Decision
<the legacy behavior, as the code implements it>. Evidence: `<path>:<line> @<sha7>`.

## Legacy evidence
- `<path>:<line> @<sha7>` <what the line does>
- <intent: comment, constant, test, document or commit, each with its citation>

## Reason to keep the legacy behavior
<why the migration keeps it: a caller, stored data or a business rule depends on it>

## Best practice contradicted
<the practice, and its source: official URL, or the dependency source at the pinned version>

## Justification
<why keeping it is right for this migration now, and what would change this decision>

## Consequences
- <what the target code does, and the test that locks it (its name carries ADR-001)>
- <what a future change must do to supersede this ADR>
```

## <doc_root>/<unit>.md

```markdown
---
unit: <unit-id>
stage: doc
status: draft
scope_hash: <check.sh scope <unit>>
---

# <unit-id>

## Sources
One row per ADR of the unit; the first cell is the ADR id.
| Source | cksum |
|---|---|
| extraction | <check.sh hash of extraction.md> |
| spec | <check.sh hash of spec.md> |
| plan | <check.sh hash of plan.md> |
| tasks | <check.sh hash of tasks.md> |
| ADR-001 | <check.sh hash of docs/migration/adr/ADR-001-<slug>.md> |
```

The sections follow `.claude/agents/doc-writer.md`. A `web` or `mobile` unit adds the UI sections, and a unit of kind `command`, `job`, `consumer`, `library` or `sql` adds `## Command line`, `## Schedule`, `## Messages and delivery`, `## Public API` or `## Data objects` (or their pt-BR alias, Machine headings above). `status: ok` needs the review OK; otherwise the doc is STALE `review-not-ok`.
