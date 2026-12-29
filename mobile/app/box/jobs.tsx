import { Stack } from 'expo-router';
import { useEffect } from 'react';
import type { BoxJobList } from '../../src/box/contracts.ts';
import { attempt, useBox, useStore } from '../../src/ui/boxes';
import { Button, Empty, Row, Screen, Section } from '../../src/ui/parts';
import { ago, known, t } from '../../src/ui/words';

/** The long works of the box. What ends while this is open stays on it. */
export default function Jobs() {
  const box = useBox();
  const jobs = useStore(box.jobs);
  const again = async () => { const o = await box.door.get<BoxJobList>('/box/v1/jobs'); box.jobs.set(new Map(o.jobs.map((j) => [j.id, j]))); };
  useEffect(() => { attempt(again); }, [box]);
  const all = [...jobs.values()].sort((a, b) => (a.started_at < b.started_at ? 1 : -1));
  const name = (kind: string) => { const [group, action] = kind.split('.') as [string, string]; return `${known(group, group)}: ${known(action, action.replace(/_/g, ' '))}`; };
  return (
    <Screen again={again}>
      <Stack.Screen options={{ title: t('jobs') }} />
      {all.length ? all.map((j) => (
        <Section key={j.id} foot={j.state === 'failed' ? j.problem?.message : undefined}>
          <Row busy={j.state === 'running'} title={`${name(j.kind)}${j.target ? ` · ${j.target.split('/').pop()}` : ''}`} about={j.state === 'running' ? j.progress : j.message} value={j.state === 'running' ? undefined : `${t(`j_${j.state}`)} · ${ago(j.ended_at)}`} />
          {j.state === 'running' && j.stoppable ? <Button kind="bad" title={t('stop')} onPress={() => attempt(() => box.stopJob(j.id, `${t('stop')}: ${name(j.kind)}`))} /> : null}
        </Section>
      )) : <Empty icon="work" title={t('no_jobs')} about={t('no_jobs_about')} />}
    </Screen>
  );
}
