// The Web Studio's global keyboard shortcuts, in one table: app.js matches the Alt keys with it (matchShortcut), Settings › System
// draws its cheat sheet from it, the status bar its hint, and the catalogs' tooltips name the keys through its {keys_<id>}
// placeholders (i18n.js fills them). On a Mac the keys read ⌥ ⇧ ⌘ ("⌥U", "⌘K"), elsewhere "Alt+U", "Ctrl+K".
//
// No imports: i18n.js reads this module before anything is translated.

// A key chord is a list of tokens: Mod (⌘ on a Mac, Ctrl elsewhere), Alt, Shift, then the key as it is printed. `keys` lists the
// chords that do the same thing; `match` says which Alt keys app.js turns into the shortcut (by KeyboardEvent.code, or by the
// lower-cased key); `shift: true` needs Shift, a match without it takes either. `hint` is the word of the status bar, in its order.
// `shell: true`: in a terminal the shell keeps the chord (Alt+B is readline's word back), so it is the Studio's only elsewhere. Every
// Alt chord the table doesn't match reaches the shell too. A row with no `match` only tells a key that another module handles (the
// tab rows, the terminal's clipboard, the goal box, the file viewer): the cheat sheet is the one list of every key.
export const SHORTCUTS = [
  { id: 'palette', group: 'tabs', label: 'settings.kbd_palette', hint: 'page.shortcuts_palette', keys: [['Mod', 'K'], ['Alt', 'K']],
    match: [{ code: ['KeyK'], key: ['k'], result: { action: 'palette' } }] },
  { id: 'new_agent', group: 'tabs', label: 'settings.kbd_new_agent', hint: 'page.shortcuts_agent', keys: [['Alt', 'A']],
    match: [{ code: ['KeyA'], key: ['a'], result: { action: 'new-agent' } }] },
  { id: 'new_shell', group: 'tabs', label: 'settings.kbd_new_terminal', hint: 'page.shortcuts_shell', keys: [['Alt', 'N']],
    match: [{ code: ['KeyN'], key: ['n'], result: { action: 'new-shell' } }] },
  { id: 'tab', group: 'tabs', label: 'settings.kbd_switch_tab', hint: 'page.shortcuts_tabs', keys: [['Alt', '1..9']], match: [] },
  { id: 'rename', group: 'tabs', label: 'settings.kbd_rename_tab', hint: 'page.shortcuts_rename', keys: [['Alt', 'R']],
    match: [{ code: ['KeyR'], key: ['r'], result: { action: 'rename' } }] },
  { id: 'attention', group: 'tabs', label: 'tabs.kbd_attention', keys: [['Alt', 'J']],
    match: [{ code: ['KeyJ'], key: ['j'], result: { action: 'attention' } }] },
  { id: 'wake', group: 'tabs', label: 'tabs.kbd_wake', keys: [['Alt', 'W']],
    match: [{ code: ['KeyW'], key: ['w'], result: { action: 'wake' } }] },
  { id: 'row_move', group: 'tabs', label: 'tabs.kbd_row_move', keys: [['↑ / ↓']], match: [] },
  { id: 'card_fold', group: 'tabs', label: 'tabs.kbd_card_fold', keys: [['← / →']], match: [] },
  { id: 'card_reorder', group: 'tabs', label: 'tabs.kbd_card_reorder', keys: [['Alt', '↑ / ↓']], match: [] },
  { id: 'card_reorder_edge', group: 'tabs', label: 'tabs.kbd_card_reorder_edge', keys: [['Alt', 'Shift', '↑ / ↓']], match: [] },
  { id: 'groups_fold', group: 'tabs', label: 'tabs.kbd_groups_fold', keys: [['Alt', '[ / ]']], match: [] },
  { id: 'layout_undo', group: 'tabs', label: 'tabs.kbd_layout_undo', keys: [['Mod', 'Z']], match: [] },
  { id: 'row_close', group: 'tabs', label: 'tabs.kbd_row_close', keys: [['Del']], match: [] },
  { id: 'sidebar', group: 'panels', label: 'settings.kbd_sidebar', hint: 'page.shortcuts_sidebar', keys: [['Alt', 'B']], shell: true,
    match: [{ code: ['KeyB'], key: ['b'], result: { action: 'sidebar' } }] },
  { id: 'usage', group: 'panels', label: 'settings.kbd_usage', hint: 'page.shortcuts_usage', keys: [['Alt', 'U']],
    match: [{ code: ['KeyU'], key: ['u'], result: { action: 'panel', name: 'usage' } }] },
  { id: 'previews', group: 'panels', label: 'settings.kbd_previews', hint: 'page.shortcuts_previews', keys: [['Alt', 'P']],
    match: [{ code: ['KeyP'], key: ['p'], result: { action: 'panel', name: 'previews' } }] },
  { id: 'prompts', group: 'view', label: 'terminal.kbd_prompts', keys: [['Alt', 'H']],
    match: [{ code: ['KeyH'], key: ['h'], result: { action: 'prompts' } }] },
  { id: 'files', group: 'panels', label: 'page.files_here', keys: [['Alt', 'E']],
    match: [{ code: ['KeyE'], key: ['e'], result: { action: 'files' } }] },
  { id: 'under', group: 'panels', label: 'page.under', keys: [['Alt', 'I']],
    match: [{ code: ['KeyI'], key: ['i'], result: { action: 'under' } }] },
  { id: 'settings', group: 'panels', label: 'settings.kbd_settings', hint: 'page.shortcuts_settings', keys: [['Alt', ',']],
    match: [{ code: ['Comma'], key: [','], result: { action: 'settings' } }] },
  { id: 'sysop_focus', group: 'sysop', label: 'settings.kbd_sysop_focus', keys: [['Alt', 'Shift', 'S']],
    match: [{ code: ['KeyS'], key: ['s'], shift: true, result: { action: 'sysop-focus' } }] },
  { id: 'sysop', group: 'sysop', label: 'settings.kbd_sysop', keys: [['Alt', 'S']],
    match: [{ code: ['KeyS'], key: ['s'], result: { action: 'sysop' } }] },
  { id: 'sysop_now', group: 'sysop', label: 'settings.kbd_sysop_now', keys: [['Alt', 'M']],
    match: [{ code: ['KeyM'], key: ['m'], result: { action: 'sysop-now' } }] },
  { id: 'goal', group: 'sysop', label: 'settings.kbd_goal', keys: [['Alt', 'G']],
    match: [{ code: ['KeyG'], key: ['g'], result: { action: 'goal' } }] },
  { id: 'goal_escape', group: 'sysop', label: 'tabs.kbd_goal_escape', keys: [['Esc']], match: [] },
  { id: 'theme', group: 'view', label: 'settings.kbd_theme', keys: [['Alt', 'T']],
    match: [{ code: ['KeyT'], key: ['t'], result: { action: 'theme' } }] },
  { id: 'font', group: 'view', label: 'settings.kbd_font', keys: [['Alt', '- / = / 0']],
    match: [
      { code: ['Equal', 'NumpadAdd'], key: ['=', '+'], result: { action: 'font', delta: 1 } },
      { code: ['Minus', 'NumpadSubtract'], key: ['-', '_'], result: { action: 'font', delta: -1 } },
      { code: ['Digit0', 'Numpad0'], key: ['0'], result: { action: 'font', delta: 0 } },
    ] },
  { id: 'copy', group: 'terminal', label: 'terminal.kbd_copy', keys: [['Mod', 'C'], ['Mod', 'Shift', 'C']], match: [] },
  { id: 'paste', group: 'terminal', label: 'terminal.kbd_paste', keys: [['Mod', 'V']], match: [] },
  { id: 'paste_image', group: 'terminal', label: 'terminal.kbd_paste_image', keys: [['Mod', 'Shift', 'V']], match: [] },
  { id: 'shell_alt', group: 'terminal', label: 'terminal.kbd_shell_alt', keys: [['Alt', 'B'], ['Alt', 'F']], match: [] },
  { id: 'viewer_refresh', group: 'viewer', label: 'terminal.kbd_viewer_refresh', keys: [['R']], match: [] },
  { id: 'viewer_fullscreen', group: 'viewer', label: 'terminal.kbd_viewer_fullscreen', keys: [['F']], match: [] },
  { id: 'viewer_images', group: 'viewer', label: 'terminal.kbd_viewer_images', keys: [['← / →']], match: [] },
];

