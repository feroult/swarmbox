import { Stack, useLocalSearchParams, useRouter } from 'expo-router';
import { useState } from 'react';
import { View } from 'react-native';
import { sure } from '../../src/ui/asking';
import { useBox, useDoing, useGroup } from '../../src/ui/boxes';
import { Button, Empty, Row, Screen, Section, ToggleRow, Waiting } from '../../src/ui/parts';
import { space, useColors } from '../../src/ui/theme';
import { saying, t } from '../../src/ui/words';
import { branchName, colorOf, stateOf, type Tree } from '../../src/ui/worktrees';

/** A branch: what is in it, and bringing it into its base. */
export default function Worktree() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const c = useColors();
  const box = useBox();
  const router = useRouter();
  const [doing, act] = useDoing();
  const { state: w, error, again } = useGroup<Tree>('worktrees/status', `worktree=${id}`);
  const [how, setHow] = useState({ squash: false, clean: false, verify: false, push: false });
  if (!w) return <Screen><Stack.Screen options={{ title: '' }} />{error ? <Empty icon="alert" title={saying(error)} /> : <Waiting />}</Screen>;
  const { base } = w;
  const send = (action: string, args = {}, done?: string) => act(async () => { await box.act('worktrees', action, id, args, `${action === 'merge' ? t('merge', { base }) : action === 'remove' ? t('remove_worktree') : t('changes')}: ${branchName(w)}`); if (!((action === 'merge' && how.clean) || action === 'remove')) await again(); }, done);
  const gone = () => { if (router.canGoBack()) router.back(); else router.replace('/'); };
  const session = w.agents[0]?.session ?? null;
  const conflict = w.ahead > 0 && w.conflict_files?.length > 0;
  const loses = w.dirty || (w.ahead > 0 && !w.landed);
  const why = conflict ? w.conflict_files.join('\n') : w.main_dirty && w.ahead ? t('base_dirty', { base }) : w.merge_block ? t('blocked') : undefined;
  return (
    <Screen again={again}>
      <Stack.Screen options={{ title: branchName(w) }} />
      <Section title={w.repo_name} foot={why}>
        <Row dot={colorOf(w, c)} title={stateOf(w)} />
        {w.agents.map((a) => <Row key={a.session} icon="agents" title={a.title || t('agent')} next onPress={() => router.push(`/session/${a.session}`)} />)}
      </Section>
      <View style={{ paddingHorizontal: space.l, gap: space.m }}>
        {w.waiting ? <Button kind="plain" busy={doing} title={t('cancel_merge')} onPress={() => send('cancel_merge')} /> : (
          <>
            {w.dirty && session ? <Button busy={doing} title={t('commit_merge')} onPress={() => send('commit', { session, then: how })} /> : null}
            {w.dirty && session ? <Button kind="plain" busy={doing} title={t('commit')} onPress={() => send('commit', { session, then: null })} /> : null}
            {conflict && session ? <Button busy={doing} title={t('resolve')} onPress={() => send('resolve', { session })} /> : null}
            {!w.dirty && w.ahead > 0 && w.can_merge ? <Button busy={doing} title={t('merge', { base })} onPress={async () => { if (await send('merge', how, t('merged')) && how.clean) gone(); }} /> : null}
            {w.behind > 0 && !w.dirty && !conflict ? <Button kind="plain" busy={doing} title={t('sync', { base })} onPress={() => send('sync')} /> : null}
          </>
        )}
      </View>
      {!w.waiting && (w.ahead > 0 || (w.dirty && session)) ? (
        <Section title={t('merge_opts')}>
          <ToggleRow title={t('squash')} value={how.squash} onChange={(squash) => setHow({ ...how, squash })} />
          <ToggleRow title={t('clean')} value={how.clean} onChange={(clean) => setHow({ ...how, clean })} />
          <ToggleRow title={t('verify')} about={w.verify_cmd ?? undefined} value={how.verify} onChange={(verify) => setHow({ ...how, verify, push: verify && how.push })} />
          {how.verify ? <ToggleRow title={t('push')} value={how.push} onChange={(push) => setHow({ ...how, push })} /> : null}
        </Section>
      ) : null}
      {w.files?.length ? <Section title={`${t('files')} · +${w.diff_stat?.insertions ?? 0} −${w.diff_stat?.deletions ?? 0}`} foot={w.diff_stat && w.diff_stat.files > w.files.length ? t('more_files', { n: w.diff_stat.files - w.files.length }) : undefined}>{w.files.map((f) => <Row key={f.path} mono title={f.path} value={f.added == null ? f.status : `+${f.added} −${f.deleted ?? 0}`} next onPress={() => router.push({ pathname: '/worktree/file', params: { id, file: f.path } })} />)}</Section> : null}
      {w.commits?.length ? <Section title={t('commits')}>{w.commits.map((k) => <Row key={k.sha} title={k.subject} about={k.rel_time} />)}</Section> : null}
      <Section foot={loses ? t('remove_loses') : undefined}><Row destructive disabled={doing} title={t('remove_worktree')} onPress={async () => { if (await sure({ title: t('remove_worktree'), about: `${t('remove_about')}${loses ? ` ${t('remove_loses')}` : ''}`, action: t('remove'), destructive: true }) && await send('remove', { force: loses })) gone(); }} /></Section>
    </Screen>
  );
}
