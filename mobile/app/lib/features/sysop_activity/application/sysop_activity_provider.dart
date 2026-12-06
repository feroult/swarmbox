import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/box_link.dart';
import '../../../core/connection/demo_link.dart';
import '../../../core/connection/paired_link.dart';
import '../../../core/feedback/haptics.dart';
import '../../sysop/application/commands.dart' show CommandFailure, CommandFailureKind, failureOf;
import '../data/activity_source.dart';
import '../domain/sysop_activity.dart';

/// The linked box's sysop activity, or null where it has none: a paired box of m-v1 1.14 serves it behind its
/// `sysop.activity` capability; the demo box acts it out.
final activitySourceProvider = Provider<ActivitySource?>((ref) {
  ref.watch(boxLinkStatusProvider); // the capabilities arrive with the box's meta, after the link
  final link = ref.watch(boxLinkProvider);
  if (link == null || !link.capabilities.contains(BoxCapability.sysopActivity)) return null;
  return switch (link) {
    PairedLink() => BoxActivitySource(link),
    DemoLink() => DemoActivitySource(link),
    _ => null,
  };
});

/// Whether the conversation offers its Activity view.
final sysopActivityServedProvider = Provider<bool>((ref) => ref.watch(activitySourceProvider) != null);

/// The events, automations and notes, read together; read again by a pull, a write, or the view opening.
final sysopActivityProvider = FutureProvider.autoDispose<SysopActivity>((ref) async {
  final source = ref.watch(activitySourceProvider) ?? (throw const CommandFailure(CommandFailureKind.refused));
  try {
    return await source.read();
  } on LinkRefusal catch (r) {
    throw CommandFailure(failureOf(r.code));
  }
});

/// The Activity view's writes: each one confirmed by the screen when it destroys something, felt as a haptic when the
/// box took it, and followed by a fresh read.
final sysopActivityCommandsProvider = Provider<SysopActivityCommands>(SysopActivityCommands.new);

class SysopActivityCommands {
  SysopActivityCommands(this._ref);

  final Ref _ref;

  Future<void> automation(String automationId, AutomationAction action) =>
      _write((s) => s.automation(automationId, action));

  Future<void> deleteNote(String name) => _write((s) => s.deleteNote(name));

  Future<void> _write(Future<void> Function(ActivitySource s) write) async {
    final source = _ref.read(activitySourceProvider) ?? (throw const CommandFailure(CommandFailureKind.refused));
    try {
      await write(source);
    } on LinkRefusal catch (r) {
      _ref.invalidate(sysopActivityProvider); // what the box has now (it may have ended, or gone)
      throw CommandFailure(failureOf(r.code));
    }
    _ref.read(hapticsProvider).medium();
    _ref.invalidate(sysopActivityProvider);
  }
}
