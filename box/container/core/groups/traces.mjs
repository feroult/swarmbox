// What a client writes down about itself, for who looks for what went wrong on a device that is far away (../traces.mjs). Short plain values only: no
// address, no word of the person, no sound.
import { badRequest } from '../../api/refusal.mjs';

const KINDS = ['voice', 'touch', 'browser', 'terminal'];
const ENTRIES = 60;
const NAME = /^[a-z][a-z0-9_-]{0,31}$/;
const VALUE = /^[\w.:@,+-]{1,48}$/;

export default ({ traces }) => ({
  read: () => ({ kinds: KINDS }),
  actions: {
    write(kind, { entries }, { request }) {
      if (!KINDS.includes(kind)) throw badRequest(`a trace is one of ${KINDS.join(', ')}`);
      if (!Array.isArray(entries) || !entries.length || entries.length > ENTRIES) throw badRequest(`entries are 1 to ${ENTRIES}`);
      const by = request.author.device || request.author.client;
      for (const e of entries) {
        if (!e || !NAME.test(e.event || '')) throw badRequest('every entry has an event, a word');
        const fields = Object.entries(e).filter(([k, v]) => k !== 'event' && NAME.test(k) && VALUE.test(String(v))).slice(0, 24);
        traces.write(kind, e.event, { ...Object.fromEntries(fields), by });
      }
      return null;
    },
  },
});
