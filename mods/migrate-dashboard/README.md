# migrate-dashboard

A Claude Code mod that shows the state of a code migration run with the
[Migration-Toolkit](https://github.com/lukeware-hub/mod-migration-toolkit): how many units are migrated,
what is being migrated, the health of each unit, which of the seven stages it is in, and a legend.

```
◆ Migração   /migrate status                       pin 7c73686  ·  prazo none  ·  fonte check.sh  ·  12:58

ENDPOINTS MIGRADOS      TAREFAS                          SPECS     TOTAIS
▬▬▬▬▬▬ 6/6 prontos      752 done   177 withdrawn   0 abertas    603 FR    590 BR   603 FR   118 TS

ENDPOINT                                    E S P T B R D   TAREFAS   REVIEW     FR    TS    BR  STATUS
GET   applications-id                       ● ● ● ● ● ● ●   89/89     r33        48    13    43  ✓ pronto
POST  applications-preview                  ● ● ● ● ● ● ●   137/137   r69       106     8   109  ✓ pronto

LEGENDA
E        S     P     T      B      R       D     FR          TS                   BR                 STATUS
extract  spec  plan  tasks  build  review  doc   requisitos  requisitos de alvo   regras de negócio  pronto: E S P T B R D OK
●   ◐               ○         ×         ■         rN                 N!
OK  STALE / DRAFT   MISSING   INVALID   BLOCKED   rodada de review   achados abertos
```

## What it adds

- **A pane, "Migração"**, beside the chat. It opens by itself when a session starts in a folder that
  holds `docs/migration/MIGRATION.md`. Every unit gets one row: HTTP method (backend units), name, the
  seven stage dots (E extract, S spec, P plan, T tasks, B build, R review, D doc), tasks done over
  total, the review round (`rN`, plus `N!` for open findings), the FR, TS and BR counts and the status
  (`✓ pronto`, `… andamento`, `■ bloqueado`, `! atenção`). Columns that do not fit leave in the order
  BR, TS, FR, REVIEW.
- **A status line entry**, for example `Migração 4/6 prontos · 1 bloqueada`.
- **The `/migrate-dashboard` command**:
  - `/migrate-dashboard` opens the pane and refreshes it.
  - `/migrate-dashboard refresh` refreshes now.
  - `/migrate-dashboard <folder>` shows the migration of another folder for the rest of the session.
  - `/migrate-dashboard close` closes the pane.

## Where the data comes from

The pane never parses the migration files itself. It runs the toolkit's own checker,
`sh .claude/skills/migrate/scripts/check.sh dashboard`, in the project folder and draws what it prints
(a versioned, tab-separated format, `dashboard v1`). The states are therefore exactly those of
`/migrate status`.

It stays cheap on large migrations: every 5 seconds it compares the names, sizes and modification times
of the files under `docs/`, and runs `check.sh` only when they changed, after a tool that writes files
ran (at most every 20 seconds), or every `refreshSeconds` (120 by default) to catch changes in the
target code.

## Requirements

- Claude Code with mods (function hooks) support.
- The Migration-Toolkit 0.1.0 or later installed in the project (`.claude/skills/migrate/scripts/check.sh`).
- A POSIX `sh`. On Windows the mod finds Git Bash in `C:\Program Files\Git\bin\sh.exe` or
  `%LOCALAPPDATA%\Programs\Git\bin\sh.exe`; set `shPath` when it lives elsewhere.

## Install

At the prompt of a Claude Code terminal session:

```
/plugin install mod-migrate-dashboard --marketplace lukeware-hub/mod-migration-toolkit
```

Answer `y` to add the marketplace, then pick a scope (user scope loads it in every session).

From a shell:

```
claude plugin marketplace add lukeware-hub/mod-migration-toolkit
claude plugin install mod-migrate-dashboard@mod-migration-toolkit
```

In the desktop app: click + next to the prompt box, then Plugins, Add marketplace with
`lukeware-hub/mod-migration-toolkit`, then Add plugin.

Update later with:

```
claude plugin marketplace update mod-migration-toolkit
claude plugin update mod-migrate-dashboard@mod-migration-toolkit
```

To try it from a clone without installing: `claude --plugin-dir mods/migrate-dashboard`.

## Options

Set them in `/config` (rows under migrate-dashboard) or under `pluginConfigs` in settings.

| Option | Default | What it does |
|---|---|---|
| `projectDir` | empty | Folder with `docs/migration/MIGRATION.md`. Empty uses the session's folder. |
| `shPath` | empty | Full path of a POSIX `sh`. Empty finds `sh` on the PATH, then Git Bash. |
| `refreshSeconds` | `120` | Interval of the full refresh that catches target-code changes. Minimum 30. |
| `autoOpen` | `true` | Open the pane when the session starts in a folder with a migration. |

## Development

```
claude plugin validate mods/migrate-dashboard
claude plugin test mods/migrate-dashboard
```

`tsc -p mods/migrate-dashboard` type-checks it once Claude Code has loaded the mod and written its
types to `.claude-plugin/types/`.

## License

MIT
