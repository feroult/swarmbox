// What Settings shows of the box, put together from who has each part: the settings and the addons of its core, and its bots with the settings of the
// main one. Each setting has one owner, which says what it takes; a change goes to the owner (applySettings).

import { api, actGroup, readGroup } from './box-api.js';

const text = (v) => (typeof v === 'boolean' ? (v ? '1' : '0') : String(v));
/** A setting as its row shows it: values are text there. */
const fieldOf = (i) => ({
  value: text(i.value), default: text(i.default), custom: i.value !== i.default, box: i.from === 'box', hostOnly: i.effect === 'host',
  takes: { type: i.type, choices: i.choices, min: i.min, max: i.max, empty: Boolean(i.empty) },
});
const fieldsOf = (items, prefix = '') => Object.fromEntries(items.map((i) => [`${prefix}${i.id}`, fieldOf(i)]));

async function readBots() {
  try {
    const { bots, main_bot: main } = await api('GET', '/bots/v1');
    const bot = bots.find((b) => b.id === main) || bots.find((b) => b.blocks.includes('conversation')) || bots[0];
    if (!bot) return { id: '', main: '', bots: [], settings: {}, revision: null };
    const { blocks } = bot.blocks.includes('settings') ? await api('GET', `/bots/v1/bots/${bot.id}`) : { blocks: {} };
    return { id: bot.id, main: main || '', bots: bots.map((b) => ({ id: b.id, name: b.name })), settings: fieldsOf((blocks.settings || { items: [] }).items, 'bot.'), revision: (blocks.settings || {}).revision || null };
  } catch (_) { return { id: '', main: '', bots: [], settings: {}, revision: null }; } // no bots service: the rest of Settings still shows
}

export async function readBoxConfig() {
  const [settings, { addons }, about, bot] = await Promise.all([readGroup('settings'), readGroup('addons'), readGroup('box', { view: 'about' }), readBots()]);
  return { settings: fieldsOf(settings.items), revision: settings.revision, addons, ...about, bot };
}

/** The text of a row as the setting takes it; null, or an empty text where that is no value: back to what the host said. What it does not take goes as it is, and its owner says why not. */
function valueOf(field, v) {
  if (v === null) return null;
  const s = String(v);
  const { type, empty } = (field && field.takes) || {};
  if (s === '' && !empty) return null;
  if (type === 'toggle') return { 1: true, 0: false }[s] ?? s;
  if (type === 'number') return /^-?\d+$/.test(s) ? Number(s) : s;
  return s;
}

/** Each change is one to its own setting: another client that changed another one meanwhile is no conflict. */
async function patch(read, write) {
  for (let left = 2; ; left -= 1) {
    try { return await write(await read()); } catch (err) { if (!err.data || err.data.error !== 'changed_meanwhile' || !left) throw err; }
  }
}

/** Changes settings ({ ID: text or null }), each at its owner. Gives { jobs, failed } of what a change began and of what did not start again. */
export async function applySettings(changes, config) {
  const box = {};
  const bot = {};
  let out = { jobs: [], failed: [] };
  for (const [id, v] of Object.entries(changes)) {
    if (id === 'bots.main') await api('PATCH', '/bots/v1', { main_bot: v || null }, { lane: 'bots' });
    else if (id.startsWith('bot.')) bot[id.slice(4)] = valueOf(config.bot.settings[id], v);
    else box[id] = valueOf(config.settings[id], v);
  }
  if (Object.keys(bot).length) {
    const at = `/bots/v1/bots/${config.bot.id}`;
    await patch(async () => (await api('GET', at)).blocks.settings.revision, (revision) => api('PATCH', `${at}/settings`, { revision, values: bot }, { lane: 'bots' }));
  }
  if (Object.keys(box).length) {
    out = await patch(async () => (await readGroup('settings')).revision, async (revision) => (await actGroup('settings', 'set', '', { revision, values: box })).result);
  }
  return out;
}
