import type { BoxHello, BoxSession } from '../box/contracts.ts';
import { groupOf } from '../box/sessions.ts';
import type { Colors } from './theme';
import { ago, t } from './words';

export const agentName = (hello: BoxHello | null, id: string | null): string => (id ? hello?.agents.find((a) => a.id === id)?.name ?? id : t('shell'));
export const stateWords = (s: BoxSession): string => (s.stuck_since ? t('st_stuck', { ago: ago(s.stuck_since) }) : t(`st_${s.state === 'closed' ? 'settled' : s.state === 'parked' ? s.parked_for ?? 'settled' : s.state}`));
export const colorOf = (s: BoxSession, c: Colors): string => ({ needs: s.state === 'failed' ? c.bad : c.warn, working: c.accent, rest: c.good, interrupted: c.faint, settled: c.faint })[groupOf(s)];
