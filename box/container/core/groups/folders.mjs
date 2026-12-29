// The folders where an agent may start: the ones used last, what is in one, and making a new one.
import { execFile } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { readJson, writeJson } from '../../api/files.mjs';
import { folderOf, foldersIn, real } from '../repos.mjs';
import { line, refuse } from './programs.mjs';

const KEPT = 12;
const SHOWN = 6;

export default (box) => {
  const file = path.join(box.stateDir, 'folders.json');
  const place = (v) => { const p = line(v, 4096); return path.isAbsolute(p) ? path.resolve(p) : refuse(400, 'bad_path', 'give an absolute path'); };
  const used = () => ((readJson(file) || {}).used || []).filter((p) => typeof p === 'string');
  function note(dir) { if (used()[0] !== dir) writeJson(file, { used: [dir, ...used().filter((p) => p !== dir)].slice(0, KEPT) }); }

  function recent() {
    const out = new Map();
    for (const p of [...used(), ...box.liveFolders()]) {
      if (out.size >= SHOWN || out.has(real(p)) || !fs.statSync(p, { throwIfNoEntry: false })?.isDirectory()) continue;
      const f = folderOf(p);
      if (!f.worktree) out.set(real(p), f); // one of those is reached by its repository
    }
    return [...out.values()];
  }

  return {
    note,
    read: () => ({ home: box.home, recent: recent() }),
    views: {
      in(q) {
        const dir = place(q.get('path') || box.home);
        const o = foldersIn(dir) || refuse(404, 'not_a_folder', `not a folder that can be read: ${dir}`);
        return { ...o, self: folderOf(o.path) };
      },
    },
    actions: {
      /** All or nothing, with the folders missing on its way; one that is there is refused, never used: a slip must not start an agent in another project. */
      async create(target, { git = false }, { again }) {
        const dir = place(target);
        if (fs.existsSync(dir)) { if (again) return folderOf(dir); refuse(409, 'folder_exists', `already there: ${dir}`); }
        let first;
        try { first = fs.mkdirSync(dir, { recursive: true }); } catch (err) { refuse(['EACCES', 'EPERM', 'EROFS'].includes(err.code) ? 403 : 400, 'folder_failed', `the folder could not be made: ${err.message}`); }
        if (git === true) {
          const why = await new Promise((done) => { execFile('git', ['init', '--quiet'], { cwd: dir, env: box.env, timeout: 15000 }, (err, _, said) => done(err ? String(said || '').trim().split('\n').pop() || err.message : '')); });
          if (why) { fs.rmSync(first, { recursive: true, force: true }); refuse(500, 'git_init_failed', `git init failed, so the folder was not kept: ${why}`); }
        }
        return folderOf(dir);
      },
      used(target) { note(place(target)); return null; },
    },
  };
};
