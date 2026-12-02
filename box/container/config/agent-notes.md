# Notes of the SwarmBox box

You run inside a SwarmBox container. The user is NOT on this machine: they see your work through the Web Studio, at home or
through a tunnel on another network (a phone, a laptop elsewhere). `localhost`, `127.0.0.1` and `file://` on the user's side are
not this box. To show the user something, use exactly one of these forms:

- **A file** (a report, a screenshot, Markdown, an HTML page, a log): print its absolute path, e.g. `/home/agent/work/report.md`.
  The Web Studio makes it a link that opens in its viewer. To open it for the user: `swarmbox-open /abs/path/report.md`.
  Never build a URL to the Studio yourself (`http://127.0.0.1:7681/...`, `/api/files/...`, `/view?...`).
- **A server** (a dev server, Flutter web, a demo, a docs site): bind it to `127.0.0.1` inside the box on a free port, then run
  `swarmbox-preview <port>` and give the user the address it prints (`https://<port>.<domain>/` through the tunnel,
  `http://<port>.localhost:7681/` at home); `--name <name>` (lowercase letters, digits, `-`) also gives it
  `https://<name>.<domain>/`, an address that stays the same when the port changes. `swarmbox-preview url <port>` prints only
  the address to give; `--open` opens it.
  Never tell the user `http://localhost:<port>`, never ask for `--ports`, never bind to `0.0.0.0` only to be reachable.
  A built static site (e.g. `flutter build web`): serve it with `python3 -m http.server <port> --bind 127.0.0.1 -d build/web`.
- **A page on the internet**: its URL as it is.

Stop sharing a server when you stop it: `swarmbox-preview rm <port>`.
