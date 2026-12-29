# Contracts: what the box and the app agree on

The Mobile API `/m/v1` as files that tests read on both sides. [power-v1/](power-v1/README.md) is another one: what a host
that runs the box in a virtual machine asks it before suspending the VM. The prose that explains `/m/v1` is in
[mobile/docs/architecture/04-contracts.md](../mobile/docs/architecture/04-contracts.md) (REST, errors, events) and
[05-realtime-and-offline.md](../mobile/docs/architecture/05-realtime-and-offline.md) (the journal, resume); the data model
is [03-data-model.md](../mobile/docs/architecture/03-data-model.md). Where a schema and the prose differ, the schema is the
contract and the prose is fixed in the same change.

[box-v1/](box-v1/README.md) is a draft that nothing serves yet: the one API of the box for every client. It takes the place of
`/m/v1` when the core refactor lands ([design/core](../design/core/README.md)).

```
contracts/
├── box-v1/               the box for every client, a draft (box-v1/README.md)
├── power-v1/             may the box sleep now (power-v1/README.md)
└── m-v1/
    ├── schemas/          JSON Schema (draft 2020-12), one file per message or shared type, $id under
    │                     https://swarmbox.dev/contracts/m-v1/ (an identifier: nothing is fetched)
    ├── examples/<name>/  messages that <name>.schema.json accepts, one case per file
    │   └── invalid/      messages it must refuse: each proves a rule of the schema
    └── vectors/          cryptographic test vectors both sides verify
```

## Who checks what

| Side | Checks | Where |
|---|---|---|
| The contract itself | every example is valid against its schema, every `invalid/` example is refused, every message schema has examples, every schema has its `$id` | `mobile/packages/swarmbox_protocol/test/contracts_test.dart`, run by `sh mobile/scripts/check.sh` and CI |
| The app | every example reads into its model and writes back unchanged; unknown fields, values and event types never crash it | `mobile/packages/swarmbox_protocol/test/models_test.dart` |
| The box | every `/m/v1` response and event the gateway produces is valid against its schema | the gateway's tests, from wave 3 ([plan](../mobile/docs/plan.md)) |

A change here fails both sides in the same commit when one of them no longer agrees.

## The rules

- **The schemas are the producer's contract, strict.** Objects are closed (`additionalProperties: false`), enums are closed,
  required fields are required: the box may send only what is written here. A box test catches a field nobody wrote down.
- **The app reads tolerantly anyway** (03 §3.3): a field it does not know is ignored, an enum value it does not know reads
  as `unknown`, an event type it does not know is kept whole (its type and data) and not shown. That is what lets an older
  app talk to a newer box.
- **Nothing has two spellings.** A field that may be null is required: it is always sent, `null` when there is no value. A
  field that may be missing (`meta.sysop`, `error.details`, the keys of an event's `subject`) is never `null`. So every
  message reads and writes back to the same text, which the app's round-trip test checks.
- **A minor version only adds** (04 §4.5): a new optional field, a new enum value, a new event type, a new endpoint. Each
  addition updates the schema here and `api_version`'s minor. A field is never repurposed; a removal is announced in
  `/meta` `deprecations` first and happens only in a new major (`/m/v2`).
- **Names are snake_case on the wire, ids are strings, times are RFC 3339 in UTC with a `Z`.**
- **Examples are realistic and redacted.** They read like a real box (the agents, repositories and texts of the design's
  screens), with no real secret, path or name of a person.
- **A change to this folder is its own step**, reviewed before the code on either side that uses it.

## Pairing and signing (06-auth-and-security §6.2, §6.3)

- **No code** (1.8): a `pair-request` pairs whatever reaches the box's web port. Through the tunnel that is someone the
  box's Cloudflare Access login let through (the box reads the `Cf-Access-Jwt-Assertion` header, checked against the
  team's keys and an audience the box was told, and keeps the e-mail on the device); otherwise it is the box's own host,
  where the Studio and its terminals open without a login anyway. The box is never published elsewhere, so a code would
  guard nothing the Studio leaves open. The app creates its key pair and sends `pair-request` once.
- Before 1.8 a pairing outside Access needed the one-time code of `swarmbox mobile pair` (`pair-offer`, `code`, the error
  `code_needed`); a 1.8 box ignores a `code` and never answers `code_needed`, and `/meta` lists `pair-request.code` in
  `deprecations`. `pair-offer` stays until `/m/v2`.
- The device key is **ECDSA P-256**. Its public key travels as SubjectPublicKeyInfo DER, base64url without padding.
- To log in, the app asks for a challenge and signs the UTF-8 bytes of `<nonce>.<device_id>.<box_id>` with **ECDSA
  P-256 / SHA-256**. The signature travels as **IEEE P1363** (`r ‖ s`, 64 bytes), base64url without padding: what
  WebCrypto makes, and what a DER signature is converted to.
- `vectors/auth-signature.json` is a signature both sides must verify, and a changed message they must refuse.

## Signed commands (1.3)

- A command (a goal, stop, an approval, an answer, a recording, a summary asked for) carries the device's access token
  **and** `X-SB-Signature: v1 ts=<unix seconds> key=<22 base64url characters, random> sig=<signature>`, and with step-up
  `step_up=1` after `key` (the app asked the platform's biometric or PIN; attested by the app in this version).
- The signed text is the UTF-8 of seven lines joined by `\n`: the method, the path with its query as sent, the SHA-256
  of the body in lower-case hex (of the empty string when there is none), the key, ts, the device_id and the box_id.
  ECDSA P-256 / SHA-256, IEEE P1363, base64url, with the device key.
- The box refuses a `ts` more than 60 s from its clock (`401 stale_signature`), a key it saw in the last 10 minutes
  (`409 idempotency_conflict`), a signature that is not the device's (`403 bad_signature`), and, for what needs it, no
  step-up (`403 step_up_required`).
- Step-up is attested by the app in this version: on a phone, the platform's biometric or PIN; on the web, where there is
  none, an explicit confirmation of the exact action. It is needed to allow a `high` risk and to `send` into a `blocked`
  agent (its dialog).
- `vectors/command-signature.json` is a command both sides must verify, and the same signature over a changed body they
  must refuse.

