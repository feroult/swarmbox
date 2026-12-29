/** What a branch with a copy of its own says of itself. */
import type { Colors } from './theme';
import { t } from './words';

export interface Tree {
  worktree: string; path: string; repo_name: string; branch: string; base: string; dirty: boolean; uncommitted_count: number; ahead: number; behind: number; main_dirty: boolean; can_merge: boolean; empty: boolean; landed: boolean; merge_block: { code: string } | null; conflict_files: string[];
  commits?: { sha: string; subject: string; rel_time: string }[]; files?: { path: string; status: string; added?: number | null; deleted?: number | null }[]; diff_stat: { files: number; insertions: number; deletions: number } | null; verify_cmd?: string | null;
  agents: { session: string; title?: string }[]; waiting: { since: number; resolving: boolean } | null;
}
export const branchName = (w: Tree): string => w.branch.replace(/^sb\//, '');
export function stateOf(w: Tree): string {
  if (w.waiting) return t('w_waiting');
  if (w.ahead > 0 && w.conflict_files?.length) return t('w_conflict', { base: w.base });
  if (w.empty) return t('w_empty');
  return [w.uncommitted_count ? (w.uncommitted_count === 1 ? t('w_uncommitted_one') : t('w_uncommitted', { n: w.uncommitted_count })) : '', w.ahead === 1 ? t('w_ahead_one') : w.ahead ? t('w_ahead', { n: w.ahead }) : '', w.landed ? t('w_landed') : '', w.behind ? t('w_behind', { n: w.behind, base: w.base }) : ''].filter(Boolean).join(' · ') || t('w_empty');
}
export const colorOf = (w: Tree, c: Colors): string => (w.waiting ? c.accent : w.ahead && w.conflict_files?.length ? c.bad : w.dirty ? c.warn : w.ahead ? c.good : c.faint);
