"""The contract of the box's tabs: what `swarmbox-tabs` (the facade: redaction, key parsing, locks, the rules for agents) asks of whatever
holds them. Two things do: the terminals of herdr-core (HerdrBackend, swarmbox-tabs.py) and the conversations of the Chat
(swarmbox_chats.py). A third kind of tab is one more TabsBackend, and nothing in the facade."""
from collections import namedtuple

Tab = namedtuple("Tab", "id index name cwd command pane panes active label")
ScreenCapture = namedtuple("ScreenCapture", "raw cursor alternate in_mode mode size lines")


class TabsError(Exception):
    """A failure of the tabs: `code` is a short word (no_such_tab, dialog_open, ...), `message` the text for a person."""

    def __init__(self, code, message=""):
        Exception.__init__(self, "%s: %s" % (code, message) if message else code)
        self.code, self.message = code, message


class TabsBackend:
    """Contract between the mux-agnostic Tabs facade (redaction, markers, key parsing, locking, agent rules) and a concrete multiplexer."""

    name = "abstract"

    def list_tabs_raw(self):
        """Return [Tab] in display order (the `active` flag is filled by Tabs.tabs())."""
        raise NotImplementedError

    def active_tab_id(self, tab_ids):
        """Return the id of the active tab among `tab_ids`, or None."""
        raise NotImplementedError

    def capture_screen(self, tab, lines):
        """Return ScreenCapture(raw, cursor, alternate, in_mode, mode, size, lines) for `tab`."""
        raise NotImplementedError

    def capture_plain_rows(self, tab):
        """Return plain (non-ANSI) screen rows for `tab`."""
        raise NotImplementedError

    def prepare_send(self, tab):
        """Run any backend-specific preparation before typing (nothing for herdr-core)."""

    def send_text(self, tab, text):
        """Type literal `text` into `tab`."""
        raise NotImplementedError

    def paste_text(self, tab, text):
        """The same as one paste, when the program in `tab` takes pastes; else typed."""
        self.send_text(tab, text)

    def send_key(self, tab, key):
        """Press a single normalized key name (from KEYS / C-x / M-x / F1..F12) in `tab`."""
        raise NotImplementedError

    def live_tab_ids(self):
        """Return a set of live tab ids (used by lock sweeping)."""
        return {t.id for t in self.list_tabs_raw()}

    def at_shell(self, tab):
        """Optional: a shell that takes commands is in front, whatever a program said there before."""
        return False

    def agent_left(self, tab):
        """Optional: the agent `tab` was opened for ended, and such a shell is in its place."""
        return False

    def tab_app(self, tab):
        """Optional: the `app` the program of `tab` reports with OSC 7501 (an agent says its name), or None."""
        return None

    def tab_state(self, tab):
        """Optional native agent state `(is_agent, state)` where state is dialog|busy|idle|unknown.
        Return None to fall back to screen-based agent_state() heuristics."""
        return None

    def tab_status(self, tab):
        """Optional native status dict (e.g. OSC 7501 state/progress/msg/app) for list_tabs()."""
        return None

    def tab_labels(self, tab):
        """Optional labels dict for `tab` (e.g. swarmbox.title, swarmbox.worktree)."""
        return {}

    def tab_requests(self, tab):
        """The user's last messages in `tab`, oldest first (a chat keeps them; of a terminal only the agent's own store knows)."""
        raise TabsError("unsupported", "%s is a terminal: it keeps no messages" % tab.id)

    def tab_status_ms(self, tab):
        """Optional: when the status of `tab` last changed (ms since the epoch), or None (the stuck detector, docs/stuck-detector.md)."""
        return None

    def tab_foreground(self, tab):
        """Optional: the name of the program in the foreground of `tab` right now, when the backend already knows it, or None."""
        return None

    def left_to_shell(self, tab):
        """The keys of the tab go to a shell now, not to the agent it was opened for."""
        return False

    def opened_at(self, tab):
        """Optional: when the terminal of `tab` was opened (seconds since 1970), 0 when it is not known."""
        return 0

    def tab_agent(self, tab):
        """Optional: the agent that runs in `tab` right now, by what the program says or is, or ''."""
        return ""

    def tab_more(self, tab):
        """What `watch` adds to the row of `tab`."""
        return {}

    def doorbell(self):
        """A process (subprocess.Popen) that writes something whenever a tab may have changed."""
        raise TabsError("unsupported", "backend %s cannot be watched" % self.name)

    def heard(self, line):
        """[(address, status)] of one line of the doorbell, which also changes what list_tabs_raw gives; None when lines were lost."""
        return []

    def following(self):
        """Whether the doorbell has told what there is."""
        return True

    def front(self):
        """The address of the tab last put before the person, '' when nobody said."""
        return ""

    def rename_tab(self, tab, title, source="user"):
        """Set display title metadata on `tab`."""
        raise TabsError("unsupported", "backend %s cannot rename tabs" % self.name)

    def set_labels(self, tab, labels):
        """Set arbitrary key=value labels on `tab`."""
        raise TabsError("unsupported", "backend %s cannot label tabs" % self.name)

    def open_tab(self, name=None, cwd=None, agent=None, labels=None, focus=False):
        """Open a new terminal tab (allowlisted agent or shell) and return its id; it becomes the active tab only with focus."""
        raise TabsError("unsupported", "backend %s cannot open tabs" % self.name)

    def focus_tab(self, tab):
        """Switch the active tab to `tab`."""
        raise TabsError("unsupported", "backend %s cannot focus tabs" % self.name)

    def close_tab(self, tab):
        """Close `tab` and end its program."""
        raise TabsError("unsupported", "backend %s cannot close tabs" % self.name)

    def kind(self, tab):
        """What `tab` is: "terminal", or "chat" (its row says so)."""
        return "terminal"

    def resolve_id(self, name):
        """The address that `name` leads to (a chat that is open in a terminal is its tab), or `name` as it is."""
        return name

    def deliver(self, tab, steps, submit=False, queue=False, slash=False, typed=False):
        """Optional: take a whole send at once and return its answer. None: the facade types the steps, key by key."""
        return None

    def answer(self, tab, text):
        """Answer the request that is open in `tab`, by the number of an option, its words, or words of one's own."""
        raise TabsError("unsupported", "%s is a terminal: answer its dialog with send --input" % tab.id)

    def open_chat(self, agent, cwd, labels):
        """Open `agent` in a chat instead of a terminal and return its address."""
        raise TabsError("unsupported", "the chat engine does not answer (swarmbox-chat restart)")
