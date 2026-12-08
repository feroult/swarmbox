import sys


def _light(argv):
    """The two resident processes run without the rest of the package (each would hold ~12 MB more for the life of the box): the watcher
    (`serve --watch`, with --log and --dock in any order), the agent bridge (`agent`) and the brain's MCP proxy (`mcp-proxy SOCKET [--reconnect]`). Anything else, or anything unusual, goes to cli.main."""
    rest = argv[1:]
    sockets = [a for a in rest if not a.startswith("-")]
    if argv[:1] == ["mcp-proxy"] and len(sockets) == 1 and sorted(set(rest) - set(sockets)) in ([], ["--reconnect"]) and len(rest) <= 2:
        from .mcpproxy import proxy
        return lambda: proxy(sockets[0], reconnect="--reconnect" in rest)
    if argv == ["agent"]:
        from .agent import run_agent
        return run_agent
    if argv[:1] == ["serve"] and "--watch" in argv and len(set(argv[1:])) == len(argv[1:]) and set(argv[1:]) <= {"--log", "--dock", "--watch"}:
        def run():
            from . import daemon, paths
            log, dock = "--log" in argv, "--dock" in argv
            try:
                pth = paths.Paths()
                if log:
                    daemon._daemonize(pth)
                return daemon.cmd_watch(type("Args", (), {"log": log, "dock": dock}), pth)
            except paths.SysopPathError as e:
                print("swarmbox-sysop: %s" % e, file=sys.stderr)
                return 1
            except KeyboardInterrupt:
                return 130
        return run
    return None


if __name__ == "__main__":
    fn = _light(sys.argv[1:])
    if fn is None:
        from .cli import main
        fn = main
    sys.exit(fn())
