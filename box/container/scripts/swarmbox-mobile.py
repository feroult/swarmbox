#!/usr/bin/env python3
"""swarmbox-mobile: the phones paired with this box (the mobile API /m/v1 of the Web Studio's gateway). Standard library only.

  swarmbox-mobile pair [--name NAME] [--url URL]... [--json]
                                   a one-time pairing code for a phone (5 minutes, single use): the app's Connect asks for
                                   the box's address and this code. --url is where the phone reaches /m/v1 (repeatable);
                                   --json prints the pair offer of the contract (contracts/m-v1, pair-offer)
  swarmbox-mobile devices [--json] the paired phones
  swarmbox-mobile revoke DEVICE    unpair one: its tokens stop at its next call

The state is in <state>/mobile/ (0700): box.json (the box's id), devices.json (the paired phones and their public keys) and
pairing.json (the open codes, as SHA-256 hashes: the code itself is only on your screen). The gateway reads the same files.
/m/v1 stays shut while no phone is paired and no code is open, and always with mobile.enabled=0 (SWARMBOX_MOBILE_ENABLED=0).

Exit codes: 0 ok; 1 refused (mobile is off, no such device); 2 usage.
"""
import contextlib
import datetime
import hashlib
import json
import os
import secrets
import sys
import tempfile
import time

PAIR_SECONDS = 300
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


def box_id():
    """The box's id, made once by whichever side comes first."""
    box = _read("box.json", {})
    if isinstance(box.get("box_id"), str):
        return box["box_id"]
    with _locked():
        box = _read("box.json", {})
        if not isinstance(box.get("box_id"), str):
            box = {"box_id": "bx_" + secrets.token_hex(6), "created_at": _iso(_now())}
            _write("box.json", box)
    return box["box_id"]


def code_hash(code):
    return hashlib.sha256(code.encode("ascii")).hexdigest()


def pair(name, urls, as_json):
    now = _now()
    code = secrets.token_urlsafe(16)  # 128 bits: 22 characters of base64url
    expires = now + datetime.timedelta(seconds=PAIR_SECONDS)
    with _locked():
        open_codes = [c for c in _read("pairing.json", {}).get("codes", []) if c.get("expires_at", "") > _iso(now)]
        open_codes.append({"code_sha256": code_hash(code), "expires_at": _iso(expires)})
        _write("pairing.json", {"schema": 1, "codes": open_codes})
    offer = {"v": 1, "box_id": box_id(), "name": name, "urls": urls, "code": code, "expires_at": _iso(expires)}
    if as_json:
        print(json.dumps(offer))
        return 0
    local = expires.astimezone().strftime("%H:%M")
    print(f"Pair a phone with {name}: in the app, Connect, then the address and the code.\n")
    for u in urls:
        print(f"  address  {u}")
    print(f"  code     {code}\n")
    print(f"The code works once, until {local}.")
    return 0


def _paired(found):
    return [d for d in found if isinstance(d, dict) and not d.get("revoked")]


def devices(as_json):
    found = _paired(_read("devices.json", {}).get("devices", []))
    if as_json:
        print(json.dumps([{k: d.get(k) for k in ("device_id", "name", "platform", "paired_at", "paired_by", "email", "last_seen", "scopes")} for d in found]))
        return 0
    if not found:
        print("No phone is paired: swarmbox mobile pair")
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
        found = _read("devices.json", {}).get("devices", [])
        if not any(d.get("device_id") == device_id for d in _paired(found)):
            print(f"swarmbox-mobile: no paired device {_shown(device_id)}", file=sys.stderr)
            return 1
        # Kept as a marker for REVOKED_KEPT_DAYS, without its key: the gateway answers that phone device_revoked (it
        # learns it was unpaired) instead of a box with nothing to say; older markers go.
        now = _now()
        oldest = _iso(now - datetime.timedelta(days=REVOKED_KEPT_DAYS))
        kept = []
        for d in found:
            if d.get("device_id") == device_id:
                kept.append({"device_id": device_id, "revoked": True, "revoked_at": _iso(now)})
            elif not d.get("revoked") or d.get("revoked_at", "") > oldest:
                kept.append(d)
        _write("devices.json", {"schema": 1, "devices": kept})
    print(f"{device_id} is unpaired.")
    return 0


def _usage():
    print(__doc__.split("\n\n")[1], file=sys.stderr)
    return 2


def main(argv):
    if not argv or argv[0] in ("-h", "--help", "help"):
        print(__doc__)
        return 0 if argv else 2
    if os.environ.get("SWARMBOX_MOBILE_ENABLED", "1") == "0":
        print("swarmbox-mobile: mobile is off in this box (mobile.enabled=0)", file=sys.stderr)
        return 1
    cmd, rest = argv[0], argv[1:]
    as_json = "--json" in rest
    rest = [a for a in rest if a != "--json"]
    if cmd == "pair":
        name, urls = os.environ.get("SWARMBOX_NAME") or "swarmbox", []
        while rest:
            flag = rest.pop(0)
            if flag in ("--name", "--url") and rest:
                value = rest.pop(0)
                if flag == "--name":
                    name = value
                else:
                    if not value.startswith(("http://", "https://")):
                        print("swarmbox-mobile: --url is http(s)://host[:port]", file=sys.stderr)
                        return 2
                    urls.append(value.rstrip("/") if value.rstrip("/").endswith("/m/v1") else value.rstrip("/") + "/m/v1")
            else:
                return _usage()
        if not urls:
            port = os.environ.get("SWARMBOX_WEB_PORT", "7681")
            urls = [f"http://localhost:{port}/m/v1"]
        return pair(name[:64] or "swarmbox", urls, as_json)
    if cmd == "devices" and not rest:
        return devices(as_json)
    if cmd == "revoke" and len(rest) == 1:
        return revoke(rest[0])
    return _usage()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
