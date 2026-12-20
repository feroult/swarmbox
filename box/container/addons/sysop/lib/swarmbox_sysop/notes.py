"""The sysop's own notes (docs/sysop.md, "Automations, questions, notifications and notes"): <state>/sysop/notes/<name>.md, kept across goals, sessions and restarts.

A name is a short slug (letters, digits, - and _, at most 40); a note is at most MAX_TEXT characters; at most MAX_NOTES notes. The brain writes
them with the `note` tool; each goal's message lists them (index()), so the brain knows what it kept. + New does not remove them.
"""
import errno
import os
import re
import stat
import tempfile
import time

from . import ipc

MAX_NOTES = 50
MAX_TEXT = 4000
PREVIEW = 200
_NAME = re.compile(r"^[a-z0-9][a-z0-9_-]{0,39}$")


class NoteError(ValueError):
    pass


def folder(paths):
    return os.path.join(paths.state, "notes")


def check_name(name):
    n = str(name or "").strip().lower()
    if not _NAME.match(n):
        raise NoteError("a note name is a short slug: letters, digits, - and _ (at most 40), for example agy-quota")
    return n


def _file(paths, name):
    return os.path.join(folder(paths), check_name(name) + ".md")


def _regular(path):
    try:
        return stat.S_ISREG(os.lstat(path).st_mode)
    except OSError:
        return False


def names(paths):
    """The notes: regular <name>.md files only (a folder or a link named x.md is not one)."""
    d = folder(paths)
    try:
        return sorted(f[:-3] for f in os.listdir(d) if f.endswith(".md") and _NAME.match(f[:-3]) and _regular(os.path.join(d, f)))
    except OSError:
        return []


def _read(path):
    """The text of a note; bytes that are not UTF-8 are replaced, so a damaged note still reads."""
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC | os.O_NONBLOCK)
    try:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            raise IsADirectoryError(errno.EISDIR, "not a regular file", path)
    except BaseException:
        os.close(fd)
        raise
    with os.fdopen(fd, encoding="utf-8", errors="replace") as f:
        return f.read()


def read(paths, name):
    path = _file(paths, name)
    try:
        return _read(path)
    except FileNotFoundError:
        raise NoteError("no note %r (the notes are: %s)" % (name, ", ".join(names(paths)) or "none"))
    except OSError as e:
        raise NoteError("the note %r cannot be read (%s): remove or fix %s" % (name, e.strerror or "not a file", path))


def write(paths, name, text):
    text = str(text or "")
    if not text.strip():
        raise NoteError("text is required (delete removes a note)")
    if len(text) > MAX_TEXT:
        raise NoteError("a note is at most %d characters, this one has %d" % (MAX_TEXT, len(text)))
    n = check_name(name)
    if n not in names(paths) and len(names(paths)) >= MAX_NOTES:
        raise NoteError("there are already %d notes: delete one first" % MAX_NOTES)
    os.makedirs(folder(paths), mode=0o700, exist_ok=True)
    path = _file(paths, n)
    # a unique name in the same folder, made 0600 with O_EXCL | O_NOFOLLOW: two writers never share it, and a link planted there is refused
    fd, tmp = tempfile.mkstemp(prefix="." + n + ".", suffix=".tmp", dir=folder(paths))
    try:
        with os.fdopen(fd, "w", encoding="utf-8", errors="replace") as f:
            f.write(text.rstrip("\n") + "\n")
            f.flush()
            os.fsync(f.fileno())                 # synced before the rename, the folder after it: a crash never leaves an empty note
        os.replace(tmp, path)
        ipc.sync_dir(folder(paths))
    except BaseException as e:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        if isinstance(e, IsADirectoryError):
            raise NoteError("the note %r cannot be written: %s is a folder, not a note file" % (n, path))
        raise
    return n


def delete(paths, name):
    path = _file(paths, name)
    try:
        if os.path.isdir(path) and not os.path.islink(path):
            raise IsADirectoryError(errno.EISDIR, "is a folder", path)
        os.unlink(path)
    except FileNotFoundError:
        raise NoteError("no note %r" % name)
    except OSError as e:
        raise NoteError("the note %r cannot be removed (%s): %s is not a note file" % (name, e.strerror or "not a file", path))


def index(paths, limit=1500, bad=None):
    """The list the brain sees at each goal: name, age and a preview of each note (its lines joined, at most PREVIEW characters; a longer
    one says so, and `note read` gives it whole), or "". What is skipped (a folder or a link named x.md, a note that cannot be read) is
    added to the list `bad`, when one is given."""
    rows = []
    good = names(paths)
    if bad is not None:
        try:
            bad.extend(sorted(f for f in os.listdir(folder(paths)) if f.endswith(".md") and f[:-3] not in good))
        except OSError:
            pass
    for n in good:
        p = _file(paths, n)
        try:
            text = _read(p)
            age = time.time() - os.path.getmtime(p)
        except (OSError, ValueError):
            if bad is not None:
                bad.append(n + ".md")
            continue
        flat = " / ".join(x.strip().lstrip("-* ").strip() for x in text.splitlines() if x.strip())
        more = len(flat) > PREVIEW
        rows.append("- %s (%s ago): %s%s" % (n, age_words(age), flat[:PREVIEW], " ... [more: note read %s]" % n if more else ""))
    text = "\n".join(rows)
    return text if len(text) <= limit else text[:limit - 20] + "\n- ... (more: note list)"


def age_words(sec):
    sec = int(max(0, sec))
    for unit, n in (("d", 86400), ("h", 3600), ("min", 60)):
        if sec >= n:
            return "%d %s" % (sec // n, unit)
    return "%d s" % sec

