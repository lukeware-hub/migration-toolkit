# Fluxo de migração

Este documento explica o fluxo do toolkit de migração de código: as etapas, quem faz cada uma, os estados, como as decisões são tomadas, a escada de evidência de paridade, as estratégias, as receitas e os limites.

Cada fato cita o arquivo onde está. Os caminhos são relativos a `.claude/`.

## Idioma

Estas são as regras de `CLAUDE.md`, seção `Language`:

- Respostas ao usuário: pt-BR, 100%.
- Documentos gerados no projeto (`doc_language` em `docs/migration/MIGRATION.md`): pt-BR, 100%.
- Comentários de código: inglês. Comentários dentro de um achado de revisão, de um documento ou de outro artefato: pt-BR.
- Mensagens de commit, prompts de agentes e skills, e o próprio `CLAUDE.md`: inglês.
- Artefatos de migração: idioma de `artifact_language` (pt-BR neste projeto).
- Identificadores, literais, caminhos, `path:line`, SQL, valores de enum e mensagens de erro não são traduzidos.

## Etapas e estados

Esta seção mostra a ordem das etapas, os comandos e os estados que o `check.sh` atribui a cada artefato.

### Ordem e comandos

A ordem é `extract`, `spec`, `plan`, `tasks`, `build`, `review` e `doc` (`skills/migrate/references/stages.md`, seção `Order and states`).

```mermaid
flowchart LR
    init["/migrate init"] --> extract["extract<br/>Eduardo"]
    extract --> spec["spec<br/>Sofia"]
    spec --> plan["plan<br/>Paula"]
    plan --> tasks["tasks<br/>Tiago"]
    tasks --> ready["READY"]
    ready -.->|"só se você pedir"| build["build<br/>Isabela"]
    build --> review["review<br/>Rafael"]
    review --> doc["doc<br/>Daniela"]
```

Formas do comando `/migrate` (`skills/migrate/SKILL.md`, seção `Arguments`):

- `/migrate` ou `/migrate status`: mostra o estado de todas as unidades.
- `/migrate help`: mostra a ajuda (`skills/migrate/references/help.md`) e para.
- `/migrate init`: prepara o projeto.
- `/migrate architecture`: escreve ou atualiza `docs/migration/ARCHITECTURE.md` (migration-planner em modo `architecture`), depois do backlog e antes do primeiro plano, quando o alvo tem arquitetura nova.
- `/migrate upgrade`: lista o que cada unidade precisa refazer depois de atualizar o toolkit e, com a sua confirmação, despacha os donos (seção `Upgrade de um projeto existente`).
- `/migrate ask [unidade]`: responde às decisões pendentes.
- `/migrate <unidade>`: roda as etapas até READY, ou até uma parada.
- `/migrate <unidade> <etapa>`: roda só essa etapa, depois que as etapas anteriores estão OK.

READY quer dizer que `extract`, `spec`, `plan` e `tasks` estão OK e o pin está OK (`pin OK`): uma unidade nunca fica pronta contra um snapshot movido ou ausente. `build`, `review` e `doc` vêm depois de READY. Depois de READY, `build` só roda se o usuário pediu (`skills/migrate/SKILL.md`, passo 2 e seção `Stage loop`; `stages.md`).

Quem decide o estado é o `check.sh` (`skills/migrate/scripts/check.sh`). Subcomandos:

- `status [unidade]`: linhas do projeto e, por unidade, as sete etapas, `deps` e `ready` (seção `Saída do status`).
- `dashboard`: resumo legível por máquina (TSV, formato `v1`) para o mod migrate-dashboard.
- `upgrade`: lista, sem alterar arquivo, o que cada unidade precisa refazer depois de atualizar o toolkit.
- `pin`: o HEAD do snapshot tem de ser igual a `source_sha`.
- `deadline`: o prazo e os dias restantes.
- `preflight`: runtimes e imagens Docker de que a unidade precisa nesta máquina.
- `probes <unidade>`: cada regra numérica, de serialização ou de codificação tem linha `Probe` com saída.
- `cites <arquivo>`: cada `path:line @sha7` existe no snapshot, e o trecho citado está dentro da faixa.
- `symbols <arquivo>`: identificadores próximos de citações aparecem no arquivo citado (consultivo).
- `env`: nomes de variáveis de ambiente e de configuração que a fonte lê, nunca valores.
- `ids [unidade]`: ids duplicados e cobertura BR→spec, FR→tasks e TS→tasks.
- `adr [unidade]`: chaves, seções, citações e ids únicos dos ADR; cobertura DEC→ADR.
- `hash <arquivo>`: hash de contrato (corpo sem `Gaps`, `Closure checklist`, `Notes` e `Open items`). Arquivo ausente: mensagem no stderr e saída 1.
- `hash-full <arquivo>`: cksum do corpo inteiro.
- `hash-migration`: hash de contrato de `MIGRATION.md` (sem `deadline`, limites, `toolkit_version` e `## Backlog`), carimbado em `upstream_migration` de `ARCHITECTURE.md`.
- `show <unidade> <etapa> <id>...`: só os blocos `### <id>` pedidos de um artefato; aceita `extract`, `spec`, `plan`, `tasks` e `review`.
- `scope <unidade>`: cksum dos arquivos das tarefas `done`.
- `contract`: usado pelo hook `SubagentStop`; lê o JSON do hook na entrada padrão.
- `version`: versão do script e do formato do dashboard.

