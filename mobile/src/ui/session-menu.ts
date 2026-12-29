/** What can be done to a session, from the list and from its own screen. */
import type { useRouter } from 'expo-router';
import type { BoxConversation, BoxSession } from '../box/contracts.ts';
import type { Box } from '../box/model.ts';
import { askText, choose, type Choice, sure } from './asking';
import { attempt } from './boxes';
import { known, t } from './words';

type Do = 'rename' | 'mode' | 'model' | 'effort' | 'resume' | 'park' | 'to_terminal' | 'to_chat' | 'worktree' | 'close';

export async function sessionMenu(box: Box, s: BoxSession, router: ReturnType<typeof useRouter>, live?: BoxConversation['live'] | null): Promise<void> {
  const agent = box.hello.get()?.agents.find((a) => a.id === s.agent);
  const can = (what: Do, when: boolean): Choice<Do>[] => (when ? [{ label: { rename: t('rename'), mode: t('mode'), model: t('model'), effort: t('effort'), resume: t('resume'), park: t('park'), to_terminal: t('to_terminal'), to_chat: t('to_chat'), worktree: s.worktree?.branch ?? '', close: t(s.agent ? 'close_agent' : 'close') }[what], value: what, destructive: what === 'close' }] : []);
  const rest = s.state === 'idle';
  const what = await choose<Do>({ title: s.title || agent?.name || t('shell'), choices: [
    ...can('rename', true), ...can('mode', s.view === 'chat' && (agent?.modes.length ?? 0) > 1), ...can('model', Boolean(live?.models.length)), ...can('effort', Boolean(live?.models.find((m) => m.id === live.model)?.efforts.length)),
    ...can('worktree', Boolean(s.worktree)), ...can('resume', s.state === 'parked'), ...can('park', s.view === 'terminal' && rest && Boolean(s.agent)),
    ...can('to_terminal', s.view === 'chat' && rest && Boolean(agent?.views.includes('terminal'))), ...can('to_chat', s.view === 'terminal' && rest && Boolean(agent?.views.includes('chat'))), ...can('close', true),
  ] });
  switch (what) {
    case 'rename': { const title = await askText({ title: t('rename'), value: s.title }); if (title) await attempt(() => box.sets(s.id, { title })); break; }
    case 'mode': { const mode = await choose({ title: t('mode'), choices: agent!.modes.map((m) => ({ label: known(`m_${m.role}`, m.name), value: m.id, on: m.id === live?.mode })) }); if (mode) await attempt(() => box.sets(s.id, { mode })); break; }
    case 'model': { const model = await choose({ title: t('model'), choices: live!.models.map((m) => ({ label: m.name, value: m.id, on: m.id === live!.model })) }); if (model) await attempt(() => box.sets(s.id, { model })); break; }
    case 'effort': { const effort = await choose({ title: t('effort'), choices: live!.models.find((m) => m.id === live!.model)!.efforts.map((e) => ({ label: e, value: e, on: e === live!.effort })) }); if (effort) await attempt(() => box.sets(s.id, { effort })); break; }
    case 'worktree': router.push(`/worktree/${s.worktree!.id}`); break;
    case 'close': if (await sure({ title: t('close_sure', { name: s.title || agent?.name || t('shell') }), about: s.agent ? t('close_about') : undefined, action: t('close'), destructive: true }) && await attempt(() => box.does(s.id, 'close')) && live !== undefined) router.back(); break;
    case null: break;
    default: await attempt(() => box.does(s.id, what));
  }
}
