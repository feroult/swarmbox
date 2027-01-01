# The order of the agent list

The Web Studio's sidebar lists the agents, one line each, project by project: a project is a git repository (or a folder). The order is
the user's. Opening, closing or a change of state never moves a project or an agent. The user moves them; a quiet agent goes to sleep in
its place; and the agents that wait on the user are counted in the Inbox, a button with a count in the sidebar's foot, instead of jumping
up. A menu beside the search groups the list by state instead.

## The order

The server keeps the order (`layout-store.mjs`), so every page shows the same list: a phone and a laptop agree, and a reload changes
nothing. It is saved to `$XDG_STATE_HOME/swarmbox/layout.json` and holds:

- the groups in order;
- the cards of each group in order;
- the collapsed groups;
- the cards the user kept awake (`false`; `true`, folded, is only from before a card was one line: opening its tab drops it);
- each group's colour (`accents`) and the drawing the user gave its tile (`icons`; none: its letters);
- the tide's preferences: after how many quiet minutes a card dozes (`fold_after_min`: 0 for never, 5, 15 or 60; 15 by default) and the
  list's density (`density`: `all`, `tide` or `focus`; `tide` by default),
  and what it is grouped by (`group_by`: `project` or `state`; `project` by default);
- the tide's clocks, by card: when the user was last on it (`seen`) and when they last woke it (`woke`), in milliseconds of the page
  that told it. `seen` only goes forward, so a page a step behind never takes it back; `woke` is set, or put back by an undo. A time
  an hour or more ahead of this one's is refused, and a closed card's clocks are forgotten.

**What goes where:**

- What is new goes at the end: a new repository below the others, a new agent at the foot of its group.
- A card that closes leaves without moving another one.
- A group whose last agent closes keeps its place, and its next agent comes back there. Up to 200 groups are remembered; past that,
  the earliest empty ones go.
- A card is its address and the time it was made (herdr-core may give an old address to a new terminal).
- A group is its repository root (`repo:<root>`), else its folder (`dir:<cwd>`).
- A group's colour is given when it first shows: one no other group on screen has while there are colours left. The layout keeps it,
  so it stays the same when the groups move or others come and go. The user can give it another: a project on screen that has that one
  takes the old one, so two projects never look the same while there are colours left.

`Alt+1..9` and the top tabs follow the order on screen (`state.visualOrder`): the agents group by group, then the shells.

**Moving.**

- With the mouse: press an agent's line, or a project's tile, and move it 5 px.
- On a touch screen: hold it still for a moment, then move it (a swipe still scrolls the list). The others make room as it passes;
  Esc cancels.
- From the keyboard: Alt+↑/↓ on an agent, or on a project's tile, moves it one place; Alt+Shift+↑/↓ moves it to the top or the bottom.
- From the menus: an agent's ⋯ menu or a right click; the menu of a project's tile.
- On a phone, the drawer keeps the same order; the menu of a line moves the agent and the menu of a tile moves its project (the drawer has no drag).

A move says nothing: the list shows it. Ctrl+Z in the list undoes the last move or fold. The page applies a move at once, then sends
it to the box, which keeps one layout for every page. A list that names keys nobody knows or leaves some out is mended (`web/app/layout.js`),
so a page a step behind never loses a card: when another page changed the layout meanwhile, the move is made again on the new one.

## A line of the list

A project has a line of its own: its **tile**, with its color and two letters, its name, the git of its main folder beside it when something waits
there, and at the end **+**, a new agent in it, which comes with the pointer or the keyboard (a phone always has it). A press on the line, or Enter on its name, collapses or opens the project. The letters are the first ones of the first and the last word (*shop-media*: SM), or of the only word (*shop*: SH).

Its agents are under it, their avatars in one column that begins under its name: the avatar, the agent's name, where it works, and its state at the end.

While an agent works, its avatar jumps at its desk, its name is brighter, and at the end of its line, after the time, a blue light goes round a small ring. With reduced motion all of it is still.

An agent whose turn is over with a command still running (a build, a server) is not at work: it can be written to. At the end of its line a prompt (`>_`) is in a gray ring that turns slowly, with
how many before it when there is more than one. A new answer comes first: its green dot, then, once read, the ring.

