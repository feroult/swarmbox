import { Stack, useLocalSearchParams, useRouter } from 'expo-router';
import { useEffect, useMemo, useRef, useState } from 'react';
import { FlatList, KeyboardAvoidingView, Platform, Pressable, Text, View } from 'react-native';
import { useHeaderHeight } from 'expo-router/react-navigation';
import { rowsOf } from '../../src/box/conversation.ts';
import { Ask } from '../../src/ui/asks';
import { attempt, useBox, useStore } from '../../src/ui/boxes';
import { Composer } from '../../src/ui/composer';
import { Button, Empty, Icon, IconButton, Waiting } from '../../src/ui/parts';
import { sessionMenu } from '../../src/ui/session-menu';
import { agentName, colorOf, stateWords } from '../../src/ui/session-words';
import { Line as Status } from '../../src/ui/status';
import { Line, Said } from '../../src/ui/talk';
import { Terminal } from '../../src/ui/terminal';
import { space, useColors, WIDE } from '../../src/ui/theme';
import { known, saying, t } from '../../src/ui/words';

export default function Session() {
  const { id } = useLocalSearchParams<{ id: string }>();
  const box = useBox();
  const s = useStore(box.sessions).get(id);
  const status = useStore(box.status);
  if (!s) return <><Stack.Screen options={{ title: '' }} />{status === 'open' ? <Empty icon="agents" title={t('e_not_here')} /> : <><Status /><Waiting /></>}</>;
  return s.view === 'terminal' ? <Terminal s={s} /> : <Chat id={id} />;
}

