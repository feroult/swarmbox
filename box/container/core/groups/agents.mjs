// The agents of the box, for who draws them and begins sessions with them: from their one registry (api/agents.mjs), with what the start of the box still
// brings.
import fs from 'node:fs';
import path from 'node:path';
import { waiting } from './addons.mjs';

const ICON_MAX = 16384;
/** Its icon when it is what the check of an addon takes: one small drawing without a program in it. */
function iconOf(a) {
  if (!a.hooks || !a.hooks.icon) return '';
  let svg = '';
  try { svg = fs.readFileSync(path.join(a.dir, 'icon.svg'), 'utf8').trim(); } catch (_) {}
  return svg.length <= ICON_MAX && /^<svg[\s>]/.test(svg) && !/<script|\son[a-z]+\s*=|javascript:/i.test(svg) ? svg : '';
}

export default (box) => ({
  async read() {
    const [said, views] = await Promise.all([box.registry.all(), box.agentsSaid()]);
    const does = new Map(views.map((a) => [a.id, a]));
    const coming = waiting(box.env);
    const agents = said.agents.map((a) => {
      const on = a.installed ? null : coming.get(a.addon) || null;
      const { copy_prompt_glyphs: prompt = '', copy_gutter_glyphs: gutter = '', image_paste: paste = 'path' } = a.term || {};
      const { modes = [], can = [], views: shown = ['terminal'] } = does.get(a.id) || {};
      return {
        id: a.id, name: a.label || a.id, command: a.cmd, aliases: a.aliases, color: a.color || '', icon_svg: iconOf(a), installed: Boolean(a.installed), coming: on, offered: Boolean(a.installed || on),
        reserved_prefixes: a.reserved_prefixes || [], answers: Boolean(a.answer && a.answer.allow.length && a.answer.deny.length),
        views: shown, modes, can, terminal: { copy_prompt_glyphs: prompt, copy_gutter_glyphs: gutter, image_paste: paste },
      };
    });
    const offered = agents.filter((a) => a.offered);
    return { default: (offered.find((a) => a.id === said.default) || offered[0] || { id: null }).id, shells: said.shell_names, agents };
  },
});
