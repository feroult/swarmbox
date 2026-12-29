// A refusal in the words of box-v1, whoever refused.
export class Refusal extends Error {
  constructor(code, message, status = 409, retryable = false, fields = null) { super(message); Object.assign(this, { code, status, retryable, fields }); }
}
export const badRequest = (message) => new Refusal('bad_request', message, 400);
export const notFound = (what) => new Refusal('not_found', `no such ${what}`, 404);
export const unsupported = (message) => new Refusal('unsupported', message, 409);
export const unavailable = (message) => new Refusal('unavailable', message, 503, true);

// code of the Chat engine or of swarmbox-tabs -> [code, status, retryable]
const KNOWN = {
  no_such_chat: ['not_found', 404], no_such_tab: ['not_found', 404], no_such_item: ['not_found', 404], no_such_image: ['not_found', 404],
  busy: ['busy', 409, true], busy_tab: ['busy', 409, true], dialog_open: ['busy', 409, true], moving: ['busy', 409, true],
  no_agent_here: ['no_agent_here', 409], answered: ['already_answered', 409], sent: ['already_sent', 409], login: ['login_needed', 409], no_start: ['not_started', 502, true], not_ready: ['not_started', 502, true],
  bad_body: ['bad_request', 400], bad_mode: ['bad_request', 400], bad_option: ['bad_request', 400], bad_image: ['bad_request', 400], bad_label: ['bad_request', 400],
  empty: ['bad_request', 400], no_folder: ['bad_request', 400], usage: ['bad_request', 400], too_big: ['too_big', 413],
  no_chat: ['unsupported', 409], unsupported: ['unsupported', 409], in_terminal: ['in_terminal', 409], in_use: ['in_use', 409], in_use_tab: ['in_use', 409],
  no_backend: ['unavailable', 503, true], no_session: ['unavailable', 503, true], lock_error: ['unavailable', 503, true], timeout: ['unavailable', 503, true],
};

export function refusalOf(err) {
  if (err instanceof Refusal) return err;
  if (KNOWN[err.code]) { const [code, status, retryable] = KNOWN[err.code]; return new Refusal(code, err.message, status, Boolean(retryable)); }
  if (err.away) return unavailable(err.message);
  return new Refusal(/^[a-z][a-z0-9_]{1,63}$/.test(err.code || '') ? err.code : 'internal', err.message || 'something went wrong', err.status >= 400 ? err.status : 500);
}
