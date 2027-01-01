// Every namespace of the Web Studio's words, by file: t('settings.title') reads settings.js. A new namespace is a file here and a
// line below (tests/fast/test_ui_i18n.py checks that each file is listed).
//
// pt-BR glossary (tests/fast/test_ui_i18n.py guards the box gender and a few English words):
// - box: feminine, "a box" ("da box", "na box", "pela box", "à box", "a box toda", "uma box nova"). SwarmBox, Sysop, Studio, Web Studio:
//   product names, never translated.
// - Kept in English, as pt-BR developers say them: worktree (a), branch (a), merge (o; "fazer merge", "Merge de {branch} em {base}
//   feito", never "mergeado"), commit (o; "fazer commit", never "commitar"), push, squash, diff, hook, token, prompt (the text an agent
//   gets; a confirmation is a "pedido"), preview (a; only the Previews panel, never "prévia"; a file opens in the viewer: "visualizador"), shell, stack, addon, build (o;
//   "fazer build"), checkout, workspace, container, sandbox, input/output and cache read/write/hit (the providers' price names).
// - Translated: tab → aba; Settings → Configurações; rebuild → reconstrução ("Reconstruir"); release image → imagem publicada; engine →
//   motor; runtime → ambiente; web gateway → terminal web; scrollback buffer → histórico de rolagem; launcher → agente; toast/popover →
//   aviso; card → cartão; offline/online → fora do ar/no ar; check → verificação; settled (a session parked by somebody) → resolvida; interrupted (by a restart) → interrompida; placeholders such as <port> → <porta>.
// - A path into Settings uses "›": "Configurações › Sysop".
import auth from './auth.js';
import browser from './browser.js';
import chat from './chat.js';
import chrome from './chrome.js';
import common from './common.js';
import errors from './errors.js';
import lost from './lost.js';
import newagent from './newagent.js';
import page from './page.js';
import palette from './palette.js';
import preview from './preview.js';
import previews from './previews.js';
import settings from './settings.js';
import sysop from './sysop.js';
import tabs from './tabs.js';
import terminal from './terminal.js';
import themes from './themes.js';
import tour from './tour.js';
import usage from './usage.js';
import viewer from './viewer.js';
import voice from './voice.js';
import worktrees from './worktrees.js';

export default { auth, browser, chat, chrome, common, errors, lost, newagent, page, palette, preview, previews, settings, sysop, tabs, terminal, themes, tour, usage, viewer, voice, worktrees };
