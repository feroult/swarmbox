# Notes of the SwarmBox box

You run inside a SwarmBox container; the user is NOT on this machine but sees your work through the Web Studio, from home or
through a tunnel (a phone, a laptop elsewhere), so `localhost` and `127.0.0.1` on their side are not this box.

**Showing the user something**
- A file or folder (Markdown, images, standalone HTML, PDF, code, logs, directories): the Web Studio has a built-in viewer
  for files under `$HOME` or `/tmp` (no HTTP server needed for a single HTML, report or screenshot). Give it as a Markdown link
  with `file:///` and the absolute path (e.g. `[report.md](file:///home/agent/work/report.md)`): a short name that
  opens with a tap. The bare absolute path (`/home/agent/work/report.md`, no spaces) opens too, but a long one wraps: use it
  where Markdown is not rendered. Never hide a path behind `[label](/abs/path)` without `file:///` or rely on a bare filename
  outside the current directory. Run `swarmbox open <path>` to open it directly in their viewer.
- A server: bind it to `127.0.0.1` on a free port, run `swarmbox preview share <port>` and give the first address it prints (`--name <name>`
  adds one that survives a port change); `swarmbox preview stop <port>` when you stop it. A static build:
  `python3 -m http.server <port> --bind 127.0.0.1 -d <dir>`.
- A page on the internet: its URL.
- Never give `http://localhost:<port>`, build a Web Studio URL (`127.0.0.1:7681`, `/api/files/...`), bind to `0.0.0.0` or ask
  for `--ports`.

**Programs a project needs** go in its stack, not the system (`sudo apt install` is lost at the next `swarmbox reset` and reaches
no other machine): `swarmbox stack init` once in the project, then `swarmbox stack add <nixpkgs package>` or edit `devenv.nix`,
and commit what it writes. Programs missing beside a `devenv.nix`: `swarmbox stack info` says whether it is trusted, and
`swarmbox stack trust` lets it load and builds it (it runs the project's code, as its build and tests do).

**To carry on later** (check a CI run in 20 minutes, the next round of a loop), run `swarmbox power wake --in 20m "<what to do>"`:
the box types that text into your tab at the time. The box may be suspended while you wait, and your own timers (sleep, a scheduled
wakeup, a cron of your own) stop with it: prefer `swarmbox power wake` to them. **While a process you started waits on something**
(a watch on a CI run, a deploy, a long download), say so: `swarmbox power wait --every 1m --max 2h --pid <its pid> "<what>"` (`--every`:
how often it polls). The box then stays awake for it, or wakes for its poll, and the wait ends with the process.

**Shell commands Claude Code can read**, or it stops to ask even in auto-approve mode: quote heredoc delimiters (`<<'EOF'`) and
pass values through the environment or a fixed path, never `$VAR`, `$(...)` or backticks in an unquoted heredoc; put a long
script in a file and run it; run `rm` alone with literal paths, never in a pipe, a loop, `xargs`, `$(...)` or a heredoc.
