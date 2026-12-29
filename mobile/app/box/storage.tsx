import { Stack } from 'expo-router';
import { Text, View } from 'react-native';
import { sure } from '../../src/ui/asking';
import { attempt, useBox, useGroup, useStore } from '../../src/ui/boxes';
import { Button, Empty, Row, Screen, Section, Waiting } from '../../src/ui/parts';
import { space, useColors } from '../../src/ui/theme';
import { known, saying, size, t } from '../../src/ui/words';

interface Storage { disk: { total: number; used: number; free: number; percent: number; level: string }; buckets: Record<string, { size: number; reclaimable: number }>; actions: { id: string; reclaimable: number; available: boolean; safe: boolean }[] }

export default function Page() {
  const c = useColors();
  const box = useBox();
  const { state, error, again } = useGroup<Storage>('storage');
  const cleaning = [...useStore(box.jobs).values()].some((j) => j.kind === 'storage.clean' && j.state === 'running');
  const clean = async (target: string, what: string) => { if (await sure({ title: target === 'safe' ? t('clean_up') : t('clean_of', { what }), about: t('loses_nothing'), action: t('clear') })) await attempt(() => box.act('storage', 'clean', target, {}, t('clean_up'))); };
  if (!state) return <Screen><Stack.Screen options={{ title: t('storage') }} />{error ? <Empty icon="alert" title={saying(error)} /> : <Waiting />}</Screen>;
  const name = (id: string) => known(`s_${id}`, id);
  const safe = state.actions.find((a) => a.id === 'safe') ?? { reclaimable: state.actions.filter((a) => a.safe).reduce((n, a) => n + a.reclaimable, 0) };
  const color = state.disk.level === 'critical' ? c.bad : state.disk.level === 'low' ? c.warn : c.accent;
  return (
    <Screen again={again}>
      <Stack.Screen options={{ title: t('storage') }} />
      <View style={{ paddingHorizontal: space.xl, gap: space.s }}>
        <Text style={{ color: c.text, fontSize: 17 }}>{t('free_of', { free: size(state.disk.free), total: size(state.disk.total) })}</Text>
        <View accessibilityRole="progressbar" accessibilityValue={{ min: 0, max: 100, now: Math.round(state.disk.percent) }} style={{ height: 10, borderRadius: 5, backgroundColor: c.fill, overflow: 'hidden' }}><View style={{ width: `${Math.min(100, state.disk.percent)}%`, height: 10, backgroundColor: color }} /></View>
      </View>
      <Section>{Object.entries(state.buckets).filter(([, b]) => b?.size).sort(([, a], [, b]) => b.size - a.size).map(([id, b]) => {
        const can = state.actions.find((a) => a.id === id && a.available && a.reclaimable > 0);
        return <Row key={id} title={name(id)} about={can ? t('can_clean', { n: size(can.reclaimable) }) : undefined} value={size(b.size)} next={Boolean(can)} disabled={cleaning && Boolean(can)} onPress={can ? () => clean(id, name(id)) : undefined} />;
      })}</Section>
      {safe.reclaimable > 0 || cleaning ? <View style={{ paddingHorizontal: space.l }}><Button title={`${t('clean_up')} · ${size(safe.reclaimable)}`} busy={cleaning} onPress={() => clean('safe', '')} /></View> : null}
    </Screen>
  );
}
