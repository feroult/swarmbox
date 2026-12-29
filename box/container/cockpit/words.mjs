// The Terminal Cockpit's words, in the box's two languages.
//
// The language is the setting `language.people` of the box. `auto` there means "each device its own", and a terminal's own language is its locale:
// LC_ALL, else LC_MESSAGES, else LANG; pt* gives pt-BR, anything else en-US.
// pt-BR follows the Studio's glossary (studio/app/i18n/index.js): "a box", aba, Configurações; shell, prompt and worktree stay in English.
//
// t('key', { name: 'x' }) fills {name}; a key missing from pt-BR falls back to en-US, and one missing from both is shown as itself.

export const TABLES = {
  'en-US': {
    // the "Connecting…" frame, the disconnect bar, the too-small frame
    'pane.connecting': 'Connecting to the terminals…',
    'pane.reconnecting': 'Reconnecting to the terminals…',
    'pane.no_answer': 'The box does not answer. Ctrl+A d leaves; swarmbox doctor, on the host, says why.',
    'tiny.full': 'Terminal too small: needs {need}, now {now}',
    'tiny.short': 'Needs {need}, now {now}',

    // top bar and sidebar
    'top.bot': '{BOT}',
    'side.terminals': 'TERMINALS',
    'side.new_tab': '+ New tab',
    'side.working': 'working…',

    // a tab's state, as the top bar shows it
    'status.working': 'working',
    'status.blocked': 'blocked',
    'status.error': 'error',
    'status.done': 'done',
    'status.idle': 'idle',
    'status.idle_bg': 'idle ⟳{n}',
    'status.shell': 'shell',

    // the bot's state pill
    'pill.working': 'WORKING',
    'pill.queued': 'QUEUED',
    'pill.allow': 'ALLOW?',
    'pill.sending': 'SENDING',
    'pill.done': 'DONE',
    'pill.failed': 'FAILED',
    'pill.stopped': 'STOPPED',
    'pill.idle': 'IDLE',
    'pill.off': 'OFF',

    // footer
    'foot.prefix_mode': 'Ctrl+A',
    'foot.goal_mode': '{BOT} GOAL',
    'foot.goal_hints': 'Enter send · Esc back to the terminal · ←/→ move · Ctrl+U clear',
    'foot.scroll': 'History +{n} lines · Shift+PgUp/PgDn or the wheel · any key goes back to live',
    'foot.prefix': 'prefix',

    // the key table's labels: a short one for the footer, a long one for the help
    'key.switch': 'Switch to tab 1–9',
    'key.switch_short': 'tab',
    'key.cycle': 'Next / previous tab',
    'key.cycle_short': 'next/prev',
    'key.shell': 'New shell tab',
    'key.shell_short': 'shell',
    'key.agent': 'New agent tab',
    'key.agent_short': 'agent',
    'key.close': 'Close the active tab',
    'key.close_short': 'close',
    'key.sidebar': 'Show or hide the tab list',
    'key.sidebar_short': 'tabs',
    'key.panel': 'Show or hide the {bot} panel',
    'key.panel_short': 'bot',
    'key.goal': 'Ask {bot} (goal box)',
    'key.goal_short': 'goal',
    'key.allow': 'Allow what {bot} waits on',
    'key.allow_short': 'allow',
    'key.veto': 'Veto (or deny) what is waiting',
    'key.veto_short': 'veto',
    'key.stop': "Stop the running goal of {bot}",
    'key.stop_short': 'stop',
    'key.theme': 'Next theme (shared with the Studio)',
    'key.theme_short': 'theme',
    'key.literal': 'Send Ctrl+A to the program',
    'key.literal_short': 'send ^A',
    'key.help': 'This help',
    'key.help_short': 'help',
    'key.detach': 'Detach (the terminals keep running)',
    'key.detach_short': 'detach',
    'key.scroll': 'Scroll the terminal history',
    'key.scroll_short': 'scroll',
    'key.alt_note': "Alt+B, Alt+T and Alt+N are the cockpit's, so bash's word keys never get them; bash reads Esc then the letter as the same key.",

    // help overlay
    'help.title': 'SwarmBox Terminal Cockpit · keys',
    'help.close': 'Any key closes this help',
    'help.more': '… {n} more: make the terminal taller',

    // the bot's panel
    'panel.title': '{BOT}',
    'panel.allow_q': 'ALLOW?',
    'panel.sending': 'SENDING',
    'panel.secs': '{n}s',
    'panel.pending_fallback': 'an action',
    'panel.blocked': 'BLOCKED · {name}',
    'panel.blocked_fallback': 'It waits for an answer.',
    'panel.allow': 'Allow',
    'panel.veto': 'Veto',
    'panel.deny': 'Deny',
    'panel.offline': '{bot} is not running.',
    'panel.offline_install': 'Install it with:',
    'panel.ready': 'Ready for goals.',
    'panel.ready_hint': 'Press {keys} to ask {bot} to work on the active tab or hand it to your agent.',
    'goal.label_focus': 'Goal',
    'goal.label': 'Ask {bot}',
    'goal.placeholder': 'Type a goal…',
    'goal.hint_focus': '↵ send · Esc',

    // toasts
    'toast.open_url': 'Open {url} (copied · Cmd/Ctrl+click)',
    'toast.open_file': 'A file for you: {url} (its path was copied)',
    'toast.opened': 'Opened {name}',
    'toast.closed': 'Closed {name}',
    'toast.last_tab': 'This is the last tab: Ctrl+A d detaches instead',
    'toast.theme': 'Theme: {name}',
    'toast.goal_sending': 'Sending the goal to {bot}…',
    'toast.goal_queued': 'Goal queued for {bot}',
    'toast.allowed': 'Allowed {name}',
    'toast.denied': 'Denied {name}',
    'toast.bot_approve': '{bot}: allowed',
    'toast.bot_veto': '{bot}: vetoed, it will not be sent',
    'toast.bot_stop': '{bot}: stop taken',
    'toast.reconnected': 'Reconnected to the terminals',
    'toast.refused': 'Not sent: the terminals are reconnecting. Type again once they are back.',

    // failures: what happened, then what to do
    'fail.attach': 'Could not show this tab.',
    'fail.shell': 'Could not open a shell.',
    'fail.new_tab': 'Could not open the new tab.',
    'fail.close': 'Could not close the tab.',
    'fail.goal': 'The goal was not sent.',
    'fail.answer': 'It was not answered.',
    'fail.bot': '{bot} did not take it.',
    'cause.daemon': 'The terminals are not reachable; the cockpit is reconnecting, try again in a moment.',
    'cause.tab_gone': 'That tab is gone; pick another one in the tab list.',
    'cause.no_keys': 'This agent does not say how it is answered: answer in its terminal.',
    'cause.bot_missing': '{bot} is not installed; swarmbox addon list says what is.',
    'cause.bot_down': '{bot} is not running now; try again in a moment.',
    'cause.nothing_waiting': 'Nothing is waiting for a decision.',
    'cause.expired': 'That action is no longer waiting.',
    'cause.timeout': 'It did not answer in time; try again.',
    'cause.unknown': 'Error: {tail}',
  },

  'pt-BR': {
    'pane.connecting': 'Conectando aos terminais…',
    'pane.reconnecting': 'Reconectando aos terminais…',
    'pane.no_answer': 'A box não responde. Ctrl+A d sai; swarmbox doctor, no host, diz por quê.',
    'tiny.full': 'Terminal pequeno demais: precisa de {need}, tem {now}',
    'tiny.short': 'Precisa de {need}, tem {now}',

    'top.bot': '{BOT}',
    'side.terminals': 'TERMINAIS',
    'side.new_tab': '+ Nova aba',
    'side.working': 'trabalhando…',

    'status.working': 'trabalhando',
    'status.blocked': 'bloqueada',
    'status.error': 'erro',
    'status.done': 'pronta',
    'status.idle': 'ociosa',
    'status.idle_bg': 'ociosa ⟳{n}',
    'status.shell': 'shell',

    'pill.working': 'TRABALHANDO',
    'pill.queued': 'NA FILA',
    'pill.allow': 'PERMITIR?',
    'pill.sending': 'ENVIANDO',
    'pill.done': 'PRONTO',
    'pill.failed': 'FALHOU',
    'pill.stopped': 'PARADO',
    'pill.idle': 'OCIOSO',
    'pill.off': 'DESLIGADO',

    'foot.prefix_mode': 'Ctrl+A',
    'foot.goal_mode': 'OBJETIVO: {BOT}',
    'foot.goal_hints': 'Enter envia · Esc volta ao terminal · ←/→ move · Ctrl+U limpa',
    'foot.scroll': 'Histórico +{n} linhas · Shift+PgUp/PgDn ou a roda · qualquer tecla volta ao vivo',
    'foot.prefix': 'prefixo',

    'key.switch': 'Ir para a aba 1–9',
    'key.switch_short': 'aba',
    'key.cycle': 'Aba seguinte / anterior',
    'key.cycle_short': 'seg/ant',
    'key.shell': 'Nova aba de shell',
    'key.shell_short': 'shell',
    'key.agent': 'Nova aba de agente',
    'key.agent_short': 'agente',
    'key.close': 'Fechar a aba ativa',
    'key.close_short': 'fechar',
    'key.sidebar': 'Mostrar ou esconder a lista de abas',
    'key.sidebar_short': 'abas',
    'key.panel': 'Mostrar ou esconder o painel de {bot}',
    'key.panel_short': 'bot',
    'key.goal': 'Pedir a {bot} (caixa de objetivo)',
    'key.goal_short': 'objetivo',
    'key.allow': 'Permitir o que {bot} espera',
    'key.allow_short': 'permitir',
    'key.veto': 'Vetar (ou negar) o que espera',
    'key.veto_short': 'vetar',
    'key.stop': 'Parar o objetivo em andamento de {bot}',
    'key.stop_short': 'parar',
    'key.theme': 'Próximo tema (o mesmo do Studio)',
    'key.theme_short': 'tema',
    'key.literal': 'Enviar Ctrl+A ao programa',
    'key.literal_short': 'envia ^A',
    'key.help': 'Esta ajuda',
    'key.help_short': 'ajuda',
    'key.detach': 'Desanexar (os terminais seguem rodando)',
    'key.detach_short': 'sair',
    'key.scroll': 'Rolar o histórico do terminal',
    'key.scroll_short': 'rolar',
    'key.alt_note': 'Alt+B, Alt+T e Alt+N são do cockpit, então as teclas de palavra do bash não os recebem; o bash lê Esc e depois a letra como a mesma tecla.',

    'help.title': 'SwarmBox Terminal Cockpit · teclas',
    'help.close': 'Qualquer tecla fecha esta ajuda',
    'help.more': '… mais {n}: aumente a altura do terminal',

    'panel.title': '{BOT}',
    'panel.allow_q': 'PERMITIR?',
    'panel.sending': 'ENVIANDO',
    'panel.secs': '{n}s',
    'panel.pending_fallback': 'uma ação',
    'panel.blocked': 'BLOQUEADA · {name}',
    'panel.blocked_fallback': 'Está esperando uma resposta.',
    'panel.allow': 'Permitir',
    'panel.veto': 'Vetar',
    'panel.deny': 'Negar',
    'panel.offline': '{bot} não está rodando.',
    'panel.offline_install': 'Instale com:',
    'panel.ready': 'Pronto para objetivos.',
    'panel.ready_hint': 'Tecle {keys} para pedir a {bot} que trabalhe na aba ativa ou passe ao seu agente.',
    'goal.label_focus': 'Objetivo',
    'goal.label': 'Pedir a {bot}',
    'goal.placeholder': 'Digite um objetivo…',
    'goal.hint_focus': '↵ envia · Esc',

    'toast.open_url': 'Abrir {url} (copiado · Cmd/Ctrl+clique)',
    'toast.open_file': 'Um arquivo para você: {url} (caminho copiado)',
    'toast.opened': '{name} aberta',
    'toast.closed': '{name} fechada',
    'toast.last_tab': 'Esta é a última aba: Ctrl+A d desanexa',
    'toast.theme': 'Tema: {name}',
    'toast.goal_sending': 'Enviando o objetivo a {bot}…',
    'toast.goal_queued': 'Objetivo na fila de {bot}',
    'toast.allowed': '{name} permitida',
    'toast.denied': '{name} negada',
    'toast.bot_approve': '{bot}: permitido',
    'toast.bot_veto': '{bot}: vetado, não será enviado',
    'toast.bot_stop': '{bot}: parada recebida',
    'toast.reconnected': 'Reconectado aos terminais',
    'toast.refused': 'Não enviado: os terminais estão reconectando. Digite de novo quando voltarem.',

    'fail.attach': 'Não deu para mostrar esta aba.',
    'fail.shell': 'Não deu para abrir um shell.',
    'fail.new_tab': 'Não deu para abrir a nova aba.',
    'fail.close': 'Não deu para fechar a aba.',
    'fail.answer': 'Não foi respondida.',
    'fail.goal': 'O objetivo não foi enviado.',
    'fail.bot': '{bot} não aceitou.',
    'cause.daemon': 'Os terminais não respondem; o cockpit está reconectando, tente de novo em instantes.',
    'cause.tab_gone': 'Essa aba não existe mais; escolha outra na lista de abas.',
    'cause.no_keys': 'Este agente não diz como ser respondido: responda no terminal dele.',
    'cause.bot_missing': '{bot} não está instalado; o swarmbox addon list diz o que está.',
    'cause.bot_down': '{bot} não está rodando agora; tente de novo em instantes.',
    'cause.nothing_waiting': 'Nada está esperando uma decisão.',
    'cause.expired': 'Essa ação não está mais esperando.',
    'cause.timeout': 'Não respondeu a tempo; tente de novo.',
    'cause.unknown': 'Erro: {tail}',
  },
};