Detalhes de cada subcomando estão no cabeçalho do script. O orquestrador roda `status` antes de cada decisão e depois de cada agente (`skills/migrate/SKILL.md`, seção `Commands`).

### Donos por etapa

Fonte: `skills/migrate/references/stages.md`, seção `Stage criteria`. Os nomes entre parênteses são os apelidos de `CLAUDE.md`, seção `Toolkit`.

| Etapa | Dono | Saída | OK quando (resumo) |
|---|---|---|---|
| `extract` | behavior-extractor (Eduardo) | `<unidade>/extraction.md` | cada ponto de entrada rastreado; cada `BR-` com citação; gaps listados; nenhuma citação inválida; seção de DEC com citação, ou `none found` |
| `spec` | spec-writer (Sofia) | `<unidade>/spec.md` | cada `BR-` coberto por um `FR-`; `TS-` e `NG-` escritos; nenhum `PEND-` bloqueante aberto |
| `plan` | migration-planner (Paula) | `<unidade>/plan.md` e um ADR por DEC em `docs/migration/adr/` | desenho-alvo; mapeamento de construções; versões de dependências com fonte; `ID-`; cada `FR-` no `Trace`; `check.sh adr <unidade>` OK |
| `tasks` | task-decomposer (Tiago) | `<unidade>/tasks.md` | `T-` em ordem de dependência, cada um com tipo, dependências, arquivos, referências e comando de validação; cada `FR-` coberto |
| `build` | implementer (Isabela) | código, testes, status e evidência das tarefas | cada tarefa `done` com `evidence:`; cada arquivo listado existe |
| `review` | parity-reviewer (Rafael) | `<unidade>/review.md` | `status: ok` só sem `RV-` aberto ou bloqueado; `scope_hash` igual ao escopo atual do código |
| `doc` | doc-writer (Daniela) | `<doc_root>/<unidade>.md` | tabela de fontes igual aos artefatos, aos ADR e ao escopo atuais |

Os tipos de tarefa são `capture`, `setup`, `test`, `impl` e `verify`. O formato de cada artefato está em `skills/migrate/references/templates.md`.

Cada etapa grava só o próprio artefato. Código é escrito só pelo `build` (`stages.md`, seção `Rules that apply to every stage`).

### Artefatos e MIGRATION.md

Os artefatos ficam em `docs/migration/<unidade>/`:

- `extraction.md`
- `spec.md`
- `plan.md`
- `tasks.md`
- `review.md`

Os ADR (registros de decisão) ficam em `docs/migration/adr/`, um arquivo por DEC. O doc da unidade vai para `doc_root` (por padrão, `docs`). O código e os testes ficam em `target_root`, e só o build os escreve. Cada artefato começa com `status: draft`, com as chaves `unit` e `stage` (`skills/migrate/references/templates.md`).

`docs/migration/MIGRATION.md` guarda os parâmetros do projeto:

- a origem: `source_language`, `source_version`, `source_repo`, `source_ref`, `source_sha`, `source_snapshot`, `source_root`;
- o destino: `target_language`, `target_version`, `target_root`;
- `doc_root`, `unit_platform` e `unit_kind` (padrões por unidade);
- `toolkit_version`, `source_framework` e `target_framework`;
- os idiomas: `artifact_language` e `doc_language`;
- os três limites;
- o prazo: `deadline` (`none` ou `AAAA-MM-DD`).

Ele também traz as convenções do alvo, com as bibliotecas permitidas e proibidas, e o `## Backlog`. O modelo está em `skills/migrate/references/templates.md`.

Platform e kind são por unidade, nas colunas do `## Backlog`. Cada linha tem a forma `N. <id> | <platform> | <kind> | <entrada> | depends: <ids|none> | service: <serviço>`. `unit_platform` e `unit_kind` do frontmatter são só o padrão para a unidade cuja linha não os define. Uma migração pode misturar plataformas (full-stack): um backend e as telas web que o usam, por exemplo.

- Plataformas: `backend`, `web`, `mobile`, `cli`, `batch`, `library`, `data`.
- Kinds: `endpoint`, `feature`, `screen`, `job`, `consumer`, `command`, `library`, `sql`, `shared`.
- Uma unidade `shared` é dona do código que várias unidades reusam (modelos, middleware de autenticação, schema). As outras unidades declaram `depends:` nela em vez de extrair esse código de novo.

O frontmatter traz também `toolkit_version` (a versão do toolkit com que o projeto foi montado, hoje `0.1.0`), `source_framework` e `target_framework` (escolhem a skill de framework além da skill de linguagem, `skills/migration-conduct/SKILL.md`, seção 10).

Os campos `upstream_*` e `scope_hash` guardam hashes calculados por `check.sh hash` e `check.sh scope`. Ninguém os digita à mão (`skills/migrate/references/templates.md`).

### Estados

Fonte: `stages.md`, seção `Order and states`. O `check.sh` calcula o estado (funções `check_artifact`, `build_line`, `review_line` e `doc_line`).

