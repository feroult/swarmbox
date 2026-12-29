import { useEffect, useState } from 'react';
import { ActivityIndicator, Pressable, Text, View } from 'react-native';
import { useRouter } from 'expo-router';
import { attempt, current, forget, signInAgain, useBox, useStore } from './boxes';
import { space, useColors } from './theme';
import { t } from './words';

/** What stands between the person and the box, when something does. A blink of the line is not told. */
export function Line() {
  const c = useColors();
  const box = useBox();
  const router = useRouter();
  const status = useStore(box.status);
  const [late, setLate] = useState(false);
  useEffect(() => { setLate(false); if (status === 'open') return; const timer = setTimeout(() => setLate(true), 1200); return () => clearTimeout(timer); }, [status]);
  const ended = status === 'out' || status === 'sign_in';
  if (status === 'open' || (!late && !ended)) return null;
  const press = status === 'sign_in' ? () => attempt(signInAgain) : status === 'out' ? () => attempt(async () => { await forget(current.get()!.known.id, false); router.replace('/connect'); }) : () => box.open();
  return (
    <Pressable accessibilityRole="button" accessibilityLiveRegion="polite" onPress={press} style={{ flexDirection: 'row', alignItems: 'center', gap: space.m, marginHorizontal: space.l, marginTop: space.s, padding: space.m, borderRadius: 14, backgroundColor: ended ? c.badTint : c.warnTint }}>
      {ended ? null : <ActivityIndicator color={c.warn} />}
      <View style={{ flex: 1 }}><Text style={{ color: c.text, fontSize: 15 }}>{t(status === 'new' ? 's_joining' : `s_${status}`)}</Text></View>
      {ended ? <Text style={{ color: c.accent, fontSize: 16, fontWeight: '600' }}>{t(status === 'out' ? 'pair_again' : 'sign_in')}</Text> : null}
    </Pressable>
  );
}
