/// The contract between the SwarmBox app and the box's Mobile API `/m/v1` (contracts/m-v1 at the repository root,
/// explained in mobile/docs/architecture/04-contracts.md). Pure Dart: no Flutter.
library;

export 'src/events/apply.dart';
export 'src/events/box_event.dart';
export 'src/events/event_data.dart';
export 'src/events/frame.dart';
export 'src/events/payloads.dart';
export 'src/events/terminal_frame.dart';
export 'src/models/admin.dart';
export 'src/models/agent.dart';
export 'src/models/auth.dart';
export 'src/models/box_settings.dart';
export 'src/models/briefing.dart';
export 'src/models/commands.dart';
export 'src/models/dialog.dart';
export 'src/models/enums.dart';
export 'src/models/error.dart';
export 'src/models/files.dart';
export 'src/models/folder.dart';
export 'src/models/goal.dart';
export 'src/models/meta.dart';
export 'src/models/parked.dart';
export 'src/models/pending.dart';
export 'src/models/previews.dart';
export 'src/models/snapshot.dart';
export 'src/models/sysop.dart';
export 'src/models/usage.dart';
export 'src/models/worktree.dart';
export 'src/models/worktree_detail.dart';
export 'src/models/writes.dart';
export 'src/version.dart';
export 'src/wire/converters.dart';
export 'src/wire/seq.dart';
