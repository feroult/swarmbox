"""Shut a program in before it starts (docs/chat-mode.md, "A closed agent"): it and all it starts write under a few folders and nowhere else, by Landlock, for
good; no file of it grows past a limit; and it ends when who started it does. Standard library only, Linux only.

  python3 -I swarmbox_enclose.py [--open] DIR... -- PROGRAM ARGS...     becomes PROGRAM; --open: all of it but the writes
  exit 78: it could not be shut in, and nothing was started

What Landlock does not cover here: reads, the network, connecting to a unix socket that exists. It is defence in depth: what a closed agent can do at all is
what its own words and its servers leave it.
"""
import ctypes
import os
import signal
import struct
import sys

SYS_CREATE_RULESET, SYS_ADD_RULE, SYS_RESTRICT_SELF = 444, 445, 446      # the same numbers on every architecture (generic syscall table)
CREATE_RULESET_VERSION = 1
RULE_PATH_BENEATH = 1
PR_SET_PDEATHSIG, PR_SET_NO_NEW_PRIVS = 1, 38
MAX_FILE = 32 << 20        # bytes one of its files may reach: one that writes in a loop must not fill the disk
CANNOT = 78                # EX_CONFIG
NO_LANDLOCK = "this kernel (or this container) has no Landlock"

# write-like rights by ABI: WRITE_FILE, REMOVE_DIR, REMOVE_FILE, MAKE_CHAR, MAKE_DIR, MAKE_REG, MAKE_SOCK, MAKE_FIFO, MAKE_BLOCK, MAKE_SYM (ABI 1),
# REFER (ABI 2), TRUNCATE (ABI 3)
_WRITE_BITS = {1: (1, 4, 5, 6, 7, 8, 9, 10, 11, 12), 2: (13,), 3: (14,)}


def _libc():
    return ctypes.CDLL(None, use_errno=True)


def abi():
    """The Landlock ABI of the kernel, or 0 when there is none (no Landlock, a seccomp filter that refuses it, not Linux)."""
    try:
        r = _libc().syscall(SYS_CREATE_RULESET, None, 0, CREATE_RULESET_VERSION)
    except (OSError, AttributeError):
        return 0
    return r if r > 0 else 0


def _rights(version):
    return sum(1 << b for v in range(1, min(version, 3) + 1) for b in _WRITE_BITS[v])


def restrict_writes(dirs):
    """Writes only under `dirs` for this process and its children, for good. OSError when any step of it fails."""
    def failed(what):
        e = ctypes.get_errno()
        return OSError(e, "%s: %s" % (what, os.strerror(e)))
    version = abi()
    if not version:
        raise OSError(NO_LANDLOCK)
    libc, rights = _libc(), _rights(version)
    fd = libc.syscall(SYS_CREATE_RULESET, ctypes.create_string_buffer(struct.pack("Q", rights)), 8, 0)
    if fd < 0:
        raise failed("landlock_create_ruleset")
    try:
        for d in dirs:
            pfd = os.open(d, os.O_PATH | os.O_CLOEXEC)
            try:
                rule = ctypes.create_string_buffer(struct.pack("=Qi", rights, pfd))      # struct landlock_path_beneath_attr is packed
                if libc.syscall(SYS_ADD_RULE, fd, RULE_PATH_BENEATH, rule, 0) < 0:
                    raise failed("landlock_add_rule %s" % d)
            finally:
                os.close(pfd)
        if libc.prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) < 0:
            raise failed("prctl(NO_NEW_PRIVS)")
        if libc.syscall(SYS_RESTRICT_SELF, fd, 0) < 0:
            raise failed("landlock_restrict_self")
    finally:
        os.close(fd)


def enclose(dirs):
    """All of it for this process; `dirs` None: all but the writes. OSError when it cannot be had."""
    import resource
    if _libc().prctl(PR_SET_PDEATHSIG, signal.SIGTERM) < 0:
        raise OSError("prctl(PDEATHSIG) failed")
    try:
        resource.setrlimit(resource.RLIMIT_FSIZE, (MAX_FILE, MAX_FILE))
    except ValueError as e:                 # a lower limit is there already
        if resource.getrlimit(resource.RLIMIT_FSIZE)[1] > MAX_FILE:
            raise OSError(str(e))
    if dirs is not None:
        restrict_writes(dirs)


def main(argv):
    end = argv.index("--")
    dirs, command = argv[:end], argv[end + 1:]
    try:
        enclose(None if dirs[:1] == ["--open"] else dirs)
    except OSError as e:
        print("it cannot be shut in, so it does not start: %s" % (e.strerror or e), file=sys.stderr)
        return CANNOT
    try:
        os.execv(command[0], command)
    except OSError as e:
        print("%s does not start: %s" % (command[0], e.strerror), file=sys.stderr)
        return 127


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
