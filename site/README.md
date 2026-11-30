# swarmbox.dev

First proposal for the SwarmBox website: static HTML, CSS and JS with no build step and no dependencies.

## Open it

**Through the Web Studio** (inside the box). A symlink keeps the URLs short: `ln -s "$PWD" ~/site` (run in this folder; this box
already has one). Then, with the Studio's port:

- The site, full page: `http://127.0.0.1:7681/api/files/raw/home/agent/site/index.html`
- The same page in the file viewer: `http://127.0.0.1:7681/view?path=/home/agent/site/index.html`

The raw route takes an absolute path (`~` does not work there). Keep the URL on one line: a URL copied from a wrapped terminal line
picks up spaces, and Chrome then runs it as a search.

You can also print the path in any Studio terminal (`realpath index.html`) and click it: a click opens the side drawer, and
Ctrl/Cmd-click opens the full-page viewer in a new tab.

**With any static server:**

```sh
cd site
python3 -m http.server 8080 --bind 127.0.0.1
```

Then open http://127.0.0.1:8080.

### Why it works in the viewer

The viewer serves files at `/api/files/raw/<absolute path>` inside a `sandbox allow-scripts` frame with an opaque origin. Relative
`style.css`, `main.js` and `favicon.svg` resolve next to `index.html` and load. Font files fetched by URL would be blocked by CORS there
(origin `null`), so `fonts.css` embeds them as data: URIs, as `docs/flutter-app/design/fonts.css` does. The page uses no
`localStorage`, `fetch` or cookies, which the sandbox blocks.

In the viewer, links to GitHub do nothing useful (the sandbox allows no popups or top-level navigation) and the copy button may not
reach the clipboard. Both work on a normal host.

## What's here

- `index.html`: full-screen sections in this order: hero, run (the box), worktrees, sysop (the Studio with the Sysop panel),
  mobile (mobile web today, native app next), get started (with a one-line security note).
- `style.css`: Catppuccin Mocha, with the Web Studio's tokens value for value (`container/web/herdr/public/app.css`).
- `main.js`: the pixel swarm that builds the cube in the hero, the terminal and Studio animations, and the interactive sysop phone (tap **Allow** or **Cancel**).
- `fonts.css`: JetBrains Mono (the Studio's files) and Inter, both OFL-1.1, embedded as data: URIs. No CDN.
- `favicon.svg`: the Studio favicon.

The pixel sprites are copied from the box (`container/addons/*/agent/icon.svg`, `app/icons.js`). The Studio and phone are drawn in HTML,
not screenshots, so they stay sharp and match the theme.

## Open points

- The install command shows `curl -fsSL swarmbox.dev/install.sh`. That needs `swarmbox.dev/install.sh` to serve or redirect to
  `https://github.com/feroult/swarmbox/releases/latest/download/install.sh`. Until then, the long URL is the one that works.
- Respects `prefers-reduced-motion`.
