#!/usr/bin/python3 -S
"""swarmbox-tabs: the tabs of the box (the terminals of herdr-core, `hc`), a capability of the host. It is a
command line and, at the same time, the library the addons can import by path. No daemon: a call reads or acts on herdr-core and ends.

  swarmbox-tabs list                                     the tabs, a JSON list
  swarmbox-tabs active                                   the active tab, a JSON object
  swarmbox-tabs stuck [--minutes N]                      the tabs of `list` whose agent is possibly stuck: working, and neither its
                                                         status nor its transcript moved for N minutes (default SWARMBOX_STUCK_MINUTES,
                                                         else 10). Read only: nothing is done to them (docs/stuck-detector.md)
  swarmbox-tabs watch [--once]                           {"at": MS, "tabs": [the rows of `list`]} now and again at every change, one line each,
                                                         until its input ends (--once: one line). A terminal's row also has created_ms, argv
                                                         (its program in the foreground), chat (the label swarmbox.chat), keep and
                                                         context when they are off, empty (its program ended with herdr-core: nothing
                                                         runs in it yet), bare (a shell stands where its agent was before the box
                                                         restarted) and left (its agent ended: it is a shell now). passed: the
                                                         states the agents went through since the line before, in order. at grows: the
                                                         line with the higher one is the newer
  swarmbox-tabs screen TAB [--lines N]                   the text on the tab now (JSON object, see below)
  swarmbox-tabs requests TAB                             the user's last messages in a chat, oldest first, the secrets removed
  swarmbox-tabs send TAB (--run TEXT | --input TEXT) [--queue] [--slash] [--agent]
                                                         type into the tab. --run types TEXT and presses Enter; --input types TEXT as it is
                                                         ({Esc} {C-c} {Enter} {Up} ... are keys, see KEYS). TEXT "-" reads stdin (long or
                                                         multi-line text: one trailing newline is dropped). --queue types although the agent in
                                                         the tab is busy; --slash allows a first character "/" or "!" for an agent.
  swarmbox-tabs answer TAB TEXT                          answer the request that is open in a chat: the number of an option, its words, or
                                                         (a question) words of your own; one line per question, several numbers as 1,3
  swarmbox-tabs open [--name NAME] [--cwd DIR] [--agent AGENT] [--chat] [--resume] [--no-context] [--focus]
                                                         open a tab: a login shell, or an agent (or yolo: the default one). It opens in the
                                                         background (the active tab stays); --focus makes it the active tab, for a user action.
                                                         --chat opens the agent in a chat instead of a terminal (docs/chat-mode.md);
                                                         --resume goes on with its last conversation there, --no-context starts it
                                                         without what the box knows about the repository
  swarmbox-tabs focus TAB                                make TAB the active tab
  swarmbox-tabs close TAB                                end the program of TAB and remove the tab
  swarmbox-tabs redact                                   the text on stdin with the secrets removed, as a screen is: {"text": ...}
                                                         (the sysop's read_file uses it; no herdr-core needed)
  swarmbox-tabs redact-styled                            a screen with its colours on stdin (lines of text and SGR sequences), the secrets
                                                         removed: {"lines": [...], "styles": [[run...]...]} (see styled_lines; the
                                                         Mobile API's full-screen terminal; no herdr-core needed)

Output: JSON on stdout, always. Success: the object or list above; send answers {"ok":true,"tab":"t3","pane":"t3","submitted":BOOL}, plus "verified":BOOL after a text submitted to an agent. A
failure is {"err":CODE,"msg":TEXT} (also on stdout, so a program has one place to read) and a non-zero exit.
Exit codes: 0 ok; 1 the call was understood and refused or failed: no_such_tab ambiguous_tab dialog_open busy_tab slash_refused
not_submitted no_agent_here backend_error lock_error unsupported; 2 usage or a text that cannot be typed (usage, bad_body); 4 herdr-core is not there:
no_backend (no `hc` program, or an unknown SB_TABS_BACKEND), or no_session (the herdr-core server does not answer); 5 timeout (an `hc`
call, or an earlier send to the same tab still running).

Tabs.  A tab is a live terminal of herdr-core. The address is its terminal address "t3" (stable, never reused), and the label
"index:name" is accepted too, as is a bare index (1, 2 ... in the order the terminals were created) or a bare name; a name used by two
tabs is the error ambiguous_tab that lists the candidates. The active tab is the one named in <run folder>/herdr-active-tab (written by whoever opens or focuses a tab: the web
studio, the cockpit, `open --focus` and `focus` here), or the first tab when that file names none of them.
  list:    one object per tab: tab "t3" (the address), session (its name in the core, docs/core.md), label "1:name", index, name, dir, cmd, pane (the address again), panes, active (true
           for exactly one), and status when the program reported one (OSC 7501: state, progress, msg, app)
  screen:  {"tab", "pane", "text", "cursor", "alternate", "in_mode", "mode", "size", "lines"}; text is made from the text of the terminal:
           the last `lines` lines, the secrets removed (on whole lines, whatever the colours), then the markers written and a line longer
           than 1000 characters cut. Text of the terminal that looks like a marker has one more `[` (see to_marked)

Chats.  A conversation of the Chat (docs/chat-mode.md) is a tab too: address "c3", "kind": "chat" in its row, after the terminals. The commands
are the same: `screen` gives the conversation as text, with the request that waits and its options numbered; `send --run` gives it a message
under the same guards; `send --input` takes {Esc} (stop, or refuse the open request) and, with a request open, an answer. A chat that is open
in a terminal is not listed: its tab is, and the chat's address leads to it.

Environment.  SB_TABS_HC_BIN or SB_TABS_BIN (the hc program, default hc), SB_RUN_DIR (the run folder: the locks are in its subfolder tabs/
and the active tab in herdr-active-tab, default /tmp/swarmbox), SB_TABS_BACKEND (herdr, the only backend; a test seam). Every hc call has a
timeout.

Typing.  The text goes as literal UTF-8 over `hc connect` (a framed terminal.attach, in pieces of CHUNK bytes, no Enter), then, after
PAUSE seconds, each key (the Enter of --run too) as its own `hc keys` call: never one burst, because a terminal program that sees text and
Enter in one burst treats it as a paste and the Enter becomes a line break (docs/addons.md, "Typing into a tab": 0 of 4 at 600 characters).
An Enter to an agent also waits until its screen has stood still since the text (DRAWN_S), and a text of more than PASTE_OVER characters goes to
it as one paste when its program takes pastes, unless it is a command: an agent that takes in keys slowly reads an early Enter as a line break.
When the input box can be read and the text is not in it, something is open over it: dialog_open, and Enter is not pressed.
When the tab runs an agent (the state it reports with OSC 7501; else what its addon's screen adapter reads on the screen; or the command is
an agent of the registry) and the message submits text (text followed by Enter): a dialog is refused (dialog_open), a
busy agent is refused unless --queue, a text that starts with one of the agent's reserved prefixes (its RESERVED_PREFIXES: "/" and "!" by
default) is refused unless --slash (it would open a menu or run a shell command; every text that is submitted is checked, not only the first, and a body that submits more than one text to an agent needs
--queue, because the agent is busy after the first), and after the Enter the call checks that the end of the text left the input box,
pressing Enter once more only when it did not (not_submitted when it still did not). An agent whose input box cannot be read is checked by
the state it reports turning busy or to a dialog; "verified": false when nothing showed the submission (no second Enter then).
Plain --input (keys, or text without Enter) is not judged: it is how a dialog is answered and a busy agent interrupted.

The lock.  A send holds an flock on <run folder>/tabs/tab-<address>.lock for as long as it types (the kernel drops it however the process
dies), so two sends to one tab, from any processes, never interleave; the second waits up to LOCK_TIMEOUT seconds and then fails with timeout,
nothing typed. Reads (list, active, screen) take no lock. The lock files of tabs that are gone are deleted when there are more than LOCK_KEEP (64) of them.
No other state is kept.

The library.  Importing this file by path (importlib.util.spec_from_file_location) gives the class Tabs, the same calls without
a process: list_tabs(), active(), screen(tab, lines=None), send(tab, run=None, input=None, queue=False, slash=False), open_tab(name, cwd,
agent), focus_tab(tab), close_tab(tab); failures are raised as TabsError(code, message). Tabs(backend=...) takes any TabsBackend (the
contract between the facade and the multiplexer; HerdrBackend is the one of the box). The pure functions (redact, to_marked, parse_keys,
agent_state, input_box) are importable too. Recommended for an addon: run the command, not the library. The command is the contract (JSON,
exit codes, the lock, the timeouts, the same code path as every other caller, nothing to import from the host's files, a failure that cannot
take the addon's process down); the library is for tests and for this file's own main(). The cost is one Python start-up (about 15 ms) per call.
"""
# Standard library only. The contract with what holds the tabs is swarmbox_tabs_base.py; the chats are swarmbox_chats.py.
import contextlib
import fcntl
import json
import os
import re
import select
import struct
import subprocess
import sys
import threading
import time
from queue import Empty, Queue

for _d in (os.path.dirname(os.path.realpath(__file__)), "/usr/local/lib/swarmbox"):
    if os.path.isfile(os.path.join(_d, "swarmbox_agents.py")):
        sys.path.insert(0, _d)
        break
import swarmbox_agents  # noqa: E402  - the agent registry: which programs are agents (docs/addons.md)
import swarmbox_chats  # noqa: E402  - the conversations of the Chat, as tabs (docs/chat-mode.md)
from swarmbox_tabs_base import ScreenCapture, Tab, TabsBackend, TabsError  # noqa: E402

PAUSE = 0.15
SHELLS = ("bash", "sh", "dash", "zsh", "fish", "ash")
MAX_STEPS = 100          # steps (texts and keys) of one send: each key costs PAUSE plus an hc process (about 0.15 s)
LOCK_TIMEOUT = 30.0      # seconds a send waits for an earlier send to the same tab
LOCK_KEEP = 64           # lock files of tabs that are gone are deleted past this many (see Tabs._sweep_locks)
MAX_STDIN = 1 << 20      # bytes of a text read from stdin
CHUNK = 1024             # bytes of one DATA frame of `hc connect` when text is typed
PASTE_OVER = 400         # characters of a text that an agent gets as one paste: Codex and Antigravity take in typed ones too slowly
PASTE = (b"\x1b[200~", b"\x1b[201~")
INPUT_DATA, INPUT_AUTOMATIC = 0, 6      # the frame kinds of `hc connect` that carry input
WATCH_EVERY = 60.0       # seconds after which `watch` looks again although nothing rang
GATHER = 0.05            # seconds in which changes that come together are one
FRONT_EVERY = 0.5        # seconds between two looks at which tab is in front
TIMEOUT = 5.0            # seconds of one hc call
MAX_LINE = 1000          # characters of one line of a screen, cut after the secrets filter (see _render)
VERIFY_TIMEOUT = 5.0     # seconds to see the text leave the input box after an Enter
REDACTED = "[REDACTED]"


# exit code of the command for each error code (the others are 1); see the docstring
EXIT = {"usage": 2, "bad_body": 2, "no_session": 4, "no_backend": 4, "timeout": 5}
READY_MAX_S = 15.0     # an agent that has no model yet is waited for this long (_ready)
YOUNG_S, SETTLE_S, SETTLE_MAX_S = 20.0, 1.0, 6.0     # a terminal this young is typed into once its screen stood still this long (_settle)
DRAWN_S, DRAWN_MAX_S = 0.3, 2.0                    # before an Enter to an agent: the screen has stood still since its text (_drawn)
PAST_TITLES = "swarmbox.past_titles"     # the label with the older titles of a tab, a JSON list, newest first
MAX_PAST_TITLES = 4
JOINS = frozenset(["\u200d"] + [chr(c) for c in range(0xe0020, 0xe0080)])    # what holds the parts of one emoji or flag together


def clean_title(title):
    return re.sub(r"\s+", " ", "".join(c if c.isprintable() or c in JOINS else " " for c in str(title or ""))).strip()[:240]


def past_titles(raw):
    """The older titles of a tab, from its swarmbox.past_titles label (a JSON list of strings, newest first); [] for anything else."""
    try:
        val = json.loads(raw) if isinstance(raw, str) and raw.strip() else []
    except ValueError:
        return []
    out = []
    for x in val if isinstance(val, list) else []:
        if isinstance(x, str) and x.strip() and x.strip()[:60] not in out:
            out.append(x.strip()[:60])
    return out[:MAX_PAST_TITLES]


