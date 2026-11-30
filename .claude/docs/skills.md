# Skills

Este documento mostra as skills do toolkit de migração: o que cada uma faz, quem a carrega e como ela é acionada.

Uma **skill** é um conjunto de instruções que o Claude Code carrega quando precisa delas. Você não precisa decorar as skills. Este guia serve para entender por que cada agente se comporta do jeito que se comporta.

## Termos usados aqui

- **Skill:** pasta com um arquivo `SKILL.md`, com instruções que o Claude Code carrega sob demanda.
- **Frontmatter:** o bloco entre as duas linhas `---` no início de cada arquivo `SKILL.md` ou de cada agente. É onde ficam as configurações, como o nome e a descrição.
- **Baseline:** a versão de uma linguagem que a skill toma como referência.
- **Gate:** o conjunto de comandos de qualidade que o código precisa passar.

Os caminhos são relativos a `.claude/`.

## Skills de fluxo e de conduta

O toolkit tem cinco skills que não são de linguagem. Elas organizam o trabalho, e não ensinam uma linguagem. A tabela mostra o papel de cada uma e quem a carrega.

| Skill | Papel | Carregada por | Acionamento |
|---|---|---|---|
| `migrate` | Orquestrador. Roda as etapas de uma unidade em ordem, lê o estado com `check.sh` e despacha um agente por vez. | Nenhum agente. | Só quando o usuário digita `/migrate`. Frontmatter: `disable-model-invocation: true` (`skills/migrate/SKILL.md`). |
| `migration-conduct` | Regras comuns a todos os agentes: paridade, citações, marcadores, ids, segredos, verificação, formato do relatório e decisões legadas (DEC e ADR). | Os sete agentes: `behavior-extractor`, `spec-writer`, `migration-planner`, `task-decomposer`, `implementer`, `parity-reviewer` e `doc-writer`. | Pré-carregada. `user-invocable: false` (`skills/migration-conduct/SKILL.md`). |
| `migration-patterns` | Categorias de armadilhas que quebram a paridade entre linguagens: números, texto e codificação, tempo e fusos, valores ausentes, igualdade e ordem, erros, concorrência, serialização, entrada e saída e recursos, configuração, aleatoriedade e relógios, e localidade. | Seis agentes: todos menos `doc-writer`. | Pré-carregada. `user-invocable: false` (`skills/migration-patterns/SKILL.md`). |
| `tdd` | Método test-first do implementer: vermelho, verde e refatoração; nomes de teste com o id da spec; testes de caracterização; isolamento de dependências externas; gate de cobertura. | `task-decomposer` e `implementer`. | Pré-carregada. `user-invocable: false` (`skills/tdd/SKILL.md`). |
| `doc-writing` | Processo de escrita da documentação de uma unidade: coleta de contexto, redação seção por seção e autoteste do leitor. | `doc-writer`. | Pré-carregada. `user-invocable: false` (`skills/doc-writing/SKILL.md`). |

### Formas do comando `/migrate`

Estas formas estão definidas em `skills/migrate/SKILL.md`:

- `/migrate` ou `/migrate status`: mostra o estado de cada unidade.
- `/migrate help`: mostra a ajuda e para.
- `/migrate init`: prepara o projeto.
- `/migrate architecture`: escreve ou atualiza `docs/migration/ARCHITECTURE.md` (migration-planner em modo `architecture`).
- `/migrate upgrade`: roda `check.sh upgrade`, mostra o que cada unidade precisa refazer depois de atualizar o toolkit e, com a sua confirmação, despacha os donos; no fim grava `toolkit_version`.
- `/migrate ask` ou `/migrate ask <unit>`: responde às decisões pendentes.
- `/migrate <unit>`: leva a unidade pelas etapas até `READY` ou até uma parada.
- `/migrate <unit> <stage>`: roda só uma etapa, depois que as etapas anteriores estiverem `OK`.

Os agentes são despachados pelo `/migrate`. Chame um agente direto só quando o usuário pedir pelo nome ou pelo apelido (`CLAUDE.md`).

