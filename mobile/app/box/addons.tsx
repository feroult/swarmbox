import { Stack } from 'expo-router';
import { useEffect } from 'react';
import type { BoxGroups } from '../../src/box/contracts.ts';
import { choose, sure } from '../../src/ui/asking';
import { attempt, useBox, useGroup, useStore } from '../../src/ui/boxes';
import { Empty, Row, Screen, Section, Waiting } from '../../src/ui/parts';
import { saying, t } from '../../src/ui/words';

type Addon = BoxGroups['addons']['addons'][number];
export default function Addons() {
  const box = useBox();
  const jobs = [...useStore(box.jobs).values()].filter((j) => j.kind.startsWith('addons.'));
  const { state, error, again } = useGroup('addons');
  const ended = jobs.filter((j) => j.state !== 'running').length;
  useEffect(() => { if (ended) again(); }, [ended]);
  const press = (a: Addon) => async () => {
    const what = await choose({ title: a.name, about: a.description, choices: [...(a.installed ? [] : [{ label: t('install'), value: 'install' }]), ...(a.can_update ? [{ label: t('update'), value: 'update' }] : []), ...(a.can_remove ? [{ label: t('remove'), value: 'remove', destructive: true }] : [])] });
    if (!what || (what === 'remove' && !(await sure({ title: t('remove_addon', { name: a.name }), action: t('remove'), destructive: true })))) return;
    await attempt(() => box.act('addons', what, a.name, {}, `${t(what as 'install')}: ${a.name}`));
  };
  const row = (a: Addon) => {
    const job = jobs.find((j) => j.target === a.name && j.state === 'running');
    const can = !a.installed || a.can_update || a.can_remove;
    return <Row key={a.name} title={a.name} busy={Boolean(job)} about={job ? job.progress || t('installing') : a.description} value={a.update_available ? t('update') : a.version ?? undefined} next={can} onPress={can ? press(a) : undefined} />;
  };
  const failed = jobs.filter((j) => j.state === 'failed').pop();
  return (
    <Screen again={again}>
      <Stack.Screen options={{ title: t('addons') }} />
      {!state ? (error ? <Empty icon="alert" title={saying(error)} /> : <Waiting />) : (
        <>
          <Section title={t('installed')} foot={failed ? `${failed.target}: ${failed.problem?.message}` : undefined}>{state.addons.filter((a) => a.installed).map(row)}</Section>
          {state.addons.some((a) => !a.installed) ? <Section title={t('available')}>{state.addons.filter((a) => !a.installed).map(row)}</Section> : null}
        </>
      )}
    </Screen>
  );
}
