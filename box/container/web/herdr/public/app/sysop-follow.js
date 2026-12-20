// The Sysop typed a prompt into an agent (its `run`): the Studio goes to that agent, its newest lines shown, where the message just
// sent is. On a phone the Sysop's sheet closes (it covers the terminal); on a desktop the side panel stays and a Sysop in focus (the
// whole stage) steps aside. The MCP server names the tab in the call's end (call.end `prompted`, events.py).
//
// It goes only where it does not take the page from the user: a goal the user asked for (a schedule or a trigger types in its own
// tabs), live (not a replay), on a visible page whose Sysop is open, and on a desktop not while a terminal has the keys (what is
// typed there would go to the other tab). Pure: the page's state and actions come in `env`, so tests run it in Node.

const TIMER_SOURCES = new Set(['schedule', 'trigger']);

// promptedTab(ev) -> the address of the agent a successful run typed its prompt into, or ''
export function promptedTab(ev) {
  if (!ev || ev.type !== 'call.end' || ev.ok === false) return '';
  return typeof ev.prompted === 'string' ? ev.prompted : '';
}

// followPrompt(address, env) -> whether the Studio went to it. env:
//   source        the goal's source (web, voice, mobile, schedule, trigger, ...); '' when the page does not know it yet
//   hidden        the page is not shown
//   mobile        the phone layout; sheetOpen: its Sysop sheet is up; panelOpen: the desktop's side panel is open
//   terminalFocused   a terminal has the keyboard focus (desktop)
//   activeId      the tab shown; known(address): the page lists that tab
//   closeSheet(), exitFocus(), reveal(address), connect(address), jumpToLive(), focusTerminal(), frame(fn)
export function followPrompt(address, env) {
  if (!address || TIMER_SOURCES.has(env.source) || env.hidden || !env.known(address)) return false;
  if (env.mobile ? !env.sheetOpen : !env.panelOpen) return false;
  const switching = env.activeId !== address;
  if (!env.mobile && switching && env.terminalFocused) return false;
  if (env.mobile) env.closeSheet();
  else env.exitFocus();
  env.reveal(address);
  if (switching) env.connect(address);
  env.jumpToLive();
  // again once the layout settled (the sheet closed, the terminal fitted to its new room)
  env.frame(() => env.frame(() => env.jumpToLive()));
  env.focusTerminal();
  return true;
}
