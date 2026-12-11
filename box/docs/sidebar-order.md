# The order of the agent list

The Web Studio's sidebar lists the agents by repository: a group for each git repository (or folder), its agent cards under it. The
order is the user's. Opening, closing or a change of state never moves a group or a card. The user moves them, folds what they don't
need to see, and the agents that wait on them are listed at the top instead of jumping up.

## The order

The server keeps the order (`layout-store.mjs`), so every page shows the same list: a phone and a laptop agree, and a reload changes
nothing. It is saved to `$XDG_STATE_HOME/swarmbox/layout.json` and holds:

- the groups in order;
- the cards of each group in order;
- the collapsed groups;
- the cards the user folded;
- each group's colour.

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
- On a phone, the sessions sheet keeps the same order; a row's ⋯ menu moves the agent and its repository (the sheet has no drag
  and no folding: every row keeps one height).

Every move shows a toast with *Undo*, and Ctrl+Z in the list undoes the last move or fold. The page applies a move at once, then sends
it (PATCH `/api/layout`). The server mends a list that names keys it does not know or leaves some out, so a page a step behind never
loses a card. Every page gets the new layout in a `layout` message.

## A group's head

One quiet line: the chevron, the repository's name, which takes the width, then what its git says as short signs with no border:

- `●3` files not committed, `↑2` commits not pushed, `↑…` a push running, `◌` a check running, `✕` a check failed or a push refused;
- the worktrees, a branch sign and how many (with an amber dot when one needs a look);
- the Sysop's context of the repository, its book sign;
- on a collapsed group, `!n` when agents need the user.

Each sign says its words on hover (and to a screen reader), and a click on it opens what it says: the repository's git, its worktrees,
its context. The group's actions show on hover or focus, between the name and the signs (the name gives them its room; the signs never
move under the pointer): *Fold the quiet ones* (when there are; its title says how many), ⋯ and +. A touch screen has no hover: ⋯ and
+ stay, and *Fold the quiet ones* is in ⋯. The ⋯ menu (or a right click on the head):

- *Fold the quiet ones* and *Unfold every agent*;
- *Collapse* or *Expand*, move up, to the top or down, *Collapse the others*, *Expand all*;
- *Git and worktrees…* and *Repository context…*, what the signs open.

## Folding

Nothing folds by itself: a card or a group changes height only when the user asks.

**A group** collapses under its chevron, or with a click on its name; ←/→ on the chevron; Alt+[ and Alt+] act on every group. A
collapsed group stays one line with how many agents it has, the agents small in a row, and how many need the user or work.

**A card** folds to one line in its place: its icon small, its name and its state. Its ⌄ button sits beside its number; it is always
shown on the open tab and on a folded card, and on hover or focus on the others. ← folds a card and → opens it again; the ⋯ menu does
the same. A folded card stays so until the user opens it or its tab. While folded, its line still shows its state as it changes
(working, needs you), and an agent that needs the user is listed under *For you*.

**Fold the quiet ones** folds, in one step to undo, every quiet agent of a repository (done or idle) but the open tab; an answer not
read yet folds too, and keeps its dot and its place under *For you*. *Unfold every agent* opens them again.

## What waits on you

*For you* is a plain list at the top of the agents: one line per agent, a dot (amber: needs you, a question or a dialog; green: an
answer not read yet), its name, why, its repository. The open tab is not in it. A click opens the tab, and its group if collapsed.
Alt+J goes to the next one, going round. The list shows four lines, then how many more. It is not there when nothing waits.

An answer not read yet also marks its card *NEW* (`card-status.js`, the unseen tracker).

## The last answer

When an agent is quiet (done or idle), its card (and its row in the phone's sheet) shows the first line of the last thing it wrote,
`↳` and one line, instead of its status line. It is text: a press on it opens the tab, as anywhere on the card, and the whole answer is
in the terminal. A card and a row keep their height.

The server reads it from the agent's own transcript (`last-reply.mjs`) and sends it in each snapshot (`replies`).

The registry says which agents have one, in `agent.conf` (see `docs/addons-design.md`):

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

An agent without `REPLY` (OpenCode keeps its conversations in SQLite, others in formats not read yet) shows its status line as before.

## Not yet

The native phone app (`/m/v1`) and the Terminal Cockpit still list the tabs in the order they were made.