| Estado | Significado |
|---|---|
| MISSING | o arquivo não existe |
| DRAFT | `status: draft`, ou trabalho pendente |
| BLOCKED | `status: blocked`, `PEND-` bloqueante aberto ou tarefa bloqueada |
| INVALID | falhou uma checagem estrutural (ids, cobertura, citações, chaves, seção de DEC ou ADR) |
| STALE | o upstream ou o código mudou depois da escrita do artefato |
| OK | `status: ok` e todas as checagens passaram |

Prioridade quando mais de um estado vale: INVALID, STALE, BLOCKED, DRAFT, OK. Ou seja, o estado de maior prioridade é o que aparece.

Regras de estado que o `check.sh` aplica:

- **Títulos em dois idiomas.** Os títulos e rótulos que o script lê (`Gaps`, `Closure checklist`, `Class`, `Source`, `blocking`, as seções do ADR e as seções extras do doc) são chaves de máquina. Cada um vale em inglês ou no alias pt-BR da função `heading_alts` (por exemplo `## Lacunas` ou `- bloqueante: sim`). Assim os artefatos ficam em `artifact_language` e os docs em `doc_language`. A tabela completa está em `skills/migrate/references/templates.md`, seção `Machine headings`.
- **Limite por tentativas.** Cada agente de `extract`, `spec`, `plan` e `tasks` soma 1 a `attempts: N` no frontmatter do próprio artefato a cada execução. Uma etapa que não está OK vira BLOCKED quando `attempts` passa de `limit_dispatch`.
- **Rodadas da revisão.** O parity-reviewer grava `round`, e o implementer, no modo de correção, soma 1 a `fix_round` em `review.md`. A revisão vira BLOCKED quando `round` passa de `limit_review_rounds` ou `fix_round` passa de `limit_fix_rounds`. Como os contadores ficam nos artefatos, um `/clear` não os zera.
- **Tarefa `withdrawn`.** Tarefa retirada fica fechada, sem evidência, e sai do denominador do build (`done=<n>/<total>`).
- **Revisão OK** exige `verify: pass` e `evidence_level` L2 ou L3. Com L0 ou L1, `status: ok` dá INVALID.
- **Doc OK** exige a revisão OK. Doc com `status: ok` e revisão diferente de OK fica STALE, com o motivo `review-not-ok`.
- **Seções extras do doc por kind.** `command` exige `## Command line`; `job`, `## Schedule`; `consumer`, `## Messages and delivery`; `library`, `## Public API`; `sql`, `## Data objects` (aliases pt-BR aceitos). Unidades `web` e `mobile` mantêm as seções de UI.

### Saída do status

`check.sh status` imprime primeiro as linhas do projeto:

- `toolkit OK <versão>` ou `toolkit OUTDATED project=<versão> script=<versão>`;
- a linha do pin (`pin OK <sha7>`, `pin MISSING ...` ou `pin INVALID ...`);
- a linha do prazo (`deadline none days=-` ou `deadline <data> days=<n>`);
- `architecture <ESTADO>`: o estado de `docs/migration/ARCHITECTURE.md` (MISSING é normal quando o alvo mantém a estrutura da origem).

Depois, para cada unidade:

- sete linhas de etapa (`<unidade> <etapa> <ESTADO> <detalhe>`);
- `<unidade> deps OK`, `WAIT <ids>` (dependência cuja revisão ainda não está OK), `CYCLE <caminho>` (ciclo no backlog) ou `UNKNOWN <ids>` (dependência fora do backlog);
- `<unidade> ready YES|NO platform=<p> kind=<k>`.

### Despacho e roteamento

Despachar é entregar uma etapa a um agente. O orquestrador faz isso, e nenhum agente despacha outro.

```mermaid
sequenceDiagram
    participant O as Orquestrador
    participant C as check.sh
    participant A as Agente dono
    O->>C: status da unidade
    C-->>O: estado de cada etapa
    O->>A: despacha com id, etapa e caminho do artefato
    A-->>O: mensagem final com linha NEEDS
    O->>C: status de novo
    C-->>O: novo estado
```

Dono por estado (`skills/migrate/references/routing.md`, seção `Owner by state`):

- `extract` MISSING, DRAFT, INVALID ou STALE: behavior-extractor. INVALID costuma ser citação ruim, id duplicado ou seção de DEC ausente. `extract` BLOCKED: nenhum dono; roda o fluxo de perguntas.
- `spec` MISSING, DRAFT, INVALID ou STALE: spec-writer. `spec` BLOCKED: nenhum dono; roda o fluxo de perguntas.
- `plan` MISSING, DRAFT, INVALID ou STALE: migration-planner. INVALID também quando `check.sh adr` acusa DEC sem ADR.
- `tasks` MISSING, DRAFT, INVALID ou STALE: task-decomposer.
- `build` MISSING: task-decomposer (sem `tasks.md` não há build). `build` DRAFT ou INVALID: implementer. `build` BLOCKED: nenhum dono; o relatório traz os ids e o motivo.
- `review` MISSING, STALE ou INVALID: parity-reviewer. `review` BLOCKED: nenhum dono; o usuário decide.
- `doc` MISSING, DRAFT, INVALID ou STALE: doc-writer.

