# What was proved, and how to prove it again

Each stage adds its runs here: the command, when, and what it printed.

## 1. The core, with the six real agents (2026-12-29)

A whole box from this branch in nested Podman, the Web Studio off, each agent with its real login, all six at once. The core is restarted once, when all six have a turn
in progress. The driver speaks `box-v1` only, and every answer is checked against the contract.

```
dev/dev-build.sh --tag swarmbox-test-core1
E2E_IMAGE=swarmbox-test-core1 sh tests/e2e/core_agents.sh
```

"sent twice": the agent had just started and dropped the first message; the core said so (`outcome_unknown`) and the driver sent it again, as a person would.

```
== claude
PASS a chat opens with a message and answers (installed, mode default) 1466 ms
PASS who listened holds the same conversation as who asks (12 messages) 883 ms
PASS it asks before it runs a command, once allowed it does (1 asked) 1952 ms
PASS a turn is stopped  1566 ms
PASS a message waits for the end of the turn, another is taken back  4545 ms
PASS the core falls in the middle of a turn: nothing is lost or told twice  43674 ms
PASS the same session in the terminal and back, with its memory  2875 ms
PASS it closes, with an event  4 ms
PASS a terminal of its own: opened, told, closed  2084 ms
ALL PASS
== codex
PASS a chat opens with a message and answers (installed, mode untrusted) 2404 ms
PASS who listened holds the same conversation as who asks (14 messages) 1289 ms
PASS it asks before it runs a command, once allowed it does (1 asked) 2716 ms
PASS a turn is stopped  1559 ms
PASS a message waits for the end of the turn, another is taken back  6974 ms
PASS the core falls in the middle of a turn: nothing is lost or told twice  39207 ms
PASS the same session in the terminal and back, with its memory  4553 ms
PASS it closes, with an event  2 ms
PASS a terminal of its own: opened, told, closed  2491 ms
ALL PASS
== copilot
PASS a chat opens with a message and answers (installed, mode ask) 6357 ms
PASS who listened holds the same conversation as who asks (14 messages) 1910 ms
PASS it asks before it runs a command, once allowed it does (1 asked) 3690 ms
PASS a turn is stopped  1568 ms
PASS a message waits for the end of the turn, another is taken back  15624 ms
PASS the core falls in the middle of a turn: nothing is lost or told twice  24953 ms
PASS the same session in the terminal and back, with its memory (sent twice) 11873 ms
PASS it closes, with an event  798 ms
PASS a terminal of its own: opened, told, closed  6953 ms
ALL PASS
== grok
PASS a chat opens with a message and answers (installed, mode default) 2455 ms
PASS who listened holds the same conversation as who asks (9 messages) 1413 ms
PASS it asks before it runs a command, once allowed it does (1 asked) 2799 ms
PASS a turn is stopped  1569 ms
PASS a message waits for the end of the turn, another is taken back  12789 ms
PASS the core falls in the middle of a turn: nothing is lost or told twice  33099 ms
PASS the same session in the terminal and back, with its memory  3601 ms
PASS it closes, with an event  1087 ms
PASS a terminal of its own: opened, told, closed  2706 ms
ALL PASS
== opencode
PASS a chat opens with a message and answers (installed, mode ask) 3795 ms
PASS who listened holds the same conversation as who asks (15 messages) 1150 ms
PASS it asks before it runs a command, once allowed it does (1 asked) 3519 ms
PASS a turn is stopped  1571 ms
PASS a message waits for the end of the turn, another is taken back  16449 ms
PASS the core falls in the middle of a turn: nothing is lost or told twice  27643 ms
PASS the same session in the terminal and back, with its memory (sent twice) 9060 ms
PASS it closes, with an event  16 ms
PASS a terminal of its own: opened, told, closed (sent twice) 9699 ms
ALL PASS
== agy
PASS a chat opens with a message and answers (installed, mode null) 4741 ms
PASS who listened holds the same conversation as who asks (9 messages) 2673 ms
PASS it asks before it runs a command, once allowed it does (n/a: it has no mode that asks) 0 ms
PASS a turn is stopped  1571 ms
PASS a message waits for the end of the turn, another is taken back  45023 ms
PASS the core falls in the middle of a turn: nothing is lost or told twice  5046 ms
PASS the same session in the terminal and back, with its memory  6589 ms
PASS it closes, with an event  334 ms
PASS a terminal of its own: opened, told, closed  5041 ms
ALL PASS
```

## Stage 2: the bots, with the Sysop on its real model

`E2E_IMAGE=swarmbox-test-core1 sh tests/e2e/bots_sysop.sh`, 2026-12-29: a whole box in nested Podman, the Sysop on Claude Code with the owner's login, driven by
`bots-v1` only (every answer checked against the contract) and by the addresses of the Studio's panel. The step of the killed engine ran apart, on the same box.
It found two faults, both fixed: a new box said that the Sysop was installed, and an ask went on waiting for a moment after it was answered.

