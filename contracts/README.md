# Contracts: what the box and the app agree on

The Mobile API `/m/v1` as files that tests read on both sides. The prose that explains it is in
[mobile/docs/architecture/04-contracts.md](../mobile/docs/architecture/04-contracts.md) (REST, errors, events) and
[05-realtime-and-offline.md](../mobile/docs/architecture/05-realtime-and-offline.md) (the journal, resume); the data model
is [03-data-model.md](../mobile/docs/architecture/03-data-model.md). Where a schema and the prose differ, the schema is the
contract and the prose is fixed in the same change.

```
contracts/
└── m-v1/
    ├── schemas/          JSON Schema (draft 2020-12), one file per message or shared type, $id under
    │                     https://swarmbox.dev/contracts/m-v1/ (an identifier: nothing is fetched)
    └── examples/<name>/  messages that <name>.schema.json accepts, one case per file
        └── invalid/      messages it must refuse: each proves a rule of the schema
```

## Who checks what

| Side | Checks | Where |
|---|---|---|
| The contract itself | every example is valid against its schema, every `invalid/` example is refused, every message schema has examples, every schema has its `$id` | `mobile/packages/swarmbox_protocol/test/contracts_test.dart`, run by `sh mobile/scripts/check.sh` and CI |
| The app | every example parses into its model; unknown fields and values never crash it | `swarmbox_protocol`'s model tests |
| The box | every `/m/v1` response and event the gateway produces is valid against its schema | the gateway's tests, from wave 3 ([plan](../mobile/docs/plan.md)) |

A change here fails both sides in the same commit when one of them no longer agrees.

## The rules

- **The schemas are the producer's contract, strict.** Objects are closed (`additionalProperties: false`), enums are closed,
  required fields are required: the box may send only what is written here. A box test catches a field nobody wrote down.
- **The app reads tolerantly anyway** (03 §3.3): a field it does not know is ignored, an enum value it does not know is kept
  as `unknown` with its raw text, an event type it does not know is kept and not shown. That is what lets an older app talk
  to a newer box.
- **A minor version only adds** (04 §4.5): a new optional field, a new enum value, a new event type, a new endpoint. Each
  addition updates the schema here and `api_version`'s minor. A field is never repurposed; a removal is announced in
  `/meta` `deprecations` first and happens only in a new major (`/m/v2`).
- **Names are snake_case on the wire, ids are strings, times are RFC 3339 in UTC with a `Z`.**
- **Examples are realistic and redacted.** They read like a real box (the agents, repositories and texts of the design's
  screens), with no real secret, path or name of a person.
- **A change to this folder is its own step**, reviewed before the code on either side that uses it.
