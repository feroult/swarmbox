# Core refactor: target architecture

Status: **proposed, not built** (2026-12-28). This folder lives on the branch `refactor/core`; `box/docs` describes the box as it
is today, so what holds moves there, rewritten in English as a design record, when the code lands.

- [arquitetura.html](arquitetura.html) (in Portuguese, open it in a browser): the architecture today, the target, who talks to
  whom and by which protocol, events, sleep and resume, commands, settings, the order of work, what is still to be proved, how it is tested.

In short:

- `swarmbox-core`, a new process, owns what belongs to the box and serves `box-v1`. A bots service serves `bots-v1`; the Sysop is
  the bot that comes with the box, and a person may add others later.
- Web Studio, the new mobile app, the CLI, the cockpit and T3 Code are clients of those APIs. None has a private way in.
- HTTP to ask, WebSocket to listen, a numbered journal on disk behind the events. The bus goes away.
- No compatibility with what exists: a new box starts from zero, in one major release at the end.

The contract begins in [contracts/box-v1](../../contracts/box-v1/README.md), a draft: events, sessions, conversations. Two doubts were
measured in throwaway branches that never merge (`poc/core-terminal`, `poc/core-sysop-model`); the results are in the page.

Next: a minimal `swarmbox-core` that serves that draft.
