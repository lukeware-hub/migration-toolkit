# Install guide

[Português (Brasil)](INSTALL.pt-BR.md) · [README](../README.md)

This guide installs two things, independently:

1. **The toolkit**: agents, skills, hooks and `check.sh`, copied into the `.claude/` folder of the project that will
   receive the migrated code (the *target project*).
2. **The `mod-migrate-dashboard` mod**: a Claude Code plugin, installed once per user (or per project) from this
   repository's marketplace.

## 1. Before you start

| Check | Command | Expected |
|---|---|---|
| Claude Code | `claude --version` | a version number |
| git | `git --version` | a version number |
| POSIX sh (Windows: Git Bash) | `sh -c 'echo ok'` | `ok` |
| gh (only for GitHub sources) | `gh auth status` | `Logged in to github.com` |

On Windows, install [Git for Windows](https://git-scm.com/download/win); it brings Git Bash, whose `sh.exe` runs
`check.sh`. Claude Code's Bash tool on Windows already uses Git Bash.

## 2. Install the toolkit

### With the installer (recommended)

From the target project folder:

```sh
# Linux, macOS, Git Bash
curl -fsSL https://raw.githubusercontent.com/lukeware-hub/mod-migration-toolkit/main/install.sh | sh -s -- --target .
```

```powershell
# Windows PowerShell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/lukeware-hub/mod-migration-toolkit/main/install.ps1))) -Target .
```

Or from a clone:

```sh
git clone https://github.com/lukeware-hub/mod-migration-toolkit.git
sh migration-toolkit/install.sh --target /path/to/target-project
```

Options (`install.ps1` takes the same ones as `-Target`, `-WithDashboard`, `-DashboardOnly`, `-Ref`, `-DryRun`,
`-Force`):

| Option | What it does |
|---|---|
| `--target <dir>` | The target project. Default: the current folder. |
| `--with-dashboard` | Also installs the `migrate-dashboard` mod (needs the `claude` CLI on the PATH). |
| `--dashboard-only` | Installs only the mod. |
| `--ref <tag or branch>` | Installs that version, for example `--ref v0.1.0`. Default: this clone, or `main`. |
| `--dry-run` | Prints every step and changes nothing. |
| `--force` | Replaces an existing `.claude/settings.json` instead of merging into it. |

What it changes in the target project:

| Path | Change |
|---|---|
| `.claude/agents/`, `.claude/skills/`, `.claude/docs/` | Toolkit files are copied (and replaced on update); your other files there are kept. |
| `.claude/migration-toolkit.md` | The toolkit instructions (the toolkit's `CLAUDE.md`). |
| `.claude/CLAUDE.md` | Created with `@migration-toolkit.md`, or that one import line is appended to your existing file. |
| `.claude/settings.json` | Created, or the toolkit hooks and permissions are merged into yours (with `python3` or `node`; without either, the block to paste is printed). |
| `.gitignore` | Adds `.claude/memory/` and `.claude/settings.local.json`. |
| `.claude/migration-toolkit.version` | The installed version. |

The installer never touches `docs/migration/` (your migration artifacts) or your source code.

### By hand

1. Copy `.claude/agents`, `.claude/skills` and `.claude/docs` of this repository into the target project's `.claude/`.
2. Copy `.claude/CLAUDE.md` to the target as `.claude/migration-toolkit.md` and add the line `@migration-toolkit.md`
   to the target's `.claude/CLAUDE.md` (create it if needed).
3. Copy `.claude/settings.json`, or merge its `hooks` and `permissions.allow` into the target's.
4. Add `.claude/memory/` and `.claude/settings.local.json` to `.gitignore`.

### Check the install

```sh
sh .claude/skills/migrate/scripts/check.sh version   # check.sh 0.1.0 dashboard=v1
sh .claude/skills/migrate/scripts/check.sh status    # project MISSING docs/migration/MIGRATION.md (before /migrate init)
```

Then open the project in Claude Code (`claude`) and type `/migrate help`.

## 3. Install the migrate-dashboard mod

At the prompt of a Claude Code terminal session:

```
/plugin install mod-migrate-dashboard --marketplace lukeware-hub/mod-migration-toolkit
```

Answer `y` to add the marketplace, then choose the scope: **user** loads the mod in every session, **project**
only in this project. From a shell:

```sh
claude plugin marketplace add lukeware-hub/mod-migration-toolkit
claude plugin install mod-migrate-dashboard@mod-migration-toolkit
```

In the desktop app: click **+** next to the prompt box, then **Plugins**, **Add marketplace** with
`lukeware-hub/mod-migration-toolkit`, then **Add plugin**.

Check it: `claude plugin list` shows `mod-migrate-dashboard`. In a session started in a folder with
`docs/migration/MIGRATION.md` the pane opens by itself; anywhere else, type `/migrate-dashboard <project folder>`.

Update: `claude plugin marketplace update mod-migration-toolkit` then
`claude plugin update mod-migrate-dashboard@mod-migration-toolkit`. Remove: `claude plugin uninstall mod-migrate-dashboard`.

Options (`/config`, rows under migrate-dashboard): `projectDir`, `shPath`, `refreshSeconds`, `autoOpen`; see
[the mod README](../mods/migrate-dashboard/README.md#options).

## 4. Update an existing installation

Run the same install command again (add `--ref vX.Y.Z` for a given version). Then, in a project that already has a
migration, type `/migrate upgrade`: it lists what the new rules require and dispatches the owners after you confirm.

## 5. For agents (Claude Code)

Steps for an agent asked to install the toolkit and the mod in the current project. Run them in order with the Bash
tool (Git Bash on Windows) and report the real output of each.

1. Confirm the project root: `git rev-parse --show-toplevel` (use it as `<root>`; if it fails, use the current
   folder and say so).
2. Requirements: `git --version`, `sh -c 'echo ok'`, `claude --version`. Stop and tell the user what is missing if
   any command fails.
3. Preview: `curl -fsSL https://raw.githubusercontent.com/lukeware-hub/mod-migration-toolkit/main/install.sh -o /tmp/mt-install.sh && sh /tmp/mt-install.sh --target <root> --dry-run`.
   Show the user the list of changes, especially an existing `.claude/CLAUDE.md` or `.claude/settings.json`, and
   ask before going on.
4. Install: `sh /tmp/mt-install.sh --target <root> --with-dashboard`.
5. Verify, all must hold:
   - `sh <root>/.claude/skills/migrate/scripts/check.sh version` prints `check.sh 0.1.0 dashboard=v1` (or newer);
   - `grep -x '@migration-toolkit.md' <root>/.claude/CLAUDE.md` matches;
   - `claude plugin list` lists `mod-migrate-dashboard`.
6. Tell the user to start a new Claude Code session in `<root>` (hooks, agents and the mod load at session start)
   and to type `/migrate init`. Do not run `/migrate init` yourself: it is user-invoked.

If the `claude` CLI is not available to the agent, skip `--with-dashboard` and give the user the line
`/plugin install mod-migrate-dashboard --marketplace lukeware-hub/mod-migration-toolkit` to type.

## 6. Uninstall

Delete `.claude/agents/<the seven agents>.md`, the toolkit folders under `.claude/skills/`, `.claude/docs/`,
`.claude/migration-toolkit.md`, `.claude/migration-toolkit.version`, the `@migration-toolkit.md` line of
`.claude/CLAUDE.md`, and the two `check.sh` hooks and permissions in `.claude/settings.json`. Your
`docs/migration/` artifacts stay. Remove the mod with `claude plugin uninstall mod-migrate-dashboard`.
