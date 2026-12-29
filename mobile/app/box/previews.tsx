import * as Clipboard from 'expo-clipboard';
import { Stack } from 'expo-router';
import type { BoxGroups } from '../../src/box/contracts.ts';
import { askText, choose } from '../../src/ui/asking';
import { attempt, useBox, useGroup } from '../../src/ui/boxes';
import { Empty, Row, Screen, Section, Waiting } from '../../src/ui/parts';
import { visit } from '../../src/ui/phone';
import { useColors } from '../../src/ui/theme';
import { saying, t } from '../../src/ui/words';

type Preview = BoxGroups['previews']['previews'][number];

/** The servers in the box. A shared one opens from here when the address of the box has room for previews. */
export default function Previews() {
  const c = useColors();
  const box = useBox();
  const { state, error, again } = useGroup('previews');
  const nameOf = (p: Preview) => p.name || p.title || p.repository?.name || t('port', { n: p.port });
  const act = (action: string, p: Preview, args = {}, done?: string) => attempt(async () => { await box.act('previews', action, String(p.port), args, `${t('p_share')}: ${nameOf(p)}`); await again(); }, done);
  const press = (p: Preview) => async () => {
    const url = p.urls.public[0];
    const what = await choose({ title: nameOf(p), about: url ?? (p.shared ? t('p_local') : undefined), choices: p.shared ? [
      ...(url ? [{ label: t('p_open'), value: 'open' }, { label: t('p_copy'), value: 'copy' }] : []), { label: t('p_name'), value: 'name' }, { label: t('p_stop'), value: 'stop', destructive: true },
    ] : [{ label: t('p_share'), value: 'share' }] });
    if (what === 'open') await visit(url!);
    if (what === 'copy') await attempt(() => Clipboard.setStringAsync(url!), t('link_copied'));
    if (what === 'name') { const name = await askText({ title: t('p_name'), value: p.name ?? '', empty: true }); if (name !== null) await act('share', p, { name: name.trim() || null }); }
    if (what === 'share' || what === 'stop') await act(what, p);
  };
  const row = (p: Preview) => <Row key={p.port} dot={p.status === 'down' ? c.faint : c.good} title={nameOf(p)} about={[t('port', { n: p.port }), p.repository ? `${p.repository.name}${p.repository.worktree ? ` · ${p.repository.branch}` : ''}` : '', p.status === 'down' ? t('p_down') : ''].filter(Boolean).join(' · ')} next onPress={press(p)} />;
  const shared = state?.previews.filter((p) => p.shared) ?? [];
  const found = state?.previews.filter((p) => !p.shared) ?? [];
  return (
    <Screen again={again}>
      <Stack.Screen options={{ title: t('previews') }} />
      {!state ? (error ? <Empty icon="alert" title={saying(error)} /> : <Waiting />) : !state.previews.length ? <Empty icon="globe" title={t('p_none')} about={t('p_none_about')} /> : null}
      {shared.length ? <Section title={t('p_shared')} foot={shared.some((p) => !p.urls.public.length) ? t('p_local') : undefined}>{shared.map(row)}</Section> : null}
      {found.length ? <Section title={t('p_found')}>{found.map(row)}</Section> : null}
    </Screen>
  );
}
