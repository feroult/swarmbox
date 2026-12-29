import { Stack } from 'expo-router';
import { useColors } from './theme';

/** The stack of a tab: its first screen has the large title of the system. */
export function TabStack({ title }: { title: string }) {
  const c = useColors();
  return <Stack screenOptions={{ headerLargeTitleEnabled: true, headerTintColor: c.accent, headerTitleStyle: { color: c.text }, headerLargeTitleStyle: { color: c.text }, headerShadowVisible: false, headerStyle: { backgroundColor: c.bg }, contentStyle: { backgroundColor: c.bg } }}><Stack.Screen name="index" options={{ title }} /></Stack>;
}
