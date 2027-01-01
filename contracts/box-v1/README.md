# box-v1: the box, for every client

**Draft.** The core of the box serves it ([box/docs/core.md](../../box/docs/core.md)). It may change freely until T3 Code has worked on it ([design/core](../../design/core/README.md)); `hello.draft` says so on the
wire. It begins with what every client needs: events, sessions and conversations.

The Web Studio, the mobile app, the command line, the bots service and T3 Code are equal clients of this one API. A client uses the part it needs.

## The calls

HTTP with JSON to ask, one WebSocket to listen. Inside the box they travel on a unix socket, outside over HTTPS through the gateway: the
path and the login differ, the messages never do.

| Call | Takes | Gives |
|---|---|---|
| `GET /v1` | | `hello` |
| `GET /v1/sessions` | `?page=` | `session-list` |
| `GET /v1/sessions/ID` | | `session` |
| `POST /v1/sessions` | `session-open` | `done` |
| `PATCH /v1/sessions/ID` | `session-settings` | `done` |
| `POST /v1/sessions/ID/messages` | `message` | `done` |
| `POST /v1/sessions/ID/answers` | `answer` | `done` |
| `POST /v1/sessions/ID/actions` | `action` | `done` |
| `GET /v1/sessions/ID/conversation` | `?before=ITEM` | `conversation` |
| `GET /v1/sessions/ID/changes` | `?after=CURSOR&wait_s=S` | `change-page`, for who has no WebSocket at hand; with nothing new, `wait_s` holds the answer as for events |
| `GET /v1/sessions/ID/images/IMAGE` | | the picture |
| `GET /v1/sessions/ID/terminal` (WebSocket) | `terminal-say` | `terminal-told` |
| `GET /v1/GROUP` | | `group-state` |
| `GET /v1/GROUP/VIEW` | a question | `group-state` |
| `POST /v1/GROUP/actions` | `group-action` | `group-done` |
| `GET /v1/jobs` | | `job-list` |
| `GET /v1/jobs/ID` | | `job` |
| `POST /v1/jobs/ID/actions` | `job-action` | `group-done` |
| `GET /v1/events` | `?after=CURSOR&limit=N&wait_s=S` | `event-page`; with nothing new, `wait_s` holds the answer for that long at most (60) |
| `GET /v1/listen` (WebSocket) | `listen` | `told` |
| `GET /v1/files/raw/ROOT/PATH` | `Range`; `?download=1` | the bytes of a file; `ROOT` is `home` or `box` |
| `GET /v1/browser/picture/TAB` (WebSocket) | | the tab of the browser of the box, as Chromium's DevTools speak |

Anything that is not 2xx carries `error`.

## Events

An event is a fact that happened (`event`): a turn began or ended, an agent waits for an answer, a branch was merged, the box woke up. The box
keeps them in a numbered journal on disk.

1. **No silent gap.** The journal has a limit (5000 events). Who returns too late is told (`reset`), takes `GET /v1/sessions` and goes on from its cursor.
2. **The numbers survive a restart.** A cursor is `<journal>:<n>`. Another journal means that the count began again: also a `reset`.
3. **A repeated event does not repeat the action.** An event may arrive twice. Who acts on events saves the cursor with what it did.
4. **An old event does not start an old action.** `at` says when it happened; who acts on it decides whether it is too late.
5. **A slow client never holds the box.** The box drops what it had for it and says so: a `reset` for events, the whole `conversation` again for a chat.
6. **Facts and streams are apart.** Text as it is written, and a terminal, are not events. They have channels of their own and are not in the journal.

