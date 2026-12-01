"""BrainAdapter protocol/base, ClaudeBrainAdapter, and unified isolated `run_fast` executor.

Separates provider-specific brain protocol details (resident stream-json framing, turn-end
detection, session_id extraction, MCP tool-use id extraction, fast one-shot execution) from
the provider-agnostic sysop core (brain.py, mcpserver.py, autoname.py, digest.py, summary.py).

Standard library only.
"""
import json
import os
import shutil
import subprocess
import time

from . import events as eventsmod
from . import landlock
from .agents import pick, registry


class FastRunError(Exception):
    """A fast one-shot model call failed (timeout, exit non-zero, missing binary, sandbox error)."""


class BrainAdapter:
    """Protocol / base class for a sysop Brain provider."""

    name = "text"
    supports_resident = False
    supports_live_steer = False
    supports_tool_use_id = False

    def format_goal(self, prompt, context=None):
        """Serialize a goal (plus optional context) for the brain's stdin."""
        if context:
            return "%s\n\n%s" % (context, prompt)
        return str(prompt)

    def format_interrupt(self):
        """Return a control frame object for polite turn cancellation, or None to use OS signals."""
        return None

    def is_turn_end(self, ev):
        """True when a parsed stream event dict marks the end of the current turn."""
        return False

    def extract_session_id(self, ev):
        """Extract a confirmed session_id from a parsed stream event dict, or None."""
        return None

    def extract_tool_use_id(self, meta):
        """Extract the provider's MCP tool-use identifier from params._meta, or None."""
        return None

    def stream_adapter(self):
        """Return an events.Adapter instance for parsing this brain's stdout stream."""
        return eventsmod.TextAdapter()

    def run_fast(self, task, input_text, budget=None, *, cmd=None, stdin=None, env=None,
                 timeout=None, cwd=None, brain_home=None, paths=None, sandbox=True,
                 use_tab_login=None, log=None, popen=None):
        """Run a cheap tool-less one-shot call (AutoNamer, Summarizer, AutoContext) under unified isolation."""
        if timeout is None:
            if isinstance(budget, dict) and budget.get("timeout") is not None:
                timeout = float(budget["timeout"])
            elif isinstance(budget, (int, float)) and budget > 0:
                timeout = float(budget)
            else:
                timeout = 20.0
        return run_fast(
            cmd=cmd,
            stdin=input_text if stdin is None else stdin,
            task=task,
            env=env,
            timeout=timeout,
            cwd=cwd,
            brain_home=brain_home,
            paths=paths,
            sandbox=sandbox,
            use_tab_login=use_tab_login,
            log=log,
        )


class ClaudeBrainAdapter(BrainAdapter):
    """BrainAdapter for Claude Code (`--input-format stream-json --output-format stream-json`)."""

    name = "claude-stream-json"
    supports_resident = True
    supports_live_steer = True
    supports_tool_use_id = True

    def format_goal(self, prompt, context=None):
        text = "%s\n\n%s" % (context, prompt) if context else str(prompt)
        return {"type": "user", "message": {"role": "user", "content": [{"type": "text", "text": text}]}}

    def format_interrupt(self):
        return {"type": "control_request", "request_id": "sysop-stop", "request": {"subtype": "interrupt"}}

    def is_turn_end(self, ev):
        return isinstance(ev, dict) and ev.get("type") == "result"

    def extract_session_id(self, ev):
        if not isinstance(ev, dict) or ev.get("type") != "system" or ev.get("subtype") != "init":
            return None
        sid = ev.get("session_id")
        return sid.strip() if isinstance(sid, str) and sid.strip() else None

    def extract_tool_use_id(self, meta):
        if not isinstance(meta, dict):
            return None
        val = meta.get("claudecode/toolUseId")
        return val if isinstance(val, str) and val else None

    def stream_adapter(self):
        return eventsmod.ClaudeStreamAdapter()


BRAIN_ADAPTERS = {
    "claude-stream-json": ClaudeBrainAdapter,
    "text": BrainAdapter,
}


def adapter_for(fmt_or_opts=None):
    """Return a BrainAdapter instance for a format string, opts dict, or None."""
    if isinstance(fmt_or_opts, BrainAdapter):
        return fmt_or_opts
    if isinstance(fmt_or_opts, dict):
        fmt = fmt_or_opts.get("format") or ""
    else:
        fmt = str(fmt_or_opts or "")
    cls = BRAIN_ADAPTERS.get(fmt, BrainAdapter)
    return cls()


def extract_tool_use_id(meta, fmt="claude-stream-json"):
    """Extract the MCP tool-use id from params._meta via the configured BrainAdapter."""
    if not isinstance(meta, dict):
        return None
    val = adapter_for(fmt).extract_tool_use_id(meta)
    if val:
        return val
    # Fallback across registered adapters that support tool_use_id
    for cls in set(BRAIN_ADAPTERS.values()):
        if cls.supports_tool_use_id:
            got = cls().extract_tool_use_id(meta)
            if got:
                return got
    return None


def _agent_opts_for_cmd(cmd0):
    """Minimal brain-style opts dict for `real_program` and `environment` from a command name."""
    base = os.path.basename(str(cmd0 or ""))
    a = registry.get(registry.resolve(base))
    if not a:
        return {"addon": "", "agent": "", "home_env": "", "secrets": [], "login": None}
    bo = dict(a.get("brain_opts") or {})
    return {
        "addon": a.get("addon") or "",
        "agent": a.get("id") or "",
        "home_env": bo.get("home_env") or "",
        "secrets": list((a.get("secrets") or {}).get("env") or []),
    }


