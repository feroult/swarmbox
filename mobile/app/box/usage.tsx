import { Stack } from 'expo-router';
import { useState } from 'react';
import { Pressable, Text, View } from 'react-native';
import { useGroup } from '../../src/ui/boxes';
import { Empty, Row, Screen, Section, Waiting } from '../../src/ui/parts';
import { space, TOUCH, useColors } from '../../src/ui/theme';
import { count, locale, saying, t } from '../../src/ui/words';

interface Usage { available: boolean; agent_info: Record<string, { label: string; color: string }>; rows: { agent?: string; worktree?: string; branch?: string; model?: string; models?: string[]; total_tokens: number; cost: number | null }[]; total: { total_tokens: number; cost: number | null } }
const money = (n: number | null | undefined) => (n ? t('cost', { n: n.toLocaleString(locale, { style: 'currency', currency: 'USD' }) }) : '');

function Pick<T extends string>({ all, at, onPick }: { all: [T, string][]; at: T; onPick: (v: T) => void }) {
  const c = useColors();
  return (
    <View style={{ flexDirection: 'row', marginHorizontal: space.l, backgroundColor: c.fill, borderRadius: 12, padding: 3 }}>
      {all.map(([v, label]) => <Pressable key={v} accessibilityRole="tab" accessibilityState={{ selected: v === at }} onPress={() => onPick(v)} style={{ flex: 1, minHeight: TOUCH - 6, borderRadius: 10, alignItems: 'center', justifyContent: 'center', backgroundColor: v === at ? c.card : undefined }}><Text style={{ color: v === at ? c.text : c.muted, fontSize: 15, fontWeight: v === at ? '600' : '400' }}>{label}</Text></Pressable>)}
    </View>
  );
}

export default function Page() {
  const c = useColors();
  const [since, setSince] = useState<'24h' | '7d' | '30d'>('7d');
  const [by, setBy] = useState<'agent' | 'worktree' | 'model'>('agent');
  const { state, error, again } = useGroup<Usage>('usage', `since=${since}&by=${by}`);
  const rows = [...(state?.rows ?? [])].filter((r) => r.total_tokens).sort((a, b) => b.total_tokens - a.total_tokens);
  const label = (r: Usage['rows'][number]) => (by === 'agent' ? state?.agent_info[r.agent ?? '']?.label ?? r.agent : by === 'model' ? r.model ?? r.models?.[0] : r.branch || r.worktree?.split('/').pop()) || '–';
  return (
    <Screen again={again}>
      <Stack.Screen options={{ title: t('usage') }} />
      <Pick all={[['24h', t('day_1')], ['7d', t('days_7')], ['30d', t('days_30')]]} at={since} onPick={setSince} />
      <Pick all={[['agent', t('by_agent')], ['worktree', t('by_worktree')], ['model', t('by_model')]]} at={by} onPick={setBy} />
      {!state ? (error ? <Empty icon="alert" title={saying(error)} /> : <Waiting />) : !rows.length ? <Empty icon="chart" title={t('u_none')} /> : (
        <>
          <View style={{ paddingHorizontal: space.xl }}><Text style={{ color: c.text, fontSize: 28, fontWeight: '700' }}>{t('u_tokens', { n: count(state.total.total_tokens) })}</Text><Text style={{ color: c.muted, fontSize: 16 }}>{money(state.total.cost)}</Text></View>
          <Section>{rows.slice(0, 50).map((r, i) => <Row key={i} title={label(r)} about={money(r.cost)} value={count(r.total_tokens)} />)}</Section>
        </>
      )}
    </Screen>
  );
}
