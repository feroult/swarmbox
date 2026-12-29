/** The pieces every screen is made of. */
import { SymbolView, type SymbolViewProps } from 'expo-symbols';
import { type ReactNode, useState } from 'react';
import { ActivityIndicator, Platform, Pressable, RefreshControl, ScrollView, type StyleProp, StyleSheet, Switch, Text, TextInput, type TextInputProps, View, type ViewStyle } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { feel } from './phone';
import { MONO, space, TOUCH, useColors, WIDE } from './theme';
import { t } from './words';

const ICONS = {
  add: ['plus', 'add'], send: ['arrow.up', 'arrow_upward'], stop: ['stop.fill', 'stop'], mic: ['mic.fill', 'mic'], more: ['ellipsis', 'more_horiz'], next: ['chevron.right', 'chevron_right'], down: ['chevron.down', 'keyboard_arrow_down'], check: ['checkmark', 'check'], close: ['xmark', 'close'], picture: ['photo', 'image'],
  agents: ['bubble.left.and.bubble.right.fill', 'forum'], bots: ['sparkles', 'auto_awesome'], box: ['shippingbox.fill', 'deployed_code'], terminal: ['terminal', 'terminal'], branch: ['arrow.triangle.branch', 'account_tree'], folder: ['folder', 'folder'], globe: ['globe', 'language'], disk: ['internaldrive', 'hard_drive'], chart: ['chart.bar', 'bar_chart'], moon: ['moon', 'bedtime'], key: ['key', 'key'], puzzle: ['puzzlepiece', 'extension'], phone: ['iphone', 'smartphone'], gear: ['gearshape', 'settings'], clock: ['clock', 'schedule'], book: ['book', 'menu_book'], alert: ['exclamationmark.triangle.fill', 'warning'], work: ['gearshape.2', 'build'], info: ['info.circle', 'info'], keyboard: ['keyboard', 'keyboard'], pencil: ['square.and.pencil', 'edit_square'], share: ['square.and.arrow.up', 'share'], restart: ['arrow.clockwise', 'refresh'], pause: ['pause.fill', 'pause'],
} as const;
export type IconName = keyof typeof ICONS;
export function Icon({ name, size = 22, color }: { name: IconName; size?: number; color?: string }) {
  const c = useColors();
  const [ios, other] = ICONS[name];
  return <SymbolView name={{ ios, android: other, web: other } as SymbolViewProps['name']} size={size} tintColor={color ?? c.text} style={{ width: size, height: size }} fallback={<View style={{ width: size, height: size }} />} />;
}

export function IconButton({ name, label, onPress, color, filled, disabled, size = 22 }: { name: IconName; label: string; onPress: () => void; color?: string; filled?: boolean; disabled?: boolean; size?: number }) {
  const c = useColors();
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={label} accessibilityState={{ disabled: Boolean(disabled) }} disabled={disabled} hitSlop={8} onPress={() => { feel.tap(); onPress(); }}
      style={({ pressed }) => ({ width: filled ? 36 : TOUCH, height: filled ? 36 : TOUCH, borderRadius: 22, alignItems: 'center', justifyContent: 'center', backgroundColor: filled ? c.accent : 'transparent', opacity: disabled ? 0.35 : pressed ? 0.6 : 1 })}>
      <Icon name={name} size={filled ? size - 4 : size} color={filled ? c.onAccent : color ?? c.accent} />
    </Pressable>
  );
}

export function Screen({ children, again, padded = true }: { children: ReactNode; again?: () => Promise<unknown>; padded?: boolean }) {
  const c = useColors();
  const insets = useSafeAreaInsets();
  const [busy, setBusy] = useState(false);
  return (
    <ScrollView style={{ flex: 1, backgroundColor: c.bg }} contentInsetAdjustmentBehavior="automatic" keyboardShouldPersistTaps="handled" keyboardDismissMode="interactive" contentContainerStyle={{ width: '100%', maxWidth: WIDE, alignSelf: 'center', paddingTop: padded ? space.m : 0, paddingBottom: insets.bottom + space.xl, gap: space.xl }}
      refreshControl={again && Platform.OS !== 'web' ? <RefreshControl refreshing={busy} tintColor={c.accent} onRefresh={async () => { setBusy(true); await again().catch(() => {}); setBusy(false); }} /> : undefined}>
      {children}
    </ScrollView>
  );
}

export function Section({ title, foot, children }: { title?: string; foot?: string; children: ReactNode }) {
  const c = useColors();
  return (
    <View style={{ paddingHorizontal: space.l }}>
      {title ? <Text accessibilityRole="header" style={{ color: c.muted, fontSize: 14, fontWeight: '600', paddingHorizontal: space.m, paddingBottom: space.s }}>{title}</Text> : null}
      <View style={{ backgroundColor: c.card, borderRadius: 14, overflow: 'hidden' }}>{children}</View>
      {foot ? <Text style={{ color: c.muted, fontSize: 13, lineHeight: 18, paddingHorizontal: space.m, paddingTop: space.s }}>{foot}</Text> : null}
    </View>
  );
}

