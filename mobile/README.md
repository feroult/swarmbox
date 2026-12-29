# The SwarmBox app

An app for iPhone and Android that operates a box from a telephone: its agents, its bots and the box itself. It is written with Expo (React Native, TypeScript).

It has no server of its own and no private way into the box. It uses the same APIs as every other client (`contracts/`), through the port of the box
(`box/docs/gateway.md`), which it reaches by the owner's Cloudflare tunnel (`box/docs/cloudflare.md`, "The phone app").

## Use

1. On the machine of the box: `swarmbox remote setup --app`.
2. In the app: type the address of the Web Studio and sign in with your e-mail. The telephone is paired; there is no code to copy.
3. What it may do is in the Web Studio, Settings › Devices, or `swarmbox device`. There it can be let out too.

## Run and build

```sh
cd mobile
npm install
npm run check          # contract types, code types, tests, the bundles of iOS, Android and the web; -- --fast leaves the bundles out
npx expo run:ios       # on a Mac with Xcode; --device for a telephone on the cable
npx expo run:android   # with the Android SDK
```

Two things need an account and are not in the repository: signing an iOS build (an Apple team, chosen in Xcode), and notices. Notices go through Expo's service: `npx eas init`
puts a project id in `app.json`, and the build carries the push credentials of that project. Without it everything else works, and turning notices on says why it cannot.

## How it is made

| Folder | What it has |
|---|---|
| `src/box/` | the box, with no screen and nothing of React Native: the signature, the login, the sockets, the state. It runs in Node, where it is tested against the real gateway, core and Chat engine |
| `src/ui/` | what the screens are made of, the words (English and Portuguese), and what only a telephone can do (`phone.ts`) |
| `app/` | the screens, by address (expo-router) |
| `scripts/types.mjs` | `src/box/contracts.ts` from the schemas of `contracts/`: run it after a change there |
| `tests/` | `*.test.mjs`: part of `npm run check`. `e2e/app.sh`: a whole box in Podman with real agents, driven through the screen |

What holds it together:

- **The box is the truth.** The app shows what the box said last and asks again from the last number it heard. It keeps the last list and the drafts, for a quick start, and no conversation.
- **What is written is never lost or given twice.** A message is shown at once and, when the line fails, sent again as the same request.
- **The box decides what is risky.** When it answers `confirmation_needed`, the app asks for the face, the finger or the code and asks again. The app has no list of its own.
- **Looking does not keep the box awake.** What the app does by itself says so; a touch says that a person is there.
- **The key of the telephone stays in its keychain**, out of every backup.
- **A bot is what its blocks say.** No screen knows which bot it shows.

The web build is for the tests: a browser has no keychain and no face, and `phone.ts` puts something plain in their place. Do not serve it to anybody.
