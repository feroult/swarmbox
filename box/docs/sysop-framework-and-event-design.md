# SwarmBox Sysop — Framework & Event Design (v1.0)

Status: **especificação v1.0 pronta para implementação**. Consolida o modelo comportamental, a observabilidade de agentes, o barramento interno de eventos e a evolução retrocompatível do contrato `/m/v1` (v1.5 → v1.6) para o `sysop` no SwarmBox. Complementa [sysop.md](sysop.md), [sysop-first-design.md](sysop-first-design.md), [sysop-brain-design.md](sysop-brain-design.md), [sysop-resident-brain-design.md](sysop-resident-brain-design.md) e [sysop-automations-design.md](sysop-automations-design.md).

> [!IMPORTANT]
> Este design foi desenhado para operar **dentro dos layouts atuais do Web Studio e do Mobile Nativo** (zero redesign de interface), manter compatibilidade estrita com `/m/v1` v1.5 (`contracts/README.md`) e tornar o `sysop` **agnóstico de agente e modelo** por meio de `BrainAdapter` e `ObserverAdapter`.

---

## 1. Tese & Princípios Inegociáveis

O `sysop` evolui de *"um chat Claude Code com acesso ao terminal e daemons acoplados ao Web Studio"* para um **Sistema Nervoso de Supervisão Contínua**, regido por cinco princípios:

1. **Sysop-First, Never Sysop-Only**: ações estruturais determinísticas (`+` nova sessão, `Wake` de pin, `Merge` limpo, `Reset`, troca de autonomia, resposta direta a diálogo) seguem direto para handlers determinísticos; o cérebro LLM concentra-se em *síntese, julgamento, resolução de conflitos e coordenação multi-agente*.
2. **Layouts Atuais Preservados**: toda a evolução acontece no comportamento invisível e na densidade de sinal dos conteúdos que preenchem os slots já existentes no Web Studio e no app Mobile.
3. **Leitura Estruturada antes de Scraping**: sinais nativos (`L0`), transcripts estruturados vinculados por sessão (`L1`) e diálogos tipados (`L2`) vêm antes da leitura de tela PTY redigida (`L3`), que permanece como fallback seguro e inspeção visual (*Lens*).
4. **Agnóstico de Agente e Provedor**: o framework (Tipos, Momentos, Policy, Resumos, Motor `P0–P3`) vive 100% fora do LLM, permitindo trocar o cérebro do `sysop` e observar qualquer agente nas abas (Claude Code, Antigravity, OpenCode, Codex ou Shell).
5. **Pragmatismo na Codificação (Zero Over-Engineering)**: a taxonomia completa serve como mapa arquitetural, mas apenas o núcleo operacional enxuto entra em JSON Schema e no barramento interno.

---

## 2. Arquitetura de Dois Adapters (`BrainAdapter` + `ObserverAdapter`)

Hoje o `sysop` acopla o papel de cérebro ao protocolo `claude-stream-json` (único provedor que declara `BRAIN`/`NAMER`/`DIGEST`) e depende de OSC 7501 para estado de aba (deixando agentes como Codex com `STATUS=none`). A arquitetura separa **quem pensa** de **quem é observado**:

```mermaid
flowchart LR
    subgraph OBS["ObserverAdapters (Abas / Agentes)"]
        O1["Claude / Agy / OpenCode (OSC + Transcript)"]
        O2["Codex (Sonda L0 + JSONL + Dialog)"]
        O3["Shell (Processo + PTY + Prompt)"]
    end

    subgraph CORE["Núcleo do Sysop (Agnóstico de Modelo)"]
        BUS["Barramento Enxuto (box.events)"]
        SEN["Sentinela (L0–L2 · 0 LLM)"]
        NAR["Narrador (Resumos N1–N5)"]
        GUA["Guardião (Policy + Gate + P0–P3)"]
        ZEL["Zelador (AutoNamer + AutoContext + Automations)"]
        MCP["MCP Server (JSON-RPC 2.0 fora do sandbox)"]
    end

    subgraph BRAIN["BrainAdapters (Cérebro Intercambiável · Landlock)"]
        B1["ClaudeAdapter (atual)"]
        B2["Agy / OpenCode / Codex Adapter (futuro)"]
    end

    OBS -->|"6 eventos de turno + L1 sob demanda"| BUS
    BUS --> SEN & NAR & GUA & ZEL
    MCP <-->|"tools neutras"| BRAIN
    CORE -->|"Projeção /api/* + /m/v1"| UI["Web Studio & Mobile Nativo"]
```

### 2.1 Contrato do `BrainAdapter` (*Quem pensa como Sysop*)

`box/container/addons/sysop/lib/swarmbox_sysop/mcpserver.py` (JSON-RPC 2.0), `events.py` (`ADAPTERS`) e `brain.py` (`options()`, `build()`, `Runtime`, `McpHost`) já formam a espinha dorsal. Porém, hoje `brain.py` fixa o protocolo `claude-stream-json` em `Runtime._note()` (`system/init`), `Runtime._pump()` (`type == "result"`), `user_message()` e `INTERRUPT`, enquanto `mcpserver.py` lê `claudecode/toolUseId` diretamente.

O `BrainAdapter` encapsula exclusivamente essas diferenças de provedor:

| Método / Capability | Contrato | Observação de Implementação |
|---|---|---|
| `supports_resident: bool` | Indica se o CLI mantém processo vivo entre goals. | Se `False`, `Runtime` cai automaticamente para execução *one-shot* com `history.py`. |
| `supports_live_steer: bool` | Indica se o CLI aceita mensagens `user` no stdin durante um turno ativo. | Se `False` (ou indisponível), usa o fallback universal: injeção de `steer.jsonl` no próximo resultado de tool MCP (`mcpserver.py`). |
| `supports_tool_use_id: bool` | Extrai o identificador de chamada de tool do protocolo MCP do provedor. | Desacopla `claudecode/toolUseId` em `mcpserver.py` via extrator configurável por adapter. |
| `start_session()` / `mcp_args(socket_path)` | Monta comando resolvido via `real_program()`, args MCP e restrição de tools nativas. | Mantém o servidor MCP sempre fora do sandbox, via `swarmbox-sysop mcp-proxy`. |
| `format_goal(prompt, context)` | Serializa o goal + `[box state]` + `[conversation so far]` no formato aceito pelo stdin. | Substitui o `user_message()` hardcoded de `brain.py`. |
| `format_interrupt()` | Envia cancelamento polido (frame nativo ou sinal configurado em `BRAIN_STOP`, ex.: `SIGINT`). | Fallback para kill após 3s, preservando sessão. |
| `parse_stream(line)` / `extract_session_id(ev)` / `is_turn_end(ev)` | Traduz saída nativa para eventos neutros (`thinking`, `text.delta`, `action.start`, `say.delta`, `reply.delta`, `usage`), captura `session_id` e detecta fim de turno. | Substitui os checks literais de `system/init` e `type == "result"` em `brain.py`. |
| `run_fast(task, input, budget)` | Execução barata sem tools para `AutoNamer`, `Summarizer` e `AutoContext`. | Unifica o executor hoje duplicado entre `autoname.py` (`run_oneshot`), `summary.py` e `digest.py` (`default_generator`). |

