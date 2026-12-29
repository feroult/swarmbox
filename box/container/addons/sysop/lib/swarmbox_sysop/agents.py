"""The agent registry of the box (swarmbox_agents.py, docs/addons.md) for the sysop: which programs are agents, their names, their
secrets. The library is the box's own (/usr/local/lib/swarmbox), or the repository's when the sysop runs from a checkout (the tests)."""
import os
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
for _d in (os.path.normpath(os.path.join(_HERE, "..", "..", "..", "..", "scripts")), "/usr/local/lib/swarmbox"):
    if os.path.isfile(os.path.join(_d, "swarmbox_agents.py")):
        if _d not in sys.path:
            sys.path.insert(0, _d)
        break

import swarmbox_agents as registry  # noqa: E402,F401
import swarmbox_core as core  # noqa: E402,F401  - box-v1, for a program in Python


def _has_role(a, role):
    if role == "brain":
        return bool(a.get("brain") or (a.get("hooks") or {}).get("brain"))
    field = {"namer": "namer", "digest": "digest"}[role]
    return bool(a.get(field))


def _has_login(a, env):
    names = list((a.get("secrets") or {}).get("env") or ())
    if any(env.get(k) for k in names):
        return True
    from . import connect
    s = connect.saved(env, agent=a.get("id"))
    if not s or (s.get("agent") and s["agent"] != a.get("id")):
        return False
    return not names or s.get("env") in names


def pick(role, env=None):
    """The agent that serves the sysop as `role` ("brain": its BRAIN or brain.py hook, "namer": its NAMER, "digest": its DIGEST):
    the default agent of the box (when it has a login, or no other candidate does), else the first agent in SWARMBOX_WITH, else
    any installed candidate that already has a login, else the first installed agent, else the first on PATH."""
    env = os.environ if env is None else env
    cands = [a for a in registry.agents(env) if _has_role(a, role)]
    if not cands:
        return None
    d = registry.get(registry.default_agent(env), env)
    if d and _has_role(d, role) and _has_login(d, env):
        return d
    for tok in (env.get("SWARMBOX_WITH") or "").replace(",", " ").split():
        aid = registry.resolve(tok, env)
        a = registry.get(aid, env) if aid else None
        if a and _has_role(a, role) and _has_login(a, env):
            return a
    for a in cands:
        if a["installed"] and _has_login(a, env):
            return a
    if d and _has_role(d, role):
        return d
    for tok in (env.get("SWARMBOX_WITH") or "").replace(",", " ").split():
        aid = registry.resolve(tok, env)
        a = registry.get(aid, env) if aid else None
        if a and _has_role(a, role):
            return a
    for a in cands:
        if a["installed"]:
            return a
    import shutil
    for a in cands:
        if shutil.which(a["cmd"], path=env.get("PATH")):
            return a
    return cands[0]
