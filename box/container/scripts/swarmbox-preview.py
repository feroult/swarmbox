#!/usr/bin/env python3
"""swarmbox-preview: share a port of the box as a preview, reached through the web port by its own name (docs/previews.md).

  swarmbox-preview 3030 [--name hello] [--open]   share port 3030 (also as hello.<domain>) and print its addresses
  swarmbox-preview url 3030                       print only the address to give the user (the public one when there is one)
  swarmbox-preview ls                             the shared ports
  swarmbox-preview rm 3030 [3031...] | --down | --all   stop sharing (--down: the ports nothing listens on anymore)
  swarmbox-preview domain [add NAME | rm NAME]    the public domains (`swarmbox remote setup --previews` on the host)

The server listens on 127.0.0.1:<port> inside the box (0.0.0.0 works too); no --ports, no host port. The Web Studio answers
<port>.localhost:<web port> (at home) and <port>.<domain> (through the tunnel) by proxying to it, for a registered port only,
and <name>.localhost / <name>.<domain> for a port given a --name. The registry is $XDG_STATE_HOME/swarmbox/previews.json.
With a flat Studio host (mybox.example.com: previews-host.json "flat", or SWARMBOX_PREVIEWS_FLAT from the host setting
previews.flat), the public addresses are <port>-mybox.example.com and <name>-mybox.example.com, one wildcard level.

Test-only variables: SWARMBOX_TEST_WEB_PORT (the web port printed in the local address, else SWARMBOX_WEB_PORT, else 7681).
"""
import argparse
import contextlib
import fcntl
import json
import os
import re
import socket
import subprocess
import sys
import tempfile
import time

WEB_PORT_DEFAULT = 7681
DOMAIN_RE = re.compile(r"^(?=.{1,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$")
# A name is an address too (hello.<domain>): one DNS label that is not a port (NAME_LABEL_RE in preview-proxy.mjs).
NAME_RE = re.compile(r"^[a-z](?:[a-z0-9-]{0,38}[a-z0-9])?$")
RESERVED_NAMES = ("www", "web", "localhost")


def state_dir():
    xdg = os.environ.get("XDG_STATE_HOME", "")
    base = xdg.rstrip("/") if xdg.startswith("/") else os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.path.join(base, "swarmbox")


def registry_path():
    return os.path.join(state_dir(), "previews.json")


def web_port():
    raw = os.environ.get("SWARMBOX_TEST_WEB_PORT") or os.environ.get("SWARMBOX_WEB_PORT") or str(WEB_PORT_DEFAULT)
    try:
        port = int(raw)
        return port if 1 <= port <= 65535 else WEB_PORT_DEFAULT
    except ValueError:
        return WEB_PORT_DEFAULT


def host_domains():
    """The domains `swarmbox remote setup` told the box from the host (previews-host.json beside the registry)."""
    try:
        with open(os.path.join(state_dir(), "previews-host.json")) as f:
            data = json.load(f)
    except (OSError, ValueError):
        return []
    return [d for d in (data.get("domains") or []) if isinstance(d, str) and DOMAIN_RE.match(d)] if isinstance(data, dict) else []


def host_studio():
    """The Studio's own hosts (previews-host.json "studio", and the flat ones), which no preview name may take."""
    try:
        with open(os.path.join(state_dir(), "previews-host.json")) as f:
            data = json.load(f)
    except (OSError, ValueError):
        data = {}
    hosts = [h.lower() for h in (data.get("studio") or []) if isinstance(h, str)] if isinstance(data, dict) else []
    return hosts + [h for h in flat_hosts() if h not in hosts]


# A flat Studio host (FLAT_HOST_RE and flatHosts in preview-proxy.mjs): two labels or more, lowercase.
FLAT_HOST_RE = re.compile(r"^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+$")


def flat_hosts():
    """The flat Studio hosts: SWARMBOX_PREVIEWS_FLAT (the host setting previews.flat, a comma list), then previews-host.json
    "flat". A preview of the Studio mybox.example.com is then <port>-mybox.example.com and <name>-mybox.example.com."""
    raw = os.environ.get("SWARMBOX_PREVIEWS_FLAT", "").split(",")
    try:
        with open(os.path.join(state_dir(), "previews-host.json")) as f:
            data = json.load(f)
        if isinstance(data, dict) and isinstance(data.get("flat"), list):
            raw += data["flat"]
    except (OSError, ValueError):
        pass
    out = []
    for h in raw:
        if not isinstance(h, str):
            continue
        h = h.strip().lower().rstrip(".")
        if FLAT_HOST_RE.match(h) and not re.match(r"^[\d.]+$", h) and h not in out:
            out.append(h)
    return out


