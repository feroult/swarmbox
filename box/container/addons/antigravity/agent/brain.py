"""The sysop brain adapter of Antigravity CLI (`agy`).

Loaded by the agent registry (`swarmbox_agents.hook("agy", "brain")`).
Self-contained, standard library only, no dependency on `swarmbox_sysop`.

Measured with `agy` 1.5.25 in nested Podman:
  - MCP config is read from `$HOME/.gemini/config/mcp_config.json` (`{"mcpServers": {"sysop": ...}}`).
  - System instructions are loaded from `AGENTS.md` inside a folder passed via `--add-dir`.
  - Hermeticity is enforced via `--settings <file>` with `allow: ["mcp(sysop/*)"]` and `deny` on all
    built-in file, shell, and web/browser actions (`read_file(*)`, `write_file(*)`, `command(*)`,
    `read_url(*)`, `execute_url(*)`, `download_url(*)`).
  - Resident mode uses `--input-format stream-json --output-format stream-json -p ""`, reading
    `{"event": "user", "message": {"content": "..."}}` NDJSON lines from stdin and emitting
    `init` / `step_update` / `result` NDJSON events on stdout.
"""
import json
import os
import sys

FORMAT = "agy-stream-json"
DEFAULT_MODEL = "gemini-4-neon-medium"
MODELS = (
    "gemini-4-hydrogen-low",
    "gemini-4-neon-medium",
    "gemini-4-neon-high",
    "gemini-4-carbon-medium",
    "gemini-4-carbon-high",
)
MAX_TEXT = 20000

_DENY_RULES = [
    "read_file(*)",
    "write_file(*)",
    "command(*)",
    "read_url(*)",
    "execute_url(*)",
    "download_url(*)",
]


def _cut(s):
    s = s if isinstance(s, str) else ""
    return s if len(s) <= MAX_TEXT else s[:MAX_TEXT]


def _small(args):
    if not isinstance(args, dict):
        return {}
    return {
        str(k)[:40]: (
            _cut(v)[:2000] if isinstance(v, str)
            else v if isinstance(v, (int, float, bool)) or v is None
            else str(v)[:300]
        )
        for k, v in list(args.items())[:8]
    }


def _write_private(path, text):
    parent = os.path.dirname(path)
    if parent:
        os.makedirs(parent, mode=0o700, exist_ok=True)
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(text)
    os.chmod(path, 0o600)


