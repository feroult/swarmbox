// On a phone, the Sysop typed a prompt into an agent (its `run`): its sheet closes (it covers the terminal) and the Studio shows that
// agent, its newest lines, where the message just sent is. The MCP server names the tab in the call's end (call.end `prompted`,
// events.py). The desktop never moves: its side panel and the terminal beside it stay as the user left them.
//
// It goes only where it does not take the page from the user: a goal the user asked for (a schedule or a trigger types in its own
// tabs), live (not a replay), on a visible page whose Sysop sheet is up. Pure: the page's state and actions come in `env`, so tests
// run it in Node.

const TIMER_SOURCES = new Set(['schedule', 'trigger']);

// promptedTab(ev) -> the address of the agent a successful run typed its prompt into, or ''
export function promptedTab(ev) {
  if (!ev || ev.type !== 'call.end' || ev.ok === false) return '';
  return typeof ev.prompted === 'string' ? ev.prompted : '';
}

// followPrompt(address, env) -> whether the Studio went to it. env:
//   source        the goal's source (web, voice, mobile, schedule, trigger, ...); '' when the page does not know it yet
//   hidden        the page is not shown
//   mobile        the phone layout (the desktop's is never moved); sheetOpen: its Sysop sheet is up
//   activeId      the tab shown; known(address): the page lists that tab
//   closeSheet(), reveal(address), connect(address), jumpToLive(), frame(fn)
export function followPrompt(address, env) {
  if (!env.mobile || !env.sheetOpen) return false;
  if (!address || TIMER_SOURCES.has(env.source) || env.hidden || !env.known(address)) return false;
  env.closeSheet();
  env.reveal(address);
  if (env.activeId !== address) env.connect(address);
  env.jumpToLive();
  // again once the layout settled (the sheet closed, the terminal fitted to its new room)
  env.frame(() => env.frame(() => env.jumpToLive()));
  return true;
}
