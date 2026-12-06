# Sessões do Sysop: Múltiplos Contextos em Paralelo (Proposta)

Status: **implementado (2026-12-06)** — backend paralelo no `swarmbox-sysop`, API no Herdr e UX v2 no Web Studio (verificado com testes rápidos e ponta a ponta em Podman aninhado).
Base atual: [sysop-resident-brain-design.md](sysop-resident-brain-design.md), [sysop-automations-design.md](sysop-automations-design.md), [sysop-first-design.md](sysop-first-design.md).

## 1. Motivação

Hoje o `swarmbox-sysop` opera com um **único contexto global** para toda a box:
- **Uma única conversa e um único cérebro residente** (`conversation.json` + um processo `claude -p --input-format stream-json`).
- **Uma fila serial de goals** (executa 1 goal por vez).
- **Notas e automações globais** (`notes/`, `automations.json`).
- **Visão de todas as abas da box** sem separação por projeto.

Quando o usuário trabalha em 2 ou mais projetos ao mesmo tempo, com vários agentes rodando em paralelo, esse modelo gera quatro atritos:
1. **Mistura de contexto**: decisões, convenções, erros e histórico do Projeto A e do Projeto B disputam a mesma janela de contexto e aceleram a compactação.
2. **Gargalo serial**: um goal supervisionando o Projeto A bloqueia goals ou triggers do Projeto B na fila.
3. **Ruído e risco de escopo**: todas as abas aparecem no mesmo contexto, aumentando a chance de operar a aba errada.
4. **Falta de um "observador geral" separado**: mesmo usando contextos dedicados por projeto, continua útil ter uma conversa "geral" que enxerga a box inteira.

## 2. Modelo proposto: Sessões do Sysop

Em vez de criar tipos diferentes de daemon ou separar "Sysop Global" de "Project Lead", o mesmo `swarmbox-sysop` passa a suportar **múltiplas sessões** (ex.: `default`/`geral`, `proj-a`, `proj-b`).

Todas as sessões usam o **mesmo mecanismo** (mesmo serviço, mesma política de risco, mesmo audit log, mesma infra observadora), mas cada sessão possui:
- **Histórico e cérebro próprios**: `conversation.json` isolado e processo residente independente.
- **Fila de goals independente**: sessões diferentes podem executar goals **em paralelo**.
- **Escopo opcional**:
  - `all` (padrão): enxerga e pode operar a box inteira (ideal para a sessão `geral` ou para separar conversas sem restringir abas).
  - Escopado (ex.: repositório, pasta ou grupo de abas): filtra o contexto pré-carregado da sessão e impede escrita em abas fora do escopo.
- **Automações e notas vinculadas**: crons/triggers criados numa sessão disparam goals de volta para aquela mesma sessão, preservando o contexto.

## 3. Separação de responsabilidades: Global vs. Por Sessão

Com base nos módulos atuais em `box/container/addons/sysop/lib/swarmbox_sysop/`:

| Componente | Módulo(s) | Escopo | Motivo |
|---|---|---|---|
| Autoname (título das abas) | `autoname.py` | **Global (1 por box)** | Evita disputa de nome da mesma aba e custo duplicado. |
| Resumo de abas (app/Studio) | `summary.py` | **Global (1 por box)** | `summaries.json` descreve a aba, não uma conversa do Sysop. |
| Digest de repositórios | `digest.py` | **Global (1 por box)** | Propriedade do repo/commit, compartilhada entre sessões. |
| Sentinel e eventos de abas | `sentinel.py`, `box_events.py` | **Global (1 por box)** | Observação única de abas travadas, diálogos e fim de turno. |
| Watchdog e Audit log | `watch.py`, `audit.py` | **Global (1 por box)** | Um serviço e um `events.jsonl` único, anotado com `session_id`. |
| Cérebro residente e histórico | `brain.py`, `conversation.json` | **Por sessão** | Isolamento total de janela de contexto e memória. |
| Fila de goals e `McpHost` | `service.py`, `mcpserver.py` | **Por sessão** | Execução paralela de goals com socket e política por sessão. |
| Automações / Crons / Triggers | `automations.py` | **Scheduler global, regras por sessão** | Um único loop agenda/observa, mas cada regra carrega seu `session_id` de destino. |
| Notas | `notes.py` | **Por sessão (+ globais opcionais)** | Isola notas de cada projeto; opcionalmente permite leitura de notas globais da box. |
| Escopo e override de autonomia | `config.py`, `policy.py` | **Default global + override por sessão** | Permite, p.ex., `geral` em `confirm-risky` e `proj-a` em `full-auto`. |

## 4. Conflitos mapeados e estratégias de resolução

