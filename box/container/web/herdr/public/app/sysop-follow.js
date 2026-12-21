// On a phone, the Sysop types a command or a prompt into a tab (its `run`, in a shell or an agent): its sheet closes (it covers the
// terminal) and the Studio shows that tab, its newest lines, where the text lands. The MCP server names the tab just before it types
// (`typing`, events.py), so the page is there while the text arrives. The desktop never moves: its side panel and the terminal beside it
// stay as the user left them.
//
// It goes only where it does not take the page from the user: a goal the user asked for (a schedule or a trigger types in its own
// tabs), live (not a replay), on a visible page whose Sysop sheet is up. Pure: the page's state and actions come in `env`, so tests
// run it in Node.

const TIMER_SOURCES = new Set(['schedule', 'trigger']);

// typingTab(ev) -> the address of the tab a run is about to type into, or ''
export function typingTab(ev) {
  return ev && ev.type === 'typing' && typeof ev.tab === 'string' ? ev.tab : '';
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