// The cheat sheet's sections, in order, with their titles.
export const SHORTCUT_GROUPS = [
  ['tabs', 'settings.kbd_group_tabs'],
  ['panels', 'settings.kbd_group_panels'],
  ['sysop', 'settings.kbd_group_sysop'],
  ['view', 'settings.kbd_group_view'],
  ['terminal', 'terminal.kbd_group'],
  ['viewer', 'terminal.kbd_group_viewer'],
];

// Alt+1..9 picks a tab by its place: a digit of the main row, of the keypad, or (a layout without codes) the key itself.
function matchTab(code, key) {
  const m = /^(?:Digit|Numpad)([1-9])$/.exec(code);
  if (m) return { action: 'tab', idx: Number(m[1]) - 1 };
  if (key >= '1' && key <= '9') return { action: 'tab', idx: Number(key) - 1 };
  return null;
}

// The terminal's own text box (xterm.js): a keydown there goes to the shell unless the Studio takes it.
function inTerminal(target) {
  return Boolean(target && target.classList && target.classList.contains('xterm-helper-textarea'));
}

// An Alt shortcut's action ({ action, ...its argument }) for a keydown, or null. Ctrl or Meta with it is not one, and neither is a
// `shell` chord typed in a terminal.
export function matchShortcut(e) {
  if (!e || !e.altKey || e.ctrlKey || e.metaKey) return null;
  const shellKeeps = inTerminal(e.target);
  const code = e.code || '';
  const key = String(e.key || '').toLowerCase();
  const tab = matchTab(code, key);
  if (tab) return tab;
  // the chords that need Shift first, so Alt+Shift+S is not taken by Alt+S
  for (const wantShift of [true, false]) {
    if (wantShift && !e.shiftKey) continue;
    for (const s of SHORTCUTS) {
      if (s.shell && shellKeeps) continue;
      for (const m of s.match) {
        if (Boolean(m.shift) !== wantShift) continue;
        if (m.code.includes(code) || m.key.includes(key)) return { ...m.result };
      }
    }
  }
  return null;
}

