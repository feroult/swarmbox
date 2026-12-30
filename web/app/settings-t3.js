// Settings > T3 Code (box/docs/t3.md): the addon t3, whether T3 Code is up, and opening it at the address that works from here. The core says it (box-v1, group
// `pages`). Its address lets in whoever comes through the login of the box, so there is no link to ask for first.

import { actGroup, readGroup } from './box-api.js';
import { addressHere, previewsHere } from './previews-here.js';
import { state } from './state.js';
import { t } from './i18n.js';
import { addonInstalled, copyTextWithFeedback, el, flashSettingsFeedback, makeGroup, makeSettingRow, makeSkeleton, renderAddonCard, renderAddonPreview, renderLoadingOrError, renderSettingsBody } from './settings.js';

const POLL_MS = 5000;
const S = { now: null, error: '', busy: false, timer: null };
const shown = () => state.settingsOpen && state.settingsSection === 't3';
const rerender = () => { if (shown()) renderSettingsBody(); };

export async function loadT3({ background = false } = {}) {
  clearTimeout(S.timer);
  const before = JSON.stringify([S.now, S.error]);
  try { S.now = (await readGroup('pages', { background })).pages.find((p) => p.addon === 't3') || null; S.error = ''; } catch (err) { if (!background) S.error = err.message; }
  if (JSON.stringify([S.now, S.error]) !== before) rerender();
  if (shown()) S.timer = setTimeout(() => { if (shown() && !S.busy) loadT3({ background: true }); }, POLL_MS);
}

async function does(action, said) {
  if (S.busy) return;
  S.busy = true;
  rerender();
  try { await actGroup('pages', action, 't3'); flashSettingsFeedback(said); } catch (err) { flashSettingsFeedback(err.message, 'warn'); }
  S.busy = false;
  rerender();
  await loadT3({ background: true });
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
  if (card) frag.appendChild(card);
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
  ])));
  if (now.urls && !now.urls.public.length) frag.appendChild(el('div', { class: 's-note', role: 'note', id: 't3-home-only', text: t('settings.t3_home_only') }));
  return frag;
}