def name_refused(name, port, data):
    """Why --name NAME cannot be given to PORT, or None."""
    if not NAME_RE.match(name) or re.match(r"^port\d+$", name):
        return "--name: a lowercase letter first, then letters, digits and - (one part of an address), up to 40"
    box = os.environ.get("SWARMBOX_NAME", "").lower()
    if name in RESERVED_NAMES or name == box or any(h.split(".")[0] == name for h in host_studio()):
        return "--name %s: it is a name of the box or of its Studio; pick another" % name
    for h in flat_hosts():
        label = h.split(".")[0]
        if name.endswith("-" + label):
            return "--name %s: it ends like the flat previews of %s (-%s); pick another" % (name, h, label)
        if len(name) + 1 + len(label) > 63:
            return "--name %s: %s-%s is longer than one part of an address (63); pick a shorter one" % (name, name, label)
    for key, entry in data["ports"].items():
        if key != str(port) and entry.get("name") == name:
            return "--name %s: port %s has it; stop sharing it first: swarmbox-preview rm %s" % (name, key, key)
    return None


def address_name(entry):
    """The name a port answers at, or None (a name of the first form, free text, is a label for the list only)."""
    name = entry.get("name") if isinstance(entry, dict) else None
    return name if isinstance(name, str) and NAME_RE.match(name) and not re.match(r"^port\d+$", name) else None


def all_domains(data):
    out = []
    for d in host_domains() + data["domains"]:
        if d not in out:
            out.append(d)
    return out


def empty():
    return {"domains": [], "ports": {}}


REGISTRY_SCHEMA = 1        # the newest `schema` of previews.json this code writes over (none means 1)
_damaged_said = []


def _load_registry():
    """(the file's object with every key, None), ({}, None) when there is none, or (None, why) for a file this code must not
    replace: not JSON, not an object, or a newer schema."""
    try:
        with open(registry_path()) as f:
            data = json.load(f)
    except FileNotFoundError:
        return {}, None
    except (OSError, ValueError):
        return None, "this file is damaged: %s" % registry_path()
    if not isinstance(data, dict):
        return None, "this file is damaged: %s" % registry_path()
    schema = data.get("schema", REGISTRY_SCHEMA)
    if not isinstance(schema, int) or isinstance(schema, bool) or schema > REGISTRY_SCHEMA:
        return None, "this file was written by a newer version of SwarmBox: %s" % registry_path()
    return data, None


def _usable(raw):
    domains = [d for d in raw.get("domains") or [] if isinstance(d, str)]
    ports = raw.get("ports") if isinstance(raw.get("ports"), dict) else {}
    return domains, {k: v for k, v in ports.items() if str(k).isdigit() and isinstance(v, dict)}


def read_registry():
    """The shared domains and ports; a damaged registry reads as none (said once on standard error) and is never written over."""
    raw, why = _load_registry()
    if why:
        if not _damaged_said:
            _damaged_said.append(why)
            print("swarmbox-preview: %s" % why, file=sys.stderr)
        return empty()
    domains, ports = _usable(raw)
    return dict(raw, domains=domains, ports=ports)


@contextlib.contextmanager
def locked():
    """Read, change and write the registry under a lock: two agents sharing ports at once keep both. The keys and entries this code
    does not know are written back as they were; a damaged registry is not replaced."""
    try:
        os.makedirs(state_dir(), mode=0o700, exist_ok=True)
        lock = open(registry_path() + ".lock", "a")
    except OSError as e:
        cannot_save(e)
    with lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        raw, why = _load_registry()
        if why:
            die("cannot save the shared ports: %s (move it away to start a new one)" % why, 1)
        data = read_registry()
        yield data
        _, ports = _usable(raw)
        data["domains"] = list(data.get("domains") or []) + [d for d in raw.get("domains") or [] if not isinstance(d, str)]
        data["ports"] = dict(data.get("ports") or {})
        for k, v in (raw.get("ports") if isinstance(raw.get("ports"), dict) else {}).items():
            if k not in ports:
                data["ports"].setdefault(k, v)
        try:
            fd, tmp = tempfile.mkstemp(prefix="previews.json.", dir=state_dir())
        except OSError as e:
            cannot_save(e)
        try:
            with os.fdopen(fd, "w") as f:
                json.dump(data, f, indent=2, sort_keys=True)
                f.write("\n")
            os.replace(tmp, registry_path())
        except BaseException as e:
            with contextlib.suppress(OSError):
                os.unlink(tmp)
            if isinstance(e, OSError):
                cannot_save(e)
            raise


