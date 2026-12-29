"""Declarative mapping from repository paths to fast test areas for tests/run.sh.

Used by `sh tests/run.sh loop` and `sh tests/run.sh --area <name>`. Standard library only (Python 3.6+).
"""
import os
import re
import subprocess

GUARDS = (
    "test_layout.py",
    "test_dockerfile.py",
    "test_guard_agents.py",
    "test_guard_blocks.py",
    "test_guard_mux.py",
)

AREAS = {
    "guards": GUARDS,
    "contracts": ("test_contracts.py",),
    "herdr": (
        "test_herdr_backend.py",
        "test_follow_tab.py",
        "test_herdr_file_preview.py",
        "test_terminal_links.py",
        "test_settings_owners.py",
        "test_settings_box.py",
        "test_settings_browser.py",
        "test_http_client.py",
        "test_studio_blocks.mjs",
        "test_settings_devices.py",
        "test_storage_notice.py",
        "test_settings_mcp.py",
        "test_web_server.py",
        "test_web_bundle.py",
        "test_web_static_cache.py",
        "test_stack_loading_web.py",
        "test_studio_sessions.mjs",
        "test_cockpit_tabs.py",
        "test_cockpit_wheel.py",
        "test_attach_command.py",
        "test_mux_isolation.py",
        "test_open_url.py",
        "test_usage.py",
        "test_theme.py",
        "test_theme_contrast.py",
        "test_tui_signals.py",
        "test_agent_language.py",
        "test_ui_i18n.py",
        "test_command_palette.py",
        "test_scroll_within.py",
        "test_dialog_focus.py",
        "test_tab_close.py",
        "test_shortcuts.py",
        "test_ui_tour.py",
        "test_ui_models.py",
        "test_web_css.py",
    ),
    "sysop": (
        "test_sysop_addon.py",
        "test_sysop_automations.py",
        "test_sysop_autoname_worktree.py",
        "test_sysop_bus.py",
        "test_sysop_cli.py",
        "test_sysop_config_file.py",
        "test_sysop_crash_files.py",
        "test_sysop_agentwatch.py",
        "test_sysop_digest.py",
        "test_sysop_events.py",
        "test_sysop_mcphost.py",
        "test_sysop_model.py",
        "test_sysop_model_engine.py",
        "test_sysop_observer.py",
        "test_sysop_oneshot.py",
        "test_sysop_prompt.py",
        "test_sysop_connect.py",
        "test_sysop_history.py",
        "test_sysop_long_loop.py",
        "test_sysop_mcp.py",
        "test_sysop_notes.py",
        "test_sysop_policy.py",
        "test_sysop_feed.py",
        "test_sysop_service.py",
        "test_sysop_sessions.py",
        "test_sysop_soak.py",
        "test_sysop_summary.py",
        "test_sysop_usermsgs.py",
        "test_sysop_watch.py",
    ),
    # The Studio's side of the sysop: the chat, events, layout and live-log modules, their CSS and words.
    "studio-sysop": (
        "test_sysop_labels.py",
        "test_sysop_layout.py",
        "test_sysop_mission.py",
        "test_sysop_words.py",
        "test_sysop_panel_states.py",
        "test_sysop_resend.py",
        "test_sysop_incomplete.py",
        "test_sysop_one_time.py",
        "test_sysop_brain_errors.py",
        "test_sysop_live_web.py",
        "test_sysop_zoom.py",
        "test_sysop_follow.py",
        "test_studio_quiet_failures.py",
        "test_long_session.py",
        "test_web_css.py",
    ),
    "voice": (
        "test_addon_voice.py",
        "test_voice_config.py",
        "test_voice_gpu.py",
        "test_voice_service.py",
        "test_voice_soak.py",
        "test_voice_web.py",
    ),
    "host": (
        "test_host_addon_prefetch.py",
        "test_host_config.py",
        "test_host_connector.py",
        "test_host_create_flags.py",
        "test_host_remote.py",
        "test_host_remote_e2e_fake.py",
        "test_host_shells.py",
        "test_host_socket.py",
        "test_host_up.py",
        "test_host_update.py",
        "test_host_warden.py",
        "test_gpu.py",
        "test_install.py",
        "test_cloudflare_setup.py",
        "test_pull_ui.py",
        "test_swarmbox_command.py",
    ),
    "tabs": (
        "test_tabs.py",
        "test_tabs_locks.py",
        "test_tabs_redact_dos.py",
        "test_cockpit_tabs.py",
        "test_state.py",
        "test_stuck_detector.py",
    ),
    "bus": (
        "test_bus.py",
        "test_bus_cli.py",
        "test_bus_serve.py",
        "test_serve_logs.py",
        "test_serve_steps.py",
        "test_sysop_bus.py",
    ),
    "worktree": (
        "test_worktree.py",
        "test_studio_worktrees.mjs",
        "test_sysop_autoname_worktree.py",
    ),
    "models": (
        "test_addon_models.py",
        "test_models_service.py",
        "test_models_add.py",
        "test_models_plan.py",
        "test_models_search.py",
    ),
    "addons": (
        "test_addon_agent_shell.py",
        "test_addon_antigravity.py",
        "test_addon_cache.py",
        "test_addon_startup.py",
        "test_addons_status_web.py",
        "test_addon_claude.py",
        "test_addon_doctor.py",
        "test_addon_install.py",
        "test_addon_link.py",
        "test_addon_manifest.py",
        "test_addon_new.py",
        "test_addon_npm_cache.py",
        "test_addon_opencode.py",
        "test_addon_prepare.py",
        "test_addon_shim.py",
        "test_addon_use_remove.py",
        "test_addon_voice.py",
        "test_mcp_registry.py",
        "test_addon_codex.py",
        "test_addon_grok.py",
        "test_addon_copilot.py",
        "test_agents_registry.py",
    ),
    # The shared browser (docs/browser.md): swarmbox-browser, the Studio's routes, the Browser page and Settings > Browser.
    "browser": (
        "test_browser.py",
        "test_settings_browser.py",
        "test_http_client.py",
        "test_core_groups.mjs",
        "test_studio_blocks.mjs",
    ),
    # The box's MCP servers (docs/mcp.md): the registry and the agents' lists, secrets, OAuth, the HTTP bridge, the Studio's routes.
    "mcp": (
        "test_mcp_registry.py",
        "test_core_groups.mjs",
        "test_settings_mcp.py",
        "test_mcp_cli.py",
        "test_mcp_remote.py",
        "test_mcp_lazy.py",
        "test_addon_codex.py",
        "test_addon_grok.py",
        "test_addon_copilot.py",
        "test_addon_prepare.py",
    ),
    # The Chat (docs/chat-mode.md): the engine, the agents' adapters, how it starts them.
    "chat": (
        "test_chat_engine.py",
        "test_chat_adapters.py",
        "test_chat_launch.py",
        "test_chat_studio.py",
        "test_tabs_chat.py",
        "test_sysop_chat.py",
    ),
    # The core of the box (docs/core.md): box-v1, over the Chat engine and the terminals.
    "core": (
        "test_core_rules.mjs",
        "test_core_listen.mjs",
        "test_core_terminals.mjs",
        "test_core_kept.mjs",
        "test_core_power.mjs",
        "test_core_previews.mjs",
        "test_core_screens.mjs",
        "test_core_chat.mjs",
        "test_core_closed.mjs",
        "test_core_fall.mjs",
        "test_core_moves.mjs",
        "test_core_jobs.mjs",
        "test_core_groups.mjs",
        "test_core_settings.mjs",
        "test_core_repos.mjs",
        "test_core_worktrees.mjs",
        "test_studio_blocks.mjs",
        "test_core_service.py",
        "test_command.py",
        "test_command_admin.py",
        "test_command_bot.py",
        "test_command_session.py",
        "test_contracts.py",
    ),
    # The bots of the box (docs/bots.md): bots-v1, over the engine of the sysop.
    "bots": (
        "test_bots_api.mjs",
        "test_bots_fall.mjs",
        "test_bots_panel.mjs",
        "test_bots_power.mjs",
        "test_bots_service.py",
        "test_sysop_control.py",
        "test_contracts.py",
    ),
    # The gateway (docs/gateway.md): the port, the devices, the previews, the notices.
    "gateway": (
        "test_gateway_devices.mjs",
        "test_gateway_door.mjs",
        "test_gateway_notices.mjs",
        "test_gateway_previews.mjs",
        "test_gateway_service.py",
        "test_previews.py",
        "test_settings_devices.py",
        "test_contracts.py",
    ),
    # T3 Code on the box (docs/t3.md): the bridge, over the core and the bots.
    "t3": (
        "test_t3_rules.mjs",
        "test_t3_box.mjs",
        "test_t3_fall.mjs",
        "test_t3_bots.mjs",
        "test_t3_service.py",
        "test_addon_t3.py",
    ),
    "release": (
        "test_dev_build.py",
        "test_dev_check.py",
        "test_gen_notices.py",
        "test_mutate.py",
        "test_name_check.py",
        "test_release_check.py",
        "test_release_script.py",
        "test_release_version.py",
        "test_workflows.py",
    ),
    "stack": (
        "test_stack.py",
        "test_stack_hook.py",
        "test_stack_loading_web.py",
        "test_bashrc_fragment.py",
    ),
    "runner": (
        "test_runner.py",
        "test_layout.py",
    ),
}