Como o orquestrador despacha (`skills/migrate/SKILL.md`, passos 4 a 6):

1. Usa a ferramenta Agent com `subagent_type` igual ao nome do dono.
2. O prompt traz o id da unidade, a etapa, o caminho do artefato, o caminho de `docs/migration/MIGRATION.md`, a linha de estado que causou o despacho e a frase que pede a mensagem final no contrato de conduta.
3. Espera o agente terminar, roda `status` de novo e lê a linha `NEEDS`.

Quem um agente pode pedir em `NEEDS` (`routing.md`, seção `Allowed NEEDS owners by worker`):

| Agente | Pode pedir |
|---|---|
| behavior-extractor | user |
| spec-writer | behavior-extractor (fato técnico faltante), user |
| migration-planner | spec-writer, behavior-extractor, user |
| task-decomposer | migration-planner, spec-writer, user |
| implementer | task-decomposer, migration-planner, spec-writer (só enquanto nenhuma tarefa começou), user |
| parity-reviewer | implementer (rodada de correção) |
| doc-writer | user |

Outro dono é reportado e a unidade para (`routing.md`). Um `NEEDS: user` cujo `verified:` não cita caminho e linha do legado volta ao behavior-extractor, e não chega ao usuário (`routing.md`).

`NEEDS` é a última linha da mensagem final de cada agente (`skills/migration-conduct/SKILL.md`, seção 12). O orquestrador a trata assim (`skills/migrate/SKILL.md`, passo 6):

- `none`: segue para o próximo passo.
- `<dono>: <fato>`, com dono permitido: despacha esse dono uma vez.
- `user: <pergunta>`: a unidade para, e a pergunta vai para `ask`.
- Qualquer outro texto: para e relata.

**Congelamento.** Se alguma tarefa de `tasks.md` saiu de `pending`, o build começou. Então `spec-writer`, `migration-planner` e `task-decomposer` não são despachados. Se um upstream (spec, plan ou tasks) fica STALE depois disso, o orquestrador para com `NEEDS: user` e oferece duas opções: replanejar (o task-decomposer, em modo `replan`, volta todas as tarefas para `pending` com `evidence:` vazio; depois as etapas STALE rodam de novo em ordem e o build recomeça) ou manter congelado. Ele nunca entra em laço (`SKILL.md`, passo 3; `stages.md`, seção `Rules that apply to every stage`).

**Ordem das unidades e dependências.** O orquestrador ordena as unidades pelo backlog, dependências primeiro (ordem topológica). Não despacha o build de uma unidade cuja linha `deps` não está OK. Com `deps CYCLE` ou `deps UNKNOWN`, para com `NEEDS: user`, porque só você corrige o backlog.

**Limites.** O orquestrador não conta despachos de memória: os artefatos são o estado. Antes de cada despacho ele roda `status`; uma etapa que passou do limite já aparece BLOCKED, com `limit_dispatch attempts=<n>`, `limit_review_rounds` ou `limit_fix_rounds` no detalhe.

Chamar um agente direto só acontece quando o usuário pede pelo nome ou apelido (`CLAUDE.md`, seção `Toolkit`).

## Política de decisões

Toda pergunta aberta cai em um de três tipos. Classifique antes de qualquer outra ação (`skills/migrate/references/ask.md`, seção 2). Antes de classificar, veja se o código legado responde. Se responde, é fato (`ask.md`).

- **Fato.** O que o código, a biblioteca ou o runtime faz, inclusive o comportamento legado. Responda lendo ou executando a fonte no pin. Registro: `fact: <evidência>`. Fato nunca vai ao usuário.
- **Padrão de conduta.** Ponto que a conduta já decide: manter o comportamento da origem (regra 3), manter bug da origem como `known-issue` (`skills/migration-conduct/SKILL.md`, seção 5), copiar mensagens de erro observáveis (seção 1). Registro: `default by conduct rule <n>, reversible, <data>`, com a regra, a evidência e a nota de que o usuário pode mudar. Nunca pergunte ao usuário por ele.
- **Escolha do usuário.** Tudo que a conduta não decide: outro tipo ou formato de entrada, outra classe ou categoria de erro, correção de bug da origem, remoção de comportamento, nova dependência. Só esses são perguntados. Registro: `resolved by user, <data>`.

### Ordem para responder a um fato

Pare na primeira resposta encontrada (`ask.md`, seção 3):

1. Código implementado: a fonte no commit do pin (`path:line @sha7`) e o código-alvo já escrito.
2. Fonte da dependência na versão fixada: lockfile, código vendorizado ou cache local. Cite `path:line`.
3. Documentação oficial. Cite a URL.
4. `MIGRATION.md` e os artefatos já escritos.

Rodar a fonte para responder a um fato só é permitido a partir de uma cópia fora do snapshot, ou com flags que impedem a escrita de cache no snapshot (ex.: `PYTHONDONTWRITEBYTECODE=1`). A cópia que roda a fonte fica fora do snapshot, nunca dentro dele. Registre o comando e a saída.

Fontes: `skills/migrate/references/ask.md`, seção 3; `skills/migration-conduct/SKILL.md`, seção 6; e `skills/tdd/references/source-parity.md`, passo 2.