class AgyStreamAdapter:
    """Stream adapter for `agy --output-format stream-json`."""

    def __init__(self):
        self.session_id = ""
        self.result = {}
        self.assistant_text = ""
        self.tail = []
        self.refused = []
        self.msg = 0
        self._seen_tools = set()
        self._text_buf = {}

    def _keep(self, line):
        self.tail.append(line[:500])
        del self.tail[:-20]

    def feed(self, line):
        if not line.startswith("{"):
            self._keep(line)
            return []
        try:
            ev = json.loads(line)
        except ValueError:
            self._keep(line)
            return []
        if not isinstance(ev, dict):
            return []
        out = []
        et = ev.get("event")
        cid = ev.get("conversation_id")
        if et == "init":
            if isinstance(cid, str) and cid.strip() and cid.strip() != self.session_id:
                self.session_id = cid.strip()
                out.append(("session", {"id": self.session_id}))
            return out
        if et == "step_update" and isinstance(ev.get("step_update"), dict):
            return out + self._step(ev["step_update"])
        if et == "result" and isinstance(ev.get("result"), dict):
            res = ev["result"]
            self.result = ev
            rcid = res.get("conversation_id")
            if isinstance(rcid, str) and rcid.strip() and rcid.strip() != self.session_id:
                self.session_id = rcid.strip()
                out.append(("session", {"id": self.session_id}))
            out.append(("usage", {"turns": res.get("num_turns"), "cost": None}))
            if not self.assistant_text and isinstance(res.get("response"), str) and res["response"].strip():
                self.assistant_text = res["response"].strip()[-MAX_TEXT:]
            return out
        return out

    def _step(self, su):
        out = []
        idx = su.get("step_index")
        bid = "s%s" % (idx if idx is not None else self.msg)
        stype = su.get("step_type")
        state = su.get("state")

        if stype == "tool":
            tname = str(su.get("tool_name") or "")
            tinfo = su.get("tool_info") if isinstance(su.get("tool_info"), dict) else {}
            if tname == "call_mcp_tool":
                params = tinfo.get("parameters") if isinstance(tinfo.get("parameters"), dict) else {}
                if params.get("ServerName") == "sysop" and isinstance(params.get("ToolName"), str) and params["ToolName"]:
                    fn = params["ToolName"]
                    args = params.get("Arguments") if isinstance(params.get("Arguments"), dict) else {}
                    if bid not in self._seen_tools:
                        self._seen_tools.add(bid)
                        out.append(("action.start", {"block": bid, "fn": fn}))
                        if fn == "say" and isinstance(args.get("text"), str) and args["text"]:
                            out.append(("say.delta", {"block": bid, "text": args["text"]}))
                        elif fn == "done" and isinstance(args.get("summary"), str) and args["summary"]:
                            out.append(("reply.delta", {"block": bid, "text": args["summary"]}))
                        out.append(("action.args", {"block": bid, "fn": fn, "args": _small(args)}))
                return out
            if state == "ERROR":
                err = tinfo.get("error") if isinstance(tinfo.get("error"), dict) else {}
                emsg = str(err.get("message") or "").lower()
                if "permission" in emsg or "deny" in emsg:
                    out.append(("denied", {"fn": tname[:80]}))
            return out

        if stype == "agent_response":
            delta = su.get("text_delta")
            if isinstance(delta, str) and delta:
                if bid not in self._text_buf:
                    self.msg += 1
                    self._text_buf[bid] = ""
                self._text_buf[bid] += delta
                out.append(("text.delta", {"block": bid, "text": delta}))
            if state == "DONE":
                full = self._text_buf.pop(bid, "")
                if full:
                    self.assistant_text = full.strip()[-MAX_TEXT:] or self.assistant_text
                    out.append(("text", {"block": bid, "text": _cut(full)}))
            return out
        return out