def next_past_titles(raw, old_title, new_title):
    """The older titles after a rename from old_title (a title, or none: a tab name is no title) to new_title."""
    old = str(old_title or "").strip()[:60]
    new_low = str(new_title or "").strip().lower()
    out = [old] if old and old.lower() != new_low else []
    out += [x for x in past_titles(raw) if x.lower() != new_low and x.lower() not in [o.lower() for o in out]]
    return out[:MAX_PAST_TITLES]


# ---------------------------------------------------------------------------------------------------------------- the secrets filter
# The one secrets filter of the box: every screen swarmbox-tabs reads passes through it. Its patterns run in linear time (no pattern
# rescans a long run from every position inside it); tests/fast/test_tabs_redact_dos.py measures that on adversarial text.

_PATTERNS = [
    re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----.*?(-----END [A-Z ]*PRIVATE KEY-----|\Z)", re.S),
    # A JWT may follow a dash or letters of a name (`id-eyJ...`). Linear: it is tried only from the start of its maximal run of token characters
    # (lookbehind); the atomic group runs on to the FIRST eyJ of the run, because a later eyJ of the same run fails exactly where the first did
    # (the rest of the run and what follows it are the same), so every run is scanned once. `(?<![A-Za-z0-9_])eyJ...` alone is quadratic on
    # "eyJ-eyJ-..." (13 s for 400000 characters). The part before eyJ is kept (group `keep`). It runs before `sk-`, which would take the first segment of `sk-eyJ...` and leave the rest.
    re.compile(r"(?<![A-Za-z0-9_-])(?P<keep>(?>(?:(?!eyJ)[A-Za-z0-9_-])*))eyJ[A-Za-z0-9_-]{8,}+\.[A-Za-z0-9_-]{8,}+\.[A-Za-z0-9_-]{8,}"),
    re.compile(r"\bsk-[A-Za-z0-9_-]{16,}"),
    re.compile(r"\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}"),
    re.compile(r"\bgithub_pat_[A-Za-z0-9_]{20,}"),
    re.compile(r"\b(?:AKIA|ASIA|AGPA|AIDA|AROA)[0-9A-Z]{16}\b"),
    re.compile(r"\bxox[abprs]-[A-Za-z0-9-]{10,}"),
    re.compile(r"\bAIza[0-9A-Za-z_-]{30,}"),
    # the body of a key whose BEGIN line fell outside the captured window: two or more long base64 lines in a row
    re.compile(r"(?m)^[ \t]*[A-Za-z0-9+/=]{32,}[ \t]*(?:\n[ \t]*[A-Za-z0-9+/=]{32,}[ \t]*)+"),
    # one long base64 run on a single line (`base64 -w0 ~/.ssh/id_rsa`): 120 characters or more. Linear: tried only from the start of the run.
    re.compile(r"(?<![A-Za-z0-9+/=])[A-Za-z0-9+/]{120,}={0,2}"),
]
_BEARER = re.compile(r"(?i)\b(bearer|basic)\s+[A-Za-z0-9._~+/=-]{8,}")
_AUTH = re.compile(r"(?i)\b(authorization|x-api-key|api-key|proxy-authorization)\s*[:=]\s*[^\r\n]+")
# Linear-time matching: a name (variable or flag) is matched only from the start of its maximal run of name characters (lookbehind) and the part
# before the first keyword is atomic, so every run is scanned once (an unbounded [..]* behind a bare \b rescans the rest of the run from every
# dash or dot inside it: quadratic, 100000 dashes took 110 s).
_KW = r"(?:key|token|secret|passw(?:or)?d|passwd|credential)"
_ASSIGN = re.compile(r"(?i)(?<![A-Za-z0-9_.-])((?>(?:(?!" + _KW + r")[A-Za-z0-9_.-])*)" + _KW + r"[A-Za-z0-9_.-]*+)([\"']?\s*[=:]\s*)(\"[^\"\n]*\"|'[^'\n]*'|[^\s\"']+)")
_FLAG = re.compile(r"(?i)(?<![a-z0-9-])((?>(?:(?!--)[a-z0-9-])*)--(?>(?:(?!" + _KW + r")[a-z0-9-])*)" + _KW + r"[a-z0-9-]*+)(\s+)(?!-)(\"[^\"\n]*\"|'[^'\n]*'|\S+)")
_USERFLAG = re.compile(r"(?<!\S)(-u|--user|--proxy-user)(\s+)(\"[^\"\n]*\"|'[^'\n]*'|\S+)")
_URLCRED = re.compile(r"(?i)(?<![a-z0-9+.-])([a-z0-9+.-]++://[^/\s:@]+):[^/\s@]+@")


def _secret(m):
    return (m.groupdict().get("keep") or "") + REDACTED


def _sub(pat, fn, text, org):
    """pat.sub(fn, text). With org (a list with one entry per character of text) it also returns the org of the new text: the characters
    that a match keeps (its common prefix with the replacement) keep their entry, the rest of the replacement takes the entry of the first
    character that was replaced. That is how the style of the screen follows the secrets filter."""
    if org is None:
        return pat.sub(fn, text), None
    out, o2, pos = [], [], 0
    for m in pat.finditer(text):
        old, new = m.group(0), fn(m)
        if new == old:
            continue
        k, lim = 0, min(len(old), len(new))
        while k < lim and old[k] == new[k]:
            k += 1
        cut = m.start() + k
        out.append(text[pos:cut])
        o2.extend(org[pos:cut])
        rest = new[k:]
        if rest:
            out.append(rest)
            o2.extend([org[min(cut, m.end() - 1)]] * len(rest))
        pos = m.end()
    out.append(text[pos:])
    o2.extend(org[pos:])
    return "".join(out), o2


_TOKEN_END = re.compile(r"[A-Za-z0-9_-]{16,}$")
_TOKEN_ROW = re.compile(r"[A-Za-z0-9_-]+$")


def _wrapped_spans(text):
    """Spans (start, end) of the secrets that a program wrapped with hard line breaks (a TUI at a narrow width): the rows are joined, the token
    patterns run on the joined text and each match is mapped back to the rows. A group is a row that ends with 16 or more token characters
    followed by rows made only of token characters, as long as each row but the last ends with 16 or more of them. The line-wise pass cannot
    see these: the continuation rows have no keyword or prefix."""
    spans, lines, pos, i = [], text.split("\n"), 0, 0
    starts = []
    for ln in lines:
        starts.append(pos)
        pos += len(ln) + 1
    while i < len(lines):
        j = i
        while j + 1 < len(lines) and _TOKEN_END.search(lines[j]) and _TOKEN_ROW.match(lines[j + 1]):
            j += 1
        if j == i:
            i += 1
            continue
        joined, idx = [], []
        for k in range(i, j + 1):
            joined.append(lines[k])
            idx.extend(range(starts[k], starts[k] + len(lines[k])))
        joined = "".join(joined)
        for pat in _PATTERNS:
            for m in pat.finditer(joined):
                a = m.end("keep") if "keep" in pat.groupindex and m.group("keep") is not None else m.start()
                b = m.end()
                run = None
                for q in range(a, b):
                    if run is not None and idx[q] == run[1]:
                        run[1] += 1
                    else:
                        if run is not None:
                            spans.append(tuple(run))
                        run = [idx[q], idx[q] + 1]
                if run is not None:
                    spans.append(tuple(run))
        i = j + 1
    return spans


def _replace_spans(text, org, spans):
    """text with each span replaced by REDACTED; a replacement takes the org entry of the first character it replaces."""
    out, o2, pos = [], [], 0
    for a, b in sorted(set(spans)):
        if a < pos:
            a = pos
        if b <= a:
            continue
        out.append(text[pos:a] + REDACTED)
        if org is not None:
            o2.extend(org[pos:a])
            o2.extend([org[a]] * len(REDACTED))
        pos = b
    out.append(text[pos:])
    if org is not None:
        o2.extend(org[pos:])
    return "".join(out), (o2 if org is not None else None)


def redact_tracked(text, org=None):
    """(text, org) with the secrets removed; org is None when it was None (see _sub)."""
    spans = _wrapped_spans(text)
    if spans:
        text, org = _replace_spans(text, org, spans)
    for pat in _PATTERNS:
        text, org = _sub(pat, _secret, text, org)
    text, org = _sub(_AUTH, lambda m: m.group(1) + ": " + REDACTED, text, org)
    text, org = _sub(_BEARER, lambda m: m.group(1) + " " + REDACTED, text, org)
    text, org = _sub(_URLCRED, lambda m: m.group(1) + ":" + REDACTED + "@", text, org)
    text, org = _sub(_FLAG, lambda m: m.group(1) + m.group(2) + REDACTED, text, org)
    text, org = _sub(_USERFLAG, lambda m: m.group(1) + m.group(2) + REDACTED if ":" in m.group(3) else m.group(0), text, org)
    text, org = _sub(_ASSIGN, lambda m: m.group(1) + m.group(2) + REDACTED if m.group(3) != REDACTED else m.group(0), text, org)
    return text, org


def redact(text):
    return redact_tracked(text)[0]


# ---------------------------------------------------------------------------------------------------------------- the markers
_ESC = re.compile(r"\x1b(?:\[([0-9;:?]*)([@-~])|\][^\x07\x1b]*(?:\x07|\x1b\\)|[()][0-9A-B]|[@-Z\\-_=>])")
_RED = {1, 9, 124, 160, 196, 197, 203, 167, 131, 88, 52}   # 256-colour reds that terminals use for errors


def _sgr(params, st, colon=False):
    """Apply one SGR sequence (a list of ints) to st = dict(rev, bold, dim, fg, bg). colon: the parameters were separated by colons."""
    i = 0
    if not params:
        params = [0]
    while i < len(params):
        n = params[i]
        if n == 0:
            st.update(rev=False, bold=False, dim=False, fg=None, bg=None, italic=False, under=False)
        elif n == 1:
            st["bold"] = True
        elif n == 2:
            st["dim"] = True
        elif n == 22:
            st["bold"] = st["dim"] = False
        elif n == 3:
            st["italic"] = True
        elif n == 23:
            st["italic"] = False
        elif n == 4:
            st["under"] = True
        elif n == 24:
            st["under"] = False
        elif n == 7:
            st["rev"] = True
        elif n == 27:
            st["rev"] = False
        elif 30 <= n <= 37:
            st["fg"] = n - 30
        elif 90 <= n <= 97:
            st["fg"] = n - 90 + 8
        elif n == 39:
            st["fg"] = None
        elif 40 <= n <= 47:
            st["bg"] = n - 40
        elif 100 <= n <= 107:
            st["bg"] = n - 100 + 8
        elif n == 49:
            st["bg"] = None
        elif n in (38, 48, 58):
            # 58 is the underline colour: its parameters are skipped, never read as SGR codes (58;5;7 would be reverse video)
            key = "fg" if n == 38 else "bg" if n == 48 else None
            if i + 1 < len(params) and params[i + 1] == 5 and i + 2 < len(params):
                if key:
                    st[key] = params[i + 2]
                i += 2
            elif i + 1 < len(params) and params[i + 1] == 2:
                # 2;r;g;b, or with a colour-space id between (38:2::r:g:b, 38:2:ID:r:g:b: the colon form has an empty or a numeric id)
                rgb = params[i + 2:i + 5]
                if len(params) - i - 2 >= 4 and colon:
                    rgb = params[i + 3:i + 6]
                    i += 1
                if len(rgb) == 3:
                    if key:
                        st[key] = ("rgb",) + tuple(rgb)
                    i += 4
                else:
                    i = len(params)
        i += 1


def _is_red(fg):
    if isinstance(fg, tuple):
        r, g, b = fg[1:]
        return r > 150 and g < 90 and b < 90
    return fg in _RED if isinstance(fg, int) else False


def _tags(st):
    """[sel] reverse video, [bg] a background colour (fzf and many menus mark the current line so), [err] red text. [bg] is dropped at render
    time when the span has no letter or digit (the logo of Claude Code is made of coloured blocks)."""
    t = []
    if st["rev"]:
        t.append("sel")
    elif st["bg"] is not None:
        t.append("bg")
    if _is_red(st["fg"]):
        t.append("err")
    return t


