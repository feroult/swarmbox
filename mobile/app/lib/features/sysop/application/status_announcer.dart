import 'dart:async' show unawaited;
import 'dart:ui' show FlutterView;

import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:flutter/widgets.dart' show AppLifecycleState, TextDirection, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../../../core/l10n/generated/app_localizations.dart';

/// A status change that a screen reader announces live while the app is in front (M24).
sealed class StatusAnnouncement {
  const StatusAnnouncement();

  /// The spoken sentence in the user's language.
  String speak(AppLocalizations l10n);
}

final class AgentBlockedAnnouncement extends StatusAnnouncement {
  const AgentBlockedAnnouncement(this.name);
  final String name;

  @override
  String speak(AppLocalizations l10n) => l10n.a11yAgentBlocked(name);
}

final class AgentFinishedAnnouncement extends StatusAnnouncement {
  const AgentFinishedAnnouncement(this.name);
  final String name;

  @override
  String speak(AppLocalizations l10n) => l10n.a11yAgentFinished(name);
}

final class AgentStuckAnnouncement extends StatusAnnouncement {
  const AgentStuckAnnouncement(this.name);
  final String name;

  @override
  String speak(AppLocalizations l10n) => l10n.a11yAgentStuck(name);
}

final class ApprovalArrivedAnnouncement extends StatusAnnouncement {
  const ApprovalArrivedAnnouncement(this.summary);
  final String summary;

  @override
  String speak(AppLocalizations l10n) => l10n.a11yApprovalArrived(summary);
}

/// Computes the status announcements caused by moving from [before] to [after].
///
/// Nothing is announced on the first snapshot ([before] == null): what was already there is not a change.
List<StatusAnnouncement> diffStatusAnnouncements(wire.Snapshot? before, wire.Snapshot? after) {
  if (before == null || after == null) return const [];
  final out = <StatusAnnouncement>[];

  final prevState = <String, wire.AgentState>{for (final a in before.agents) a.agentId: a.state};
  for (final a in after.agents) {
    if (a.kind == wire.AgentKind.shell) continue;
    final was = prevState[a.agentId];
    if (a.state == wire.AgentState.blocked && was != wire.AgentState.blocked) {
      out.add(AgentBlockedAnnouncement(a.title));
    } else if (a.state == wire.AgentState.done && was != null && was != wire.AgentState.done) {
      out.add(AgentFinishedAnnouncement(a.title));
    } else if (a.state == wire.AgentState.stalled && was != null && was != wire.AgentState.stalled) {
      out.add(AgentStuckAnnouncement(a.title));
    }
  }

  final prevApprovals = <String>{for (final a in before.pending.approvals) a.approvalId};
  for (final a in after.pending.approvals) {
    if (a.state != wire.ApprovalState.pending) continue;
    if (!prevApprovals.contains(a.approvalId)) {
      final summary = a.text.trim().isNotEmpty ? a.text.trim() : a.action;
      out.add(ApprovalArrivedAnnouncement(summary));
    }
  }

  return out;
}

/// Sink for screen-reader announcements; tests override it to capture what was spoken.
typedef AnnounceSink = void Function(FlutterView view, String message, TextDirection direction);

/// Sends a polite screen-reader announcement through Flutter's [SemanticsService].
void defaultAnnounceSink(FlutterView view, String message, TextDirection direction) {
  unawaited(SemanticsService.sendAnnouncement(view, message, direction));
}

final announceSinkProvider = Provider<AnnounceSink>((ref) => defaultAnnounceSink);

/// Tracks the previous snapshot and emits [StatusAnnouncement] batches whenever an agent blocks, finishes or goes quiet (stuck), or an
/// approval arrives while the app is in the foreground.
final statusAnnouncementBatchProvider = NotifierProvider<StatusAnnouncementBatchNotifier, List<StatusAnnouncement>>(
  StatusAnnouncementBatchNotifier.new,
);

class StatusAnnouncementBatchNotifier extends Notifier<List<StatusAnnouncement>> {
  wire.Snapshot? _last;

  @override
  List<StatusAnnouncement> build() {
    _last = null;
    ref.listen(boxLinkProvider, (_, _) => _last = null);
    ref.listen<AsyncValue<wire.Snapshot?>>(boxSnapshotProvider, (_, next) {
      final snap = next.value;
      if (snap == null) {
        _last = null;
        return;
      }
      final before = _last;
      _last = snap;
      if (before == null) return;
      final inFront =
          (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) == AppLifecycleState.resumed;
      if (!inFront) return;
      final events = diffStatusAnnouncements(before, snap);
      if (events.isNotEmpty) state = events;
    }, fireImmediately: true);
    return const [];
  }
}
