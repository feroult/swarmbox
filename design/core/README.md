# Core refactor: target architecture

Status: **built** on the branch `refactor/core` (2026-12-29); it goes to `main` as one major release. What holds is described as it is in
`box/docs`, from [core.md](../../box/docs/core.md) on. This folder keeps how it was decided and proved:

- [arquitetura.html](arquitetura.html) (in Portuguese, open it in a browser): the architecture before, the target, who talks to whom and by which
  protocol, events, sleep and resume, commands, settings, the order of work, how it is tested.
- [PLAN.md](PLAN.md): the order of work, and what is done.
- [DECISIONS.md](DECISIONS.md): each decision taken on the way, with the alternatives and the reason.
- [PROOFS.md](PROOFS.md): what was run, on what, and what came out.
- [DELIVERY.md](DELIVERY.md): each step, planned and implemented, with its commits and its proof; what is out, or fragile.

In short: `swarmbox-core` owns what belongs to the box and serves `box-v1`; a bots service serves `bots-v1`, and the Sysop is the bot that comes with
the box; a gateway has the only port. The Web Studio, the app, the command, the cockpit and T3 Code are clients of those APIs, and none has a private
way in. HTTP to ask, WebSocket to listen, a numbered journal on disk behind the events. No compatibility with what was before: a new box starts from
zero.