**Isolamento unificado de `run_fast` e política de credenciais (`brain_home`)**:
- Hoje `autoname.py:run_oneshot` (também chamado por `summary.py`) e `digest.py:default_generator` rodam o CLI com `env=os.environ`, sem Landlock, sem `real_program()`, sem `RLIMIT_FSIZE` e sem `PR_SET_PDEATHSIG`.
- `run_fast` passa a aplicar **imediatamente** `real_program()`, Landlock (`restrict_writes` apenas em `brain_home` + `/dev`), `RLIMIT_FSIZE`, `PR_SET_PDEATHSIG` e ambiente construído por allowlist.
- **Política de `brain_home` vs `/login` em aba**: conforme `box/container/addons/claude/agent/agent.conf`, credenciais criadas via `/login` em aba (`~/.claude/.credentials.json`) não ficam em `<state>/sysop/brain/`. Para não quebrar silenciosamente usuários `/login`-only:
  - Quando `SECRET_ENV` (`CLAUDE_CODE_OAUTH_TOKEN` ou `ANTHROPIC_API_KEY`) está presente, `run_fast` roda 100% hermético em `brain_home` (`HOME` e `BRAIN_HOME_ENV` apontando para `<state>/sysop/brain/`).
  - Quando `SECRET_ENV` está ausente, o modo padrão estrito recusa o acesso a `~/.claude` e registra `login_hint` claro em `serve.log` (recomendado para hermeticidade total); opcionalmente, uma flag explícita (`sysop.fast_use_tab_login=1`) permite delegar leitura *read-only* do diretório de login mantendo Landlock de escrita, `RLIMIT_FSIZE` e `PR_SET_PDEATHSIG` ativos.
- **Semântica real do Landlock (`landlock.py`)**: o sandbox é **fail-closed** quando o kernel suporta Landlock (`landlock.abi() > 0`) e **fail-open com aviso explícito em `serve.log`** quando `landlock.abi() == 0` (kernel ou perfil seccomp sem Landlock). Essa semântica deve permanecer documentada e auditável em `swarmbox-sysop status`.

### 2.2 Contrato do `ObserverAdapter` (*Como cada agente nas abas é lido*)

Cada agente implementa degradação graciosa em **4 camadas**, da mais estruturada para a mais genérica:

#### L0 — Sinais Nativos & Sonda de Telemetria
- Para agentes com OSC 7501 (`claude`, `agy`, `opencode`), o sinal primário vem de `herdr-core` (`events.subscribe` e `Status`: `state`, `kind`, `msg`, `progress`).
- Para agentes `STATUS=none` (Codex) e para detecção de travamento (`agent.stalled`), o Sentinela executa uma sonda leve (especificada na §4.2), sem anexar PTY (`terminal.attach`).

#### L1 — Transcript & Session Store Vinculado por `session_id`
Substitui a heurística atual por `cwd` em `usermsgs.py` (ambígua quando duas abas abrem o mesmo repositório):

| Agente | Mecanismo de Vínculo (`tab` → sessão) | Fonte de Transcript L1 (Read-Only) | Degradação se Ambíguo |
|---|---|---|---|
| **Claude Code** | `swarmbox-statusline.sh` (tem `HC_TERMINAL_ID` e recebe JSON com `session_id` + `transcript_path`) grava `<SB_RUN_DIR>/tabs/<tab>.session.json` **apenas quando `session_id` muda** (zero spawn de `hc label` por tick). | `~/.claude/projects/<encoded-cwd>/<session_id>.jsonl` | `cwd` + `terminal.created_ms` → L3 |
| **Antigravity (`agy`)** | Mesmo arquivo `<SB_RUN_DIR>/tabs/<tab>.session.json` quando statusline emitir `conversation_id`. | `~/.gemini/antigravity-cli/brain/<conversation-id>/.system_generated/logs/transcript.jsonl` | `cwd` + `terminal.created_ms` → L3 |
| **Codex** (`STATUS=none`) | Inspeção de `/proc/<foreground.pid>/fd` para localizar o descritor `.jsonl` aberto pelo processo. | `~/.codex/sessions/YYYY/MM/DD/rollout-*.jsonl` | `cwd` + `terminal.created_ms` → L3 |
| **OpenCode** | Consulta filtrada por `cwd` e `time_created >= terminal.created_ms` (cf. `opencode/agent/history.py`). | `~/.local/share/opencode/opencode.db` (`session_v2`, `session_message`) | Se 2+ sessões colidirem, degrada para L3 |
| **Shell** | Sem transcript de agente. | Apenas metadados de processo (`foreground`) + L3 | L3 |

**Tool MCP dedicada `read_agent_activity(tab, turns=N)`** (fronteira de segurança):
- **Nunca relaxar `SECRET_DIRS`** em `read_file` (`mcpserver.py`), pois `.claude`, `.gemini`, `.codex` e `.local/share/opencode` também contêm arquivos de autenticação (`auth.json`, `.credentials.json`, `oauth_creds.json`).
- `read_agent_activity` é uma tool MCP separada que:
  1. Resolve o caminho do transcript via `os.path.realpath()` e valida que está dentro do diretório allowlisted daquele agente, rejeitando symlinks externos e qualquer nome em `SECRET_FILES`.
  2. Extrai apenas turnos estruturados (prompt do usuário, resumo de tool calls, arquivos alterados, erro/saída final) — nunca o arquivo bruto inteiro.
  3. Passa **100% do texto extraído** por `self.tabs.redact()` em modo **fail-closed** (se o redactor falhar, recusa o retorno).
  4. Aplica teto rígido de bytes/linhas e envolve o conteúdo no envelope nonce de dados não confiáveis.

#### L2 — `DialogDescriptor` Estruturado
Elimina a heurística frágil `_numberedYes` (`1. Yes`) no cliente Flutter (`lens_sections.dart`) e unifica diálogos de todos os agentes:

- **Sinal primário**: `Status.kind` (`"permission" | "question" | "auth"`) + `Status.msg` do OSC 7501 quando disponível, enriquecido por parsers por agente em `<agent>/agent/screen.py` (estendendo `claude/agent/screen.py` com `parse_dialog(rows)`).
- **Schema de `DialogDescriptor`**:
  ```json
  {
    "dialog_id": "dlg_t2_1733071200_a1b2",
    "kind": "permission",
    "title": "Run shell command",
    "detail": "git push origin feat/m-v1-4",
    "risk": "medium",
    "options": [
      { "option_id": "allow_once", "label": "Allow once", "key": "1", "style": "primary" },
      { "option_id": "allow_session", "label": "Allow for session", "key": "2", "style": "secondary" },
      { "option_id": "deny", "label": "Deny", "key": "3", "style": "danger" }
    ],
    "fallback": null
  }
  ```
