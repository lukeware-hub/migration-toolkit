# Guia de instalação

[English](INSTALL.md) · [README](../README.pt-BR.md)

Este guia instala duas coisas, de forma independente:

1. **O toolkit**: agentes, skills, hooks e `check.sh`, copiados para a pasta `.claude/` do projeto que vai receber o
   código migrado (o *projeto de destino*).
2. **O mod `migrate-dashboard`**: um plugin do Claude Code, instalado uma vez por usuário (ou por projeto) a partir
   do marketplace deste repositório.

## 1. Antes de começar

| Verificação | Comando | Esperado |
|---|---|---|
| Claude Code | `claude --version` | um número de versão |
| git | `git --version` | um número de versão |
| POSIX sh (Windows: Git Bash) | `sh -c 'echo ok'` | `ok` |
| gh (só para origens no GitHub) | `gh auth status` | `Logged in to github.com` |

No Windows, instale o [Git for Windows](https://git-scm.com/download/win); ele traz o Git Bash, cujo `sh.exe` executa
o `check.sh`. A ferramenta Bash do Claude Code no Windows já usa o Git Bash.

## 2. Instalar o toolkit

### Com o instalador (recomendado)

A partir da pasta do projeto de destino:

```sh
# Linux, macOS, Git Bash
curl -fsSL https://raw.githubusercontent.com/lukeware-hub/mod-migration-toolkit/main/install.sh | sh -s -- --target .
```

```powershell
# Windows PowerShell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/lukeware-hub/mod-migration-toolkit/main/install.ps1))) -Target .
```

Ou a partir de um clone:

```sh
git clone https://github.com/lukeware-hub/mod-migration-toolkit.git
sh migration-toolkit/install.sh --target /path/to/target-project
```

Opções (o `install.ps1` aceita as mesmas, como `-Target`, `-WithDashboard`, `-DashboardOnly`, `-Ref`, `-DryRun`,
`-Force`):

| Opção | O que faz |
|---|---|
| `--target <dir>` | O projeto de destino. Padrão: a pasta atual. |
| `--with-dashboard` | Instala também o mod `migrate-dashboard` (precisa da CLI `claude` no PATH). |
| `--dashboard-only` | Instala apenas o mod. |
| `--ref <tag or branch>` | Instala essa versão, por exemplo `--ref v0.1.0`. Padrão: este clone, ou `main`. |
| `--dry-run` | Imprime cada passo e não altera nada. |
| `--force` | Substitui um `.claude/settings.json` existente em vez de mesclar nele. |

O que ele altera no projeto de destino:

| Caminho | Alteração |
|---|---|
| `.claude/agents/`, `.claude/skills/`, `.claude/docs/` | Os arquivos do toolkit são copiados (e substituídos na atualização); seus outros arquivos ali são mantidos. |
| `.claude/migration-toolkit.md` | As instruções do toolkit (o `CLAUDE.md` do toolkit). |
| `.claude/CLAUDE.md` | Criado com `@migration-toolkit.md`, ou essa única linha de import é acrescentada ao seu arquivo existente. |
| `.claude/settings.json` | Criado, ou os hooks e permissões do toolkit são mesclados nos seus (com `python3` ou `node`; sem nenhum dos dois, o bloco a colar é impresso). |
| `.gitignore` | Adiciona `.claude/memory/` e `.claude/settings.local.json`. |
| `.claude/migration-toolkit.version` | A versão instalada. |

O instalador nunca mexe em `docs/migration/` (seus artefatos de migração) nem no seu código-fonte.

### Manualmente

1. Copie `.claude/agents`, `.claude/skills` e `.claude/docs` deste repositório para o `.claude/` do projeto de destino.
2. Copie `.claude/CLAUDE.md` para o destino como `.claude/migration-toolkit.md` e adicione a linha
   `@migration-toolkit.md` ao `.claude/CLAUDE.md` do destino (crie-o se necessário).
3. Copie `.claude/settings.json`, ou mescle os `hooks` e o `permissions.allow` dele no do destino.
4. Adicione `.claude/memory/` e `.claude/settings.local.json` ao `.gitignore`.

### Verificar a instalação

```sh
sh .claude/skills/migrate/scripts/check.sh version   # check.sh 0.1.0 dashboard=v1
sh .claude/skills/migrate/scripts/check.sh status    # project MISSING docs/migration/MIGRATION.md (before /migrate init)
```

Depois, abra o projeto no Claude Code (`claude`) e digite `/migrate help`.

## 3. Instalar o mod migrate-dashboard

No prompt de uma sessão do Claude Code no terminal:

```
/plugin install mod-migrate-dashboard --marketplace lukeware-hub/mod-migration-toolkit
```

Responda `y` para adicionar o marketplace e escolha o escopo: **user** carrega o mod em todas as sessões, **project**
apenas neste projeto. A partir de um shell:

```sh
claude plugin marketplace add lukeware-hub/mod-migration-toolkit
claude plugin install mod-migrate-dashboard@mod-migration-toolkit
```

No app desktop: clique em **+** ao lado da caixa de prompt, depois em **Plugins**, **Add marketplace** com
`lukeware-hub/mod-migration-toolkit` e, por fim, em **Add plugin**.

Para verificar: `claude plugin list` mostra `migrate-dashboard`. Em uma sessão iniciada em uma pasta com
`docs/migration/MIGRATION.md`, o painel abre sozinho; em qualquer outro lugar, digite
`/migrate-dashboard <project folder>`.

Atualizar: `claude plugin marketplace update mod-migration-toolkit` e depois
`claude plugin update mod-migrate-dashboard@mod-migration-toolkit`. Remover: `claude plugin uninstall mod-migrate-dashboard`.

Opções (`/config`, linhas sob migrate-dashboard): `projectDir`, `shPath`, `refreshSeconds`, `autoOpen`; veja
[o README do mod](../mods/migrate-dashboard/README.md#options).

## 4. Atualizar uma instalação existente

Execute o mesmo comando de instalação novamente (adicione `--ref vX.Y.Z` para uma versão específica). Depois, em um
projeto que já tem uma migração, digite `/migrate upgrade`: ele lista o que as novas regras exigem e despacha os
responsáveis após a sua confirmação.

## 5. Para agentes (Claude Code)

Passos para um agente a quem se pede que instale o toolkit e o mod no projeto atual. Execute-os em ordem com a
ferramenta Bash (Git Bash no Windows) e informe a saída real de cada um.

1. Confirme a raiz do projeto: `git rev-parse --show-toplevel` (use-a como `<root>`; se falhar, use a pasta atual e
   diga isso).
2. Requisitos: `git --version`, `sh -c 'echo ok'`, `claude --version`. Pare e diga ao usuário o que está faltando se
   algum comando falhar.
3. Prévia: `curl -fsSL https://raw.githubusercontent.com/lukeware-hub/mod-migration-toolkit/main/install.sh -o /tmp/mt-install.sh && sh /tmp/mt-install.sh --target <root> --dry-run`.
   Mostre ao usuário a lista de alterações, em especial um `.claude/CLAUDE.md` ou `.claude/settings.json` existente,
   e pergunte antes de continuar.
4. Instalação: `sh /tmp/mt-install.sh --target <root> --with-dashboard`.
5. Verifique; todos os itens precisam ser atendidos:
   - `sh <root>/.claude/skills/migrate/scripts/check.sh version` imprime `check.sh 0.1.0 dashboard=v1` (ou mais recente);
   - `grep -x '@migration-toolkit.md' <root>/.claude/CLAUDE.md` encontra a linha;
   - `claude plugin list` lista `migrate-dashboard`.
6. Diga ao usuário para iniciar uma nova sessão do Claude Code em `<root>` (hooks, agentes e o mod são carregados no
   início da sessão) e para digitar `/migrate init`. Não execute `/migrate init` você mesmo: ele é invocado pelo
   usuário.

Se a CLI `claude` não estiver disponível para o agente, omita `--with-dashboard` e passe ao usuário a linha
`/plugin install mod-migrate-dashboard --marketplace lukeware-hub/mod-migration-toolkit` para ele digitar.

## 6. Desinstalar

Apague `.claude/agents/<the seven agents>.md`, as pastas do toolkit em `.claude/skills/`, `.claude/docs/`,
`.claude/migration-toolkit.md`, `.claude/migration-toolkit.version`, a linha `@migration-toolkit.md` do
`.claude/CLAUDE.md` e os dois hooks e as permissões do `check.sh` em `.claude/settings.json`. Seus artefatos em
`docs/migration/` permanecem. Remova o mod com `claude plugin uninstall mod-migrate-dashboard`.