_LOOKALIKE = re.compile(r"(?<!\[)\[+(?=/?(?:sel|bg|err|REDACTED)\])")


def _parse(raw):
    """the text of a terminal, with its escape sequences -> (text, styles): the plain text (every escape sequence removed, trailing blank lines and the spaces
    at the ends of the lines dropped later by _render) and one tuple of tags per character, ("sel",), ("bg", "err") and so on, () for none.
    Text that looks like a marker (`[sel]`, `[/err]`, `[REDACTED]`...) gets one more `[` in front of it, so that program output cannot forge
    a marker (see to_marked)."""
    parts, styles = [], []
    st = dict(rev=False, bold=False, dim=False, fg=None, bg=None)
    for li, line in enumerate(raw.split("\n")):
        if li:
            parts.append("\n")
            styles.append(())
        pos = 0

        def add(text):
            parts.append(text)
            styles.extend([tuple(_tags(st))] * len(text))
        for m in _ESC.finditer(line):
            if m.start() > pos:
                add(line[pos:m.start()])
            pos = m.end()
            if m.group(2) == "m":
                try:
                    p = m.group(1) or ""
                    _sgr([int(x) if x else 0 for x in re.split(r"[;:]", p)], st, ":" in p)
                except ValueError:
                    pass
        if pos < len(line):
            add(line[pos:])
    text = "".join(parts)
    keep = len(text.rstrip())
    text, styles = text[:keep], styles[:keep]
    return _sub(_LOOKALIKE, lambda m: m.group(0) + "[", text, styles)


def _render(text, styles, max_line=0):
    """(text, styles) -> text with spans written [sel]text[/sel], [bg]text[/bg], [err]text[/err]. A span never crosses a line; the spaces at
    the ends of a span and spans of only spaces are dropped (a cursor is a reverse space), trailing spaces of a line are cut. A line longer
    than max_line (when it is not 0) is cut there, after the secrets filter, and says how much is missing."""
    out_lines, pos = [], 0
    for line in text.split("\n"):
        st = styles[pos:pos + len(line)]
        pos += len(line) + 1
        more = ""
        if max_line and len(line) > max_line:
            more = " [... %d more characters]" % (len(line) - max_line)
            line, st = line[:max_line], st[:max_line]
        res, i = [], 0
        while i < len(line):
            j = i + 1
            while j < len(line) and st[j] == st[i]:
                j += 1
            tags, piece = st[i], line[i:j]
            i = j
            if "bg" in tags and not any(c.isalnum() for c in piece):
                tags = tuple(t for t in tags if t != "bg")
            if tags and piece.strip():
                lead = piece[:len(piece) - len(piece.lstrip())]
                tail = piece[len(piece.rstrip()):]
                res.append(lead + "".join("[%s]" % t for t in tags) + piece.strip() + "".join("[/%s]" % t for t in reversed(tags)) + tail)
            else:
                res.append(piece)
        out_lines.append(("".join(res) + more).rstrip())
    return "\n".join(out_lines).rstrip("\n")


def to_marked(raw):
    """the text of a terminal, with its escape sequences -> text with spans written [sel]text[/sel], [bg]text[/bg], [err]text[/err] (see _render). Literal text of the
    pane that looks like a marker is escaped by one more `[`: `[sel]` in the pane reads `[[sel]`, `[[sel]` reads `[[[sel]`; a marker is a tag
    with a single `[`. The secrets filter is NOT applied here: the screen runs it on the plain text between _parse and _render, so that a
    marker in the middle of a secret cannot hide it."""
    return _render(*_parse(raw))


_CONTROL = re.compile(r"[\x00-\x08\x0b-\x1f\x7f\x80-\x9f]")
_RUN_KEYS = (("fg", "fg"), ("bg", "bg"), ("bold", "bold"), ("dim", "dim"), ("italic", "italic"), ("under", "underline"), ("rev", "inverse"))


def _style_key(st):
    return tuple(st.get(k) if k in ("fg", "bg") else (True if st.get(k) else None) for k, _ in _RUN_KEYS)


def _color(c):
    return "#%02x%02x%02x" % tuple(max(0, min(255, v)) for v in c[1:]) if isinstance(c, tuple) else max(0, min(255, c))


def styled_lines(raw, max_line=MAX_LINE):
    """a screen with its colours (lines of text and SGR sequences, as the Mobile API's full-screen terminal reads them) -> (lines, styles):
    the text of each line, the secrets removed as a screen's are (whole lines, whatever the colours; a replacement takes the style of what
    it replaced), and per line its runs {"at", "len", "fg", "bg", "bold", "dim", "italic", "underline", "inverse"} (code points; only
    the styled ones; a colour is a palette index or #rrggbb). A control character becomes a space; the spaces at the end of a line go
    unless a background or reverse video paints them; a line longer than max_line is cut."""
    parts, org = [], []
    st = dict(rev=False, bold=False, dim=False, fg=None, bg=None, italic=False, under=False)
    for li, line in enumerate(raw.replace("\r\n", "\n").split("\n")):
        if li:
            parts.append("\n")
            org.append(None)
        pos = 0

        def add(text):
            text = _CONTROL.sub(" ", text)
            parts.append(text)
            org.extend([_style_key(st)] * len(text))
        for m in _ESC.finditer(line):
            if m.start() > pos:
                add(line[pos:m.start()])
            pos = m.end()
            if m.group(2) == "m":
                try:
                    p = m.group(1) or ""
                    _sgr([int(x) if x else 0 for x in re.split(r"[;:]", p)], st, ":" in p)
                except ValueError:
                    pass
        if pos < len(line):
            add(line[pos:])
    text, org = redact_tracked("".join(parts), org)
    lines, styles, pos = [], [], 0
    for line in text.split("\n"):
        keys = org[pos:pos + len(line)]
        pos += len(line) + 1
        end = len(line)
        while end and line[end - 1] == " " and not (keys[end - 1] and (keys[end - 1][1] is not None or keys[end - 1][6])):
            end -= 1
        line, keys = line[:min(end, max_line)], keys[:min(end, max_line)]
        runs, i = [], 0
        while i < len(line):
            j = i + 1
            while j < len(line) and keys[j] == keys[i]:
                j += 1
            k = keys[i]
            if k and any(v is not None for v in k):
                run = {"at": i, "len": j - i}
                for (_, name), v in zip(_RUN_KEYS, k):
                    if v is not None:
                        run[name] = _color(v) if name in ("fg", "bg") else True
                runs.append(run)
            i = j
        lines.append(line)
        styles.append(runs)
    while len(lines) > 1 and not lines[-1] and not styles[-1]:
        lines.pop()
        styles.pop()
    return lines, styles


# ---------------------------------------------------------------------------------------------------------------- keys in braces
KEYS = {"Esc": "Escape", "Enter": "Enter", "Tab": "Tab", "BTab": "BTab", "Space": "Space", "BSpace": "BSpace", "Up": "Up", "Down": "Down",
        "Left": "Left", "Right": "Right", "Home": "Home", "End": "End", "PgUp": "PageUp", "PgDn": "PageDown", "Delete": "DC", "Insert": "IC"}
_TOKEN = re.compile(r"\{\{|\}\}|(?<!\$)\{([A-Za-z][A-Za-z0-9-]*)\}")


def parse_keys(text):
    """text with {Key} tokens -> [("text", str) | ("key", name)] (name: a value of KEYS, C-x, M-x or F1..F12, mapped to the spelling of `hc keys` by _hc_key_name). {{ and }} are a literal brace. A {word} that is not a known key stays
    the literal text it is ({"a": 1} is typed as it is). Names are CASE SENSITIVE and a `{` right after `$` is never a key, so `${Home}` and
    `${HOME}` stay shell variables. Known: the names in KEYS, C-a..C-z, M-<char>, F1..F12."""
    steps, pos, buf = [], 0, []

    def flush():
        if "".join(buf):
            steps.append(("text", "".join(buf)))
            del buf[:]
    for m in _TOKEN.finditer(text):
        buf.append(text[pos:m.start()])
        pos = m.end()
        tok = m.group(0)
        if tok in ("{{", "}}"):
            buf.append(tok[0])
            continue
        name = m.group(1)
        key = KEYS.get(name)
        if key is None and re.fullmatch(r"C-[a-z]", name):
            key = name
        elif key is None and re.fullmatch(r"M-[a-zA-Z0-9]", name):
            key = name
        elif key is None and re.fullmatch(r"F([1-9]|1[0-2])", name):
            key = name
        if key is None:
            buf.append(tok)
        else:
            flush()
            steps.append(("key", key))
    buf.append(text[pos:])
    flush()
    return steps


# ---------------------------------------------------------------------------------------------------------------- the state of an agent
# What an agent's screen says is its driver's knowledge, not this file's: the screen adapter of its addon (agent/screen.py, loaded by the
# registry: state, detect, input_box, submitted). An agent without one has the state it reports (OSC 7501) or none: "unknown".


def screen_adapter(agent):
    """the screen adapter (a module) of the agent named `agent` (an id, a command, an alias), or None"""
    aid = swarmbox_agents.resolve(agent) if agent else ""
    return swarmbox_agents.hook(aid, "screen") if aid else None


def _adapter_of_screen(rows):
    """(agent id, adapter) of the agent whose adapter recognises these rows as its screen (detect), or ("", None): an agent started under
    another process name (`hc run -- node ...`) is still seen by what it shows"""
    for a in swarmbox_agents.agents():
        if a["hooks"].get("screen"):
            ad = swarmbox_agents.hook(a["id"], "screen")
            fn = getattr(ad, "detect", None)
            try:
                if fn is not None and fn(rows):
                    return a["id"], ad
            except Exception:  # noqa: BLE001  - a broken adapter recognises nothing
                continue
    return "", None


def _adapter_state(ad, rows):
    try:
        st = ad.state(rows)
    except Exception:  # noqa: BLE001
        return "unknown"
    return st if st in ("dialog", "busy", "idle", "unknown") else "unknown"


def agent_state(rows, command=""):
    """(is_agent, state) for the rows of a plain screen: state is dialog, busy, idle or unknown. The tab runs an agent when `command`
    names one (the registry) or an agent's screen adapter recognises the rows; the state is that adapter's reading, else unknown."""
    if command and swarmbox_agents.is_agent(command):
        ad = screen_adapter(command)
        return True, (_adapter_state(ad, rows) if ad is not None else "unknown")
    aid, ad = _adapter_of_screen(rows)
    if ad is not None:
        return True, _adapter_state(ad, rows)
    return False, "unknown"


def input_box(rows, lenient=False, command=""):
    """The text of the input box of the agent of `command` (or of the agent that recognises the rows), by its screen adapter; None when
    there is no box, or no adapter that reads one."""
    ad = screen_adapter(command) if command else None
    if ad is None:
        _, ad = _adapter_of_screen(rows)
    fn = getattr(ad, "input_box", None) if ad is not None else None
    return fn(rows, lenient) if fn is not None else None


# ---------------------------------------------------------------------------------------------------------------- multiplexer backends


_HC_KEYS = {
    "Escape": "esc", "Enter": "enter", "Tab": "tab", "BTab": "shift+tab", "Space": "space", "BSpace": "backspace",
    "Up": "up", "Down": "down", "Left": "left", "Right": "right", "Home": "home", "End": "end",
    "PageUp": "pageup", "PageDown": "pagedown", "DC": "delete", "IC": "insert",
}


def _hc_key_name(key):
    """Map a normalized swarmbox session keys name (KEYS / C-x / M-x / F1..F12) to herdr-core's key spelling."""
    if key in _HC_KEYS:
        return _HC_KEYS[key]
    if key.startswith("C-") and len(key) == 3:
        return "ctrl+" + key[2].lower()
    if key.startswith("M-") and len(key) == 3:
        return "alt+" + key[2].lower()
    if re.fullmatch(r"F([1-9]|1[0-2])", key):
        return key.lower()
    return key.lower()


