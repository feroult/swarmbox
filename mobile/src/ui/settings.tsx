/** Settings as their owner describes them: the box and each bot give theirs in the same shape, so one list draws them all. */
import { askText, choose, say } from './asking';
import { attempt } from './boxes';
import { Row, ToggleRow } from './parts';
import { known, t } from './words';

export interface Setting { id: string; type: 'choice' | 'toggle' | 'number' | 'text'; value: string | number | boolean; default: string | number | boolean; from: string; choices: string[] | null; min: number | null; max: number | null; rule?: string | null; empty?: boolean; effect?: string; also?: number | null }
const key = (s: string) => s.toLowerCase().replace(/\W/g, '_');
export const settingName = (id: string): string => known(`set_${key(id)}`, id);
const valueWords = (v: Setting['value']): string => (typeof v === 'boolean' ? t(v ? 'on' : 'off') : v === '' ? t('none') : known(`val_${key(String(v))}`, String(v)));

export function SettingRow({ s, onSet }: { s: Setting; onSet: (values: Record<string, unknown>) => Promise<unknown> }) {
  const title = settingName(s.id);
  const set = (v: unknown) => attempt(() => onSet({ [s.id]: v }));
  if (s.effect === 'host') return <Row title={title} value={valueWords(s.value)} />;
  if (s.type === 'toggle') return <ToggleRow title={title} value={s.value === true} onChange={set} />;
  const change = async () => {
    if (s.type === 'choice') { const v = await choose({ title, choices: s.choices!.map((c) => ({ label: valueWords(c), value: c, on: c === s.value })) }); if (v !== null) await set(v); return; }
    const about = s.type === 'number' && s.min !== null ? `${s.min} – ${s.max}` : s.rule ? t('e_rule', { rule: s.rule }) : undefined;
    const v = await askText({ title, about, value: String(s.value), empty: s.type === 'text' && Boolean(s.empty) });
    if (v === null) return;
    if (s.type === 'number' && !/^\d+$/.test(v)) { say(about ?? '', true); return; }
    await set(s.type === 'number' ? Number(v) : v);
  };
  return <Row title={title} value={valueWords(s.value)} next onPress={change} />;
}