function Chat({ id }: { id: string }) {
  const c = useColors();
  const box = useBox();
  const router = useRouter();
  const top = useHeaderHeight();
  const s = useStore(box.sessions).get(id)!;
  const hello = useStore(box.hello);
  const sending = useStore(box.sending)[id] ?? [];
  const followed = useMemo(() => box.conversation(id), [box, id]);
  useEffect(() => followed.leave, [followed]);
  const talk = useStore(followed.store);
  const error = useStore(followed.error);
  const rows = useMemo(() => rowsOf(talk?.items ?? []).reverse(), [talk?.items]);
  const [reading, setReading] = useState(false); // further up: what comes does not move what is read
  const list = useRef<FlatList>(null);
  const loading = useRef(false);
  const agent = hello?.agents.find((a) => a.id === s.agent);
  const mode = agent?.modes.find((m) => m.id === talk?.live.mode);
  const context = talk?.live.context;
  const older = async () => { if (loading.current || !talk?.older) return; loading.current = true; await box.older(id).catch(() => {}); loading.current = false; };
  const stop = () => attempt(() => box.does(id, 'stop'));
  return (
    <KeyboardAvoidingView style={{ flex: 1, backgroundColor: c.bg }} behavior={Platform.OS === 'ios' ? 'padding' : undefined} keyboardVerticalOffset={top}>
      <Stack.Screen options={{
        headerTitle: () => <View style={{ alignItems: Platform.OS === 'ios' ? 'center' : 'flex-start', maxWidth: 230 }}><Text numberOfLines={1} accessibilityRole="header" style={{ color: c.text, fontSize: 17, fontWeight: '600' }}>{s.title || agentName(hello, s.agent)}</Text><View style={{ flexDirection: 'row', alignItems: 'center', gap: 5 }}><View style={{ width: 7, height: 7, borderRadius: 4, backgroundColor: colorOf(s, c) }} /><Text numberOfLines={1} style={{ color: c.muted, fontSize: 13 }}>{agentName(hello, s.agent)} · {stateWords(s)}</Text></View></View>,
        headerRight: () => <IconButton name="more" label={t('more')} onPress={() => sessionMenu(box, s, router, talk?.live ?? null)} />,
      }} />
      <Status />
      {!talk ? (error ? <Empty icon="alert" title={saying({ code: error })} /> : <Waiting />) : (
        <FlatList
          ref={list} inverted data={rows} keyExtractor={(r) => r.key} style={{ flex: 1 }} keyboardDismissMode="interactive" keyboardShouldPersistTaps="handled"
          contentContainerStyle={{ width: '100%', maxWidth: WIDE, alignSelf: 'center', padding: space.l, gap: space.l, flexGrow: rows.length ? undefined : 1 }}
          onScroll={(e) => setReading(e.nativeEvent.contentOffset.y > 300)} scrollEventThrottle={100} maintainVisibleContentPosition={reading ? { minIndexForVisible: 1 } : undefined}
          onEndReached={older} onEndReachedThreshold={0.6}
          ListHeaderComponent={
            <View style={{ gap: space.l }}>
              {talk.live.turn && !talk.asks.length && !(rows[0]?.type === 'work' && rows[0].live) ? <Text style={{ color: c.muted, fontSize: 15 }}>{t(talk.live.activity === 'thinking' ? 'thinking' : 'doing')}</Text> : null}
              {talk.asks.map((a) => <Ask key={a.id} session={id} ask={a} />)}
              {talk.queue.map((q) => <Said key={q.message_id} text={q.text} foot={`${t('queued')} · ${t('take_back')}`} onPress={() => attempt(() => box.does(id, 'unqueue', { message_id: q.message_id }))} />)}
              {sending.map((m) => <Said key={m.id} text={m.text || t('pictures', { n: m.images })} bad={Boolean(m.failed)} foot={m.failed ? `${t('not_sent')}. ${saying({ code: m.failed })} ${t('retry')}` : t('sending')} onPress={m.failed ? () => attempt(() => box.again(id, m.id)) : undefined} />)}
              {s.state === 'login_needed' || s.state === 'failed' ? <View style={{ backgroundColor: c.badTint, borderRadius: 14, padding: space.l, gap: space.m }}><Text style={{ color: c.text, fontSize: 16 }}>{s.state === 'failed' ? s.problem?.message : t('login_about')}</Text>{s.state === 'login_needed' ? <Button title={t('logins')} onPress={() => router.push('/box/logins')} /> : null}</View> : null}
            </View>
          }
          ListFooterComponent={talk.older ? <Pressable accessibilityRole="button" onPress={older} style={{ minHeight: 44, alignItems: 'center', justifyContent: 'center' }}><Text style={{ color: c.accent, fontSize: 15 }}>{t('older')}</Text></Pressable> : undefined}
          ListEmptyComponent={talk.asks.length || sending.length ? undefined : <View style={{ flex: 1, justifyContent: 'center' }}><Empty icon="agents" title={t('begin')} /></View>}
          renderItem={({ item }) => <Line row={item} session={id} again={(text) => attempt(() => box.say(id, text))} />}
        />
      )}
      {reading ? <Pressable accessibilityRole="button" accessibilityLabel={t('now')} onPress={() => list.current?.scrollToOffset({ offset: 0, animated: true })} style={{ position: 'absolute', right: space.l, bottom: 110, width: 44, height: 44, borderRadius: 22, backgroundColor: c.raised, borderWidth: 1, borderColor: c.line, alignItems: 'center', justifyContent: 'center' }}><Icon name="down" size={20} color={c.accent} /></Pressable> : null}
      {/* a message wakes it too: what is written below goes on with it */}
      {s.state === 'parked' ? <View style={{ padding: space.l, gap: space.m, backgroundColor: c.card }}><Text style={{ color: c.muted, textAlign: 'center' }}>{t(s.parked_for === 'interrupted' ? 'interrupted_about' : 'settled_about')}</Text><Button title={t('resume')} onPress={() => attempt(() => box.does(id, 'resume'))} /></View> : null}
      <Composer place={id} hint={t('message')} pictures={agent?.can.includes('images')} busy={Boolean(talk?.live.turn)} onStop={stop} disabled={!talk}
        onSend={(text, { images }) => attempt(() => box.say(id, text, { images }))}
        extra={mode || context ? <View style={{ flexDirection: 'row', justifyContent: 'space-between', paddingHorizontal: space.m, paddingBottom: space.xs }}><Text style={{ color: c.faint, fontSize: 13 }}>{mode ? known(`m_${mode.role}`, mode.name) : ''}</Text><Text style={{ color: c.faint, fontSize: 13 }}>{context ? t('context', { n: Math.round((100 * context.used) / context.size) }) : ''}</Text></View> : null} />
    </KeyboardAvoidingView>
  );
}
