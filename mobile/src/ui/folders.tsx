/** Where an agent starts: the folders used last, the projects, and any other folder of the box. */
import { useMemo, useState } from 'react';
import { Text, View } from 'react-native';
import { askText } from './asking';
import { attempt, useBox, useGroup } from './boxes';
import { Row, Section, Waiting } from './parts';
import { space, useColors } from './theme';
import { saying, t } from './words';

export interface Folder { path: string; name: string; repository: boolean; worktree: boolean; branch: string }
/** A folder as the box takes it. */
export const placeOf = (path: string, home: string): { root: 'home' | 'box'; path: string } => (path === home ? { root: 'home', path: '' } : path.startsWith(`${home}/`) ? { root: 'home', path: path.slice(home.length + 1) } : { root: 'box', path: path.replace(/^\//, '') });
const short = (path: string, home: string) => (path.startsWith(home) ? `~${path.slice(home.length)}` : path);

export function Folders({ onPick }: { onPick: (f: Folder, home: string) => void }) {
  const { state } = useGroup<{ home: string; recent: Folder[] }>('folders');
  const { state: repos } = useGroup<{ repositories: Folder[] }>('repositories');
  const [at, setAt] = useState<string | null>(null);
  const all = useMemo(() => (repos?.repositories ?? []).filter((r) => !state?.recent.some((f) => f.path === r.path)), [repos, state]);
  if (!state) return <Waiting />;
  if (at) return <In path={at} home={state.home} onPick={(f) => onPick(f, state.home)} onGo={setAt} />;
  const row = (f: Folder) => <Row key={f.path} icon={f.repository ? 'branch' : 'folder'} title={f.name} about={`${short(f.path, state.home)}${f.branch ? ` · ${f.branch}` : ''}`} onPress={() => onPick({ ...f, repository: f.repository || Boolean(f.branch) }, state.home)} />;
  return (
    <View style={{ gap: space.xl }}>
      {state.recent.length ? <Section title={t('recent')}>{state.recent.map(row)}</Section> : null}
      {all.length ? <Section title={t('repositories')}>{all.map(row)}</Section> : null}
      <Section><Row icon="folder" title={t('browse')} accent onPress={() => setAt(state.home)} /></Section>
    </View>
  );
}

function In({ path, home, onPick, onGo }: { path: string; home: string; onPick: (f: Folder) => void; onGo: (path: string | null) => void }) {
  const c = useColors();
  const box = useBox();
  const { state, error, again } = useGroup<{ path: string; parent: string | null; self: Folder; folders: Folder[] }>('folders/in', `path=${encodeURIComponent(path)}`);
  const make = async () => {
    const name = await askText({ title: t('new_folder'), about: t('folder_name'), action: t('start') });
    if (name) await attempt(async () => { await box.act('folders', 'create', `${path}/${name}`, { git: true }, t('new_folder')); onPick({ path: `${path}/${name}`, name, repository: true, worktree: false, branch: '' }); });
  };
  return (
    <View style={{ gap: space.xl }}>
      <Section title={short(path, home)}>
        <Row icon="check" title={t('here')} accent onPress={() => onPick(state?.self ?? { path, name: path.split('/').pop()!, repository: false, worktree: false, branch: '' })} />
        <Row icon="add" title={t('new_folder')} accent onPress={make} />
        <Row icon="folder" title={path === home ? t('recent') : t('up')} onPress={() => onGo(path === home ? null : path.replace(/\/[^/]+$/, '') || '/')} />
      </Section>
      {error ? <Text style={{ color: c.bad, paddingHorizontal: space.xl }} onPress={again}>{saying(error)}</Text> : null}
      {state?.folders.length ? <Section>{state.folders.map((f) => <Row key={f.path} icon={f.repository ? 'branch' : 'folder'} title={f.name} next onPress={() => onGo(f.path)} />)}</Section> : null}
    </View>
  );
}
