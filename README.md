# Chat mode and T3 Code: proposed design

Status: **proposed, not built** (2026-12-27). Written after two PoCs on SwarmBox a743bc82. This branch holds only these pages; `box/docs` on
`main` describes the box as it is, so they move there, rewritten as design records, when the code lands.

1. **[chat-mode.md](chat-mode.md)**, first: agents run as programs behind one engine, with one chat for all of them. The terminal stays.
2. **[t3-integration.md](t3-integration.md)**, second: T3 Code as another window on that engine, behind a flag.

The code, tests, recordings and screenshots of the PoCs are on the branch
[`poc/chat-mode`](https://github.com/feroult/swarmbox/tree/poc/chat-mode/poc) (`program-mode/` and `t3-session/`). It is a reference, not a base
to build on: it will be deleted, and these pages carry what must outlive it.

**How to read a claim.** *Seen*: it ran in a test box, with the real agent binaries and a **scripted model**. *Deduced*: from code or
documentation, not run. *Proposed*: a design choice nobody has built. No PoC ran a real model or a real phone.

**Order set by the owner:** the chat refactor first, then T3. The rest is a recommendation until the owner says otherwise; the open choices are
listed at the end of each page.