- **Invariante de fallback seguro**: se `state == "blocked"` (ou regex `_DIALOG` casar) mas `parse_dialog()` não extrair `options[]` com confiança, o adapter **deve** emitir `options: []` e `fallback: "raw_lens"`. Nesse caso, os clientes não inventam botões — degradam para os atalhos conhecidos (`ANSWER_ALLOW`/`ANSWER_DENY`) ou para o Lens cru.
- **Confirmação de submissão**: o envio da tecla mapeada ocorre sob o lock por aba do `swarmbox-tabs`, seguido de verificação pós-tecla de mudança na tela ou transição de estado.

#### L3 — PTY Redigido (Fallback & Lens) + Correção de `typed_on_prompt`
- **Fato verificado no código**: `HerdrBackend.capture_screen()` (`box/container/scripts/swarmbox-tabs.py`) fixa `cursor: [0, 0]` porque `hc read --json` (`ReadResult` no `hc schema`) retorna apenas `{text, complete, how, why}`, sem coordenadas de cursor hoje. Como consequência, `typed_on_prompt()` (`mcpserver.py`) falha silenciosamente ao inspecionar o que já foi digitado no prompt.
- **Correção imediata (Onda 1)**: adicionar fallback em `typed_on_prompt()` que, quando `cursor == [0, 0]`, escaneia a última linha não vazia de `scr["text"]` após `PROMPT_ENDS` (removendo espaços finais). Como melhoria opcional futura, expor `cursor: [col, row]` upstream no `herdr-core`.

---

## 3. O Framework do Sysop: Tipos × Momentos × Ações

### 3.1 Os 5 Tipos (Papéis Funcionais)

| Tipo | Missão | Usa LLM? |
|---|---|---|
| **1. Sentinela** | Detectar transições reais de turno, `DialogDescriptor` (L2), erros e `agent.stalled`. | **Não** |
| **2. Narrador** | Sintetizar `Pulse` (N1), `AgentSummary` (N2), `Catch-up` (N3) e `Micro-Briefing` (N4). | Não (N1) · Sim, `fast` (N2–N4) |
| **3. Despachante** | Orquestrar intenções abertas, voz, *steering* e conflitos multi-agente. | Sim (Brain) |
| **4. Guardião** | Avaliar risco, proteger segredos, gerir aprovações atômicas, *step-up lease* e roteamento `P0–P3`. | Híbrido (`Policy` + Brain) |
| **5. Zelador** | `AutoNamer`, `AutoContext` (N5), automações (`schedule`/`trigger`) e higiene de worktrees. | Sim (`fast`) / Não |

### 3.2 Os 6 Momentos & 4 Classes de Ação

- **Momentos**: **M1** Chegada/Reconexão · **M2** Transição de Agente · **M3** Intenção do Usuário · **M4** Limiar de Tempo/Atenção · **M5** Mutação de Workspace · **M6** Ausência/Background.
- **Classes de Ação**: **A1 Silenciosa** (zero interrupção) · **A2 Ambiental** (atualiza cards/badges sem roubar foco) · **A3 Interativa/Bloqueante** (exige decisão explícita) · **A4 Executiva** (mutação auditada com `audit.require()`).

### 3.3 Mapeamento nos Slots Já Existentes (Zero Mudança de Layout)

| Momento | Tipo | Classe | Slot no Mobile (Layout Atual) | Slot no Web Studio (Layout Atual) |
|---|---|---|---|---|
| **M1 · Chegada** | Narrador | A2 | `_SysopPinnedCard` (`sysop.sentence` ≤ 160 chars) + `"While you were away"` ancorado em `last_seen_seq` | Banner/resumo no drawer do Sysop sem roubar foco do terminal |
| **M2 · `dialog.opened`** | Sentinela + Guardião | A3 | `Inbox` + `LensDialog` (`SbDecisionBlock`: `Hold to allow` / `Deny` + `More keys`) para qualquer agente | Status `blocked` na sidebar + ação na aba |
| **M2 · `stalled`** | Sentinela | A2 → A3 | Badge de atenção no card + ação rápida *"Pedir ao Sysop para investigar"* | Indicador na aba + item em `Events` |
| **M2 · `turn.ended`** | Narrador | A2 | `agent.summary` (o que fez + resultado + próximo passo) | Mesmo `agent.summary` no subtítulo/tooltip da aba na sidebar (paridade!) |
| **M3 · `+`, `Wake`, `Merge` limpo** | *Bypass do Brain* | A4 | Execução determinística em ~200ms via `/m/v1/*` (0 LLM) | Mesmo handler determinístico via `/api/*`; conflito escala ao Sysop |
| **M3 · Intenção / Voz** | Despachante | A4 | `SysopDock` (voz com Undo 2s ou revisão) + `goal.say` ao vivo | Streaming token-a-token + barra de fila `#sysop-queue-bar` corrigida |
| **M4/M6 · Risco Alto `P0`** | Guardião | A3 | `HeldActionBlock` (`step_up` obrigatório, sem lease) / Push na Lock Screen com `Cancel` | `#approval-card` + auto-revogação no celular ao resolver |

---

## 4. Ciclo de Vida de Agentes: Os 6 Eventos Canônicos de Turno

Para observar agentes com alta clareza e baixo volume, o `ObserverAdapter` emite **apenas 6 eventos de ciclo de turno** — nunca tokens crus nem linhas individuais de stdout:

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Working: agent.turn.started
    Working --> Working: agent.activity (throttled <= 1/s -> Pulse N1)
    Working --> Blocked: agent.dialog.opened (L2 DialogDescriptor)
    Blocked --> Working: agent.dialog.resolved
    Working --> Stalled: agent.stalled (3 sinais parados >= threshold)
    Stalled --> Working: agent.activity
    Working --> Idle: agent.turn.ended (done | error | interrupted)
    Stalled --> Idle: agent.turn.ended (interrupted | error)
