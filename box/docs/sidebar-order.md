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
- the cards the user folded or kept open;
- after how many quiet minutes a card folds by itself.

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
- From the menus: a card's ⋯ menu or a right click; a group's right click.
- On a phone, the sessions sheet keeps the same order; a row's ⋯ menu moves the agent and its repository (the sheet has no drag
  and no folding).

Every move shows a toast with *Undo*, and Ctrl+Z in the list undoes the last move or fold. The page applies a move at once, then sends
it (PATCH `/api/layout`). The server mends a list that names keys it does not know or leaves some out, so a page a step behind never
loses a card. Every page gets the new layout in a `layout` message.

## Folding

**A group** collapses under its chevron, or with a click on its name; ←/→ on the chevron; Alt+[ and Alt+] act on every group. A
collapsed group stays one line with how many agents it has, the agents small in a row, and how many need the user or work.

**A card** folds to one line in its place: its icon small, its name and its state. Its ⌄ button sits beside its number; it is always
shown on the open tab and on a folded card, and on hover or focus on the others. ← folds a card and → opens it again; the ⋯ menu does
the same.

- A card the user folded stays folded until they open its tab or unfold it.
- A card the user opened stays open until it works again.

**Folding by itself:** a card with nothing for the user (idle, or done with its answer already seen) folds after *Settings › Sessions ›
Fold quiet agents* minutes: 5, 15 (the default), 60 or never. The minutes count from its last change of state or the last time the user
was on its tab, whichever is later. That time is kept by each browser (`swarmbox-herdr-seen` in localStorage). These never fold by
themselves:

- the open tab;
- an answer not read yet;
- an agent that works, needs the user, is stuck or starting.

A folded card that starts working opens again.

## What waits on you

*For you* is a plain list at the top of the agents: one line per agent, a dot (amber: needs you, a question or a dialog; green: an
answer not read yet), its name, why, its repository. The open tab is not in it. A click opens the tab, and its group if collapsed.
Alt+J goes to the next one, going round. The list shows four lines, then how many more. It is not there when nothing waits.

An answer not read yet also marks its card *NEW* (`card-status.js`, the unseen tracker).

## The last answer

When an agent is quiet (done or idle), its card (and its row in the phone's sheet) shows the last thing it wrote, `↳` and one line,
instead of its status line. A press on that line shows the whole answer without opening the tab:

- in the sidebar, in the card, which grows (another press closes it);
- on a phone, in a sheet of its own over the list (its name, repository and agent, the answer, which scrolls when long, and *Open tab*).
  The rows of the phone's list always keep one height: nothing under the thumb moves.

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