class HerdrBackend(TabsBackend):
    """Concrete TabsBackend talking to a herdr-core (hc) daemon.

    Uses `hc ls/get/read/keys --json` for queries and key presses, framed `hc connect` (`terminal.attach` DATA)
    for arbitrary literal UTF-8 text without Enter, and native OSC 7501 status via `tab_state()` when reported.
    """

    name = "herdr"

    def __init__(self, binary=None, timeout=TIMEOUT, run_dir=None):
        self.binary = binary or os.environ.get("SB_TABS_HC_BIN") or os.environ.get("SB_TABS_BIN") or "hc"
        self.timeout = timeout
        self.run_dir = run_dir or os.environ.get("SB_RUN_DIR") or "/tmp/swarmbox"
        self._meta = {}
        self._live = None       # address -> its terminal as the events keep it (watch); None: hc is asked

    def _raise_hc_error(self, kind, msg):
        low = (msg or "").lower()
        if kind in ("not_found", "finished") or "no terminal" in low or "has finished" in low:
            raise TabsError("no_such_tab", msg or "no such terminal")
        if kind == "blocked":
            raise TabsError("dialog_open", msg or "terminal is blocked on a dialog")
        if kind in ("not_running", "connection", "unavailable") or any(
            w in low for w in ("not running", "connection refused", "connect", "no such file", "server is not")
        ):
            raise TabsError("no_session", "herdr-core is not running (%s); start it with `hc server start`" % (msg or kind))
        raise TabsError("backend_error", msg or kind or "hc failed")

    def hc(self, *args, check=True):
        argv = [self.binary] + [str(a) for a in args]
        try:
            p = subprocess.run(argv, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=self.timeout)
        except subprocess.TimeoutExpired:
            raise TabsError("timeout", "hc %s did not answer in %g s" % (args[0] if args else "", self.timeout))
        except FileNotFoundError:
            raise TabsError("no_backend", "hc (herdr-core) is not installed")
        except OSError as e:
            raise TabsError("no_backend", "cannot run hc: %s" % (e.strerror or e))
        raw = p.stdout.decode("utf-8", "replace").strip()
        err_txt = p.stderr.decode("utf-8", "replace").strip()
        data = None
        if raw:
            try:
                data = json.loads(raw)
            except ValueError:
                data = None
        if isinstance(data, dict) and isinstance(data.get("error"), dict):
            if check:
                err = data["error"]
                self._raise_hc_error(str(err.get("kind", "")), str(err.get("message", "") or err_txt))
            return None
        if check and p.returncode != 0:
            self._raise_hc_error("", err_txt or raw or ("hc %s failed (exit %d)" % (args[0] if args else "", p.returncode)))
        return data

    @staticmethod
    def _cmd_of(entry):
        fg = entry.get("foreground")
        if isinstance(fg, dict) and fg.get("name"):
            return os.path.basename(str(fg["name"]))
        if entry.get("agent"):
            return os.path.basename(str(entry["agent"]))
        argv = entry.get("argv")
        if isinstance(argv, list) and argv:
            return os.path.basename(str(argv[0]))
        return ""

    def list_tabs_raw(self):
        if self._live is None:
            res = self.hc("ls", "--json")
            if not isinstance(res, dict):
                raise TabsError("backend_error", "unexpected answer from hc ls --json")
            said = res.get("terminals") or []
        else:
            said = [dict(t) for t in self._live.values()]
        entries = [e for e in said if isinstance(e, dict) and e.get("state", "live") == "live"]
        entries.sort(key=lambda e: (e.get("created_ms", 0), str(e.get("address", ""))))
        home = os.path.expanduser("~")
        tabs = []
        self._meta = {}
        for idx, e in enumerate(entries, 1):
            addr = str(e.get("address") or "")
            if not addr:
                continue
            self._meta[addr] = _read_status(e)
            name = str(e.get("name") or addr)
            fg = e.get("foreground")
            cwd = str((fg.get("cwd") if isinstance(fg, dict) else "") or e.get("cwd") or "")
            if home != "/" and (cwd == home or cwd.startswith(home + "/")):
                cwd = "~" + cwd[len(home):]
            cmd = self._cmd_of(e)
            tabs.append(Tab(addr, idx, name, cwd, cmd, addr, [addr], False, "%d:%s" % (idx, name)))
        return tabs

    def front(self):
        """The address last put before the person, '' when nobody said."""
        try:
            with open(os.path.join(self.run_dir, "herdr-active-tab"), encoding="utf-8") as f:
                return f.read().strip()
        except OSError:
            return ""

    def active_tab_id(self, tab_ids):
        cur = self.front()
        return cur if cur in tab_ids else tab_ids[0] if tab_ids else None

    def _get_meta(self, tab_id, fresh=False):
        if not fresh:
            cached = self._meta.get(tab_id)
            if isinstance(cached, dict) and "cols" in cached and "rows" in cached:
                return cached
        res = self.hc("get", "--json", tab_id, check=False)
        if isinstance(res, dict) and res.get("address"):
            self._meta[tab_id] = _read_status(res)
            return res
        return self._meta.get(tab_id) or {}

    def capture_plain_rows(self, tab):
        res = self.hc("read", "--json", tab.id)
        if not isinstance(res, dict):
            raise TabsError("backend_error", "unexpected answer from hc read --json")
        raw = str(res.get("text") or "")
        return [x.rstrip() for x in raw.split("\n")]

    def capture_screen(self, tab, lines):
        args = ["read", "--json"]
        if lines:
            args += ["--lines", str(int(lines))]
        args.append(tab.id)
        res = self.hc(*args)
        if not isinstance(res, dict):
            raise TabsError("backend_error", "unexpected answer from hc read --json")
        meta = self._get_meta(tab.id)
        cols = int(meta.get("cols") or 80)
        rows = int(meta.get("rows") or 24)
        alternate = res.get("how") == "stitched"
        return ScreenCapture(str(res.get("text") or ""), [0, 0], alternate, False, "", [cols, rows], None if alternate else lines)

    def prepare_send(self, tab):
        pass

    def left_to_shell(self, tab):
        """The keys of the terminal go to a shell now, not to the agent it was opened for."""
        meta = self._get_meta(tab.id, fresh=True)
        return (self.tab_foreground(tab) or "") in SHELLS and not swarmbox_agents.detect(meta, live=True)

    def _framed_write(self, tab_id, payload_bytes, paste=False):
        """Deliver raw UTF-8 bytes into `tab_id` via `hc connect` framed `terminal.attach` DATA without pressing Enter. `paste`: between the marks of a
        paste, when the program asked for them."""
        meta = self._get_meta(tab_id)
        cols = int(meta.get("cols") or 100)
        rows = int(meta.get("rows") or 30)
        try:
            proc = subprocess.Popen([self.binary, "connect"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        except FileNotFoundError:
            raise TabsError("no_backend", "hc (herdr-core) is not installed")
        except OSError as e:
            raise TabsError("no_backend", "cannot run hc: %s" % (e.strerror or e))

        def write_frame(ch, kind, data=b""):
            proc.stdin.write(struct.pack("<IBI", ch, kind, len(data)) + data)
            proc.stdin.flush()

        def read_exact(n):
            buf = bytearray()
            while len(buf) < n:
                chunk = proc.stdout.read(n - len(buf))
                if not chunk:
                    raise EOFError("hc connect closed stream early")
                buf.extend(chunk)
            return bytes(buf)

        deadline = time.monotonic() + self.timeout
        try:
            hello = json.dumps({"jsonrpc": "2.0", "id": 1, "method": "hello", "params": {"framed": True, "generation": 1}}) + "\n"
            proc.stdin.write(hello.encode("utf-8"))
            proc.stdin.flush()
            hello_line = proc.stdout.readline()
            if not hello_line:
                err = proc.stderr.read().decode("utf-8", "replace").strip()
                self._raise_hc_error("not_running", err or "hc connect exited during handshake")
            hello_msg = json.loads(hello_line.decode("utf-8", "replace"))
            if hello_msg.get("error"):
                e = hello_msg["error"]
                self._raise_hc_error(str(e.get("data", {}).get("kind", "")), str(e.get("message", "")))

            attach = json.dumps({
                "jsonrpc": "2.0", "id": 2, "method": "terminal.attach",
                "params": {"terminal": tab_id, "cols": cols, "rows": rows, "history": 0, "resumed": True},
            }).encode("utf-8")
            write_frame(0, 0, attach)

            channel = None
            while channel is None:
                if time.monotonic() > deadline:
                    raise TabsError("timeout", "hc connect timed out attaching to %s" % tab_id)
                hdr = read_exact(9)
                fch, fkind, flen = struct.unpack("<IBI", hdr)
                fpay = read_exact(flen)
                if fch == 0 and fkind == 0:
                    msg = json.loads(fpay.decode("utf-8", "replace"))
                    if msg.get("id") == 2:
                        if msg.get("error"):
                            e = msg["error"]
                            kind = str((e.get("data") or {}).get("kind", "")) if isinstance(e.get("data"), dict) else ""
                            self._raise_hc_error(kind, str(e.get("message", "")))
                        channel = int(msg["result"]["channel"])
                        # Text no person typed goes as AUTOMATIC_INPUT where the core takes it: as DATA it counts as the user's keys, and the
                        # Enter that follows (`hc keys`) then waits for about 3 s of quiet. The user's own typing still holds it back.
                        input_kind = INPUT_AUTOMATIC if msg["result"].get("automatic_input") is True else INPUT_DATA

            # what the terminal draws meanwhile is read and dropped: an agent that draws a lot as it opens would fill the pipe, and hc would never end
            modes = Queue()
            threading.Thread(target=_drop, args=(proc.stdout, modes), daemon=True).start()
            if paste and _takes_pastes(modes):
                payload_bytes = PASTE[0] + payload_bytes + PASTE[1]
            for i in range(0, len(payload_bytes), CHUNK):
                write_frame(channel, input_kind, payload_bytes[i:i + CHUNK])
            time.sleep(0.02)
            write_frame(channel, 2, b"")
            proc.stdin.close()
            proc.wait(timeout=max(0.5, deadline - time.monotonic()))
        except TabsError:
            proc.kill()
            proc.wait()
            raise
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
            raise TabsError("timeout", "hc connect did not finish in %g s" % self.timeout)
        except (EOFError, OSError, ValueError, KeyError) as e:
            proc.kill()
            err = proc.stderr.read().decode("utf-8", "replace").strip() if proc.stderr else ""
            proc.wait()
            self._raise_hc_error("", err or str(e))
        finally:
            for stream in (proc.stdin, proc.stdout, proc.stderr):
                if stream is not None:
                    try:
                        stream.close()
                    except OSError:
                        pass

    def send_text(self, tab, text):
        if not text:
            return
        self._framed_write(tab.id, text.encode("utf-8"))

    def paste_text(self, tab, text):
        self._framed_write(tab.id, text.encode("utf-8"), paste="\x1b" not in text)

    def send_key(self, tab, key):
        self.hc("keys", "--json", tab.id, _hc_key_name(key))

    def live_tab_ids(self):
        return {t.id for t in self.list_tabs_raw()}

    def tab_status(self, tab):
        meta = self._meta.get(tab.id)
        if not isinstance(meta, dict):
            return None
        st = meta.get("status")
        if not isinstance(st, dict) or not st.get("state"):
            return None
        out = {"state": str(st["state"])}
        if isinstance(st.get("progress"), (int, float)):
            out["progress"] = int(st["progress"])
        if st.get("msg"):
            out["msg"] = str(st["msg"])[:160]
        if st.get("app"):
            out["app"] = str(st["app"])[:32]
        if st.get("kind"):
            out["kind"] = str(st["kind"])[:32]
        if isinstance(st.get("background"), int) and st["background"] > 0:
            out["background"] = st["background"]
        return out

    def tab_status_ms(self, tab):
        meta = self._meta.get(tab.id)
        v = meta.get("status_ms") if isinstance(meta, dict) else None
        return v if isinstance(v, (int, float)) and not isinstance(v, bool) and v > 0 else None

    def tab_foreground(self, tab):
        # what `hc get` said (tab_labels fetched it): `hc ls` gives no foreground, so the command of a row would else be the program the
        # terminal started with (`bash -lic ...` for an agent launched from the Studio), never the agent running in it
        meta = self._meta.get(tab.id)
        fg = meta.get("foreground") if isinstance(meta, dict) else None
        name = fg.get("name") if isinstance(fg, dict) else None
        return os.path.basename(str(name)) if name else None

    def tab_labels(self, tab):
        meta = self._meta.get(tab.id)
        if isinstance(meta, dict) and isinstance(meta.get("labels"), dict):
            return meta["labels"]
        full = self._get_meta(tab.id, fresh=True)
        lbls = full.get("labels") if isinstance(full, dict) else None
        return lbls if isinstance(lbls, dict) else {}

    def tab_more(self, tab):
        meta = self._meta.get(tab.id)
        meta = meta if isinstance(meta, dict) else {}
        lbls = meta.get("labels") or {}
        fg = meta.get("foreground")
        argv = fg.get("argv") if isinstance(fg, dict) else None
        out = {"created_ms": int(meta.get("created_ms") or 0), "argv": [str(a) for a in argv] if isinstance(argv, list) else [],
               "size": [int(meta.get("cols") or 0), int(meta.get("rows") or 0)], "screen_title": " ".join(str(meta.get("title") or "").split())[:200]}
        since = self.tab_status_ms(tab)
        if since:
            out["since_ms"] = int(since)
        if lbls.get("swarmbox.chat"):
            out["chat"] = str(lbls["swarmbox.chat"])
        out.update({k: False for k in ("keep", "context") if lbls.get("swarmbox." + k) == "off"})
        if meta.get("reason") == "stopped_by_restart":
            out["empty"] = True
        if lbls.get("swarmbox.agent") and len(meta.get("argv") or []) <= 2 and not swarmbox_agents.detect(meta, live=True):
            out["bare"] = True
        return out

    def opened_at(self, tab):
        return int((self._meta.get(tab.id) or {}).get("created_ms") or 0) / 1000.0

    def at_shell(self, tab):
        return swarmbox_agents.at_shell(self._meta.get(tab.id))

    def agent_left(self, tab):
        return swarmbox_agents.left(self._meta.get(tab.id) or {})

    def tab_agent(self, tab):
        return swarmbox_agents.detect(self._meta.get(tab.id), live=True)

    def doorbell(self):
        """The process whose output says that something changed."""
        try:
            return subprocess.Popen([self.binary, "events", "--json"], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        except OSError as e:
            raise TabsError("no_backend", "cannot run hc: %s" % (e.strerror or e))

    def following(self):
        return self._live is not None

    def heard(self, line):
        """One line of the doorbell: keeps the terminals as they are now, and gives [(address, status)] of the states an agent went through. None: some lines
        were lost, and the list has to begin again."""
        try:
            o = json.loads(line)
        except ValueError:
            return []
        if not isinstance(o, dict):
            return []
        if isinstance(o.get("terminals"), list):          # what every connection begins with
            self._live = {str(t["address"]): t for t in o["terminals"] if isinstance(t, dict) and t.get("address")}
            return []
        p = o.get("params") if isinstance(o.get("params"), dict) else {}
        what, addr, data = p.get("type"), str(p.get("terminal") or ""), p.get("data") if isinstance(p.get("data"), dict) else {}
        if what == "missed":
            return None
        if self._live is None or not addr:
            return []
        if what == "removed":
            self._live.pop(addr, None)
        elif what == "created":
            self._live[addr] = data
        elif addr in self._live:
            t = self._live[addr]
            if what == "status":
                st = data.get("status") if isinstance(data.get("status"), dict) else None
                if (st or {}).get("state") != (t.get("status") or {}).get("state"):
                    t["status_ms"] = int(time.time() * 1000)
                t["status"], t["reported"] = st, bool(st)
                return [(addr, swarmbox_agents.effective_status(st) if st else None)]     # None: its agent is gone
            if what == "foreground":
                t["foreground"] = data
            elif what == "restarted":
                t.update(data, state="live")
            elif what == "finished":
                t.update(data, state="finished", status=None)
            elif what in ("labels", "title", "size", "keep"):     # `turn` says the state of the agent in the place of the terminal's own
                t.update(data)
        return []

    def rename_tab(self, tab, title, source="user"):
        self.set_labels(tab, {"swarmbox.title": title, "swarmbox.title_source": source})

    def set_labels(self, tab, labels):
        pairs = ["%s=%s" % (k, "" if v is None else v) for k, v in sorted((labels or {}).items()) if k]
        if not pairs:
            return
        self.hc("label", tab.id, *pairs)
        meta = self._meta.get(tab.id)
        if isinstance(meta, dict):
            lbls = dict(meta.get("labels") or {})
            for k, v in (labels or {}).items():
                if not k:
                    continue
                if v is None or v == "":
                    lbls.pop(k, None)
                else:
                    lbls[k] = str(v)
            meta["labels"] = lbls

    def _write_active(self, tab_id):
        try:
            os.makedirs(self.run_dir, mode=0o700, exist_ok=True)
            marker = os.path.join(self.run_dir, "herdr-active-tab")
            tmp = marker + ".tmp.%d" % os.getpid()
            with open(tmp, "w", encoding="utf-8") as f:
                f.write(str(tab_id))
            os.replace(tmp, marker)
        except OSError:
            pass

    def open_tab(self, name=None, cwd=None, agent=None, labels=None, focus=False, args=None, ask=False, resume=False, context=True):
        # --keep like every other terminal the box opens (mux/herdr.sh): an agent that exits leaves a shell in its place
        words = ["run", "--bg", "--keep", "--no-parent", "--json"]
        if name:
            words += ["--name", name]
        if cwd:
            words += ["--cwd", cwd]
        if isinstance(labels, dict):
            for k, v in sorted(labels.items()):
                if k and v is not None and str(v) != "":
                    words += ["--label", "%s=%s" % (k, v)]
        if agent and agent != "shell":
            # An interactive shell (-i), as the Web Studio starts an agent: `exec` and a non-interactive shell would run the
            # program itself and skip the agent's shell function (auto-approve, the box MCP servers). The worktree guard is off, as there:
            # the caller chose the folder. When the agent exits, a login shell takes its place.
            words += ["--"] + swarmbox_agents.build_argv(agent, "continue" if resume else "fresh", context=context, args=args, ask=ask)
        else:
            words += ["--", "bash", "-l"]
        res = self.hc(*words)
        addr = ""
        if isinstance(res, dict):
            addr = str(res.get("address") or (res.get("terminal") or {}).get("address") or "")
        if addr and focus:
            self._write_active(addr)
        return addr

    def focus_tab(self, tab):
        self._write_active(tab.id)

    def close_tab(self, tab):
        # end the program, then remove the finished terminal so it leaves no row behind
        self.hc("kill", tab.id)
        self.hc("rm", tab.id, check=False)

    def tab_app(self, tab):
        meta = self._get_meta(tab.id)
        st = meta.get("status") if meta else None
        app = st.get("app") if isinstance(st, dict) else None
        return app if isinstance(app, str) and app else None

    def tab_state(self, tab):
        """Return native OSC 7501 `(True, dialog|busy|idle)` when the program reported status, else None for heuristic fallback."""
        meta = self._get_meta(tab.id, fresh=True)
        if not meta or not meta.get("reported"):
            return None
        st = meta.get("status")
        if not isinstance(st, dict):
            return None
        state = st.get("state")
        if state == "blocked":
            return True, "dialog"
        if state == "working":
            return True, "busy"
        if state in ("idle", "done", "error"):
            return True, "idle"
        return None


def _drop(stream, first):
    """Read a terminal to its end; the first thing it draws, its screen and its modes, goes to `first`."""
    try:
        head = stream.read(9)
        first.put(stream.read(struct.unpack("<IBI", head)[2]) if len(head) == 9 else b"")
        while stream.read(1 << 16):
            pass
    except (OSError, ValueError):
        pass


def _takes_pastes(first):
    """Did the program of a terminal ask for the marks of a paste (mode 2004)? The screen begins with every mode off, then turns on what is on."""
    try:
        screen = first.get(timeout=1.0)
    except Empty:
        return False
    return screen.rfind(b"\x1b[?2004h") > screen.rfind(b"\x1b[?2004l")


def _read_status(term):
    """A herdr-core terminal with the status the box reads (swarmbox_agents.effective_status: an agent whose turn is over but that left a
    shell running says `working`; it is idle, so a send is typed at once and the sysop sees it waiting)."""
    st = term.get("status")
    if isinstance(st, dict):
        term["status"] = swarmbox_agents.effective_status(st)
    return term


BACKENDS = {"herdr": HerdrBackend}


def make_backend(name=None, binary=None, timeout=TIMEOUT, run_dir=None):
    """the backend: a TabsBackend given as it is, else the class of BACKENDS named by `name` or SB_TABS_BACKEND (default herdr)"""
    if isinstance(name, TabsBackend):
        return name
    chosen = name or os.environ.get("SB_TABS_BACKEND") or "herdr"
    cls = BACKENDS.get(chosen)
    if cls is None:
        raise TabsError("no_backend", "unknown tabs backend %r (known: %s)" % (chosen, ", ".join(sorted(BACKENDS))))
    terminals = cls(binary=binary, timeout=timeout, run_dir=run_dir)
    return swarmbox_chats.beside(terminals, run_dir=run_dir or "/tmp/swarmbox", timeout=timeout, redact=redact)


_OPTION = re.compile(r"^\s*(?:[❯›>*•-]\s*)?(?:\d+\s*[.)]|\[[a-zA-Z0-9]\])\s+\S")
_RULE = set("─╌━═-=│┃|╭╮╰╯ ")


def dialog_line(rows):
    """What a dialog on a screen asks: its question, after what it is about (the command, the file) when they are apart. '' when no option is seen."""
    lines = [ln.strip(" │┃|\t") for ln in rows if ln.strip() and not set(ln.strip()) <= _RULE]
    at = [i for i, ln in enumerate(lines) if _OPTION.match(ln)]
    if not at:
        return ""
    first = at[-1]
    while first - 1 in at:
        first -= 1
    above = lines[max(0, first - 4):first]
    if not above:
        return ""
    q = next((i for i in reversed(range(len(above))) if above[i].endswith(("?", ":"))), len(above) - 1)
    said = above[q]
    about = above[q - 1] if q and said.lower().startswith(("do you want to proceed", "would you like to run", "allow", "approve")) else next(
        iter(above[q + 1:]), "") if q + 1 < len(above) else ""
    return " ".join(("%s · %s" % (about, said) if about else said).split())[:200]


class Tabs:
    """Mux-agnostic tab facade (redaction, markers, key parsing, locking, agent rules) over a TabsBackend (default: HerdrBackend)."""

    def __init__(self, binary=None, run_dir=None, pause=PAUSE, timeout=TIMEOUT, verify_timeout=VERIFY_TIMEOUT, lock_timeout=LOCK_TIMEOUT,
                 backend=None):
        self.run_dir = run_dir or os.environ.get("SB_RUN_DIR") or "/tmp/swarmbox"
        self.backend = make_backend(backend, binary=binary, timeout=timeout, run_dir=self.run_dir)
        self.binary = getattr(self.backend, "binary", binary)
        self.pause, self.timeout, self.verify_timeout, self.lock_timeout = pause, timeout, verify_timeout, lock_timeout
        self._asked = {}                 # tab id -> (the time it stopped, what it asks)

    # ---- tabs
    def _windows(self):
        return self.backend.list_tabs_raw()

    def _shown(self, ids):
        return self.backend.active_tab_id(ids)

    def tabs(self):
        tabs = self._windows()
        shown = self._shown([t.id for t in tabs]) if tabs else None
        return [t._replace(active=t.id == shown) for t in tabs]

    def list_tabs(self, stuck_minutes=None, more=False):
        out = []
        threshold = swarmbox_agents.stuck_threshold_ms(minutes=stuck_minutes)
        now_ms = int(time.time() * 1000)
        for t in self.tabs():
            row = {"tab": t.id, "label": t.label, "index": t.index, "name": t.name, "dir": t.cwd, "cmd": t.command, "pane": t.pane,
                   "panes": t.panes, "active": t.active}
            kind = self.backend.kind(t)
            if kind != "terminal":
                row["kind"] = kind
            # the labels first: they come from `hc get`, which also has the status and the foreground that `hc ls` leaves out
            lbls = self.backend.tab_labels(t) or {}
            left = self.backend.agent_left(t)
            st = None if self.backend.at_shell(t) else self.backend.tab_status(t)
            if st:
                row["status"] = st
            if left:
                row["left"] = True
            fg = self.backend.tab_foreground(t)
            if fg:
                row["cmd"] = fg      # the program running now, not the one the terminal started with
            if lbls.get("swarmbox.title"):
                row["title"] = str(lbls["swarmbox.title"])[:60]
            if lbls.get("swarmbox.title_source") in ("user", "auto"):
                row["title_source"] = lbls["swarmbox.title_source"]
            past = past_titles(lbls.get(PAST_TITLES))
            if past:
                row["past_titles"] = past
            agent = "" if left else str(lbls.get("swarmbox.agent") or "").lower()
            typed = "" if left or agent not in ("", "shell") else self.backend.tab_agent(t)      # into a shell
            if lbls.get("swarmbox.session"):
                row["session"] = str(lbls["swarmbox.session"])
            if typed:
                row["typed"] = True
            if typed or agent not in ("", "shell"):
                row["agent"] = (typed or agent)[:24]
            if lbls.get("swarmbox.worktree"):
                row["worktree"] = {
                    "path": str(lbls["swarmbox.worktree"]),
                    "branch": str(lbls.get("swarmbox.branch") or ""),
                    "base": str(lbls.get("swarmbox.base") or ""),
                    "repo": str(lbls.get("swarmbox.repo") or ""),
                }
            if row.get("agent") and st and str(st.get("state") or "").split(":", 1)[0] == "blocked":
                asks = self._asks(t, st)
                if asks:
                    row["asks"] = asks
            if not row.get("agent") and not st and kind == "terminal" and fg and fg not in SHELLS:
                row["runs"] = True       # a command of a person, in a shell
            # a working agent silent for too long (docs/stuck-detector.md): a field to read, nothing is done to the tab
            if st and st.get("state") == "working":
                renv = {"SB_RUN_DIR": self.run_dir}
                sms = self.backend.tab_status_ms(t)
                stuck = swarmbox_agents.stuck_of(st, sms, swarmbox_agents.transcript_mtime_ms(t.id, renv), now_ms, threshold,
                                                 swarmbox_agents.status_seen(t.id, st, sms, now_ms, renv))
                if stuck:
                    row["stuck"] = stuck
            if more:
                row.update(self.backend.tab_more(t))
            out.append(row)
        return out

    def _asks(self, tab, status):
        """What the dialog of an agent asks, in one line: what it reports, else what is on its screen (read once for each time it stops)."""
        if str(status.get("msg") or "").strip():
            return " ".join(str(status["msg"]).split())[:200]
        key = (tab.id, self.backend.tab_status_ms(tab))
        if self._asked.get(tab.id, (None,))[0] != key:
            try:
                self._asked[tab.id] = (key, dialog_line(self._plain_rows(tab)))
            except TabsError:
                return ""
        return self._asked[tab.id][1]

    def watch(self, say, once=False, stdin=None):
        """Give `say` the tabs now and whenever they change, until `stdin` ends. herdr-core tells every change of a terminal, so nothing is asked again: what
        comes together is said once, and once a minute what only the clock changes (a stuck agent). `passed` holds every state an agent went through
        since the line before, in order, so a turn shorter than the time between two lines is not lost."""
        if once:
            say({"at": int(time.monotonic() * 1000), "tabs": self.list_tabs(more=True), "front": self.backend.front() or None})
            return
        bell, rest, passed = self.backend.doorbell(), b"", []

        def hear():
            nonlocal bell, rest
            got = os.read(bell.stdout.fileno(), 1 << 20)
            if not got:
                raise TabsError("no_session", "herdr-core stopped telling its events")
            *lines, rest = (rest + got).split(b"\n")
            for ln in lines:
                states = self.backend.heard(ln)
                if states is None:
                    self._hang_up(bell)
                    bell, rest = self.backend.doorbell(), b""
                    return
                passed.extend({"tab": t, "status": st} for t, st in states)
        try:
            began, last = time.monotonic(), None
            while not self.backend.following():
                if not select.select([bell.stdout], [], [], max(0, began + self.timeout - time.monotonic()))[0]:
                    raise TabsError("timeout", "herdr-core did not tell its terminals in %g s" % self.timeout)
                hear()
            while True:
                while select.select([bell.stdout], [], [], 0)[0]:
                    hear()
                began, front = time.monotonic(), self.backend.front()
                rows = self.list_tabs(more=True)
                if (rows, front) != last or passed:
                    say({"at": int(began * 1000), "tabs": rows, "front": front or None, "passed": passed[:]})
                    last = (rows, front)
                    passed.clear()
                rung, quiet_until = False, time.monotonic() + max(GATHER, 5 * (time.monotonic() - began))
                while self.backend.front() == front:        # a file that no event tells of
                    now = time.monotonic()
                    end = quiet_until if rung else began + WATCH_EVERY
                    if now >= end:
                        break
                    ready = select.select([stdin, bell.stdout], [], [], min(FRONT_EVERY, end - now))[0]
                    if stdin in ready and not os.read(stdin.fileno(), 65536):
                        return
                    if bell.stdout in ready:
                        hear()
                        rung = True
        finally:
            self._hang_up(bell)

    @staticmethod
    def _hang_up(bell):
        bell.kill()
        bell.wait()
        bell.stdout.close()

    @staticmethod
    def _sibling_bin(name, script_name):
        here = os.path.dirname(os.path.abspath(__file__))
        cand = os.path.join(here, script_name)
        if os.path.isfile(cand):
            return [sys.executable, cand]
        return [name]

    def rename_tab(self, tab, title, source="user"):
        src = str(source or "user").strip().lower()
        if src not in ("user", "auto"):
            raise usage_error("--source must be user or auto")
        clean = clean_title(title)
        if not clean:
            raise TabsError("bad_body", "title cannot be empty")
        t = self.resolve(tab)
        lbls = dict(self.backend.tab_labels(t) or {})      # before the rename: a backend may change its own dict
        old_title = str(lbls.get("swarmbox.title") or t.name)
        self.backend.rename_tab(t, clean, source=src)
        past = next_past_titles(lbls.get(PAST_TITLES), lbls.get("swarmbox.title"), clean)
        if past != past_titles(lbls.get(PAST_TITLES)):
            try:
                self.backend.set_labels(t, {PAST_TITLES: json.dumps(past, ensure_ascii=False) if past else ""})
            except TabsError:
                pass        # a backend without labels keeps the new title, only not the old one
        return {"ok": True, "tab": t.id, "title": clean, "old_title": old_title, "source": src}

    def label_tab(self, tab, labels):
        if not isinstance(labels, dict) or not labels:
            raise usage_error("at least one KEY=VALUE label is required")
        clean = {}
        for k, v in labels.items():
            key = str(k or "").strip()
            if not re.fullmatch(r"[a-zA-Z0-9._-]{1,64}", key):
                raise usage_error("invalid label key %r" % key)
            clean[key] = "" if v is None else str(v)[:512]
        t = self.resolve(tab)
        self.backend.set_labels(t, clean)
        return {"ok": True, "tab": t.id, "labels": clean}

    def open_tab(self, name=None, cwd=None, agent=None, worktree=False, title=None, focus=False, chat=False, args=None, ask=False,
                 more_labels=None, resume=False, context=True):
        """Only a user action changes the active tab: the tab opens in the background unless focus is asked."""
        ag = (agent or "shell").strip().lower()
        if ag == "yolo":
            ag = swarmbox_agents.default_agent() or ag
        if ag != "shell":
            known = ["shell"] + swarmbox_agents.ids()   # a declared agent that is not installed yet installs on first use (its shim)
            aid = swarmbox_agents.resolve(ag)
            if not aid or aid not in known:
                raise usage_error("unknown agent %r (known: %s)" % (ag, ", ".join(known)))
            ag = aid
        clean_name = None
        if name:
            # the rule of `hc run --name` (1-32 of a-z 0-9 - _)
            clean_name = re.sub(r"[^a-z0-9_-]", "-", str(name).strip().lower())[:32].strip("-") or None
        clean_cwd = None
        if cwd:
            expanded = os.path.expanduser(str(cwd).strip())
            if not os.path.isdir(expanded):
                raise TabsError("bad_body", "directory does not exist: %s" % cwd)
            clean_cwd = expanded
        labels = {}
        wt_info = None
        if worktree:
            src_dir = clean_cwd or os.getcwd()
            cmd = self._sibling_bin("swarmbox-worktree", "swarmbox-worktree.py") + ["create", src_dir]
            try:
                p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=20.0)
                data = json.loads(p.stdout) if p.stdout.strip() else {}
            except (OSError, ValueError, subprocess.TimeoutExpired) as exc:
                raise TabsError("backend_error", "worktree creation failed: %s" % exc)
            if p.returncode != 0 or not data.get("ok"):
                raise TabsError(str(data.get("err") or "backend_error"), str(data.get("msg") or "worktree creation failed"))
            clean_cwd = data["path"]
            wt_info = {
                "path": data["path"],
                "branch": data["branch"],
                "base": data["base"],
                "repo": data["repo_root"],
            }
            labels.update({
                "swarmbox.worktree": data["path"],
                "swarmbox.branch": data["branch"],
                "swarmbox.base": data["base"],
                "swarmbox.repo": data["repo_root"],
            })
        if title:
            clean_t = clean_title(title)
            if clean_t:
                labels["swarmbox.title"] = clean_t
                labels["swarmbox.title_source"] = "user"
        labels.update({k: v for k, v in (more_labels or {}).items() if k not in labels})
        with contextlib.nullcontext() if clean_name or chat else self._naming():
            if not clean_name and not chat:
                clean_name = self._free_name(labels.get("swarmbox.title") or ag)
            if chat:
                if ag == "shell" or args is not None or ask:
                    raise usage_error("--chat takes an agent, without --agent-args or --ask")
                tid = self.backend.open_chat(ag, clean_cwd or os.path.expanduser("~"), labels)
                if focus:
                    self.backend.focus_tab(Tab(tid, 0, tid, "", "", tid, [tid], False, tid))
            elif args is not None or ask:
                labels["swarmbox.agent"] = ag
                tid = self.backend.open_tab(name=clean_name, cwd=clean_cwd, agent=ag, labels=labels, focus=focus, args=args, ask=ask)
            elif ag != "shell" or labels:
                labels["swarmbox.agent"] = ag
                if not context:
                    labels["swarmbox.context"] = "off"
                tid = self.backend.open_tab(name=clean_name, cwd=clean_cwd, agent=ag, labels=labels, focus=focus, resume=resume, context=context)
            else:
                tid = self.backend.open_tab(name=clean_name, cwd=clean_cwd, agent=ag, focus=focus)
        res = {"ok": True, "tab": tid, "name": clean_name or ag, "agent": ag}
        if wt_info:
            res["worktree"] = wt_info
        if labels.get("swarmbox.title"):
            res["title"] = labels["swarmbox.title"]
        return res

    @contextlib.contextmanager
    def _naming(self):
        """One terminal at a time takes a free name, until it is there with it: two that open together would find the same one free."""
        folder = os.path.join(self.run_dir, "tabs")
        os.makedirs(folder, mode=0o700, exist_ok=True)
        with open(os.path.join(folder, "open.lock"), "a", encoding="utf-8") as f:
            fcntl.flock(f, fcntl.LOCK_EX)
            yield

    def _free_name(self, words):
        """A name of a terminal (`hc run --name`) no other has, from the words a person sees."""
        base = re.sub(r"[^a-z0-9_-]+", "-", words.lower()).strip("-")[:28].strip("-") or "tab"
        base = "tab-" + base if re.fullmatch(r"t\d+", base) else base
        used = {t.name.lower() for t in self._windows()}
        return base if base not in used else next(n for n in ("%s-%d" % (base, i) for i in range(2, len(used) + 3)) if n not in used)

    def focus_tab(self, tab):
        t = self.resolve(tab)
        self.backend.focus_tab(t)
        return {"ok": True, "tab": t.id, "label": t.label}

    def close_tab(self, tab):
        t = self.resolve(tab)
        self.backend.close_tab(t)
        return {"ok": True, "tab": t.id, "label": t.label}

    def active(self):
        """the dict of list_tabs() of the active tab; no_such_tab when the box has no tab"""
        for t in self.list_tabs():
            if t["active"]:
                return t
        raise TabsError("no_such_tab", "the box has no tab")

    def resolve(self, tab):
        """Tab for "t3" (the address), "1:name" (the label), "1" (the index) or "name". no_such_tab, or ambiguous_tab with the candidates."""
        tabs = self._windows()
        s = str(tab)
        s = self.backend.resolve_id(s)
        hit = [t for t in tabs if t.id == s] or [t for t in tabs if t.label == s] or [t for t in tabs if s.isdigit() and t.index == int(s)] \
            or [t for t in tabs if t.name == s]
        if not hit:
            low = s.strip().lower()
            hit = [t for t in tabs if str((self.backend.tab_labels(t) or {}).get("swarmbox.title") or "").strip().lower() == low]
        if not hit:     # a name the tab had before a rename (the autonamer renames while a conversation still calls it so)
            hit = [t for t in tabs if low in [p.lower() for p in past_titles((self.backend.tab_labels(t) or {}).get(PAST_TITLES))]]
        if not hit:
            raise TabsError("no_such_tab", "no tab %s; the tabs are: %s" % (s, ", ".join("%s (%s)" % (t.label, t.id) for t in tabs) or "none"))
        if len(hit) > 1:
            raise TabsError("ambiguous_tab", "the name %s is used by %s: use the id" % (s, ", ".join("%s (%s)" % (t.label, t.id) for t in hit)))
        return hit[0]

    # ---- the screen
    def _plain_rows(self, tab):
        return self.backend.capture_plain_rows(tab)

    def screen(self, tab, lines):
        t = self.resolve(tab)
        cap = self.backend.capture_screen(t, lines)
        text, styles = _parse(cap.raw)
        n = cap.lines
        if n:       # the capture may hold more than N lines (history and the screen): keep the last N
            rows = text.split("\n")
            if len(rows) > int(n):
                cut = len("\n".join(rows[:-int(n)])) + 1
                text, styles = text[cut:], styles[cut:]
        # the secrets are found in the plain text, whole lines, whatever the colours: the markers are written afterwards, and the cut of a long
        # line comes last, so no secret is cut in half
        text, styles = redact_tracked(text, styles)
        text = _render(text, styles, MAX_LINE)
        return {"tab": t.id, "pane": t.pane, "text": text, "cursor": list(cap.cursor), "alternate": bool(cap.alternate),
                "in_mode": bool(cap.in_mode), "mode": cap.mode, "size": list(cap.size), "lines": n}

    def requests(self, tab):
        t = self.resolve(tab)
        return {"tab": t.id, "requests": [redact(r) for r in self.backend.tab_requests(t)]}

    # ---- typing
    @contextlib.contextmanager
    def _lock(self, wid):
        """flock on <run folder>/tabs/tab-<address>.lock: one send at a time per tab, across processes; waits up to lock_timeout"""
        d = os.path.join(self.run_dir, "tabs")
        path = os.path.join(d, "tab-%s.lock" % re.sub(r"[^0-9A-Za-z]", "", wid))
        end = time.monotonic() + self.lock_timeout
        fd = None
        try:
            while fd is None:
                try:
                    os.makedirs(d, mode=0o700, exist_ok=True)
                    fd = os.open(path, os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW | os.O_CLOEXEC, 0o600)
                except OSError as e:
                    raise TabsError("lock_error", "cannot create the lock %s: %s" % (path, e.strerror or e))
                while True:
                    try:
                        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                        break
                    except OSError:
                        if time.monotonic() >= end:
                            raise TabsError("timeout", "an earlier send to the tab %s is still typing (waited %g s); nothing was typed" % (wid, self.lock_timeout))
                        time.sleep(0.02)
                try:
                    same = os.fstat(fd).st_ino == os.stat(path).st_ino
                except OSError:
                    same = False
                if not same:        # the sweep (_sweep_locks) deleted the file while we waited: what we hold is a lock nobody else sees; take the new file
                    os.close(fd)
                    fd = None
            yield
        finally:
            if fd is not None:
                os.close(fd)        # closing drops the lock

    def _sweep_locks(self):
        """Delete the lock files of tabs that are gone. An address is never reused, so the files of a box that opens and closes tabs for weeks would only
        pile up (empty files, in the run folder, which is gone at every start): past LOCK_KEEP files, those of tabs that no longer exist and that nobody
        holds are removed. Never fails."""
        d = os.path.join(self.run_dir, "tabs")
        try:
            names = [n for n in os.listdir(d) if re.fullmatch(r"tab-[0-9A-Za-z]+\.lock", n)]
            if len(names) <= LOCK_KEEP:
                return
            live = {"tab-%s.lock" % re.sub(r"[^0-9A-Za-z]", "", w) for w in self.backend.live_tab_ids()}
        except (OSError, TabsError):
            return
        for n in names:
            if n in live:
                continue
            try:
                fd = os.open(os.path.join(d, n), os.O_RDWR | os.O_NOFOLLOW | os.O_CLOEXEC)
            except OSError:
                continue
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)      # held by a send that is still typing: leave it
                os.unlink(os.path.join(d, n))                        # unlinked while we hold it: a waiter sees that in _lock and opens the new file
            except OSError:
                pass
            finally:
                os.close(fd)

    def _body(self, body):
        """(steps, submit, queue, slash) of a body, or bad_body."""
        ok = isinstance(body, dict) and 1 <= len(body) <= 4 and ("run" in body) != ("input" in body)
        if ok:
            ok = all(k in ("run", "input", "queue", "slash", "agent") for k in body) and all(isinstance(body[k], bool) for k in ("queue", "slash", "agent") if k in body)
        key = "run" if isinstance(body, dict) and "run" in body else "input"
        if not ok or not isinstance(body.get(key), str) or not body[key]:
            raise TabsError("bad_body", 'a send is --run TEXT or --input TEXT (a non-empty text), with the optional --queue, --slash and --agent')
        text = body[key]
        if "\x00" in text:
            raise TabsError("bad_body", "the text holds a NUL character")
        try:
            text.encode("utf-8")
        except UnicodeEncodeError:
            raise TabsError("bad_body", "the text is not valid Unicode (a lone surrogate)")
        steps = [("text", text), ("key", "Enter")] if key == "run" else parse_keys(text)
        if not steps:
            raise TabsError("bad_body", "nothing to type")
        if len(steps) > MAX_STEPS:
            raise TabsError("bad_body", "%d steps (texts and keys) in one message, at most %d: send it in several messages" % (len(steps), MAX_STEPS))
        has_text = any(k == "text" for k, _ in steps)
        return steps, has_text and any(k == "key" and v == "Enter" for k, v in steps), bool(body.get("queue")), bool(body.get("slash"))

    def send(self, tab, run=None, input=None, queue=False, slash=False, agent=False):
        """type into a tab: run=TEXT (TEXT and Enter) or input=TEXT (braces keys); returns {"ok", "tab", "pane", "submitted"}, and "verified"
        after a text submitted to an agent"""
        body = {k: v for k, v in (("run", run), ("input", input)) if v is not None}
        if queue:
            body["queue"] = True
        if slash:
            body["slash"] = True
        if agent:
            body["agent"] = True
        return self.send_body(tab, body)

    def _agent_of(self, tab, rows=None):
        """(agent id, screen adapter) of the agent a tab runs: the swarmbox.agent label, the program, the app it reports (OSC 7501), else
        the agent whose screen adapter recognises its screen. ("", None) for no agent."""
        lbls = self.backend.tab_labels(tab) or {}
        for name in (lbls.get("swarmbox.agent"), tab.command, self.backend.tab_app(tab)):
            aid = swarmbox_agents.resolve(name) if name else ""
            if aid:
                return aid, screen_adapter(aid)
        return _adapter_of_screen(self._plain_rows(tab) if rows is None else rows)

    def _agent_state_for(self, tab):
        """(is_agent, state, agent id, adapter): the state the program reports (OSC 7501) first, else its adapter's reading of the screen"""
        native = self.backend.tab_state(tab)
        if self.backend.at_shell(tab):      # an agent that ended may still be on the screen, with what it said last
            return False, "unknown", "", None
        rows = None if native is not None else self._plain_rows(tab)
        aid, ad = self._agent_of(tab, rows)
        if native is not None:
            return native[0], native[1], aid, ad
        if aid:
            return True, (_adapter_state(ad, rows) if ad is not None else "unknown"), aid, ad
        return False, "unknown", "", None

    def send_body(self, tab, body):
        """send() with its arguments as a dict: {"run": text} or {"input": text}, with the optional booleans "queue", "slash" and
        "agent" (only to an agent that runs: a shell would take the text for a command); bad_body for anything else"""
        steps, submit, queue, slash = self._body(body)
        t = self.resolve(tab)
        done = self.backend.deliver(t, steps, submit=submit, queue=queue, slash=slash, typed="input" in body)
        if done is not None:
            return done
        self._sweep_locks()
        with self._lock(t.id):
            self.backend.prepare_send(t)
            if body.get("agent") and self.backend.left_to_shell(t):
                raise TabsError("no_agent_here", "the agent of the tab does not run now, and its shell would get the text; nothing was typed")
            agent = False
            submitted = self._submitted(steps)
            adapter = None
            reserved = ()
            if submit:
                agent, state, aid, adapter = self._agent_state_for(t)
                a = swarmbox_agents.get(aid) if aid else None
                reserved = tuple(p for p in (a["reserved_prefixes"] if a else ["/", "!"]) if p)
                if agent:
                    if state == "dialog":
                        raise TabsError("dialog_open", "a dialog is open in the tab; answer it with input (a key), nothing was typed")
                    if state == "busy" and not queue:
                        raise TabsError("busy_tab", 'the agent in the tab is busy; nothing was typed (use --queue to queue the message, or interrupt it with --input {Esc})')
                    if len(submitted) > 1 and not queue:
                        # the state above is read once: after the first Enter the agent works, so the later texts would be typed into a busy agent
                        raise TabsError("busy_tab", 'the message submits %d texts to an agent, and the agent is busy after the first; nothing was typed (use --queue, or send one message per text)' % len(submitted))
                    if not slash and reserved and any(steps[i][1].startswith(reserved) for i in submitted):
                        raise TabsError("slash_refused", 'text that starts with %s is a command for the agent, not a prompt; nothing was typed (--slash allows it)'
                                        % " or ".join('"%s"' % p for p in reserved))
                if agent and state != "busy":
                    self._settle(t)
                    if not (reserved and any(steps[i][1].startswith(reserved) for i in submitted)):
                        self._ready(t, adapter)
            last_enter = max(i for i, (k, v) in enumerate(steps) if k == "key" and v == "Enter") if submit else -1
            verified = None
            for i, (kind, val) in enumerate(steps):
                if i and self.pause:
                    time.sleep(self.pause)
                    if agent and kind == "key" and val == "Enter" and steps[i - 1][0] == "text":
                        self._drawn(t)
                        if self._covered(t, self._tail(steps, i), adapter):
                            raise TabsError("dialog_open", "the text did not reach the input box of the agent, something is open over it; Enter was not pressed")
                if kind == "text":
                    (self.backend.paste_text if agent and len(val) > PASTE_OVER and not val.startswith(reserved) else self.backend.send_text)(t, val)
                else:
                    self.backend.send_key(t, val)
                if agent and i == last_enter:
                    verified = self._verify(t, steps, i, adapter)
        out = {"ok": True, "tab": t.id, "pane": t.pane, "submitted": submit}
        if verified is not None:
            out["verified"] = verified
        return out

    def _settle(self, tab):
        """An agent says that it waits before it reads its keys: typed into one that has just opened, a prompt is lost or opens a menu. So in a
        new terminal the keys wait until the screen has stood still, and no longer than SETTLE_MAX_S."""
        if time.time() - self.backend.opened_at(tab) > YOUNG_S:
            return
        end, still, rows = time.monotonic() + SETTLE_MAX_S, time.monotonic(), None
        while time.monotonic() < min(end, still + SETTLE_S):
            now = self._plain_rows(tab)
            if now != rows:
                rows, still = now, time.monotonic()
            time.sleep(0.1)

    def _ready(self, tab, adapter):
        """An agent whose screen says that it cannot take a message yet (its adapter's `ready`) is waited for; one that stays so is told as busy."""
        reader, end = getattr(adapter, "ready", None), time.monotonic() + READY_MAX_S
        while reader is not None:
            try:
                if reader(self._plain_rows(tab)) is not False:
                    return
            except Exception:  # noqa: BLE001  - a broken adapter reads nothing
                return
            if time.monotonic() >= end:
                raise TabsError("busy_tab", "the agent has no model to send this to: it still loads them, or no provider is connected; nothing was typed")
            time.sleep(0.1)

    def _drawn(self, tab):
        """An Enter that comes while an agent still takes in the text is a line break of it (Codex, Antigravity; docs/addons.md, "Typing into a tab").
        So it waits until the screen has stood still for DRAWN_S, and no longer than DRAWN_MAX_S: one that works draws all the time."""
        end, still, rows = time.monotonic() + DRAWN_MAX_S, time.monotonic(), None
        while time.monotonic() < min(end, still + DRAWN_S):
            now = self._plain_rows(tab)
            if now != rows:
                rows, still = now, time.monotonic()
            time.sleep(0.05)

    def _covered(self, tab, tail, adapter):
        """The input box can be read and the text just typed is not in it: a notice over it took the keys, and an Enter would answer that notice."""
        reader, end = getattr(adapter, "input_box", None), time.monotonic() + DRAWN_MAX_S
        want = "".join(tail.split())    # the box may break the line anywhere
        while reader is not None and want:
            try:
                box = reader(self._plain_rows(tab), lenient=True)
            except Exception:  # noqa: BLE001  - a broken adapter reads nothing
                return False
            if box is None or want in "".join(box.split()) or "[Pasted" in box:
                return False
            if time.monotonic() >= end:
                return True
            time.sleep(0.05)
        return False

    def answer(self, tab, text):
        """Answer the open request of a chat."""
        t = self.resolve(tab)
        self.backend.answer(t, text)
        return {"ok": True, "tab": t.id}

    @staticmethod
    def _submitted(steps):
        """indexes of the text steps that are followed by an Enter before the next text step: the texts that are submitted"""
        out, pending = [], None
        for i, (k, v) in enumerate(steps):
            if k == "text":
                pending = i
            elif v == "Enter" and pending is not None:
                out.append(pending)
                pending = None
        return out

    @staticmethod
    def _tail(steps, upto):
        """the last characters of the last non-empty line of the last text step before upto"""
        for k, v in reversed(steps[:upto]):
            if k == "text":
                for ln in reversed(v.split("\n")):
                    if ln.strip():
                        return ln.strip()[-12:]
                return ""
        return ""

    def _verify(self, t, steps, enter_index, adapter=None):
        """After the Enter: wait until the text left the input box (or the agent is busy or showing a dialog). If it did not within
        VERIFY_TIMEOUT, press Enter once more, only when the text is still in the box (an Enter on an empty box could accept a suggestion).
        True when the submission was seen. The box is read by the agent's screen adapter (its `submitted`); an agent whose box cannot be
        read is seen by the state it reports (OSC 7501) turning busy or to a dialog; when it does not within VERIFY_TIMEOUT, False:
        unverified, never a second Enter, because nothing says the text is still there."""
        tail = self._tail(steps, enter_index)
        if not tail:
            return True
        reader = getattr(adapter, "submitted", None) if adapter is not None else None

        def read_box(rows):
            try:
                return reader(rows, tail) if reader is not None else None
            except Exception:  # noqa: BLE001  - a broken adapter reads nothing
                return None
        if read_box(self._plain_rows(t)) is None:
            end = time.monotonic() + self.verify_timeout
            while True:
                native = self.backend.tab_state(t)
                if native is not None and native[1] in ("busy", "dialog"):
                    return True
                if time.monotonic() >= end:
                    return False
                time.sleep(0.1)

        def left_in_box():
            native = self.backend.tab_state(t)
            if native is not None and native[1] not in ("idle", "unknown"):
                return False
            rows = self._plain_rows(t)
            state = native[1] if native is not None else _adapter_state(adapter, rows)
            return state in ("idle", "unknown") and read_box(rows) is False
        for attempt in (1, 2):
            end = time.monotonic() + self.verify_timeout
            while True:
                if not left_in_box():
                    return True
                if time.monotonic() >= end:
                    break
                time.sleep(0.1)
            if attempt == 1:
                self.backend.send_key(t, "Enter")
        raise TabsError("not_submitted", "the text was typed but did not leave the input box")


# ---------------------------------------------------------------------------------------------------------------- the command line

def usage_error(msg):
    return TabsError("usage", msg + " (swarmbox-tabs --help)")


def read_stdin():
    data = sys.stdin.buffer.read(MAX_STDIN + 1)
    if len(data) > MAX_STDIN:
        raise TabsError("bad_body", "more than %d bytes on stdin" % MAX_STDIN)
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        raise TabsError("bad_body", "the text on stdin is not valid UTF-8")
    return text[:-1] if text.endswith("\n") else text


def parse_args(a, takes, flags):
    """(opts, positional) of a: takes are the options with a value, flags the ones without; usage error for anything else"""
    opts, rest, i = {}, [], 0
    while i < len(a):
        x = a[i]
        if x in takes:
            if i + 1 >= len(a):
                raise usage_error("%s takes a value" % x)
            if x in opts:
                raise usage_error("%s given twice" % x)
            opts[x] = a[i + 1]
            i += 1
        elif x in flags:
            opts[x] = True
        elif x.startswith("-") and x != "-":
            raise usage_error("unknown option %s" % x)
        else:
            rest.append(x)
        i += 1
    return opts, rest


def _take_labels(a):
    """({KEY: VALUE} of the --label words of a, the other words)"""
    labels, rest, i = {}, [], 0
    while i < len(a):
        if a[i] == "--label" and i + 1 < len(a):
            k, eq, v = a[i + 1].partition("=")
            if not eq or not re.fullmatch(r"[a-zA-Z0-9._-]{1,64}", k):
                raise usage_error("--label takes KEY=VALUE")
            labels[k] = v[:512]
            i += 2
        else:
            rest.append(a[i])
            i += 1
    return labels, rest


def run(argv, tabs=None):
    """the command: a JSON-able result, or TabsError"""
    if not argv:
        raise usage_error("a command is needed: list, active, stuck, screen, send, open, focus, close")
    cmd, a = argv[0], argv[1:]
    if cmd == "redact":
        opts, rest = parse_args(a, (), ())
        if rest:
            raise usage_error("redact takes no argument: the text is on stdin")
        return {"text": redact(read_stdin())}
    if cmd == "redact-styled":
        opts, rest = parse_args(a, (), ())
        if rest:
            raise usage_error("redact-styled takes no argument: the screen is on stdin")
        lines, styles = styled_lines(read_stdin())
        return {"lines": lines, "styles": styles}
    tabs = tabs or Tabs()
    if cmd == "stuck":
        opts, rest = parse_args(a, ("--minutes",), ())
        if rest:
            raise usage_error("usage: stuck [--minutes N]")
        minutes = opts.get("--minutes")
        if minutes is not None:
            try:
                if float(minutes) <= 0:
                    raise ValueError
            except ValueError:
                raise usage_error("--minutes takes a number greater than 0")
        return [r for r in tabs.list_tabs(stuck_minutes=minutes) if "stuck" in r]
    if cmd == "watch":
        opts, rest = parse_args(a, (), ("--once",))
        if rest:
            raise usage_error("usage: watch [--once]")
        lines = []
        if "--once" in opts:
            tabs.watch(lines.append, once=True)
            return lines[0]
        tabs.watch(lambda o: print(json.dumps(o), flush=True), stdin=sys.stdin)
        return None
    if cmd in ("list", "active"):
        opts, rest = parse_args(a, (), ())
        if rest:
            raise usage_error("%s takes no argument" % cmd)
        return tabs.list_tabs() if cmd == "list" else tabs.active()
    if cmd == "screen":
        opts, rest = parse_args(a, ("--lines",), ())
        if len(rest) != 1:
            raise usage_error("usage: screen TAB [--lines N]")
        lines = None
        if "--lines" in opts:
            try:
                lines = int(opts["--lines"])
            except ValueError:
                lines = 0
            if not 0 < lines <= 100000:
                raise usage_error("--lines takes a number from 1 to 100000")
        return tabs.screen(rest[0], lines)
    if cmd == "requests":
        _, rest = parse_args(a, (), ())
        if len(rest) != 1:
            raise usage_error("usage: requests TAB")
        return tabs.requests(rest[0])
    if cmd == "send":
        opts, rest = parse_args(a, ("--run", "--input"), ("--queue", "--slash", "--agent"))
        if len(rest) != 1 or ("--run" in opts) == ("--input" in opts):
            raise usage_error("usage: send TAB (--run TEXT | --input TEXT) [--queue] [--slash] [--agent]")
        key = "--run" if "--run" in opts else "--input"
        text = read_stdin() if opts[key] == "-" else opts[key]
        return tabs.send(rest[0], run=text if key == "--run" else None, input=text if key == "--input" else None,
                         queue="--queue" in opts, slash="--slash" in opts, agent="--agent" in opts)
    if cmd == "open":
        # --agent-args, --ask and --label are the chat engine's: the terminal of a conversation (chat/tabs.mjs)
        more, a = _take_labels(a)
        opts, rest = parse_args(a, ("--name", "--cwd", "--agent", "--title", "--agent-args"),
                                ("--worktree", "--focus", "--chat", "--ask", "--resume", "--no-context"))
        try:
            args = json.loads(opts["--agent-args"]) if "--agent-args" in opts else None
        except ValueError:
            args = False
        if args is not None and not (isinstance(args, list) and all(isinstance(x, str) for x in args)):
            raise usage_error("--agent-args takes a JSON list of words")
        if rest:
            raise usage_error("usage: open [--name NAME] [--cwd DIR] [--agent AGENT] [--title TITLE] [--worktree] [--chat] [--resume] [--no-context] [--focus]")
        return tabs.open_tab(name=opts.get("--name"), cwd=opts.get("--cwd"), agent=opts.get("--agent"),
                             worktree="--worktree" in opts, title=opts.get("--title"), focus="--focus" in opts,
                             chat="--chat" in opts, args=args, ask="--ask" in opts, more_labels=more, resume="--resume" in opts,
                             context="--no-context" not in opts)
    if cmd == "answer":
        _, rest = parse_args(a, (), ())
        if len(rest) != 2 or not rest[1].strip():
            raise usage_error("usage: answer TAB TEXT")
        return tabs.answer(rest[0], read_stdin() if rest[1] == "-" else rest[1])
    if cmd == "rename":
        opts, rest = parse_args(a, ("--source",), ())
        if len(rest) != 2:
            raise usage_error("usage: rename TAB TITLE [--source user|auto]")
        return tabs.rename_tab(rest[0], rest[1], source=opts.get("--source", "user"))
    if cmd == "label":
        _, rest = parse_args(a, (), ())
        if len(rest) < 2:
            raise usage_error("usage: label TAB KEY=VALUE [KEY=VALUE ...]")
        pairs = {}
        for item in rest[1:]:
            if "=" not in item:
                raise usage_error("label must be KEY=VALUE, got %r" % item)
            k, v = item.split("=", 1)
            pairs[k] = v
        return tabs.label_tab(rest[0], pairs)
    if cmd == "focus":
        opts, rest = parse_args(a, (), ())
        if len(rest) != 1:
            raise usage_error("usage: focus TAB")
        return tabs.focus_tab(rest[0])
    if cmd == "close":
        opts, rest = parse_args(a, (), ())
        if len(rest) != 1:
            raise usage_error("usage: close TAB")
        return tabs.close_tab(rest[0])
    raise usage_error("unknown command %s" % cmd)


def sub_help(sub):
    """The lines of the command list about SUB (its line and the lines that continue it), or an empty string."""
    out, on = [], False
    for line in __doc__.split("\n\n")[1].splitlines():
        if line.startswith("  swarmbox-tabs "):
            on = line.split()[1] == sub
        if on:
            out.append(line)
    return "\n".join(out)


def main(argv):
    if argv[:1] in (["-h"], ["--help"], ["help"]):
        print(__doc__)
        return 0
    if argv[1:2] in (["-h"], ["--help"]) and sub_help(argv[0]):
        print(sub_help(argv[0]))
        return 0
    try:
        out, rc = run(argv), 0
    except TabsError as e:
        out, rc = {"err": e.code, "msg": e.message}, EXIT.get(e.code, 1)
    if out is None:
        return rc
    try:
        print(json.dumps(out, ensure_ascii=False))
        sys.stdout.flush()
    except BrokenPipeError:
        os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
    return rc


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except KeyboardInterrupt:
        sys.exit(130)
