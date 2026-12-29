import * as Clipboard from 'expo-clipboard';
import { Stack } from 'expo-router';
import { useEffect } from 'react';
import { askText, choose, sure } from '../../src/ui/asking';
import { attempt, useBox, useGroup, useStore } from '../../src/ui/boxes';
import { Button, Empty, Row, Screen, Section, Waiting } from '../../src/ui/parts';
import { visit } from '../../src/ui/phone';
import { useColors } from '../../src/ui/theme';
import { saying, t } from '../../src/ui/words';

interface Login { id: string; label: string; addon: string; installed: boolean; via: string | null; connected: boolean; api_env: string | null; api_envs?: string[]; flows: Record<string, boolean>; session: { state: string; flow: string; url?: string; user_code?: string; error?: string } | null }

/** The agents and who is signed in to each. The page of a sign-in opens on the phone; its code comes back here. */
export default function Logins() {
  const c = useColors();
  const box = useBox();
  const jobs = [...useStore(box.jobs).values()];
  const { state, error, again } = useGroup<{ agents: Login[] }>('logins');
  const going = state?.agents.some((a) => ['starting', 'waiting', 'verifying'].includes(a.session?.state ?? ''));
  useEffect(() => { if (!going) return; const timer = setInterval(again, 2000); return () => clearInterval(timer); }, [going]);
  const installed = jobs.filter((j) => j.kind === 'addons.install' && j.state === 'done').length;
  useEffect(() => { if (installed) again(); }, [installed]);
  const act = (a: Login, action: string, args = {}) => attempt(async () => { await box.act('logins', action, a.id, args, a.label); await again(); });
  const press = (a: Login) => async () => {
    if (!a.installed) { if (await sure({ title: `${t('install')}: ${a.label}`, action: t('install') })) await attempt(() => box.act('addons', 'install', a.addon, {}, `${t('install')}: ${a.label}`)); return; }
    const page = a.flows.oauth_code || a.flows.oauth_file || a.flows.device_code;
    const keys = a.flows.api_key ? (a.api_envs?.length ? a.api_envs : a.api_env ? [a.api_env] : []) : [];
    const what = await choose({ title: a.label, choices: [...(page ? [{ label: t('l_connect'), value: 'start' }] : []), ...keys.map((k) => ({ label: keys.length > 1 ? `${t('l_key')}: ${k}` : t('l_key'), value: `key ${k}` })), ...(a.connected && a.via !== 'env' ? [{ label: t('l_disconnect'), value: 'disconnect', destructive: true }] : [])] });
    if (what === 'start') await act(a, 'start');
    if (what === 'disconnect' && await sure({ title: `${t('l_disconnect')}: ${a.label}`, action: t('l_disconnect'), destructive: true })) await act(a, 'disconnect');
    if (what?.startsWith('key ')) { const variable = what.slice(4); const key = await askText({ title: t('l_key_name', { name: a.label }), about: variable, secret: true }); if (key) await act(a, 'api_key', { key: key.trim(), variable }); }
  };
  return (
    <Screen again={again}>
      <Stack.Screen options={{ title: t('logins') }} />
      {!state ? (error ? <Empty icon="alert" title={saying(error)} /> : <Waiting />) : state.agents.map((a) => {
        const s = a.session;
        const waits = s?.state === 'waiting';
        const live = waits || s?.state === 'starting' || s?.state === 'verifying';
        const coming = jobs.some((j) => j.kind === 'addons.install' && j.target === a.addon && j.state === 'running');
        return (
          <Section key={a.id} foot={s?.state === 'failed' && !a.connected ? t('signed_failed', { what: s.error ?? '' }) : undefined}>
            <Row dot={a.connected ? c.good : c.faint} title={a.label} busy={coming || (live && !waits)} about={coming ? t('installing') : live ? t('l_wait') : !a.installed ? t('not_installed') : a.connected ? (a.via === 'env' ? t('l_env') : t('l_connected')) : t('l_out')} next onPress={press(a)} />
            {waits && s.user_code ? <Row title={s.user_code} about={t('l_type')} mono value={t('copy')} onPress={() => attempt(() => Clipboard.setStringAsync(s.user_code!), t('copied'))} /> : null}
            {waits && s.url ? <Row accent title={t('l_open')} next onPress={() => visit(s.url!)} /> : null}
            {waits && s.flow !== 'device_code' ? <Row accent title={t('l_code')} next onPress={async () => { const code = await askText({ title: t('l_code'), action: t('send') }); if (code) await act(a, 'code', { code: code.trim() }); }} /> : null}
            {live ? <Button kind="plain" title={t('cancel')} onPress={() => act(a, 'cancel')} /> : null}
          </Section>
        );
      })}
    </Screen>
  );
}
