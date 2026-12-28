# One Claude Code session, and the Sysop, in the Web Studio and in T3 Code

PoC, 2026-12-27. Question: how good can it get when the same session, with a single agent process (the terminal's), is open in the
SwarmBox Web Studio and in T3 Code at once?

**Answer: good enough to use, both ways, with no change to T3.** A message typed in the Studio shows in T3 about 0.5 s later and its
answer grows there as it is written; a message typed in T3 is in the terminal in about 0.4 s. Two things keep it from looking native: T3
labels what was typed in the Studio as sent by an "Agent", and part of our side reads the terminal's screen.

**What was not tested:** a real model. Claude Code was the real program, with a scripted model behind it (`fake/fake-model.mjs`), because
the test box has no login yet. Nor a real phone: only a phone-sized browser window.

## Grades

| Experience | Grade | What was seen | What stops it from rising |
|---|---|---|---|
| Find | acceptable | A tab shows in T3 with its name and project, no manual step, but only at its first message | T3: its commands create a thread only with a message. The name is the one the tab had then; no rename command was found |
| Open | acceptable | Text, tool rows and T3's own diff view ([4](evidence/4-diff.png)). An older tab enters with its last 20 messages, about 0.65 s each | T3: imported messages are "Agent" pills too, and all carry the time of the import |
| Write from T3 | **native** | In the terminal's transcript 0.33 to 0.44 s after T3 sent it, no echo ([2](evidence/2-t3-to-studio.png)). Multi-line text and pictures work | hc: over an unsent draft it takes 3 to 6 s (see "The 3 seconds") |
| **Write from the Studio** | acceptable | In T3 508, 522, 555 and 813 ms after Enter, then the answer grows ([1](evidence/1-studio-to-t3.png)) | T3: the message is a one-line pill, "Agent …", not the person's bubble |
| State | **native** | Working, Done and "Input" follow the terminal ([3](evidence/3-question.png)) | One background command was seen; subagents were not |
| Answer | acceptable | Questions and command approvals, same options, answered on either side ([3](evidence/3-question.png), [6](evidence/6-approval.png)) | Ours: the dialog is read from the screen; several questions, multiple choice and free text are not handled. T3: it cannot be the approval card |
| Stop | **native** | T3's Stop interrupts the tab; the tab stays open | |
| Change screen | acceptable | Phone-sized T3 joined the thread with the answer half written ([5](evidence/5-phone.png)) | Same pill; a real phone is still to be tried |

## Observed

- **Echo:** none in the final code. Pictures sent from T3 did echo, until the bridge learned that Claude Code turns the path into `[Image #1]`.
- **Rhythm:** Claude Code writes each text block to its transcript only when the block is complete: a 10 s answer arrived as one block at the
  end. The words that grow in T3 are read from the screen every 0.35 s, without bold or headings, and are replaced by the real text.
- **Dialogs:** answered in T3, the terminal goes on. Answered in the terminal, T3's form closes with the same answer; ACP gave no way to
  withdraw it, so the bridge answers it with `t3 thread send`. A dialog with no numbered options is offered as Enter or Esc (not tested live).
- **T3 approves by itself:** an ACP permission request in a "Full access" thread was accepted with no question. The bridge uses a form instead.
- **Interruption:** Esc in the Studio ends the turn in T3 as well.
- **Both at once, T3 writes while the agent works:** the message waits in Claude Code's own queue and nothing is interrupted. T3 still labels
  the first half "Superseded attempt, cut off by a steer" ([7](evidence/7-both-at-once.png)).
- **A message queued in T3 behind a long turn** was forgotten after 20 s and would have been typed twice. Fixed; run on the Sysop's bridge, same fix in the tabs'.
- **A background command that ended** showed in T3 as "Background task: … completed", with the answer it caused.
- **Both at once, unsent text in the Studio:** it is stashed, the T3 message goes, the text comes back.
- **`/clear`:** from either side, same thread and same tab. Claude Code starts a new transcript; T3 keeps the older messages on the page.
- **Tab closed:** the thread moves to "Settled". **Thread started in T3:** opens a tab, and works both ways.
- **T3 restarted in the middle of an answer:** the terminal did not stop; T3 shows a "server shut down" line, then the rest of the answer.
  A message typed while T3 was down arrived when it was back.
- **T3 ends an idle adapter:** 2 min after the last turn (measured 2:00). The next message from the Studio wakes it, in T3 after 0.6 s; the tab never noticed.

### The 3 seconds

`swarmbox-tabs send` takes about 3 s to press Enter, for any caller. Measured: `hc` treats text that arrived by attach with no Enter as a
person's unfinished draft. `hc keys` then waits until 3 s after the last key (3008 ms right after, 2007 ms one second later), and `hc send`
waits for the draft to go (still waiting at 15 s). On a clean input box `hc send` takes 0.2 s. This is worth a look in the product, apart from T3.

## Deduced from T3's code, not run

- With ACP v1, or v2 without a prompt, the user's message from outside cannot be shown: T3 drops it. That is why the bridge sends the
  terminal's messages through T3's own command. (Seen running: v1 ignores everything outside a prompt; v2 shows the answer without the question.)
- The "Agent" look comes from how the message was created (`createdBy: agent`), which the command does not let us choose.

## The Sysop in T3

A second bridge (`bridge/sysop.mjs`) shows the box's Sysop as a T3 project, "Sysop", with one thread per Sysop session. **It starts, configures
and logs in nothing:** in a real box the Sysop already runs and is already connected, and the bridge only uses its command (`goal`, `stop`,
`approve`, `veto`, `answer`) and reads the files it already writes. It is a sturdier bridge than the tabs': no screen is read.

| Experience | Grade | What was seen |
|---|---|---|
| Write from T3 | **native** | A goal of that session; the command takes 0.11 to 0.13 s |
| Write from the Studio's Sysop panel | acceptable | In T3 676 ms after Enter; the reply grows, formatted, beside the Studio's ([8](evidence/8-sysop-studio-to-t3.png)). Same "Agent" pill |
| Steps | **native** | Looks like any agent of T3: tool rows, each opening on its whole result, the thinking, and the real agent's name, "Claude Code (sonnet)" ([10](evidence/10-sysop-as-agent.png), [11](evidence/11-sysop-steps.png)). In the picture the thinking is listed after its tool; the order was changed afterwards and not looked at again |
| Questions | **native** | Same options on both sides, answered from either ([9](evidence/9-sysop-question.png)). In T3 there is no free answer beside the options |
| Approvals | acceptable | Allowed and refused from either side. A form, not T3's approval card |
| Countdown | acceptable | Send now, cancel, or let it run out. The default is 4 s in all: hard to use on a phone |
| Redirect a running goal | **native** | A T3 message during a goal reaches that goal, as in the Studio |
| Stop | **native** | Ends that goal only |

Also seen: `/clear` in T3 clears that session's conversation, also with another session at work; a thread started in a project opens a new
Sysop session with that folder as its scope; a T3 restart in the middle of a goal, which went on and arrived whole; a schedule's run shows only
when it has something to say. A goal the Sysop gave to an agent tab showed in that tab's thread too, where the "Agent" pill is right.

**Limits**
- A message typed in the Studio during a goal shows in T3 only when that goal ends: T3 holds it for the next turn.
- On SwarmBox's phone app a high risk needs a second confirmation (step-up). In T3 it is one click.
- The Sysop takes text only: a picture sent from T3 is dropped, with a line that says so (this line was not run).
- The scripted model was the brain here too. The real Claude Code preset ran, under the Sysop's own sandbox, with no login.

### One operator, two windows

The owner's requirement: in T3 the Sysop is a normal agent (Claude Code, or Antigravity when that is its brain), and whatever is typed in one
place shows in the other. Three ways to get there:

| | Same conversation | Look in T3 | Cost |
|---|---|---|---|
| **The Sysop runs in the box, T3 is a window on it** (this PoC) | yes | an agent's; Studio messages carry the "Agent" pill | the bridge |
| T3 runs its own Claude Code with the Sysop's tools | **no** | fully native | small, but two memories; Antigravity needs T3's own install and login |
| T3 runs the Sysop, the Studio is a window on T3 | yes | fully native, but the Studio's messages have the same pill | the Studio's Sysop, voice, the phone and the schedules would depend on T3 being up |

The first keeps the Studio as it is and fits a flag: off, no T3 and no bridge run and nothing changes; on, both start. It also covers
Antigravity with the box's login: the bridge reads the Sysop's neutral events. Its thinking and whole results need its own output format
read too (deduced; Antigravity was not run).

**What the product could change to help:** publish thinking and whole tool results in `events.jsonl`, so the bridge would not read
`stream.jsonl` (one agent's format); accept a source of its own (`t3`) for these goals. Neither is needed for the PoC.

### An agent T3 starts by itself

Tried with T3's own Claude Code in the test box (scripted model), with no bridge:

- **Seen from the box:** it is started through SwarmBox's own `claude` shim, and its transcript is in the usual folder with `entrypoint: t3-code`.
- **It is no tab:** it runs with no terminal, and T3 holds its input and output. `swarmbox-tabs list` does not show it.
- **Written from the box:** `t3 thread send` reached it and it answered. T3 adds a line the agent reads: "this message came through T3 Code's
  tools, not from the user typing in this chat". So a real model may trust the Studio's messages less. Our bridge removes that line.

So the Studio could show it as a conversation (the Sysop panel's kind of view), not as a terminal. To make it a tab, T3 must let go of it first
and the box resume it there: a handover, never both at once (not tried).

### The disguise: T3's own Claude Code is a tab of the box

The owner's idea: SwarmBox owns the `claude` command, so let T3 believe it starts its own agent and open ours. `bridge/claude-shim.mjs` does
it (a spike). T3's native Claude provider runs it as `claude`; it opens a normal tab with the box's own command and answers T3 in the CLI's
stream-json, which is almost what Claude Code writes to its transcript. No headless `claude` was running: only the tabs' ones.

**Seen working** ([12](evidence/12-disguise.png)): the tab is born from T3 and is like any other in the Studio; writing from both sides; tool
rows; T3's own question card, answered in T3; Stop; T3 letting go and coming back to the same tab.

**Better than the ACP bridge:** T3's own look for Claude, its own question card, and T3 gives the thread's id, so nothing is guessed.

**Not better:** a Studio message still needs `t3 thread send`, so the "Agent" pill stays. Sent as the CLI's own replay, T3 showed the answer
under "Background activity updated" and dropped the message.

**Missing in the spike:** the answer arrives whole, it does not grow; the model and the permission mode chosen in T3 do not reach the tab; a
question answered in the terminal leaves T3's card open; T3's own tools are not given to the agent; a Studio message sent while T3 has
let go waits for nobody (the ACP bridge handles it); a tab born in the Studio does not get such a thread yet; approvals were not tried.

**Risk:** this protocol belongs to the Agent SDK and is undocumented for this use. It was read from a recording, so a release of T3 or of
Claude Code can break it. Both versions would have to be pinned or tested together.

## In a box somebody uses every day

The bridges need nothing from the person: the agents, the Sysop and their logins are the box's. What is new is T3's server beside the Studio.
**Open point: how T3's own app reaches it.** This PoC's address has the Cloudflare login in front, which a browser passes. T3's app pairs with an
address and a code, and its remote-access guide describes no way to pass another login first, so it would probably be refused there (deduced,
not tried). The ways that guide gives are T3 Connect (T3's account, left out of this PoC), Tailscale and the local network; a public address
guarded by T3's pairing alone is another, and then that code is the only lock on a box where agents run without asking. This is a decision for the owner.

## The ceiling

1. **Today, with an adapter of ours only:** the table above.
2. **With more work of ours:** Answer can become native in behaviour (several questions, multiple choice, free text), and hooks could replace
   part of the screen reading. Find, Open and Write from the Studio stay "acceptable".
3. **If T3 changed:**
   - a user message from the agent outside a prompt (ACP v2 `user_message`), or an author option in `t3 thread send`: Write from the Studio
     and Change screen become native;
   - creating a thread without a message, history with its own times, and renaming: Find and Open become native;
   - withdrawing a form: removes our workaround.

## Recommendation

**Go on with the shared session**, first as an experiment outside the product. The daily path works and the main defect is a label. Ask T3
for the first change above before investing more. Two risks to accept: the bridge follows what Claude Code draws on the screen, so a release
of it can break drafts and dialogs; and T3's ACP v2 support is a preview in a nightly. Remote control only (T3 writes, never mirrors) would
remove little of that code.

**Start with the Sysop:** it is the smaller and sturdier half, and one thread that commands every tab suits a phone better than one per tab.
Whoever opens T3 has full access to the box, the same as in the Studio.

Before deciding, use it with a real model: long answers, long tool runs, subagents and real approvals were not seen.

## Run it again

Versions: T3 Code `0.1.19-nightly.20261227.6885`, Claude Code 2.1.358, hc 0.1.21, Node 24.22.3, SwarmBox a743bc82.

```sh
(cd box && sh dev/dev-build.sh --tag swarmbox-test-img-t3poc)
sh poc/t3-session/scripts/box.sh up          # no credentials are passed in; prints the workspace and the Studio's port
# copy bridge/, fake/ and scripts/ to ~/poc of the box; there, npm install t3@0.1.19-nightly.20261227.6885 in ~/poc/t3,
# and scripts/t3-settings.json as ~/poc/t3home/userdata/settings.json. Then, inside the box:
sh ~/poc/scripts/bridge.sh                   # the two bridges first: T3 looks for its provider when it starts
sh ~/poc/scripts/t3-serve.sh                 # T3 on 127.0.0.1:3773; scripts/relay.mjs brings it to a port outside
sh ~/poc/scripts/pair.sh https://<T3 address> # a link for one device, 15 minutes; it is a password
sh poc/t3-session/scripts/box.sh down        # remove the box and its workspace
```

`scripts/ui.mjs` drives the browser and `scripts/record.mjs` makes the side-by-side sheets. The bridges are `bridge/bridge.mjs` (tabs) and `bridge/sysop.mjs`.

The Sysop in the test box: `swarmbox-addon install sysop`, then `sh ~/poc/scripts/sysop-brain.sh scripted` (no login) or `real` (then Connect, in the
Studio's Sysop panel). A real box needs neither.