```
PASS a new box says it is not installed, and it works once it is  646 ms
PASS it answers, and who listens gets it word by word and holds the same view as who asks (9 pieces) 4060 ms
PASS it asks before it types in a terminal: refused it does not, allowed it does (asked 1) 10861 ms
PASS what it is told to remember is in its memory and outlives the conversation  8220 ms
PASS a routine is made by words, runs, is paused and ends (every 60 s) 63065 ms
PASS a turn is stopped; another waits for its end  14419 ms
PASS the service of the bots is killed in the middle of a turn: the turn goes on, nothing is lost or told twice  11459 ms
PASS the panel of the Web Studio asks and shows it (127.0.0.1:7681) 2342 ms
PASS the engine is killed in the middle of a turn: the turn ends and says why, the engine comes back, and it answers (failed, lost) 5050 ms
```

Slow suite in its container: 22 files, 0 failed (`tests/slow/test_bots_browser.py` drives the panel of the bot over the real services).

## T3 Code, itself, over the box

`E2E_IMAGE=swarmbox-test-core1 sh tests/e2e/t3.sh`, 2026-12-29: a whole box in nested Podman, the addon `t3` installed from the internet as a person would, the
six agents and the Sysop with their real models and the owner's logins, T3's commands, and T3's own page in a headless Chromium through the preview. It found
three faults, all fixed: only the agent of the last thread could be chosen in T3 (it takes the list of one thread as that of all), an answer cut by the fall of the bridge stayed cut, and
an agent installed later was not known.

```
PASS T3 is not there, then it is installed and works with nothing else to do  8448 ms
PASS the link of pair opens T3 through the preview, and is good for one browser (t3.localhost:7681) 1211 ms
PASS claude: a conversation of another client is a thread of T3, with what comes later  9889 ms
PASS codex: a conversation of another client is a thread of T3, with what comes later  11147 ms
PASS grok: a conversation of another client is a thread of T3, with what comes later  11255 ms
PASS opencode: a conversation of another client is a thread of T3, with what comes later  11521 ms
PASS claude: what is written in T3 is said in the same session, once  2152 ms
PASS codex: what is written in T3 is said in the same session, once  1964 ms
PASS agy: a conversation of another client is a thread of T3, with what comes later  13200 ms
PASS grok: what is written in T3 is said in the same session, once  2925 ms
PASS claude: a permission is asked in T3, and its answer there counts (1 asked) 3028 ms
PASS opencode: what is written in T3 is said in the same session, once  3799 ms
PASS copilot: a conversation of another client is a thread of T3, with what comes later  16649 ms
PASS codex: a permission is asked in T3, and its answer there counts (1 asked) 3603 ms
PASS agy: what is written in T3 is said in the same session, once  3935 ms
PASS agy: a permission is asked in T3, and its answer there counts (n/a: it has no mode that asks) 0 ms
PASS agy: a permission answered in the Studio closes in T3 (n/a: it has no mode that asks) 0 ms
PASS claude: a permission answered in the Studio closes in T3  3261 ms
PASS grok: a permission is asked in T3, and its answer there counts (1 asked) 4535 ms
PASS copilot: what is written in T3 is said in the same session, once  3032 ms
PASS codex: a permission answered in the Studio closes in T3  3744 ms
PASS opencode: a permission is asked in T3, and its answer there counts (1 asked) 6495 ms
PASS grok: a permission answered in the Studio closes in T3  3676 ms
PASS agy: a thread begun in T3 is a session of the box  6830 ms
PASS claude: a thread begun in T3 is a session of the box  5689 ms
PASS copilot: a permission is asked in T3, and its answer there counts (1 asked) 5962 ms
PASS codex: a thread begun in T3 is a session of the box  6207 ms
PASS opencode: a permission answered in the Studio closes in T3  5845 ms
PASS grok: a thread begun in T3 is a session of the box  5721 ms
PASS opencode: a thread begun in T3 is a session of the box  5249 ms
PASS copilot: a permission answered in the Studio closes in T3  8604 ms
PASS copilot: a thread begun in T3 is a session of the box  7104 ms
PASS on the page: a person writes, stops, and writes during a turn  11988 ms
PASS on the page: the steps of an agent, the change of a file, and a question with its choices  7351 ms
PASS the Sysop is in T3: what is said to it anywhere is in one thread, and it answers in T3 (Sysop) 4851 ms
PASS the Sysop asks before it acts: approved on the page of T3 (1 asked) 6664 ms
PASS T3 is killed in the middle of a turn: the agent goes on, T3 comes back and has the rest (2 messages in T3) 6118 ms
PASS the bridge is killed in the middle of a turn: the same (2 messages in T3) 7906 ms
PASS the core is started again in the middle of a turn: T3 does not notice  6001 ms
PASS T3 lets go of an agent at rest, and what comes next wakes the same thread  121374 ms
PASS a phone opens it too  3148 ms
PASS the addon is removed: T3 ends, the sessions stay  5865 ms
ALL PASS
```

Fast suite: 265 files, 3569 tests, 0 failed, 29.5 s. Slow suite in its container: 22 files, 171 tests, 0 failed files, 437.4 s (wall 149.5 s, -j 6).
