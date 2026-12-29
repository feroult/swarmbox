import { Stack, useRouter } from 'expo-router';
import { View } from 'react-native';
import { attempt, useBox, useGroup } from '../../src/ui/boxes';
import { Button, Empty, Row, Screen, Section, Waiting } from '../../src/ui/parts';
import { space } from '../../src/ui/theme';
import { saying, t, when } from '../../src/ui/words';

const HOLD = 'phone';
/** Whether the box may sleep, and what keeps it from it. */
export default function Page() {
  const box = useBox();
  const router = useRouter();
  const { state, error, again } = useGroup('power');
  const act = (action: string, target: string, args = {}) => attempt(async () => { await box.act('power', action, target, args, t('power')); await again(); });
  if (!state) return <Screen><Stack.Screen options={{ title: t('power') }} />{error ? <Empty icon="alert" title={saying(error)} /> : <Waiting />}</Screen>;
  const held = state.asked.some((a) => a.id === HOLD);
  const others = state.asked.filter((a) => a.id !== HOLD);
  return (
    <Screen again={again}>
      <Stack.Screen options={{ title: t('power') }} />
      {state.awake.length ? <Section title={t('awake_by')}>{state.awake.map((a, i) => <Row key={i} title={a.what} about={a.until ? t('until', { when: when(a.until) }) : undefined} next={Boolean(a.session_id)} onPress={a.session_id ? () => router.push(`/session/${a.session_id}`) : undefined} />)}</Section> : <Empty icon="moon" title={t('may_sleep')} about={state.last_sleep ? t('slept', { when: when(state.last_sleep.from) }) : undefined} />}
      {state.next_wake ? <Section title={t('wakes')}><Row icon="clock" title={state.next_wake.what} value={when(state.next_wake.at)} /></Section> : null}
      {others.length ? <Section title={t('asked_for')}>{others.map((a) => <Row key={a.id} title={a.what || a.id} about={when(a.at ?? a.until)} onPress={() => act('release', a.id)} value={t('end')} />)}</Section> : null}
      <View style={{ paddingHorizontal: space.l }}>{held ? <Button kind="plain" title={t('let_go')} onPress={() => act('release', HOLD)} /> : <Button title={t('hold_2h')} onPress={() => act('hold', HOLD, { for_s: 7200, why: t('hold_2h') })} />}</View>
    </Screen>
  );
}
