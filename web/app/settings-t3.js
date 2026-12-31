// Settings > T3 Code (box/docs/t3.md): the addon t3, whether T3 Code is up, and opening it at the address that works from here. The core says it (box-v1, group
// `pages`). Its address lets in whoever comes through the login of the box, so there is no link to ask for first.
// Another device comes by that address, by a link for it alone, or, with the T3 app of another machine, by T3 Connect: T3's own tunnel and account.

import { actGroup, readGroup } from './box-api.js';
import { addressHere, previewsHere } from './previews-here.js';
import { qrSvg } from './qr.js';
import { state } from './state.js';
import { t } from './i18n.js';
import { addonGroup, addonInstalled, copyTextWithFeedback, el, flashSettingsFeedback, makeGroup, makeSettingRow, makeSkeleton, renderAddonCard, renderAddonPreview, renderLoadingOrError, renderSettingsBody } from './settings.js';

const POLL_MS = 5000;
const CONNECT_MS = 20000;
const UNDER_WAY_MS = 2000; // a sign-in, which the person is doing now
const S = { now: null, error: '', busy: false, timer: null, connect: null, connectError: '', connectTimer: null, code: null };
const shown = () => state.settingsOpen && state.settingsSection === 't3';
const rerender = () => { if (shown()) renderSettingsBody(); };

export async function loadT3({ background = false } = {}) {
  clearTimeout(S.timer);
  const before = JSON.stringify([S.now, S.error]);
  try { S.now = (await readGroup('pages', { background })).pages.find((p) => p.addon === 't3') || null; S.error = ''; } catch (err) { if (!background) S.error = err.message; }
  if (JSON.stringify([S.now, S.error]) !== before) rerender();
  if (!S.connect && !S.connectError) loadT3Connect({ background });
  if (shown()) S.timer = setTimeout(() => { if (shown() && !S.busy) loadT3({ background: true }); }, POLL_MS);
}

const underWay = (c) => Boolean(c) && ['preparing', 'signing_in', 'starting'].includes(c.state);

/** How T3 Connect is. It asks T3, which asks its own servers: apart from the rest, and less often. */
export async function loadT3Connect({ background = false } = {}) {
  clearTimeout(S.connectTimer);
  if (S.busy || !S.now || !S.now.installed || !S.now.connects) return;
  const before = JSON.stringify([S.connect, S.connectError]);
  try {
    const c = await readGroup('pages', { view: 'connect', query: { addon: 't3' }, background });
    if (S.busy) return; // what was just asked for says it
    S.connect = c;
    S.connectError = '';
  } catch (err) { if (!background || !S.connect) S.connectError = err.message; }
  if (JSON.stringify([S.connect, S.connectError]) !== before) rerender();
  followConnect();
}
function followConnect() {
  clearTimeout(S.connectTimer);
  if (shown()) S.connectTimer = setTimeout(() => { if (shown()) loadT3Connect({ background: true }); }, underWay(S.connect) ? UNDER_WAY_MS : CONNECT_MS);
}

/** An action of the page of T3: what it gives, or null when it was refused, which is said. */
async function does(action, said = '') {
  if (S.busy) return null;
  S.busy = true;
  rerender();
  let got = null;
  try { got = (await actGroup('pages', action, 't3')).result || {}; if (said) flashSettingsFeedback(said); } catch (err) { flashSettingsFeedback(err.message, 'warn'); }
  S.busy = false;
  if (got && ['connect', 'disconnect'].includes(action)) { S.connect = got; S.connectError = ''; }
  rerender();
  if (S.connect) followConnect();
  await loadT3({ background: true });
  return got;
}

/** The code of the address, or of a link that lets one device in; the same button again puts it away. */
async function showCode(kind) {
  if (S.code && S.code.kind === kind) { S.code = null; rerender(); return; }
  if (kind === 'address') S.code = { kind };
  else { const p = await does('pair'); if (p) S.code = { kind, url: p.link, until: Date.now() + p.minutes * 60000, minutes: p.minutes }; }
  rerender();
}

function otherDevice(now, button) {
  const url = now.urls && now.urls.public[0]; // the address at home is of no use to another device
  const rows = [];
  if (S.code && S.code.until < Date.now()) S.code = null;
  const codeOn = (kind) => (S.code && S.code.kind === kind ? 'sbtn-ghost s-on' : 'sbtn-ghost');
  if (now.urls) {
    rows.push(makeSettingRow({
      title: t('settings.t3_browser'), desc: url ? t('settings.t3_browser_desc') : t('settings.t3_home_only'),
      control: !url ? null : el('div', { class: 's-row-actions' }, [
        button('t3-qr', codeOn('address'), t('settings.t3_qr'), () => showCode('address')),
        button('t3-pair', codeOn('pair'), t('settings.t3_pair'), () => showCode('pair')),
      ]),
    }));
    if (url && S.code) {
      const copy = t('settings.t3_copy_link');
      const its = S.code.kind === 'pair' ? S.code.url : url;
      rows.push(el('div', { class: 's-row s-code', id: 't3-code' }, [
        qrSvg(its, t('settings.t3_qr_label')),
        el('div', { class: 's-row-info' }, [
          el('div', { class: 's-row-desc', text: S.code.kind === 'pair' ? t('settings.t3_pair_desc', { minutes: S.code.minutes }) : t('settings.t3_qr_desc') }),
          el('code', { class: 's-code-text', text: its }),
          el('div', { class: 's-row-actions' }, [button('t3-code-copy', 'sbtn-ghost', copy, (e) => copyTextWithFeedback(its, e.currentTarget, copy))]),
        ]),
      ]));
    }
  }
  if (now.connects) rows.push(...connectRows(button));
  return rows.length ? makeGroup(t('settings.t3_other_group'), null, el('div', { class: 's-card' }, rows), { desc: t('settings.t3_other_desc') }) : null;
}

