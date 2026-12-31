// Settings > Devices (box/docs/gateway.md): the telephones paired with the box, and what each one may do. A telephone lets itself in, from the app; here the
// owner names it, says what it may do, tries a notice and takes it out. The gateway keeps them (contracts/gateway-v1), so this page asks it and not the core.

import { api } from './box-api.js';
import { agoText } from './ago.js';
import { state } from './state.js';
import { t } from './i18n.js';
import { el, flashSettingsFeedback, makeGroup, makeSettingRow, makeSkeleton, makeSwitch, renderSettingsBody } from './settings.js';
import { makeEmptyCard, makeUnread } from './settings-parts.js';

const MAY = ['talk', 'approve', 'files', 'terminals', 'manage']; // `see` comes with being paired: without it a device has nothing
const PLATFORMS = { ios: 'iOS', android: 'Android' };
const POLL_MS = 5000;
const S = { devices: null, error: '', busy: '', armed: '', timer: null };
const shown = () => state.settingsOpen && state.settingsSection === 'devices';
const rerender = () => { if (shown()) renderSettingsBody(); };

export async function loadDevices({ background = false } = {}) {
  clearTimeout(S.timer);
  const before = JSON.stringify([S.devices, S.error]);
  try {
    S.devices = (await api('GET', '/gateway/v1/devices', undefined, { background, fallback: t('settings.devices_failed') })).devices;
    S.error = '';
  } catch (err) { if (!background) S.error = err.message; }
  if (JSON.stringify([S.devices, S.error]) !== before) rerender();
  if (shown()) S.timer = setTimeout(() => { if (shown() && !S.busy) loadDevices({ background: true }); }, POLL_MS);
}

async function does(d, method, more, body, said) {
  if (S.busy) return;
  Object.assign(S, { busy: d.id, armed: '' });
  rerender();
  try {
    const { device } = await api(method, `/gateway/v1/devices/${d.id}${more}`, body, { fallback: t('settings.devices_failed') });
    S.devices = S.devices.map((x) => (x.id === d.id ? device : x)).filter(Boolean);
    flashSettingsFeedback(said);
  } catch (err) { flashSettingsFeedback(err.message, 'warn'); }
  S.busy = '';
  rerender();
  loadDevices({ background: true });
}
const change = (d, body) => does(d, 'PATCH', '', body, t('settings.saved'));

// It is asked twice: the button says what the second press does, and forgets after a while
function remove(d) {
  if (S.armed === d.id) { does(d, 'POST', '/actions', { action: 'revoke' }, t('settings.devices_removed', { name: d.name })); return; }
  S.armed = d.id;
  rerender();
  setTimeout(() => { if (S.armed === d.id) { S.armed = ''; rerender(); } }, 4000);
}

function renderDevice(d) {
  const busy = Boolean(S.busy);
  const button = (id, cls, text, onClick) => el('button', { type: 'button', id: `${id}-${d.id}`, class: cls, text, disabled: busy ? 'disabled' : null, onClick });
  const name = el('input', {
    id: `device-name-${d.id}`, class: 's-input', type: 'text', value: d.name, maxlength: '60', enterkeyhint: 'done', 'aria-label': t('settings.devices_name'), disabled: busy ? 'disabled' : null,
    onChange: (e) => { const to = e.target.value.trim(); if (to && to !== d.name) change(d, { name: to }); else e.target.value = d.name; },
    onKeydown: (e) => { if (e.key === 'Enter') e.target.blur(); },
  });
  const seen = d.online ? t('settings.devices_online') : d.seen_at ? t('settings.devices_seen', { ago: agoText(Date.parse(d.seen_at)) }) : t('settings.devices_never');
  const card = el('div', { class: 's-card' }, [
    makeSettingRow({ title: t('settings.devices_name'), desc: PLATFORMS[d.platform] || d.platform, control: name }),
    ...MAY.map((p) => {
      const title = t(`settings.devices_may_${p}`);
      const sw = makeSwitch(d.permissions.includes(p), title, (on) => change(d, { permissions: ['see', ...MAY].filter((x) => (x === p ? on : x === 'see' || d.permissions.includes(x))) }));
      sw.id = `device-${p}-${d.id}`;
      if (busy) sw.disabled = true;
      return makeSettingRow({ title, desc: t(`settings.devices_may_${p}_desc`), control: sw });
    }),
    makeSettingRow({
      title: t('settings.devices_notices'),
      desc: t(d.notices ? 'settings.devices_notices_on' : 'settings.devices_notices_off'),
      control: d.notices ? button('device-try', 'sbtn-ghost', t('settings.devices_try'), () => does(d, 'POST', '/actions', { action: 'try_notice' }, t('settings.devices_tried'))) : null,
    }),
    makeSettingRow({
      title: t('settings.devices_remove_title'),
      desc: t('settings.devices_remove_desc'),
      control: button('device-remove', S.armed === d.id ? 'sbtn-ghost sbtn-danger' : 'sbtn-ghost', t(S.armed === d.id ? 'settings.devices_remove_sure' : 'settings.devices_remove'), () => remove(d)),
    }),
  ]);
  return makeGroup(d.name, el('span', { class: `s-badge ${d.online ? 'ok' : 'muted'}`, text: seen }), card);
}

export function renderDevicesSection() {
  const frag = document.createDocumentFragment();
  if (S.error) frag.appendChild(makeUnread(t('settings.devices_failed'), S.error === t('settings.devices_failed') ? '' : S.error, () => loadDevices()));
  if (!S.devices) { if (!S.error) frag.appendChild(makeSkeleton(t('settings.devices_loading'), [4])); return frag; }
  if (!S.devices.length) { frag.appendChild(makeEmptyCard({ id: 'devices-none', title: t('settings.devices_none'), desc: t('settings.devices_how') })); return frag; }
  for (const d of S.devices) frag.appendChild(renderDevice(d));
  frag.appendChild(makeGroup(t('settings.devices_another'), null, el('div', { class: 's-card' }, [el('div', { class: 's-row' }, [el('div', { class: 's-row-desc', text: t('settings.devices_how') })])])));
  return frag;
}
