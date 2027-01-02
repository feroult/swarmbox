/** The rows of a conversation with an agent. */
import { useRouter } from 'expo-router';
import { memo } from 'react';
import { ActivityIndicator, Pressable, Text, View } from 'react-native';
import * as Clipboard from 'expo-clipboard';
import type { BoxItem } from '../box/contracts.ts';
import type { Row } from '../box/conversation.ts';
import { say } from './asking';
import { feel } from './phone';
import { Icon } from './parts';
import { Markdown } from './markdown';
import { space, TOUCH, useColors } from './theme';
import { t, type Word } from './words';

const VERB: Record<string, Word> = { execute: 'ran', read: 'read_', edit: 'edited', search: 'searched', fetch: 'fetched' };
/** What a step was, in one line. */
export const stepWords = (i: BoxItem): string => (i.type === 'tool' ? `${VERB[i.kind] && ['done', 'failed', 'stopped'].includes(i.status) ? `${t(VERB[i.kind]!)} ` : ''}${i.title || i.name}` : i.type === 'thought' ? t('thought') : i.type === 'text' || i.type === 'user' ? i.text.slice(0, 120) : i.type);
const failed = (i: BoxItem) => i.type === 'tool' && ['failed', 'denied'].includes(i.status);

export function Said({ text, foot, bad, onPress }: { text: string; foot?: string | null; bad?: boolean; onPress?: () => void }) {
  const c = useColors();
  return (
    <View style={{ alignItems: 'flex-end', gap: 3 }}>
      <Pressable disabled={!onPress} onPress={onPress} onLongPress={async () => { await Clipboard.setStringAsync(text); feel.good(); say(t('copied')); }} style={{ maxWidth: '86%', backgroundColor: c.tint, borderRadius: 18, borderBottomRightRadius: 6, paddingHorizontal: space.l, paddingVertical: 10, opacity: foot && !bad ? 0.7 : 1 }}>
        <Text style={{ color: c.text, fontSize: 17, lineHeight: 24 }}>{text}</Text>
      </Pressable>
      {foot ? <Text style={{ color: bad ? c.bad : c.muted, fontSize: 13 }}>{foot}</Text> : null}
    </View>
  );
}

/** How far a message given in the middle of a turn got; one that was read says nothing, unless it steered the turn. */
const HOW: Record<string, Word | undefined> = { sent: 'given', later: 'later', lost: 'lost' };

/** `again`: a message the agent never read is sent once more. */
export const Line = memo(function Line({ row, session, again }: { row: Row; session: string; again?: (text: string) => void }) {
  const c = useColors();
  const router = useRouter();
  switch (row.type) {
    case 'user': {
      const { text, images, delivery, steered } = row.item;
      const how = HOW[delivery] ?? (steered ? 'steered' : null);
      const lost = delivery === 'lost' && Boolean(text) && Boolean(again);
      const foot = [text && images.length ? t('pictures', { n: images.length }) : '', how ? t(how) : '', lost ? t('send_again') : ''].filter(Boolean).join(' · ');
      return <Said text={text || t('pictures', { n: images.length })} foot={foot || null} bad={delivery === 'lost'} onPress={lost ? () => again!(text) : undefined} />;
    }
    case 'text': return row.item.text.trim() ? <Markdown text={row.item.text} /> : null;
    case 'work': {
      const steps = row.items.filter((i) => i.type === 'tool');
      const last = row.items.at(-1)!;
      const bad = row.items.filter(failed).length;
      const words = row.live ? stepWords(last) : steps.length ? (steps.length === 1 ? stepWords(steps[0]!) : t('did', { n: steps.length })) : t('thought');
      return (
        <Pressable accessibilityRole="button" accessibilityLabel={words} onPress={() => router.push({ pathname: '/session/work', params: { id: session, item: row.key } })} style={({ pressed }) => ({ flexDirection: 'row', alignItems: 'center', gap: space.s, minHeight: TOUCH - 8, opacity: pressed ? 0.6 : 1 })}>
          {row.live ? <ActivityIndicator size="small" color={c.accent} /> : <Icon name={bad ? 'alert' : 'check'} size={14} color={bad ? c.warn : c.faint} />}
          <Text numberOfLines={1} style={{ color: c.muted, fontSize: 15, flexShrink: 1 }}>{words}</Text>
          <Icon name="next" size={12} color={c.faint} />
        </Pressable>
      );
    }
    case 'plan': return (
      <View style={{ backgroundColor: c.card, borderRadius: 14, padding: space.l, gap: space.s }}>
        <Text style={{ color: c.muted, fontSize: 14, fontWeight: '600' }}>{t('plan')} · {row.item.steps.filter((s) => s.status === 'done').length}/{row.item.steps.length}</Text>
        {row.item.steps.map((s, i) => <View key={i} style={{ flexDirection: 'row', gap: space.s }}><Text style={{ color: s.status === 'running' ? c.accent : c.faint, fontSize: 15, width: 16 }}>{{ done: '✓', running: '●', pending: '○' }[s.status]}</Text><Text style={{ flex: 1, color: s.status === 'done' ? c.muted : c.text, fontSize: 15, lineHeight: 21, fontWeight: s.status === 'running' ? '600' : '400' }}>{s.text}</Text></View>)}
      </View>
    );
    case 'notice': return <Text style={{ color: row.item.level === 'error' ? c.bad : row.item.level === 'warning' ? c.warn : c.faint, fontSize: 14, textAlign: 'center' }}>{row.item.text}</Text>;
    case 'other': return <Text style={{ color: c.faint, fontSize: 14 }}>{row.what}</Text>;
  }
}, (a, b) => a.session === b.session && a.row.key === b.row.key && a.row.type === b.row.type && (a.row.type === 'work' ? b.row.type === 'work' && a.row.live === b.row.live && a.row.items.length === b.row.items.length && a.row.items.every((i, n) => i === (b.row as typeof a.row).items[n]) : (a.row as any).item === (b.row as any).item));

