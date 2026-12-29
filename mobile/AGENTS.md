# The app: agent notes

The rules of the repository root (`../AGENTS.md`, never touch a live box) apply here too. Every command below runs in `mobile/`. `README.md` says how it is made.

- Check: `npm run check -- --fast` after each change, `npm run check` before a commit.
- End to end: `E2E_IMAGE=swarmbox-test-NAME sh tests/e2e/app.sh` (the image: `../box/dev/dev-build.sh`). `KEEP=1` leaves the box up and `E2E_AT` uses it again; `E2E_SHOTS=folder` keeps the screens: look at them.
- `src/box/` takes nothing from React Native and imports with `.ts`: Node runs it as it is.
- `src/box/contracts.ts` is made by `scripts/types.mjs`. A change of the API begins in `../contracts/`.
- Every word a person reads is in `src/ui/words.ts`, in both languages.
- It is a telephone: a finger needs 44 points, there is no hover, and what is chosen comes in a sheet of the system.
