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
