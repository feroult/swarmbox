"""One question to a model, one answer: the names of tabs, the digest of a repository, the summary of a tab. No conversation, nothing it may call; the agent
of the box is started with the words its addon declares (NAMER, DIGEST), in a home of its own, with an environment that is built and not inherited, and shut in
as a closed agent is (swarmbox_enclose.py, docs/chat-mode.md)."""
import os
import shutil
import subprocess
import sys

from . import connect
from .agents import registry
from .mcphost import BASE_ENV

ENCLOSE = os.path.join(os.path.dirname(os.path.abspath(registry.__file__)), "swarmbox_enclose.py")
CANNOT = 78        # its exit status when it could not shut the program in: nothing ran


class OneShotError(Exception):
    pass


def prepare_home(path):
    """The home of the calls: private, with a folder for what is thrown away and one to work in."""
    from .paths import private_dir
    home = {"root": private_dir(path)}
    for k in ("tmp", "work"):
        home[k] = private_dir(os.path.join(path, k))
    return home


def agent_opts(cmd):
    """What a call needs to know of the agent whose command it runs: its addon and the variables of its login."""
    a = registry.get(registry.resolve(os.path.basename(str(cmd or "")))) or {}
    return {"agent": a.get("id") or "", "addon": a.get("addon") or "", "secrets": list((a.get("secrets") or {}).get("env") or []),
            "sign_in": a.get("brain_sign_in") or ""}


def environment(opts, home, base=None):
    """The whole environment of a program: what it needs to run, its login, its home. With no `home` it is the person's own."""
    base = os.environ if base is None else base
    env = {k: base[k] for k in BASE_ENV + tuple(opts.get("secrets") or ()) if base.get(k)}
    env.update({k: v for k, v in base.items() if k.startswith("SWARMBOX_TEST_")})
    env.setdefault("PATH", "/usr/local/bin:/usr/bin:/bin")
    env.setdefault("LANG", "C.UTF-8")
    if home:
        env.update(connect.login_env(opts, base), HOME=home["root"], TMPDIR=home["tmp"])
        if connect.login_state(opts, base)["via"] == "agent":
            lend(os.path.join(base.get("HOME") or "/", opts["sign_in"]), os.path.join(home["root"], opts["sign_in"]))
    else:
        env["HOME"] = base.get("HOME", "/")
    return env


def lend(own, copy):
    """A copy of the person's sign-in, as a closed agent gets it."""
    from .paths import private_dir
    try:
        with open(own, "rb") as f:
            data = f.read()
        private_dir(os.path.dirname(copy))
        fd = os.open(copy + ".new", os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, "wb") as f:
            f.write(data)
        os.replace(copy + ".new", copy)
    except OSError:
        pass          # it says itself that it is not logged in


def real_program(prog, opts, run=subprocess.run, log=None):
    """The program itself. The command of an addon is a shim that installs at its first use and takes a lock: shut in, it could do neither. So it is asked here
    (`swarmbox-addon where`), after an install when there is none yet. A program that is no shim is run as it is."""
    log = log or (lambda m: None)
    if os.path.basename(os.path.realpath(prog)) not in ("swarmbox-shim", "swarmbox-shim.sh"):
        return prog
    addon = shutil.which("swarmbox-addon")
    if not opts.get("addon") or not addon:
        return prog
    cmd = os.path.basename(prog)
    for attempt in (1, 2):
        try:
            r = run([addon, "where", opts["addon"], cmd], capture_output=True, text=True, timeout=30)
            real = (r.stdout or "").strip().splitlines()[-1:] if r.returncode == 0 else []
            if real and os.path.isabs(real[0]) and os.access(real[0], os.X_OK):
                return real[0]
            if attempt == 1:
                log("%s is not installed yet: installing the addon %s" % (cmd, opts["addon"]))
                run([addon, "install", opts["addon"]], capture_output=True, text=True, timeout=900)
        except (OSError, subprocess.SubprocessError) as e:
            log("swarmbox-addon, for %s of %s: %s" % (cmd, opts["addon"], e))
            return prog
    return prog


def ask(cmd, stdin="", env=None, timeout=20.0, cwd=None, home=None, log=None):
    """The answer of `cmd` to `stdin`, or OneShotError. `home`: the path of its own home; None runs it as the person does (a test, a command line)."""
    if not cmd or not isinstance(cmd, (list, tuple)):
        raise OneShotError("a call needs a command")
    base = os.environ if env is None else env
    opts = agent_opts(cmd[0])
    where = prepare_home(home) if home else None
    # a person who only signed in within a tab may lend that login to these calls; the wall around their writes stays
    lent = str(base.get("SWARMBOX_SYSOP_FAST_USE_TAB_LOGIN") or "").strip().lower() in ("1", "true", "yes", "on") and not any(base.get(k) for k in opts["secrets"])
    run_env = dict(environment(opts, None, base), TMPDIR=where["tmp"]) if where and lent else environment(opts, where, base) if where else dict(base)
    argv, prog = list(cmd), shutil.which(cmd[0], path=run_env.get("PATH"))
    if prog is None:
        raise OneShotError("%s is not installed" % cmd[0])
    real = real_program(prog, opts, log=log)
    if real != prog:
        run_env["PATH"] = os.path.dirname(real) + os.pathsep + run_env.get("PATH", "")
    argv[0] = real
    if where:
        free = [d for d in str(base.get("SWARMBOX_TEST_ENCLOSE_DIRS") or "").split(":") if d]
        dirs = ["--open"] if base.get("SWARMBOX_SYSOP_SANDBOX", "1") == "0" else [where["root"], "/dev"] + free
        argv = [sys.executable, "-I", ENCLOSE] + dirs + ["--"] + argv
    what = ("%s %s" % (os.path.basename(cmd[0]), cmd[1] if len(cmd) > 1 and str(cmd[1]).startswith("-") else "")).strip()
    try:
        r = subprocess.run(argv, input=stdin, capture_output=True, text=True, timeout=timeout, env=run_env, cwd=cwd or (where["work"] if where else None))
    except subprocess.TimeoutExpired:
        raise OneShotError("%s timed out after %ds" % (what, int(timeout)))
    except OSError as e:
        raise OneShotError("%s failed to start: %s" % (what, e))
    if r.returncode:
        words = (r.stderr or r.stdout or "").strip().splitlines()
        raise OneShotError("%s: %s" % (what, words[-1][:160] if words else "exit %d" % r.returncode))
    return (r.stdout or "").strip()
