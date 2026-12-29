import { Stack, useLocalSearchParams } from 'expo-router';
import { useEffect, useMemo, useState } from 'react';
import { View } from 'react-native';
import type { BotsRoutine } from '../../src/box/contracts.ts';
import { choose } from '../../src/ui/asking';
import { attempt, useBox, useStore } from '../../src/ui/boxes';
import { Markdown } from '../../src/ui/markdown';
import { Button, Empty, Row, Screen, Section, Waiting } from '../../src/ui/parts';
import { type Setting, SettingRow } from '../../src/ui/settings';
import { space, useColors } from '../../src/ui/theme';
import { t, when } from '../../src/ui/words';

/** One block of a bot: its routines, its memory or its settings. */
export default function Block() {
  const { id, block } = useLocalSearchParams<{ id: string; block: string }>();
  const box = useBox();
  const followed = useMemo(() => box.bot(id), [box, id]);
  useEffect(() => followed.leave, [followed]);
  const view = useStore(followed.store);
  const [note, setNote] = useState<{ name: string; text: string } | null>(null);
  const c = useColors();
  if (!view) return <Waiting />;
  const { routines = [], memory = [], settings } = view.blocks;
  const routine = (r: BotsRoutine) => async () => {
    const what = await choose({ title: r.name || r.asked, about: r.prompt || undefined, choices: r.state === 'ended' ? [{ label: t('restore'), value: 'restore' }] : [r.state === 'paused' ? { label: t('resume'), value: 'resume' } : { label: t('pause'), value: 'pause' }, { label: t('end'), value: 'cancel', destructive: true }] });
    if (what) await attempt(() => box.toBot(id, `routines/${r.id}`, { action: what }));
  };
  return (
    <Screen>
      <Stack.Screen options={{ title: note?.name ?? t(block as 'routines') }} />
      {block === 'routines' ? (routines.length ? <Section>{routines.map((r) => <Row key={r.id} icon={r.kind === 'schedule' ? 'clock' : 'alert'} title={r.name || r.asked || r.id} about={r.state === 'active' ? [r.about, r.next_at ? t('next_at', { when: when(r.next_at) }) : ''].filter(Boolean).join(' · ') : t(r.state)} onPress={routine(r)} />)}</Section> : <Empty icon="clock" title={t('nothing')} />) : null}
      {block === 'memory' ? (note ? <View style={{ gap: space.l, paddingHorizontal: space.l }}><View style={{ backgroundColor: c.card, borderRadius: 14, padding: space.l }}><Markdown text={note.text} /></View><Button kind="bad" title={t('remove')} onPress={async () => { if (await attempt(() => box.toBot(id, `memory/${encodeURIComponent(note.name)}`, { action: 'remove' }))) setNote(null); }} /><Button kind="plain" title={t('done')} onPress={() => setNote(null)} /></View>
        : memory.length ? <Section>{memory.map((m) => <Row key={m.name} icon="book" title={m.name} about={m.preview} next onPress={() => attempt(async () => { const o = await box.door.get<{ name: string; text: string }>(`/bots/v1/bots/${id}/memory/${encodeURIComponent(m.name)}`); setNote({ name: o.name, text: o.text }); })} />)}</Section> : <Empty icon="book" title={t('nothing')} />) : null}
      {block === 'settings' && settings ? <Section>{(settings.items as Setting[]).map((s) => <SettingRow key={s.id} s={s} onSet={(values) => box.setBot(id, settings.revision, values, t('settings'))} />)}</Section> : null}
    </Screen>
  );
}
