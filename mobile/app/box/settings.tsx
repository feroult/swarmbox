import { Stack } from 'expo-router';
import { useBox, useGroup } from '../../src/ui/boxes';
import { Empty, Screen, Section, Waiting } from '../../src/ui/parts';
import { type Setting, SettingRow } from '../../src/ui/settings';
import { saying, t } from '../../src/ui/words';

const NOTED = ['language.seen']; // what the box writes by itself
export default function Settings() {
  const box = useBox();
  const { state, error, again } = useGroup<{ revision: string; items: Setting[] }>('settings');
  const set = async (values: object) => { try { await box.act('settings', 'set', null, { revision: state!.revision, values }, t('settings')); } finally { await again(); } };
  const items = state?.items.filter((s) => !NOTED.includes(s.id)) ?? [];
  const mine = items.filter((s) => s.effect !== 'host');
  const host = items.filter((s) => s.effect === 'host');
  return (
    <Screen again={again}>
      <Stack.Screen options={{ title: t('settings') }} />
      {!state ? (error ? <Empty icon="alert" title={saying(error)} /> : <Waiting />) : (
        <>
          <Section>{mine.map((s) => <SettingRow key={s.id} s={s} onSet={set} />)}</Section>
          {host.length ? <Section title={t('set_host')}>{host.map((s) => <SettingRow key={s.id} s={s} onSet={set} />)}</Section> : null}
        </>
      )}
    </Screen>
  );
}