class AgyBrainAdapter:
    """BrainAdapter for Antigravity CLI (`agy`)."""

    name = FORMAT
    supports_resident = True
    supports_live_steer = True
    supports_tool_use_id = False
    requires_done = True
    mcp_prefix = ""
    models = MODELS

    def is_resident(self, words):
        # Preset `agy` / `auto` always runs resident; a custom command line is resident if it uses stream-json input.
        if not words or words == ["agy"]:
            return True
        for i, w in enumerate(words):
            if w == "--input-format=stream-json" or (w == "--input-format" and words[i + 1:i + 2] == ["stream-json"]):
                return True
        return False

    def tool_instructions(self, tools):
        names = ", ".join("`" + t + "`" for t in tools)
        return (
            "Your tools are on the `sysop` MCP server: %s. Invoke each tool via `call_mcp_tool` with "
            "`ServerName: \"sysop\"`, `ToolName: \"<name>\"`, and `Arguments: {...}`. "
            "Never call built-in file, shell, or browser tools (they are denied)."
            % names
        )

    def retry_note(self, names):
        return ""

    def prepare_mcp_config(self, path, ctx_path, paths, libdir, socket_path=None, reconnect=False, home=None):
        """Write `$HOME/.gemini/config/mcp_config.json` inside `brain_home` so `agy` connects to the sysop MCP proxy."""
        target = os.path.join(home["root"], ".gemini", "config", "mcp_config.json") if home else path
        if socket_path:
            args = ["-B", "-m", "swarmbox_sysop", "mcp-proxy"] + (["--reconnect"] if reconnect else []) + [socket_path]
            doc = {"mcpServers": {"sysop": {"command": sys.executable, "args": args,
                                            "env": {"PYTHONPATH": libdir, "PYTHONDONTWRITEBYTECODE": "1"}}}}
        else:
            env = {
                "PYTHONPATH": libdir,
                "PYTHONDONTWRITEBYTECODE": "1",
                "SWARMBOX_SYSOP_CONTEXT": ctx_path or "",
                "SB_RUN_DIR": os.path.dirname(paths.run),
                "SB_STATE_DIR": os.path.dirname(paths.state),
            }
            doc = {"mcpServers": {"sysop": {"command": sys.executable, "args": ["-B", "-m", "swarmbox_sysop", "mcp"], "env": env}}}
        _write_private(target, json.dumps(doc, ensure_ascii=False, indent=2) + "\n")
        return target

    def prepare_home(self, home, system_prompt, mcp_spec=None, cfg=None):
        """Write hermetic `brain-settings.json` and `rules/AGENTS.md` inside `brain_home`."""
        root = home["root"]
        rules_dir = os.path.join(root, "rules")
        os.makedirs(rules_dir, mode=0o700, exist_ok=True)
        _write_private(os.path.join(rules_dir, "AGENTS.md"), str(system_prompt or "") + "\n")

        settings = {
            "toolPermission": "request-review",
            "allowNonWorkspaceAccess": False,
            "showFeedbackSurvey": False,
            "permissions": {
                "allow": ["mcp(sysop/*)"],
                "deny": list(_DENY_RULES),
            },
        }
        oauth_file = os.path.join(root, ".gemini", "antigravity-cli", "antigravity-oauth-token")
        if (os.environ.get("GEMINI_API_KEY") or os.environ.get("GOOGLE_API_KEY")) and not os.path.isfile(oauth_file):
            settings["modelProvider"] = "gemini"

        settings_path = os.path.join(root, "brain-settings.json")
        _write_private(settings_path, json.dumps(settings, ensure_ascii=False, indent=2) + "\n")
        return {"rules_dir": rules_dir, "settings_file": settings_path}

    def build_command(self, cfg, goal_dir, mcp_config, source, prompt_file=None, session_id=None, opts=None, extra_values=None):
        extra = extra_values or {}
        model = cfg.model if cfg.model and cfg.model != "auto" else DEFAULT_MODEL
        argv = ["agy", "--model", model]
        if extra.get("settings_file"):
            argv += ["--settings", extra["settings_file"]]
        if extra.get("rules_dir"):
            argv += ["--add-dir", extra["rules_dir"]]
        argv += [
            "--disable-slash-commands",
            "--input-format", "stream-json",
            "--output-format", "stream-json",
            "-p", "",
        ]
        if session_id:
            argv += ["--resume", str(session_id)]
        return argv, {}

    def format_goal(self, prompt, context=None):
        text = "%s\n\n%s" % (context, prompt) if context else str(prompt)
        return {"event": "user", "message": {"content": text}}

    def encode_input(self, obj):
        if isinstance(obj, str):
            return (obj.rstrip("\n") + "\n").encode("utf-8")
        return (json.dumps(obj, ensure_ascii=False) + "\n").encode("utf-8")

    def format_interrupt(self):
        return None

    def is_turn_end(self, ev):
        return isinstance(ev, dict) and ev.get("event") == "result"

    def extract_session_id(self, ev):
        if not isinstance(ev, dict):
            return None
        et = ev.get("event")
        if et == "init":
            cid = ev.get("conversation_id")
            return cid.strip() if isinstance(cid, str) and cid.strip() else None
        if et == "result" and isinstance(ev.get("result"), dict):
            res = ev["result"]
            if str(res.get("status") or "").upper() == "SUCCESS":
                cid = res.get("conversation_id")
                return cid.strip() if isinstance(cid, str) and cid.strip() else None
        return None

    def extract_result(self, ev, stream_adapter=None):
        res = ev.get("result") if isinstance(ev, dict) and isinstance(ev.get("result"), dict) else {}
        status = str(res.get("status") or "").upper()
        err = str(res.get("error") or "")
        is_error = status == "ERROR" or bool(err)
        text = str(res.get("response") or "")
        return {
            "turns": res.get("num_turns"),
            "cost": None,
            "text": text,
            "is_error": is_error,
            "error_kind": "error" if is_error else "",
            "error_text": err or text,
            "quota_until": None,
        }

    def extract_tool_use_id(self, meta):
        return None

    def stream_adapter(self):
        return AgyStreamAdapter()


def adapter(opts=None):
    """Return an AgyBrainAdapter instance (agent/brain.py hook entry point)."""
    return AgyBrainAdapter()