### Perguntas

Regras de pergunta (`ask.md`, seções 4 e 5):

- Pergunte só escolhas que mudam o que é construído. Escolha sem efeito no resultado vira `PEND` com `blocking: no`.
- Cada pergunta traz `verified:` (caminhos, linhas, URLs e saídas conferidos) e `why not in the sources:`. Pergunta sem `verified:` não é enviada.
- Pergunta sobre comportamento que o código legado implementa não é feita. A resposta é o `path:line @sha7` que o mostra (`ask.md`).
- Até 4 perguntas por chamada de AskUserQuestion. A recomendada vem primeiro, marcada `(Recommended)`.
- O orquestrador não grava artefato e não decide escolha do usuário. Ele entrega cada resolução ao dono: spec-writer para `PEND`, migration-planner para `ID`. O dono grava com o tipo da resolução.

### Lacunas e conflitos

Fonte: `skills/migration-conduct/SKILL.md`, seção 4.

- **Fato técnico faltante** (campo, tipo, ordem de declaração, status de resposta): reabre a extração. Não para a cadeia.
- **Regra de negócio que a fonte não resolve**: `NEEDS: user: <pergunta, entre aspas>`. Não invente a regra.
- **Escolha técnica que a fonte não define**: use boa prática, marque como `deviation`, com motivo e fonte. Não apresente como regra da origem.
- **Conflito entre duas fontes**, na ordem:
  1. decisão do usuário datada em `MIGRATION.md` ou na spec: segue;
  2. a fonte no commit do pin resolve: constrói o que a fonte faz, cita e rotula `Legacy-derived`;
  3. senão: tarefa `blocked`, com os dois lados citados.

### Regras obrigatórias de conduta

Fonte: `skills/migration-conduct/SKILL.md`, seção 0. Os números são os da conduta.

1. **Sem alucinação.** Toda afirmação sobre o comportamento da origem cita `path:line @sha7`, aberto nesta execução. Fato de biblioteca cita a URL oficial ou o código da dependência na versão fixada.
2. **Sem regra de negócio inventada.** Regra é o que o código implementado faz. `BR-` sem citação, ou `FR-` sem `Source: BR-`, é defeito. `check.sh` rejeita os dois.
3. **Documentação fiel.** Documente o comportamento como o código faz, com os bugs. Não mude o comportamento para seguir boa prática.
4. **A fonte primária é o código implementado.** Spec e docs existentes são contexto.
5. **Docs sincronizados.** O documento da unidade guarda os hashes das fontes. Mudança no código ou num artefato-fonte deixa o documento STALE.
6. **Investigar antes de perguntar**, nesta ordem: o código, com testes e configuração; a fonte da dependência na versão fixada; a documentação oficial. A documentação do próprio legado é só contexto. Só depois disso se pergunta.
7. **Nenhuma pergunta irrelevante.** Padrão que não muda o resultado vira registro com `blocking: no`. Nunca se devolve ao usuário uma investigação que o agente pode fazer.
8. **Cada pergunta diz o que foi checado** e por que a resposta não está nas fontes.
9. **Pergunta bloqueante sem resposta** para a unidade com `NEEDS: user: <pergunta, entre aspas>`. Nunca escolha o comportamento sozinho.
10. **Fidelidade ao legado (prioridade absoluta).** A equivalência funcional vem antes de boa prática, estilo ou velocidade. O código legado responde antes de qualquer pergunta e é a fonte da verdade: seu comportamento, suas regras, validações e decisões são preservados, mesmo quando contrariam boa prática ou padrões recomendados do alvo. Não se muda o legado para seguir boa prática por iniciativa própria. Cada decisão legada que contraria boa prática e precisa ser mantida vira um ADR, com a razão de manter o comportamento (seção 13).
11. **Sem criatividade no alvo.** Os agentes não inventam comportamento, regra, campo, estado, rota, evento, texto ou layout que o legado não implementa. Lacuna vira entrada em `Gaps` ou PEND com `blocking: yes`, nunca suposição.
12. **Produtividade dentro do prazo.** Cada decisão e entrega é conferida contra as fontes antes de sair. Não se repete análise, não se fazem perguntas desnecessárias e não se constrói o que nenhum requisito pede. A ordem segue o caminho crítico do `deadline`. Prazo e velocidade nunca reduzem fidelidade funcional nem qualidade técnica.
13. **Construir até 100%, depois revisar.** Construa o código-alvo e os testes unitários até 100% antes da revisão: cada tarefa `done` com evidência; cada `FR-` e cada `BR-` de núcleo coberto por teste unitário que passa e reproduz o comportamento legado citado; cada `deferred-capture` executado, ou registrado como `NOT RUN` com o motivo. Um item `blocked` deixa a unidade abaixo de 100%: é reportado com o motivo, e código parcial nunca vai para a revisão. Com 100% de convergência com o código legado no pin, a unidade vai para a etapa `review` (parity-reviewer); depois o fluxo atual segue: rodadas de revisão e, então, `doc`.

## Escada de evidência de paridade

Paridade quer dizer que a versão nova se comporta como a original. Esta escada mostra quanta prova você tem. Fonte: `skills/migration-conduct/SKILL.md`, seção 3.

