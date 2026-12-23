# swarmbox.dev

The SwarmBox website: static HTML, CSS and JS with no build step and no dependencies. It works without JS too: the sections only
animate in when `main.js` runs.

## Open it

**Through the Web Studio** (inside the box). Print the path in any Studio terminal (`realpath index.html`) and click it: a click
opens the side drawer, and Ctrl/Cmd-click opens the full-page viewer in a new tab. `swarmbox-open "$PWD/index.html"` opens it for
you. This works at home and through the tunnel alike; do not build `127.0.0.1:7681/api/files/...` URLs by hand.

**With any static server:**

```sh
cd site
python3 -m http.server 8080 --bind 127.0.0.1
swarmbox-preview 8080        # inside the box: prints the address to open (8080.localhost:7681, or 8080.<domain>)
```

Outside a box, open http://127.0.0.1:8080.

### Why it works in the viewer

The viewer serves files at `/api/files/raw/<absolute path>` inside a `sandbox allow-scripts` frame with an opaque origin. Relative
`style.css`, `main.js` and `favicon.svg` resolve next to `index.html` and load. Font files fetched by URL would be blocked by CORS there
(origin `null`), so `fonts.css` embeds them as data: URIs, as `mobile/docs/design/fonts.css` does. The page uses no
`localStorage`, `fetch` or cookies, which the sandbox blocks.

In the viewer, links to GitHub do nothing useful (the sandbox allows no popups or top-level navigation) and the copy button may not
reach the clipboard. Both work on a normal host.

## What's here

- `index.html`: full-screen sections in this order: hero, run (the box), worktrees, sysop (the Studio with the Sysop panel),
  mobile (mobile web today, native app next), get started (with a one-line security note and a secondary
  link to SwarmBox Cloud, the hosted service).
- `style.css`: Catppuccin Mocha, with the Web Studio's color tokens value for value (`container/web/herdr/public/app.css`).
- `main.js`: the pixel swarm that builds the cube in the hero, the terminal and Studio animations, and the interactive sysop phone (tap **Allow** or **Cancel**).
- `fonts.css`: JetBrains Mono (the Studio's files) and Inter, both OFL-1.1, embedded as data: URIs and subset to Latin and the
  page's own characters (94 KB, from 440 KB). No CDN. After adding a character to the page, run `python3 subset-fonts.py` here:
  fonttools comes from this folder's stack (`devenv.nix`, `swarmbox-stack info`).
- `favicon.svg`: the Studio favicon.
- `images/og.png` (1200×630, the card a shared link shows) and `images/apple-touch-icon.png` (180×180): rendered from
  `images/og.html` by `sh make-images.sh` (headless Chromium, which the box has). Commit the PNGs after changing the card.
- `404.html`: what Pages answers, with status 404, for any path it does not have. Without it Pages answers every unknown path
  with `index.html` and status 200, and search engines see copies of the home page.
- `robots.txt`, `sitemap.xml` (the one URL, `https://swarmbox.dev/`), and the JSON-LD block in `index.html`'s `<head>`
  (`WebSite` and `SoftwareApplication`). A new page goes into `sitemap.xml`.
- `_headers`: `X-Robots-Tag: noindex` on the folder's own notes, scripts and the card's source, which Pages serves too.

The pixel sprites are copied from the box (`container/addons/*/agent/icon.svg`, `app/icons.js`). The Studio and phone are drawn in HTML,
not screenshots, so they stay sharp and match the theme.

## Deploy

Cloudflare Pages (project `swarmbox`) serves this folder through its Git integration: no token lives in the repository or in
GitHub. There is no build step (root `site`, output `.`), and only commits that change `site/` start a deployment.

- **`https://swarmbox.dev` follows the branch `site`**, not `main`, so the website does not announce what the installer
  (`releases/latest`) does not have yet. `box/dev/release.sh` moves `site` to each release tag.
- **Publish between releases** (a fix that cannot wait): `git push origin main:site`.
- **Preview**: every other branch gets `https://<branch>.swarmbox-ymw.pages.dev`, so `https://main.swarmbox-ymw.pages.dev` is the
  site of the next release, and a pull request that changes `site/` gets a link in a comment.
- **Roll back**: pick an earlier deployment in the Pages dashboard (it stays until the next deployment of `site`), or push an
  older commit to `site`.
- `www.swarmbox.dev` answers 301 to `swarmbox.dev` (a redirect rule of the zone).
- `swarmbox-ymw.pages.dev` (the project's production alias) answers 301 to `swarmbox.dev`, path and query kept: an account
  Bulk Redirect (list `pages_dev_to_swarmbox_dev`). Branch previews (`<branch>.swarmbox-ymw.pages.dev`) are not redirected.
- Visits are counted by Cloudflare Web Analytics (no cookies, no banner), turned on with automatic setup for the zone
  `swarmbox.dev`: Cloudflare injects the beacon at serve time, so it is not written in `index.html`.
- `_redirects`: `swarmbox.dev/install.sh` answers 302 to `releases/latest/download/install.sh`, so the short install command always
  gets the latest release's installer.

## Notes

- Respects `prefers-reduced-motion`: everything shows at once, with no animation.
- Every text color meets WCAG AA (4.5:1) on the backgrounds it sits on; `--text-dim` is the Studio's `#8f92a5`.
