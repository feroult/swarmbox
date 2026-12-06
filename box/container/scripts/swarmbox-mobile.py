#!/usr/bin/env python3
"""swarmbox-mobile: the phones paired with this box (the mobile API /m/v1 of the Web Studio's gateway).

  swarmbox-mobile devices [--json] the paired phones
  swarmbox-mobile revoke DEVICE    unpair one: its tokens stop at its next call
  swarmbox-mobile admin allow [MINUTES]   the next phone paired in MINUTES (default 10) may administer the box
  swarmbox-mobile admin DEVICE on|off     give a paired phone the box's administration, or take it back

A phone pairs without a code (m-v1 1.8): in the app, Connect to a box and type the box's address (its web.<domain> name
behind the tunnel). The state is in <state>/mobile/ (0700): box.json (the box's id) and devices.json (the paired phones and
their public keys); the gateway reads the same files. The box's administration (box.admin: jobs, restart, stacks, packages,
addons, local models) is never a phone's by default: the owner allows it here, and the app asks for step-up at each use. /m/v1 is off with mobile.enabled=0 (SWARMBOX_MOBILE_ENABLED=0).

Exit codes: 0 ok; 1 refused (mobile is off, no such device); 2 usage.
"""
# Standard library only.
import contextlib
import datetime
import json
import os
import sys
import tempfile
import time

REVOKED_KEPT_DAYS = 30  # a revoked device's marker: the box tells that phone so, then forgets it (as mobile-store.mjs)
LOCK_STALE_SECONDS = 10  # as the gateway's mobile-store.mjs
LOCK_WAIT_SECONDS = float(os.environ.get("SWARMBOX_TEST_MOBILE_LOCK_WAIT", "2"))


def state_dir():
    xdg = os.environ.get("XDG_STATE_HOME", "")
    base = xdg if os.path.isabs(xdg) else os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.path.join(base, "swarmbox", "mobile")


def _now():
    return datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0)


def _iso(t):
    return t.strftime("%Y-%m-%dT%H:%M:%SZ")


def _read(name, default):
    try:
        with open(os.path.join(state_dir(), name), encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def _devices():
    """The entries of devices.json (an empty list when it is missing or not JSON). A file that is JSON but not a devices file
    stops the command with one line naming it: it is never rewritten, so nothing in it is lost."""
    data = _read("devices.json", {})
    found = data.get("devices", []) if isinstance(data, dict) else None
    if not isinstance(found, list):
        raise SystemExit("swarmbox-mobile: %s is not a devices file (an object with a \"devices\" list): move it away, "
                         "then pair the phones again" % os.path.join(state_dir(), "devices.json"))
    return found


def _write(name, data):
    """Atomically, 0600 in a 0700 folder: the gateway may read it at any moment."""
    folder = state_dir()
    os.makedirs(folder, mode=0o700, exist_ok=True)
    os.chmod(folder, 0o700)
    fd, tmp = tempfile.mkstemp(dir=folder, prefix=f".{name}.")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=1)
            f.write("\n")
        os.chmod(tmp, 0o600)
        os.replace(tmp, os.path.join(folder, name))
    except BaseException:
        os.unlink(tmp)
        raise


@contextlib.contextmanager
def _locked():
    """Holds <state>/mobile/.lock (made exclusively, as the gateway does): a read-modify-write of one side never undoes the
    other's. A lock older than LOCK_STALE_SECONDS is a crashed holder's and is broken."""
    folder = state_dir()
    os.makedirs(folder, mode=0o700, exist_ok=True)
    lock = os.path.join(folder, ".lock")
    until = time.monotonic() + LOCK_WAIT_SECONDS
    while True:
        try:
            os.close(os.open(lock, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600))
            break
        except FileExistsError:
            try:
                if time.time() - os.stat(lock).st_mtime > LOCK_STALE_SECONDS:
                    os.unlink(lock)
                    continue
            except OSError:
                pass
            if time.monotonic() > until:
                raise SystemExit("swarmbox-mobile: the mobile state is busy (another pairing?): try again")
            time.sleep(0.01)
    try:
        yield
    finally:
        with contextlib.suppress(OSError):
            os.unlink(lock)


PAIR_GONE = ("swarmbox-mobile: pairing needs no code any more: in the app, Connect to a box and type this box's address "
             "(its web.<domain> name behind the tunnel)")


def _paired(found):
    return [d for d in found if isinstance(d, dict) and not d.get("revoked")]


def devices(as_json):
    found = _paired(_devices())
    if as_json:
        print(json.dumps([{k: d.get(k) for k in ("device_id", "name", "platform", "paired_at", "paired_by", "email", "last_seen", "scopes")} for d in found]))
        return 0
    if not found:
        print("No phone is paired: in the app, Connect to a box and type this box's address")
        return 0
    for d in found:
        seen = d.get("last_seen") or "never"
        # A device paired through the e-mail login (Access, plan D-n) says whose it is
        who = f" by {_shown(d.get('email'))}" if d.get("paired_by") == "access" and d.get("email") else ""
        print(f"{_shown(d.get('device_id'))}  {_shown(d.get('name'))}  {_shown(d.get('platform'))}  "
              f"paired {_shown(d.get('paired_at'))}{who}  seen {_shown(seen)}")
    return 0