| Nível | Evidência | Uso |
|---|---|---|
| L0 | trecho da fonte `path:line`, lido nesta execução | cada regra extraída |
| L1 | casos derivados: cada ramo, limite e caminho de erro tem uma entrada de teste | testes do alvo |
| L2 | golden: saída registrada ao rodar a fonte com as mesmas entradas | testes de caracterização |
| L3 | execução diferencial: fonte e alvo recebem as mesmas entradas e os resultados são comparados | alegação de paridade |

Regras:

- Relate o maior nível atingido por unidade.
- L1 escrito pelo mesmo agente que escreveu o código-alvo não prova paridade sozinho.
- Paridade só se afirma com evidência desta execução. Sem ela, escreva `parity not proven` e nomeie o gap aberto (`skills/migration-conduct/SKILL.md`, seção 1).
- Cada armadilha encontrada se fixa com teste no nível indicado (`skills/migration-patterns/SKILL.md`, seção 1). Fluxo golden: `skills/tdd/references/source-parity.md`.

## Estratégias de migração

Estratégia é a forma de trocar o código antigo pelo novo. Fonte: `skills/migration-patterns/SKILL.md`, seção 2. A skill lista só estas três formas. A forma é escolhida por unidade, na seção `Target design` do `plan.md`. A evidência de paridade é a mesma nas três.

- **Strangler fig** (figueira estranguladora): o alvo substitui a unidade da origem aos poucos, com os dois sistemas convivendo, nas costuras do sistema legado. Use quando as unidades são independentes e cada uma pode ser trocada e revertida sozinha. Origem citada: martinfowler.com/bliki/StranglerFigApplication.html. O roteador, o proxy e a reversão unitária são desenho da skill, não da página.
- **Branch by abstraction** (abstração por ramificação): põe uma abstração na frente do comportamento da origem, move os chamadores para ela, constrói a implementação-alvo atrás dela e troca os chamadores aos poucos. Use quando os chamadores não podem mudar todos de uma vez. Origem citada: martinfowler.com/bliki/BranchByAbstraction.html.
- **Parallel run** (execução paralela; o termo *shadow* não aparece na skill): origem e alvo recebem a mesma entrada. A resposta da origem é devolvida, a do alvo é comparada e as diferenças são registradas. Use quando resposta errada é cara e os efeitos colaterais do alvo podem ser suprimidos. A skill define essa forma sem citação. Alegar paridade com ela exige L3.

## Receitas

Receita é um passo a passo para uma situação comum.

### Uma unidade de ponta a ponta

1. Rode `/migrate status`. Sem `docs/migration/MIGRATION.md`, o `check.sh` mostra `project MISSING`. Nesse caso, rode `/migrate init`.
2. `/migrate init` (`skills/migrate/references/intake.md`):
   - pede só o que falta, inclusive o prazo (opcional);
   - cria o snapshot fora do repositório-alvo, por padrão em `../<nome-do-alvo>-source`, com `git clone -c core.autocrlf=false --no-checkout` e `git checkout --detach` no ref (sem conversão de fim de linha, para que citações e hashes batam em qualquer máquina);
   - grava `source_sha` e `source_snapshot`;
   - roda `check.sh pin` até sair `pin OK`;
   - monta o backlog com behavior-extractor em modo `survey` e grava as unidades confirmadas em `## Backlog`, cada uma com platform, kind e `depends:`;
   - grava `toolkit_version` em `MIGRATION.md`.
3. `/migrate <unidade>` roda `extract`, `spec`, `plan` e `tasks`, nessa ordem. Em cada etapa: roda `status`, despacha o dono, espera, roda `status` e lê a linha `NEEDS` (`skills/migrate/SKILL.md`, seção `Stage loop`).
4. Se a etapa para em `NEEDS: user`, extract BLOCKED ou spec BLOCKED, rode `/migrate ask <unidade>`. O fluxo junta os `PEND` sem `resolution` em `extraction.md` e `spec.md`, e os `ID` com `status: proposed` em `plan.md` e em `ARCHITECTURE.md` (`ask.md`, seção 1). A pergunta de uma extração bloqueada fica gravada como bloco `### PEND-NNN` (`- blocking: yes`, `- verified:`, `- resolution:`) em `## Gaps` de `extraction.md`, então sobrevive a um `/clear`. Depois rode `/migrate <unidade>` de novo (`ask.md`, seção 6).
5. Com READY, rode `/migrate <unidade> build` só se o usuário pediu. Depois, rode `/migrate <unidade> review` (só com o build a 100%, regra 13): o parity-reviewer escreve a rodada.
   - Se a linha for `NEEDS: implementer: <RV abertos>`, o implementer corrige, o `review` vira STALE e começa nova rodada.
   - `/migrate <unidade> doc` só roda com review OK.
6. Reporte a unidade, as etapas rodadas, os estados finais, os itens abertos e cada linha `NEEDS` (`skills/migrate/SKILL.md`, seção `Rules`). Não diga que a unidade está pronta enquanto o doc estiver STALE.
7. Depois de `/clear`, rode `/migrate` de novo para retomar (`skills/migrate/SKILL.md`).

### Mesma linguagem (upgrade de versão ou troca de framework)