function connectRows(button) {
  const c = S.connect;
  const title = t('settings.t3_connect');
  if (!c) return [makeSettingRow({ title, desc: S.connectError || t('settings.t3_connect_asking'), control: S.connectError ? button('t3-connect-retry', 'sbtn-ghost', t('settings.browser_retry'), () => loadT3Connect()) : null })];
  // i18n-keys: t3_connect_off t3_connect_preparing t3_connect_signing_in t3_connect_starting t3_connect_on t3_connect_unreachable
  // i18n-keys: t3_connect_off_desc t3_connect_preparing_desc t3_connect_signing_in_desc t3_connect_starting_desc t3_connect_on_desc t3_connect_unreachable_desc
  const off = c.state === 'off';
  const asking = c.state === 'preparing' || c.state === 'signing_in';
  const rows = [makeSettingRow({
    title, desc: [t(`settings.t3_connect_${c.state}_desc`), c.account ? t('settings.t3_connect_account', { account: c.account }) : ''].filter(Boolean).join(' '),
    badge: { text: t(`settings.t3_connect_${c.state}`), tone: { on: 'ok', unreachable: 'warn' }[c.state] || '' },
    control: off ? button('t3-connect', 'sbtn-primary', t('settings.t3_connect_btn'), () => does('connect'))
      : button('t3-disconnect', 'sbtn-ghost', t(asking ? 'settings.t3_connect_cancel' : 'settings.t3_connect_off_btn'), () => does('disconnect')),
  })];
  if (c.sign_in) {
    rows.push(el('div', { class: 's-row s-code', id: 't3-sign-in' }, [
      qrSvg(c.sign_in.url, t('settings.t3_sign_in_qr')),
      el('div', { class: 's-row-info' }, [
        el('div', { class: 's-row-desc', text: t('settings.t3_sign_in_desc') }),
        el('code', { class: 's-code-big', text: c.sign_in.code }),
        el('div', { class: 's-row-actions' }, [el('a', { id: 't3-sign-in-open', class: 'sbtn-primary', href: c.sign_in.url, target: '_blank', rel: 'noopener', 'data-external': '', text: t('settings.t3_sign_in_open') })]),
      ]),
    ]));
  }
  if (c.message) rows.push(el('div', { class: 's-note', 'data-tone': 'warn', role: 'alert', id: 't3-connect-why' }, [el('span', { text: t(off ? 'settings.t3_connect_failed' : 'settings.t3_connect_why', { why: c.message }) })]));
  return rows;
}

/** Where T3 Code opens from here; '' while it has no address. */
export function t3Address(urls, loc = location) {
  return urls ? addressHere(previewsHere({ domains: [], hosts: [], previews: [{ urls }] }, loc).previews[0], loc) : '';
}

export function renderT3Section() {
  if (!state.boxConfig) return renderLoadingOrError();
  const frag = document.createDocumentFragment();
  const installed = addonInstalled('t3');
  const now = installed && S.now && S.now.installed ? S.now : null;
  // i18n-keys: up starting
  const card = renderAddonCard('t3', { after: () => loadT3(), ...(now ? { statusText: t(`settings.t3_${now.state}`), statusDot: now.state === 'up' ? 'done' : 'working' } : {}) });
  if (card) frag.appendChild(addonGroup(card, installed));
  if (!installed) { frag.appendChild(renderAddonPreview('settings.t3_preview')); return frag; }
  if (!now) {
    if (S.error) frag.appendChild(el('div', { class: 's-note', 'data-tone': 'warn', role: 'alert' }, [el('span', { text: S.error }), el('button', { type: 'button', class: 'sbtn-ghost', text: t('settings.browser_retry'), onClick: () => loadT3() })]));
    else frag.appendChild(makeSkeleton(t('settings.t3_loading'), [2]));
    return frag;
  }
  const busy = S.busy ? 'disabled' : null;
  const button = (id, cls, text, onClick) => el('button', { type: 'button', id, class: cls, text, disabled: busy, onClick });
  const url = t3Address(now.urls);
  const copy = t('settings.t3_copy');
  frag.appendChild(makeGroup(t('settings.t3_open_group'), null, el('div', { class: 's-card' }, [
    makeSettingRow({
      title: url || t('settings.t3_no_address'),
      desc: url ? (now.urls.public.length ? t('settings.t3_address_phone') : t('settings.t3_address_desc')) : t('settings.t3_no_address_desc'),
      control: el('div', { class: 's-row-actions' }, url ? [
        button('t3-copy', 'sbtn-ghost', copy, (e) => copyTextWithFeedback(url, e.currentTarget, copy)),
        // T3 refuses frames: it opens in a tab of its own from the installed app too
        now.state === 'up' ? el('a', { id: 't3-open', class: 'sbtn-primary', href: url, target: '_blank', rel: 'noopener', 'data-external': '', text: t('settings.t3_open') }) : null,
      ] : [button('t3-share', 'sbtn-primary', t('settings.t3_share'), () => does('share', t('settings.saved')))]),
    }),
    makeSettingRow({ title: t('settings.t3_restart'), desc: t('settings.t3_restart_desc'), control: button('t3-restart', 'sbtn-ghost', t('settings.t3_restart_btn'), () => does('restart', t('settings.t3_restarting'))) }),
  ]), { desc: t('settings.t3_open_desc') }));
  const other = otherDevice(now, button);
  if (other) frag.appendChild(other);
  return frag;
}