The state is there only when it asks for a look: how long an agent at work is at it; *needs you* in amber; *error* in red; a green dot for an answer not read
yet; `◷` and the minutes when it is stuck. A dot always means a new answer, and what needs the user is a word, so color alone never tells them apart. One that needs the user, failed or
has a new answer has a brighter name. A quiet agent whose answer is read has nothing: how long ago, what it does or asks, its next step and its branch are in the words on hover. While its launcher waits (the environment, the project's first context) those words are in the place
of the state.

An agent in the main folder of its repository always has a small gray folder after its name, so it is plain who works in the checkout. The folder the agent is in now decides: one that
leaves its worktree gets it.

One in a worktree has in that place what changed in the worktree, in gray: `↑2` commits to merge, `●3` files to commit; a conflict, `⚠1`, in red. It shows while the agent works too. With no changes there is nothing.

On hover or focus, ⋯ and ✕ take the place of the state; the branch is in the words on hover. The line, the avatar and the beginning of the name do not move.

## The menu of a project

A press on the tile opens the project's menu; a press anywhere else on that line collapses or opens the project. The tile shows three dots while the pointer is on the line,
and a drag of it moves the project. The menu:

- *New agent here*;
- *Git and worktrees*, with what is most pressing (`↑2 push`, *3 uncommitted*, *pushing…*, *checks failed*) and how
  many worktrees have work that waits (`↑2 · 3 pending`), else how many worktrees;
- *Context*, the Sysop's context of the repository, with its age;
- *Wake the quiet ones*, when some sleep; *Collapse the project*, *Collapse the others*, *Expand all*;
- *Color and icon…*: one of six colours, and the letters or a drawing;
- *Move up*, *to the top*, *down*.

**Collapsed**, a project is its line alone, with how many of its agents need the user, in amber. ← on an agent collapses its project, → on the line opens it; Alt+[ and Alt+] act on every project.

## The git of every project

A button in the foot, beside the Inbox, says how many projects wait for the user: a main folder with commits to push or files to commit, a worktree with commits to
merge or files to commit, a conflict, a push or a check that failed. Its count is green, red when something failed. What an agent
changes as it works is not counted. No agent has a sign of the git of its project: it belongs to the repository.

A press on it opens the panel over the list: a line for each project with what waits there (*3 to push · 2 worktrees to finish*), in red after a failure or a conflict; one that is up to
date is a dim line. While a push or a check runs, the drawing of git grows and shrinks, in no color of its own, in the panel and on the buttons. The panel only tells: Esc or a press outside closes it.

The line of a project has the same sign for its main folder alone, with how many commits or files wait (collapsed, for its worktrees too, as their lines are
hidden, and a conflict or a failure goes first).

A press on a line of the panel, or on that sign, opens the same window, the one place where git is acted on. It has the tile and the name of the project, its main folder with *Push* and *Test and push*, and its
worktrees, each by the avatar and the name of its agent (by its branch when no agent is open in it) with its branch, what waits and the next step. A press on a worktree opens its own window, with the changes and the choices of the merge, and an arrow back to the project.

## By state

The menu beside the search (*Group: By project · By state*) can put the agents in three sections instead: *Waiting for you* (it asks, it is
stuck, it failed, or its answer is not read), *Working* and *Quiet*. A line says what its section needs:

- one that **waits** has a second line: what it asks, why it failed, since when it is stuck, or the first line of its new answer;
- one at **work** has how long it is at it; after them, in the same section, come those with only a command running;
- a **quiet** one is dimmed until the pointer or the focus is on it, with no `zZz` and no moon, and says what its worktree has to merge or commit. In the other sections that number comes with the
  pointer; a conflict always shows.

The tile of the project comes after the name, apart from the avatar; with the agents of one project only there is none.
*Working* is by time, the one that began last on top, so an agent that waited for you and goes on is the first of it; in
the other two the order is still the user's. Alt+1..9 follow the screen. A
section closes with a press on its title (kept in the browser). An agent whose state changes while the mouse is on the list stays where it is
until the mouse leaves.

## On a phone

The drawer is the same list: the same lines, tiles, sections and sleepers, with the search, the list's menu and the button for a new agent at
its top and the Inbox in its foot. What a finger does:

- a tap on a line opens its tab and closes the drawer; a tap on the tile opens the project's menu;
- the line of a project held for a moment (0.45 s), its tile too, opens the project's menu: its color fills the line meanwhile, and the line keeps
  it, out of the shade, while the menu is open. One the menu would cover moves up. A tap on the line collapses or opens the project;
- the line of an agent held for a moment opens its menu; no line draws a ⋯ (a screen reader still finds the button, and a keyboard shows it);
- the search keeps the lines whose name, project or branch has the words, in their projects, none asleep or collapsed.

On a screen of 860 px or less, these menus come from the bottom of the page over a shade, with the name on top and no keyboard shortcuts.

## The tide

A quiet agent (idle, or done with its answer read) goes down a ladder by the clock (`sidebar-order.js` `tideOf`). In the sidebar:

1. **Awake**; in the second half of its way to sleep, a small moon at the end of its line wanes, full when it shows and gone when the agent sleeps.
2. **Asleep**, after *Settings › Sessions › Quiet agents doze after* minutes: its line is dimmed where it is, with `zZz` at its end.

With the density *Focus*, it is a face in **the dock** instead: a row at the foot of its project, which ends with `zZz` and how many. A face
says the agent's name and its answer on hover; a press opens its tab.

The minutes count from the latest of: its last change of state, the last time the user was on its tab or read its card, the last time
the user woke it. A card is read when the pointer or the keyboard's focus stays on it (one awake) for two seconds
(`READ_MS`): from then it is seen like the open tab, its moon full again, until the user leaves it; a pointer that only passes over it counts
for nothing. The server keeps those times (the layout's `seen` and `woke`), so a phone and a laptop put the same agents to sleep: a
page tells it when the user leaves a tab or a card they read, when they wake agents, and once a minute while they stay on a tab or a
card. (A page that kept them in localStorage, `swarmbox-herdr-seen` and `swarmbox-herdr-woke`, gives them to the server once and drops
them.) These never go down the tide:

- the open tab (a tab open on another device stays awake here too while that page is on screen, as it tells the server once a
  minute; once it is not, it dozes after the minutes);
- an answer not read yet;
- an agent that works, needs the user, is stuck or starting, or left a command running;
- a card the user kept awake (*Keep awake* in its ⋯ menu): out of the tide until it works again (the server forgets it then).

Any change of state brings an agent back at once (it works again, asks for the user, finishes).

**Nothing changes under the pointer.** While the mouse is on the agent list, the clock of the tide stands still: nothing dozes or
docks under it. Half a second after the mouse leaves, the list catches up, and what the tide moved slides to its place (the cards
below it follow). What the user does (a click, a wake, a fold) shows at once.

**Opening and closing wait for nothing** (`web/app/soon.js`). An agent being opened has its row, in its project, and the stage at once, while the
box makes its worktree and its terminal; its session takes the place of that row. Whoever goes to another tab meanwhile stays there. One being
closed leaves at once and the next one of the list has the stage; an agent in a worktree is dimmed first, while the box says whether work is left in
it. What the box refuses comes back as it was, with the reason. The other rows slide to their places.

**On a phone**, the drawer shows the same ladder. In *Focus* the dock shows `zZz` and *wake N ↑* side by side, since nothing hovers there. The drawer is closed most of the time, so what the tide moved meanwhile is
kept and slides once it opens, from the places the rows had. With *reduce motion* on, nothing slides and the z stand still.

**Waking.**

- One: a press on it, or on its face in the dock (→ wakes it without opening it).
- A project: *Wake the quiet ones* in its menu; the sleep sign at the end of its dock says *wake N ↑* when the pointer is on it, in its place (a touch screen always
  shows it).
- All: *Wake the quiet ones* in the list's menu; with *Focus*, when agents sleep in two projects or more, one quiet line at the foot of the list, `zZz N asleep · wake all · Alt+W`; Alt+W
  anywhere.

Waking is no mode: the agents are cards again, their clock from then, and doze again after the minutes. Every wake shows a toast with
*Undo* (Ctrl+Z in the list too).

**The density** (*Show: All · Tide · Focus* in the menu beside the search; kept by the server for every page):

- *All*: no agent sleeps;
- *Tide*: the ladder above;
- *Focus*: only the agents that work or wait on the user, the open tab and an answer not read stay; the quiet ones go to the dock at once
  (one the user woke stays for one round of minutes). By state, the section *Quiet* starts closed.

## The Inbox

What waits on the user, as **a button at the end of the sidebar's foot**, always there, with how many wait: amber when one asks for the
user, green when there are only new answers, no count when nothing waits. It is outside the list, so what waits never moves a card.

A press on it opens the list upwards, **over the cards**; Esc, a press outside it or the button again closes it. At its top, ✓✓ marks the
new answers read (with Undo). ↑/↓, Home and End move between its rows. It is at the same place in the
phone's drawer.

One row per agent, two lines like a card:

- its face, its name, its repository (the repository's colour in its dot), then a tag, *asks* (amber) or *new* (green), and how long
  ago; on hover, the same place says what a click does (*answer ↵*, *read ↵*), so nothing moves;
- the question it asks, or the first line of its answer.

A bar of its kind's colour at its left; the next one Alt+J goes to has it longer. Who asks comes first, then the new answers, each in the
order of the list. The open tab is not in it. A row opens its tab: the list closes and the card shows (its group opens if collapsed),
and only that agent leaves the Inbox. Alt+J goes straight to the next one without the list.

An answer not read yet also marks its card *NEW* (`card-status.js`, the unseen tracker).

## The last answer

The first line of the last thing a quiet agent (done or idle) wrote is in its row of the Inbox and on hover of its face in the dock. A
card does not show it: the whole answer is in the tab.

The core reads it from the agent's own transcript (`container/core/replies.mjs`) and says it in the picture the page draws from (`replied` of the view `screens`).

The registry says which agents have one, in `agent.conf` (see [addons.md](addons.md)):

- `REPLY`: the format, `claude-jsonl` or `codex-rollout`;
- `REPLY_DIR`: the folder under the home;
- `REPLY_DIR_ENV`: a variable that, when set, is the folder that stands for the first one of `REPLY_DIR`.

How the file is found:

- through the session binding the statusline writes (`<SB_RUN_DIR>/tabs/<tab>.session.json`);
- for a rollout, as the newest one of the tab's folder made since the tab started. A folder two tabs of one agent share is left out,
  because it could be either.

**What is read:** only a `.jsonl` file inside `REPLY_DIR`, links resolved, and only its last 512 KB.

**The answer:** the last text after the user's last prompt. A turn stopped before any answer has none. Markdown marks are dropped and
the text is clipped to 4000 characters.

An agent without `REPLY` (OpenCode keeps its conversations in SQLite, others in formats not read yet) has its status line there.

## Not yet

The Terminal Cockpit lists the tabs in the order they were made.
