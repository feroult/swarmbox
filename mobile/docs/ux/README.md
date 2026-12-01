# SwarmBox native app: UX concept

A concept, not a plan of record: how a native Flutter app for SwarmBox would feel, with the sysop at its centre. The web mobile
version of the Web Studio stays; this app is a second client of the same box. The screens are drawn in [../design/](../design/);
architecture and technology are in [../architecture/](../architecture/) and [../implementation/](../implementation/).

## 1. The idea in one paragraph

**The sysop is the app.** You open it and you are talking to the operator of your box: you say or type what you want, it does it
through the tabs, and you watch, steer, approve or stop. The agents (Claude Code, Codex, Antigravity, OpenCode) and the shells are
not screens you navigate between; they are **items** in the sysop's world: tiles above the conversation, rows in the sessions list.
A **tap** opens an agent's **Lens** to understand what is happening, a **press and hold** offers quick actions, the first of
them pointing the sysop at it ("this one"). What you ask about an agent still goes through the sysop and the host's risk rules; answering an agent's own
dialog is the one thing that is always yours.

## 2. Principles

1. **One centre.** Home is the conversation with the sysop. Every other screen is one step away and comes back to it.
2. **Voice first, text always.** Speak is the strongest control wherever you talk to the sysop; the text field is beside it.
3. **Point, then speak.** Pointing at an agent (a press and hold, "Point the sysop at it") makes it the target of what you say
   next; inside its Lens the target is that agent already. No menu to name a tab.
4. **Understand before acting.** The Lens opens with the sysop's explanation, then the raw truth (the live screen).
5. **The same names as the Studio.** Tab titles are the sysop's (at most 18 characters, by subject), states are the Studio's words
   (`working 83%`, `blocked`, `done`, `idle`), repos carry the same signals (context, `↑2` to push, `● 3` uncommitted, `⑂ 3`
   worktrees).
6. **Saying no is cheap.** Cancel and Stop are one tap, work from the lock screen and never need biometrics.
7. **Nothing hidden.** What the sysop did, will do and keeps is in Activity; a notification is never the only place a fact lives.
8. **Minimal.** One surface level, hairlines only where they separate, colour only for state and risk, no glows or gradients.

## 3. The screens, as one story

The design ([../design/index.html](../design/index.html)) reads left to right, 01 → 10, in Catppuccin Mocha or Latte:

| # | Screen | What happens |
|---|---|---|
| 01 | Connect | Pair the phone with a box: scan the pairing code or paste the address; the boxes already known, with their state. |
| 02 | Voice | Hold Speak. The pointed agent is the target; your words show as you say them; release to send, ← discard, → hands-free. |
| 03 | The sysop asks | The sysop's `ask`: the question, one row per option (the shells, with tab and state), or an answer in your words. |
| 04 | Sysop (home) | The agents' tiles, your goal, the sysop's actions, and one action held for approval: `Allow in shop-api?`. |
| 05 | Sessions | From "all": the Studio's model. Repo groups (context, commits to push, worktrees, `+`), agents in three lines (title, message, branch · context · tab), pending worktrees with `merge`, shells, parked sessions with `wake`. |
| 06 | Agent Lens | A tap on an agent: state and facts, the sysop's reading, then the screen as the main surface with what you type right under it (a line to run, the keys), what the sysop did here. |
| 07 | Blocked | An agent's own permission dialog as three plain options; the sysop explains the risk but never answers. |
| 08 | Notifications | The lock screen: the live goal (Steer, Stop), an approval (Cancel, Allow…), an agent that waits, a goal done. |
| 09 | Activity | Needs you (the held action with Allow and Cancel, the open question, the agents that wait, are blocked or failed), the goals of the day, the sysop's state and autonomy; automations and notes later. |
| 10 | Settings | This box (name, address, Connection), Appearance (Mocha or Latte), the sysop's autonomy and what it means, this device (its name, Forget this box), About (versions). |

## 4. Navigation and gestures

```
 01 Connect ──▶ 04 SYSOP (home) ──"all"──▶ 05 Sessions
                  │   ▲    │                   │ tap
          hold    │   │    │ bell              ▼
          Speak   ▼   │    ▼               06 Lens ──▶ 07 Blocked (when its agent waits)
              02 Voice │  09 Activity
                       │
     03 asks / approval: inline, in the conversation      08 Notifications deep-link to 03, 04, 06, 07
     10 Settings: the gear in 04's head, and Activity's sysop line
```

There is no tab bar: it would make the sysop one destination among others. Back always returns towards the sysop.

| Gesture | On an agent (a tile, a Sessions row, a sysop line about it) | Elsewhere |
|---|---|---|
| Tap | Open its Lens | Buttons, rows |
| Press and hold | Quick actions: **Point the sysop at it** (it becomes the target chip in the capsule; "Stop pointing at it" when it is), Open its Lens; later rename, merge, close (high risk) | On Speak: talk |
| Swipe | – | Back to the sysop; on Speak, ← discard and → hands-free |

Why a tap opens (changed on 2026-11-30, after the owner tried the first build): a tap that only drew an outline read as broken,
and the double tap that opened was not found. Opening is what a tap means everywhere else; pointing is rarer than it seemed,
because inside a Lens the dock already asks about that agent, and the live goal's target is pointed at by itself. So pointing
moved to the press and hold, first in its menu. Screen readers: activating an agent opens it (the hint says "Open"), and
"Point at" is a named action.

### Identity

