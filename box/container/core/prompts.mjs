// What the box writes to an agent for a person who pressed a button: committing, resolving a conflict, checking what was merged, fixing a push. It is
// written in the language of the agents (the settings `language.agents`, `language.people` and `language.seen`), and says that the box sent it, so its
// language is not the person changing theirs. The language of commits and code is the repository's own: every prompt leaves it to the agent.

export const CATALOG = {
  'en-US': {
    origin: '[UI action]',
    reply: "If the user has already written in this conversation, keep replying in the language they use; otherwise, reply in English.",
    reply_unknown: "Respond in the conversation's current language.",
    commit_main: 'Review the uncommitted changes on the current branch, run relevant tests if needed, and create a clean git commit.',
    commit_worktree: 'Review our uncommitted changes in this worktree, run tests if relevant, and create a clean git commit.',
    resolve: 'Pull {base} into this worktree branch (git merge {base}), resolve any merge conflicts preserving both intents, run tests, and commit the resolution.',
    merged_one: 'Merged branch {branch} into {base}.',
    merged_many: 'Merged branches {branches} into {base}.',
    merged_none: 'Local commits on {base} are ready for verification.',
    commits: 'Commits: {list}.',
    files: 'Changed files: {list}.',
    more: ' (+{n} more)',
    verify_push_cmd: 'Please run the project verification (`{cmd}`) and any relevant tests. If everything passes, push {base} to origin. If anything fails, fix or report the failure before pushing.',
    verify_push: 'Please run the project verification/tests. If everything passes, push {base} to origin. If anything fails, fix or report the failure before pushing.',
    verify_cmd: 'Please run the project verification (`{cmd}`) and any relevant tests to confirm integration on {base}. Do not push yet; report the result (or fix any failure) so the user can review and push when ready.',
    verify: 'Please run the project verification/tests to confirm integration on {base}. Do not push yet; report the result (or fix any failure) so the user can review and push when ready.',
    fix_push_hook: 'Pushing {branch} to origin was refused by the pre-push hook ({hook}): "{reason}". Run what the hook runs, fix the failure, commit the fix, and push {branch} again.',
    fix_push: 'Pushing {branch} to origin was refused: "{reason}". Find out why and fix it (if origin has commits that {branch} lacks, integrate them first), then push {branch} again.',
  },
  'pt-BR': {
    origin: '[UI action]',
    reply: 'Se o usuário já escreveu nesta conversa, continue respondendo no idioma que ele usa; senão, responda em português do Brasil.',
    reply_unknown: 'Responda no idioma atual da conversa.',
    commit_main: 'Revise as mudanças não commitadas na branch atual, rode os testes relevantes se precisar e crie um commit git limpo.',
    commit_worktree: 'Revise as nossas mudanças não commitadas nesta worktree, rode os testes se fizer sentido e crie um commit git limpo.',
    resolve: 'Traga a {base} para a branch desta worktree (git merge {base}), resolva os conflitos de merge preservando as duas intenções, rode os testes e commite a resolução.',
    merged_one: 'A branch {branch} foi mergeada na {base}.',
    merged_many: 'As branches {branches} foram mergeadas na {base}.',
    merged_none: 'Os commits locais na {base} estão prontos para verificação.',
    commits: 'Commits: {list}.',
    files: 'Arquivos alterados: {list}.',
    more: ' (+{n} outros)',
    verify_push_cmd: 'Rode a verificação do projeto (`{cmd}`) e os testes relevantes. Se tudo passar, faça push da {base} para o origin. Se algo falhar, corrija ou relate a falha antes do push.',
    verify_push: 'Rode a verificação/os testes do projeto. Se tudo passar, faça push da {base} para o origin. Se algo falhar, corrija ou relate a falha antes do push.',
    verify_cmd: 'Rode a verificação do projeto (`{cmd}`) e os testes relevantes para confirmar a integração na {base}. Não faça push ainda; relate o resultado (ou corrija a falha) para o usuário revisar e fazer o push quando quiser.',
    verify: 'Rode a verificação/os testes do projeto para confirmar a integração na {base}. Não faça push ainda; relate o resultado (ou corrija a falha) para o usuário revisar e fazer o push quando quiser.',
    fix_push_hook: 'O push da {branch} para o origin foi recusado pelo pre-push hook ({hook}): "{reason}". Rode o que o hook roda, corrija a falha, commite a correção e faça o push da {branch} de novo.',
    fix_push: 'O push da {branch} para o origin foi recusado: "{reason}". Descubra o motivo e corrija (se o origin tem commits que faltam na {branch}, integre-os antes), depois faça o push da {branch} de novo.',
  },
};

/** The language to write to agents in, or null when nobody said: English then, and the agent keeps that of its conversation. */
export function localeOf(settings) {
  const [agents, people, seen] = ['agents', 'people', 'seen'].map((k) => settings.get(`language.${k}`));
  return agents !== 'auto' ? agents : people !== 'auto' ? people : seen !== 'none' ? seen : null;
}

const some = (list, n) => (Array.isArray(list) ? list.filter(Boolean).slice(0, n) : []);

export function prompts(settings) {
  const locale = localeOf(settings);
  const t = (key, vars = {}) => CATALOG[locale || 'en-US'][key].replace(/\{(\w+)\}/g, (m, k) => (vars[k] === undefined ? m : String(vars[k])));
  const said = (body) => `${t('origin')} ${body} ${t(locale ? 'reply' : 'reply_unknown')}`;
  const listed = (key, all, n, by) => (all && all.length ? [t(key, { list: some(all, n).join(by) + (all.length > n ? t('more', { n: all.length - n }) : '') })] : []);
  return {
    commit: (worktree) => said(t(worktree ? 'commit_worktree' : 'commit_main')),
    resolve: (base) => said(t('resolve', { base })),
    fixPush: ({ branch, reason, hook }) => said(t(hook ? 'fix_push_hook' : 'fix_push', { branch, reason, hook })),
    verify({ base, push, cmd, merged: { branches = [], commits = [], files = [] } = {} }) {
      const what = branches.length === 1 ? t('merged_one', { branch: branches[0], base }) : branches.length ? t('merged_many', { branches: branches.join(', '), base }) : t('merged_none', { base });
      return said([what, ...listed('commits', commits, 6, '; '), ...listed('files', files, 8, ', '), t(`${push ? 'verify_push' : 'verify'}${cmd ? '_cmd' : ''}`, { cmd, base })].join(' '));
    },
  };
}
