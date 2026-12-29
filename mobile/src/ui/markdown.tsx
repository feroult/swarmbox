import * as Clipboard from 'expo-clipboard';
import { memo, useMemo } from 'react';
import { Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import { type Block, blocks, type Span } from '../box/markdown.ts';
import { say } from './asking';
import { feel, visit } from './phone';
import { type Colors, MONO, space, useColors } from './theme';
import { t } from './words';

/** A file of the box is no page: only its name is said. */
const web = (s: Span) => Boolean(s.href && /^https?:/i.test(s.href));

const Words = ({ spans, c, style }: { spans: Span[]; c: Colors; style?: object }) => (
  <Text selectable style={[{ color: c.text, fontSize: 17, lineHeight: 25 }, style]}>
    {spans.map((s, i) => (
      <Text key={i} onPress={web(s) ? () => visit(s.href!) : undefined} accessibilityRole={web(s) ? 'link' : undefined}
        style={{ ...(s.bold ? { fontWeight: '700' } : null), ...(s.italic ? { fontStyle: 'italic' } : null), ...(s.code ? { fontFamily: MONO, fontSize: 15, backgroundColor: c.fill } : null), ...(s.strike ? { textDecorationLine: 'line-through' } : null), ...(web(s) ? { color: c.accent, textDecorationLine: 'underline' } : s.href ? { fontWeight: '600' } : null) }}>{s.text}</Text>
    ))}
  </Text>
);

/** Text to be read as it is: it goes sideways, and a long press takes it. */
export function Code({ text, title }: { text: string; title?: string }) {
  const c = useColors();
  return (
    <Pressable onLongPress={async () => { await Clipboard.setStringAsync(text); feel.good(); say(t('copied')); }} accessibilityHint={t('copy')} style={{ backgroundColor: c.code, borderRadius: 10, borderWidth: StyleSheet.hairlineWidth, borderColor: c.line }}>
      {title ? <Text style={{ color: c.faint, fontSize: 12, paddingHorizontal: space.m, paddingTop: space.s }}>{title}</Text> : null}
      <ScrollView horizontal contentContainerStyle={{ padding: space.m }}><Text style={{ color: c.text, fontFamily: MONO, fontSize: 13, lineHeight: 19 }}>{text}</Text></ScrollView>
    </Pressable>
  );
}

function Piece({ b, c }: { b: Block; c: Colors }) {
  switch (b.type) {
    case 'text': return <Words spans={b.spans} c={c} />;
    case 'heading': return <Words spans={b.spans} c={c} style={{ fontSize: [22, 20, 18][b.level - 1] ?? 17, lineHeight: 28, fontWeight: '700', marginTop: space.xs }} />;
    case 'item': return <View style={{ flexDirection: 'row', gap: space.s, paddingLeft: b.depth * 16 }}><Text style={{ color: c.muted, fontSize: 17, lineHeight: 25, minWidth: 14 }}>{b.mark}</Text><View style={{ flex: 1 }}><Words spans={b.spans} c={c} /></View></View>;
    case 'quote': return <View style={{ borderLeftWidth: 3, borderLeftColor: c.line, paddingLeft: space.m, gap: space.s }}>{b.blocks.map((x, i) => <Piece key={i} b={x} c={c} />)}</View>;
    case 'code': return <Code text={b.text} title={b.language || undefined} />;
    case 'rule': return <View style={{ height: 1, backgroundColor: c.line, marginVertical: space.xs }} />;
    case 'table': return (
      <ScrollView horizontal contentContainerStyle={{ flexDirection: 'column' }} style={{ borderWidth: StyleSheet.hairlineWidth, borderColor: c.line, borderRadius: 10 }}>
        {[b.head, ...b.rows].map((r, y) => <View key={y} style={{ flexDirection: 'row', backgroundColor: y ? undefined : c.fill, borderTopWidth: y ? StyleSheet.hairlineWidth : 0, borderColor: c.line }}>{b.head.map((_, x) => <View key={x} style={{ width: 150, padding: space.s }}><Words spans={r[x] ?? []} c={c} style={{ fontSize: 14, lineHeight: 19, fontWeight: y ? '400' : '700' }} /></View>)}</View>)}
      </ScrollView>
    );
  }
}

export const Markdown = memo(function Markdown({ text }: { text: string }) {
  const c = useColors();
  const all = useMemo(() => blocks(text), [text]);
  return <View style={{ gap: space.s + 2 }}>{all.map((b, i) => <Piece key={i} b={b} c={c} />)}</View>;
});

/** Lines that begin with a space, + or -. */
export function Diff({ lines, title }: { lines: string[]; title?: string }) {
  const c = useColors();
  return (
    <View style={{ borderRadius: 10, borderWidth: StyleSheet.hairlineWidth, borderColor: c.line, overflow: 'hidden', backgroundColor: c.code }}>
      {title ? <Text style={{ color: c.muted, fontSize: 13, fontFamily: MONO, padding: space.s, backgroundColor: c.fill }}>{title}</Text> : null}
      <ScrollView horizontal contentContainerStyle={{ minWidth: '100%' }}>
        <View style={{ minWidth: '100%' }}>{lines.map((l, i) => <Text key={i} style={{ color: l.startsWith('@@') ? c.accent : c.text, fontFamily: MONO, fontSize: 13, lineHeight: 19, paddingHorizontal: space.s, backgroundColor: l[0] === '+' ? c.added : l[0] === '-' ? c.removed : undefined }}>{l || ' '}</Text>)}</View>
      </ScrollView>
    </View>
  );
}