The numbers of two journals (the box's and that of the bots) say nothing about each other. There are no webhooks: who wants events listens.

A list of sessions is a snapshot and then events: each event of a session carries the whole `session`, and the higher `revision` wins.

**When the box stops.** A session that is `kept` is there again after it, with the same id: a chat goes on, a shell stands where it was, and an agent in a
terminal goes on with its last conversation there, or stays `parked` when the setting `sessions.at_start` says so. One that was parked by hand stays parked. `parked_for` tells the two apart: `settled` or `interrupted`.
A message to a parked session wakes it. A chat takes the message at once. An agent in a terminal has to start first: the message is refused (`busy`, retryable) and is sent again when the agent is idle.
`resume` also opens a closed chat again while the box keeps its conversation (`chat.keep_days`): the same `id` with a higher `revision`, told as `session.opened`. Otherwise it is `not_found`, or `folder_gone`.
A session whose worktree was removed has it again, in the same folder, with its next message or `resume`; `folder_gone` when neither its branch nor its base is there. A worktree in `worktrees` with `outside` was made
elsewhere by another program: `merge` and `merge_all` never remove it.

**When an agent ends in its terminal**, a shell stands there, and the session is that of a shell (`agent` is null). What was written for the agent is not
run by it: a message is refused (`no_agent_here`) until an agent runs there again.

**The session of a service.** A service opens a session for something of its own as anybody does, and says so: `owner`, and `listed` when people are not to see it among
the agents. With a `profile` it also says what the agent may do in it. `closed` is the only kind today: the agent has its instructions, the MCP servers named there and nothing else, and what it
asks besides is refused without asking anybody. Without a profile it may do what any agent of the box may. The profile of a session can change between two turns; its values are
never told. `owner` and `profile` are taken from inside the box only: the gateway refuses them.

## Administration

What the box is made of, in groups that all work the same way: `GET` says how the group is, some have views that take a question, and an action
either is done at once (`result`, the state after it) or begins a job (`job`). `hello.capabilities` names the groups this box serves.

| Group | Views | Actions (`target`; `args`) |
|---|---|---|
| `addons` | `check?folder=` (what is installed, or the addons written in a folder) | `install`, `update`, `remove`, `use` (`version`), `create` (`folder`) (the addon); `repair`: what `check` found broken |
| `logins` | | `start`, `cancel`, `disconnect` (the agent); `code` (`code`); `api_key` (`key`, `variable`); `endpoint` (`url`, `model`, `key`) |
| `stacks` | `review?project=`, `info?folder=`, `recipes`, `check` | `setup`, `gc`; `init` (the folder; `recipe`), `add_packages`, `remove_packages` (the project; `packages`, `build`); `trust`, `untrust`, `build`, `upgrade` (the project); `remove_orphan` (the folder) |
| `packages` | `search?q=` | `add`, `remove`, `update`, `refresh` (`packages`) |
| `containers` | | `prune` (`stopped`, `dangling`, `unused`, `volumes`, `all`); `remove` (`image`, `container`, `volume`; `names`); `service` (`on-demand`, `always`) |
| `storage` | | `clean` (`containers`, `nix`, `worktrees`, `caches`, `agents`, `safe`) |
| `models` | `search?q=`, `files?repository=` | `add` (the file; `name`), `fetch`, `remove`, `tune`, `parameters`, `parameters_reset` (the model); `use` (`model`, `device`, `context`, `idle`, `vision`); `unload`; `headroom` (`mb`); `engine_update` (`version`), `engine_reset` (the engine) |
| `mcp` | `registry?q=`, `probe?url=` | `add`, `edit` (the server; `config`, `secrets`); `enable`, `disable`, `remove`, `test`, `logout`; `secret` (`key`, `value`); `login` (`return_to`), `login_finish` (`state`, `code` or `error`) |
| `browser` | `activity?since=` | `start`, `stop`; `mode` (`shared`, `isolated`); `settings` (`idle_minutes`, `profile`); `open_tab` (the address), `close_tab` (the tab) |
| `power` | `host?mode=&min_sleep_s=` | `hold` (`for_s`, `why`), `wake` (`at` or `in_s`; `session`, `text`), `wait` (`for_s`, `every_s`, `pid`, `session`, `why`), `release`: the target is the name of what is asked, null for a new one or, to release, for all; `agent` (a session; what its hooks say); `prepare`, `abort`, `resumed` (for the machine that runs the box) |
| `previews` | `address?port=`, `routes` (for the gateway) | `share` (the port; `name`), `stop` (the port, or null for all), `prune` (those nobody listens on); `domain_add`, `domain_remove` (the domain). The page of an installed addon is none of them: its port is refused (`page_of_the_box`), and stays when all are stopped |
| `pages` | `connect?addon=` | `share`: the address of the page of an addon, again; `pair`: a link that lets one device in, which is a password; `restart`; `connect`: reach it from another machine by the way of its maker (the view `connect` has what the person does next), `disconnect`: turn that off, or stop a sign-in (the addon) |
| `worktrees` | `status?worktree=`, `diff?worktree=&file=`, `old?days=`, `place` (the folder they are in) | `create` (the repository; `base`, `branch`); `adopt` (a worktree another program made; `base`; `onto`: nobody worked in it yet, and it begins at that branch); `commit` (`session`; `then`: merge it after, with the options of `merge`), `resolve` (`session`), `cancel_merge`; `merge` (`squash`, `clean`, `verify`, `push`), `sync` (`rebase`), `remove` (`force`), `tidy` (the worktree, by its path or its `worktree_id`) |
| `repositories` | `status?path=`, `check?path=` | `merge_all` (as `merge`), `verify` (`push`), `push`, `fix_push`, `commit`, `pull`, `undo_merge` (the main checkout) |
| `screens` | `text?session=&lines=`, `asked?session=`, `links?session=` | `keys` (`text`), `answer` (`decision`: `allow`, `deny`), `focus` (`by`) (the session); `redact` (`text`) |
| `agents` | | |
| `files` | `stat?path=&in=`, `list?path=&in=`, `text?path=&in=`, `find?in=&q=` | `keep_image` (`data`) |
| `show` | | `url`, `file` (what is to be shown) |
| `clients` | `kept?client=` | `keep` (the client; `revision`, `value`) |
| `traces` | | `write` (`voice`, `touch`, `browser`, `terminal`; `entries`) |
| `overview` | `system` | |
| `folders` | `in?path=` | `create` (`git`), `used` (the folder) |
| `box` | `updates`, `about` | `restart`, `reset`, `release`, `update`, `rebuild` (`from`, `no_cache`); `check`; `updates` (`auto`, `skip`) |
| `settings` | | `set` (`revision`, `values`) |
| `usage` | itself: `since`, `by`, `days`, `folder` | |

A job goes on whoever looks, and is known for some time after it ended. When the box restarts under it, it ends as `failed`, `interrupted`, except
those that restart the box, which end as done when it is back. `group.changed` says that a group is to be read again, after a job of it too.

**Settings.** `settings` shows each setting of the box with its `type` (`toggle`, `choice`, `number`, `text`), its `value`, its `default`, where the value came
`from` (`box`, `host`, `default`), what it takes (`choices`, `min`, `max`, `rule`, `empty`) and its `effect`: when a change counts (`now`, `next`: what starts
after it, `chat`, `addons`, `voice`: that part starts again, `host`: only the host changes it). A write is all or nothing and carries the `revision` it read:
one made over an older one is refused (`changed_meanwhile`), to be read again. `null` gives a setting back to the host. The answer has the `jobs` a change
began and what did not start again (`failed`). The settings of a bot are the bot's (`bots-v1`).

**Worktrees.** An agent makes the commits and resolves the conflicts (`commit` and `resolve` write to it); the box merges, syncs and removes. A merge that
waits for its agent (`waiting`) is made once a turn of it ends with everything committed, after a restart of the box too, and is told as `worktree.merged` or
`worktree.merge_failed`. What comes after a merge (`verify`, `push`) says in `after.by` who does it: `agent` (the one at work in the main checkout), `box`
(a job) or `nobody` (the project says no check). `repositories/check` says who is at work where a new agent would start (`here`), and in the other checkouts of
that repository (`beside`).

**Screens.** What each session shows (`screen`), for a list; the channel `screens` gives it as it changes. The other views are for who reads and does not look: a program, a bot, a command. `text` gives it as text and `asked` the last messages of the person there, both with
the secrets removed; `links` says where the links of its last answers go, which a terminal drawn again from its history no longer knows. `answer` presses the keys with which the agent of a terminal allows or denies (`no_answer_keys` when it says none);
 `redact` removes them from any other text by the same rule. `keys` types as at the keyboard, with `{Enter}`, `{Esc}`, `{C-c}`, `{Up}` for the keys that are no letters: a message to an
agent goes by `messages`, which knows whether it can listen. `overview` is the box in one look: the folders with work in them, who works in each, and the worktrees nobody is in.
A program that names a session after its work says so (`title_by`), and a name a person gave stays.
`focus` puts a session in front of the person: every client may follow it, and `by` is a word of the client's own by which it knows itself again.

**A terminal** has a socket of its own (`sessions/ID/terminal`), with `?cols=&rows=` of the window, `history=` (lines, 10000 at most), `client=` (a name the client keeps while it is open) and `mode=`:
`active` (the person opened it: it takes the size and comes in front), `background`, or `again` (a socket that comes back: it takes nothing from who is in use). Binary messages are the bytes of the terminal, both ways. A terminal has one size;
who types or claims has it, the others are told (`owner`) and draw that size. A slow client is waited for, and holds nobody else. When the session goes on in a chat the socket says `closed`.

**Files.** `files` reads, and never writes but the pictures a person pastes for an agent (`keep_image` gives the `path` to name). A path may begin with `~`, or be relative to `in`. A page made by somebody else is given in a sandbox of the browser. `show` asks
whoever looks at the box to open an address or a file (`show.asked`), and says how many had the box before them (`seen_by`).

**What a client keeps.** `clients` keeps one JSON (256 KB) for each client that wants the same on every device, the order of its list for example; the box does not read it. A write carries the `revision` it read, as those of the settings. `traces` keeps the
last lines a client wrote about itself, for who looks for what went wrong.

**Sleep.** A box in a machine of its own may be suspended while nobody needs it. `power` says what keeps it awake and what it must wake for. Who works without a session
of an agent says so (`hold`) and says it again before `for_s` is over: a hold of somebody who died ends by itself, and the same name takes the place of the one before.
Who must act at a time asks for it (`wake`): with a `session` and a `text` the box says it there at that time, once, even if it slept over it; without them it is only awake.
A timer of a program stands still while the box sleeps, so a deadline is compared with the clock of the wall. `session` is a session's id or the address of its terminal or chat,
which a program finds in `HC_TERMINAL_ID`. `box.resumed` tells that the box slept and is back: `slept_from` is the last moment before it.

**Previews.** A server of the box is reached from outside only once its port is shared. `previews` lists the shared ports and the servers found in the repositories, each asked
when the list is read. The gateway takes a request to its port by `routes`, read again when `group.changed` says so. The box's own pages are reached at `hosts`: a client that is at
one of them, or at home, may show a preview in a frame.

A secret (a key, a code, the value of an MCP secret) can be written and never read.

## Rules

Those of [../README.md](../README.md), and:

- **Every request that changes something has a name and an author** (`request`). The same name asked again gets the first answer (`repeated: true`) and
  does nothing twice; the same name with another body is refused (`request_reused`). The events it causes carry it.
- **The author is a record, not a permission.** Everything in the box runs as one user and could claim any name. For what comes from outside, the gateway
  writes the device.
- **Ids are unique in the world** and never used again.
- **No absolute path.** A place is relative to the session's folder, to the home folder or to the box (`place`).
- **Every session says where it runs** (`environment`), today always `{"id": "box", "kind": "box"}`. A client shows a kind it does not know as any other session.
- **Open words.** `client`, `kind` of an environment, `code`, agents, capabilities and event types grow. What a client does not know it ignores or
  shows plainly; it never stops on it.
- **The box knows no bot by name**, the Sysop included. A service names what it owns (`owner`), says whether people see it among the agents (`listed`)
  and acts by the same calls as every client. A second kind of bot that needs a change here means that the contract is wrong.
- **Opening a session never waits** for a bot, a model or the agent.
- **A request that no person caused** (a timer of an open page) carries the mark of power-v1 (`X-SwarmBox-Background: 1`), so that it does not keep a box
  awake. A client tells a box that sleeps, one that is waking and a lost connection apart.

## Not here yet

- How a client learns that the Sysop is still preparing the context of a repository, and the bots themselves: `bots-v1`.
