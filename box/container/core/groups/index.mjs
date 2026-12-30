// The administration of the box by groups (contracts/box-v1, "Administration"): what each one shows (`read`, and `views` that take a question),
// and what it does (`actions`). The programs of the box do the work, as processes of their own that never call the core.
//
// An action gives its result at once, or a work that takes longer: { work, lane, target, stoppable } becomes a job (jobs.mjs).
import { badRequest, notFound } from '../../api/refusal.mjs';
import addons from './addons.mjs';
import agents from './agents.mjs';
import box from './box.mjs';
import browser from './browser.mjs';
import clients from './clients.mjs';
import containers from './containers.mjs';
import files from './files.mjs';
import folders from './folders.mjs';
import logins from './logins.mjs';
import mcp from './mcp.mjs';
import models from './models.mjs';
import overview from './overview.mjs';
import packages from './packages.mjs';
import pages from './pages.mjs';
import power from './power.mjs';
import previews from './previews.mjs';
import repositories from './repositories.mjs';
import screens from './screens.mjs';
import settings from './settings.mjs';
import show from './show.mjs';
import stacks from './stacks.mjs';
import storage from './storage.mjs';
import traces from './traces.mjs';
import usage from './usage.mjs';
import worktrees from './worktrees.mjs';

const ALL = { addons, agents, box, browser, clients, containers, files, folders, logins, mcp, models, overview, packages, pages, power, previews, repositories, screens, settings, show, stacks, storage, traces, usage, worktrees };
export function groupsOf(tools) {
  const made = {};
  tools.read = (name) => made[name].read();
  for (const [name, make] of Object.entries(ALL)) made[name] = make(tools);
  tools.worktrees = made.worktrees;
  tools.previews = made.previews;
  const stops = [];
  const own = (o, k) => (o && Object.hasOwn(o, k) ? o[k] : null);
  return {
    names: Object.keys(made),
    has: (name) => Object.hasOwn(made, name),
    read(name, view, query) {
      const f = view ? own(made[name].views, view) : made[name].read;
      if (!f) throw notFound('address');
      return f(query);
    },
    act(name, { action, target, args }, more) {
      const f = own(made[name].actions, action);
      if (!f) throw badRequest(`${name} has no action ${action}`);
      return f(target || '', args, more);
    },
    /** An event of the box: some groups act on what happens in the sessions. */
    heard(e) { for (const g of Object.values(made)) if (g.heard) g.heard(e); },
    here: (client, m) => made.power.here(client, m),
    note: (dir) => made.folders.note(dir),
    start() { for (const g of Object.values(made)) if (g.start) { const stop = g.start(); if (typeof stop === 'function') stops.push(stop); } },
    stop() { for (const f of stops.splice(0)) f(); },
  };
}
