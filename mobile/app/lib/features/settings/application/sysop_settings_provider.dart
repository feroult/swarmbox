import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../../../core/feedback/haptics.dart';
import '../../admin/application/admin_provider.dart' show speaksAtLeast;
import '../../sysop/application/commands.dart' show CommandFailure, CommandFailureKind, failureOf;
import '../domain/sysop_settings.dart';
import 'sysop_config.dart';

/// The sysop's settings of 1.14 (brain, model, countdown, auto-name, auto-context, summaries), from the box's meta;
/// null where the box says none of them (a box before 1.14, the Studio's view). Read again after each change.
final sysopSettingsProvider = Provider<SysopSettings?>((ref) {
  final link = ref.watch(boxLinkProvider);
  ref.watch(boxLinkStatusProvider); // the meta arrives with the link's first answer, and again after a drop
  ref.watch(_settingsReadProvider);
  final s = link?.meta.sysop;
  if (link == null || s == null) return null;
  if (s.brain == null &&
      s.model == null &&
      s.countdown == null &&
      s.autoname == null &&
      s.autocontext == null &&
      s.summaries == null) {
    return null;
  }
  return SysopSettings(
    brain: s.brain,
    model: s.model,
    countdown: s.countdown,
    autoname: s.autoname,
    autocontext: s.autocontext,
    summaries: switch (s.summaries) {
      wire.SummariesMode.auto => SummariesChoice.auto,
      wire.SummariesMode.on => SummariesChoice.always,
      wire.SummariesMode.off => SummariesChoice.never,
      wire.SummariesMode.unknown || null => null,
    },
    brains: _autoFirst(s.brains),
    models: _autoFirst(s.models),
    editable: ref.watch(canEditAutonomyProvider) && speaksAtLeast(link.meta.apiVersion, 1, 14),
  );
});

/// Bumped after a change: the link's meta says it now.
final _settingsReadProvider = NotifierProvider<_Bump, int>(_Bump.new);

class _Bump extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

List<String> _autoFirst(List<String>? choices) => [
  if (choices?.contains(autoChoice) ?? false) autoChoice,
  ...?choices?.where((c) => c != autoChoice),
];

/// Changes the sysop's settings (`PATCH /m/v1/sysop/config`, 1.14).
final sysopSettingsWriterProvider = Provider<SysopSettingsWriter>(SysopSettingsWriter.new);

class SysopSettingsWriter {
  SysopSettingsWriter(this._ref);

  final Ref _ref;

  Future<void> brain(String brain) => _send(wire.UpdateSysopConfigRequest(brain: brain));

  Future<void> model(String model) => _send(wire.UpdateSysopConfigRequest(model: model));

  Future<void> countdown(int seconds) => _send(wire.UpdateSysopConfigRequest(countdown: seconds));

  Future<void> autoname({required bool on}) => _send(wire.UpdateSysopConfigRequest(autoname: on));

  Future<void> autocontext({required bool on}) => _send(wire.UpdateSysopConfigRequest(autocontext: on));

  Future<void> summaries(SummariesChoice choice) => _send(
    wire.UpdateSysopConfigRequest(
      summaries: switch (choice) {
        SummariesChoice.auto => wire.SummariesMode.auto,
        SummariesChoice.always => wire.SummariesMode.on,
        SummariesChoice.never => wire.SummariesMode.off,
      },
    ),
  );

  /// Sends [request]; on success, the settings are read again and a haptic says it. Throws a [CommandFailure] the
  /// screen can say.
  Future<void> _send(wire.UpdateSysopConfigRequest request) async {
    final link = _ref.read(boxLinkProvider) ?? (throw const CommandFailure(CommandFailureKind.unreachable));
    try {
      await link.updateSysopSettings(request);
    } on LinkRefusal catch (r) {
      throw CommandFailure(failureOf(r.code));
    }
    _ref.read(_settingsReadProvider.notifier).bump();
    _ref.read(hapticsProvider).selection();
  }
}