### As treze regras obrigatórias

As regras estão em `skills/migration-conduct/SKILL.md`, seção 0. Elas são o coração do toolkit. Este é o resumo, com os mesmos números:

1. **Sem alucinação.** Toda afirmação sobre o comportamento cita `path:line @sha7`, aberto nesta execução.
2. **Sem regra de negócio inventada.** Um `BR-` sem citação, ou um `FR-` sem `Source: BR-`, é defeito.
3. **Documentação fiel.** O comportamento é documentado como o código o implementa, com os bugs, marcados como `known-issue`.
4. **Fonte primária é o código implementado.** Spec e docs existentes são contexto, não fonte de comportamento.
5. **Docs em sincronia.** Se o código ou um artefato-fonte muda, a doc fica `STALE` e precisa ser gerada de novo antes do fim da unidade.
6. **Investigar antes de perguntar.** A ordem é: o código, com testes e configuração; a fonte da dependência na versão fixada; a documentação oficial. A documentação do próprio legado é só contexto. Só depois disso se pergunta.
7. **Sem pergunta irrelevante.** Não se pergunta o que o código, a biblioteca ou um default responderia, nem se devolve ao usuário uma investigação que o agente pode fazer. O default é registrado com `blocking: no`.
8. **Toda pergunta diz o que foi verificado**, com caminhos, linhas ou URLs.
9. **Pergunta bloqueante sem resposta** para a unidade com `NEEDS: user: <pergunta, entre aspas>`. O agente nunca escolhe o comportamento sozinho.
10. **Fidelidade ao legado (prioridade absoluta).** A equivalência funcional vem antes de boa prática, estilo ou velocidade. O código legado responde antes de qualquer pergunta e é a fonte da verdade: seu comportamento, suas regras, validações e decisões são preservados, mesmo quando contrariam boa prática. Cada decisão legada que contraria boa prática e deve ser mantida vira um ADR (seção 13).
11. **Sem criatividade no alvo.** Os agentes não inventam comportamento, regra, campo, estado, rota, evento, texto ou layout que o legado não implementa. Uma lacuna vira `Gaps` ou PEND com `blocking: yes`, nunca suposição.
12. **Produtividade dentro do prazo.** Cada decisão e entrega é conferida contra as fontes antes de sair. Não se repete análise, não se fazem perguntas desnecessárias e não se constrói o que nenhum requisito pede. A ordem segue o caminho crítico do `deadline`. Prazo e velocidade nunca reduzem fidelidade funcional nem qualidade técnica.
13. **Construir até 100%, depois revisar.** Construa o código-alvo e os testes unitários até 100% antes da revisão: cada tarefa `done` com evidência; cada `FR-` e cada `BR-` de núcleo coberto por teste unitário que passa e reproduz o comportamento legado citado; cada `deferred-capture` executado, ou registrado como `NOT RUN` com o motivo. Um item `blocked` deixa a unidade abaixo de 100%: é reportado com o motivo, e código parcial nunca vai para a revisão. Com 100% de convergência com o código legado no pin, a unidade vai para a etapa `review` (parity-reviewer); depois o fluxo atual segue: rodadas de revisão e, então, `doc`.

A seção 13 da conduta define as decisões legadas: `DEC-NNN` na extração e `ADR-NNN` em `docs/migration/adr/`. A seção 12 define o contrato da mensagem final.

## Skills de linguagem

O toolkit tem dezesseis skills de linguagem: nove de linguagem de uso geral, seis de linguagem ou framework de UI (`kotlin`, `swift`, `react`, `react-native`, `vue`, `angular`) e o fallback `generic-language`. Cada uma descreve a prática de uma linguagem ou framework, com as armadilhas que uma migração encontra e o gate de qualidade. `CLAUDE.md` e `skills/migration-conduct/SKILL.md`, seção 10, listam as dezesseis.