def _shown(value):
    """A value of the devices file for a terminal: control characters escaped (a name never moves the cursor)."""
    return "".join(c if c.isprintable() else repr(c)[1:-1] for c in str(value))


def revoke(device_id):
    with _locked():
        found = _devices()
        if not any(d.get("device_id") == device_id for d in _paired(found)):
            print(f"swarmbox-mobile: no paired device {_shown(device_id)}", file=sys.stderr)
            return 1
        # Kept as a marker for REVOKED_KEPT_DAYS, without its key: the gateway answers that phone device_revoked (it
        # learns it was unpaired) instead of a box with nothing to say; older markers go.
        now = _now()
        oldest = _iso(now - datetime.timedelta(days=REVOKED_KEPT_DAYS))
        kept = []
        for d in found:
            if not isinstance(d, dict):
                continue
            if d.get("device_id") == device_id:
                kept.append({"device_id": device_id, "revoked": True, "revoked_at": _iso(now)})
            elif not d.get("revoked") or d.get("revoked_at", "") > oldest:
                kept.append(d)
        _write("devices.json", {"schema": 1, "devices": kept})
    print(f"{device_id} is unpaired.")
    return 0


ADMIN_SCOPE = "box.admin"
ADMIN_PAIRING = "admin-pairing.json"


def admin_allow(minutes):
    """Opens the admin pairing: the next phone paired before it ends gets box.admin (the gateway closes it then)."""
    until = _now() + datetime.timedelta(minutes=minutes)
    with _locked():
        _write(ADMIN_PAIRING, {"until": _iso(until)})
    print(f"The next phone paired before {_iso(until)} may administer the box (with step-up at each use).")
    return 0


def admin_set(device_id, on):
    with _locked():
        found = _devices()
        if not any(d.get("device_id") == device_id for d in _paired(found)):
            print(f"swarmbox-mobile: no paired device {_shown(device_id)}", file=sys.stderr)
            return 1
        for d in found:
            if isinstance(d, dict) and d.get("device_id") == device_id and not d.get("revoked"):
                scopes = [x for x in (d.get("scopes") or []) if isinstance(x, str) and x != ADMIN_SCOPE]
                d["scopes"] = scopes + [ADMIN_SCOPE] if on else scopes
        data = _read("devices.json", {})
        _write("devices.json", dict(data if isinstance(data, dict) else {}, schema=1, devices=found))
    print(f"{device_id} {'may administer the box now' if on else 'no longer administers the box'}.")
    return 0


COMMANDS = __doc__.split("\n\n")[1]


def _usage(msg=None):
    """A usage error: one line (or, with no command, the command list) and where the help is; exit 2."""
    print("swarmbox-mobile: " + msg if msg else COMMANDS, file=sys.stderr)
    print("try: swarmbox-mobile --help", file=sys.stderr)
    return 2


def main(argv):
    if not argv:
        return _usage()
    if argv[0] in ("-h", "--help", "help"):
        print(__doc__)
        return 0
    if argv[1:2] in (["-h"], ["--help"]) and argv[0] in ("devices", "revoke", "admin"):
        print("\n".join(line for line in COMMANDS.splitlines() if line.split()[1] == argv[0]))
        return 0
    if os.environ.get("SWARMBOX_MOBILE_ENABLED", "1") == "0":
        print("swarmbox-mobile: mobile is off in this box (mobile.enabled=0)", file=sys.stderr)
        return 1
    cmd, rest = argv[0], argv[1:]
    as_json = "--json" in rest
    rest = [a for a in rest if a != "--json"]
    if cmd == "pair":
        # The former one-time code (before m-v1 1.8): say how a phone pairs now, so an old habit or note is not a dead end
        print(PAIR_GONE, file=sys.stderr)
        return 1
    if cmd == "devices" and not rest:
        return devices(as_json)
    if cmd == "revoke" and len(rest) == 1:
        return revoke(rest[0])
    if cmd == "admin" and rest[:1] == ["allow"] and len(rest) <= 2:
        minutes = rest[1] if len(rest) == 2 else "10"
        if not minutes.isdigit() or not 1 <= int(minutes) <= 60:
            return _usage("admin allow: MINUTES is a whole number from 1 to 60")
        return admin_allow(int(minutes))
    if cmd == "admin" and len(rest) == 2 and rest[1] in ("on", "off"):
        return admin_set(rest[0], rest[1] == "on")
    if cmd == "admin":
        return _usage("admin: allow [MINUTES], or DEVICE on|off")
    if cmd == "devices":
        return _usage("devices: unexpected argument '%s'" % rest[0])
    if cmd == "revoke":
        return _usage("revoke: give one device id (swarmbox-mobile devices lists them)")
    return _usage("unknown command '%s'" % cmd)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
