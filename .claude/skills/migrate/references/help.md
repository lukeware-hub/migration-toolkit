# Ajuda do /migrate

Texto exibido por `/migrate help` e na primeira resposta de uma sessão sem migração em andamento. Exiba tal qual, sem resumir.

## Comandos

| Comando | O que faz |
|---|---|
| `/migrate init` | Prepara o projeto. Pergunta só o que falta em `MIGRATION.md` (origem, destino, plataforma e tipo das unidades, idiomas). Cria o snapshot da origem, confere o pin (`pin OK`), roda o preflight (runtimes e imagens Docker) e pede uma só vez o que estiver faltando. Lista as unidades candidatas e grava no backlog só as que você confirmar. |
| `/migrate` ou `/migrate status` | Mostra a versão do toolkit, o pin, o prazo, a arquitetura e, por unidade, o estado de cada etapa, as dependências (`deps`) e se está pronta (`ready`). Não altera arquivos. |
| `/migrate architecture` | Escreve ou atualiza `docs/migration/ARCHITECTURE.md` (serviços, dados, integrações, cutover) quando o destino tem uma arquitetura nova. Roda depois do backlog e antes do primeiro plano. |
| `/migrate <unidade>` | Roda as etapas em ordem (extract, spec, plan, tasks) até a unidade ficar READY ou até uma parada. O build só roda se você pedir, e só depois que as unidades de que ela depende tiverem a revisão OK. |
| `/migrate <unidade> <etapa>` | Roda só uma etapa. As etapas anteriores precisam estar OK. |
| `/migrate ask` ou `/migrate ask <unidade>` | Responde às decisões pendentes, ou seja, as escolhas que o código legado não decide. As perguntas ficam gravadas nos artefatos e sobrevivem a `/clear`. |
| `/migrate upgrade` | Depois de atualizar o toolkit, lista o que cada unidade precisa refazer (`check.sh upgrade`), pede sua confirmação, roda os donos de cada item pelo fluxo normal e, no fim, grava a nova `toolkit_version`. |
| `/migrate help` | Mostra esta ajuda. |

## Etapas (valores de `<etapa>`) e agente dono

1. `extract`: behavior-extractor (Eduardo).
2. `spec`: spec-writer (Sofia).
3. `plan`: migration-planner (Paula).
4. `tasks`: task-decomposer (Tiago).
5. `build`: implementer (Isabela).
6. `review`: parity-reviewer (Rafael). Faz rodadas de revisão e correção.
7. `doc`: doc-writer (Daniela).

## Regras

- O id da unidade precisa casar com `^[a-z0-9]+(-[a-z0-9]+)*$`.
- Depois de `/clear`, rode `/migrate` de novo para retomar. O estado fica nos artefatos, inclusive as contagens de tentativas (`attempts`) e de rodadas (`round`, `fix_round`).
- Os limites `limit_dispatch`, `limit_review_rounds` e `limit_fix_rounds` e o `deadline` ficam em `docs/migration/MIGRATION.md`. Passou do limite, a etapa fica BLOCKED e a decisão é sua.
- Se o código mudar depois que o build começou, o `/migrate` para e pergunta: replanejar (as tarefas voltam a `pending`) ou manter congelado.
- Para uma execução sem segundo plano, use `CLAUDE_CODE_DISABLE_BACKGROUND_TASKS=1`.
- Commit, push e PR ficam fora do `/migrate`. Só saem se você pedir.

## Como informar as unidades

Cada unidade tem sua própria plataforma e seu tipo, e uma migração pode misturar plataformas (por exemplo, o backend e o frontend web). Plataformas: `backend`, `web`, `mobile`, `cli`, `batch`, `library`, `data`.

- Backend, operação HTTP (tipo `endpoint`): método e caminho, por exemplo `POST /v1/users`. O id da unidade vira `post-v1-users`. O Eduardo acha a rota e o handler no código da origem.
- Web ou mobile (tipo `screen` ou `feature`): a rota ou o arquivo da tela, por exemplo `src/app/checkout/payment/page.tsx` ou `lib/screens/checkout_payment.dart`. O id vira `checkout-payment`. O Eduardo acha a tela, o roteador e os estados no código da origem.
- Linha de comando (tipo `command`): o nome do comando ou o arquivo de entrada, por exemplo `bin/export-report`. O id vira `export-report`.
- Job agendado (tipo `job`): o nome do job ou o arquivo onde o agendamento é definido. O id vira o nome do job, por exemplo `nightly-billing`.
- Consumidor de mensagens (tipo `consumer`): a fila ou o tópico e o handler, por exemplo `orders.created`. O id vira `orders-created`.
- Biblioteca (tipo `library`): o pacote ou módulo público, por exemplo `pkg/money`. O id vira `money`.
- Banco de dados (tipo `sql`): a procedure, trigger, view ou migration, por exemplo `sp_close_month`. O id vira `sp-close-month`.
- Código compartilhado (tipo `shared`): modelos, middleware de autenticação ou schema usados por várias unidades. Vira uma unidade própria, e as outras dependem dela em vez de extrair o mesmo código de novo.
- Por collection ou design: export do Postman, OpenAPI ou Apidog (backend), ou Figma e storyboard (frontend). Serve só para listar operações, telas e nomes. Os exemplos nunca são fonte de comportamento (o código no pin é). Tokens e credenciais viram `<redacted>`.

## Estados de cada etapa

MISSING, DRAFT, BLOCKED, INVALID, STALE e OK. A linha `deps` mostra OK, WAIT (esperando outra unidade), CYCLE ou UNKNOWN (backlog a corrigir). A linha `ready` diz YES só com as quatro primeiras etapas OK e o pin OK.

## Atualizar o toolkit em um projeto existente

1. Atualize a pasta `.claude/` do toolkit no projeto.
2. Rode `/migrate status`. Se a primeira linha for `toolkit OUTDATED`, rode `/migrate upgrade`.
3. Confira a lista (`upgrade <unidade> <etapa> <dispatch|edit> <motivo>`, terminando em `upgrade DONE <n> items`) e confirme. Os itens `edit` mudam só o `MIGRATION.md`, com a sua confirmação (o que o motivo não decide, como um ciclo de dependências, é perguntado); os `dispatch` rodam pelo fluxo normal, na ordem da lista.

Você também pode chamar um agente direto, pelo nome ou apelido, mas o caminho normal é pelo `/migrate`.

A documentação completa está em `.claude/docs/` (`fluxo.md` tem as receitas e os limites).