export interface RowProps { title: string; about?: string | null; value?: string; icon?: IconName; dot?: string; onPress?: () => void; onLongPress?: () => void; destructive?: boolean; accent?: boolean; right?: ReactNode; next?: boolean; mono?: boolean; lines?: number; busy?: boolean; disabled?: boolean }
export function Row({ title, about, value, icon, dot, onPress, onLongPress, destructive, accent, right, next, mono, lines = 2, busy, disabled }: RowProps) {
  const c = useColors();
  const color = destructive ? c.bad : accent ? c.accent : c.text;
  const inside = (
    <>
      {icon ? <Icon name={icon} size={22} color={destructive ? c.bad : c.accent} /> : null}
      {dot ? <View style={{ width: 9, height: 9, borderRadius: 5, backgroundColor: dot }} /> : null}
      <View style={{ flex: 1, gap: 2 }}>
        <Text numberOfLines={lines} style={{ color, fontSize: mono ? 14 : 17, fontFamily: mono ? MONO : undefined }}>{title}</Text>
        {about ? <Text numberOfLines={3} style={{ color: c.muted, fontSize: 14, lineHeight: 19 }}>{about}</Text> : null}
      </View>
      {value ? <Text style={{ color: c.muted, fontSize: 16, maxWidth: '45%' }} numberOfLines={1}>{value}</Text> : null}
      {busy ? <ActivityIndicator color={c.accent} /> : right}
      {next ? <Icon name="next" size={14} color={c.faint} /> : null}
    </>
  );
  const style = { flexDirection: 'row', alignItems: 'center', gap: space.m, minHeight: TOUCH + 6, paddingHorizontal: space.l, paddingVertical: 10, borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: c.line, marginBottom: -StyleSheet.hairlineWidth, opacity: disabled ? 0.45 : 1 } as const;
  if (!onPress && !onLongPress) return <View style={style} accessible={!right}>{inside}</View>;
  return <Pressable accessibilityRole="button" accessibilityLabel={[title, about, value].filter(Boolean).join(', ')} disabled={busy || disabled} onPress={onPress} onLongPress={onLongPress} style={({ pressed }) => [style, pressed && { backgroundColor: c.fill }]}>{inside}</Pressable>;
}

export function ToggleRow({ title, about, value, onChange, disabled }: { title: string; about?: string; value: boolean; onChange: (v: boolean) => void; disabled?: boolean }) {
  const c = useColors();
  return <Row title={title} about={about} disabled={disabled} right={<Switch accessibilityLabel={title} value={value} disabled={disabled} onValueChange={(v) => { feel.tap(); onChange(v); }} trackColor={{ true: c.accent, false: c.fill }} thumbColor="#ffffff" {...(Platform.OS === 'web' ? { activeThumbColor: '#ffffff' } : null)} />} />;
}

export function Button({ title, onPress, kind = 'main', busy, disabled, style }: { title: string; onPress: () => void; kind?: 'main' | 'plain' | 'bad'; busy?: boolean; disabled?: boolean; style?: StyleProp<ViewStyle> }) {
  const c = useColors();
  const [bg, fg] = { main: [c.accent, c.onAccent], plain: [c.fill, c.text], bad: [c.badTint, c.bad] }[kind] as [string, string];
  return (
    <Pressable accessibilityRole="button" accessibilityState={{ disabled: Boolean(disabled || busy), busy: Boolean(busy) }} disabled={disabled || busy} onPress={() => { feel.tap(); onPress(); }}
      style={({ pressed }) => [{ minHeight: 50, borderRadius: 14, alignItems: 'center', justifyContent: 'center', paddingHorizontal: space.l, backgroundColor: bg, opacity: disabled ? 0.4 : pressed ? 0.7 : 1 }, style]}>
      {busy ? <ActivityIndicator color={fg} /> : <Text style={{ color: fg, fontSize: 17, fontWeight: '600', textAlign: 'center' }}>{title}</Text>}
    </Pressable>
  );
}

export function Field({ style, ...more }: TextInputProps) {
  const c = useColors();
  return <TextInput placeholderTextColor={c.faint} {...more} style={[{ minHeight: 50, borderRadius: 14, backgroundColor: c.card, color: c.text, fontSize: 17, paddingHorizontal: space.l, paddingVertical: space.m }, style]} />;
}

export function Empty({ title, about, icon, action }: { title: string; about?: string; icon: IconName; action?: ReactNode }) {
  const c = useColors();
  return (
    <View style={{ alignItems: 'center', gap: space.m, padding: space.xl * 1.5 }}>
      <Icon name={icon} size={40} color={c.faint} />
      <Text style={{ color: c.text, fontSize: 19, fontWeight: '600', textAlign: 'center' }}>{title}</Text>
      {about ? <Text style={{ color: c.muted, fontSize: 16, lineHeight: 22, textAlign: 'center', maxWidth: 340 }}>{about}</Text> : null}
      {action}
    </View>
  );
}
export function Waiting() { const c = useColors(); return <View style={{ padding: space.xl * 2 }}><ActivityIndicator color={c.accent} accessibilityLabel={t('s_joining')} /></View>; }