# Changes to these paths trigger a safe fallback to the full fast suite in `loop`.
SHARED_INFRA_EXACT = (
    "Dockerfile",
    "container/scripts/swarmbox-agents.py",
    "container/scripts/swarmbox_agents.py",
    "container/entrypoint.sh",
)

SHARED_INFRA_PREFIXES = (
    "tests/support/",
    "container/config/",
)

# Support files only tests/slow uses: no fast file imports them, so a change runs the guards (its PATH_RULES entry), not every fast file.
SLOW_ONLY_SUPPORT = (
    "tests/support/studio_support.py",
)

# Ordered path rules: more specific prefixes and exact files come before broader prefixes.
# Each entry is (pattern, kind, targets) where pattern ending with "/" matches by prefix, one ending with "*" matches the
# paths that start with what comes before it, otherwise by exact match. kind is "areas" or "tests".
PATH_RULES = (
    ("container/addons/claude/agent/usage.py", "tests", ("test_usage.py",)),
    ("container/addons/codex/agent/usage.py", "tests", ("test_usage.py",)),
    ("container/addons/antigravity/agent/usage.py", "tests", ("test_usage.py",)),
    ("container/addons/opencode/agent/usage.py", "tests", ("test_usage.py",)),
    ("container/addons/grok/agent/usage.py", "tests", ("test_usage.py",)),
    ("container/addons/copilot/agent/usage.py", "tests", ("test_usage.py",)),
    ("container/addons/sysop/", "areas", ("sysop", "bots")),
    ("container/addons/voice/", "areas", ("voice",)),
    ("container/addons/local-models/", "areas", ("models",)),
    ("container/addons/t3/", "areas", ("t3",)),
    ("container/addons/claude/agent/chat.mjs", "areas", ("chat",)),
    ("container/addons/antigravity/agent/chat.mjs", "areas", ("chat",)),
    ("container/addons/", "areas", ("addons",)),
    ("container/core/", "areas", ("core",)),
    ("container/cli/", "tests", ("test_command.py", "test_command_admin.py", "test_command_bot.py", "test_command_session.py", "test_gateway_service.py", "test_host_power.py")),
    ("container/bots/", "areas", ("bots",)),
    ("container/t3/", "areas", ("t3",)),
    ("container/gateway/", "areas", ("gateway",)),
    ("container/speech/", "areas", ("voice",)),
    ("container/api/", "areas", ("core", "bots", "t3", "gateway")),
    ("container/scripts/swarmbox-block.sh", "areas", ("core", "bots", "t3", "gateway")),
    ("tests/support/t3/", "areas", ("t3",)),
    ("tests/support/gateway/", "areas", ("gateway",)),
    ("tests/support/core/", "areas", ("core",)),
    ("tests/support/bots/", "areas", ("bots", "sysop", "studio-sysop", "herdr")),
    ("tests/support/api/", "areas", ("core", "bots")),
    ("container/web/herdr/chat/", "areas", ("chat", "core")),
    ("container/web/herdr/chat-link.mjs", "areas", ("herdr", "chat")),
    ("container/web/herdr/routes-chat.mjs", "areas", ("herdr", "chat")),
    ("container/web/herdr/worktrees-view.mjs", "areas", ("herdr", "worktree")),
    ("container/web/herdr/core-link.mjs", "areas", ("herdr", "worktree")),
    ("container/web/herdr/presence.mjs", "areas", ("herdr", "worktree")),
    ("container/web/herdr/bots-*", "areas", ("herdr", "bots", "studio-sysop")),
    ("container/web/herdr/routes-bot.mjs", "areas", ("herdr", "bots", "studio-sysop")),
    ("container/web/herdr/public/sysoplive.js", "areas", ("herdr", "studio-sysop")),
    ("container/web/herdr/public/app/sysop-*", "areas", ("herdr", "studio-sysop")),
    ("container/web/herdr/public/app/i18n/sysop.js", "areas", ("herdr", "studio-sysop")),
    ("container/web/herdr/public/app.css", "areas", ("herdr", "studio-sysop")),
    ("container/web/herdr/session-hub.mjs", "areas", ("herdr", "tabs")),
    ("container/scripts/swarmbox-browser.py", "areas", ("browser",)),
    ("container/web/herdr/routes-browser.mjs", "areas", ("herdr", "browser")),
    ("container/web/herdr/public/browser.*", "areas", ("herdr", "browser")),
    ("container/web/herdr/public/app/settings-browser.js", "areas", ("herdr", "browser")),
    ("container/web/herdr/routes-mcp.mjs", "areas", ("herdr", "mcp")),
    ("container/web/herdr/public/app/settings-mcp.js", "areas", ("herdr", "mcp")),
    ("container/web/herdr/", "areas", ("herdr",)),
    ("container/host/", "areas", ("host",)),
    ("install.sh", "areas", ("host",)),
    ("cloudflare-setup.py", "areas", ("host",)),
    ("container/scripts/swarmbox-tabs.py", "areas", ("tabs", "chat", "core")),
    ("container/scripts/swarmbox_tabs_base.py", "areas", ("tabs", "chat")),
    ("container/scripts/swarmbox_chats.py", "areas", ("tabs", "chat")),
    ("container/scripts/swarmbox-state.py", "areas", ("tabs",)),
    ("container/scripts/swarmbox-bus.py", "areas", ("bus",)),
    ("container/scripts/swarmbox-worktree.py", "areas", ("worktree", "core")),
    ("container/scripts/swarmbox-stack.py", "areas", ("stack",)),
    ("container/stack/", "areas", ("stack",)),
    ("container/scripts/swarmbox-addon.sh", "areas", ("addons",)),
    ("container/scripts/swarmbox-shim.sh", "areas", ("addons",)),
    ("container/scripts/swarmbox-install.sh", "areas", ("addons",)),
    ("container/scripts/swarmbox-mcp.py", "areas", ("mcp",)),
    ("container/scripts/swarmbox_mcp.py", "areas", ("mcp",)),
    ("container/scripts/swarmbox_mcp_remote.py", "areas", ("mcp",)),
    ("container/addons/codex/", "tests", ("test_addon_codex.py",)),
    ("container/addons/grok/", "tests", ("test_addon_grok.py", "test_addon_agent_shell.py", "test_addon_npm_cache.py")),
    ("container/addons/copilot/", "tests", ("test_addon_copilot.py", "test_addon_agent_shell.py", "test_addon_npm_cache.py")),
    ("container/mcp/", "areas", ("mcp",)),
    ("container/scripts/swarmbox-web.sh", "areas", ("herdr",)),
    ("container/scripts/swarmbox-chat.sh", "areas", ("chat",)),
    ("container/scripts/swarmbox-attach.sh", "areas", ("herdr",)),
    ("container/scripts/swarmbox-box.py", "tests", ("test_box_cli.py", "test_core_groups.mjs")),
    ("container/scripts/swarmbox-doctor.py", "tests", ("test_doctor.py",)),
    ("container/scripts/swarmbox-open.py", "areas", ("herdr",)),
    ("container/scripts/swarmbox-usage.py", "tests", ("test_usage.py",)),
    ("container/scripts/swarmbox-podman.py", "tests", ("test_containers.py", "test_core_groups.mjs")),
    ("container/config/agent-notes.md", "tests", ("test_sysop_digest.py",)),
    ("container/scripts/mux/", "areas", ("herdr",)),
    ("container/scripts/dirs.sh", "tests", ("test_dirs.py",)),
    ("container/scripts/ssh-key.sh", "tests", ("test_ssh_key.py",)),
    ("container/scripts/starship-init.sh", "tests", ("test_starship.py",)),
    ("container/scripts/swarmbox-statusline.sh", "tests", ("test_statusline.py",)),
    ("container/scripts/swarmbox-gpu.sh", "tests", ("test_gpu.py",)),
    ("container/scripts/swarmbox_gpu.py", "areas", ("voice", "models")),
    ("dev/test-image/", "areas", ("guards",)),
    ("dev/", "areas", ("release",)),
    (".github/workflows/", "areas", ("release",)),
    ("tests/run.sh", "areas", ("runner",)),
    ("tests/slow/", "areas", ("guards",)),
    ("tests/support/studio_support.py", "areas", ("guards",)),
    ("tests/e2e/", "areas", ("guards",)),
    ("docs/security-review.md", "tests", ("test_security_review.py", "test_guard_docs.py", "test_guard_names.py")),
    ("docs/", "tests", ("test_guard_docs.py", "test_guard_names.py")),
    ("changelog.d/", "tests", ("test_guard_docs.py", "test_guard_names.py")),
    ("README.md", "tests", ("test_guard_docs.py", "test_guard_names.py")),
    ("site/", "tests", ("test_guard_docs.py", "test_guard_names.py")),
    ("mobile/", "tests", ("test_guard_docs.py", "test_guard_names.py")),
    ("contracts/", "areas", ("contracts", "core", "bots")),
    (".swarmbox-check", "tests", ("test_worktree.py",)),
    (".gitignore", "areas", ("guards",)),
    ("CONTRIBUTING.md", "tests", ("test_guard_docs.py", "test_guard_names.py")),
    ("CHANGELOG.md", "tests", ("test_guard_docs.py", "test_guard_names.py")),
    ("SECURITY.md", "tests", ("test_guard_docs.py", "test_guard_names.py")),
    ("CODE_OF_CONDUCT.md", "tests", ("test_guard_docs.py", "test_guard_names.py")),
    ("LICENSE", "tests", ("test_guard_docs.py", "test_guard_names.py")),
    ("THIRD_PARTY_NOTICES.md", "tests", ("test_guard_docs.py", "test_guard_names.py")),
    ("AGENTS.md", "tests", ("test_guard_docs.py", "test_guard_names.py")),
    ("tests/README.md", "tests", ("test_guard_docs.py", "test_guard_names.py")),
    (".github/pull_request_template.md", "areas", ("guards",)),
    (".github/dependabot.yml", "areas", ("guards",)),
    (".gitignore", "areas", ("guards",)),
    (".grype.yaml", "areas", ("guards",)),
)