export const LOCALES = Object.keys(TABLES);

/** `chosen`: the language of the box for people; `auto`, or one there is no table of, is that of the terminal. */
export function resolveLocale(chosen = 'auto', env = process.env) {
  if (LOCALES.includes(chosen)) return chosen;
  return /^pt/i.test(env.LC_ALL || env.LC_MESSAGES || env.LANG || '') ? 'pt-BR' : 'en-US';
}

let current = resolveLocale();

export function getLocale() {
  return current;
}

export function setLocale(locale) {
  current = LOCALES.includes(locale) ? locale : 'en-US';
  return current;
}

// The keys asked for that no table has (shown as themselves): the tests render every state and expect this empty.
export const missingKeys = new Set();

// The name of the bot of the panel: every text says it as {bot}, a title as {BOT}.
let bot = 'Bot';
export function setBotName(name) { bot = name || 'Bot'; }

export function t(key, vars = null) {
  const table = TABLES[current] || TABLES['en-US'];
  if (!(key in TABLES['en-US'])) missingKeys.add(key);
  let s = table[key] ?? TABLES['en-US'][key] ?? key;
  const all = { bot, BOT: bot.toUpperCase(), ...vars };
  s = s.replace(/\{(\w+)\}/g, (m, k) => (all[k] !== undefined && all[k] !== null ? String(all[k]) : m));
  return s;
}

// The bot's state as its pill says it.
const PILL_KEYS = {
  working: 'pill.working',
  queued: 'pill.queued',
  'allow?': 'pill.allow',
  sending: 'pill.sending',
  done: 'pill.done',
  failed: 'pill.failed',
  stopped: 'pill.stopped',
  idle: 'pill.idle',
};

export function botPill(state) {
  return t(PILL_KEYS[state] || 'pill.off');
}

// A tab's state word (statusMeta's label, by its state): a blocked tab's own kind word, sent by the program, stays as it is.
export function statusWord(term, meta) {
  const st = term && term.status && typeof term.status === 'object' ? term.status.state : null;
  if (st === 'working') return t('status.working');
  if (st === 'blocked') return term.status.kind ? String(term.status.kind) : t('status.blocked');
  if (st === 'error') return t('status.error');
  if (st === 'done') return t('status.done');
  if (meta && meta.background) return t('status.idle_bg', { n: meta.background });
  if (st === 'idle') return t('status.idle');
  return t('status.shell');
}