| Skill | Baseline (`metadata.baseline`) | Verificada em (`metadata.verified`) | Escopo |
|---|---|---|---|
| `golang` | `Go 1.26 line (go1.26.0 toolchain checked on 2026-10-29)` | 2026-10-29 | Código Go, `go.mod`, suítes com `go test`, goroutines e context, erros e net/http, encoding/json, layouts de tempo, paridade de arredondamento de inteiros e floats, gate de gofmt e go vet, e migrações de e para Go. |
| `java` | `Amazon Corretto 25 LTS (25.0.5 run on 2026-10-29), with the Java 11 floor (javac --release 11 run)` | 2026-10-29 | Código Java na base Amazon Corretto 25 LTS e no piso Java 11: fontes `.java`, builds Maven e Gradle, testes JUnit, `java.time` e `BigDecimal` para dinheiro, records, tipos selados, switch com padrões, virtual threads, gate de qualidade, e migrações de e para Java. |
| `python` | `Python 3.12 or later (floor 3.12; current stable 3.15.2)` | 2026-10-29 | Código Python 3.12 ou superior sobre CPython: anotações e asyncio, números decimal e float, datetime e zoneinfo, exceções e códigos de saída, gate de pytest, ruff e mypy, e migrações de e para Python. |
| `nodejs` | `Node.js 22 LTS (v22.23.x docs)` | 2026-10-29 | Código Node.js 22 ou superior (LTS) que roda em Node: ESM e CommonJS, `node:test`, fetch e AbortSignal, erros e códigos de saída, paridade numérica e gate de qualidade. |
| `typescript` | `TypeScript 7.0 (7.0.2 on npm latest, checked 2026-10-29)` | 2026-10-29 | Código TypeScript 7.0 ou superior em `.ts` e `.tsx`: tsconfig e strict mode, tipos estruturais, narrowing, enums, any e unknown, entrada JSON, números e datas, gates de tsc e de testes, e migrações de e para TypeScript. |
| `javascript` | `ECMAScript 2026 (17th edition, June 2026), as run by current browsers and Node.js 26 LTS; language only` | 2026-10-29 | A linguagem JavaScript em `.js` e `.mjs`: igualdade fraca, NaN e -0, números IEEE-754, arredondamento de toFixed e Math.round, strings UTF-16, meses de Date a partir de zero, ordenação padrão e ordem de promises e async. APIs de runtime ficam na skill `nodejs` (`skills/javascript/SKILL.md`). |
| `dotnet` | `C# 14 on .NET 10 LTS` | 2026-10-29 | Código C# 14 em .NET 10 LTS: regras da linguagem, overflow de inteiros, tipos de referência anuláveis, decimal e Math.Round, DateTime Kind, strings sensíveis à cultura, ordem do Dictionary, gate de build, teste e formatação, e migrações de e para C#. |
| `rust` | `Rust 1.99.1 stable, edition 2024 (Rust 1.85 or later)` | 2026-10-29 | Código Rust 1.85 ou superior (estável 1.99.1, edição 2024) para crates Cargo, ownership, Result e panics, aritmética de inteiros e f64, coleções, threads, gates de cargo test, clippy e rustfmt, e migrações de e para Rust. |
| `flutter` | `Flutter 3.47 stable, Dart 3.x (Dart docs reflect 3.13.3)` | 2026-10-29 | Código Dart e Flutter (Flutter 3.47 estável, Dart 3.x): null safety e late, int e double na VM e na web, DateTime e UTC, async e isolates, widgets e State, gates de flutter test, dart format e dart analyze, e migrações de e para Dart ou Flutter. |
| `kotlin` | documentação oficial de Kotlin e Android UI; versões exatas são as do projeto (não verificadas offline) | 2026-10-30 | Kotlin para UI Android: estado do Jetpack Compose, recomposição, ViewModel e StateFlow, Navigation Compose, ciclo de vida, testes JUnit, Compose UI, Robolectric e instrumentados, null safety, overflow de Int e Double. |
| `swift` | `Swift 6 language mode and current Xcode, to be verified on the project's toolchain` | 2026-10-30 | Swift com SwiftUI e UIKit para iOS e macOS: valor e referência, optionals, Codable, `@State`, `@Observable`, NavigationStack, ciclo de vida de UIViewController, XCTest e XCUITest, e o gate de build e teste. |
| `react` | `React 19.x` e Next.js App Router (docs conferidos em 2026-10) | 2026-10-30 | Componentes e hooks, estado e Effects, App Router e a fronteira Server/Client Component, estilos, acessibilidade, i18n, gates com Testing Library e Playwright. |
| `react-native` | versão lida do manifesto do projeto (não verificada offline) | 2026-10-30 | Componentes core, StyleSheet e Flexbox, React Navigation, diferenças de plataforma, Hermes, e Jest com React Native Testing Library. |
| `vue` | `Vue 3` (versões de Vue Router, Pinia, Vitest e Vue Test Utils lidas do lockfile) | 2026-10-30 | Single-file components com script setup, Composition API, Vue Router e guards, stores Pinia, testes com Vitest e Vue Test Utils. |
| `angular` | `Angular v22` (página inicial de angular.dev lida em 2026-10-30) | 2026-10-30 | Componentes, signals e RxJS, router, formulários reativos e por template, TestBed com Vitest ou Karma/Jasmine, e o gate de build e teste. |
| `generic-language` | sem baseline fixa: linguagem, runtime e versão vêm do repositório no pin | 2026-11-30 | Fallback para qualquer linguagem ou framework sem skill própria (PHP, Ruby, C, C++, Scala, Elixir, COBOL, SQL e PL/SQL, entre outras): como achar o runtime e a versão nos manifestos, montar o gate só com documentação oficial e sondar as armadilhas de paridade. |