Não há receita própria. `MIGRATION.md` tem `source_framework` e `target_framework`, que carregam a skill de framework além da de linguagem (`skills/migration-conduct/SKILL.md`, seção 10). O restante está em `Pendências`.

### Upgrade de um projeto existente

Depois de atualizar os arquivos do toolkit num projeto que já tem migração, a linha `toolkit` do `status` mostra `OUTDATED`. Rode `/migrate upgrade`:

1. O orquestrador roda `check.sh upgrade`. O comando não altera arquivo. Imprime uma linha por item, `upgrade <unidade|project> <etapa> <dispatch|edit> <motivo>`, e por último `upgrade DONE <n> items`.
2. O orquestrador mostra a lista e pede sua confirmação.
3. Com a confirmação, despacha os donos nomeados, em ordem, pelo laço normal de etapas, com os mesmos limites e paradas. Um ciclo ou uma dependência desconhecida no backlog volta para você decidir.
4. No fim, grava `toolkit_version` em `MIGRATION.md`, e a linha `toolkit` volta a `OK`.

### Lote de unidades com orquestração dinâmica

Não há receita no toolkit para lote. O item está em `Pendências`. Hoje o despacho usa `subagent_type` com o nome do dono (`skills/migrate/SKILL.md`, passo 4). O termo `agentType` não aparece no toolkit.

### Unidades em paralelo

Hoje as unidades rodam uma de cada vez: o orquestrador despacha um agente e espera o resultado antes do próximo passo (`skills/migrate/SKILL.md`, passo 5).

Unidades em paralelo só são seguras se não dividem manifestos. Os manifestos são:

- o `## Backlog` de `docs/migration/MIGRATION.md`;
- o manifesto de dependências do alvo, por exemplo `package.json`, `go.mod`, `pom.xml`, `Cargo.toml`, `pyproject.toml`, `pubspec.yaml` ou `.csproj` (citados nas descrições das skills de linguagem);
- os arquivos listados em `files:` das tarefas.

Esse é um critério de desenho. O paralelismo não existe no toolkit (ver `Pendências`).

### Quando a fonte muda: pin, snapshot e STALE

O **pin** é o commit exato da origem usado como referência. O **snapshot** é a cópia fixa dessa origem. Estados do pin (`check.sh pin`, função `pin_line`):

- `pin OK <sha7>`: o HEAD do snapshot é o `source_sha`.
- `pin INVALID head=<sha7> source_sha=<sha7>`: o HEAD é diferente do `source_sha`.
- `pin MISSING snapshot=<caminho>`, `pin INVALID source_sha-absent` ou `pin INVALID snapshot-not-a-git-checkout`: snapshot ou `source_sha` ausente.

Com pin diferente de `pin OK`:

- A linha de pin abre toda saída de `status` (`check.sh`).
- O migration-planner para sem escrever nada, termina com `NEEDS: none` e relata a linha `pin MISSING` ou `pin INVALID` (`agents/migration-planner.md`, passo 2). O parity-reviewer faz o mesmo.
- A linha `ready` fica `NO` enquanto o pin não está OK.
- Toda afirmação que depende da fonte fica bloqueada até o pin bater (`skills/migration-conduct/SKILL.md`, seções 2 e 11).

Para trocar o snapshot, repita a criação de `skills/migrate/references/intake.md` (clone sem checkout, `checkout --detach` do novo ref, `rev-parse HEAD`). Grave o novo `source_sha` e rode `check.sh pin` até `pin OK`.

Efeitos da mudança no estado dos artefatos (`check.sh`):

- **Extração**: citação com sha7 diferente do `source_sha` deixa a extração INVALID (`sha-mismatch`, função `cites_bad`). Dono: behavior-extractor (`routing.md`).
- **Spec, plan e tasks**: STALE quando o hash do upstream muda (`check_artifact`). Donos: spec-writer, migration-planner e task-decomposer.
- **ADR**: a plan fica INVALID quando `check.sh adr` acusa problema (`adr_issues`). A doc fica STALE quando o hash de um ADR muda (`doc_line`).
- **Review**: STALE quando o `scope_hash` muda, ou seja, quando os arquivos das tarefas `done` mudam (função `scope_hash`). Trocar só o sha não muda esse hash.
- **Doc**: STALE quando o hash de um artefato-fonte, de um ADR ou o `scope_hash` muda (`doc_line`). Dono: doc-writer.

Se uma tarefa já saiu de `pending`, spec, plan e tasks não rodam de novo. O orquestrador para com `NEEDS: user` e oferece replanejar ou manter congelado (seção `Despacho e roteamento`, `Congelamento`; `skills/migrate/SKILL.md`, passo 3).

### Pendências

