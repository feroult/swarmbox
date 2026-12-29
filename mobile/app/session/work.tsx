import { Stack, useLocalSearchParams } from 'expo-router';
import { useEffect, useMemo, useState } from 'react';
import { Image, Pressable, Text, View } from 'react-native';
import type { BoxItem } from '../../src/box/contracts.ts';
import { rowsOf } from '../../src/box/conversation.ts';
import { useBox, useStore } from '../../src/ui/boxes';
import { Code, Diff, Markdown } from '../../src/ui/markdown';
import { Icon, Screen } from '../../src/ui/parts';
import { stepWords } from '../../src/ui/talk';
import { space, TOUCH, useColors } from '../../src/ui/theme';
import { t } from '../../src/ui/words';

/** What was done between two sayings: each step, opened by who wants to see it. */
export default function Work() {
  const { id, item } = useLocalSearchParams<{ id: string; item: string }>();
  const box = useBox();
  const followed = useMemo(() => box.conversation(id), [box, id]);
  useEffect(() => followed.leave, [followed]);
  const talk = useStore(followed.store);
  const row = useMemo(() => rowsOf(talk?.items ?? []).find((r) => r.key === item), [talk?.items, item]);
  const items = row?.type === 'work' ? row.items : [];
  return (
    <Screen>
      <Stack.Screen options={{ title: t(items.length === 1 ? 'did_one' : 'did', { n: items.length }) }} />
      <View style={{ paddingHorizontal: space.l, gap: space.s }}>{items.map((i) => <Step key={i.id} i={i} session={id} open={items.length === 1} />)}</View>
    </Screen>
  );
}

function Step({ i, session, open: first }: { i: BoxItem; session: string; open: boolean }) {
  const c = useColors();
  const box = useBox();
  const [open, setOpen] = useState(first);
  const bad = i.type === 'tool' && ['failed', 'denied'].includes(i.status);
  return (
    <View style={{ backgroundColor: c.card, borderRadius: 14, marginLeft: i.parent ? space.l : 0 }}>
      <Pressable accessibilityRole="button" accessibilityState={{ expanded: open }} onPress={() => setOpen(!open)} style={{ minHeight: TOUCH, flexDirection: 'row', alignItems: 'center', gap: space.s, paddingHorizontal: space.l, paddingVertical: space.s }}>
        <Text numberOfLines={open ? undefined : 2} style={{ flex: 1, color: bad ? c.bad : c.text, fontSize: 15, lineHeight: 20 }}>{i.parent ? `${t('helper')}: ` : ''}{stepWords(i)}</Text>
        <Icon name={open ? 'down' : 'next'} size={14} color={c.faint} />
      </Pressable>
      {open ? (
        <View style={{ paddingHorizontal: space.m, paddingBottom: space.m, gap: space.s }}>
          {i.type === 'thought' || i.type === 'text' ? <Markdown text={i.text} /> : null}
          {i.type === 'tool' ? <>
            {i.diffs.length ? i.diffs.map((d, n) => <Diff key={n} title={d.file.path} lines={d.hunks.flatMap((h) => [`@@ ${h.new_start}`, ...h.lines])} />) : i.input ? <Code title={t('input')} text={i.input} /> : null}
            {i.output ? <Code title={`${t('output')}${i.exit_code ? ` · ${t('exit', { n: i.exit_code })}` : ''}`} text={i.output} /> : null}
            {i.output_cut ? <Text style={{ color: c.muted, fontSize: 13 }}>{t('cut')}</Text> : null}
            {i.images.map((p) => <Image key={p.id} accessibilityLabel={t('picture')} source={{ uri: box.door.signedUrl(`/box/v1/sessions/${session}/images/${p.id}`) }} resizeMode="contain" style={{ width: '100%', height: 260, borderRadius: 10 }} />)}
          </> : null}
        </View>
      ) : null}
    </View>
  );
}
