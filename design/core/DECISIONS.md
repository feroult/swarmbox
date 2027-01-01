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
| 11 | The Chat engine always runs; `chat.enabled` only says whether the Web Studio offers its Chat for a new agent (on since 2027-01-01) | drop the setting; the core refuses chats while it is off | every client needs the engine, and the Studio stays as you left it |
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
| 37 | T3 Code's bridge is a block of the box (`container/t3`), and the addon `t3` is only the program | everything inside the addon | the bridge is tested with the box, and follows its APIs; the program is another project's |
| 38 | Installed means on: `swarmbox-t3` waits while the addon is not there | a setting to turn it on | one switch, not two that may disagree |
| 39 | The bridge starts T3's server and is one service with it | two services; T3 started by hand | one thing to start, stop and look at; a killed bridge ends the T3 it left |
| 40 | In T3 there is one provider, SwarmBox, and its "models" are the agents and the bots | a provider for each agent and bot | T3 lists models in one place, and a new bot needs no new settings there |
| 41 | T3 sees the box by ACP only | also a stand-in for the `claude` program, as in the proof of concept | one protocol, half the code, and every agent the same |
| 42 | T3's own ways to run agents are off in a new T3 | leave them on | an agent T3 runs by itself is in no list of the box; a person can turn them on, and that stays |
| 43 | A conversation from before T3 brings its last message and a line saying how many are before it | import the last 20; import all | T3 has no import: each message would be a turn of its own, with its notice |
| 44 | A worktree's sessions are in the project of its repository | a project for each worktree | as the box groups them |
| 45 | A bot has a project of its own in T3, an empty folder | the home folder; no thread for bots | T3 wants a folder for every thread, and a bot is about none |
| 46 | Permissions go to T3 as forms, not as permission requests | ACP's own request | in Full access T3 answers a permission request by itself, with yes |
| 47 | A form answered elsewhere is closed by the words "Answered in SwarmBox" | leave it open; end the turn | the protocol cannot take a form back |
| 48 | Words written in place of a choice refuse the permission and go to the agent as the reason; the name of a choice is that choice | take any words as yes | nothing is allowed by accident |
| 49 | A session open as a terminal asks before a message from T3 takes it back | take it back at once; refuse | somebody may be typing there |
| 50 | An answer cut in T3 comes whole again when the bridge is back, after 15 s or with the next message | go on from the last letter; leave it cut | how much T3 has is not known after a crash; whole is never wrong |
| 51 | The version of T3 is pinned to the nightly of 2026-12-28, by checksum | follow the newest; the last stable | only the nightlies speak ACP v2 with one process for each thread, and its commands still change |
| 52 | T3's output is in no log | keep it in `t3.log` | it prints a pairing link, which is a password |
| 53 | The administration is groups with one shape: a state, views, actions, jobs | one address for each thing, as the Studio had | a client that knows one group knows all; an addon can bring its own |
| 54 | At the network address the box is `/box/v1` and the bots `/bots/v1`, passed on untouched | one API of the Studio over them | each block has one contract, wherever it is reached from |
| 55 | A job cut by a restart ends as `interrupted`, its program stopped; it is not begun again by itself | start it again; let it go on unseen | nothing works that nobody sees, and a person decides on what may take an hour |
| 56 | A core that is asked to end stops the programs of its jobs too | leave them running | the same as a fall: one rule |
| 57 | One file of settings, written only by the core, read by the programs where they start | each program asks the core; a file for each part | a program runs also while the core is down |
| 58 | Theme, languages, restoring sessions and what worktrees do are settings of the box like the others | files of their own | one place, one event, one check |
| 59 | A write of settings says the version it had read, and is refused over another one; the Studio reads again and writes the one key | last one wins, silently | two devices do not undo each other |
| 60 | The core does not know the names of the themes | a list in the core | a theme is a thing of the screen |
| 61 | A change of auto-approve starts the Chat engine again | only new chats get it | a chat with the old permission would look like it had the new one |
| 62 | Resetting the parameters of a local model is an action of its own | an empty `parameters` | clearing by accident is not possible |
| 63 | The default agent is one setting, `AGENT` | a second choice of the Studio, as before | two answers to one question |
| 64 | The values chosen before in the old files are not brought over | a one-time migration | you asked for no compatibility |
| 65 | Worktrees are three groups: `worktrees`, `repositories` (the main checkout) and `folders` | one group `git`; the addresses of the Studio as they were | each one has its own things and actions; a client that only starts agents needs `folders` alone |
| 66 | A "commit and merge" that waits is on disk, in the core | in memory of the Studio, as it was | it is done with no page open, with WEB=0 and after a restart |
| 67 | A merge cut by a fall between git and its answer says `outcome_unknown` | merge again; say it failed | neither would be true; the branch tells |
| 68 | A conflict is given to the agent once; the second one is told to the person | try until it passes; never try | as it was: it ends, and nobody waits for nothing |
| 69 | Why a merge did not happen is a word of a closed list (`conflict`, `nothing`, `landed`, `base_dirty`, `closed`, `expired`, `error`), worded by each client | a sentence in English from the box | each device in its own language |
| 70 | When nobody says which agent, the box picks one that is free in that checkout, the last to have changed first | ask always; the first one found | one press is enough, and an agent at work is not interrupted when another is free |
| 71 | The prompts of the buttons belong to the core | each client has its own | the app and T3 send the same words, in the language of the agents |
| 72 | A job says how long it has run by the clock of the box (`ran_ms`) | the page subtracts dates | the clock of a phone may differ |
| 73 | A new tab opens also while the core is starting again, without the check of who is there | refuse until it is back | a second of the core must not hold a person |
| 74 | What a push prints is not in what every page hears, only in the job | send it to all | 16 kB a second to every device that looks at the list |
| 75 | There are no pins: a session of the core is kept over a restart, and may be parked | keep the pins as a second list beside the sessions | two lists of one thing drift; the pin was the session's memory |
| 76 | Who was at work when the box stopped comes back; who was parked by hand stays parked | the setting decides for all | parking is a decision of the person, a restart is not |
| 77 | A shell comes back empty, in the same folder and under the same id; an agent is opened again | close the shells; run the last command again | the multiplexer brings the terminal back by itself, and running a command nobody asked for is a risk |
| 78 | A shell where an agent was typed is that agent's session from then on | only what was opened as an agent | the person typed it to work with it, and loses it otherwise |
| 79 | A chat cannot be parked (`unsupported`) | park closes its agent and keeps the text | the engine already ends an idle agent by itself and keeps the chat |
| 80 | A message to a parked session is refused | wake it and deliver | waking opens an agent where another may be at work; the client asks |
| 81 | The core opens the first shell of an empty box, once in its life; closing it leaves the box empty | the start script; again whenever it is empty | one place decides, and it works with the Web Studio off |
| 82 | A session whose worktree is gone is over at the next start; one whose common folder is gone stays parked and says why | the same for both | a worktree is removed on purpose, a folder may only be moved for a while |
| 83 | The cleaner of worktrees is told which folders are held | it asks the core | what the core runs never asks the core: no circle |
| 84 | The Sysop wakes by the session's id or name, through the core | keep a command for it | programs with an API use the API |
| 85 | What is typed into an agent that has just opened waits until its screen stood still for 1 s (6 s at most) | report `outcome_unknown`; type it twice | measured: OpenCode opens a menu and Grok loses the text when typed within half a second of saying "idle" |
| 86 | The core alone decides about power, and keeps what was asked in its own state, over a restart | leave it in a program that reads everybody's files; a service of its own | one owner; the program had to read the Studio's, the Sysop's and the terminals' files |
| 87 | A message at a time is for a session, not a tab, and is said once: a fall while it is typed drops it | type it again when in doubt | an agent told twice does the work twice; the text stays on its screen for who looks |
| 88 | A parked session is not brought back by its message: the message is kept for an hour, then dropped | resume it to say it | who parked it by hand did not ask for it to run |
| 89 | A client is present through its open socket, with no file and no time to renew | a file with an expiry; a request every 20 s | it ends by itself when the client dies |
| 90 | The bots, not the Sysop, tell the core that they work and when the next routine is | the engine of the Sysop tells it; the core reads its automations | holds for any bot and survives the change of its engine |
| 91 | A hold that a program makes lasts 2 minutes and is said again each minute | a hold with no end, released at the end | a bot that dies keeps nothing awake |
| 92 | After a sleep the core waits one look (5 s) before it says what came due | at once | the terminals are still coming back |
| 93 | A message for an agent is refused when a shell is in front of its terminal | type it anyway, as before | found end to end: the text ran as a command of the shell |
| 94 | After a sleep, the countdown, an approval and a question start again; the budget of a goal does not run while asleep | go on from where they were; let them end | nobody could answer while the box slept |
| 95 | `swarmbox power` has one list of what was asked; `holds`, `wakes`, `waits` leave | keep the three | one list, one shape |
| 96 | `power state\|prepare\|abort\|resumed` answer in the words of power-v1 also in the box, as an exception to the common format | wrap them in the common format | the machine that asks is another product with a contract of its own |
| 97 | The command of the box is written with Python's own argument reader, one module per group | the hand-written reader of each program; Node | help, errors and exit codes come out the same for every group |
| 98 | One detector of a stuck agent in the box, the one of the terminals (state, progress, message, transcript); the Sysop's own probe (screen, CPU) and the Studio's copy leave | move the three-signal probe to the core; keep both | an agent at work draws a spinner, so the screen and the CPU never stand still: the probe added a cost and no answer |
| 99 | A session says what it waits for in one line (`waits_for`), read from the screen once when the agent does not say it | the whole dialog with its options; nothing for a terminal | a list and a notice need a line; the options of a terminal are answered in the terminal |
| 100 | A shell is `working` while a command runs in it, by the events of herdr-core | a field of its own; only agents have a state | who waits for a build waits as for an agent, with the same event |
| 101 | A page of events can be held (`wait_s`, up to 60 s) | a WebSocket client in Python; ask every few seconds | the Sysop is Python with the standard library only, and this is instant and ten lines |
| 102 | The parts of the Sysop follow one feed in their own process; the bus carries only what the launchers say, until it leaves | publish the core's events on the bus | the bus loses what comes while nobody reads, and it goes away |
| 103 | `done` and `idle` are one thing for a trigger | keep two words with two meanings | an agent says one or the other as it likes, and a trigger for `idle` never fired |
| 104 | The feed keeps its place over a restart of the Sysop, in the run folder | begin again from now; keep it over a restart of the box too | a trigger whose moment came meanwhile still fires; after a restart of the box the tabs are others |
| 105 | The key `STATUS` of an agent leaves | keep it for agents to come | only the probe read it, and it said the opposite of the truth for three agents |
| 106 | The core keeps the shared ports and finds the servers itself, from `/proc`; there is no program for it | keep `swarmbox-preview` as an executor the core runs | it is a small file and a read: one process that writes it needs no lock |
| 107 | The gateway keeps a copy of the routes (`previews/routes`), read again at `group.changed` and once for an address it does not know | ask the core at each request; read the core's file | a page makes hundreds of requests; a port shared a moment ago must answer the first one |
| 108 | A client works out by itself whether it may frame a preview, from `hosts` | the core answers for one address (`in_panel`) | the core does not know where a client was reached |
| 109 | The host still tells its domains by a file in the workspace, and the core looks at it every 2 s | a command run in the box | the box may be off when the host sets the tunnel up |
| 110 | What belongs to an addon is told by where its code is, not by a list of names | keep the names of the Sysop, the voice and the models in the code | the core knows no bot by name, and an addon of a person counts too |
| 111 | The addresses `port3030.<domain>` leave | keep both forms | nothing of before is kept, and two names for one thing are one too many |
| 112 | `swarmbox preview` with no action lists; sharing is `share PORT` | `swarmbox preview 3030` shares, as before | every group reads the same way: a group, an action, its target |
| 113 | A preview asked for before the core ever answered is told to wait (503) | say that it is not shared | it would be false, and the person would share it again |
| 114 | The groups `screens` and `overview` in the API | a group `terminals` | a conversation has a screen too: what one asks is what a session shows, whatever draws it |
| 115 | A session is named by its id, its address or its title in the command, and by its id or address in the API | the id alone | a person types what the screen shows |
| 116 | Keys are never sent again after a fall; a prompt is | the same rule for both | a prompt has a request id that the engine knows; a key pressed twice answers a second dialog |
| 117 | A title says who gave it (`title_by`), and a program does not write over a person's | the last one wins | the Sysop names sessions by itself |
| 118 | `repo` apart from `worktree`, and `package` apart from `stack` | one group for each pair | a checkout and a worktree take different actions; a project's environment and the box's programs too |
| 119 | A long work is followed to its end by default; `--no-wait` gives the job | the job is given and the person follows it | a script expects the command to end when the work does, with its exit code |
| 120 | A secret is read from standard input or a prompt, never an argument | an option `--value` | an argument is in the list of processes and in the shell's history |
| 121 | What cannot be taken back asks first in a terminal; without one it needs `--yes` | never ask | a restart cuts the agents at work |
| 122 | `open` and `doctor` run a program in place of asking the API | two routes more | one needs the person's browser, the other must answer when the core does not |
| 123 | The programs of the box are in a folder that is last on the PATH of the box's own processes, and taken out of every terminal and agent | each caller names the full path; or a function that finds them in each language | one place says it (the start of the box), one takes it away (the shell), and what they call each other stays short |
| 124 | An addon brings its own group, in `cli/NAME.py` | the core's command knows each addon | the same rule as everywhere: the box does not know its addons by name |
| 125 | From the host every group goes in as it is, and the host keeps a list of them with a test that it is whole | ask the box for its groups at each call | a call into the box costs a fifth of a second, on every word |
| 126 | The program of an addon that is the box's own (`swarmbox-sysop`, `swarmbox-voice`, `swarmbox-models`) has no link on the PATH | keep them for who knows them | they are executors as any other; what a person needs of them is a group |
| 127 | The Sysop may look with the command freely; where it acts on the box or on a session it is a high risk | block the command | it has its own way to act, which is asked about and written down |
| 128 | The key of the box is printed alone (`swarmbox box key`) | with the text on deploy keys | it is copied and piped; the text is in Settings |
| 129 | A closed agent does not start where the kernel cannot shut its writes in; `SWARMBOX_SYSOP_SANDBOX=0` is a person's explicit choice to do without | start with a warning, as the old engine did | the design says a profile that cannot be applied whole starts nothing; a warning in a log is read by nobody |
| 130 | The one-shot calls (names of tabs, digest, summaries) stay a small one-shot program, not sessions of the engine | a session for each | they have no conversation, no servers and end in seconds; a session on disk for each would be weight without use |
| 131 | A closed Antigravity uses the person's sign-in when there is no API key, copied into its home | ask for an API key | the other agents work with the sign-in the person has; its home is 0700 and goes with the session |
| 132 | The Sysop's model setting is an agent (or automatic); the custom command templates leave | keep the templates | a template is a second adapter written by hand, and no word in it can be checked to be closed |
| 133 | A client without WebSocket reads the changes of a conversation by a held request (`/changes?after=&wait_s=`) | a WebSocket client in Python | the same shape as the events have; no library and no code of a protocol |
| 134 | Claude's instructions count from when they change (`--system-prompt-snapshot off`) | a new conversation at each change | found while measuring: a resumed conversation kept the first instructions, so a change of autonomy was never told to the model |
| 135 | The home of a closed session is in the engine's folder and goes with it | a folder kept by the Sysop | one owner of what the session leaves; deleting the conversation deletes everything |
| 136 | A call of an MCP server is `mcp__SERVER__NAME` for every agent, and its input is told as it is written | each agent's own name | a client reads one name; the Sysop speaks a sentence while the model is still writing it |
| 137 | A session that is not listed is hidden unless asked for (`?all=1`) | shown to all with a mark | a client that does not know the mark would show it |
| 138 | The cost of a conversation adds up over the starts of its agent | the cost of the last start | that is what the word says on the screen |
| 139 | The Sysop asks the core for its model as any client does (HTTP on the socket, held requests) | the WebSocket; a call into the Chat engine | one way in for every service; the Sysop knows no agent; a Python WebSocket client would be code of our own |
| 140 | `sysop.brain` as a command template leaves | keep it beside the closed session | a template cannot be shut in nor read; the owner asked for no backward compatibility |
| 141 | The model's folder goes with its session; the raw output of each goal (`stream.jsonl`) leaves | keep a copy per goal | the conversation of the engine already keeps what was said; two records drift |
| 142 | When a conversation begins again, its old session is closed at the next goal or tidy, not at that instant | close it inside the request | the request must not wait for the core |
| 143 | An idle model sleeps after the engine's 30 minutes | a time of the Sysop's own (it was 15) | one rule for every session; a setting less |
| 144 | One-shot calls (names, digests, summaries) stay outside the core, shut in by the same program, and fail closed too | make each one a session | one question and one answer has no conversation; a session per tab name would fill the journal |
| 145 | An agent says where its sign-in is when a copy of it does no harm (`BRAIN_SIGN_IN`); the Studio is told `via: agent` | ask for a key; copy every login | Claude's refresh token rotates, so a copy would log the person out; Google's does not |
| 146 | The bot state `sleeping` leaves the contract | keep it for later | nobody produces it, and a client would have to draw it |
| 147 | The words Claude Code uses today for "out of quota" are recognised | only the older ones | found in the real program: the pause of the automations would not have worked |
| 148 | Antigravity is allowed each call of the profile by its name, not the whole server | `mcp(server/*)` | found by the proof with the real program: a call the profile did not give was answered |
| 149 | The Sysop keeps its own watcher | the bots service starts and restarts it | an addon may be absent, and its engine must come back when the bots service is the one that fell |
| 150 | The gateway is a block of its own, with the port; the Studio answers on a unix socket | the Studio's server grows an identity; a ready-made proxy (Caddy, nginx) | the Studio restarts without closing the port, and nothing but the gateway can be reached from outside |
| 151 | A device signs each request with a key that never leaves it | a token or a session with an expiry | nothing to steal, renew or lose; the box keeps public keys only |
| 152 | A phone pairs with no code | a code shown in the Studio; a QR | you had said so: it stands behind the login of the tunnel already |
| 153 | Six permissions (`see talk approve files terminals manage`), and a new device has them all | one permission; one for each API group; starting with `see` only | few enough to understand; the phone that has just passed your login is yours |
| 154 | A session that is a plain shell counts as `terminals`, not `talk` | `talk` for every session | writing to a shell runs a command |
| 155 | What changes something under `manage`, or a bot rates as high risk, needs the person present each time | once at unlock; never | the risk is a phone lying open |
| 156 | A call the gateway does not know is `manage` | refused; or passed on | a new API is closed until it is judged, and the owner can still use it |
| 157 | Requests of another origin are refused; no CORS | an allowed list of origins | no client needs it: the app is native, its web mode is same-origin |
| 158 | Only a navigation or a change counts as a visit to a preview | every request | an open page that polls by itself kept the box awake |
| 159 | Notices: something needs you, long work (2 min) ended, a bot has something to say; nothing else | each event chosen by the person | few and right; switches can come when somebody misses them |
| 160 | A notice waits 15 seconds, joins what came meanwhile, and is not sent while somebody has the box before them | at once, always | who is looking has seen it |
| 161 | A notice never carries what is asked, only that something is there, with the id of the session | the text of the question | it passes through the servers of Expo, Apple and Google |
| 162 | A power claim of "a person is here" is good for the notices for 5 minutes | the 30 minutes of the sleep rule | a page forgotten open must not silence the phone for half an hour |
| 163 | That a notice was delivered is not checked (Expo's receipts) | ask for the receipts 15 minutes later | the only useful answer, "uninstalled", already comes at the next notice |
| 164 | Speech is a block (`swarmbox-speech`) and only gives back text; `voice.web`, `voice.topic` and `say` are gone | keep them as options | you had said voice only returns text; the page decides where it goes |
| 165 | `WEB=0` turns the gateway off too | a port with no Studio, for the app only | one switch for "nothing of this box can be reached"; a new setting if somebody wants the other |
| 166 | Whose a phone is (the e-mail of Access) is not kept | keep it when it pairs | one owner in a box; the name of the device is enough |
| 167 | The phone app comes in by `/device/*` and is switched on by `remote setup --app` | keep `/m/*` and `--mobile` | one address for all that is signed, and one Access application over it |
| 168 | `swarmbox device deny` cannot take `see` from Settings; the command can | the same in both | a device that sees nothing is one to revoke, and the page says that instead |
| 169 | While the Studio starts, the gateway shows a page that opens by itself | an error 502 | it is what a person meets after each update |
| 170 | A request must come whole within 5 minutes | Node's default; no limit | a big upload on a phone fits, a connection held open for ever does not |
| 171 | The phone app is made with Expo (React Native, TypeScript) | Flutter, as the old one; Swift and Kotlin | one code for both telephones with the controls of each system; the types come from the contracts, its heart runs in Node against the real box, and its screens in a browser for the tests |
| 172 | The key of the telephone is made in software and kept in its keychain | a native module over the Secure Enclave | no native code of ours to keep; the key is in no backup and the box can let a telephone out at any time. The Enclave can come later without a change of the contract |
| 173 | The types of the app are made from the schemas by a small script | write them by hand; a generator from npm | a change of the contract that the app does not follow fails its build |
| 174 | The app asks for the face or the code only when the box answers that it must | a list in the app of what is risky | one place has the rule |
| 175 | Three tabs: Agents, Bots, Box; the agents in the order in which they need you | a tab for each kind of page; the order of the Studio's tabs | on a telephone the first question is who waits for me |
| 176 | What an agent did between two sayings is one line that opens | every step in the conversation | the conversation is read on a small screen; the steps are one touch away |
| 177 | What is spoken goes to the field, and is sent by a second touch | send at once | the recognizer errs, and what goes to an agent has effect |
| 178 | A terminal in the app is its text read again, a line to type and a row of keys | a whole terminal emulator | it is enough to answer a prompt or run a command; the raw channel can be used when the core has it |
| 179 | The app opens one box at a time and remembers several | only one box; all of them in one list | simple to use, and nobody pairs again to change |
| 180 | The app keeps the last list and the drafts, and no conversation | keep everything for reading offline | less of the box on a telephone that is lost |
| 181 | Deny is one touch; "Say no, and what to do instead" is beside it | always ask why | most refusals need no words |
| 182 | Asking an agent to commit or to resolve a conflict needs only the permission to talk; a merge or a removal still asks for the person | everything about a worktree is `manage` | it is a word to an agent, as any message is |
| 183 | The web build of the app exists only for the tests | offer it as a page | the Studio is the page; a browser has no keychain |
| 184 | Notices need the owner's own Expo project | ship a project id in the repository | the push credentials belong to who signs the build |
| 185 | One reader of the terminals: `swarmbox-tabs watch`, which keeps them from the events of herdr-core; the core keeps its last list | bring the rows to JavaScript in the core | the rules of a terminal (its agent, stuck, titles, secrets) exist once, in the program that knows the multiplexer |
| 186 | One registry of the agents, read only by `swarmbox-agents`; the blocks in Node ask that program (`api/agents.mjs`) | keep the twin in Node, tested against the same vectors | two readers of one format are two places to change; a call of 60 ms at most every 5 s is nothing |
| 187 | The Chat engine is a block like the others: `container/chat/`, the same launcher and supervisor | leave its folder inside the Studio's until the Studio's server is gone | it needs `container/api/`, and nothing of it is the Studio's |
| 188 | What a list draws (`screen`) is a channel of its own, given whole and then by what changed; it is in no journal | events in the journal; a snapshot at each change, as the Studio had | it changes many times a second and an old one is worth nothing; a phone pays only for what changed |
| 189 | The screens give the words of the person as they are; what a program reads (`screens/asked`, `screens/text`) has the secrets removed, and the Sysop drops the raw ones | remove the secrets everywhere | the person already sees them in the terminal; removing them asks a program at every change |
| 190 | An agent in a terminal that names no keys for allow and deny is answered where it asks | try `y` and `n` | a guess in a menu may allow |
| 191 | The core opens its link to herdr-core only while somebody looks at a terminal | keep it open always, as the Studio's server did | what the terminals are already comes from `swarmbox-tabs`; an idle box has one process less |
| 192 | When the link to herdr-core is lost the socket of a terminal closes with 1012 and says nothing else | say `closed` with a reason | `closed` means there is nothing to come back to; here the client must try again |
| 193 | Who types in a terminal is not shown the loader when that changes its size, the other clients are | hide the redraw from all | the person would not see what they type for up to 3.5 s |
| 194 | The log of the sizes of the terminals is a trace of the core (`traces/terminal.log`), one writer for all traces | keep `pty-size.log` as it was | the page and the voice write the same kind of lines |
| 195 | The socket of a terminal needs the permission `terminals` of a device, though it is a GET | `see`, as every other read | its keys go by the same socket |
| 196 | The files shown are those of the home folder and of /tmp, and never a login, a key or the devices of the gateway; a link is judged by where it leads | show whatever the user of the box can read | the same address answers a phone outside |
| 197 | The viewer finds a line (`file.py:12`) by itself; the API takes only paths | the API reads `:12` and `#L3`, as the Studio's server did | a file may be called so, and only a viewer has lines |
| 198 | A device needs `terminals` to see the browser of the box | `see` | its picture takes the mouse and the keys too, with the logins of the person |
| 199 | A trace takes only words and numbers of at most 48 characters, whatever the client sends | a list of known events for each kind, as before | no text of the person can enter, and a new event needs no change of the box |
| 200 | What the Chat page drew and box-v1 did not say (why a tool was called, its seconds, the links of a search, what was answered to a question, pictures of a queued message) went into the contract | Let the page read the engine beside the API; draw less | The page must have no shortcut, and T3, a bot and the app gain the same facts |
| 201 | A message carries `request_id`, so who sent it knows its own message when it comes back | Compute the message id in the page (the hash needs a secure context); match by text | It is exact, works for any client, and costs one field |
| 202 | `role` of an option stays small and closed; `code` says it closer (`edits`, `folder`, `plan_edits`) | More values in `role` | A client that knows only the small list still colours and translates every choice |
| 203 | `ask.command` is only a command; what another tool was given is in `ask.input` | Keep both in `command` | The page says "may it run this?" for one and "may it use X?" for the other |
| 204 | `stop_task` is an action of the session | A group `tasks` | It is one more thing done to a session, and it belongs to its conversation |
| 205 | The page builds its own picture from the API's pieces, in one module (`box-rows.js`), and the rest of the page keeps reading rows | A picture made by the core for the Studio; change every module of the page to the API's words | A picture for one client would be a shortcut of that client. One module is easy to test, and 40 others did not have to change |
| 206 | In the list a card is known by its session, not by its tab | Keep the tab as the name | A session that is parked and comes back keeps its place, its fold and its colour |
| 207 | Closing a tab closes its session, in a terminal or in the Chat | Only take the tab away | The person asked for it to end; parking is the other button |
| 208 | The page reads the repositories again after each event that may change them, and every 15 s (60 s with nobody at it) | The server's old look every 4.8 s; a watcher of files in the core | What is done by hand in a terminal tells nobody. The slower look costs a third, and what the box itself does shows at once |
| 209 | When two devices change the list's order at once, the page puts its own moves again on top of the other's | The last one wins; refuse and say so | Neither person loses a move |
| 210 | What the page notes by itself in the list (when a tab was seen) waits for no box and is not named on the connection card | Treat it as any change | The card names only what the person asked for |
| 211 | The page's sign of life is `GET /gateway/v1` | A health address of the core | It answers while the core starts, and it is the door that the page has to reach |
| 212 | With no default agent, a new tab says so (`no_agent`) | Open a shell; pick the first agent | It does not guess what the person wants to run |
| 213 | The Chat draws the contract's own shapes, with no layer between | Translate them to the engine's old shapes | One set of names from the contract to the card, and the catalogue of cards is checked against the schemas |
| 214 | The parts of an agent's memory (`context.parts`) are in the contract | Only the total | The page drew them already, and the app can too |
| 215 | The browser remembers the bot's name for the first paint | Show 'Bot' until the panel is read | No word changes under the eyes of the person |
| 216 | The page asks a silent Chat connection by `unlisten` of nothing, which is answered at once | A ping in the contract | Nothing new to keep in the contract |
| 217 | A folder with too many files says there are more, not how many | Count them all | Counting reads the whole folder |
| 218 | The traces of the page are sent and not waited for | Wait and try again | A trace is for finding a fault, and must never cause one |
| 219 | The page a person comes back to after signing in to an MCP server is a static page of the Studio (`/mcp-login`) that asks the core to end it | A page written by a server | The Studio is a folder. The code leaves the address at once, and is used once |
| 220 | The pages are made in a stage of their own of the image, as files with parts they share | One bundle for each page; making them when the box starts | A second page opens with what the first one brought, and the box carries nothing that only builds |
| 221 | The page of an address that does not exist is a file of the Studio | A page written by the gateway | It has the theme and the language of the person |
| 222 | With the Web Studio off the gateway still runs, and its port is not published | No gateway at all | The programs of the box, the previews and a paired phone need the same door, and the person who turned the pages off did not ask for those to stop |
| 223 | The files are compressed when the image is made | Compress at each request | A phone waits for the file, not for the processor |
| 224 | The gateway counts as ready only when the core answers | Ready when the port is open | A page that opens and can do nothing is not ready |
| 225 | The core cleans the title a program gives its terminal | Each client cleans it | Every client shows the same name |
| 226 | One lock for the whole choice of a terminal's name | A lock for each folder | It lasts a moment, and two folders can ask for one name |
| 227 | The core tells who follows a conversation that the Chat engine is away after 2 s | At once; never | It comes back in less when it is restarted, and a notice that comes and goes is noise |
| 228 | The group `agents` says the views, modes and abilities of each agent, as `hello` does | Only `hello` | A client that follows changes hears that an agent was installed with all it needs to offer it |
| 229 | The `agent` of a screen is null once the agent left, and is there while it starts | A field for each phase | A list draws one icon, and the state says the phase |
| 230 | A change of order or of a choice of the list that the box refuses is undone on the page | Keep it and send it later | What the page shows is what the box keeps, for the other pages too |
| 231 | What brings a terminal to the front counts by the time it was looked at | By the order in which it is heard | An old look that arrives late does not take the person away |
| 232 | A terminal's transcript is looked for again after 3 s when there was none, and after 20 s when there was one | The same time for both | The first answer is when a person looks; the search is short while there is nothing to read |
| 233 | The cockpit lists the terminals; the conversations of the Chat are not in it | Draw a Chat in the terminal too | A Chat has buttons, files and images; in a terminal the agent's own program is the better face of it |
| 234 | The cockpit follows a program of the box that brings a terminal to the front, never a page | Follow both; follow none | A page moves only itself, so two people do not pull each other around |
| 235 | It does not follow while the person typed in the last 30 s | Always follow | A key meant for one terminal must not land in another |
| 236 | The pane of the cockpit draws the terminal in the size the core tells | Force its own size at every look | One terminal has one size; who types in it chooses it |
| 237 | With no answer from the box the cockpit waits, and after 10 s says how to leave and where to look | Exit with an error | The box restarts often and comes back in a moment |
| 238 | What is typed before a terminal is there is kept for it, and is never sent to the one before | Drop it; send it to the terminal still on the screen | Who opens a shell types at once, and a command in the wrong terminal can do harm |
| 239 | The steps of a bot in the panel have words made from the name of the action | A table of words for each known action | The cockpit knows no bot, and a new action needs no change here |
| 240 | Every service in Node runs without V8's compilers (`--lite-mode`), as the old server did | The normal mode of Node; one process for all | About 9 MB less in the core, 3 MB in the Chat engine, and none of them computes much |
| 241 | Who starts an agent asks the bots service what there is to read first (`contexts`), and tells it how the agent began | An event of box-v1 the bot answers to; files beside the digests, as before | The one who starts needs the answer, whether to wait and what for, and a file of another block is not an API |
| 242 | One small program in Python (`swarmbox-context`) asks and waits; the shell function only prints its answer | The wait in the shell, as before | A shell cannot speak to a socket well, and the line on the screen needs the width and the echo of the terminal |
| 243 | A box whose bots do not answer starts agents without a word | A warning on the terminal | The screen belongs to the agent that starts, and the text to read is a help, not a need |
| 244 | The hidden terminal of the Sysop for another program of terminals leaves, with `--dock` | Kept, on the API | The API and the app of the box replace it, and it was a terminal every list had to hide |
| 245 | `sysop.topic` and `sysop.group` leave | Kept without effect | There is no topic any more: a goal is a request to a bot |
| 246 | A free topic between scripts has no replacement | A channel of messages in box-v1 | Nobody asked for one; the events of the box are there for who follows it |
| 247 | A goal the Sysop cannot write on a full disk is refused to who sent it | Taken and failed later, as with the bus | Who sends it is there to be told |
| 248 | `swarmbox-open` prints the path or the URL and exits 1 when nobody has the box before them, also when a page is open behind | Exit 0 when any page is open | The agent then still says the address |
| 249 | `last_reply` of a session stays null for an agent in a terminal; who draws a list takes `replied` of the group `screens` | read every agent's transcript at each change and put it in the session | an agent's transcript is read only while somebody looks; in the session it would be read all the time, for nobody |
| 250 | A word of the Studio for an error code nothing sends is an error of the tests | leave the old words | sixteen were left from the server that is gone, and nobody would ever have seen it |
| 251 | A text of more than 400 characters goes to an agent as one paste, and every Enter waits until the screen stands still | A longer fixed pause; paste everything; a second Enter when the agent does not begin | A fixed pause fails on a longer text or a slower machine; short texts typed keep the menus and commands of the agents; a second Enter could accept something else |
| 252 | Codex is told to trust a repository once, at its root, before it starts in auto-approve mode | One entry for each folder and worktree; answer the question for the person; show it as `waiting` | One entry is good for its worktrees (measured), so the file does not grow; the box is the sandbox, as for Claude Code and Antigravity |
| 253 | Why a timed message still waits is in the core's log, once for each reason | An event for the clients; nothing, as before | It is for who looks for a fault; a client sees the state of the session |
| 254 | The end-to-end tests can run the real OpenCode with a model that follows a script (`E2E_OPENCODE_MODEL=local/scripted`) | Wait for the quota of the free models; a small model on this machine; leave OpenCode unproven | What is tested is the agent and the box, not what a model knows; the free quota ended in the middle of a round |
| 255 | A move between the Chat and the terminal asked again while it is made is the same move | Refuse it as `busy` and let the client try again; keep it in the core alone | The core may have fallen in between and cannot know; the engine does |
| 256 | OpenCode has a reader of its input box, so an Enter it ignored is pressed again only when the text is seen there | Wait longer after it opens; press Enter twice always | How long its models take is not known; an Enter on an empty box could do something else |
| 257 | A message whose text is not seen in the input box of its agent is refused as `busy`, and Enter is not pressed | Press it and hope; tell it as `outcome_unknown` | Nothing was sent, so it may be sent again with no doubt; the Enter would answer whatever is over the box |
| 258 | The box turns off OpenCode's notice of a new version, for the terminal and for the person too | Leave it and refuse the first message of each version | It comes back at each update, and what the person set in `cli.json` still counts |
| 259 | `tests/e2e/studio.sh`: the Web Studio in a real browser on a whole box with a real agent | The browser tests of the slow suite, on fakes, are enough | They do not see the box, the agent and the page together |
| 260 | A session whose agent ended is a shell: `agent` null, `idle`, and after a restart of the box a shell too | `failed` with a problem; a new state; stay `starting`, as it was | It is what stands there; an agent typed again makes it one again |
| 261 | Such a session refuses messages (`no_agent_here`) until an agent runs there; the keys of the terminal still go to the shell | Take them as commands, as any other shell does | The text was most likely written for the agent, and a shell would run it |
| 262 | A signature is known by the first of its two numbers (r), in memory and in a file | Its text; what was signed; refusing for a minute after each start | The same signature can be written in several ways; two equal requests in one millisecond are still two; nobody is shut out by a restart |
| 263 | When the file of the used signatures cannot be written, the request is served and the log says it | Refuse everything while the disk is full | The memory still knows them, and a full disk is when the owner needs the box |
| 264 | A notice on its way holds back only itself | One look at a time | A service that takes 15 s would hold what came later |
| 265 | A message to an agent with no model waits up to 15 s, then is refused as `busy`; a command (`/connect`) goes at once | Press Enter and tell it as unknown; wait for ever | Nothing was typed, so it can be sent again; the command is what a person needs then |
| 266 | Left as it is: when the agent process of T3 is killed in the instant it is written to, T3 may lack those last words | Give the whole answer again under another id | ACP does not say what was read, so each such end would show an answer twice; the conversation is whole in SwarmBox |
| 267 | The Sysop's log drops a piece of a text that comes after the whole | Each client joins them by itself | T3 took it for another reply, and every client to come would have to know |
| 268 | A page of T3 left open that connects again counts as one visit to a preview, and no more | Count no change that a page makes by itself | It cannot be told from what a person does: T3's page sends its own measurements as a change |
| 269 | A session with no message, and an agent in a terminal, have a thread in T3 that begins with "Opened in SwarmBox"; a shell has none | Only after the first message in the Chat, as it was; a thread for shells too | What is open in the box was missing in T3, and T3 begins no thread without a message; a shell has nobody to talk to |
| 270 | What T3 tells its own agent is taken off a message; what a person quotes or attaches stays in plain words, and a side chat brings what was said before it | Pass all of it on, as it was; take all of it off | It names commands of T3 that no agent of the box has, and was taken for the person's words; without the rest a reply or a side chat would not know what it is about |
| 271 | The gateway answers `/api/health`, and that alone of the old addresses | Nothing of before, as everywhere else; the owner installs the new host command by hand first | The warden of 0.6 on the host asks it after a switch, and would put the old image back; it leaves with the release after this one |
