# Contracts: what the blocks of the box and its clients agree on

JSON Schemas and examples that tests read on both sides. A client is anything that talks to the box: the Web Studio, the phone app, the command
line, T3 Code, a bot.

| Contract | Who serves it | What it covers |
|---|---|---|
| [box-v1/](box-v1/README.md) (draft) | the core of the box | sessions, conversations and what happened in the box |
| [bots-v1/](bots-v1/README.md) (draft) | the bots service | the bots of the box, the Sysop first: threads, approvals, routines, memory, settings |
| [gateway-v1/](gateway-v1/README.md) (draft) | the gateway | the box from outside: who asks, the paired devices, how one is told that it is needed |
| [voice-v1/](voice-v1/README.md) (draft) | the addon `voice` | speech to text |
| [power-v1/](power-v1/README.md) | `swarmbox power` | may the box sleep now: what a host asks before it suspends the machine |

```
contracts/<name>/
├── README.md             the calls and the rules of this one
├── schemas/              JSON Schema (draft 2020-12), one file per message or shared type, $id under
│                         https://swarmbox.dev/contracts/<name>/ (an identifier: nothing is fetched)
└── examples/<message>/   messages that <message>.schema.json accepts, one case per file
    └── invalid/          messages it must refuse: each proves a rule of the schema
```

## Who checks what

| Side | Checks | Where |
|---|---|---|
| The contract itself | every example is valid against its schema, every `invalid/` example is refused, every schema has examples and its `$id` | `box/tests/fast/test_contracts.py` |
| Who serves it | every answer and every event is valid against its schema; the requests are checked with the schemas themselves | the tests of each block |

A change here fails both sides in the same commit when one of them no longer agrees.

## The rules

- **The schemas are the producer's contract, strict.** Objects are closed (`additionalProperties: false`), enums are closed,
  required fields are required: the box may send only what is written here. A box test catches a field nobody wrote down.
- **A client reads tolerantly anyway**: a field it does not know is ignored, a value it does not know is shown plainly, an event type it does not
  know is kept and not shown. That is what lets an older client talk to a newer box.
- **Nothing has two spellings.** A field that may be null is required: it is always sent, `null` when there is no value. A field that may be
  missing is never `null`.
- **A minor version only adds**: a new optional field, a new value, a new event type, a new call. A field is never repurposed; a removal happens
  only in a new major. A draft may still change freely.
- **Names are snake_case on the wire, ids are strings, times are RFC 3339 in UTC with a `Z`.**
- **Examples are realistic and redacted**: no real secret, path or name of a person.
- **A change to this folder is its own step**, reviewed before the code on either side that uses it.