### 4.1 Concorrência de escrita na mesma aba
Se duas sessões rodam em paralelo e ambas têm acesso à mesma aba (ex.: `geral` + `proj-a`):
- **Leitura** (`screen`, `list`): concorrente sem restrição.
- **Escrita** (`type`, `send_keys`, `kill`): exige um **lock leve por aba** enquanto um goal/ação a opera, retornando ao MCP da outra sessão um aviso explícito (ex.: *"aba ocupada pela sessão `proj-a`"*), evitando comandos intercalados no mesmo terminal.

### 4.2 Aprovação (`approve`/`veto`), `answer` e `stop`
Hoje o CLI (`swarmbox-sysop approve|veto|answer|stop`) e os atalhos do cockpit (`Ctrl+A a`, `Ctrl+A v`, `Ctrl+A g`) assumem uma única pendência na box.
- Com sessões, toda ação de controle deve aceitar `session_id` (ou `goal_id`).
- Na UI (Studio / cockpit / app), os atalhos atuam sobre a **sessão focada**; no CLI, se houver mais de uma sessão pendente e nenhum `session_id` informado, falhar explicitamente listando as sessões pendentes em vez de adivinhar.

### 4.3 Estado único no Herdr (`agent.py` / `HerdrBridge`)
Hoje uma única aba oculta (`swarmbox.role=sysop`) publica um único estado OSC 7501 (`working`, `waiting`, `idle`).
- Manter um **estado agregado** na ponte do Herdr com prioridade para atenção do usuário (`approval`/`waiting` > `working` > `idle`, ex.: *"2 rodando, 1 aguardando aprovação"*).
- Expor o estado individual de cada sessão no `status.json` / snapshot para o Web Studio e o app mobile exibirem badges por sessão.

### 4.4 Automações/crons ao arquivar ou excluir uma sessão
Fechar ou arquivar uma sessão do Sysop **não** deve encerrar as abas de agentes da box. Porém, automações/crons atreladas àquela sessão precisam ser **pausadas ou canceladas** (ou exigir confirmação) para evitar crons "zumbis" reativando uma sessão arquivada.

### 4.5 Consumo de RAM de múltiplos cérebros residentes
Manter 1 processo `claude` vivo por sessão pode crescer em memória se o usuário criar muitas sessões.
- Aplicar um **idle TTL** (hibernação automática após N minutos sem goals): encerra o processo residente mantendo o `session_id` em `conversation.json`, e reabre automaticamente com `--resume` no próximo goal.

### 4.6 Autonomia e limites de custo/concorrência
- Manter `AUTONOMY` global como padrão, com **override opcional por sessão**.
- Introduzir um **teto global de concorrência/taxa** (ex.: máximo de cérebros rodando em paralelo ou budget global de goals/hora) para evitar que várias sessões e crons disparem em cascata sem visibilidade.

### 4.7 Roteamento de entrada (CLI, voz, mobile, bus)
- O payload publicado em `sysop.topic` (`goal`) ganha o campo opcional `session` (padrão: `default`).
- No Studio e no app mobile, texto e voz enviados dentro de uma sessão já chegam endereçados a ela.

## 5. Esboço de layout de estado e compatibilidade

Para manter compatibilidade retroativa com ferramentas, testes e clientes existentes, a sessão padrão continua acessível como `default`:

```text
$SB_STATE_DIR/sysop/
  events.jsonl              # audit global (com campo session_id)
  summaries.json            # global
  digests/                  # global
  automations.json          # scheduler global (cada regra com session_id)
  notes/                    # notas globais da box (opcional)
  sessions/
    default/
      meta.json             # nome, scope, autonomy override, created_at, archived
      conversation.json
      notes/
      brain/
      goals/<goal_id>/
    proj-a/
      ...

$SB_RUN_DIR/sysop/
  status.json               # resumo global + mapa de sessões ativas
  sessions/<id>/
    brain.sock
    status.json
    stop.request
```

## 6. Decisões de UX adotadas (Web Studio)

1. **Sidebar esquerda 100% intocada**: as sessões do Sysop vivem estritamente dentro do painel do Sysop, sem escurecer, filtrar ou acoplar a lista de abas/agentes da esquerda.
2. **Barra única estilo Cursor/Claude (Opção A)**: seletor dropdown `[● sessão ▾]` à esquerda (lista sessões ativas, arquivadas e `+ Nova sessão`), e **`⚙ Opções`** (escopo, autonomia, limpar conversa, arquivar) + **`+`** à direita.
3. **Modo Foco (`Alt+Shift+S`) em 2 colunas**: rail lateral de sessões (ativas + arquivadas colapsáveis) + conversa central com cabeçalho mostrando o título/escopo da sessão e o mesmo botão **`⚙ Opções`**.
4. **Arquivamento seguro**: arquivar uma sessão pausa automações vinculadas a ela e nunca encerra abas de agentes da box.
5. **Compatibilidade retroativa**: `default` mantém `conversation.json`, `brain/`, `current`/`queue` no topo de `status.json` e no snapshot do Herdr, preservando clientes mobile, cockpit e CLI existentes.