def cannot_save(err):
    die("cannot save the shared ports in %s: %s" % (state_dir(), err.strerror or err), 1)


def parse_port(raw):
    try:
        port = int(raw)
    except (TypeError, ValueError):
        port = 0
    if not 1 <= port <= 65535 or str(port) != str(raw):
        die("'%s' is not a port (1-65535)" % raw)
    return port


def die(msg, code=2):
    print("swarmbox-preview: %s" % msg, file=sys.stderr)
    sys.exit(code)


def listening(port):
    for family, addr in ((socket.AF_INET, "127.0.0.1"), (socket.AF_INET6, "::1")):
        try:
            with socket.socket(family, socket.SOCK_STREAM) as s:
                s.settimeout(0.5)
                if s.connect_ex((addr, port)) == 0:
                    return True
        except OSError:
            continue
    return False


def addresses(port, data):
    """[(kind, url)]: the public ones first (they work everywhere), then the ones at home; by name before by number."""
    name = address_name(data["ports"].get(str(port)) or {})
    labels = ([name] if name else []) + [str(port)]
    out = [("public", "https://%s-%s/" % (label, h)) for h in flat_hosts() for label in labels]
    out += [("public", "https://%s.%s/" % (label, d)) for d in all_domains(data) for label in labels]
    out += [("local", "http://%s.localhost:%d/" % (label, web_port())) for label in labels]
    return out


