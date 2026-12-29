// The packages of the Studio (ws, @xterm/headless) for a test that runs its modules from the worktree: those of the image, or of the folder itself.
// `absent`: a reason to skip when there are none.
import fs from 'node:fs';
import { registerHooks } from 'node:module';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const WEB = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../container/web/herdr');
const from = [WEB, '/usr/local/share/swarmbox/herdr-web'].find((d) => fs.existsSync(path.join(d, 'node_modules', 'ws')));
export const absent = from ? false : 'the packages of the Studio are not installed';

if (from) {
  const there = path.join(from, 'x.mjs');
  registerHooks({
    resolve(name, context, next) {
      const ours = context.parentURL && context.parentURL.startsWith(pathToFileURL(WEB).href);
      return ours && /^(ws|@xterm\/)/.test(name) ? next(name, { ...context, parentURL: pathToFileURL(there).href }) : next(name, context);
    },
  });
}
