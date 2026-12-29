// What the sessions show, for who reads and does not look, and the keyboard for what a message cannot say. The program that knows the multiplexer finds
// the secrets and takes them out: no text of a screen leaves the core without it.
import { badRequest, notFound } from '../../api/refusal.mjs';
import { line, refuse } from './programs.mjs';

const BETWEEN = '\n\u2063\n'; // no message has it: the program that removes the secrets is asked once for all of them
const CODES = { no_such_tab: [404, 'not_found'], bad_body: [400, 'bad_request'], usage: [400, 'bad_request'], busy_tab: [409, 'busy'], dialog_open: [409, 'busy'], timeout: [504, 'timeout'] };

export default (box) => {
  const { tabs } = box;
  const failed = (err) => {
    if (err.away) refuse(503, 'unavailable', 'the terminals do not answer');
    const [status, code] = CODES[err.code] || [409, err.code || 'terminal_failed'];
    refuse(status, code, err.message);
  };
  const ask = (args, stdin) => tabs.run(args, stdin).catch(failed);
  const redact = async (text) => (await ask(['redact'], `${text}\n`)).text;
  const find = (target) => box.people.screen(target) || (() => { throw notFound('session'); })();
  return {
    read: () => box.screens.whole(),
    views: {
      async text(q) {
        const { session, tab: at } = find(q.get('session') || '');
        const lines = q.get('lines');
        if (lines && !/^[1-9]\d{0,4}$/.test(lines)) throw badRequest('lines is a number from 1 to 99999');
        const { tab, pane, ...o } = await ask(['screen', at, ...(lines ? ['--lines', lines] : [])]);
        return { session, ...o };
      },
      async asked(q) {
        const { session } = find(q.get('session') || '');
        const list = await box.people.asked(session);
        const said = list.length ? (await redact(list.map((m) => m.text).join(BETWEEN))).split(BETWEEN) : [];
        return { session, requests: list.map((m, i) => ({ ...m, text: said[i] ?? '' })) };
      },
      links(q) {
        const { session, tab } = find(q.get('session') || '');
        return { session, links: box.screens.links(tab) };
      },
    },
    actions: {
      /** Not said again after a fall: nothing tells whether the keys had been typed. */
      async keys(target, { text }, { again }) {
        if (typeof text !== 'string' || !text) throw badRequest('keys takes a text');
        const { tab } = find(target);
        if (again) refuse(409, 'outcome_unknown', 'the box fell while it typed: look at the screen before typing again');
        await ask(['send', tab, '--input', '-'], `${text}\n`);
        return {};
      },
      async answer(target, { decision }) {
        if (decision !== 'allow' && decision !== 'deny') throw badRequest('answer takes decision: allow or deny');
        await box.people.decide(find(target).session, decision, (tab, keys) => ask(['send', tab, '--input', keys]));
        return {};
      },
      async focus(target, { by = null }) {
        if (by !== null && !line(by, 64)) throw badRequest('by is a word of the client');
        const { tab } = find(target);
        await box.front.put(tab, by).catch(failed);
        return {};
      },
      async redact(_, { text }) {
        if (typeof text !== 'string') throw badRequest('redact takes a text');
        return { text: await redact(text) };
      },
    },
  };
};
