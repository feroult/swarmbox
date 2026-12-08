"""BrainAdapter protocol/base, dynamic addon hook resolution, and unified isolated `run_fast` executor.

Separates provider-specific brain protocol details (resident framing, turn-end detection,
session_id extraction, result normalization, MCP tool-use id extraction, fast one-shot execution)
out of the provider-agnostic sysop core (brain.py, mcpserver.py, autoname.py, digest.py, summary.py).

Provider implementations live in each agent addon's `agent/brain.py` hook (loaded via
`swarmbox_agents.hook(aid, "brain")`), never hardcoded in the sysop addon.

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
    """Protocol / base class for a sysop Brain provider (also the fallback for plain-text CLIs)."""

    name = "text"
    supports_resident = False
    supports_live_steer = False
    supports_tool_use_id = False
    requires_done = False
    mcp_prefix = ""
    models = ()

    def tool_instructions(self, tools):
        """Prompt line explaining how the model invokes sysop MCP tools."""
        tool_names = ", ".join("`" + self.mcp_prefix + t + "`" for t in tools)
        if self.mcp_prefix:
            return (
                "Your tools, by the exact names you call them: %s. This prompt names them without the `%s` prefix; "
                "always call the full name (`%sschedule`, never `schedule`): a bare name is refused and does nothing."
                % (tool_names, self.mcp_prefix, self.mcp_prefix)
            )
        return "Your tools from the `sysop` MCP server: %s." % tool_names

    def retry_note(self, names):
        """Host note for retrying refused bare-name tool calls, or '' when not applicable."""
        if not self.mcp_prefix or not names:
            return ""
        return (
            "[note from the host: your calls to %s failed with \"No such tool available\" and did nothing, because you called them by their "
            "bare names. Call tools by their full names: %s<name> (here %s). Your other calls of this goal stand. Finish the goal now, and "
            "end with %sdone.]"
            % (", ".join(names), self.mcp_prefix, ", ".join(self.mcp_prefix + n for n in names), self.mcp_prefix)
        )

    def prepare_home(self, home, system_prompt, mcp_spec=None, cfg=None):
        """Prepare any provider-specific files inside `brain_home`. Returns optional extra template values."""
        return {}

    def prepare_mcp_config(self, path, ctx_path, paths, libdir, socket_path=None, reconnect=False, home=None):
        """Write the MCP config file for this brain (default: standard `{"mcpServers": {"sysop": ...}}` JSON)."""
        from . import brain as brainmod
        brainmod.write_mcp_config(path, ctx_path, paths, libdir, socket_path=socket_path, reconnect=reconnect)
        return path

    def build_command(self, cfg, goal_dir, mcp_config, source, prompt_file=None, session_id=None, opts=None, extra_values=None):
        """Optional hook to build (argv, env_extra) directly; return None to use agent.conf's BRAIN template."""
        return None

    def format_goal(self, prompt, context=None):
        """Serialize a goal (plus optional context) for the brain's stdin."""
        if context:
            return "%s\n\n%s" % (context, prompt)
        return str(prompt)

    def encode_input(self, obj):
        """Encode a goal or control frame to bytes for a resident brain's stdin."""
        if isinstance(obj, str):
            return (obj.rstrip("\n") + "\n").encode("utf-8")
        return (json.dumps(obj, ensure_ascii=False) + "\n").encode("utf-8")

    def format_interrupt(self):
        """Return a control frame object for polite turn cancellation, or None to use OS signals."""
        return None

    def is_turn_end(self, ev):
        """True when a parsed stream event dict marks the end of the current turn."""
        return False

    def extract_session_id(self, ev):
        """Extract a confirmed session_id from a parsed stream event dict, or None."""
        return None

    def extract_result(self, ev, stream_adapter=None):
        """Normalize a raw result event dict into provider-agnostic fields."""
        ev = ev if isinstance(ev, dict) else {}
        text = str(ev.get("result") or "")
        is_error = bool(ev.get("is_error"))
        subtype = str(ev.get("subtype") or "")
        error_kind = "max_turns" if subtype == "error_max_turns" else ("error" if is_error else "")
        return {
            "turns": ev.get("num_turns"),
            "cost": ev.get("total_cost_usd") if isinstance(ev.get("total_cost_usd"), (int, float)) else None,
            "text": text,
            "is_error": is_error,
            "error_kind": error_kind,
            "error_text": text or subtype,
            "quota_until": None,
        }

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


