/** Where the person writes, or speaks, to an agent or to a bot. What was written stays there until it is sent, also when the app is closed. */
import * as ImagePicker from 'expo-image-picker';
import { useEffect, useRef, useState } from 'react';
import { ActivityIndicator, Image, Platform, Pressable, StyleSheet, Text, TextInput, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import type { Picture } from '../box/model.ts';
import { joined, loudness, resampled, wav } from '../box/wav.ts';
import { say } from './asking';
import { attempt, useBox, useStore } from './boxes';
import { feel, notes } from './phone';
import { IconButton } from './parts';
import { useRecorder } from './recorder';
import { space, useColors, WIDE } from './theme';
import { t } from './words';

const LONGEST_S = 120;

export interface ComposerProps {
  /** Its draft is kept under this. */
  place: string;
  hint: string;
  onSend: (text: string, o: { images: Picture[]; spoken: boolean }) => void | Promise<unknown>;
  onStop?: () => void;
  /** It can be stopped now. */
  busy?: boolean;
  pictures?: boolean;
  mono?: boolean;
  disabled?: boolean;
  extra?: React.ReactNode;
}
export function Composer({ place, hint, onSend, onStop, busy, pictures, mono, disabled, extra }: ComposerProps) {
  const c = useColors();
  const insets = useSafeAreaInsets();
  const [text, setText] = useState('');
  const [images, setImages] = useState<Picture[]>([]);
  const spoken = useRef(false);
  const kept = useRef<ReturnType<typeof setTimeout> | null>(null);
  useEffect(() => { let on = true; notes.get(`draft.${place}`).then((d) => { if (on && typeof d === 'string') setText((was) => was || d); }); return () => { on = false; }; }, [place]);
  const change = (v: string) => { setText(v); if (!v) spoken.current = false; if (kept.current) clearTimeout(kept.current); kept.current = setTimeout(() => { if (v) notes.set(`draft.${place}`, v); else notes.drop(`draft.${place}`); }, 300); };
  const send = () => {
    const words = text.trim();
    if (!words && !images.length) return;
    onSend(words, { images, spoken: spoken.current });
    feel.tap();
    change('');
    setImages([]);
  };
  const pick = () => attempt(async () => {
    const r = await ImagePicker.launchImageLibraryAsync({ mediaTypes: ['images'], allowsMultipleSelection: true, selectionLimit: 6, quality: 0.8, base64: true });
    if (!r.canceled) setImages((was) => [...was, ...r.assets.flatMap((a) => (a.base64 ? [{ mime: (['image/png', 'image/gif', 'image/webp'].includes(a.mimeType ?? '') ? a.mimeType : 'image/jpeg') as Picture['mime'], data: a.base64 }] : []))].slice(0, 6));
  });
  const full = Boolean(text.trim() || images.length);
  return (
    <View style={{ borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: c.line, backgroundColor: c.card, paddingBottom: Math.max(insets.bottom, space.s) }}>
      <View style={{ width: '100%', maxWidth: WIDE, alignSelf: 'center', paddingHorizontal: space.s, paddingTop: space.s }}>
        {extra}
        {images.length ? <View style={{ flexDirection: 'row', gap: space.s, padding: space.s }}>{images.map((p, i) => <Pressable key={i} accessibilityRole="button" accessibilityLabel={`${t('remove')} ${t('picture')} ${i + 1}`} onPress={() => setImages((l) => l.filter((_, x) => x !== i))}><Image source={{ uri: `data:${p.mime};base64,${p.data}` }} style={{ width: 56, height: 56, borderRadius: 10 }} /></Pressable>)}</View> : null}
        <View style={{ flexDirection: 'row', alignItems: 'flex-end' }}>
          {pictures ? <IconButton name="picture" label={t('picture')} onPress={pick} disabled={disabled} /> : null}
          <TextInput accessibilityLabel={hint} multiline value={text} onChangeText={change} editable={!disabled} placeholder={hint} placeholderTextColor={c.faint} autoCapitalize={mono ? 'none' : 'sentences'} autoCorrect={!mono}
            onKeyPress={Platform.OS === 'web' ? (e: any) => { if (e.nativeEvent.key === 'Enter' && !e.nativeEvent.shiftKey) { e.preventDefault(); send(); } } : undefined}
            style={{ flex: 1, color: c.text, fontSize: 17, lineHeight: 23, maxHeight: 170, minHeight: 44, borderRadius: 22, backgroundColor: c.bg, paddingHorizontal: space.l, paddingTop: 11, paddingBottom: 10 }} />
          {full ? null : <Speak onText={(v) => { spoken.current = true; change(text ? `${text} ${v}` : v); }} disabled={disabled} />}
          {busy && onStop && !full ? <IconButton name="stop" label={t('stop')} onPress={onStop} color={c.bad} /> : null}
          {full ? <View style={{ padding: 4 }}><IconButton filled name="send" label={t('send')} onPress={send} disabled={disabled} /></View> : null}
        </View>
      </View>
    </View>
  );
}

/** Pressed to begin and pressed to end. The words come back to the field, where the person reads them before they go anywhere. */
export function Speak({ onText, disabled }: { onText: (text: string) => void; disabled?: boolean }) {
  const c = useColors();
  const box = useBox();
  const there = useStore(box.voice);
  const [state, setState] = useState<'off' | 'on' | 'writing'>('off');
  const [level, setLevel] = useState(0);
  const parts = useRef<{ all: Float32Array[]; rate: number; n: number }>({ all: [], rate: 16000, n: 0 });
  const mic = useRecorder((samples, rate) => { const p = parts.current; p.all.push(samples); p.rate = rate; p.n += samples.length; setLevel(loudness(samples)); if (p.n > rate * LONGEST_S) end(); });
  const ending = useRef(false);
  const begin = async () => {
    parts.current = { all: [], rate: 16000, n: 0 };
    ending.current = false;
    if (await mic.start().catch(() => false)) { setState('on'); feel.tap(); } else say(t('no_mic'), true);
  };
  const end = async () => {
    if (ending.current) return;
    ending.current = true;
    setState('writing');
    await mic.stop().catch(() => {});
    await attempt(async () => {
      const { all, rate } = parts.current;
      const text = (await box.transcribe(wav(resampled(joined(all), rate)))).trim();
      if (text) onText(text); else say(t('heard_nothing'));
    });
    setState('off');
  };
  const latest = useRef(mic);
  latest.current = mic;
  useEffect(() => () => { latest.current.stop().catch(() => {}); }, []);
  if (!there) return null;
  if (state === 'writing') return <View accessibilityLabel={t('writing_down')} style={{ width: 44, height: 44, alignItems: 'center', justifyContent: 'center' }}><ActivityIndicator color={c.accent} /></View>;
  if (state === 'on') return <Pressable accessibilityRole="button" accessibilityLabel={t('listening')} onPress={end} style={{ height: 44, flexDirection: 'row', alignItems: 'center', gap: 6, paddingHorizontal: space.s }}><View style={{ width: 14 + level * 14, height: 14 + level * 14, borderRadius: 14, backgroundColor: c.bad }} /><Text style={{ color: c.bad, fontWeight: '600' }}>{t('done')}</Text></Pressable>;
  return <IconButton name="mic" label={t('speak')} onPress={begin} disabled={disabled} />;
}