Os valores da coluna de baseline vêm de `metadata.baseline` de cada `SKILL.md` (copiados nas nove primeiras linhas, resumidos nas outras sete). A data vem de `metadata.verified`.

Qual skill carregar sai de `source_language`, `target_language`, `source_framework` e `target_framework` de `MIGRATION.md`, pela tabela de aliases de `skills/migration-conduct/SKILL.md`, seção 10. Por exemplo, `target_language: typescript` com `target_framework: react` carrega `typescript` e `react`. Um valor que a tabela não mapeia carrega `generic-language`, e o agente relata `Skills: generic-language (<linguagem>)`.

Nenhum agente lista uma skill de linguagem no campo `skills:` do frontmatter. O agente a carrega pelo nome, com a ferramenta `Skill`, ou ela carrega pela regra de descrição, descrita na próxima seção.

## Como uma skill é acionada

Uma skill pode ser carregada de três jeitos. Além disso, duas skills de conduta não podem ser chamadas pelo usuário. O diagrama mostra os três caminhos de carga.

```mermaid
flowchart TD
    task["Tarefa de um agente ou do usuário"] --> path{"Qual caminho carrega a skill?"}
    path -->|"Pré-carga"| pre["Campo skills no frontmatter do agente"]
    path -->|"Descrição"| desc["Campo description combina com a tarefa"]
    path -->|"Comando"| cmd["Usuário digita /migrate"]
```

As quatro regras, com os caminhos citados dentro do toolkit:

1. **Pré-carga pelo agente.** O campo `skills:` do frontmatter de cada arquivo em `agents/` lista as skills que o agente carrega antes de começar. Hoje: `migration-conduct` está nos sete agentes; `migration-patterns` está em seis (todos menos `doc-writer`); `tdd` está em `task-decomposer` e `implementer`; `doc-writing` está em `doc-writer`.
2. **Carga pela descrição.** Uma skill carrega sozinha quando o campo `description` do frontmatter combina com a tarefa. As dezesseis skills de linguagem usam essa regra, e os agentes também as carregam pelo nome. `CLAUDE.md` manda o agente carregar a skill da linguagem de origem ou a da linguagem de destino.
3. **Só por comando.** `migrate` tem `disable-model-invocation: true`. Ele não é carregado pelo modelo, mesmo quando a descrição combina com a tarefa. Ele roda só quando o usuário digita `/migrate`.
4. **Sem chamada pelo usuário nas skills de conduta.** `user-invocable: false` impede que o usuário chame a skill pelo nome. `migration-conduct`, `migration-patterns`, `tdd` e `doc-writing` têm esse campo.

