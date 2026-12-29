// How long ago something was, in a few words.
import { t } from './i18n.js';

export function agoText(at, now = Date.now()) {
  const s = Math.max(0, Math.round((now - at) / 1000));
  if (s < 45) return t('terminal.prompt_now');
  const m = Math.round(s / 60);
  if (m < 60) return t('terminal.prompt_min', { n: m });
  const h = Math.round(m / 60);
  if (h < 24) return t('terminal.prompt_hour', { n: h });
  return t('terminal.prompt_day', { n: Math.round(h / 24) });
}
