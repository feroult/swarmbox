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
| 14 | The time budget of a fast test fails only at 4 times its value | fail at the value itself | the same file takes twice as long on a loaded machine: a warning finds the slow ones, a failure is for a broken one |
| 15 | The bots service is a Node process beside the Python engine | write it in Python inside the engine; rewrite the engine first | it shares the door, the journal and the once-only rule with the core, and stays up when the engine is off |
| 16 | What changes something in the engine goes by a control socket, one line in and one out | run its command line for each request | a process for each click is slow, and its error is text for people |
| 17 | The core and the bots service share one library, `container/api` | each has its own copy; one process serves both contracts | one place for what is hard (numbering, once only, listening), and one of them can fall without the other |
| 18 | One launcher file with two names, `swarmbox-core` and `swarmbox-bots` | a script for each | they differ in one word |
| 19 | The old app and `m-v1` left before the new app exists | keep them until it does | nothing had to stay compatible, and every stage would have carried them |
| 20 | The view of a bot is made of numbered parts, and only a part that changed is sent | the whole view each time; an event for each kind of change | small on a phone, and no client has to rebuild a state from events |
| 21 | Who watches a turn being written is who listens to the channel `live` | a separate notice of presence | it cannot be forgotten or left behind |
| 22 | What a turn being written says, and the data of a history entry, are open words in the contract | a closed list of each | an engine can say something new without a new contract; a client shows what it knows |
| 23 | All settings of a bot are read and changed at the bots service, by who read the last ones | leave them in the box's settings | the box does not have to know what each bot takes |
| 24 | The panel shows the main bot, or the first one that talks when there is none | an empty panel; a list to choose from in the panel | with one bot nobody notices the setting |
| 25 | Texts say the bot's name without an article (`Sysop is out of quota`, `Pedir a Sysop`); `Bot` until the name is known | keep the article, which is wrong for most names; a sentence for each gender | any name reads right in both languages |
| 26 | The panel keeps the last view, as off, while the service starts again | clear it | the conversation does not vanish for two seconds |
| 27 | The Studio's own addresses for the panel became `/api/bot/*`, and their errors `bot_*` | keep `/api/sysop/*` | no code outside the bot's block names the Sysop |
| 28 | The bus topic and group of the Sysop left Settings | keep them until the bus leaves | the bus leaves in stage 4, and a setting that disappears later is worse |
| 29 | The choice of the main bot appears only with more than one bot | always show it | a choice of one is noise |
| 30 | A setting of a bot the page has no words for is drawn from what it takes, with its own id as label | hide it | a new bot works with no change in the Studio |
| 31 | An ended routine stays in the panel for a day | 6 hours, as before | the contract gives all clients the same list, and a day covers who looks in the morning |
| 32 | The main bot of a new box is the definition with `"main": true` | the first by name; its name in the code | no code names a bot, and the order of the alphabet decides nothing |
| 33 | A bot is installed when the install record of its addon is there | its command on the PATH | a shim on the PATH installs the addon at first use, so every box said "installed" |
| 34 | A panel with one view hides the switch of views | show a switch with one choice | a choice of one is noise |
| 35 | An ask leaves the view as soon as somebody answered it, before the engine reads the answer | wait for the engine | a second client would answer what is already answered, and be refused |
| 36 | An engine that falls and is back within a second is not told as "off" | tell every fall | the turn it cut ends with its reason, and a flicker says nothing to a person |
