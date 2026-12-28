// What stands in the place of the terminal when the tab shown is not one: today a conversation of the Chat (app/chat.js). The terminal
// (terminal.js) and the page (app.js) ask here and know no view by name, so another kind of tab is one more addTabView().
//
// A view: owns(address), show(address), hide() (at every terminal shown, hidden already or not), up() (one of its tabs is on the screen), focus() (the keys are its), paste(clipboardData),
// reveal(prompt) (leads to a prompt of the last-prompt bar; whether it did, maybe as a promise),
// away() (what feeds it does not answer: it stays on the screen as it is), rowsChanged() (the list of tabs is new), and
// follows(address) (where a tab that left the list goes on, or '').
const views = [];

export const addTabView = (view) => { views.push(view); };

/** The view a tab is drawn in; null for a terminal. */
export const viewOf = (address) => views.find((v) => v.owns(address)) || null;

/** The view on the screen; null when a terminal is. */
export const viewUp = () => views.find((v) => v.up()) || null;

/** The view of `address` takes the place of the terminal, or gives it back when the tab is a terminal. */
export function showViewOf(address) {
  const view = viewOf(address);
  for (const v of views) if (v !== view) v.hide();
  if (view) view.show(address);
  return view;
}

export const viewsRowsChanged = () => { for (const v of views) v.rowsChanged(); };
export const viewFollowing = (address) => views.map((v) => v.follows(address)).find(Boolean) || '';
