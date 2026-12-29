"""swarmbox_sysop: the library of the `sysop` addon (stdlib only, Python 3.9+).

The sysop takes goals (control.py), runs a brain (an agent of the box, closed: model.py) with ONE set of tools, and the tools act on the tabs of
the box through the core of the box. Everything the brain does is rated by the host (policy.py) before it is typed, and everything is written to
the audit file (audit.py). Modules:

    config       the settings (SWARMBOX_SYSOP_*), validated in one place
    paths        the run and state folders, private (0700) and checked
    tabsclient   the sessions of the box, what they show and its worktrees, asked of the core (box-v1): the tools' only way to them
    risk, policy host-computed risk, autonomy levels, countdown and approval, budgets
    audit        events.jsonl, append-only
    ipc          the files the panels (web, cockpit) and the sysop share (pending action, decision, stop request, goal state)
    mcpserver    the MCP server the brain talks to (stdio JSON-RPC): box_state read_tab read_agent_activity read_file run input
                 wait tab worktree say done schedule trigger notify ask note
    brain        the command template and the run of the brain (own process group, timeout, stream-json kept)
    service      the resident service: goal queue, one goal at a time, state files
    control      what the service is asked, on its socket
    state        mux-agnostic presentation state: snapshot, clean, one_line, step_text, line_of, value_of, state_dict
    actions      mux-agnostic control actions: pending_of, is_live, veto, approve, stop, send_goal
    cli          swarmbox-sysop serve | goal | veto | approve | status | stop | mcp
"""

__version__ = "1.0.0"      # equal to VERSION of addon.conf (tests/fast/test_sysop_addon.py checks it)
