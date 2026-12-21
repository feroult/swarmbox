# The order of the agent list

The Web Studio's sidebar lists the agents by repository: a group for each git repository (or folder), its agent cards under it. The
order is the user's. Opening, closing or a change of state never moves a group or a card. The user moves them; a quiet agent goes
down the tide in its place (a card, a one-line doze, a face in its repository's dock); and the agents that wait on the user are counted
in the Inbox, one line at the top, instead of jumping up.

## The order

The server keeps the order (`layout-store.mjs`), so every page shows the same list: a phone and a laptop agree, and a reload changes
nothing. It is saved to `$XDG_STATE_HOME/swarmbox/layout.json` and holds:

- the groups in order;
- the cards of each group in order;
- the collapsed groups;
- the cards the user folded (`true`) or kept awake (`false`);
- each group's colour;
- the tide's preferences: after how many quiet minutes a card dozes (`fold_after_min`: 0 for never, 5, 15 or 60; 15 by default) and the
  list's density (`density`: `all`, `tide` or `focus`; `tide` by default);
- the tide's clocks, by card: when the user was last on it (`seen`) and when they last woke it (`woke`), in milliseconds of the page
  that told it. `seen` only goes forward, so a page a step behind never takes it back; `woke` is set, or put back by an undo. A time
  an hour or more ahead of the server's is refused, and a closed card's clocks are forgotten.

**What goes where:**

- What is new goes at the end: a new repository below the others, a new agent at the foot of its group.
- A card that closes leaves without moving another one.
- A group whose last agent closes keeps its place, and its next agent comes back there. Up to 200 groups are remembered; past that,
  the earliest empty ones go.
- A card is its address and the time it was made (herdr-core may give an old address to a new terminal).
- A group is its repository root (`repo:<root>`), else its folder (`dir:<cwd>`).
- A group's colour is given when it first shows: one no other group on screen has while there are colours left. The layout keeps it,
  so it stays the same when the groups move or others come and go.

`Alt+1..9` and the top tabs follow the order on screen (`state.visualOrder`): the agents group by group, then the shells.

**Moving.**

- With the mouse: press a card or a group's header and move it 5 px.
- On a touch screen: hold it still for a moment, then move it (a swipe still scrolls the list). The others make room as it passes;
  Esc cancels.
- From the keyboard: Alt+↑/↓ on a card, or on a group's chevron, moves it one place; Alt+Shift+↑/↓ moves it to the top or the bottom.
- From the menus: a card's ⋯ menu or a right click; a group's ⋯ menu or a right click.
- On a phone, the drawer keeps the same order; a row's ⋯ menu moves the agent and its repository (the drawer has no drag).

Every move shows a toast with *Undo*, and Ctrl+Z in the list undoes the last move or fold. The page applies a move at once, then sends
it (PATCH `/api/layout`). The server mends a list that names keys it does not know or leaves some out, so a page a step behind never
loses a card. Every page gets the new layout in a `layout` message.

## A group's head

One line of a fixed height (24 px), a grid: the chevron, the repository's name, which takes the width, what its git says as short signs
with no border, then the actions in a box of their own:

- `●3` files not committed, `↑2` commits not pushed, `↑…` a push running, `◌` a check running, `✕` a check failed or a push refused;
- the worktrees, a branch sign and how many (with an amber dot when one needs a look);
- the Sysop's context of the repository, its book sign and its age or state. The book takes the colour of the state and the word a
  step quieter, with no fill until the pointer is on it: green while it is fresh (under an hour), a cooler green under a day, then
  neutral; the accent with a line under the word while it is written; amber with a dot on the book when it failed or got no answer;
- on a collapsed group, `!n` when agents need the user.

Each sign says its words on hover (and to a screen reader), and a click on it opens what it says: the repository's git, its worktrees,
its context. The actions are ⋯ and +, a hairline apart from the signs, both always there: quiet at rest, a little brighter while the
pointer is on the head. Only colours change: nothing in the line moves or changes height under the pointer. The ⋯ menu (or a right
click on the head):

- *Wake the quiet ones* and *Unfold every agent*;
- *Collapse* or *Expand*, move up, to the top or down, *Collapse the others*, *Expand all*;
- *Git and worktrees…* and *Repository context…*, what the signs open.

## Folding

**A group** collapses under its chevron, or with a click on its name; ←/→ on the chevron; Alt+[ and Alt+] act on every group. A
collapsed group stays one line with how many agents it has, the agents small in a row, and how many need the user or work.

**The mini buttons** of a head and a card (⋯, +, ✕, ⌄) are one button: 22 px square with a 14 px drawing, 2 px apart and 6 px
before ✕, the one that ends something. A touch screen gets a 32 px tall target. They overflow their 18 px row evenly, so no card or
head grows; the ⋯ whose menu is open stays marked while the menu is there. On hover or focus a card's ⌄ ✕ take the place of its
number, which keeps their width, so nothing in the card moves when they appear; they sit 6 px into the card's margin, so ✕ is as far
from the card's top as from its right edge. Its ⋯ is in its foot, over the Alt+N hint and in ✕'s column.

**A card's state** is one pill: the state, a dot and a word, then past a hairline in the same box its work (`✓ main`, `↑2`, `●3`),
tinted by its own colour; the box's hairline takes the state's colour. A quiet agent's last answer takes the card's third line; on
hover or focus its next step shows in the same place (*✓ Safe to close*, *→ Review and merge*, *→ Commit or discard*), so the card
keeps its height.

**A card** folds to one line in its place: its icon small, its name and its state. Its ⌄ folds it; folded, it has no foot, so on hover
its line's number gives way to ⌃ ⋯ ✕, and ⌃ opens it again. ← folds a focused card and → opens it, and opening its tab opens it. A card the user folded stays so until they open it or its tab. While folded, its line still shows its state as it changes
(working, needs you), and an agent that needs the user is in the Inbox.

## The tide

A quiet agent (idle, or done with its answer read) goes down a ladder in its place, by the clock (`sidebar-order.js` `tideOf`):

1. **A card**, with a thin fuse at its foot that empties on the way to its doze.
2. **A doze**, after *Settings › Sessions › Quiet agents doze after* minutes: the one-line card, with the first line of its last answer
   in place of its state.
3. **The dock**, after three times that: it leaves the list and is a face (whole, in a small box) in a row at the foot of its
   repository, a line with a hairline border like a card's, which ends with a sleep sign, `zZz` and how many; the sign, not a faded
   face, says the agent sleeps. On hover a face takes its agent's colour in its border and fill; nothing moves. A face says the agent's name and its answer on hover; a press opens
   its tab.

The minutes count from the latest of: its last change of state, the last time the user was on its tab or read its card, the last time
the user woke it. A card is read when the pointer or the keyboard's focus stays on it (a whole card, not a doze) for two seconds
(`READ_MS`): from then it is seen like the open tab, its fuse full, until the user leaves it; a pointer that only passes over it counts
for nothing. The server keeps those times (the layout's `seen` and `woke`), so a phone and a laptop put the same agents to sleep: a
page tells it when the user leaves a tab or a card they read, when they wake agents, and once a minute while they stay on a tab or a
card. (A page that kept them in localStorage, `swarmbox-herdr-seen` and `swarmbox-herdr-woke`, gives them to the server once and drops
them.) These never go down the tide:

- the open tab (a tab open on another device stays awake here too while that page is on screen, as it tells the server once a
  minute; once it is not, it dozes after the minutes);
- an answer not read yet;
- an agent that works, needs the user, is stuck or starting;
- a card the user kept awake (*Keep awake* in its ⋯ menu): out of the tide until it works again (the server forgets it then).

Any change of state brings an agent back at once (it works again, asks for the user, finishes).

**Nothing changes under the pointer.** While the mouse is on the agent list, the clock of the tide stands still: nothing dozes or
docks under it. Half a second after the mouse leaves, the list catches up, and what the tide moved slides to its place (the cards
below it follow). What the user does (a click, a wake, a fold) shows at once.

**On a phone**, the drawer shows the same ladder. An idle agent's two z rise from its avatar, one that works has the beam and the bob of
the desktop's card, a doze ends its line with `zZz`, and the dock shows `zZz` and *wake N ↑* side by side, since nothing hovers there. A
row shrinks into its doze and its face slides into the dock. The drawer is closed most of the time, so what the tide moved meanwhile is
kept and slides once it opens, from the places the rows had. With *reduce motion* on, nothing slides and the z stand still.

**Waking.**

- One: a press on its face in the dock, or on its doze (→ wakes a doze too).
- A repository: the sleep sign at the end of its dock says *wake N ↑* when the pointer is on it, in its place (a touch screen always
  shows it); also
  *Wake the quiet ones* in its ⋯ menu.
- All: when agents sleep in two repositories or more, one quiet line at the foot of the list, `zZz N asleep · wake all · Alt+W`; Alt+W
  anywhere.

Waking is no mode: the agents are cards again, their clock from then, and doze again after the minutes. Every wake shows a toast with
*Undo* (Ctrl+Z in the list too).

**The density**, at the top of the list (*Agents: All · Tide · Focus*, kept by the server for every page):

- *All*: every agent a whole card (the user's folds stay);
- *Tide*: the ladder above;
- *Focus*: only the agents that work or wait on the user, the open tab and an answer not read stay cards; the quiet ones go to the
  dock at once (one the user woke stays a card for one round of minutes).

## The Inbox

What waits on the user, at the top of the agents: **one line of a fixed height, always there**, so an answer that comes or is read
never moves a card. The line: a tray, *Inbox*, the faces of who waits (up to three, an amber edge on one that asks; they give way first when the line is narrow), how many ask for
the user (amber) and how many answers are new (green), a chevron, then ✓✓ (on hover: mark the new answers read, with Undo) and
Alt+J. When nothing waits it says *nothing waits* and keeps its height.

A press on the line opens the list **over the cards** (it pushes none); Esc, a press outside it or the line again closes it. ↑/↓,
Home and End move between its rows. One row per agent, two lines like a card:

- its face, its name, its repository (the repository's colour in its dot), then a tag, *asks* (amber) or *new* (green), and how long
  ago; on hover, the same place says what a click does (*answer ↵*, *read ↵*), so nothing moves;
- the question it asks, or the first line of its answer.

A bar of its kind's colour at its left; the next one Alt+J goes to has it longer. Who asks comes first, then the new answers, each in the
order of the list. The open tab is not in it. A row opens its tab: the list closes and the card shows (its group opens if collapsed),
and only that agent leaves the Inbox. Alt+J goes straight to the next one without the list.

The cards mark what waits in their place too: an amber ring on one that asks, the unseen ring on an answer not read.

An answer not read yet also marks its card *NEW* (`card-status.js`, the unseen tracker).

## The last answer

When an agent is quiet (done or idle), its card (and its row in the phone's sheet) shows the first line of the last thing it wrote,
`↳` and one line, instead of its status line. It is text: a press on it opens the tab, as anywhere on the card, and the whole answer is
in the terminal. A card and a row keep their height.

The server reads it from the agent's own transcript (`last-reply.mjs`) and sends it in each snapshot (`replies`).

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

An agent without `REPLY` (OpenCode keeps its conversations in SQLite, others in formats not read yet) shows its status line.

## Not yet

The native phone app (`/m/v1`) does not get this order. Its snapshot lists the agents in tab order (the order the terminals were
made, their `index`), and the folders in the order their first agent comes in that list (`container/web/herdr/mobile-dto.mjs`),
although the contract describes `folders` as in the Studio's group order (`contracts/m-v1/schemas/snapshot.schema.json`). The
Terminal Cockpit lists the tabs in the order they were made.
