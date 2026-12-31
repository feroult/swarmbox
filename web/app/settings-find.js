// The search of Settings: the settings that have a row of their own, by section, and the words that find each. A section is found by its
// name and by what it holds; choosing a setting opens its section at its row (settings.js).

import { t } from './i18n.js';
import { SHORTCUTS } from './shortcuts.js';

// section -> [its title's key, the key of what it does]
export const FINDABLE = {
  appearance: [
    ['settings.ui_size_title', 'settings.ui_size_desc'],
    ['settings.font_size_title', 'settings.font_size_desc'],
    ['settings.line_height_title', 'settings.line_height_desc'],
    ['settings.cursor_style_title', 'settings.cursor_style_desc'],
    ['settings.cursor_blink_title', 'settings.cursor_blink_desc'],
    ['settings.scrollback_title', 'settings.scrollback_desc'],
    ['settings.tour_title', 'settings.tour_desc'],
    ['settings.reset_appearance', 'settings.reset_appearance_desc'],
  ],
  box: [
    ['settings.restore_sessions_title', 'settings.restore_sessions_desc'],
    ['settings.fold_idle_title', 'settings.fold_idle_desc'],
    ['settings.language_ui_title', 'settings.language_ui_desc'],
    ['settings.language_agent_title', 'settings.language_agent_desc'],
    ['settings.worktree_collision_title', 'settings.worktree_collision_desc'],
    ['settings.worktree_env_title', 'settings.worktree_env_desc'],
    ['settings.field_box_agent_title', 'settings.field_box_agent_desc'],
    ['settings.field_box_yolo_title', 'settings.field_box_yolo_desc'],
    ['settings.field_box_chat_title', 'settings.field_box_chat_desc'],
    ['settings.field_box_tz_title', 'settings.field_box_tz_desc'],
    ['settings.field_box_with_title', 'settings.field_box_with_desc'],
    ['settings.field_box_web_title', 'settings.field_box_web_desc'],
    ['settings.field_box_web_port_title', 'settings.field_box_web_port_desc'],
    ['settings.field_box_hostname_title', 'settings.field_box_hostname_desc'],
  ],
  browser: [
    ['settings.browser_mode_isolated', 'settings.browser_mode_isolated_desc'],
    ['settings.browser_mode_shared', 'settings.browser_mode_shared_desc'],
    ['settings.field_box_browser_url_title', 'settings.field_box_browser_url_desc'],
  ],
  system: [['settings.box_auto_check_title', 'settings.box_auto_check_desc']],
};

const plain = (s) => String(s).toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');

// findSettings(q, sections) -> [{ section, title }]: every word of q is in what it is called or does, accents and case aside; a hit in the
// title comes first. title '' is the section itself. sections: { id: { title, sub } }.
export function findSettings(q, sections) {
  const words = plain(q).split(/\s+/).filter(Boolean);
  if (!words.length) return [];
  const has = (text) => words.every((w) => plain(text).includes(w));
  const named = [];
  const about = [];
  const add = (hit, title, rest) => {
    if (has(title)) named.push(hit);
    else if (has(`${title} ${rest}`)) about.push(hit);
  };
  for (const [section, { title, sub }] of Object.entries(sections)) {
    const keys = section === 'system' ? SHORTCUTS.map((s) => t(s.label)).join(' ') : '';
    add({ section, title: '' }, title, `${sub} ${keys}`);
    for (const [name, what] of FINDABLE[section] || []) add({ section, title: t(name) }, t(name), t(what));
  }
  return [...named, ...about];
}
