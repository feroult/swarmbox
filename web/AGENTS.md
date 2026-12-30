# The Web Studio: agent notes

The rules of the repository root (`../AGENTS.md`, never touch a live box) apply here too. This folder is the web client of the box, as `../mobile/` is the phone's: it goes in the image
of the box, and what it does is in `../box/docs/web-terminal.md`.

- It is a client: it imports nothing outside this folder and asks the box only by its APIs (`../contracts/`). `box/tests/fast/test_guard_blocks.py` checks the imports.
- No server and no build step in a checkout: `build.mjs` makes the folder of finished files that the image carries, and the gateway (`../box/container/gateway/`) gives them.
- The main page is `index.html` with `app.js` and `app/`; the other pages are an `.html` with its `.js` beside it; `viewer/` is the file viewer. What is new at this level goes in the pages as it
  is, unless `NOT_PAGES` of `build.mjs` names it.
- Every word a person reads is in `app/i18n/`, in both languages.
- `tests/fast/` has the tests of the pages (`.py` unittest and native `node:test` `.mjs` files), in Node over small fakes or over the real blocks of the box. They share the runner, `clean_env` isolation and helpers of the box: `cd ../box && sh tests/run.sh --area web`, one file via `cd ../box && sh tests/run.sh --only web/fast/<file>`, or directly (`python3 tests/fast/test_ui_i18n.py` / `node --test tests/fast/test_bots_panel.mjs`).
- The tests with a real browser or a whole box stay in the box: `../box/tests/slow/test_studio_*.py` (`sh dev/test-slow.sh`) and `../box/tests/e2e/studio.sh`.
- A path in a comment is from here (`tests/fast/...`, `app/...`) or from the root of the repository (`box/docs/...`, `web/app/...`).
