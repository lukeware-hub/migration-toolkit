# mod-migration-toolkit

English | [Português (Brasil)](README.pt-BR.md)

> Agentic code migration for [Claude Code](https://claude.com/claude-code): move a system from one language or
> framework to another **without changing what it does**.

[Install guide](docs/INSTALL.md) · [Flow diagram](docs/architecture/migration-flow.html) · [Changelog](CHANGELOG.md)

The toolkit is a set of Claude Code agents, skills, hooks and a checker script that you drop into the project that
will receive the migrated code. It migrates one **unit** at a time (an HTTP operation, a screen, a job, a message
consumer, a CLI command, a library module, a SQL object…). Each unit goes through seven stages, each owned by one
agent, and every stage writes an artifact that a deterministic shell checker validates before the next one starts.

Its rules are strict on purpose:

- **The legacy code is the source of truth.** Every statement about the old system cites `path:line @sha7` at a
  pinned commit. No citation, no fact.
- **No invented behavior.** A business rule is what the code does, bugs included (`known-issue`). A legacy decision
  that contradicts best practice is kept and recorded in an ADR.
- **Parity is proven, not assumed.** The new code is built test first; a parity reviewer compares it with the
  source in review rounds until no finding is open.
- **Docs follow the code.** Each unit doc records the hashes of its sources; when the code or a source changes, the
  doc becomes STALE and must be regenerated.

Contents: [How it works](#how-it-works) · [Requirements](#requirements) · [Install](#install) ·
[Usage](#usage) · [migrate-dashboard](#the-migrate-dashboard-mod) · [Languages](#languages-and-frameworks) ·
[Unit kinds](#platforms-and-unit-kinds) · [States](#states) · [Model](#model-and-effort) ·
[Upgrading](#upgrading-a-project) · [Repository layout](#repository-layout) ·
[Update and uninstall](#update-and-uninstall) · [Renamed from migration-toolkit](#renamed-from-migration-toolkit) ·
[Limits](#known-limits) · [Privacy and safety](#privacy-and-safety) · [Develop and test](#develop-and-test) ·
[License](#license)

The repository is named `mod-migration-toolkit` because it also holds a mod with its own pane inside Claude Code
(`mod-migrate-dashboard`). It is both a toolkit you copy into a project and a Claude Code marketplace.

## How it works

![Migration flow](docs/architecture/migration-flow.png)

The interactive version (pan, zoom, search, light and dark, SVG/PNG export) is
[`docs/architecture/migration-flow.html`](docs/architecture/migration-flow.html); its source is
[`migration-flow.json`](docs/architecture/migration-flow.json) (an [Archify](https://github.com/tt-a1i/archify)
workflow).

1. **`/migrate init`** records the source repository, the pinned commit, the target language and the units in
   `docs/migration/MIGRATION.md`, clones a read-only snapshot of the source at that commit, and runs a preflight of
   runtimes and Docker images.
2. **`/migrate <unit>`** runs the orchestrator. It reads the state of every stage with `check.sh status`, dispatches
   the owner of the first stage that is not OK, waits for it, and checks again. It never writes code or artifacts
   itself.
3. The **planning stages** run until the unit is **READY**: extract, spec, plan, tasks.
4. The **delivery stages** run when you ask for them: build, review (with fix rounds), doc.
5. A question only the user can answer (a choice the legacy code does not decide) stops the unit with
   `NEEDS: user`. **`/migrate ask`** collects and records the answers.

| Stage | Agent (alias) | Writes | What it does |
|---|---|---|---|
| extract | `behavior-extractor` (Eduardo) | `docs/migration/<unit>/extraction.md` | Reads the legacy code at the pin and lists its behavior and business rules (`BR-`), each with a citation and a quoted line. |
| spec | `spec-writer` (Sofia) | `spec.md` | Functional requirements (`FR-`, each traced to a `BR-`), target requirements (`TS-`), non-goals and pending decisions (`PEND-`). |
| plan | `migration-planner` (Paula) | `plan.md`, `docs/migration/adr/ADR-*.md` | Maps each source construct to a target construct, pins dependency versions with their URLs, records decisions and ADRs. |
| tasks | `task-decomposer` (Tiago) | `tasks.md` | Ordered tasks (capture, setup, test, impl, verify) with dependencies, files and validation commands. |
| build | `implementer` (Isabela) | target code + task evidence | Test first; every FR and core BR covered by a passing unit test that reproduces the legacy behavior. |
| review | `parity-reviewer` (Rafael) | `review.md` | Reads each cited behavior in the new code and tests, records findings (`RV-`), and repeats rounds until none is open. |
| doc | `doc-writer` (Daniela) | `<doc_root>/<unit>.md` | Plain-language documentation of the implemented code, with citations and source hashes. |

**The checker.** [`check.sh`](.claude/skills/migrate/scripts/check.sh) is a POSIX shell script (no dependencies
beyond `sh`, `awk`, `cksum`, `git`) and the only source of states. It validates frontmatter, citations against the
snapshot, quoted snippets, id coverage (every BR in the spec, every FR and TS in the plan and tasks), upstream
hashes, task evidence, review rounds, ADRs, limits and dependencies between units. Two hooks in
[`.claude/settings.json`](.claude/settings.json) use it: `SessionStart` prints the status, and `SubagentStop`
enforces the final-message contract of every migration agent.

## Requirements

| Dependency | Needed for | Notes |
|---|---|---|
| [Claude Code](https://claude.com/claude-code) | everything | CLI, desktop app or IDE extension. |
| `git` | snapshot of the source, install | On Windows install [Git for Windows](https://git-scm.com/download/win): its **Git Bash** provides `sh`. |
| POSIX `sh`, `awk`, `cksum` | `check.sh` | Present on Linux and macOS; Git Bash on Windows. |
| [GitHub CLI `gh`](https://cli.github.com) | optional | Only when the source is a GitHub repository; the `gh-check` skill verifies it. |
| The source and target runtimes | build and parity probes | Whatever the languages need (for example Java 21, Node 22). `check.sh preflight` lists what is missing. |
| Docker | optional | Golden captures and parity runs that need the legacy service running. |
| Python 3 + PyYAML | toolkit tests only | Not needed to run migrations. |

## Install

There are two parts, and you can install either one on its own:

1. **The toolkit** (agents, skills, hooks and the checker): copied into the project that will receive the migrated
   code with `install.sh` (Linux, macOS, Git Bash) or `install.ps1` (Windows PowerShell).
2. **The `mod-migrate-dashboard` mod**: a Claude Code plugin with the dashboard pane, installed with the plugin
   commands.

### The toolkit

Run from the project that will receive the migrated code:

```sh
# Linux, macOS, Git Bash
curl -fsSL https://raw.githubusercontent.com/lukeware-hub/mod-migration-toolkit/main/install.sh | sh -s -- --target . --with-dashboard
```

```powershell
# Windows PowerShell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/lukeware-hub/mod-migration-toolkit/main/install.ps1))) -Target . -WithDashboard
```

The installer copies `.claude/agents`, `.claude/skills` and `.claude/docs`, writes the toolkit instructions to
`.claude/migration-toolkit.md` and imports them from your `.claude/CLAUDE.md` (an existing file is kept), creates or
merges `.claude/settings.json`, updates `.gitignore`, and, with `--with-dashboard`, installs the mod. It is
idempotent. Options:

| option | what it does |
|--------|--------------|
| `--target <dir>` | the project that will receive the migrated code (default: the current folder) |
| `--with-dashboard` | also installs the `mod-migrate-dashboard` mod |
| `--dashboard-only` | installs only the mod |
| `--ref <tag\|branch>` | pins a release or branch of this repository |
| `--dry-run` | shows what it would do and changes nothing |
| `--force` | when it cannot merge `.claude/settings.json` (no `python3` or `node`), replaces the file instead of printing the block to paste |

To read it before running it, download `install.sh`, open it, then run it with `--dry-run`. Every option, the
manual install and a step-by-step section written for Claude Code itself are in **[docs/INSTALL.md](docs/INSTALL.md)**.

> Why a copy and not a Claude Code plugin? The agents call the checker by its project path
> (`.claude/skills/migrate/scripts/check.sh`) and the toolkit relies on project instructions (`CLAUDE.md`), which a
> plugin cannot provide. The dashboard, which needs neither, is a plugin.

### The dashboard mod

**Option A: inside Claude Code** (type this in the chat box):

```
/plugin marketplace add lukeware-hub/mod-migration-toolkit
/plugin install mod-migrate-dashboard@mod-migration-toolkit
```

**Option B: from a terminal:**

```
claude plugin marketplace add lukeware-hub/mod-migration-toolkit
claude plugin install mod-migrate-dashboard@mod-migration-toolkit
```

**Option C: ask Claude.** Say: "install the mod-migrate-dashboard plugin from the lukeware-hub/mod-migration-toolkit
marketplace". Claude runs the commands of option B.

Then **start a new Claude Code session** in the project (or restart the app) so the pane is loaded. Check it with
`claude plugin list`: you should see `mod-migrate-dashboard@mod-migration-toolkit`, status enabled.

## Usage

Open the project in Claude Code and type:

| Command | What it does |
|---|---|
| `/migrate init` | Sets up the project: asks only what `MIGRATION.md` does not give (source, pin, target, units, languages), clones the snapshot, checks the pin, runs the preflight, and writes the confirmed units to the backlog. |
| `/migrate` or `/migrate status` | State of every stage of every unit, the dependencies and the deadline. Read-only. |
| `/migrate <unit>` | Runs extract, spec, plan and tasks until the unit is READY or stops. The build runs only when you ask. |
| `/migrate <unit> <stage>` | Runs one stage (`extract`, `spec`, `plan`, `tasks`, `build`, `review`, `doc`); upstream stages must be OK. |
| `/migrate ask [unit]` | Answers the pending decisions that the legacy code does not settle. |
| `/migrate architecture` | Writes `docs/migration/ARCHITECTURE.md` when the target has a new architecture. |
| `/migrate upgrade` | Brings a project set up with an older toolkit to the current rules. |
| `/migrate help` | Shows the help. |

How to name units:

- **Backend HTTP operation:** method and path, for example `POST /v1/users` → unit id `post-v1-users`.
- **Web or mobile screen:** route or screen file, for example `src/app/checkout/payment/page.tsx` → `checkout-payment`.
- **Job, consumer, command, library module, SQL object:** its file or name.
- **From a collection:** a Postman, OpenAPI or Apidog export (backend) or a Figma or storyboard (frontend), used only
  to list operations or screens; secrets become `<redacted>`.

The state lives in the artifacts, so `/clear` loses nothing: run `/migrate` again to resume.

## The migrate-dashboard mod

A Claude Code pane that shows the whole migration at a glance: units migrated, tasks done, withdrawn and open,
totals of FR, TS and BR, one row per unit with its seven stage dots, review round and open findings, the health of
each unit, and a legend. It also adds a status line entry (`Migração 4/6 prontos · 1 bloqueada`) and the
`/migrate-dashboard [refresh | close | <folder>]` command.

```
◆ Migração   /migrate status                       pin 7c73686  ·  prazo none  ·  fonte check.sh  ·  12:58

ENDPOINTS MIGRADOS      TAREFAS                          SPECS     TOTAIS
▬▬▬▬▬▬ 6/6 prontos      752 done   177 withdrawn   0 abertas    603 FR    590 BR   603 FR   118 TS

ENDPOINT                                    E S P T B R D   TAREFAS   REVIEW     FR    TS    BR  STATUS
GET   applications-id                       ● ● ● ● ● ● ●   89/89     r33        48    13    43  ✓ pronto
POST  applications-preview                  ● ● ● ● ● ● ●   137/137   r69       106     8   109  ✓ pronto
```

Install it on its own with the commands in [The dashboard mod](#the-dashboard-mod) above, or from inside Claude Code:

```
/plugin install mod-migrate-dashboard@mod-migration-toolkit
```

It reads `check.sh dashboard` (a versioned, tab-separated summary), so its states are exactly those of
`/migrate status`, and it runs the checker only when the migration files change. Details and options:
[`mods/migrate-dashboard/README.md`](mods/migrate-dashboard/README.md).

## Languages and frameworks

A language skill teaches the agents the semantics, traps (numbers, time, encoding, ordering, nulls), quality gate,
library registry and version deltas of one language, as a source and as a target.

| Skills | |
|---|---|
| Languages | `golang`, `java`, `python`, `nodejs`, `typescript`, `javascript`, `dotnet`, `rust`, `flutter` (Dart), `kotlin`, `swift` |
| Frameworks | `react` (with Next.js), `react-native`, `vue`, `angular` |
| Fallback | `generic-language`: PHP, Ruby, C/C++, Scala, Elixir, COBOL, Perl, Objective-C, Groovy, Lua, Delphi, VB6, SQL/PL-SQL and anything else without a skill |

`source_language` / `target_language` and the optional `source_framework` / `target_framework` in `MIGRATION.md`
select the skills; aliases such as `go`, `csharp`, `node`, `ts`, `dart` or `next` are mapped. The fallback builds
the quality gate and the library facts from official documentation only, and every library fact still needs an
official URL or the dependency source at its pinned version.

## Platforms and unit kinds

Platform and kind are set per unit in the backlog, so one migration can mix them (a full-stack system).

| Platforms | `backend`, `web`, `mobile`, `cli`, `batch`, `library`, `data` |
|---|---|
| **Kinds** | `endpoint`, `feature`, `screen`, `job`, `consumer`, `command`, `library`, `sql`, `shared` |

Each kind adds what parity means for it: UI states, events, navigation, strings and accessibility for screens;
message contract, ack/retry and idempotency for consumers; schedule and overlap for jobs; arguments, exit codes and
output for commands; the public API surface for libraries; procedures, triggers and transactions for SQL. A
`shared` unit owns code that several units reuse (models, auth middleware, schema), and units that need it declare
`depends:`. `check.sh` reports `deps OK | WAIT | CYCLE | UNKNOWN`, and the orchestrator builds units in dependency
order.

## States

Each stage is in one state: `MISSING`, `DRAFT`, `BLOCKED`, `INVALID`, `STALE` or `OK`.

- **STALE** means something upstream changed after the artifact was written (each artifact stamps the hash of its
  upstream; review and doc stamp the hash of the code).
- **BLOCKED** is an open question for the user, a blocked task, or a limit passed (`limit_dispatch`,
  `limit_review_rounds`, `limit_fix_rounds`, counted in the artifacts so `/clear` does not reset them).
- A unit is **READY** when extract, spec, plan and tasks are OK and the pin is OK; it is **done** when all seven
  stages are OK.

## Model and effort

Every agent and the orchestrator run on **`claude-sonnet-5-5` at effort `high`**: legacy fidelity across any pair of
languages needs that precision. Each agent sets both in its frontmatter and the test
[`gate_format.py`](.claude/tests/gate_format.py) fails on any other value. To change them, edit the frontmatter of
`.claude/agents/*.md` and `.claude/skills/migrate/SKILL.md`, update `PINNED_MODEL` / `PINNED_EFFORT` in the gate, and
record the decision in [`.claude/docs/convencoes.md`](.claude/docs/convencoes.md).

## Upgrading a project

Install the new version over the old one (same command), then in Claude Code type `/migrate upgrade`. It runs
`check.sh upgrade`, which lists, per unit, what must be redone under the new rules and which agent owns it; after
your confirmation it dispatches them in dependency order and finally sets `toolkit_version` in `MIGRATION.md`.
`/migrate status` prints `toolkit OUTDATED` until then. See [CHANGELOG.md](CHANGELOG.md) for what changed.

## Repository layout

```
.claude/
  CLAUDE.md                 project instructions (installed as .claude/migration-toolkit.md)
  settings.json             SessionStart and SubagentStop hooks, check.sh permissions
  agents/                   the seven migration agents
  skills/
    migrate/                the /migrate orchestrator, its references and scripts/check.sh
    migration-conduct/      the mandatory rules every agent follows
    migration-patterns/     idiom map between languages
    tdd/  doc-writing/  gh-check/
    <language>/             16 language and framework skills, generic-language included
  docs/                     maintainer documentation (pt-BR)
  tests/                    the toolkit test suite
mods/migrate-dashboard/     the dashboard mod (Claude Code plugin)
.claude-plugin/marketplace.json   makes this repository a plugin marketplace
docs/architecture/          the flow diagram
install.sh  install.ps1     installers
```

In a migrated project the artifacts live in `docs/migration/` (`MIGRATION.md`, `ARCHITECTURE.md`, one folder per
unit, `adr/`) and the unit docs in `<doc_root>/<unit>.md`.

## Develop and test

```sh
sh .claude/tests/run-tests.sh
claude plugin validate .
claude plugin validate mods/migrate-dashboard
```

The first command runs the format gate (frontmatter, model pin, size budgets, LF endings), the vocabulary linter, the
consistency and rules checks, and the shell suites of `check.sh` (states, ADRs, deadline, symbols, contract hook,
rules, dashboard, upgrade). The mod has its own tests: `claude plugin test mods/migrate-dashboard`.

## Known limits

- Units run one at a time; there are no parallel units.
- An accepted ADR is not superseded by a flow of its own yet.
- The source must be a git repository (the pin is a commit).

## Update and uninstall

**The mod.** Update (then start a new session):

```
claude plugin marketplace update mod-migration-toolkit
claude plugin update mod-migrate-dashboard@mod-migration-toolkit
```

Uninstall:

```
claude plugin uninstall mod-migrate-dashboard@mod-migration-toolkit
claude plugin marketplace remove mod-migration-toolkit
```

**The toolkit.** To update, run the install command again over the old one, then type `/migrate upgrade` (see
[Upgrading a project](#upgrading-a-project)). To remove it, delete `.claude/agents/<the seven agents>.md`, the
toolkit folders under `.claude/skills/`, `.claude/docs/`, `.claude/migration-toolkit.md`,
`.claude/migration-toolkit.version`, the `@migration-toolkit.md` line of `.claude/CLAUDE.md`, and the two `check.sh`
hooks and permissions in `.claude/settings.json`. Your `docs/migration/` artifacts stay.

## Renamed from migration-toolkit

Until 0.1.0 the repository and the marketplace were `migration-toolkit` and the plugin was `migrate-dashboard`. If
you installed the mod under that name, remove the old install, then install it again with the commands above:

```
claude plugin uninstall migrate-dashboard@migration-toolkit
claude plugin marketplace remove migration-toolkit
```

The mod is the same; only the names changed, so it now shows as `mod-migrate-dashboard`. The pane and the
`/migrate-dashboard` command keep their names. The install scripts and the install guide now use the new names; a
project that already has the toolkit does not need to change anything, and `/migrate` works as before.

## Privacy and safety

- The toolkit runs in your project and in your Claude Code session. `check.sh` is a local shell script.
- The installer writes only to `.claude/` and `.gitignore` of the target project and has `--dry-run`. It does not replace your `.claude/CLAUDE.md`
  or an existing `.claude/settings.json` unless you pass `--force` and it cannot merge.
- Postman, OpenAPI or Apidog exports and Figma files are used only to list operations or screens; secrets become
  `<redacted>`.
- Piping a script from the internet into `sh` runs it right away. Download it and use `--dry-run` first if you want
  to read it.

## Contributing

Issues and pull requests are welcome. Keep prompts in English, keep `check.sh` POSIX, run the test suite, and read
[`.claude/docs/manutencao.md`](.claude/docs/manutencao.md) before adding a language skill or a stage.

## License

[MIT](LICENSE)