- **Mesma linguagem (upgrade de versão ou troca de framework)**: não há receita. O que existe: `MIGRATION.md` tem `source_version` e `target_version` como chaves separadas, e `source_framework` e `target_framework` (`skills/migrate/references/templates.md`). A skill da linguagem é carregada pelo nome, a da origem para ler e a do alvo para escrever. O toolkit não diz o que fazer quando as duas são a mesma (`skills/migration-conduct/SKILL.md`, seção 10). Falta a regra para a skill repetida e as evidências desse caso. Paridade, níveis de evidência e formas de migração valem sem mudança (`skills/migration-conduct/SKILL.md`, seções 1 e 3; `skills/migration-patterns/SKILL.md`, seção 2).
- **Lote de unidades com orquestração dinâmica** (workflow com `agentType`): não existe no toolkit. A regra de um agente por vez (`skills/migrate/SKILL.md`, passo 5) precisa mudar antes de qualquer lote paralelo. Nenhum agente tem a ferramenta `Agent` em `tools`: um agente não despacha outro, ele devolve `NEEDS` e quem despacha é o orquestrador (`skills/migrate/references/routing.md`, seção `Allowed NEEDS owners by worker`). Em execução por script, `CLAUDE_CODE_DISABLE_BACKGROUND_TASKS=1` faz cada agente terminar antes do próximo passo (`skills/migrate/SKILL.md`, seção `Rules`). Os limites valem por unidade e por etapa (`skills/migrate/references/routing.md`, seção `Dispatch limits`), e um lote não os altera.
- **Unidades em paralelo**: não existe no toolkit. Depende da mudança acima e do critério de manifestos da seção `Unidades em paralelo`.
- **Aprovação da troca de `source_sha` e destino das unidades já migradas** quando o pin muda: o toolkit não define.
- **Fluxo para marcar um ADR como `superseded`**: não existe no toolkit. A conduta diz que só o usuário muda o status, com `superseded_by` e data (`skills/migration-conduct/SKILL.md`, seção 13), mas nenhum comando ou agente faz isso.

## Limites e parâmetros

Os três limites são chaves do frontmatter de `docs/migration/MIGRATION.md` (`skills/migrate/references/templates.md`). Os valores padrão vêm de `skills/migrate/references/intake.md`. O usuário muda os valores só se pedir (`intake.md`).

| Parâmetro | Padrão | Limita |
|---|---|---|
| `limit_dispatch` | 2 | execuções do dono numa etapa, contadas em `attempts` no frontmatter do artefato (`extraction.md`, `spec.md`, `plan.md`, `tasks.md`) |
| `limit_review_rounds` | 3 | rodadas do parity-reviewer por unidade, contadas em `round` de `review.md` |
| `limit_fix_rounds` | 2 | despachos de correção do implementer por unidade, contados em `fix_round` de `review.md` |

Os contadores ficam nos artefatos, e o `check.sh` transforma a etapa em BLOCKED quando um deles passa do limite. O orquestrador não conta em memória, e um `/clear` não zera nada.

Regras de uso:

- Ao atingir um limite, pare e reporte o estado e os itens abertos. Não aumente o limite (`routing.md`).
- Parada por limite: estado BLOCKED sem dono, ou INVALID ou STALE depois do limite (`skills/migrate/SKILL.md`, passo 7).
- Rodada de revisão no limite: o parity-reviewer não escreve nada e reporta os `RV` abertos (`agents/parity-reviewer.md`).
- Build: o implementer roda de novo quando sobram tarefas `pending` e não há `NEEDS`, mas só enquanto o contador `done=` da linha de build subiu na última execução. Sem progresso, o orquestrador para e relata (`skills/migrate/SKILL.md`, seção `Build`).
- Tarefa `blocked` não para as tarefas que não dependem dela (`skills/migrate/SKILL.md`, seção `Build`; `skills/migration-conduct/SKILL.md`, seção 11).

### Prazo do projeto

`deadline` no frontmatter de `docs/migration/MIGRATION.md` guarda o prazo do projeto: `none`, quando não há prazo, ou `AAAA-MM-DD`.

- O `/migrate init` pergunta uma vez, com "Sem prazo" como opção recomendada (`skills/migrate/references/intake.md`, item 5).
- Com prazo, os agentes o tratam como prioridade:
  - o planner registra a data-alvo e o caminho crítico em `## Deadline`;
  - o task-decomposer ordena esse caminho primeiro;
  - o implementer segue essa ordem;
  - o parity-reviewer mantém a severidade dos achados.
- Prazo nenhum autoriza pular teste, rodar o gate com atalho ou mudar comportamento legado (`skills/migration-conduct/SKILL.md`, seção 4).

Se o prazo não cabe no escopo da unidade, o agente para com `NEEDS: user` e três opções: reduzir o escopo, estender o prazo ou manter os dois. Prazo vencido aparece como `OVERDUE` no `status` e no relatório, e não bloqueia a unidade (`skills/migrate/references/routing.md`, seção Deadline).

`check.sh deadline` imprime uma linha:

- `deadline none days=-`
- `deadline <data> days=<n>`
- `deadline <data> days=<n> OVERDUE`

Data inválida dá `deadline INVALID value=<valor>`.

## Limites conhecidos

- **Sem unidades em paralelo.** O orquestrador roda uma unidade e um agente por vez (seção `Unidades em paralelo`).
- **Sem fluxo para substituir um ADR.** Marcar um ADR como `superseded` é feito à mão pelo usuário; nenhum comando ou agente faz isso (seção `Pendências`).
- **A origem precisa ser um repositório git.** O snapshot é um clone git fixado em `source_sha`; `check.sh pin` e as citações `@sha7` dependem disso. Um código sem git precisa virar repositório antes do `/migrate init`.