def open_url(url):
    try:
        subprocess.run(["swarmbox-open", url], check=False, timeout=10,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except (OSError, subprocess.SubprocessError):
        pass


def cmd_add(args):
    port = parse_port(args.port)
    if port in (WEB_PORT_DEFAULT, web_port()):
        die("port %d is the web port of the box itself: it is never shared as a preview" % port)
    name = args.name.strip().lower() if args.name is not None else None
    with locked() as data:
        why = name_refused(name, port, data) if name is not None else None
        if why:
            die(why)
        entry = data["ports"].get(str(port)) or {"added": int(time.time())}
        if name is not None:
            entry["name"] = name
        data["ports"][str(port)] = entry
        snapshot = json.loads(json.dumps(data))
    if args.json:
        print(json.dumps({"shared": port, "name": snapshot["ports"][str(port)].get("name", ""),
                          "urls": [url for _kind, url in addresses(port, snapshot)]}))
        return 0
    label = " (%s)" % snapshot["ports"][str(port)]["name"] if snapshot["ports"][str(port)].get("name") else ""
    print("Port %d shared%s:" % (port, label))
    for kind, url in addresses(port, snapshot):
        print("  %-7s %s" % (kind, url))
    if not all_domains(snapshot) and not flat_hosts():
        print("  (no public domain yet: `swarmbox remote setup` on the host offers the previews and tells the box)")
    if not listening(port):
        print("swarmbox-preview: nothing listens on 127.0.0.1:%d yet; the address answers once the server is up" % port, file=sys.stderr)
    if args.open:
        open_url(addresses(port, snapshot)[0][1])
    return 0


def cmd_url(args):
    port = parse_port(args.port)
    data = read_registry()
    if str(port) not in data["ports"]:
        die("port %d is not shared: swarmbox-preview %d" % (port, port), 1)
    print(addresses(port, data)[0][1])
    return 0


def cmd_ls(_args):
    data = read_registry()
    if not data["ports"]:
        print("No shared ports. Share one: swarmbox-preview <port>")
        return 0
    for key in sorted(data["ports"], key=int):
        port = int(key)
        name = data["ports"][key].get("name") or ""
        state = "up" if listening(port) else "down"
        print("%-6d %-5s %-14s %s" % (port, state, name, "  ".join(u for _, u in addresses(port, data))))
    return 0


def cmd_rm(args):
    if sum(map(bool, (args.port, args.all, args.down))) != 1:
        die("rm needs ports, --down or --all")
    ports = [str(parse_port(p)) for p in args.port]
    # --down: a shared port nothing accepts on is a preview whose server is gone. The check runs before the lock (it waits on
    # sockets), and the lock keeps a port shared again meanwhile only if it answers then.
    down = [k for k in sorted(read_registry()["ports"], key=int) if not listening(int(k))] if args.down else []
    with locked() as data:
        if args.all:
            gone = sorted(data["ports"], key=int)
            data["ports"] = {}
        else:
            wanted = ports or [k for k in down if not listening(int(k))]
            gone = [k for k in wanted if data["ports"].pop(k, None) is not None]
    if args.json:       # the Web Studio's answer: what was removed, even when that is nothing
        print(json.dumps({"removed": [int(k) for k in gone]}))
        return 0
    if gone or not ports:
        print("Stopped sharing: %s" % (", ".join(gone) if gone else "nothing"))
    # a port named that was not shared: nothing to do there is an error, as `swarmbox-preview url` of one is
    missing = [k for k in ports if k not in gone]
    if missing:
        print("swarmbox-preview: port %s %s not shared; the shared ports: swarmbox-preview ls"
              % (", ".join(missing), "is" if len(missing) == 1 else "are"), file=sys.stderr)
        return 1
    return 0


def cmd_domain(args):
    if args.action is None:
        data = read_registry()
        told = host_domains()
        for d in all_domains(data):
            print(d + ("   (from the host: swarmbox remote setup)" if d in told else ""))
        if not all_domains(data):
            print("No public domain (previews answer only at <N>.localhost:%d)." % web_port())
        return 0
    if not args.name:
        die("domain %s needs a name, e.g. example.com" % args.action)
    name = args.name.strip().lower().rstrip(".")
    if not DOMAIN_RE.match(name):
        die("'%s' is not a domain name" % args.name)
    with locked() as data:
        if args.action == "add" and name not in data["domains"]:
            data["domains"].append(name)
        elif args.action == "rm":
            data["domains"] = [d for d in data["domains"] if d != name]
    print("Previews answer at https://<N>.%s/" % name if args.action == "add" else "Removed %s" % name)
    return 0


class _Parser(argparse.ArgumentParser):
    """An argument error is one line and a pointer to --help on stderr, exit 2 (the convention of the box's commands)."""

    def error(self, message):
        self.exit(2, "%s: %s\ntry: %s --help\n" % (self.prog, message, self.prog))


def build_parser():
    p = _Parser(prog="swarmbox-preview", description=__doc__.split("\n\n")[0],
                                formatter_class=argparse.RawDescriptionHelpFormatter,
                                epilog="\n\n".join(__doc__.split("\n\n")[1:3]))
    sub = p.add_subparsers(dest="cmd")
    a = sub.add_parser("add", help="share a port (the default: swarmbox-preview 3030)")
    a.add_argument("port")
    a.add_argument("--name", help="also answer at <name>.<domain> and <name>.localhost (lowercase letters, digits, -)")
    a.add_argument("--open", action="store_true", help="also open it in the browser of the user (swarmbox-open)")
    a.add_argument("--json", action="store_true", help='print {"shared": port, "name": ..., "urls": [...]} only')
    u = sub.add_parser("url", help="print only the address to give the user")
    u.add_argument("port")
    sub.add_parser("ls", help="the shared ports")
    r = sub.add_parser("rm", help="stop sharing ports")
    r.add_argument("port", nargs="*")
    r.add_argument("--down", action="store_true", help="the shared ports nothing listens on anymore")
    r.add_argument("--all", action="store_true")
    r.add_argument("--json", action="store_true", help='print {"removed": [ports]}')
    d = sub.add_parser("domain", help="the public domains")
    d.add_argument("action", nargs="?", choices=["add", "rm"])
    d.add_argument("name", nargs="?")
    return p


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    if argv and argv[0].isdigit():
        argv = ["add"] + argv
    elif argv[:1] == ["help"]:
        argv = ["--help"]
    args = build_parser().parse_args(argv)
    handlers = {"add": cmd_add, "url": cmd_url, "ls": cmd_ls, "rm": cmd_rm, "domain": cmd_domain}
    if args.cmd is None:
        return cmd_ls(args)
    return handlers[args.cmd](args)


if __name__ == "__main__":
    try:
        rc = main()
        sys.stdout.flush()
    except BrokenPipeError:     # `| head`: the reader left, which is not an error (as swarmbox-bus does)
        os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
        rc = 0
    except KeyboardInterrupt:
        rc = 130
    sys.exit(rc)