```

### 4.1 Especificação dos 6 Eventos

| Evento | Payload mínimo | Canal / Persistência | Quem consome |
|---|---|---|---|
| `agent.turn.started` | `tab`, `turn_id`, `prompt_preview`, `cwd`, `branch` | `box.events` + projeção `/m/v1` | `AutoNamer`, `Pulse`, `TriggerWatch` |
| `agent.activity` | `tab`, `kind` (`edit\|shell\|test\|search\|think`), `label`, `progress?` | **Efêmero** (≤ 1/s): `box.events` + `ControlFrame` no WS — **nunca entra no journal `/m/v1`, nem audit, nem push** | `Pulse` (N1) na UI (Web + Mobile) |
| `agent.dialog.opened` | `tab`, `dialog` (`DialogDescriptor`) | `box.events` + evento `/m/v1` | `Inbox`, `LensDialog`, Web Studio, Motor `P0–P3` (`P1` após 20s) |
| `agent.dialog.resolved` | `tab`, `dialog_id`, `option_id`, `by` | `box.events` + evento `/m/v1` + `audit` | Auto-revogação de notificação (`notification.revoked`) e invalidação de lease |
| `agent.stalled` | `tab`, `silent_for_s`, `last_activity`, `probe_signals` | `box.events` + evento `/m/v1` | Sentinela → alerta `P1` + sugestão de investigação |
| `agent.turn.ended` | `tab`, `turn_id`, `outcome` (`done\|error\|interrupted`), `duration_s`, `files_changed[]`, `exit_preview` | `box.events` + projeção `/m/v1` | `Summarizer` (N2) + Motor `P0–P3` |

- **O que permanece no Transcript L1 (sob demanda via `read_agent_activity`)**: tokens de resposta, chamadas individuais de leitura/busca, stdout completo de testes e raciocínio interno.
- **Degradação por agente**: Claude/Agy/OpenCode preenchem os 6 eventos completos; Codex preenche via sonda L0 + JSONL L1 + extrator L2; Shell preenche `turn.started`, `turn.ended` e `stalled`.

### 4.2 Algoritmo de Detecção de `agent.stalled` e Codex L0

O `hc schema` confirma que `events.subscribe` do `herdr-core` **não** emite eventos de bytes de saída PTY (emite apenas `created, lost, restarted, keep, finished, removed, status, turn, title, labels, size, doc`) e que `Terminal` expõe `status_ms` e `foreground: {pid, name, argv, cwd}`, não `last_output_ms`.

Por isso:
- **Não** usar `status_ms` sozinho (um `pytest` ou build de 12 minutos mantém `working` enquanto imprime saída → falso positivo).
- **Não** anexar `terminal.attach` em todas as abas (duplicação pesada de PTY).
- **Sonda leve do Sentinela**: executa a cada `30s` **exclusivamente** para abas em `working` ou agentes `STATUS=none` (Codex), avaliando **3 sinais independentes**:
  1. Delta de `mtime`/`size` no arquivo de transcript L1 vinculado (quando existir).
  2. Delta do hash da tela obtida via `hc read --json`.
  3. Progresso de CPU/stat do processo em `/proc/<foreground.pid>/stat`.
- **Regra de emissão**: `agent.stalled` só é emitido quando **todos os 3 sinais** mostram zero progresso por `STALL_THRESHOLD` (padrão `600s` / 10 min, configurável via `sysop.stall_seconds`).
- **Supressão de falsos positivos**: não emitir `agent.stalled` se `foreground.name` for um programa interativo conhecido (`vim`, `nvim`, `nano`, `less`, `man`, `htop`, `top`, `ssh`, `python` REPL).

---

## 5. Taxonomia Pragmática de Atores, Barramento e Contrato `/m/v1` (Regra das 3 Prateleiras)

### 5.1 Os 4 Grupos de Atores

- **Humanos (`human.*`)**: `web`, `mobile`, `voice`, `cockpit`, `cli`, `agent_bridge`, `lockscreen`.
- **Execução (`exec.*`)**: `agent.claude`, `agent.codex`, `agent.opencode`, `agent.agy`, `shell`, `launcher`.
- **Sysop (`sysop.*`)**: `brain`, `sentinel`, `narrator`, `guardian`, `caretaker`.
- **Infraestrutura (`infra.*`)**: `herdr`, `bus`, `gateway`, `git`, `voice`, `watcher`, `system`.

### 5.2 Regra das 3 Prateleiras

| Prateleira | Escopo | Decisão de Engenharia |
|---|---|---|
| **1. Contrato Externo (`/m/v1` v1.6)** | Eventos existentes em `contracts/m-v1/` + **4 eventos no journal** (`agent.dialog.opened`, `agent.dialog.resolved`, `agent.stalled`, `sysop.notify`) + **frames WS efêmeros** (`agent.pulse`, `presence` com `agent_id`, `read.synced`) + **6 correções de paridade da Onda 1**. | **JSON Schema estrito** seguindo `contracts/README.md`: `additionalProperties: false`, enums fechados e *nothing has two spellings* (anuláveis são `required` com `null`; opcionais omitidos nunca são `null`). |
| **2. Barramento Interno (`box.events`)** | Os **6 eventos de turno** + transições de workspace (`prepare`, `session`, `cwd`, `worktree`) publicados por observer ligado direto ao `herdr-core` via `busclient.Bus` persistente. | **Módulo enxuto** em `swarmbox_sysop` + `swarmbox-bus` (zero subprocesso por evento, independente do Web Studio). |
| **3. Efêmero / Streaming / Audit** | Streaming parcial (`goal.thinking`, `text.delta`), detalhes de auth/voice/infra e trilha forense (`audit/events.jsonl` com `require()` fail-closed). | **Sem barramento unificado pesado.** Permanecem nos seus canais leves atuais. |

> [!TIP]
> **Fronteira cognitiva do Brain**: o Brain (LLM) **nunca** recebe o stream bruto de eventos. Os daemons determinísticos consomem `box.events`; o Brain recebe apenas `box_state`, o objetivo/trigger que o acordou e fatos sob demanda via `read_agent_activity`.

### 5.3 Especificação Exata de Retrocompatibilidade `/m/v1` (v1.5 → v1.6)

`API_VERSION` em `box/container/web/herdr/routes-mobile.mjs` sobe de `"1.5"` para `"1.6"` apenas com mudanças aditivas, preservando `contracts_test.dart` e `models_test.dart`:

1. **`agent.pulse` é `ControlFrame` (NÃO evento do journal)**:
   - `mobile-journal.mjs` retém apenas `JOURNAL_KEEP = 2000` eventos e `event_socket.dart` exige `seq` denso (qualquer lacuna força reconexão e `reset: too_old`). Inserir pulsos de ≤ 1/s no journal expulsaria transições reais e causaria tempestades de `reset`.
   - Portanto, `agent.pulse` entra em `frame.schema.json` **sem `v` e sem `seq`**. Em `frame.dart`, `ControlFrame.isFrame()` verifica `!json.containsKey('v')`, fazendo apps v1.5 ignorarem o frame com segurança como `UnknownFrame`.
2. **Ativação real de `presence` (com `agent_id`) e sincronia de leitura (`read.synced`)**:
   - `frame.schema.json`: adicionar propriedade opcional `agent_id` em `presence` (omitida quando o usuário não está focado em uma aba; nunca `null`).
   - Adicionar `read.synced` (server → client: `{ "type": "read.synced", "seq": <int>, "agent_id"?: "<tab>" }`) + `seen_seq` e `seen_agents` em `snapshot.schema.json` para limpar imediatamente o ponto lilás e o contador `new` no celular quando o usuário lê uma aba no Web Studio.
   - Ligar `mobile-events.mjs` (que hoje descarta `presence` e `ack`) e `PairedLink` (`paired_link.dart`, que hoje não chama `EventSocket.presence()` nem `ack()`).
3. **Capabilities em `meta.schema.json` e `routes-mobile.mjs`**:
   - Além de `sysop`, `summaries` e `voice.box_stt` (já emitidos), v1.6 ativa `worktrees` e adiciona `agents.manage` (escopo já existente em `mobile-auth.mjs`), `dialogs`, `briefing` e `push.relay`.
4. **Campo `dialog` em `agent.schema.json`**:
   - Adiciona `dialog` como campo `required` com tipo `DialogDescriptor | null` (sempre `null` quando nenhum diálogo estiver aberto, alinhado aos demais campos anuláveis de `agent.schema.json` e à regra *nothing has two spellings* de `contracts/README.md`).

### 5.4 As 6 Correções Cirúrgicas da Onda 1 (Causa-Raiz Verificada)

| Bug Atual | Causa-Raiz no Código | Correção Exata |
|---|---|---|
| `goal.say` nunca dispara no Mobile | `sysop-store.mjs` grava `say` em `turn.notes` e mantém `turn.reply = ""` até o fim; `mobile-dto.mjs` descarta `notes`; `mobile-journal.mjs` só emite `goal.say` quando `g.reply` muda enquanto `running`. | Passar `notes` internamente ao `mobile-journal.mjs` (sem expor em `goal.schema.json`) e emitir `goal.say` a cada nova nota. |
| `client_id` sempre `null` | `goal-request.schema.json` (`additionalProperties: false`) e `mobile-commands.mjs` rejeitam `client_id`; `mobile-dto.mjs` fixa `null`. | Adicionar `client_id` opcional em `goal-request.schema.json`, persistir no `state.json` do goal e projetar em `mobile-dto.mjs` + `origin.client_id`. |
| `step.agent_id` sempre `null` | `sysop-store.mjs` descarta `c.args.tab` ao montar `actions[]`; `mobile-dto.mjs` fixa `null`. | Reter `tab` em `actions[]` e mapear via `tab(a.tab)` em `mobile-dto.mjs`. |
| `approval.action` sempre `"run"` | `sysop-store.mjs` omite `pending.kind`, fazendo `mobile-dto.mjs` cair no fallback `"run"`. | Incluir `kind` em `sysop-store.mjs` e propagar para `mobile-dto.mjs`. |
| `approval_id` não-atômico (TOCTOU) + `decided_by: null` | `mobile-commands.mjs` e `routes-system.mjs` chamam `swarmbox-sysop approve\|veto` sem ID; `actions.py` aprova o que estiver em `pending_action.json`; `mcpserver.py` usa `p{seq}` (repetido entre goals) e emite `call_id` em `events.py`. | Gerar `approval_id` globalmente único (`{goal_id}:p{seq}` ou `apr_<hex>`), gravar o mesmo ID em `pending_action.json` e `events.jsonl`, adicionar `--id <approval_id> --by <actor>` em `approve\|veto`, responder `409 approval_expired` se divergir e persistir resultado/`decided_by`. |
| `source: "ui"` cai em `"other"` | `sysop-store.mjs`, `routes-system.mjs` e `public/app/worktrees.js` emitem `source: "ui"`, ausente no enum de `goal.schema.json` e `SOURCES` de `mobile-dto.mjs`. | Adicionar `"ui"` ao enum de `goal.schema.json` e a `SOURCES` em `mobile-dto.mjs`. |

### 5.5 Desacoplamento do Barramento Interno (`box.events`) e `watch_automations`

- **Problema atual**: `session-hub.mjs` + `pins-store.mjs` são os únicos publicadores de `tab.events`, disparando um subprocesso `swarmbox-bus pub` por evento e só fazendo `refreshTerminals()` quando existe cliente Web Studio ou Mobile conectado.
- **Arquitetura alvo**: mover o observador `hc connect` (`events.subscribe`) para um daemon leve dedicado (ou tarefa residente no `swarmbox-sysop`) escrevendo no barramento via socket persistente `busclient.Bus` (**0 subprocessos por evento**). Assim, `AutoNamer`, `Summarizer`, `AutoContext` e `TriggerWatch` operam em modo *headless* mesmo sem navegador ou Web Studio aberto.
- **Automations (`automations.py` + `service.py`)**:
  - Corrigir o bug `blocked:reason` em `automations.py` (normalizar `state.split(":", 1)[0]`, alinhado com `policy.py`, para que `blocked:permission` case com `when="blocked"`).
  - Migrar triggers de estado e saída (`blocked`, `idle`, `working`, `done`, `gone`) para assinatura direta de `box.events` (eliminando o polling de `tabs.list_tabs()` a cada `3.0s`).
  - Manter explícito que triggers `when="text"` (regex sobre tela) continuam requerendo leitura de tela — otimizada para disparar em eventos de atividade ou em cadência reduzida apenas para abas que possuem triggers `text` ativos.

---

## 6. Resumos (N1–N5) e Motor de Atenção (`P0–P3`)

### 6.1 Hierarquia de Resumos

| Nível | Nome | Modelo / Custo | Gatilho & Entrega |
|---|---|---|---|
| **N1** | **Pulse** | 0 LLM (tempo real) | Alimentado por `agent.activity` via `ControlFrame` (ex.: `"Rodando pytest (12/14)"`). |
| **N2** | **Agent Summary** | `run_fast` | Emitido em `turn.ended`, `dialog.opened` ou `error`, usando Transcript L1 + `files_changed[]` (1–2 frases: *o que fez + resultado + próximo passo*). **Aposenta `watching.json` exclusivo do mobile**: gera para Web Studio e Mobile com dedup por hash e rate limits. O Web Studio já recebe `summaries` em `session-hub.mjs` e passa a exibi-los na sidebar sem alterar o layout. |
| **N3** | **Catch-up** | `run_fast` / determinístico | Ancorado em `last_seen_seq` persistido via `ack` / `read.synced` (não reseta ao fechar e reabrir o app). |
| **N4** | **Micro-Briefing** | `run_fast` | Preenche `sysop.sentence` (respeitando `maxLength: 160` de `sysop.schema.json`) com visão priorizada (bloqueios → concluídos → andamento → worktrees prontas), e expõe payload estruturado completo em `GET /m/v1/briefing`. |
| **N5** | **AutoContext** | `run_fast` (Landlock) | Digest incremental por commit (carry-forward), rodando sob o mesmo isolamento de `run_fast`. |

### 6.2 Motor de Atenção `P0–P3` (Zero Fadiga)

| Sev. | Gatilhos | Roteamento & Regras Anti-Fadiga |
|---|---|---|
| **P0 · Crítico** | `approval.pending` (`risk=high` / deadline), `sysop.crashloop`, `infra.disk.critical`, `sysop.notify(urgent)` | Push imediato se ausente (fura DND) + ação `Cancel` na Lock Screen + **auto-revogação** (`notification.revoked`) ao resolver em qualquer dispositivo. |
| **P1 · Atenção** | `question.pending`, `agent.dialog.opened`, `agent.stalled`, `turn.ended(error)`, `worktree.conflict` | **Janela de graça de 20s** (não bipa se destravar rápido); suprimido se houver cliente em `presence: foreground` focado naquele `agent_id`. |
| **P2 · Marco** | `turn.ended(done)` em tarefa longa (`> 2 min`), automação com achados, `sysop.notify(ok)` | **Coalescing de 15s** (agrupa múltiplos agentes concluídos em 1 único alerta); push configurável. |
| **P3 · Ambiental** | Tarefa curta (`< 2 min`), `autoname`, `autocontext`, `agent.activity` | Apenas UI ambiental; **nunca** gera som ou push. |

---

## 7. Comunicação Fluida, Controle Determinístico & Invariantes de Segurança

### 7.1 Separação Limpa: Web (`/api/*`) vs. Mobile (`/m/v1/*`)

`routes-mobile.mjs` e `mobile-events.mjs` bloqueiam todo tráfego de navegadores (`fromBrowser(req)` → `403 bad_origin`). Portanto:
- **Web Studio** opera exclusivamente via `/api/*` (já possui `/api/tabs`, `/api/pins/:id/wake`, `/api/worktrees/merge`, `/api/worktrees/resolve-conflict`, `/api/sysop/{approve,veto}`).
- **Mobile Nativo** deixa de enviar goals em prosa para operações estruturais e passa a chamar os endpoints determinísticos de `/m/v1/*` abaixo (sempre autenticados e assinados com `X-SB-Signature`).
- **Mesmo núcleo**: tanto `/api/*` quanto `/m/v1/*` delegam aos mesmos handlers internos (`worktree-ops.mjs`, `pins-store.mjs`, `hc-client.mjs`).

| Operação Determinística | Endpoint Mobile (`/m/v1`) | Scope + Assinatura | Escalação ao Brain |
|---|---|---|---|
| Abrir sessão / agente | `POST /m/v1/agents` | `agents.manage` + `X-SB-Signature` | Não |
| Fechar / renomear / interromper | `POST /m/v1/agents/{id}/{close,rename,interrupt}` | `agents.manage` (`close`/`rename`) ou `terminal.write` (`interrupt`) + `X-SB-Signature` | Não |
| Responder diálogo L2 | `POST /m/v1/agents/{id}/dialog/{option_id}` (body `{dialog_id}`) | `terminal.write` + `X-SB-Signature` + `step_up=1` (ou lease 30s) | Não (fallback: Lens cru) |
| Acordar sessão estacionada | `POST /m/v1/parked/{pin_id}/wake` | `agents.manage` + `X-SB-Signature` | Não |
| Merge / remover worktree | `POST /m/v1/worktrees/{id}/{merge,remove}` | `agents.manage` + `X-SB-Signature` (`remove` exige `step_up=1`) | Conflito de merge retorna `worktree.conflict` + 1 toque para `POST /m/v1/sysop/goals` (`source: "ui"`) |
| Reset do Brain / Config | `POST /m/v1/sysop/reset`, `PATCH /m/v1/sysop/config` | `goal` + `X-SB-Signature` | Não |

### 7.2 Voz Resiliente (Retry, Confiança e Barra Undo)

- **Retenção de áudio no Mobile**: corrigir `speak_controller.dart` (que hoje chama `_pcm.takeBytes()`, limpando o buffer antes da confirmação) para manter o WAV em memória até confirmação do servidor, permitindo *Retry* manual. Todo retry manual **deve** gerar uma nova `key` no header `X-SB-Signature` (pois `mobile-auth.mjs` retorna `409 idempotency_conflict` em reutilização de `key`).
- **Retrocompatibilidade + Modo Preview**:
  - `POST /m/v1/voice/audio` mantém o comportamento atual (`200 OK`, `voice-result.schema.json`, despacho direto) para clientes v1.5.
  - Em v1.6, `POST /m/v1/voice/transcribe` (ou `POST /m/v1/voice/audio?mode=transcribe`, respaldado por `mode=preview` em `swarmbox_voice` + extração de confiança de tokens no Whisper em `stt.py`) retorna `{ "text": "...", "confidence": 0.94, "risky_hint": false }` **sem publicar no barramento**.
  - **Fluxo UX**: alta confiança + `risky_hint: false` inicia barra **Undo 2s** e só depois envia `POST /m/v1/sysop/goals`; baixa confiança ou `risky_hint: true` preenche o campo do `SysopDock` para revisão humana.

### 7.3 Steering Universal & Barra de Fila no Web Studio

- Incluir `"agent"` em `INTERACTIVE` (`service.py`), permitindo steering de origens interativas de agentes.
- Entrega de steering respeita `BrainAdapter.supports_live_steer` (envio imediato no stdin quando suportado; fallback universal via `steer.jsonl` no próximo retorno de tool MCP).
- Corrigir `#sysop-queue-bar` no Web Studio expondo `queue` em `readSysopSnapshot` (`sysop-store.mjs`), hoje consumido por `public/app/sysop-chat.js:renderSysopQueue(sysop.queue)` mas omitido pelo snapshot (que só retorna `queue_len`).

### 7.4 Invariantes de Segurança (Checklist Auditável)

1. **`audit.require()` fail-closed em toda mutação**: todo endpoint determinístico que altera PTY ou Git (`dialog/{option_id}`, `close`, `merge`, `remove`, além de `mcpserver.py`) grava na trilha `audit/events.jsonl` via `require()` **antes** de executar; se o disco estiver cheio, a mutação é recusada.
2. **Validação atômica de `approval_id` e `dialog_id`**: nenhuma aprovação, veto ou resposta de diálogo age "no que estiver aberto agora"; o ID precisa casar atomicamente sob lock, retornando `409 approval_expired` / `409 dialog_expired` em divergência.
3. **Fronteira rígida do *Step-up Lease* (30s)**:
   - **Proibição absoluta**: o lease **nunca** se aplica a `approve.high` (`approval.pending` com `risk=high`). Ações destrutivas do Sysop exigem sempre `step_up=1` fresco.
   - **Escopo único**: restrito a `terminal.write` / `dialog/{option_id}` no par `(device_id, agent_id)`.
   - **Implementação**: mantido no servidor em `mobile-auth.mjs` (preservando intacta a regex `SIGNATURE_HEADER` de `X-SB-Signature`), invalidado imediatamente em `agent.dialog.resolved` ou revogação do dispositivo.
4. **Ação `Cancel` na Lock Screen sob TTL de 15 min**: como tokens de acesso expiram em 15 min (`mobile-auth.mjs`), o handler de background da ação `Cancel` em push `P0` deve (a) reautenticar silenciosamente via `/auth/challenge` + `/auth/token` usando a chave P-256 do Keychain/Keystore, ou (b) usar um token de revogação curto, de uso único e escopo estritamente `cancel` vinculado exclusivamente àquele `approval_id`.
5. **Isolamento de segredos**: `read_agent_activity` jamais relaxa `SECRET_DIRS`, valida `os.path.realpath()` e aplica `tabs.redact()` fail-closed + envelope nonce.

---

## 8. Cinco Casos Chave sob a Perspectiva dos Eventos

### Caso 1 — Turno Longo Concluído + Sincronia de Leitura (`M2` → `M1`)
*Contexto: o usuário pediu ao agente `auth-oauth` (Claude) para migrar o PKCE e saiu do computador.*

1. **`exec.agent.claude` → `agent.turn.started`** *(L0 · P3)*
   - `sysop.caretaker` (`AutoNamer`) verifica o título (já nomeado manualmente, ignora). UI (Web + Mobile) marca o card como `working`.
2. **`ObserverAdapter` → `agent.activity`** *(throttled ≤ 1/s · L1 · P3 · `ControlFrame` efêmero)*
   - Emite `kind: "edit", label: "Editando access_gate.dart"` e depois `kind: "test", label: "dart test (14/14)"`.
   - Alimenta o **Pulse (N1)** em tempo real sem tocar no journal `/m/v1`, com **0 tokens LLM, zero audit e zero push**.
3. **`ObserverAdapter` → `agent.turn.ended`** *(`outcome: "done"`, `duration_s: 195`, `files_changed: [access_gate.dart, access_gate_test.dart]` · P2)*
   - `sysop.narrator` (`Summarizer`, via `run_fast` sob Landlock) lê o último turno via Transcript L1 e emite **`agent.summary.updated`**: *"Refatorou PKCE S256 no AccessGate e 14/14 testes passaram. Pronto para merge."* (`attention: "review"`), exibido no Mobile **e** na sidebar do Web Studio.
   - Motor `P0–P3` identifica duração `> 2 min` (`P2`) e aguarda janela de **coalescing de 15s** antes de despachar push (agrupando se outro agente concluir junto).
4. **`human.web` → `read.synced` (`seq`, `agent_id: "t1"`)** *(M1 · A1 Silenciosa)*
   - Usuário volta ao Web Studio e abre a aba `auth-oauth`.
   - O gateway envia `read.synced` no WebSocket do Mobile (e atualiza `seen_seq`/`seen_agents` no snapshot): o ponto lilás e o badge `new` desaparecem no celular sem precisar reabrir o app.

---

### Caso 2 — Agente Bloqueado no Codex (`DialogDescriptor` L2) + 1 Gesto (`M2` → `M3`)
*Contexto: `codex-contracts` (`STATUS=none`, sem OSC 7501) terminou os schemas e pede permissão para `git push`.*

1. **`ObserverAdapter (Codex)` → `agent.dialog.opened`** *(L2 · P1)*
   - Sonda L0 + `parse_dialog()` detectam o prompt na TUI e publicam `DialogDescriptor`: `{ dialog_id: "dlg_t2_...", kind: "permission", detail: "git push origin feat/m-v1-4", risk: "medium", options: [allow_once, allow_session, deny], fallback: null }`.
2. **`sysop.guardian` + Motor `P0–P3`** *(Janela de graça de 20s)*
   - Card entra em `blocked` na sidebar do Web Studio e na `Inbox` do Mobile imediatamente.
   - Após 20s sem `presence: foreground` em `t2`, emite push `P1`.
3. **`human.mobile` → `POST /m/v1/agents/t2/dialog/allow_once`** *(M3 · A3 → A4)*
   - `LensDialog` renderiza `SbDecisionBlock` estruturado (`Hold to allow` / `Deny`, sem regex `1. Yes`).
   - Request assinado com `X-SB-Signature` + `step_up=1` + `{ "dialog_id": "dlg_t2_..." }`. O servidor valida `dialog_id` atomicamente, registra `audit.require()`, envia a tecla sob lock do `swarmbox-tabs`, confirma a transição e grava lease de 30s restrito a `(device_id, t2)`.
4. **`sysop.guardian` → `agent.dialog.resolved`** *(P3)*
   - Invalida o lease do diálogo resolvido, emite `notification.revoked` para limpar alertas nos outros dispositivos e o agente segue até `agent.turn.ended`.

---

### Caso 3 — Agente Travado (`Stalled`) Detectado sem LLM → Investigação pelo Brain (`M2` → `M3`)
*Contexto: `stripe-webhooks` rodou `pytest` e entrou em deadlock silencioso de SQLite.*

1. **`sysop.sentinel` → `agent.stalled`** *(Sonda 3 sinais · P1 · **0 tokens LLM**)*
   - A sonda de 30s confirma que por 10 min (`silent_for_s: 600`): (1) transcript L1 sem novo byte, (2) hash da tela `hc read --json` inalterado, (3) `/proc/<pid>/stat` sem progresso de CPU, e `foreground.name` não é editor/TUI interativa.
   - Emite `agent.stalled` (`last_activity: "pytest tests/webhooks/"`).
2. **Motor `P0–P3`**
   - Sinaliza o card no Web Studio e no Mobile; se ninguém estiver focado em `t3`, dispara alerta `P1` com ação rápida *"Pedir ao Sysop para investigar"*.
3. **`human.mobile` → `POST /m/v1/sysop/goals`** *(M3 · A4)*
   - Envia `{ "text": "Investiga por que stripe-webhooks travou", "agent_hint": "t3", "client_id": "019ad4f2-6c1e-7a3b-9f20-5b8e1c0d7a44" }` assinado com `X-SB-Signature`. O `client_id` (UUIDv7, `common.schema.json#/$defs/client_id`) correlaciona o turno otimista na UI.
4. **`sysop.brain` → `goal.step` + `goal.say` + `goal.ended`**
   - Brain chama `read_agent_activity("t3")` (L1, redigido) e `read_tab("t3")` (L3).
   - Emite `say` (projetado via `turn.notes` como **`goal.say`** ao vivo): *"O `pytest` está travado há 11 min em `test_invoice_paid_idempotent` esperando lock do SQLite."*
   - Abre `ask` (`question.pending`) com opções `[Interromper e rerodar | Apenas interromper | Deixar rodando]`.

---

### Caso 4 — Worktree: Merge Determinístico (0 LLM) vs. Conflito Escalado ao Brain (`M3` + `M5`)
*Contexto: existem duas worktrees pendentes — `feat/oauth-pkce` (limpa) e `feat/push-relay` (com conflito).*

1. **Caminho Limpo (`feat/oauth-pkce`) — Mobile**:
   - `human.mobile` toca em **Merge** → `POST /m/v1/worktrees/wt1/merge` (`agents.manage` + `X-SB-Signature`, *Bypass do Brain*).
   - `worktree-ops.mjs` grava `audit.require()`, executa merge limpo em ~250ms e emite `worktree.merged` + `worktree.removed`. **Zero tokens LLM**, funciona mesmo com o Sysop ocupado.
2. **Caminho com Conflito (`feat/push-relay`) — Web Studio**:
   - `human.web` clica em **Merge** → `POST /api/worktrees/merge` (rota do Web Studio; browsers nunca acessam `/m/v1/*`) chama o mesmo `worktree-ops.mjs`, detecta conflito em `mobile-events.mjs` sem sujar o repositório e emite `worktree.conflict`.
   - UI oferece 1 toque *"Resolver com Sysop"* → `POST /api/worktrees/resolve-conflict` cria goal com `source: "ui"` (agora válido em `goal.schema.json`).
   - `sysop.brain` (`Despachante`) delega a resolução a um agente no repositório, acompanha até `agent.turn.ended`, valida os testes e conclui em `goal.ended`.

---

### Caso 5 — Ação Destrutiva `P0` em Ausência + Auto-Revogação Cruzada (`M4` + `M6`)
*Contexto: o Brain tenta executar um comando destrutivo enquanto o celular está bloqueado e o Web Studio está aberto no desktop.*

```mermaid
sequenceDiagram
    participant Brain as sysop.brain
    participant Guard as sysop.guardian (Policy)
    participant Push as Push Dispatcher (P0-P3)
    participant Mob as Mobile (Lock Screen)
    participant Web as Web Studio

    Brain->>Guard: MCP call run("rm -rf tmp/test-db && ...")
    Guard->>Guard: Policy classifica risk=high + audit.require()
    Guard-->>Web: approval.pending (approval_id=apr_904, risk=high, 45s)
    Guard->>Push: P0 imediato (fura DND)
    Push-->>Mob: Push E2E na Lock Screen (com acao Cancelar)
    Web->>Guard: POST /api/sysop/veto (approval_id=apr_904, by=web)
    Guard->>Guard: Valida approval_id atomicamente + audit.require()
    Guard-->>Web: approval.resolved (cancelled, decided_by=web)
    Guard->>Push: Revogar apr_904
    Push-->>Mob: notification.revoked (Push silencioso limpa Lock Screen)
    Guard-->>Brain: tool result: denied by user
```

- Se o usuário tivesse tocado em **Cancelar** na Lock Screen antes do Web Studio, o app executaria o veto via reautenticação silenciosa P-256 (ou token `cancel`-only vinculado a `apr_904`), sem depender do TTL de 15 min do access token e sem nunca permitir `allow` na Lock Screen.
- **Resultado**: `approval_id` validado atomicamente (zero TOCTOU), zero lease para `approve.high`, e **zero notificação fantasma** sobrando no celular após resolução no Web Studio.

---

## 9. Roadmap Incremental em 4 Ondas

### Onda 1 — Confiabilidade & Correções Silenciosas
- **Escopo**:
  - Fallback de `typed_on_prompt()` em `mcpserver.py` quando `cursor == [0, 0]`.
  - Correção de `blocked:reason` (`.split(":", 1)[0]`) em `automations.py`.
  - Exposição de `queue` em `readSysopSnapshot` (`sysop-store.mjs`) para reativar `#sysop-queue-bar`.
  - As 6 correções de paridade `/m/v1` (§5.4): `goal.say` via `turn.notes`, `client_id`, `step.agent_id`, `approval.action`, `approval_id` globalmente único + atômico (`--id`/`--by` em `/api/sysop/*` e `/m/v1/approvals/:id`), e `source: "ui"`.
  - Inclusão de `"agent"` em `INTERACTIVE` (`service.py`).
- **Critérios de aceite**:
  - Teste unitário provando `409 approval_expired` quando `pending_action.json` muda entre leitura e `approve --id`.
  - `goal.say` chega em tempo real no Mobile durante goal ativo; `step.agent_id` e `approval.action` refletem valores reais; `contracts_test.dart` e `sh tests/run.sh commit` passam 100%.

### Onda 2 — Observabilidade, Adapters & Desacoplamento
- **Escopo**:
  - Extração de `BrainAdapter` (`brain.py`, `mcpserver.py`, `events.py`) e unificação de `run_fast` com Landlock + `RLIMIT_FSIZE` + `PR_SET_PDEATHSIG` + `real_program()` + política explícita de `brain_home`.
  - Extração de `ObserverAdapter` (6 eventos de turno, `<SB_RUN_DIR>/tabs/<tab>.session.json` via `swarmbox-statusline.sh`, vínculo Codex `/proc/<pid>/fd`, tool MCP `read_agent_activity` isolada de `SECRET_DIRS` com `tabs.redact()` fail-closed, `DialogDescriptor` L2 com fallback `raw_lens`, sonda de 3 sinais para `agent.stalled`).
  - Desacoplamento da publicação de `box.events` de `session-hub.mjs` para observer direto do `herdr-core` usando `busclient.Bus` persistente; triggers de estado/saída consumindo `box.events`.
  - Remoção do gate `watching.json` exclusivo do mobile; renderização de `AgentSummary` (N2) na sidebar do Web Studio.
  - Contrato `/m/v1` bumped para **v1.6** (`agent.pulse` como `ControlFrame`, `agent.dialog.{opened,resolved}`, `agent.stalled`, `dialog` em `agent.schema.json`, capability flags `worktrees`, `agents.manage`, `dialogs`).
- **Critérios de aceite**:
  - `AutoNamer`, `Summarizer` e triggers de estado funcionam em teste *headless* com Web Studio parado.
  - `read_agent_activity` rejeita symlinks externos e `SECRET_FILES`, e falha fechado se o redactor falhar.
  - `agent.pulse` a 1 Hz durante 5 min não incrementa `seq` do journal `/m/v1` e apps v1.5 continuam conectando sem erro.
  - Codex sem OSC emite `agent.dialog.opened` (ou fallback `raw_lens`) e `agent.stalled` sem falsos positivos em builds longos com saída ativa.

### Onda 3 — Controle Determinístico, Voz Resiliente & Persistência Mobile
- **Escopo**:
  - Endpoints determinísticos `/m/v1` (§7.1) delegando aos mesmos handlers de `/api/*`, com `audit.require()` fail-closed e validação atômica de `dialog_id`.
  - Step-up lease de 30s no servidor (`mobile-auth.mjs`) restrito a `(device_id, agent_id)` para `terminal.write` / `dialog/{option_id}` (nunca `approve.high`).
  - Voz resiliente: manter buffer WAV em `speak_controller.dart` (com nova `key` em `X-SB-Signature` no retry) + `POST /m/v1/voice/transcribe` (`mode=preview` em `swarmbox_voice` + confiança Whisper em `stt.py`) + barra Undo 2s / revisão no `SysopDock`.
  - Persistência local no Mobile para snapshot offline, `SeenSummaries`, `SummaryLog` e `SysopChatScreen._catchUp` (adicionar `drift` ao `mobile/app/pubspec.yaml`, garantindo compatibilidade com target Web caso `connect_web.dart` permaneça suportado).
- **Critérios de aceite**:
  - `+`, `Wake` e `Merge` limpo no Mobile executam em < 500ms com 0 chamadas ao Brain e registram entrada na trilha `audit`.
  - Teste de segurança garante que lease ativo de `dialog` **não** autoriza `POST /m/v1/approvals/:id` de risco alto (retorna `403 step_up_required`).
  - Reabrir o app Mobile offline exibe o último snapshot e o `Catch-up` intactos sem perder `SeenSummaries`.

### Onda 4 — Motor `P0–P3`, Push E2E & Briefing
- **Escopo**:
  - Ativação real de `presence` (com `agent_id`) e `read.synced` em `mobile-events.mjs` e `PairedLink` (`paired_link.dart`) + `seen_seq`/`seen_agents` em `snapshot.schema.json`.
  - Motor de atenção `P0–P3` com graça de 20s (`P1`), coalescing de 15s (`P2`), supressão por `presence` e auto-revogação (`notification.revoked`).
  - Push Relay E2E + ação `Cancel` na Lock Screen (com reauth silenciosa P-256 ou token `cancel`-only vinculado a `approval_id`).
  - `GET /m/v1/briefing` (N4 estruturado, alimentando também `sysop.sentence` ≤ 160 chars) e `sysop.notify`, ativando capabilities `briefing` e `push.relay`.
- **Critérios de aceite**:
  - Ler uma aba no Web Studio limpa o badge `new` no Mobile em < 2s via `read.synced`.
  - Diálogo que destrava em < 20s não dispara push `P1`; 3 agentes terminando em janela de 10s geram apenas 1 push `P2`.
  - Aprovar ou vetar um `P0` no Web Studio dispara `notification.revoked` limpando a Lock Screen do celular.
