import { Stack, useLocalSearchParams } from 'expo-router';
import { useEffect, useMemo } from 'react';
import { FlatList, KeyboardAvoidingView, Platform, Text, View } from 'react-native';
import { useHeaderHeight } from 'expo-router/react-navigation';
import { threadName } from '../../src/box/bots.ts';
import { askText, choose, sure } from '../../src/ui/asking';
import { attempt, useBox, useStore } from '../../src/ui/boxes';
import { Composer } from '../../src/ui/composer';
import { Empty, IconButton, Waiting } from '../../src/ui/parts';
import { Line } from '../../src/ui/status';
import { Said } from '../../src/ui/talk';
import { space, useColors, WIDE } from '../../src/ui/theme';
import { Turn, Wish } from '../../src/ui/turns';
import { saying, t } from '../../src/ui/words';

export default function Thread() {
  const { id, thread: named } = useLocalSearchParams<{ id: string; thread?: string }>();
  const c = useColors();
  const box = useBox();
  const top = useHeaderHeight();
  const followed = useMemo(() => box.bot(id), [box, id]);
  useEffect(() => followed.leave, [followed]);
  const view = useStore(followed.store);
  const writing = useStore(followed.writing);
  const error = useStore(followed.error);
  const thread = view?.threads.find((x) => x.id === named) ?? view?.threads.find((x) => x.asks.length) ?? view?.threads.find((x) => x.id === 'default') ?? view?.threads[0];
  const at = thread?.id ?? named ?? 'default';
  const turns = useMemo(() => { const mine = new Set(thread?.turns); return (view?.turns ?? []).filter((x) => mine.has(x.id) && x.state !== 'queued' && !x.quiet).reverse(); }, [view, thread]);
  const busy = thread?.state === 'working' || thread?.state === 'waiting';
  const menu = async () => {
    const what = await choose({ title: threadName(thread, view!.bot), choices: [{ label: t('rename'), value: 'rename' }, { label: t('new_conversation'), value: 'new' }, ...(at === 'default' ? [] : [{ label: t('archive'), value: 'archive' }]), { label: t('clear'), value: 'clear', destructive: true }] });
    if (what === 'rename') { const name = await askText({ title: t('rename'), value: thread?.name }); if (name) await attempt(() => box.careful('', (how) => box.door.patch(`/bots/v1/bots/${id}/threads/${at}`, { name }, how))); }
    if (what === 'new') { const name = await askText({ title: t('new_conversation') }); if (name) await attempt(() => box.toBot(id, 'threads', { name, scope: null, autonomy: null })); }
    if (what === 'archive' || (what === 'clear' && await sure({ title: t('clear'), action: t('clear'), destructive: true }))) await attempt(() => box.toBot(id, `threads/${at}/actions`, { action: what }));
  };
  return (
    <KeyboardAvoidingView style={{ flex: 1, backgroundColor: c.bg }} behavior={Platform.OS === 'ios' ? 'padding' : undefined} keyboardVerticalOffset={top}>
      <Stack.Screen options={{ title: view ? threadName(thread, view.bot) : '', headerRight: view ? () => <IconButton name="more" label={t('more')} onPress={menu} /> : undefined }} />
      <Line />
      {!view ? (error ? <Empty icon="alert" title={saying({ code: error })} /> : <Waiting />) : (
        <FlatList inverted data={turns} keyExtractor={(x) => x.id} style={{ flex: 1 }} keyboardDismissMode="interactive" keyboardShouldPersistTaps="handled" contentContainerStyle={{ width: '100%', maxWidth: WIDE, alignSelf: 'center', padding: space.l, gap: space.xl, flexGrow: turns.length ? undefined : 1 }}
          ListHeaderComponent={<View style={{ gap: space.l }}>{thread?.asks.map((a) => <Wish key={a.id} bot={id} ask={a} />)}{thread?.queue.map((q) => <Said key={q.turn_id} text={q.text} foot={t('in_line')} />)}{view.bot.problem ? <Text style={{ color: c.warn, fontSize: 15 }}>{t('not_ready')}: {view.bot.problem.message}</Text> : null}</View>}
          ListEmptyComponent={thread?.asks.length || thread?.queue.length ? undefined : <View style={{ flex: 1, justifyContent: 'center' }}><Empty icon="bots" title={t('say_to', { name: view.bot.name })} about={view.bot.about} /></View>}
          renderItem={({ item }) => <Turn turn={item} writing={writing?.turn === item.id ? writing : null} />} />
      )}
      <Composer place={`${id}.${at}`} hint={t('say_to', { name: view?.bot.name ?? '' })} busy={busy} disabled={!view?.bot.installed} onStop={() => attempt(() => box.toBot(id, `threads/${at}/actions`, { action: 'stop', turn_id: thread?.turn_id ?? null }))}
        onSend={(text, { spoken }) => attempt(() => box.toBot(id, `threads/${at}/messages`, { text, spoken, command: null }))} />
    </KeyboardAvoidingView>
  );
}