def _is_adapter_instance(obj):
    return obj is not None and callable(getattr(obj, "stream_adapter", None)) and callable(getattr(obj, "format_goal", None))


def _hook_modules(env=None):
    """Discover all agent addons that provide an `agent/brain.py` hook: {format_name: module}."""
    out = {}
    for a in registry.agents(env):
        if not (a.get("hooks") or {}).get("brain"):
            continue
        mod = registry.hook(a["id"], "brain", env)
        if mod is None or not callable(getattr(mod, "adapter", None)):
            continue
        fmt = getattr(mod, "FORMAT", "") or ""
        if not fmt:
            try:
                fmt = getattr(mod.adapter(), "name", "") or ""
            except Exception:
                fmt = ""
        if fmt:
            out.setdefault(fmt, mod)
    return out


def known_formats(env=None):
    """All registered brain output formats (from agent `brain.py` hooks, plus `text`)."""
    return set(_hook_modules(env)) | {"text"}


def adapter_for(fmt_or_opts=None, env=None):
    """Return a BrainAdapter instance for an adapter, opts dict, format string, or None."""
    if _is_adapter_instance(fmt_or_opts):
        return fmt_or_opts
    opts = fmt_or_opts if isinstance(fmt_or_opts, dict) else None
    fmt = (opts.get("format") or "") if opts is not None else str(fmt_or_opts or "")
    if fmt == "text":
        return BrainAdapter()
    if opts is not None and opts.get("agent"):
        mod = registry.hook(opts["agent"], "brain", env)
        if mod is not None and callable(getattr(mod, "adapter", None)):
            mod_fmt = getattr(mod, "FORMAT", "") or ""
            if not fmt or not mod_fmt or fmt == mod_fmt:
                return mod.adapter(opts)
    if fmt:
        mod = _hook_modules(env).get(fmt)
        if mod is not None:
            return mod.adapter(opts)
    return BrainAdapter()


def extract_tool_use_id(meta, fmt=None, env=None):
    """Extract the MCP tool-use id from params._meta via the configured BrainAdapter (or any registered hook)."""
    if not isinstance(meta, dict):
        return None
    if fmt:
        val = adapter_for(fmt, env=env).extract_tool_use_id(meta)
        if val:
            return val
    for mod in _hook_modules(env).values():
        try:
            ad = mod.adapter()
        except Exception:
            continue
        if getattr(ad, "supports_tool_use_id", False):
            got = ad.extract_tool_use_id(meta)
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
    """Unified isolated executor for fast one-shot LLM calls (AutoNamer, Summarizer, AutoContext)."""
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
        r = subprocess.run(
            argv,
            input=stdin,
            capture_output=True,
            text=True,
            timeout=timeout,
            env=run_env,
            cwd=run_cwd,
            preexec_fn=lambda: brainmod.pdeathsig(write_dirs),
        )
    except FileNotFoundError:
        raise FastRunError("%s is not installed" % cmd[0])
    except subprocess.TimeoutExpired:
        raise FastRunError("%s timed out after %ds" % (what.strip(), int(timeout)))
    except OSError as e:
        raise FastRunError("%s failed to start: %s" % (what.strip(), e))

    if r.returncode != 0:
        msg = (r.stderr or r.stdout or "").strip().splitlines()
        why = msg[-1][:160] if msg else "exit %d" % r.returncode
        raise FastRunError("%s: %s" % (what.strip(), why))
    return (r.stdout or "").strip()
