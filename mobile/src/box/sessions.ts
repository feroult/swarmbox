/** The sessions of the box, as a list of what they need from the person. */
import type { BoxSession } from './contracts.ts';

export type Sessions = Map<string, BoxSession>;

/** The higher revision wins, whatever the order they came in. */
export function withSession(all: Sessions, s: BoxSession): Sessions {
  const was = all.get(s.id);
  if (was && was.revision >= s.revision) return all;
  const now = new Map(all);
  if (s.state === 'closed') now.delete(s.id); else now.set(s.id, s);
  return now;
}

export type Group = 'needs' | 'working' | 'rest' | 'interrupted' | 'settled';
export const GROUPS: Group[] = ['needs', 'working', 'rest', 'interrupted', 'settled'];
export function groupOf(s: BoxSession): Group {
  if (['waiting', 'login_needed', 'failed'].includes(s.state) || s.stuck_since) return 'needs';
  if (s.state === 'working' || s.state === 'starting') return 'working';
  return s.state === 'parked' ? s.parked_for ?? 'settled' : 'rest';
}

/** What people see, in the order a person looks for it; within a group, what changed last first. */
export function grouped(all: Sessions, search = ''): { group: Group; sessions: BoxSession[] }[] {
  const words = search.toLowerCase().split(/\s+/).filter(Boolean);
  const fits = (s: BoxSession) => { const text = `${s.title} ${s.agent ?? 'shell'} ${s.folder.path} ${s.worktree?.branch ?? ''}`.toLowerCase(); return words.every((w) => text.includes(w)); };
  const mine = [...all.values()].filter((s) => s.listed && fits(s)).sort((a, b) => b.changed_at.localeCompare(a.changed_at));
  return GROUPS.map((group) => ({ group, sessions: mine.filter((s) => groupOf(s) === group) })).filter((g) => g.sessions.length);
}

export const needing = (all: Sessions): number => [...all.values()].filter((s) => s.listed && groupOf(s) === 'needs').length;
/** The last part of where it works: what a person calls the project. */
export const placeName = (s: BoxSession): string => s.folder.path.split('/').filter(Boolean).at(-1) ?? '~';