The SwarmBox cube of swarmbox.dev is the app's mark: a swarm of square pixels assembles it on Connect (01) and while a box is
being reached, as the site's hero does; a finger pushes the pixels away and they come back; it rests after a few seconds,
and under reduced motion it is the cube, still. A small cube (`SbCubeMark`) opens 04's head, before the box's name, which
is the title (the sysop stays the voice of the conversation: its sprite and "Sysop" on its turns). The cube's colours are
the brand's (`SbBrand`), the same in both themes, and nothing else uses them.

## 5. Flows

**A goal by voice.** Hold Speak anywhere (home, Sessions, Lens). The target chip carries over. Release: your bubble appears with
`voice · <tab>`, and the sysop's actions follow under it, one line each, live. The voice service's outcomes are inline states, never
dialogs: nothing heard (not sent), nobody is listening (the sysop is not running), busy (queued).

**A goal by text.** The same capsule, the same bubble, the same actions; only the label differs.

**Steering.** While a goal runs, what you say or type reaches it at its next step ("no, the other shell"). Stop (the red square
beside Speak, the lock-screen Live Activity) ends the turn at once.

**Supervision.** The host rates each action and the autonomy level sets its cost. One visual form per cost:

| Cost | Form | You |
|---|---|---|
| At once | A line in the sysop's actions | nothing |
| Countdown | The same line with its seconds and Cancel | nothing, or Cancel |
| Approval | The decision block in the conversation: the question, the exact text, one line of why, Allow and Cancel; a time-sensitive notification when away | Allow (Face ID for high, optional) or Cancel; refused by itself at the end of the time |
| Blocked | A line, "refused: …" | nothing: it is not a question for you |

**The sysop asks.** The same decision block with options and a free answer. Leaving it does not answer it; it stays in Needs you
and in the notification. Without an answer in time, the goal goes on without you and says so.

**An agent waits.** When an agent shows its own dialog (state `blocked`), its tile and row turn amber, Needs you counts it, and
after a short grace period a notification says so. The Lens shows the dialog as plain options with the sysop's reading above; your
tap goes to the tab as your own key and is logged as yours.

**Automations.** Created in words ("check agy every 10 minutes and resume it when the quota is back"). Their runs show as the
sysop's own lines, never as your words; Activity lists them with pause and cancel.

## 6. States

| State | Comes from | Shows as |
|---|---|---|
| working | the agent's reported state | pink dot (Mocha's accent-bright), breathing; the percentage when reported; its message |
| blocked | reported state, or a dialog on the screen | amber dot and amber message; a notification after a grace period |
| idle | reported state | dim dot |
| done | reported state | green dot; a quiet notification if a goal of yours waited for it |
| allow? | the sysop holds an action | peach in the sysop's header and in Needs you |
| parked | a saved session without a tab | faded sprite, `wake` |
| pending worktree | a repo's worktree without a tab | branch icon, `→ main · 2 commits`, `merge` |
| pointed | your press and hold, "Point the sysop at it" | a 1 pt mauve outline; the target chip in the capsule |

Context, as the Studio shows it: the repo's context (book, its age, `writing`, or amber when it failed), and per session whether it
started with it (green book) or without (amber, `no context`).

## 7. Notifications

| Kind | Source | Presentation | Actions |
|---|---|---|---|
| Live goal | a goal running while the app is in the background | Live Activity / ongoing notification: step, progress | Steer, Stop |
| Approval | the host holds an action | time-sensitive | Cancel (works locked), Allow… (unlock, Face ID) |
| Question | the sysop's `ask` | time-sensitive | opens the question; up to 3 options as actions |
| Blocked | an agent's dialog past a grace period | normal | opens its Lens |
| Notify | the sysop's `notify` (`info` silent, `warn`, `urgent` through Focus) | normal | opens home at that line |
| Done | a goal of yours ended while you were away | quiet, grouped | opens home |

Never the contents of a screen in a notification: tab titles and commands only.

## 8. Themes and accessibility

- Catppuccin, the Studio's default: Mocha for dark (the Studio's values as they are), Latte for light. The terminal stays Mocha.
  The Studio's other themes can follow as token sets.
- A state is never colour alone: it always has its word.
- Reduced motion stops the breathing dot and the voice wave; the words remain.
- Speak, Stop, Allow and Cancel sit in the bottom third, for one hand.

## 9. Web mobile and native app

The web mobile Studio stays the zero-install way in. What only the native app adds: approvals and the live goal on the lock screen,
push when no page is open, Face ID on Allow, hold-to-talk from anywhere, haptics, several boxes. The vocabulary (goal, sessions,
Lens, allow?, blocked) stays the same in both.

## 10. Open questions for the architecture and technology work

What the experience assumes that the box does not do today:

1. **Push**: approvals and the live goal on the lock screen need a way to reach the phone with no client connected, and an
   authenticated Cancel without opening the app.
2. **The sysop's reading in the Lens**: an explanation on demand, read-only, that must not queue behind a long goal.
3. **The target of a goal**: "point, then speak" needs a goal to carry an explicit tab.
4. **Answering an agent's dialog**: a user (not sysop) input path to a tab, with the dialog's options known per agent.
5. **Pairing**: the code on the box (`swarmbox url --pair` in the design is a proposal) and a way to confirm a new phone.
6. **Words while you speak**: the voice screen shows them live, which needs speech recognition on the phone or a streaming one on
   the box; today the box's Whisper answers once, at the end.
7. **Offline**: what home shows when the box is unreachable (the last state, with its age), and held approvals across a reconnect.