_FAST_TEST_RE = re.compile(r"^tests/fast/(test_[^/]+\.py)$")


def normalize_path(path):
    p = path.replace("\\", "/").strip()
    while p.startswith("./"):
        p = p[2:]
    return p


def _matches(pattern, path):
    if pattern.endswith("/"):
        return path.startswith(pattern)
    if pattern.endswith("*"):
        return path.startswith(pattern[:-1])
    return path == pattern


def is_shared_infra(path):
    p = normalize_path(path)
    if p in SLOW_ONLY_SUPPORT:
        return False
    if p in SHARED_INFRA_EXACT:
        return True
    return any(p.startswith(prefix) for prefix in SHARED_INFRA_PREFIXES)


def _select_present(names, available_fast):
    by_base = dict((os.path.basename(f), f) for f in available_fast)
    return sorted(by_base[n] for n in set(names) if n in by_base)


def tests_for_areas(area_names, available_fast):
    """Return (selected_rel_paths, unknown_areas). Always includes GUARDS."""
    unknown = [a for a in area_names if a not in AREAS]
    if unknown:
        return [], unknown
    chosen = set(GUARDS)
    for a in area_names:
        chosen.update(AREAS[a])
    return _select_present(chosen, available_fast), []


def resolve_changed(changed_paths, available_fast):
    """Map changed repo-relative paths to fast test files.

    Returns (selected_rel_paths, note, is_fallback).
    """
    paths = [normalize_path(p) for p in changed_paths if p and normalize_path(p)]
    if not paths:
        return _select_present(GUARDS, available_fast), "loop: clean tree, running guards", False

    chosen = set(GUARDS)
    for p in paths:
        if is_shared_infra(p):
            return list(available_fast), "loop: shared infra changed (%s), running full fast suite" % p, True
        m = _FAST_TEST_RE.match(p)
        if m:
            chosen.add(m.group(1))
            continue
        matched = False
        for pattern, kind, targets in PATH_RULES:
            if _matches(pattern, p):
                matched = True
                if kind == "areas":
                    for area in targets:
                        chosen.update(AREAS[area])
                else:
                    chosen.update(targets)
                break
        if not matched:
            return list(available_fast), "loop: unmapped file changed (%s), running full fast suite" % p, True

    selected = _select_present(chosen, available_fast)
    note = "loop: %d changed file(s) -> %d test files" % (len(paths), len(selected))
    return selected, note, False


