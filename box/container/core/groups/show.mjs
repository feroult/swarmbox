// Something of the box asks whoever has it before them to open an address or a file: an agent that logs in, a report that is ready.
import { badRequest } from '../../api/refusal.mjs';
import { line } from './programs.mjs';

export default ({ files, told, watching }) => {
  function show(what, target, request) {
    told({ type: 'show.asked', request_id: request.id, data: { what, target } });
    return { seen_by: watching() };
  }
  return {
    read: () => ({ watching: watching() }),
    actions: {
      url(target, _, { request }) {
        const url = line(target, 4096);
        let ok = false;
        try { ok = /^https?:$/.test(new URL(url).protocol) && !/\s/.test(url); } catch (_) {}
        if (!ok) throw badRequest('only an http or https address is opened');
        return show('url', url, request);
      },
      file: (target, _, { request }) => show('file', files.stat(target).path, request),
    },
  };
};
