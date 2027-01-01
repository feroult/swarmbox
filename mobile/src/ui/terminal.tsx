/** A session that is a terminal: what its screen shows, read again while it is looked at, a line to type and the keys a telephone does not have. */
import { Stack, useRouter } from 'expo-router';
import { useCallback, useEffect, useRef, useState } from 'react';
import { KeyboardAvoidingView, Platform, Pressable, ScrollView, type ScrollViewInstance, Text, View } from 'react-native';
import { useHeaderHeight } from 'expo-router/react-navigation';
import type { BoxSession } from '../box/contracts.ts';
import { attempt, useBox, useStore } from './boxes';
import { Composer } from './composer';
import { Button, Empty, IconButton, Waiting } from './parts';
import { feel } from './phone';
import { sessionMenu } from './session-menu';
import { agentName, stateWords } from './session-words';
import { Line } from './status';
import { MONO, space, useColors } from './theme';
import { saying, t } from './words';

const KEYS = [['esc', '{Esc}'], ['tab', '{Tab}'], ['^C', '{C-c}'], ['↑', '{Up}'], ['↓', '{Down}'], ['←', '{Left}'], ['→', '{Right}'], ['⏎', '{Enter}'], ['^D', '{C-d}'], ['^R', '{C-r}'], ['^L', '{C-l}'], ['^Z', '{C-z}']] as const;
const SLOW_MS = 3000;
const FAST_MS = 400;

export function Terminal({ s }: { s: BoxSession }) {
  const c = useColors();
  const box = useBox();
  const router = useRouter();
  const top = useHeaderHeight();
  const hello = useStore(box.hello);
  const status = useStore(box.status);
  const mine = useStore(box.me)?.permissions.includes('terminals');
  const [text, setText] = useState<string | null>(null);
  const [error, setError] = useState<unknown>(null);
  const fast = useRef(0); // until then it is read often: something was typed
  const view = useRef<ScrollViewInstance>(null);
  const end = useRef(true);
  const look = useCallback(async () => {
    try { const o = await box.door.get<{ state: { text: string } }>(`/box/v1/screens/text?session=${s.id}&lines=400`, { background: Date.now() > fast.current }); setText(o.state.text.replace(/\s+$/, '')); setError(null); } catch (err) { setError(err); }
  }, [box, s.id]);
  useEffect(() => {
    if (status !== 'open' || s.state === 'parked') return;
    let on = true;
    let timer: ReturnType<typeof setTimeout>;
    const go = async () => { await look(); if (on) timer = setTimeout(go, Date.now() < fast.current ? FAST_MS : SLOW_MS); };
    go();
    return () => { on = false; clearTimeout(timer); };
  }, [look, status, s.state]);
  const press = (keys: string) => { fast.current = Date.now() + 5000; end.current = true; return attempt(async () => { await box.act('screens', 'keys', s.id, { text: keys }); await look(); }); };
  const run = (line: string) => { fast.current = Date.now() + 8000; end.current = true; return attempt(async () => { await box.say(s.id, line); await look(); }); };
  return (
    <KeyboardAvoidingView style={{ flex: 1, backgroundColor: c.bg }} behavior={Platform.OS === 'ios' ? 'padding' : undefined} keyboardVerticalOffset={top}>
      <Stack.Screen options={{ title: s.title || agentName(hello, s.agent), headerRight: () => <IconButton name="more" label={t('more')} onPress={() => sessionMenu(box, s, router, null)} /> }} />
      <Line />
      {s.state === 'parked' ? <View style={{ flex: 1, justifyContent: 'center', padding: space.xl, gap: space.l }}><Empty icon="terminal" title={stateWords(s)} about={t(s.parked_for === 'interrupted' ? 'interrupted_about' : 'settled_about')} /><Button title={t('resume')} onPress={() => attempt(() => box.does(s.id, 'resume'))} /></View>
        : text === null ? (error ? <Empty icon="alert" title={saying(error)} /> : <Waiting />) : (
          <ScrollView ref={view} style={{ flex: 1, backgroundColor: c.code }} contentContainerStyle={{ padding: space.m }} keyboardDismissMode="interactive" scrollEventThrottle={100} onContentSizeChange={() => { if (end.current) view.current?.scrollToEnd({ animated: false }); }}
            onScroll={({ nativeEvent: e }) => { end.current = e.contentOffset.y + e.layoutMeasurement.height > e.contentSize.height - 60; }}>
            <ScrollView horizontal><Text selectable accessibilityLabel={stateWords(s)} style={{ color: c.text, fontFamily: MONO, fontSize: 12, lineHeight: 17 }}>{text}</Text></ScrollView>
          </ScrollView>
        )}
      {mine && s.state !== 'parked' ? <>
        <ScrollView horizontal keyboardShouldPersistTaps="always" showsHorizontalScrollIndicator={false} style={{ flexGrow: 0, backgroundColor: c.card }} contentContainerStyle={{ gap: space.s, padding: space.s }}>
          {KEYS.map(([label, keys]) => <Pressable key={label} accessibilityRole="button" accessibilityLabel={label} onPress={() => { feel.tap(); press(keys); }} style={({ pressed }) => ({ minWidth: 46, height: 40, borderRadius: 10, alignItems: 'center', justifyContent: 'center', paddingHorizontal: space.m, backgroundColor: pressed ? c.tint : c.fill })}><Text style={{ color: c.text, fontSize: 15, fontFamily: MONO }}>{label}</Text></Pressable>)}
        </ScrollView>
        <Composer place={s.id} hint={t(s.agent ? 'message' : 'message_terminal')} mono={!s.agent} onSend={run} />
      </> : null}
    </KeyboardAvoidingView>
  );
}