def git_changed_files(repo_root, since=None):
    """Return (paths, error_message). On success error_message is None.

    git names the files from the repository root, where the box is box/: a path under the folder the tests run in (box/) loses
    that prefix, so the rules below are the box's own paths; the root's files (README.md, .github/, site/) keep theirs."""
    paths, err = _git_changed_files_raw(repo_root, since)
    if paths is None:
        return paths, err
    try:
        r = subprocess.run(["git", "rev-parse", "--show-prefix"], cwd=repo_root, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        prefix = r.stdout.decode("utf-8", "replace").strip() if r.returncode == 0 else ""
    except OSError:
        prefix = ""
    return [p[len(prefix):] if prefix and p.startswith(prefix) else p for p in paths], None


def _git_changed_files_raw(repo_root, since=None):
    """(paths from the repository root, error_message)."""
    try:
        if since is not None:
            r = subprocess.run(
                ["git", "diff", "--name-only", "-z", since, "--"],
                cwd=repo_root,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )
            if r.returncode != 0:
                err = r.stderr.decode("utf-8", "replace").strip() or ("exit %d" % r.returncode)
                return None, err
            paths = [x for x in r.stdout.decode("utf-8", "replace").split("\0") if x]
            u = subprocess.run(
                ["git", "ls-files", "--others", "--exclude-standard", "--full-name", "-z"],
                cwd=repo_root,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )
            if u.returncode == 0:
                paths.extend(x for x in u.stdout.decode("utf-8", "replace").split("\0") if x)
            seen = set()
            out = []
            for p in paths:
                if p not in seen:
                    seen.add(p)
                    out.append(p)
            return out, None

        r = subprocess.run(
            ["git", "status", "--porcelain", "-uall", "-z"],
            cwd=repo_root,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
        if r.returncode != 0:
            err = r.stderr.decode("utf-8", "replace").strip() or ("exit %d" % r.returncode)
            return None, err
        tokens = r.stdout.decode("utf-8", "replace").split("\0")
        paths = []
        i = 0
        while i < len(tokens):
            tok = tokens[i]
            if not tok:
                i += 1
                continue
            status = tok[:2]
            path = tok[3:]
            if path:
                paths.append(path)
            if "R" in status or "C" in status:
                i += 1
                if i < len(tokens) and tokens[i]:
                    paths.append(tokens[i])
            i += 1
        seen = set()
        out = []
        for p in paths:
            if p not in seen:
                seen.add(p)
                out.append(p)
        return out, None
    except OSError as e:
        return None, str(e)
