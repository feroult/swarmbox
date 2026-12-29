// What the pages and the cockpit show of the Sysop, from what its engine left on disk: the real bots service over the folders the environment
// names (or those given), then what the Studio's page makes of it (app/bot-view.js). For tests that write those files by hand.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createBots } from '../../../container/bots/bots.mjs';
import { compare, lastRows } from '../../../container/bots/goals/runs.mjs';
import { actionOf, entryOf, hostError } from '../../../container/bots/goals/shape.mjs';
import { eventOf, panelOf, summariesOf } from '../../../container/web/herdr/public/app/bot-view.js';

const DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'sbdata-'));
fs.mkdirSync(path.join(DATA, 'swarmbox/addons/sysop/current'), { recursive: true });
fs.writeFileSync(path.join(DATA, 'swarmbox/addons/sysop/current/.swarmbox-env'), '');
process.on('exit', () => fs.rmSync(DATA, { recursive: true, force: true }));

export function viewOf({ state, run, now = Date.now } = {}) {
  const env = { ...process.env, XDG_DATA_HOME: DATA, ...(state ? { SB_STATE_DIR: state } : {}), ...(run ? { SB_RUN_DIR: run } : {}) };
  if (!env.SB_RUN_DIR) env.SB_RUN_DIR = path.join(DATA, 'none');
  const bots = createBots({ env, now, log: (l) => { throw new Error(l); } });
  bots.start();
  try { return bots.view('sysop'); } finally { bots.stop(); }
}

export const readSysopSnapshot = (terminals = [], where = {}) => panelOf(viewOf(where), { terminals, home: process.env.HOME || '', now: (where.now || Date.now)() });
export const readSummaries = () => summariesOf(viewOf());
/** `sysop`: the state folder of the engine. */
export const readAutomations = (sysop, seconds) => readSysopSnapshot([], { state: path.dirname(sysop), ...(seconds ? { now: () => seconds * 1000 } : {}) }).automations;
export const readNotes = (sysop) => readSysopSnapshot([], { state: path.dirname(sysop) }).notes;
export const changedRuns = (goals) => compare(goals).changed;
/** The turns the chat is given, of all of them. */
export const chatWindow = (rows) => lastRows(rows, { hostError });
/** A line of the engine's own events, as the Events tab draws it. */
export const systemEventRow = (ev) => eventOf(entryOf(ev, new Map(), process.env.HOME || ''), process.env.HOME || '');
/** A call as the engine writes it down, as the page words it: { fn, args }. */
export function callAct(call) { const { name: fn, args } = actionOf(call.tool, call.args); return { fn, args }; }
