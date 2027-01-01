// The sessions over a stop of the box. A chat is kept by its engine. A terminal ends with the box: a shell stands again where it was (the terminals
// see to it), an agent has to be started again, and until then its session is `parked`: a place, a name and a conversation with no program.
//
// `due`: it is to come back by itself. That is on disk with the session, so a core that falls while it brings them back goes on with the rest.
import fs from 'node:fs';
import path from 'node:path';
import { Refusal } from '../api/refusal.mjs';
import { pathOf } from '../api/words.mjs';

const LABELS = { worktree: 'path', branch: 'branch', base: 'base', repo: 'repo' };
// what nobody chose as a name: the terminal's address, a shell, an agent; alone or with a number
const plain = (name, agent) => !name || /^(t\d+|shell(-\d+)?)$/.test(name) || name.replace(/-\d+$/, '') === agent;

/** What a terminal is labelled with once it is a session: so it is known again, whoever opened it and whatever fell. */
export function labelsFor(row, id, { home }) {
  const out = { 'swarmbox.session': id };
  if (row.agent && row.typed) out['swarmbox.agent'] = row.agent;
  if (row.agent && !row.title) {
    const dir = path.resolve(home, row.dir.replace(/^~(?=\/|$)/, home));
    const own = !plain(row.name, row.agent);
    out['swarmbox.title'] = own ? row.name : (dir !== home && path.basename(dir)) || row.agent;
    if (own) out['swarmbox.title_source'] = 'user';
  }
  return out;
}

export class Kept {
  constructor({ sessions, tabs, settings, home, firstShell, log }) { Object.assign(this, { sessions, tabs, settings, home, firstShell, log, placeBack: () => null, work: Promise.resolve() }); }

  /** After each list: `leave` are terminals nothing runs in any more, `first` says that the box has just started. */
  after({ leave, first }) {
    this.work = this.work.then(async () => {
      for (const tab of leave) await this.tabs.run(['close', tab]).catch((err) => this.log(`${tab} did not close: ${err.message}`));
      if (first && this.firstShell && !this.sessions.byId.size) await this.tabs.run(['open', '--name', 'shell', '--cwd', this.home]).catch((err) => this.log(`no first shell: ${err.message}`));
      // a worktree whose repository went away too: nobody can come back there. Any other is made again
      const lost = (r) => r.session.state === 'parked' && !/^c\d+$/.test(r.address) && r.session.worktree && !fs.existsSync(pathOf(r.session.folder, { home: this.home })) && !fs.existsSync(((r.spot || {}).worktree || {}).repo || '');
      if (first) for (const r of [...this.sessions.byId.values()].filter(lost)) await this.sessions.then(() => this.sessions.close(r));
      const back = this.settings.get('sessions.at_start') === 'autostart';
      for (const r of [...this.sessions.byId.values()].filter((x) => x.due)) {
        r.due = false;
        if (back) await this.bring(r).catch((err) => this.log(`${r.session.title} stays parked: ${err.message}`));
      }
      this.sessions.save();
    }).catch((err) => this.log(`${err.stack || err}`));
    return this.work;
  }

  /** A parked session at work again. */
  async bring(r) {
    if (r.session.state !== 'parked') return;
    const { agent, title } = r.session;
    const folder = pathOf(r.session.folder, { home: this.home });
    await this.placeBack(folder, (r.spot || {}).worktree);
    if (!fs.statSync(folder, { throwIfNoEntry: false })?.isDirectory()) throw new Refusal('folder_gone', `its folder is gone: ${folder}`);
    const { worktree: w, context, source, past, keep } = r.spot || {};
    const labels = {
      'swarmbox.session': r.session.id, 'swarmbox.title': title, 'swarmbox.title_source': source, 'swarmbox.past_titles': past && past.length ? JSON.stringify(past) : '',
      ...(w ? Object.fromEntries(Object.entries(LABELS).map(([k, v]) => [`swarmbox.${k}`, w[v]])) : {}), ...(keep === false ? { 'swarmbox.keep': 'off' } : {}),
    };
    await this.tabs.run(['open', '--cwd', folder, ...(agent ? ['--agent', agent, '--resume'] : []), ...(context === false ? ['--no-context'] : []), ...Object.entries(labels).filter(([, v]) => v).flatMap(([k, v]) => ['--label', `${k}=${v}`])]);
    const o = await this.tabs.now();
    await this.sessions.then(() => this.sessions.sawTabs(o));
    if (r.session.state === 'parked') throw new Refusal('not_opened', 'the terminal was opened and is gone', 502);
  }
}
