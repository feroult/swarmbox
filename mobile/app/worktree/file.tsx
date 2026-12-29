import { Stack, useLocalSearchParams } from 'expo-router';
import { View } from 'react-native';
import { useGroup } from '../../src/ui/boxes';
import { Diff } from '../../src/ui/markdown';
import { Empty, Screen, Waiting } from '../../src/ui/parts';
import { space } from '../../src/ui/theme';
import { saying, t } from '../../src/ui/words';

/** What changed in one file of a branch. */
export default function File() {
  const { id, file } = useLocalSearchParams<{ id: string; file: string }>();
  const { state, error } = useGroup<{ diff: string; truncated?: boolean }>('worktrees/diff', `worktree=${id}&file=${encodeURIComponent(file)}`);
  const lines = state?.diff.split('\n') ?? [];
  const from = lines.findIndex((l) => l.startsWith('@@'));
  return (
    <Screen>
      <Stack.Screen options={{ title: file.split('/').pop() }} />
      {!state ? (error ? <Empty icon="alert" title={saying(error)} /> : <Waiting />) : from < 0 ? <Empty icon="info" title={t('binary')} /> : <View style={{ paddingHorizontal: space.s }}><Diff title={file} lines={lines.slice(from)} /></View>}
    </Screen>
  );
}
