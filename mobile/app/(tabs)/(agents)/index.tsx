import { Stack, useRouter } from 'expo-router';
import { useMemo, useState } from 'react';
import { Pressable, RefreshControl, SectionList, StyleSheet, Text, View } from 'react-native';
import type { BoxSession } from '../../../src/box/contracts.ts';
import { plain } from '../../../src/box/markdown.ts';
import { grouped, placeName } from '../../../src/box/sessions.ts';
import { useBox, useStore } from '../../../src/ui/boxes';
import { Button, Empty, Icon, IconButton } from '../../../src/ui/parts';
import { agentName, colorOf, stateWords } from '../../../src/ui/session-words';
import { sessionMenu } from '../../../src/ui/session-menu';
import { Line } from '../../../src/ui/status';
import { space, useColors, WIDE } from '../../../src/ui/theme';
import { ago, t } from '../../../src/ui/words';

export default function Agents() {
  const c = useColors();
  const box = useBox();
  const router = useRouter();
  const all = useStore(box.sessions);
  const status = useStore(box.status);
  const [search, setSearch] = useState('');
  const groups = useMemo(() => grouped(all, search).map((g) => ({ ...g, data: g.sessions })), [all, search]);
  const any = [...all.values()].some((s) => s.listed);
  return (
    <>
      <Stack.Screen options={{ headerRight: () => <IconButton name="pencil" label={t('new_agent')} onPress={() => router.push('/new')} />, headerSearchBarOptions: any ? { placeholder: t('search'), onChangeText: (e) => setSearch(e.nativeEvent.text), tintColor: c.accent } : undefined }} />
      <SectionList
        sections={groups} keyExtractor={(s) => s.id} contentInsetAdjustmentBehavior="automatic" stickySectionHeadersEnabled={false} keyboardDismissMode="on-drag"
        contentContainerStyle={{ width: '100%', maxWidth: WIDE, alignSelf: 'center', paddingBottom: 100 }}
        refreshControl={<RefreshControl refreshing={false} tintColor={c.accent} onRefresh={() => { box.open(); }} />}
        ListHeaderComponent={<Line />}
        ListEmptyComponent={any ? <Empty icon="agents" title={t('no_match')} /> : status === 'open' ? <Empty icon="agents" title={t('no_agents')} about={t('no_agents_about')} action={<Button title={t('new_agent')} onPress={() => router.push('/new')} />} /> : undefined}
        renderSectionHeader={({ section }) => <Text accessibilityRole="header" style={{ color: c.muted, fontSize: 14, fontWeight: '600', paddingHorizontal: space.xl + 4, paddingTop: space.xl, paddingBottom: space.s }}>{t(`g_${section.group}`)} · {section.data.length}</Text>}
        renderItem={({ item, index, section }) => <One s={item} first={!index} last={index === section.data.length - 1} />}
      />
    </>
  );
}

function One({ s, first, last }: { s: BoxSession; first: boolean; last: boolean }) {
  const c = useColors();
  const box = useBox();
  const router = useRouter();
  const hello = useStore(box.hello);
  const waits = s.state === 'waiting' ? s.waits_for : s.state === 'failed' ? s.problem?.message : null;
  const words = waits || s.last_reply;
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={`${s.title}, ${agentName(hello, s.agent)}, ${stateWords(s)}`} onPress={() => router.push(`/session/${s.id}`)} onLongPress={() => sessionMenu(box, s, router)}
      style={({ pressed }) => ({ backgroundColor: pressed ? c.fill : c.card, marginHorizontal: space.l, paddingHorizontal: space.l, paddingVertical: space.m, gap: 3, borderTopLeftRadius: first ? 14 : 0, borderTopRightRadius: first ? 14 : 0, borderBottomLeftRadius: last ? 14 : 0, borderBottomRightRadius: last ? 14 : 0, borderBottomWidth: last ? 0 : StyleSheet.hairlineWidth, borderColor: c.line })}>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: space.s }}>
        <View style={{ width: 9, height: 9, borderRadius: 5, backgroundColor: colorOf(s, c) }} />
        <Text numberOfLines={1} style={{ flex: 1, color: c.text, fontSize: 17, fontWeight: '600' }}>{s.title || agentName(hello, s.agent)}</Text>
        <Text style={{ color: c.faint, fontSize: 14 }}>{ago(s.changed_at)}</Text>
      </View>
      {words ? <Text numberOfLines={2} style={{ color: waits ? c.warn : c.muted, fontSize: 15, lineHeight: 20 }}>{plain(words)}</Text> : null}
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 6 }}>
        <Text numberOfLines={1} style={{ color: c.faint, fontSize: 13, flexShrink: 1 }}>{agentName(hello, s.agent)} · {placeName(s)}</Text>
        {s.worktree ? <><Icon name="branch" size={13} color={c.faint} /><Text numberOfLines={1} style={{ color: c.faint, fontSize: 13, flexShrink: 1 }}>{s.worktree.branch.replace(/^sb\//, '')}</Text></> : null}
        {s.stuck_since ? <Text style={{ color: c.warn, fontSize: 13 }}>{stateWords(s)}</Text> : null}
      </View>
    </Pressable>
  );
}
