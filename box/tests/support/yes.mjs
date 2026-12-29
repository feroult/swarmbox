// What a person does when an agent asks in its terminal whether it may work in this folder: looks which choice is marked, moves to yes, presses Enter.

import { execFileSync } from 'node:child_process';
import { until } from './core/kit.mjs';

const tabs = (...args) => JSON.parse(execFileSync('swarmbox-tabs', args, { encoding: 'utf8' }));

export async function yes(tab) {
  const shows = (re, what) => until(() => { const { text } = tabs('screen', tab); return re.test(text) && text; }, what);
  if (!/❯[^\n]*Yes/.test(await shows(/❯[^\n]*(Yes|No)/, 'the question'))) tabs('send', tab, '--input', '{Down}');
  await shows(/❯[^\n]*Yes/, 'the choice of yes');
  tabs('send', tab, '--input', '{Enter}');
}
