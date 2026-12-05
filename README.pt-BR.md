# mod-migration-toolkit

[English](README.md) | Português (Brasil)

> Migração de código agêntica para o [Claude Code](https://claude.com/claude-code): leve um sistema de uma linguagem ou
> framework para outro **sem mudar o que ele faz**.

[Guia de instalação](docs/INSTALL.pt-BR.md) · [Diagrama do fluxo](docs/architecture/migration-flow.html) · [Changelog](CHANGELOG.md)

O toolkit é um conjunto de agentes, skills, hooks e um script verificador do Claude Code que você coloca no projeto
que vai receber o código migrado. Ele migra uma **unidade** por vez (uma operação HTTP, uma tela, um job, um
consumidor de mensagens, um comando de CLI, um módulo de biblioteca, um objeto SQL…). Cada unidade passa por sete
etapas, cada uma de responsabilidade de um agente, e cada etapa escreve um artefato que um verificador shell
determinístico valida antes de a próxima começar.

Suas regras são rígidas de propósito:

- **O código legado é a fonte da verdade.** Toda afirmação sobre o sistema antigo cita `path:line @sha7` em um
  commit fixado. Sem citação, não há fato.
- **Nenhum comportamento inventado.** Uma regra de negócio é o que o código faz, bugs incluídos (`known-issue`). Uma
  decisão legada que contradiz as boas práticas é mantida e registrada em um ADR.
- **A paridade é provada, não presumida.** O código novo é construído com teste primeiro; um revisor de paridade o
  compara com a origem em rodadas de revisão até que nenhum achado fique aberto.
- **A documentação acompanha o código.** Cada doc de unidade registra os hashes de suas fontes; quando o código ou
  uma fonte muda, o doc fica STALE e precisa ser regenerado.

Conteúdo: [Como funciona](#como-funciona) · [Requisitos](#requisitos) · [Instalação](#instalação) ·
[Uso](#uso) · [migrate-dashboard](#o-mod-migrate-dashboard) · [Linguagens](#linguagens-e-frameworks) ·
[Tipos de unidade](#plataformas-e-tipos-de-unidade) · [Estados](#estados) · [Modelo](#modelo-e-esforço) ·
[Atualização](#atualizando-um-projeto) · [Estrutura do repositório](#estrutura-do-repositório) ·
[Atualizar e desinstalar](#atualizar-e-desinstalar) · [Nome antigo: migration-toolkit](#nome-antigo-migration-toolkit) ·
[Limites](#limites-conhecidos) · [Privacidade e segurança](#privacidade-e-segurança) ·
[Desenvolver e testar](#desenvolver-e-testar) · [Licença](#licença)

O repositório se chama `mod-migration-toolkit` porque também traz um mod com painel próprio dentro do Claude Code
(`mod-migrate-dashboard`). Ele é, ao mesmo tempo, um toolkit que você copia para um projeto e um marketplace do
Claude Code.

## Como funciona

![Fluxo de migração](docs/architecture/migration-flow.png)

A versão interativa (mover, zoom, busca, claro e escuro, exportação SVG/PNG) é
[`docs/architecture/migration-flow.html`](docs/architecture/migration-flow.html); sua fonte é
[`migration-flow.json`](docs/architecture/migration-flow.json) (um workflow do
[Archify](https://github.com/tt-a1i/archify)).

1. **`/migrate init`** registra o repositório de origem, o commit fixado, a linguagem de destino e as unidades em
   `docs/migration/MIGRATION.md`, clona um snapshot somente leitura da origem nesse commit e executa um preflight de
   runtimes e imagens Docker.
2. **`/migrate <unit>`** executa o orquestrador. Ele lê o estado de cada etapa com `check.sh status`, despacha o
   responsável pela primeira etapa que não está OK, espera por ele e verifica de novo. Ele nunca escreve código nem
   artefatos por conta própria.
3. As **etapas de planejamento** rodam até a unidade ficar **READY**: extract, spec, plan, tasks.
4. As **etapas de entrega** rodam quando você pede: build, review (com rodadas de correção), doc.
5. Uma pergunta que só o usuário pode responder (uma escolha que o código legado não decide) para a unidade com
   `NEEDS: user`. **`/migrate ask`** coleta e registra as respostas.

| Etapa | Agente (apelido) | Escreve | O que faz |
|---|---|---|---|
| extract | `behavior-extractor` (Eduardo) | `docs/migration/<unit>/extraction.md` | Lê o código legado no pin e lista seu comportamento e suas regras de negócio (`BR-`), cada uma com uma citação e uma linha citada literalmente. |
| spec | `spec-writer` (Sofia) | `spec.md` | Requisitos funcionais (`FR-`, cada um rastreado a uma `BR-`), requisitos de destino (`TS-`), não objetivos e decisões pendentes (`PEND-`). |
| plan | `migration-planner` (Paula) | `plan.md`, `docs/migration/adr/ADR-*.md` | Mapeia cada construção da origem para uma construção do destino, fixa as versões das dependências com suas URLs, registra decisões e ADRs. |
| tasks | `task-decomposer` (Tiago) | `tasks.md` | Tarefas ordenadas (capture, setup, test, impl, verify) com dependências, arquivos e comandos de validação. |
| build | `implementer` (Isabela) | código de destino + evidência das tarefas | Teste primeiro; cada FR e cada BR core coberto por um teste unitário aprovado que reproduz o comportamento legado. |
| review | `parity-reviewer` (Rafael) | `review.md` | Lê cada comportamento citado no código novo e nos testes, registra achados (`RV-`) e repete rodadas até não restar nenhum aberto. |
| doc | `doc-writer` (Daniela) | `<doc_root>/<unit>.md` | Documentação em linguagem simples do código implementado, com citações e hashes das fontes. |

**O verificador.** [`check.sh`](.claude/skills/migrate/scripts/check.sh) é um script shell POSIX (sem dependências
além de `sh`, `awk`, `cksum`, `git`) e a única fonte de estados. Ele valida frontmatter, citações contra o snapshot,
trechos citados, cobertura de ids (cada BR na spec, cada FR e TS no plano e nas tarefas), hashes de upstream,
evidência das tarefas, rodadas de revisão, ADRs, limites e dependências entre unidades. Dois hooks em
[`.claude/settings.json`](.claude/settings.json) o usam: `SessionStart` imprime o status, e `SubagentStop` impõe o
contrato de mensagem final de cada agente de migração.

## Requisitos

| Dependência | Necessária para | Observações |
|---|---|---|
| [Claude Code](https://claude.com/claude-code) | tudo | CLI, app desktop ou extensão de IDE. |
| `git` | snapshot da origem, instalação | No Windows, instale o [Git for Windows](https://git-scm.com/download/win): o **Git Bash** dele fornece o `sh`. |
| POSIX `sh`, `awk`, `cksum` | `check.sh` | Presentes no Linux e no macOS; Git Bash no Windows. |
| [GitHub CLI `gh`](https://cli.github.com) | opcional | Só quando a origem é um repositório do GitHub; a skill `gh-check` faz a verificação. |
| Os runtimes de origem e de destino | build e sondas de paridade | O que as linguagens exigirem (por exemplo Java 21, Node 22). `check.sh preflight` lista o que falta. |
| Docker | opcional | Capturas golden e execuções de paridade que precisam do serviço legado rodando. |
| Python 3 + PyYAML | apenas os testes do toolkit | Não é necessário para executar migrações. |

## Instalação

São duas partes, e você pode instalar qualquer uma sozinha:

1. **O toolkit** (agentes, skills, hooks e o verificador): copiado para o projeto que vai receber o código migrado
   com o `install.sh` (Linux, macOS, Git Bash) ou o `install.ps1` (Windows PowerShell).
2. **O mod `mod-migrate-dashboard`**: um plugin do Claude Code com o painel do dashboard, instalado pelos comandos de
   plugin.

### O toolkit

Execute a partir do projeto que vai receber o código migrado:

```sh
# Linux, macOS, Git Bash
curl -fsSL https://raw.githubusercontent.com/lukeware-hub/mod-migration-toolkit/main/install.sh | sh -s -- --target . --with-dashboard
```

```powershell
# Windows PowerShell
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/lukeware-hub/mod-migration-toolkit/main/install.ps1))) -Target . -WithDashboard
```

O instalador copia `.claude/agents`, `.claude/skills` e `.claude/docs`, grava as instruções do toolkit em
`.claude/migration-toolkit.md` e as importa a partir do seu `.claude/CLAUDE.md` (um arquivo existente é mantido),
cria ou mescla `.claude/settings.json`, atualiza o `.gitignore` e, com `--with-dashboard`, instala o mod. Ele é
idempotente. Opções:

| opção | o que faz |
|-------|-----------|
| `--target <dir>` | o projeto que vai receber o código migrado (padrão: a pasta atual) |
| `--with-dashboard` | instala também o mod `mod-migrate-dashboard` |
| `--dashboard-only` | instala só o mod |
| `--ref <tag\|branch>` | fixa uma release ou branch deste repositório |
| `--dry-run` | mostra o que faria e não muda nada |
| `--force` | quando não consegue mesclar o `.claude/settings.json` (sem `python3` nem `node`), troca o arquivo em vez de imprimir o bloco para colar |

Para ler o script antes de rodar, baixe o `install.sh`, abra e rode com `--dry-run`. Todas as opções, a instalação
manual e uma seção passo a passo escrita para o próprio Claude Code estão em
**[docs/INSTALL.pt-BR.md](docs/INSTALL.pt-BR.md)**.

> Por que uma cópia e não um plugin do Claude Code? Os agentes chamam o verificador pelo caminho no projeto
> (`.claude/skills/migrate/scripts/check.sh`) e o toolkit depende de instruções de projeto (`CLAUDE.md`), que um
> plugin não pode fornecer. O dashboard, que não precisa de nenhum dos dois, é um plugin.

### O mod do dashboard

**Opção A: dentro do Claude Code** (digite na caixa de mensagem):

```
/plugin marketplace add lukeware-hub/mod-migration-toolkit
/plugin install mod-migrate-dashboard@mod-migration-toolkit
```

**Opção B: pelo terminal:**

```
claude plugin marketplace add lukeware-hub/mod-migration-toolkit
claude plugin install mod-migrate-dashboard@mod-migration-toolkit
```

**Opção C: peça ao Claude.** Diga: "instala o plugin mod-migrate-dashboard do marketplace
lukeware-hub/mod-migration-toolkit". O Claude roda os comandos da opção B.

Depois **abra uma sessão nova do Claude Code** no projeto (ou reinicie o app) para o painel carregar. Para conferir,
rode `claude plugin list`: deve aparecer `mod-migrate-dashboard@mod-migration-toolkit`, ativo.

## Uso

Abra o projeto no Claude Code e digite:

| Comando | O que faz |
|---|---|
| `/migrate init` | Configura o projeto: pergunta só o que o `MIGRATION.md` não informa (origem, pin, destino, unidades, linguagens), clona o snapshot, verifica o pin, executa o preflight e grava as unidades confirmadas no backlog. |
| `/migrate` ou `/migrate status` | Estado de cada etapa de cada unidade, as dependências e o prazo. Somente leitura. |
| `/migrate <unit>` | Executa extract, spec, plan e tasks até a unidade ficar READY ou parar. O build só roda quando você pede. |
| `/migrate <unit> <stage>` | Executa uma etapa (`extract`, `spec`, `plan`, `tasks`, `build`, `review`, `doc`); as etapas anteriores precisam estar OK. |
| `/migrate ask [unit]` | Responde às decisões pendentes que o código legado não resolve. |
| `/migrate architecture` | Escreve `docs/migration/ARCHITECTURE.md` quando o destino tem uma arquitetura nova. |
| `/migrate upgrade` | Leva um projeto configurado com um toolkit mais antigo às regras atuais. |
| `/migrate help` | Mostra a ajuda. |

Como nomear unidades:

- **Operação HTTP de backend:** método e caminho, por exemplo `POST /v1/users` → id de unidade `post-v1-users`.
- **Tela web ou mobile:** rota ou arquivo da tela, por exemplo `src/app/checkout/payment/page.tsx` → `checkout-payment`.
- **Job, consumidor, comando, módulo de biblioteca, objeto SQL:** seu arquivo ou nome.
- **A partir de uma coleção:** um export do Postman, OpenAPI ou Apidog (backend) ou um Figma ou storyboard
  (frontend), usado apenas para listar operações ou telas; segredos viram `<redacted>`.

O estado fica nos artefatos, então `/clear` não perde nada: execute `/migrate` de novo para retomar.

## O mod migrate-dashboard

Um painel do Claude Code que mostra a migração inteira de relance: unidades migradas, tarefas concluídas, retiradas e
abertas, totais de FR, TS e BR, uma linha por unidade com os pontos das sete etapas, a rodada de revisão e os achados
abertos, a saúde de cada unidade e uma legenda. Ele também adiciona uma entrada na status line
(`Migração 4/6 prontos · 1 bloqueada`) e o comando `/migrate-dashboard [refresh | close | <folder>]`.

```
◆ Migração   /migrate status                       pin 7c73686  ·  prazo none  ·  fonte check.sh  ·  12:58

ENDPOINTS MIGRADOS      TAREFAS                          SPECS     TOTAIS
▬▬▬▬▬▬ 6/6 prontos      752 done   177 withdrawn   0 abertas    603 FR    590 BR   603 FR   118 TS

ENDPOINT                                    E S P T B R D   TAREFAS   REVIEW     FR    TS    BR  STATUS
GET   applications-id                       ● ● ● ● ● ● ●   89/89     r33        48    13    43  ✓ pronto
POST  applications-preview                  ● ● ● ● ● ● ●   137/137   r69       106     8   109  ✓ pronto
```

Instale-o sozinho com:

```
/plugin install mod-migrate-dashboard@mod-migration-toolkit
```

Ele lê `check.sh dashboard` (um resumo versionado e separado por tabulações), então seus estados são exatamente os
de `/migrate status`, e só executa o verificador quando os arquivos da migração mudam. Detalhes e opções:
[`mods/migrate-dashboard/README.md`](mods/migrate-dashboard/README.md).

## Linguagens e frameworks

Uma skill de linguagem ensina aos agentes a semântica, as armadilhas (números, tempo, codificação, ordenação, nulos),
o quality gate, o registro de bibliotecas e as diferenças entre versões de uma linguagem, como origem e como destino.

| Skills | |
|---|---|
| Linguagens | `golang`, `java`, `python`, `nodejs`, `typescript`, `javascript`, `dotnet`, `rust`, `flutter` (Dart), `kotlin`, `swift` |
| Frameworks | `react` (com Next.js), `react-native`, `vue`, `angular` |
| Fallback | `generic-language`: PHP, Ruby, C/C++, Scala, Elixir, COBOL, Perl, Objective-C, Groovy, Lua, Delphi, VB6, SQL/PL-SQL e qualquer outra sem skill |

`source_language` / `target_language` e os opcionais `source_framework` / `target_framework` no `MIGRATION.md`
selecionam as skills; apelidos como `go`, `csharp`, `node`, `ts`, `dart` ou `next` são mapeados. O fallback monta o
quality gate e os fatos de bibliotecas apenas a partir da documentação oficial, e todo fato de biblioteca ainda
precisa de uma URL oficial ou do código-fonte da dependência na versão fixada.

## Plataformas e tipos de unidade

Plataforma e tipo são definidos por unidade no backlog, então uma migração pode misturá-los (um sistema full-stack).

| Plataformas | `backend`, `web`, `mobile`, `cli`, `batch`, `library`, `data` |
|---|---|
| **Tipos** | `endpoint`, `feature`, `screen`, `job`, `consumer`, `command`, `library`, `sql`, `shared` |

Cada tipo acrescenta o que paridade significa para ele: estados de UI, eventos, navegação, textos e acessibilidade
para telas; contrato de mensagem, ack/retry e idempotência para consumidores; agendamento e sobreposição para jobs;
argumentos, códigos de saída e saída para comandos; a superfície de API pública para bibliotecas; procedures,
triggers e transações para SQL. Uma unidade `shared` é dona do código que várias unidades reutilizam (models,
middleware de autenticação, schema), e as unidades que precisam dela declaram `depends:`. O `check.sh` informa
`deps OK | WAIT | CYCLE | UNKNOWN`, e o orquestrador constrói as unidades na ordem das dependências.

## Estados

Cada etapa está em um estado: `MISSING`, `DRAFT`, `BLOCKED`, `INVALID`, `STALE` ou `OK`.

- **STALE** significa que algo upstream mudou depois que o artefato foi escrito (cada artefato carimba o hash do seu
  upstream; review e doc carimbam o hash do código).
- **BLOCKED** é uma pergunta aberta para o usuário, uma tarefa bloqueada ou um limite ultrapassado (`limit_dispatch`,
  `limit_review_rounds`, `limit_fix_rounds`, contados nos artefatos para que `/clear` não os zere).
- Uma unidade está **READY** quando extract, spec, plan e tasks estão OK e o pin está OK; ela está **done** quando
  todas as sete etapas estão OK.

## Modelo e esforço

Todos os agentes e o orquestrador rodam em **`claude-sonnet-5-5` com esforço `high`**: a fidelidade ao legado em
qualquer par de linguagens exige essa precisão. Cada agente define os dois no seu frontmatter e o teste
[`gate_format.py`](.claude/tests/gate_format.py) falha com qualquer outro valor. Para alterá-los, edite o frontmatter
de `.claude/agents/*.md` e `.claude/skills/migrate/SKILL.md`, atualize `PINNED_MODEL` / `PINNED_EFFORT` no gate e
registre a decisão em [`.claude/docs/convencoes.md`](.claude/docs/convencoes.md).

## Atualizando um projeto

Instale a versão nova por cima da antiga (mesmo comando) e depois, no Claude Code, digite `/migrate upgrade`. Ele
executa `check.sh upgrade`, que lista, por unidade, o que precisa ser refeito sob as novas regras e qual agente é o
responsável; após a sua confirmação, ele os despacha na ordem das dependências e, por fim, define `toolkit_version`
no `MIGRATION.md`. Até lá, `/migrate status` imprime `toolkit OUTDATED`. Veja o [CHANGELOG.md](CHANGELOG.md) para
saber o que mudou.

## Estrutura do repositório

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

Em um projeto migrado, os artefatos ficam em `docs/migration/` (`MIGRATION.md`, `ARCHITECTURE.md`, uma pasta por
unidade, `adr/`) e os docs das unidades em `<doc_root>/<unit>.md`.

## Desenvolver e testar

```sh
sh .claude/tests/run-tests.sh
claude plugin validate .
claude plugin validate mods/migrate-dashboard
```

O primeiro comando executa o gate de formato (frontmatter, pin do modelo, limites de tamanho, finais de linha LF), o
linter de vocabulário, as verificações de consistência e de regras, e as suítes shell do `check.sh` (estados, ADRs,
prazo, símbolos, hook de contrato, regras, dashboard, upgrade). O mod tem seus próprios testes:
`claude plugin test mods/migrate-dashboard`.

## Limites conhecidos

- As unidades rodam uma de cada vez; não há unidades em paralelo.
- Um ADR aceito ainda não é substituído por um fluxo próprio.
- A origem precisa ser um repositório git (o pin é um commit).

## Atualizar e desinstalar

**O mod.** Atualizar (depois abra uma sessão nova):

```
claude plugin marketplace update mod-migration-toolkit
claude plugin update mod-migrate-dashboard@mod-migration-toolkit
```

Desinstalar:

```
claude plugin uninstall mod-migrate-dashboard@mod-migration-toolkit
claude plugin marketplace remove mod-migration-toolkit
```

**O toolkit.** Para atualizar, rode o comando de instalação de novo por cima do antigo e depois digite
`/migrate upgrade` (veja [Atualizando um projeto](#atualizando-um-projeto)). Para remover, apague
`.claude/agents/<os sete agentes>.md`, as pastas do toolkit em `.claude/skills/`, `.claude/docs/`,
`.claude/migration-toolkit.md`, `.claude/migration-toolkit.version`, a linha `@migration-toolkit.md` do
`.claude/CLAUDE.md` e os dois hooks e permissões do `check.sh` em `.claude/settings.json`. Os seus artefatos em
`docs/migration/` ficam.

## Nome antigo: migration-toolkit

Até a versão 0.1.0 o repositório e o marketplace se chamavam `migration-toolkit` e o plugin se chamava
`migrate-dashboard`. Se você instalou o mod com esse nome, tire a instalação antiga e instale de novo com os comandos
acima:

```
claude plugin uninstall migrate-dashboard@migration-toolkit
claude plugin marketplace remove migration-toolkit
```

O mod é o mesmo; só os nomes mudaram, então ele agora aparece como `mod-migrate-dashboard`. O painel e o comando
`/migrate-dashboard` mantêm os nomes. Os scripts de instalação e o guia de instalação agora usam os nomes novos; um
projeto que já tem o toolkit não precisa mudar nada, e o `/migrate` funciona como antes.

## Privacidade e segurança

- O toolkit roda no seu projeto e na sua sessão do Claude Code. O `check.sh` é um script shell local.
- O instalador grava só em `.claude/` e no `.gitignore` do projeto de destino e tem `--dry-run`. Ele não troca o seu `.claude/CLAUDE.md` nem um
  `.claude/settings.json` existente, a não ser que você passe `--force` e ele não consiga mesclar.
- Exports do Postman, OpenAPI ou Apidog e arquivos do Figma são usados só para listar operações ou telas; segredos
  viram `<redacted>`.
- Mandar um script da internet direto para o `sh` o executa na hora. Baixe e use `--dry-run` antes se quiser lê-lo.

## Contribuindo

Issues e pull requests são bem-vindos. Mantenha os prompts em inglês, mantenha o `check.sh` POSIX, execute a suíte de
testes e leia [`.claude/docs/manutencao.md`](.claude/docs/manutencao.md) antes de adicionar uma skill de linguagem ou
uma etapa.

## Licença

[MIT](LICENSE)
