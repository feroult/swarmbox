// Asking the engine of goals to do something: its control socket (addons/sysop, control.py), one line in and one line out.
import net from 'node:net';
import { Refusal, unavailable } from '../../api/refusal.mjs';

const STATUS = {
  bad_request: [400], not_found: [404], already_answered: [409], not_waiting: [409], refused: [409], off: [409], queue_full: [429, true], disk_full: [507, true], internal: [500],
};

export function ask(sock, request, { timeout = 30000 } = {}) {
  return new Promise((resolve, reject) => {
    const away = () => reject(unavailable('it is not running now'));
    const s = net.connect(sock);
    let got = '';
    s.setTimeout(timeout, () => { s.destroy(); reject(unavailable('it did not answer in time')); });
    s.setEncoding('utf8');
    s.on('connect', () => s.write(`${JSON.stringify(request)}\n`));
    s.on('data', (c) => { got += c; });
    s.on('error', away);
    s.on('close', () => {
      let o = null;
      try { o = JSON.parse(got); } catch (_) { away(); return; }
      if (o.ok) { resolve(o); return; }
      const [status, retryable = false] = STATUS[o.code] || [409];
      reject(new Refusal(o.code || 'refused', o.message || 'it was refused', status, retryable));
    });
  });
}
