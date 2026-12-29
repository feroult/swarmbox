import { Stack, useRouter } from 'expo-router';
import { useGroup } from '../../src/ui/boxes';
import { Empty, Row, Screen, Section, Waiting } from '../../src/ui/parts';
import { useColors } from '../../src/ui/theme';
import { saying, t } from '../../src/ui/words';
import { branchName, colorOf, stateOf, type Tree } from '../../src/ui/worktrees';

export default function Worktrees() {
  const c = useColors();
  const router = useRouter();
  const { state, error, again } = useGroup<{ worktrees: Tree[] }>('worktrees');
  const repos = [...new Set(state?.worktrees.map((w) => w.repo_name))].sort();
  return (
    <Screen again={again}>
      <Stack.Screen options={{ title: t('worktrees') }} />
      {!state ? (error ? <Empty icon="alert" title={saying(error)} /> : <Waiting />) : !repos.length ? <Empty icon="branch" title={t('no_worktrees')} about={t('no_worktrees_about')} /> : repos.map((r) => (
        <Section key={r} title={r}>{state.worktrees.filter((w) => w.repo_name === r).map((w) => <Row key={w.worktree} dot={colorOf(w, c)} title={branchName(w)} about={[stateOf(w), ...w.agents.map((a) => a.title)].filter(Boolean).join(' · ')} next onPress={() => router.push(`/worktree/${w.worktree}`)} />)}</Section>
      ))}
    </Screen>
  );
}