def _fast_sandbox_dirs(home, base_env):
    """Writable dirs for `run_fast` under Landlock: brain_home + /dev + test scratch dirs."""
    extra = [
        d for d in str(base_env.get("SWARMBOX_TEST_SANDBOX_DIRS") or "").split(":")
        if d and os.path.isdir(d)
    ]
    dirs = ["/dev"] + extra
    if home and home.get("root"):
        dirs.insert(0, home["root"])
    return dirs


def run_fast(cmd, stdin="", *, task="fast", env=None, timeout=20.0, cwd=None,
             brain_home=None, paths=None, sandbox=True, use_tab_login=None, log=None):
    """Unified isolated executor for fast one-shot LLM calls (AutoNamer, Summarizer, AutoContext).

    Applies:
    - `brain.real_program()` to resolve SwarmBox addon shims outside the sandbox
    - `RLIMIT_FSIZE` + `PR_SET_PDEATHSIG` (via `brain.pdeathsig`)
    - Landlock `restrict_writes` (brain_home + /dev) when `brain_home` (or `paths`) is set and
      `landlock.abi() > 0`; fails open with an explicit log warning when `landlock.abi() == 0`
    - Allowlist environment + `brain_home` credential policy:
      * When `SECRET_ENV` is set: 100% hermetic in `brain_home` (`HOME` and `home_env` point to `brain_home`).
      * When `SECRET_ENV` is absent and `use_tab_login` (or `SWARMBOX_SYSOP_FAST_USE_TAB_LOGIN=1`) is true:
        preserves user `HOME` for read-only tab login while keeping Landlock write restriction,
        `RLIMIT_FSIZE`, and `PR_SET_PDEATHSIG` active.
      * When `SECRET_ENV` is absent and strict mode is active: stays hermetic in `brain_home` and logs
        `login_hint` on auth failure.
    """
    from . import brain as brainmod

    if not cmd or not isinstance(cmd, (list, tuple)):
        raise FastRunError("run_fast requires a non-empty command vector")
    log = log or (lambda m: None)
    base_env = os.environ if env is None else env
    opts = _agent_opts_for_cmd(cmd[0])

    home = None
    home_path = brain_home
    if home_path is None and paths is not None:
        home_path = getattr(paths, "brain_home", None)
    if isinstance(home_path, dict):
        home = home_path
    elif isinstance(home_path, str) and home_path:
        home = brainmod.prepare_home(home_path)

    if use_tab_login is None:
        use_tab_login = str(base_env.get("SWARMBOX_SYSOP_FAST_USE_TAB_LOGIN") or "").strip().lower() in ("1", "true", "yes", "on")

    has_secret_env = bool(opts.get("secrets") and any(base_env.get(k) for k in opts["secrets"]))

    if home is not None:
        if has_secret_env or not use_tab_login:
            run_env = brainmod.environment({}, opts, home, base=base_env)
        else:
            # Explicit opt-in: read-only access to tab login dir while Landlock still blocks writes outside brain_home + /dev
            run_env = brainmod.environment({}, opts, None, base=base_env)
            run_env["TMPDIR"] = home["tmp"]
    else:
        run_env = dict(base_env)

    prog = shutil.which(cmd[0], path=run_env.get("PATH"))
    if prog is not None:
        resolved = brainmod.real_program(prog, opts, log=log)
        if resolved != prog:
            prog = resolved
            run_env["PATH"] = os.path.dirname(prog) + os.pathsep + run_env.get("PATH", "")
        argv = [prog] + list(cmd[1:])
    else:
        argv = list(cmd)

    write_dirs = None
    if sandbox and home is not None:
        if landlock.abi() > 0:
            write_dirs = _fast_sandbox_dirs(home, base_env)
        else:
            log("run_fast (%s) runs without a filesystem sandbox: Landlock is not available in this kernel or container" % task)

    run_cwd = cwd
    if run_cwd is None:
        run_cwd = home["work"] if home is not None else None

    what = "%s %s" % (os.path.basename(cmd[0]), cmd[1] if len(cmd) > 1 and str(cmd[1]).startswith("-") else "")
    try:
        p = subprocess.run(
            argv,
            input=(stdin or "").encode("utf-8", "replace"),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            env=run_env,
            cwd=run_cwd,
            timeout=timeout,
            start_new_session=True,
            close_fds=True,
            preexec_fn=lambda: brainmod.pdeathsig(write_dirs),
        )
    except subprocess.TimeoutExpired:
        raise FastRunError("%s timed out after %.0fs" % (what.strip(), timeout))
    except OSError as e:
        raise FastRunError("cannot run %s: %s" % (cmd[0], e))

    out = p.stdout.decode("utf-8", "replace").strip()
    if p.returncode != 0:
        err_text = p.stderr.decode("utf-8", "replace").strip()
        combined = (err_text + "\n" + out).strip()
        if home is not None and not has_secret_env and brainmod.LOGIN_FAILURE.search(combined):
            hint = brainmod.login_hint(cmd[0], opts, home, env=base_env)
            log("run_fast (%s) not logged in: %s" % (task, hint))
        why = (err_text or out).splitlines()
        raise FastRunError("%s exit %d: %s" % (what.strip(), p.returncode, why[-1][:200] if why else "no output"))
    return out
