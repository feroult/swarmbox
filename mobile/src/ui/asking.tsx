/** Asking the person something in the middle of the way: a choice, a line of text, whether they are sure. The system's own where it has one. */
import { useEffect, useState, useSyncExternalStore } from 'react';
import { ActionSheetIOS, Alert, KeyboardAvoidingView, Modal, Platform, Pressable, ScrollView, StyleSheet, Text, TextInput, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { Store } from '../box/store.ts';
import { space, TOUCH, useColors, WIDE } from './theme';
import { t } from './words';

export interface Choice<T> { label: string; value: T; about?: string; on?: boolean; destructive?: boolean }
type Asked =
  | { kind: 'choose'; title: string; about?: string; choices: Choice<unknown>[]; end: (v: unknown) => void }
  | { kind: 'text'; title: string; about?: string; value: string; secret?: boolean; empty?: boolean; action: string; end: (v: string | null) => void }
  | { kind: 'sure'; title: string; about?: string; action: string; destructive?: boolean; end: (v: boolean) => void };
const asked = new Store<Asked | null>(null);
const said = new Store<{ text: string; bad: boolean } | null>(null);

/** One of several; null when none. */
export function choose<T>({ title, about, choices }: { title: string; about?: string; choices: Choice<T>[] }): Promise<T | null> {
  return new Promise((end) => {
    if (Platform.OS === 'ios' && !choices.some((c) => c.about)) {
      ActionSheetIOS.showActionSheetWithOptions({ title, message: about, options: [...choices.map((c) => (c.on ? `✓ ${c.label}` : c.label)), t('cancel')], cancelButtonIndex: choices.length, destructiveButtonIndex: choices.flatMap((c, i) => (c.destructive ? [i] : [])) }, (i) => end(choices[i]?.value ?? null));
    } else asked.set({ kind: 'choose', title, about, choices, end: end as (v: unknown) => void });
  });
}
export const askText = ({ title, about, value = '', secret, empty, action = t('save') }: { title: string; about?: string; value?: string; secret?: boolean; empty?: boolean; action?: string }): Promise<string | null> => new Promise((end) => { asked.set({ kind: 'text', title, about, value, secret, empty, action, end }); });
export function sure({ title, about, action, destructive }: { title: string; about?: string; action: string; destructive?: boolean }): Promise<boolean> {
  return new Promise((end) => {
    if (Platform.OS === 'web') { asked.set({ kind: 'sure', title, about, action, destructive, end }); return; }
    Alert.alert(title, about, [{ text: t('cancel'), style: 'cancel', onPress: () => end(false) }, { text: action, style: destructive ? 'destructive' : 'default', onPress: () => end(true) }], { cancelable: true, onDismiss: () => end(false) });
  });
}
/** One line that goes by itself. */
export const say = (text: string, bad = false): void => said.set({ text, bad });

export function Asking() {
  const c = useColors();
  const q = useSyncExternalStore(asked.watch, asked.get, asked.get);
  const [text, setText] = useState('');
  useEffect(() => { if (q?.kind === 'text') setText(q.value); }, [q]);
  const insets = useSafeAreaInsets();
  if (!q) return <Said />;
  const end = (v: any) => { asked.set(null); (q.end as (v: any) => void)(v); };
  const none = q.kind === 'sure' ? false : null;
  return (
    <>
      <Modal transparent animationType="slide" onRequestClose={() => end(none)}>
        <KeyboardAvoidingView behavior={Platform.OS === 'ios' ? 'padding' : undefined} style={S.under}>
          <Pressable accessibilityLabel={t('cancel')} style={StyleSheet.absoluteFill} onPress={() => end(none)} />
          <View accessibilityViewIsModal style={[S.sheet, { backgroundColor: c.raised, paddingBottom: insets.bottom + space.l }]}>
            <Text accessibilityRole="header" style={[S.title, { color: c.text }]}>{q.title}</Text>
            {q.about ? <Text style={[S.about, { color: c.muted }]}>{q.about}</Text> : null}
            {q.kind === 'choose' ? (
              <ScrollView style={{ maxHeight: 420 }}>
                {q.choices.map((o) => (
                  <Pressable key={o.label} accessibilityRole="button" accessibilityState={{ selected: Boolean(o.on) }} onPress={() => end(o.value)} style={({ pressed }) => [S.row, { borderTopColor: c.line, backgroundColor: pressed ? c.fill : 'transparent' }]}>
                    <Text style={[S.label, { color: o.destructive ? c.bad : o.on ? c.accent : c.text }]}>{o.on ? '✓ ' : ''}{o.label}</Text>
                    {o.about ? <Text style={{ color: c.muted, fontSize: 14 }}>{o.about}</Text> : null}
                  </Pressable>
                ))}
              </ScrollView>
            ) : null}
            {q.kind === 'text' ? <TextInput autoFocus accessibilityLabel={q.title} value={text} onChangeText={setText} secureTextEntry={q.secret} autoCapitalize={q.secret ? 'none' : 'sentences'} autoCorrect={!q.secret} onSubmitEditing={() => (text.trim() || q.empty) && end(text.trim())} returnKeyType="done" style={[S.field, { color: c.text, borderColor: c.line, backgroundColor: c.bg }]} /> : null}
            {q.kind !== 'choose' ? (
              <View style={S.two}>
                <Pressable accessibilityRole="button" onPress={() => end(none)} style={[S.button, { backgroundColor: c.fill }]}><Text style={[S.label, { color: c.text }]}>{t('cancel')}</Text></Pressable>
                <Pressable accessibilityRole="button" disabled={q.kind === 'text' && !q.empty && !text.trim()} onPress={() => end(q.kind === 'text' ? text.trim() : true)} style={[S.button, { backgroundColor: q.kind === 'sure' && q.destructive ? c.bad : c.accent, opacity: q.kind === 'text' && !q.empty && !text.trim() ? 0.4 : 1 }]}><Text style={[S.label, { color: c.onAccent, fontWeight: '600' }]}>{q.action}</Text></Pressable>
              </View>
            ) : null}
          </View>
        </KeyboardAvoidingView>
      </Modal>
      <Said />
    </>
  );
}

function Said() {
  const c = useColors();
  const s = useSyncExternalStore(said.watch, said.get, said.get);
  const insets = useSafeAreaInsets();
  useEffect(() => { if (!s) return; const timer = setTimeout(() => said.set(null), s.bad ? 6000 : 2500); return () => clearTimeout(timer); }, [s]);
  if (!s) return null;
  return (
    <View pointerEvents="box-none" style={[S.over, { top: insets.top + space.s }]}>
      <Pressable accessibilityRole="alert" accessibilityLiveRegion="polite" onPress={() => said.set(null)} style={[S.said, { backgroundColor: s.bad ? c.badTint : c.raised, borderColor: s.bad ? c.bad : c.line }]}><Text style={{ color: c.text, fontSize: 15 }}>{s.text}</Text></Pressable>
    </View>
  );
}

const S = StyleSheet.create({
  under: { flex: 1, justifyContent: 'flex-end', backgroundColor: 'rgba(0,0,0,0.45)' },
  sheet: { width: '100%', maxWidth: WIDE, alignSelf: 'center', borderTopLeftRadius: 20, borderTopRightRadius: 20, paddingTop: space.l },
  title: { fontSize: 17, fontWeight: '600', paddingHorizontal: space.l, paddingBottom: space.s },
  about: { fontSize: 15, lineHeight: 21, paddingHorizontal: space.l, paddingBottom: space.m },
  row: { minHeight: TOUCH + 6, justifyContent: 'center', paddingHorizontal: space.l, paddingVertical: space.s, borderTopWidth: StyleSheet.hairlineWidth },
  label: { fontSize: 17 },
  field: { marginHorizontal: space.l, minHeight: TOUCH, borderWidth: 1, borderRadius: 12, paddingHorizontal: space.m, fontSize: 17 },
  two: { flexDirection: 'row', gap: space.m, padding: space.l },
  button: { flex: 1, minHeight: 50, borderRadius: 14, alignItems: 'center', justifyContent: 'center' },
  over: { position: 'absolute', left: 0, right: 0, alignItems: 'center', paddingHorizontal: space.l },
  said: { maxWidth: WIDE, borderRadius: 14, borderWidth: 1, paddingHorizontal: space.l, paddingVertical: space.m, shadowColor: '#000', shadowOpacity: 0.18, shadowRadius: 12, shadowOffset: { width: 0, height: 4 }, elevation: 6 },
});
