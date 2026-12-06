// The mobile API's preview and parked-session writes (contracts/m-v1 1.10, capabilities previews.manage and agents.park):
// share a detected port, stop sharing a port (confirm required while it still answers), prune down ports, rename and forget
// a parked session (confirm required). Previews run through swarmbox-preview (runPreview in previews-gallery.mjs); parked
// sessions use the pins store and its lock (pins-store.mjs). Only mobile-commands.mjs calls this, after its own gates.
import { cleanSessionTitle } from './hc-client.mjs';
import { AuthError } from './mobile-auth.mjs';
import { readPins, updatePins } from './pins-store.mjs';
import { createPreviewsGallery, runPreview } from './previews-gallery.mjs';

const PIN_ID = /^p_[0-9a-f]{6}$/;
const MAX_REMOVED = 100;
const MAX_URLS = 8;

let defaultGallery = null;

/** An error answer with the contract's details (AuthError carries none): e.g. confirm_required with {state}. */
class Refusal extends AuthError {
  constructor(status, code, message, details) {
    super(status, code, message);
    this.details = details;
  }
}

function parsePort(raw) {
  if (!/^[1-9][0-9]{0,4}$/.test(raw)) throw new AuthError(400, 'bad_port', 'port must be an integer from 1 to 65535');
  const n = Number(raw);
  if (!Number.isInteger(n) || n < 1 || n > 65535) {
    throw new AuthError(400, 'bad_port', 'port must be an integer from 1 to 65535');
  }
  return n;
}

/** Runs previews-gallery.mjs's runPreview, capturing its JSON response and mapping failures to the contract's errors. */
async function capturePreview(args) {
  let status = 500;
  let body = null;
  const fakeRes = {
    writeHead(code) {
      status = code;
    },
    end(raw) {
      try {
        body = JSON.parse(String(raw || ''));
      } catch (_) {
        body = null;
      }
    },
  };
  await runPreview(fakeRes, args);
  if (status === 200 && body && body.ok === true) return body;
  const message = (body && typeof body.message === 'string' && body.message.trim()) || `swarmbox-preview ${args[0]} failed`;
  if (status === 400) throw new AuthError(400, 'preview_refused', message);
  if (/\bENOENT\b/i.test(message)) {
    throw new AuthError(503, 'unavailable', 'this box has no swarmbox-preview', { retryable: true });
  }
  throw new AuthError(502, 'preview_failed', message, { retryable: true });
}

