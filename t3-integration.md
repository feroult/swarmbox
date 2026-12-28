# T3 Code as a window on the box

Status: proposed, not built. It comes after [chat mode](chat-mode.md). See [README.md](README.md) for what *seen*, *deduced* and *proposed* mean.

## Goal

The owner's requirements:

- the same agents in the Studio and in T3: one created on either side appears on the other, and what is typed on one shows on the other;
- the Sysop is one operator, and in T3 it looks like any other agent;
- a **flag**: off, nothing runs and nothing changes; on, T3 and the bridge start;
- easy for people who use the open source version, T3's native app included if possible.

**Not goals:** a fork or patch of T3, speaking the protocol of T3's own server, or moving the Studio, the Sysop or voice onto T3.

## What the PoC showed

T3 Code `0.1.19-nightly.20261227.6885`, unmodified, with Claude Code in a normal terminal tab. Good enough to use, both ways:

| | Seen |
|---|---|
| Studio → T3 | the message shows in 0.5 to 0.8 s, then the answer grows |
| T3 → terminal | 0.33 to 0.44 s, no echo; multi-line text and pictures work |
| State, Stop, questions, approvals | follow on both sides; answered from either |
| T3 or the bridge restarted in an answer | the agent goes on; T3 gets the rest |
| Sysop | one T3 thread per Sysop session, with steps, thinking, questions, approvals, countdown, redirect and Stop |

Most weak points came from **reading a terminal**: words read from the screen without formatting, dialogs parsed, 3 s to send over a draft. The
chat engine removes that whole class.

### Two ways in, both tried

**A. A provider of ours, by ACP.** T3 talks to our bridge with the Agent Client Protocol v2 (a preview in a T3 nightly). It works for any agent and
for the Sysop.

**B. T3's own Claude provider, pointed at our command.** T3 lets the person choose the `claude` program. Ours opens a normal agent of the box
and answers T3 in Claude Code's stream-json. T3 keeps its own look and its own question card, and gives the thread's id, so nothing is guessed. For
Claude Code only, and it follows a protocol that is typed but not promised.

### T3's limits, whatever we do

- **A message typed outside T3 is labelled "Agent"**, a one-line pill, not the person's bubble. It enters by `t3 thread send`, which has no author
  option. With ACP v1, or v2 with no prompt running, T3 drops the message.
- Its commands create a thread only with a first message; imported messages carry the time of the import; no rename command was found.
- A form cannot be withdrawn by ACP: when it is answered elsewhere, the bridge answers it with `t3 thread send`.
- In a "Full access" thread T3 accepts an ACP permission request **without asking**. Use a form (elicitation) for a real question.
- T3 ends an idle adapter 2 minutes after its last turn, and wakes it with the next message. The agent must not live inside the adapter.
- A message sent during a turn is labelled "Superseded attempt, cut off by a steer" even when nothing was cut.
- `t3 thread send` to an agent T3 started by itself adds a line saying the message is not from the user, so a model may trust it less.

## Design on the chat engine

*Proposed; none of it was run.* T3 becomes one more window of the engine, with no reading of screens or transcripts.

```
T3 server -- ACP v2 --> bridge --> engine --> holder --> agent
T3 server -- `claude` stream-json --> shim --^
```

- **One bridge, two faces.** Start with **A**, which covers every agent and the Sysop with one piece. The engine's format is close to ACP's, so
  the bridge is mostly a translation. Try **B** next, for Claude Code only: the engine already holds that agent's own messages, so the shim can pass
  them on almost as they are. Keep B only if its look is worth a second path.
- **The agent belongs to the engine.** T3 closing, restarting or ending its adapter never stops an agent. A thread created in T3 calls the engine's
  "new", so it is a normal agent in the Studio, worktree guard included.
- **One map** of T3 thread to conversation, kept by the bridge, in both directions.
- **A message goes in once.** The bridge remembers what it sent to each side, by id and not by text, so there is no echo.
- With B, T3 sends its own control requests: give them ids of their own beside the engine's, and let the first answer to an ask win.
- **The Sysop** stays in the box. The bridge uses its command and the files it writes, as the PoC did; it neither starts nor configures it. T3 must not run
  a second Sysop: that is two memories.

| Limit of the PoC | With the engine (*deduced*) |
|---|---|
| Growing words without formatting | the real text, as it is written |
| B: the answer arrives whole; model and permissions of T3 do not reach the agent | both pass through the engine |
| Several questions, multiple choice, own words | already in the engine's asks |
| Answered in the Studio, T3's card stays open (B) | the engine knows; T3 may still lack a way to close it |
| Only Claude Code | every agent with an adapter |
| "Agent" pill | **unchanged**: only T3 can fix it |

An agent that is in its Terminal view is shown as such in T3; opening it there means going back to Chat. No screen reading comes back.

## The flag, and the open source user

- *Proposed:* an addon (`t3`), pinned to a T3 version tested with the bridge, off by default. T3 runs in the box on `127.0.0.1`, with its own `T3CODE_HOME`,
  telemetry and self-update off as in the PoC, and with the person's agents and logins of the box, never copied.
- Whoever opens T3 has the same power as in the Studio: full access to the box. A pairing link is a password: never in a log, screenshot or report.
- **In a browser** it works behind the box's own login (seen).
- **T3's native app is the open point.** It pairs with an address and a code, and its guide describes no way through another login first, so the
  box's Cloudflare login would probably refuse it (*deduced*, not tried). The ways out:

| Way | For | Against |
|---|---|---|
| T3 Connect | the easiest to set up | a T3 account, and a third party in the path |
| Tailscale or the local network | no public address | the person sets it up |
| A public address with T3's pairing only | simple | that code is then the only lock on a box where agents run without asking |

  *Recommended:* start with the browser, document Tailscale or the local network for the app, and leave Connect as the person's own choice.

## To ask of T3

One change is worth the most: **a user message from outside a prompt** (ACP v2 `user_message`), or an author option in `t3 thread send`. After it:
create a thread with no message, history with its own times, rename, and withdraw a form. Nothing was posted; the owner decides when.

## Risks

- T3's ACP v2 is a preview, and its commands may change: pin the version and test the pair before each bump.
- B depends on two vendors at once. A provider that opens the box's agent under Claude's name must also say so in the settings, to confuse nobody.
- The rules for Claude Code plans ([chat-mode.md](chat-mode.md#risks)) reach T3 too.
- T3 and our Chat compete for the same place. Ours is still needed: the phone app, the Sysop and people without T3 use it.

## Order of work

1. Chat mode, up to its step 3 at least.
2. Bridge A on the engine, tabs first, then the Sysop, against the PoC's cases: both directions, both at once, restart of each part, idle adapter.
3. The addon and its flag, browser only.
4. Try B; keep it or drop it. Decide the native app's way in.

## Not tried

A real model, a real phone, T3's native app, T3 Connect, agents other than Claude Code as T3 threads, T3's own tools given to our agent,
approvals through B.
