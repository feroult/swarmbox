// The settings of the box: what each one takes, and what starts again when it changes (settings.mjs has the values).
import path from 'node:path';
import { lastLines } from '../../api/run.mjs';
import { refuse } from './programs.mjs';

export default (box) => {
  const { settings } = box;
  /** Starts a program again with what it reads now. What was chosen stays chosen when that fails, so it is told and not refused. */
  async function again(bin, what) {
    const r = await box.run(bin, ['restart'], { ms: 20000 });
    return r.ok || r.code === 127 ? [] : [{ what, message: lastLines(r, 1) || `${what} did not start again` }];
  }
  /** The model of the voice is there before the voice asks for it: { work } when it has to come, or null. */
  async function voiceModel(name) {
    const at = await box.run('swarmbox-addon', ['where', 'voice', 'swarmbox-voice'], { ms: 10000 });
    if (!at.ok || !path.isAbsolute(at.out)) return null;
    const list = await box.run(at.out, ['model', 'list'], { ms: 15000 });
    const row = list.out.split('\n').find((l) => l.split(/\s+/)[0] === name);
    if (!row || /\binstalled\s*$/.test(row)) return null; // it knows this one, or brings it by itself
    return { lane: 'voice', target: name, kind: 'settings.voice_model', work: box.work(at.out, ['model', 'fetch', name], { code: 'voice_model_failed', async then(_, message) { await again('swarmbox-speech', 'voice'); return { message }; } }) };
  }
  return {
    read: () => settings.shown(),
    actions: {
      /** Gives the settings, the `jobs` that a change began, and what did not start again (`failed`). */
      async set(_, { revision, values }, { begin }) {
        if (!values || typeof values !== 'object' || Array.isArray(values) || !Object.keys(values).length) refuse(400, 'bad_setting', 'give at least one value');
        const changed = settings.set(revision, values);
        const effects = new Set(changed.map((s) => s.effect));
        const failed = [];
        const jobs = [];
        if (effects.has('chat')) failed.push(...await again('swarmbox-chat', 'chat')); // its agents go on working
        if (effects.has('addons')) {
          const { addons } = await box.read('addons');
          for (const name of settings.get('WITH').split(',').filter((n) => n && !addons.some((a) => a.name === n && a.installed))) {
            try { jobs.push((await begin('addons', { action: 'install', target: name, args: {} })).job); } catch (err) { failed.push({ what: name, message: err.message }); }
          }
        }
        if (effects.has('voice')) {
          const first = changed.some((s) => s.id === 'voice.stt.model') && await voiceModel(settings.get('voice.stt.model'));
          if (first) jobs.push((await begin('settings', first)).job); else failed.push(...await again('swarmbox-speech', 'voice'));
        }
        return { ...settings.shown(), jobs, failed };
      },
    },
  };
};