function isPublicUrl(u) {
  if (typeof u !== 'string' || !/^https?:\/\//.test(u)) return false;
  try {
    const host = new URL(u).hostname.toLowerCase();
    return host !== 'localhost' && !host.endsWith('.localhost') && host !== '127.0.0.1' && host !== '::1' && host !== '[::1]';
  } catch (_) {
    return false;
  }
}

function publicUrlsOf(rawUrls) {
  if (Array.isArray(rawUrls)) return rawUrls.filter(isPublicUrl).slice(0, MAX_URLS);
  if (rawUrls && Array.isArray(rawUrls.public)) {
    return rawUrls.public.filter((u) => typeof u === 'string' && /^https?:\/\//.test(u)).slice(0, MAX_URLS);
  }
  return [];
}

function removedPortsOf(rawRemoved) {
  const seen = new Set();
  const out = [];
  for (const v of Array.isArray(rawRemoved) ? rawRemoved : []) {
    const n = Number(v);
    if (Number.isInteger(n) && n >= 1 && n <= 65535 && !seen.has(n)) {
      seen.add(n);
      out.push(n);
      if (out.length >= MAX_REMOVED) break;
    }
  }
  return out;
}

/**
 * Preview writes (share, remove, prune) and parked-session writes (rename, forget).
 * Answers false when no route matches.
 */
export async function handleMobileManage(req, url, method, pathname, { m, ctx, send, envelope, helpers }) {
  const { signed, auditOrFail, ack, jsonObject, only, text } = helpers;

  try {
    if (method === 'POST' && pathname === '/previews/prune') {
      const { who, raw } = await signed('agents.manage');
      const body = jsonObject(raw);
      if (!only(body, [])) throw new AuthError(400, 'bad_body', 'prune takes an empty object');
      auditOrFail('mobile.preview.prune', { device_id: who.deviceId });
      const out = await capturePreview(['rm', '--down']);
      return send(200, { ...envelope(), ok: true, removed: removedPortsOf(out.removed) });
    }

    const shareMatch = /^\/previews\/([^/]+)\/share$/.exec(pathname);
    if (shareMatch && method === 'POST') {
      const { who, raw } = await signed('agents.manage');
      const port = parsePort(shareMatch[1]);
      const body = jsonObject(raw);
      if (!only(body, [])) throw new AuthError(400, 'bad_body', 'share takes an empty object');
      auditOrFail('mobile.preview.share', { device_id: who.deviceId, port });
      const out = await capturePreview(['add', String(port)]);
      const sharedPort = Number.isInteger(out.shared) && out.shared >= 1 && out.shared <= 65535 ? out.shared : port;
      const name = typeof out.name === 'string' && out.name.trim() ? out.name.trim().slice(0, 63) : null;
      return send(200, {
        ...envelope(),
        ok: true,
        port: sharedPort,
        name,
        urls: {
          public: publicUrlsOf(out.urls),
          local: [`http://127.0.0.1:${sharedPort}/`],
        },
      });
    }

    const rmMatch = /^\/previews\/([^/]+)$/.exec(pathname);
    if (rmMatch && method === 'DELETE') {
      const { who, raw } = await signed('agents.manage');
      const port = parsePort(rmMatch[1]);
      const body = jsonObject(raw);
      const hasConfirm = Object.prototype.hasOwnProperty.call(body, 'confirm');
      if (!only(body, ['confirm']) || (hasConfirm && body.confirm !== true)) {
        throw new AuthError(400, 'bad_body', 'remove takes {} or {confirm: true}');
      }
      const gallery = ctx.previewsGallery || (defaultGallery ||= createPreviewsGallery({ reservedPorts: [7681] }));
      const webPort = Number(process.env.SWARMBOX_WEB_PORT) || 7681;
      const listed = await gallery.list({ webPort });
      const entry = (listed.previews || []).find((e) => e && e.port === port && e.shared === true);
      if (!entry) throw new AuthError(404, 'not_shared', `port ${port} is not shared`);
      const state = ['up', 'listening', 'down'].includes(entry.status) ? entry.status : 'down';
      if ((state === 'up' || state === 'listening') && body.confirm !== true) {
        throw new Refusal(400, 'confirm_required', `port ${port} is still ${state}; pass confirm: true to stop sharing it`, { state });
      }
      auditOrFail('mobile.preview.remove', { device_id: who.deviceId, port, state, confirmed: body.confirm === true });
      const out = await capturePreview(['rm', String(port)]);
      const removed = removedPortsOf(out.removed);
      if (removed.length === 0) throw new AuthError(404, 'not_shared', `port ${port} is not shared`);
      return send(200, { ...envelope(), ok: true, removed });
    }

    const pinMatch = /^\/parked\/([^/]+)$/.exec(pathname);
    if (pinMatch && method === 'PATCH') {
      const [, pinId] = pinMatch;
      const { who, raw } = await signed('agents.manage');
      const body = jsonObject(raw);
      if (!PIN_ID.test(pinId)) throw new AuthError(404, 'no_such_pin', `no parked session ${pinId}`);
      if (!only(body, ['title']) || !text(body.title, 60)) {
        throw new AuthError(400, 'bad_body', 'rename takes {title}: 1 to 60 characters');
      }
      const title = cleanSessionTitle(body.title);
      if (!title) throw new AuthError(400, 'bad_body', 'title cannot be empty');
      if (!readPins().some((p) => p.id === pinId)) throw new AuthError(404, 'no_such_pin', `no parked session ${pinId}`);
      auditOrFail('mobile.parked.rename', { device_id: who.deviceId, pin_id: pinId, title });
      let found = false;
      updatePins((pins) => {
        const pin = pins.find((p) => p.id === pinId);
        if (!pin) return false;
        found = true;
        pin.title = title;
        pin.title_source = 'user';
        pin.updated_at = Math.floor(m.now() / 1000);
        return pins;
      });
      if (!found) throw new AuthError(404, 'no_such_pin', `no parked session ${pinId}`);
      for (const t of ctx.hc.listSnapshot()) {
        if (t.labels && t.labels['swarmbox.pin_id'] === pinId) {
          const upd = { 'swarmbox.title': title, 'swarmbox.title_source': 'user' };
          ctx.hc.call('terminal.label', { terminal: t.address, labels: upd }).catch(() => {});
          t.labels = { ...t.labels, ...upd };
        }
      }
      ctx.hub.broadcast(ctx.hub.buildSnapshot({ type: 'snapshot' }));
      return ack();
    }

    if (pinMatch && method === 'DELETE') {
      const [, pinId] = pinMatch;
      const { who, raw } = await signed('agents.manage');
      const body = jsonObject(raw);
      if (!PIN_ID.test(pinId)) throw new AuthError(404, 'no_such_pin', `no parked session ${pinId}`);
      if (!only(body, ['confirm'])) throw new AuthError(400, 'bad_body', 'forget takes {confirm: true}');
      if (body.confirm !== true) {
        throw new AuthError(400, 'confirm_required', 'forgetting a parked session requires confirm: true');
      }
      if (!readPins().some((p) => p.id === pinId)) throw new AuthError(404, 'no_such_pin', `no parked session ${pinId}`);
      auditOrFail('mobile.parked.forget', { device_id: who.deviceId, pin_id: pinId });
      let found = false;
      updatePins((pins) => {
        const kept = pins.filter((p) => p.id !== pinId);
        if (kept.length === pins.length) return false;
        found = true;
        return kept;
      });
      if (!found) throw new AuthError(404, 'no_such_pin', `no parked session ${pinId}`);
      for (const t of ctx.hc.listSnapshot()) {
        if (t.labels && t.labels['swarmbox.pin_id'] === pinId) {
          ctx.hc.call('terminal.label', { terminal: t.address, labels: { 'swarmbox.pin_id': '' } }).catch(() => {});
          delete t.labels['swarmbox.pin_id'];
        }
      }
      ctx.hub.broadcast(ctx.hub.buildSnapshot({ type: 'snapshot' }));
      return ack();
    }

    return false;
  } catch (err) {
    if (err instanceof Refusal && err.details) {
      return send(err.status, {
        error: { code: err.code, message: err.message, retryable: false, details: err.details },
        ...envelope(),
      });
    }
    throw err;
  }
}
