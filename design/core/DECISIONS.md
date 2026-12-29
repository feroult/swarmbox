# Decisions of taste and design made on the way

Not in the owner's request: each one can be changed. To be shown at the end, with the other options.

| # | Decision | Other options | Why |
|---|---|---|---|
| 1 | The core is Node with no dependency, its small WebSocket server included | the `ws` package; Python | the block has nothing to install and is tested without `node_modules`; the socket only listens, so little of the protocol is needed |
| 2 | The Chat engine keeps a list of facts (turn, request) read from its log, and the core reads on from the last one | compare snapshots; a second journal in the engine | a turn that begins and ends while the core is down is not lost |
| 3 | Terminals are followed by one `swarmbox-tabs watch` process | poll `list`; talk to herdr-core from the core | only one block knows the multiplexer |
| 4 | An unclean stop of the machine begins a new journal | fsync at every event | no wait on the disk; a client takes a new snapshot instead of trusting a lost tail |
| 5 | The core reads requests with the schemas of the contract, copied beside it and compared by a test | hand-written checks | one truth |
| 6 | Reading a conversation first waits until the core has all that the engine had said (at most 2 s) | let the client wait for the change on its socket | a client that has just changed the model reads the new one, always |
| 7 | Of two answers to one ask, the author in the event is the first that was not refused | the last one | it is the one the agent heard |
| 8 | A message to a terminal that was cut by a crash is answered `outcome_unknown` | type it again | typing it twice could make the agent work twice |
| 9 | The core and the Chat engine run with `WEB=0` too | only with the Studio | the box must work with no Studio |
| 10 | The guard of the blocks lists today's violations by file, and the list may only get shorter | block everything at once; a warning | new code obeys at once and the rest leaves stage by stage |
| 11 | The Chat engine always runs; `chat.enabled` only says whether the Web Studio shows its Chat | drop the setting; the core refuses chats while it is off | every client needs the engine, and the Studio stays as you left it |
| 12 | An agent in a terminal that has said nothing yet is `starting`, and takes no message (`busy`, try again) | call it idle; hold the request until it is ready | the first words were typed into a screen of its first run and lost |
| 13 | A terminal closed while it waited tells only that it closed | also `answered` | nobody answered |