// A Mac (or an iPad with a keyboard) prints ⌥ ⇧ ⌘ and no "+".
export function isMacPlatform(nav = typeof navigator !== 'undefined' ? navigator : null) {
  if (!nav) return false;
  const p = (nav.userAgentData && nav.userAgentData.platform) || nav.platform || '';
  return /mac|iphone|ipad|ipod/i.test(p);
}

const MAC_TOKENS = { Mod: '⌘', Alt: '⌥', Shift: '⇧', Ctrl: '⌃', Del: '⌦', Esc: '⎋' };
const OTHER_TOKENS = { Mod: 'Ctrl', Alt: 'Alt', Shift: 'Shift', Ctrl: 'Ctrl', Del: 'Delete', Esc: 'Esc' };

export function formatChord(chord, mac = isMacPlatform()) {
  if (mac) return chord.map((k) => MAC_TOKENS[k] || k).join('');
  return chord.map((k) => OTHER_TOKENS[k] || k).join('+');
}

// "Ctrl+K · Alt+K": every chord of a shortcut, by its id.
export function formatShortcut(id, mac = isMacPlatform()) {
  const s = SHORTCUTS.find((x) => x.id === id);
  return s ? s.keys.map((c) => formatChord(c, mac)).join(' · ') : '';
}

// The {keys_<id>} placeholders of the catalogs: "Collapse sidebar ({keys_sidebar})".
// The font size's three keys one by one: {keys_font_smaller}, {keys_font_larger}, {keys_font_reset}.
const FONT_CHORDS = { font_smaller: ['Alt', '-'], font_larger: ['Alt', '='], font_reset: ['Alt', '0'] };

export function shortcutVars(mac = isMacPlatform()) {
  const out = {};
  for (const s of SHORTCUTS) out[`keys_${s.id}`] = formatShortcut(s.id, mac);
  for (const [name, chord] of Object.entries(FONT_CHORDS)) out[`keys_${name}`] = formatChord(chord, mac);
  return out;
}
