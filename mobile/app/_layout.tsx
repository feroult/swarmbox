import { Stack, usePathname, useRouter } from 'expo-router';
import { DarkTheme, DefaultTheme, ThemeProvider } from 'expo-router/react-navigation';
import { StatusBar } from 'expo-status-bar';
import { useEffect } from 'react';
import { View } from 'react-native';
import { SafeAreaProvider } from 'react-native-safe-area-context';
import { Asking } from '../src/ui/asking';
import { begin, current, InBox, ready, useForeground, useStore } from '../src/ui/boxes';
import { useNotices } from '../src/ui/notices';
import { useColors, useDark } from '../src/ui/theme';
import { t } from '../src/ui/words';

export const unstable_settings = { anchor: '(tabs)' };

export default function Root() {
  const c = useColors();
  const dark = useDark();
  const is = useStore(ready);
  const open = useStore(current);
  const router = useRouter();
  const at = usePathname();
  useEffect(() => { begin(); }, []);
  useForeground();
  useNotices();
  useEffect(() => { if (is && !open && at !== '/connect') router.replace('/connect'); }, [is, open, at]);
  const base = dark ? DarkTheme : DefaultTheme;
  const theme = { ...base, colors: { ...base.colors, primary: c.accent, background: c.bg, card: c.card, text: c.text, border: c.line } };
  if (!is) return <View style={{ flex: 1, backgroundColor: c.bg }} />;
  const screens = (
    <Stack screenOptions={{ headerTintColor: c.accent, headerTitleStyle: { color: c.text }, headerBackButtonDisplayMode: 'minimal', contentStyle: { backgroundColor: c.bg } }}>
      <Stack.Protected guard={Boolean(open)}>
        <Stack.Screen name="(tabs)" options={{ headerShown: false }} />
        <Stack.Screen name="new" options={{ presentation: 'modal', title: t('new_agent') }} />
      </Stack.Protected>
      <Stack.Screen name="connect" options={{ presentation: open ? 'modal' : 'card', title: open ? t('another_box') : '', headerShown: Boolean(open) }} />
    </Stack>
  );
  return (
    <SafeAreaProvider>
      <ThemeProvider value={theme}>
        <StatusBar style="auto" />
        {open ? <InBox key={open.known.id} box={open.box}>{screens}</InBox> : screens}
        <Asking />
      </ThemeProvider>
    </SafeAreaProvider>
  );
}
