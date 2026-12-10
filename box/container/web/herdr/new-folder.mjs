// A new folder for a new agent: the Studio's New folder (POST /api/dirs) and the app's (POST /m/v1/agents with new_folder,
// contracts/m-v1 1.18). It is made with the folders missing on its way, and `git init` runs in it when asked: all or nothing, so a
// failed git init leaves no folder behind, and a folder already there is refused, never reused (a typo must not start an agent in
// someone else's project).

import { execFile } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';

/** A refusal: `code` and `status` are what both APIs answer, `message` ends with the detail after ": ". */
export class NewFolderError extends Error {
  constructor(code, status, message) {
    super(message);
    this.code = code;
    this.status = status;
  }
}

// `git init` in the folder, with the user's own default branch: '' when it worked, else git's words
function gitInit(dir) {
  return new Promise((resolve) => {
    execFile('git', ['init', '--quiet'], { cwd: dir, timeout: 15000 }, (err, _stdout, stderr) => {
      resolve(err ? (String(stderr || '').trim().split('\n').pop() || err.message) : '');
    });
  });
}

/**
 * Makes `raw` (an absolute path) and runs git init in it when `gitInit`. Returns { path, undo }: undo() removes what this call made
 * (for a caller whose next step failed). Throws a NewFolderError: folder_exists (409), folder_failed (400 or 403), git_init_failed
 * (500, and nothing is left).
 */
export async function makeNewFolder(raw, { gitInit: wantGit = false } = {}) {
  if (typeof raw !== 'string' || !raw.startsWith('/')) throw new NewFolderError('bad_arg', 400, 'an absolute path is required');
  const dir = path.resolve(raw);
  if (fs.existsSync(dir)) throw new NewFolderError('folder_exists', 409, `already there: ${dir}`);
  let first;
  try {
    // the first folder this call made: removing it removes everything it made
    first = fs.mkdirSync(dir, { recursive: true });
  } catch (err) {
    const denied = err && (err.code === 'EACCES' || err.code === 'EPERM' || err.code === 'EROFS');
    throw new NewFolderError('folder_failed', denied ? 403 : 400, `the folder could not be made: ${err && err.message ? err.message : err}`);
  }
  const undo = () => {
    if (first) fs.rmSync(first, { recursive: true, force: true });
  };
  if (wantGit) {
    const err = await gitInit(dir);
    if (err) {
      undo();
      throw new NewFolderError('git_init_failed', 500, `git init failed, so the folder was not kept: ${err}`);
    }
  }
  return { path: dir, undo };
}
