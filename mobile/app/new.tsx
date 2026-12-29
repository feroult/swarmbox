import { Stack, useRouter } from 'expo-router';
import { useEffect, useMemo, useState } from 'react';
import { KeyboardAvoidingView, Platform, View } from 'react-native';
import { choose } from '../src/ui/asking';
import { useBox, useDoing, useStore } from '../src/ui/boxes';
import { Speak } from '../src/ui/composer';
import { type Folder, Folders, placeOf } from '../src/ui/folders';
import { Button, Field, IconButton, Row, Screen, Section, ToggleRow } from '../src/ui/parts';
import { notes } from '../src/ui/phone';
import { space } from '../src/ui/theme';
import { known, t } from '../src/ui/words';

interface Last { agent: string | null; view: 'chat' | 'terminal'; own: boolean; folder: Folder | null; home: string }

/** One screen, with what was chosen the last time: most agents begin with a sentence and one press. */
export default function New() {
  const box = useBox();
  const router = useRouter();
  const hello = useStore(box.hello);
  const agents = useMemo(() => (hello?.agents ?? []).filter((a) => a.installed), [hello]);
  const [last, setLast] = useState<Last>({ agent: 'claude', view: 'chat', own: false, folder: null, home: '' });
  const [picking, setPicking] = useState(false);
  const [mode, setMode] = useState<string | null>(null);
  const [text, setText] = useState('');
  const [doing, act] = useDoing();
  const set = (more: Partial<Last>) => setLast((was) => ({ ...was, ...more }));
  useEffect(() => { notes.get('new').then((l) => { if (l) setLast((was) => ({ ...was, ...l })); }); }, []);
  useEffect(() => { if (!last.folder) box.group('folders').then((o: any) => { const f = o.recent[0]; set({ home: o.home, folder: f ? { ...f, repository: f.repository || Boolean(f.branch) } : { path: o.home, name: t('home'), repository: false, worktree: false, branch: '' } }); }).catch(() => {}); }, [last.folder]);
  const agent = last.agent === null ? null : agents.find((a) => a.id === last.agent) ?? agents[0] ?? null;
  const view = !agent ? 'terminal' : agent.views.includes(last.view) ? last.view : agent.views[0] ?? 'terminal';
  const chosen = agent?.modes.find((m) => m.id === mode);
  const start = () => act(async () => {
    const own = Boolean(last.own && last.folder?.repository && agent);
    const s = await box.openSession({ agent: agent?.id ?? null, view, folder: placeOf(last.folder!.path, last.home), worktree: own ? { base: null } : null, mode: chosen?.id ?? null, model: null, title: null, resume: null, context: Boolean(agent), keep: true, message: agent && text.trim() ? { text: text.trim(), images: [] } : null });
    await notes.set('new', { ...last, agent: agent?.id ?? null });
    router.replace(`/session/${s.id}`);
  });
  if (picking) return <Screen><Stack.Screen options={{ title: t('where'), headerLeft: () => <IconButton name="close" label={t('cancel')} onPress={() => setPicking(false)} />, headerRight: undefined }} /><Folders onPick={(folder, home) => { set({ folder, home }); setPicking(false); }} /></Screen>;
  return (
    <KeyboardAvoidingView style={{ flex: 1 }} behavior={Platform.OS === 'ios' ? 'padding' : undefined} keyboardVerticalOffset={90}>
      <Stack.Screen options={{ title: t('new_agent'), headerLeft: () => <IconButton name="close" label={t('cancel')} onPress={() => router.back()} /> }} />
      <Screen>
        {agent ? <View style={{ paddingHorizontal: space.l }}><View style={{ flexDirection: 'row', alignItems: 'flex-end' }}><Field accessibilityLabel={t('first_message')} multiline value={text} onChangeText={setText} placeholder={t('first_message')} style={{ flex: 1, minHeight: 110, maxHeight: 240, textAlignVertical: 'top', paddingTop: space.m }} /><Speak onText={(v) => setText((was) => (was ? `${was} ${v}` : v))} /></View></View> : null}
        <Section>
          <Row icon="agents" title={t('agent')} value={agent?.name ?? t('shell')} next onPress={async () => { const v = await choose<string>({ title: t('agent'), choices: [...agents.map((a) => ({ label: a.name, value: a.id, on: a.id === agent?.id })), { label: t('shell'), value: '-', on: !agent }] }); if (v) { set({ agent: v === '-' ? null : v }); setMode(null); } }} />
          <Row icon="folder" title={t('where')} value={last.folder?.name ?? '…'} next onPress={() => setPicking(true)} />
          {agent && agent.views.length > 1 ? <Row icon={view === 'chat' ? 'agents' : 'terminal'} title={t('as')} value={t(view)} next onPress={async () => { const v = await choose({ title: t('as'), choices: agent.views.map((x) => ({ label: t(x), value: x, on: x === view })) }); if (v) set({ view: v }); }} /> : null}
          {agent && agent.modes.length > 1 ? <Row icon="work" title={t('mode')} value={chosen ? known(`m_${chosen.role}`, chosen.name) : t('default_')} next onPress={async () => { const v = await choose<string>({ title: t('mode'), choices: [{ label: t('default_'), value: '-', on: !chosen }, ...agent.modes.map((m) => ({ label: known(`m_${m.role}`, m.name), value: m.id, on: m.id === mode }))] }); if (v) setMode(v === '-' ? null : v); }} /> : null}
          {agent && last.folder?.repository ? <ToggleRow title={t('worktree_own')} about={t('worktree_about')} value={last.own} onChange={(own) => set({ own })} /> : null}
        </Section>
        <View style={{ paddingHorizontal: space.l }}><Button title={t('start')} busy={doing} disabled={!last.folder || !hello} onPress={start} /></View>
      </Screen>
    </KeyboardAvoidingView>
  );
}