## Como verificar os fatos de uma skill de linguagem

Uma skill de linguagem afirma fatos com fonte. As dezesseis têm o mesmo bloco `metadata` (campo `metadata` de cada `SKILL.md`) e a mesma seção `## Sources`. Use estas regras para confiar, ou desconfiar, de um fato:

1. **Data e fontes no topo.** O parágrafo de abertura diz quando os fatos foram verificados e contra quais fontes (`skills/nodejs/SKILL.md`). Cada skill de linguagem tem uma seção `## Sources` com as fontes. Na `nodejs`, a seção `## Sources` lista URLs.
2. **Fato com execução.** Um valor de runtime diz que foi executado, com a versão do runtime. Exemplo: `skills/typescript/SKILL.md`, cita a execução em Node v22.23.1.
3. **Fato não verificado sai ou recebe marca.** Um fato que não pôde ser checado recebe a marca `verify before use` ou sai do texto. Exemplos: `skills/typescript/SKILL.md`, sobre a tag beta 7.1, que não é a baseline; e um trecho do mesmo arquivo, sobre o texto da ECMAScript, que não foi lido.
4. **Gate não rodado é dito.** Quando um comando do gate não roda, a skill diz isso. Exemplo: `skills/flutter/SKILL.md`, diz que nenhum toolchain de Flutter ou Dart estava na máquina e que nenhum comando do gate foi rodado.
5. **Baseline fixa.** Uma versão mais nova não muda a baseline sem nova verificação. Exemplo: `skills/golang/SKILL.md`, diz que a skill não move a baseline para go1.27.3.
6. **Conferência manual.** `skills/migrate/scripts/check.sh` não tem subcomando para skills. Seus subcomandos são `status`, `dashboard`, `upgrade`, `pin`, `deadline`, `preflight`, `probes`, `cites`, `symbols`, `env`, `ids`, `adr`, `hash`, `hash-full`, `hash-migration`, `show`, `scope`, `contract` e `version` (a estrutura `case` no fim de `check.sh`). O `preflight` lê a versão do runtime nos manifestos da origem, mas não confere os fatos das skills. Datas, versões e fontes das skills de linguagem não têm conferência automática. Confira esses itens à mão.

## Pesquisa de bibliotecas

Antes de recomendar ou adicionar uma biblioteca, o agente pesquisa no repositório oficial do ecossistema. Cada skill de linguagem tem uma seção `## Library registry` com o link do registro e aponta para o procedimento comum em `skills/migration-conduct/references/library-research.md`.

| Linguagem | Registro |
|---|---|
| golang | https://pkg.go.dev/ |
| python | https://pypi.org/ |
| nodejs | https://www.npmjs.com/ |
| typescript | https://www.npmjs.com/ |
| javascript | https://www.npmjs.com/ |
| java | Maven Central, https://central.sonatype.com/ |
| dotnet | NuGet, https://www.nuget.org/ |
| rust | crates.io, https://crates.io/ |
| flutter | pub.dev, https://pub.dev/ |

Ordem de pesquisa: o próprio repositório (manifesto, lockfile, listas permitidas e proibidas em `MIGRATION.md`), depois a biblioteca padrão, depois o registro. Só então código próprio. Cada candidato é checado quanto a versão oficial ou consolidada, manutenção, maturidade, compatibilidade com a versão da linguagem, licença e dependências transitivas. A versão vem da página do registro lida nesta execução, com URL. Uma versão de memória não é fato.

Quem adiciona a biblioteca é o `implementer`, e só o que está na tabela `## Dependencies` do plano. O `migration-planner` registra essa tabela. O teste `.claude/tests/check_rules.py` confere que cada skill de linguagem tem a seção e que `migration-planner` e `implementer` apontam para o procedimento.
