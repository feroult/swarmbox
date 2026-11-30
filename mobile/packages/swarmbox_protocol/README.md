# swarmbox_protocol

The contract between the SwarmBox app and the box's Mobile API `/m/v1`, in pure Dart: the models of
[contracts/m-v1](../../../contracts/README.md) (explained in [04-contracts.md](../../docs/architecture/04-contracts.md)).

- **Messages:** `BoxMeta` (`GET /meta`), `Snapshot` (`GET /snapshot`), `ErrorResponse`, `BoxEvent` (a journalled event,
  whose `data` is the sealed `EventData`: one case per type, `UnknownEvent` for a type this app does not know) and
  `ControlFrame` (hello, reset, ping, pong, presence, ack).
- **Wire types:** `Seq` (`<epoch>:<n>`, with `next` and `isFollowedBy` for gap detection), RFC 3339 UTC times.
- **Tolerant:** unknown fields are ignored and unknown enum values read as `unknown`; a known message that breaks its
  schema throws a `CheckedFromJsonException` naming the field.

Models are freezed + json_serializable (`build.yaml`); after a change run `sh ../../scripts/gen.sh` and commit what it
writes. Tests: `flutter test` here. `contracts_test.dart` checks the contract itself; `models_test.dart` reads every
example and writes it back unchanged.
