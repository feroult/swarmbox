import { useRouter } from 'expo-router';
import { useBox, useGroup, useStore } from '../../../src/ui/boxes';
import { type IconName, Row, Screen, Section } from '../../../src/ui/parts';
import { Line } from '../../../src/ui/status';
import { size, t } from '../../../src/ui/words';

export default function BoxTab() {
  const box = useBox();
  const router = useRouter();
  const jobs = useStore(box.jobs);
  const me = useStore(box.me);
  const trees = useGroup<{ worktrees: { empty: boolean }[] }>('worktrees');
  const previews = useGroup('previews');
  const storage = useGroup<{ disk?: { free: number; level: string } }>('storage' as string);
  const about = useGroup('box');
  const running = [...jobs.values()].filter((j) => j.state === 'running').length;
  const shared = previews.state?.previews.filter((p) => p.shared).length;
  const page = (icon: IconName, title: string, path: string, value?: string | number | null, warn = false) => <Row key={path} icon={warn ? 'alert' : icon} title={title} value={value ? String(value) : undefined} next onPress={() => router.push(path as '/box/power')} />;
  return (
    <Screen again={() => Promise.all([box.open(), trees.again(), previews.again(), storage.again(), about.again()])}>
      <Line />
      <Section title={t('work')}>
        {page('branch', t('worktrees'), '/worktree', trees.state?.worktrees.filter((w) => !w.empty).length)}
        {page('globe', t('previews'), '/box/previews', shared)}
        {page('work', t('jobs'), '/box/jobs', running)}
      </Section>
      <Section title={t('system')}>
        {page('key', t('logins'), '/box/logins')}
        {page('puzzle', t('addons'), '/box/addons')}
        {page('chart', t('usage'), '/box/usage')}
        {page('disk', t('storage'), '/box/storage', storage.state?.disk ? size(storage.state.disk.free) : null, ['low', 'critical'].includes(storage.state?.disk?.level ?? ''))}
        {page('moon', t('power'), '/box/power')}
        {page('gear', t('settings'), '/box/settings')}
        {page('info', t('about'), '/box/about', (about.state as { update?: { newer?: boolean; latest?: string } } | null)?.update?.newer ? t('update') : null)}
      </Section>
      <Section title={t('this_phone')}>{page('phone', me?.name ?? t('this_phone'), '/box/phone')}</Section>
    </Screen>
  );
}
