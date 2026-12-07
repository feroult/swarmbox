import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/demo_link.dart';
import '../../../core/connection/paired_link.dart';
import '../domain/sysop_activity.dart';

/// Where the sysop's activity comes from (m-v1 1.14, `sysop.activity`): a paired box through its session, or the demo
/// box. The box's refusals arrive as `LinkRefusal` with their code (`confirm_required`, `no_such_note`…).
abstract interface class ActivitySource {
  Future<SysopActivity> read();

  /// Pauses, resumes or cancels [automationId]; a cancel sends `confirm: true`: the screen confirmed it first.
  Future<void> automation(String automationId, AutomationAction action);

  /// Deletes the note [name], with `confirm: true`: the screen confirmed it first.
  Future<void> deleteNote(String name);
}

/// A paired box's activity, through its session (signed writes, no step-up: the scope is `goal`).
class BoxActivitySource implements ActivitySource {
  BoxActivitySource(this._link);

  final PairedLink _link;

  @override
  Future<SysopActivity> read() async {
    final (events, automations, notes) = await (
      _link.activity((s) => s.sysopEvents()),
      _link.activity((s) => s.automations()),
      _link.activity((s) => s.sysopNotes()),
    ).wait;
    return activityOf(events, automations, notes);
  }

  @override
  Future<void> automation(String automationId, AutomationAction action) =>
      _link.activity((s) => s.automationAction(automationId, wireAction(action)));

  @override
  Future<void> deleteNote(String name) => _link.activity((s) => s.deleteSysopNote(name));
}

/// The demo box's activity, acted out in memory.
class DemoActivitySource implements ActivitySource {
  DemoActivitySource(this._link);

  final DemoLink _link;

  @override
  Future<SysopActivity> read() async => activityOf(
    await _link.activity((b) => b.sysopEvents()),
    await _link.activity((b) => b.automations()),
    await _link.activity((b) => b.sysopNotes()),
  );

  @override
  Future<void> automation(String automationId, AutomationAction action) =>
      _link.activity((b) => b.automationAction(automationId, wireAction(action), confirm: action.destructive));

  @override
  Future<void> deleteNote(String name) => _link.activity((b) => b.deleteSysopNote(name, confirm: true));
}

wire.AutomationAction wireAction(AutomationAction a) => switch (a) {
  AutomationAction.pause => wire.AutomationAction.pause,
  AutomationAction.resume => wire.AutomationAction.resume,
  AutomationAction.cancel => wire.AutomationAction.cancel,
  AutomationAction.restore => wire.AutomationAction.restore,
};

/// The box's three lists as the Activity view's values: events newest first, automations and notes in the box's order;
/// what this app does not know (a newer kind or state) is kept as `other` or left out.
SysopActivity activityOf(wire.SysopEventList events, wire.AutomationList automations, wire.SysopNoteList notes) =>
    SysopActivity(
      events: [for (final e in events.events.reversed) _event(e)],
      automations: [
        for (final a in automations.automations)
          if (_kind(a.kind) case final kind? when _state(a.state) != null)
            Automation(
              id: a.id,
              kind: kind,
              state: _state(a.state)!,
              description: a.description,
              prompt: a.prompt,
              runs: a.runs,
              nextAt: a.nextAt,
              lastAt: a.lastAt,
              endedAt: a.endedAt,
              agentId: a.agentId,
              why: a.why,
              name: a.name,
              about: a.about,
              pausedBy: switch (a.pausedBy) {
                wire.AutomationPausedBy.user => AutomationPausedBy.user,
                wire.AutomationPausedBy.sysop => AutomationPausedBy.sysop,
                wire.AutomationPausedBy.phone => AutomationPausedBy.phone,
                wire.AutomationPausedBy.brain => AutomationPausedBy.brain,
                wire.AutomationPausedBy.unknown || null => null,
              },
              maxRuns: a.maxRuns,
              failedRuns: a.failedRuns ?? 0,
            ),
      ],
      notes: [for (final n in notes.notes) SysopNote(name: n.name, preview: n.preview, updatedAt: n.updatedAt)],
    );

SysopEvent _event(wire.SysopEventItem e) => SysopEvent(
  id: e.id,
  kind: switch (e.kind) {
    wire.SysopEventKind.autoname => SysopEventKind.autoname,
    wire.SysopEventKind.autocontext => SysopEventKind.autocontext,
    wire.SysopEventKind.notify => SysopEventKind.notify,
    wire.SysopEventKind.automation => SysopEventKind.automation,
    wire.SysopEventKind.other || wire.SysopEventKind.unknown => SysopEventKind.other,
  },
  at: e.ts,
  text: e.text,
  agentId: e.agentId,
  repo: e.repo,
  phase: e.phase,
  level: switch (e.level) {
    wire.NotifyLevel.warn => SysopNotifyLevel.warn,
    wire.NotifyLevel.urgent => SysopNotifyLevel.urgent,
    wire.NotifyLevel.ok || wire.NotifyLevel.unknown => SysopNotifyLevel.ok,
    null => null,
  },
  automationId: e.automationId,
  error: e.error,
  took: e.tookMs == null ? null : Duration(milliseconds: e.tookMs!),
);

AutomationKind? _kind(wire.AutomationKind k) => switch (k) {
  wire.AutomationKind.schedule => AutomationKind.schedule,
  wire.AutomationKind.trigger => AutomationKind.trigger,
  wire.AutomationKind.unknown => null,
};

AutomationState? _state(wire.AutomationState s) => switch (s) {
  wire.AutomationState.active => AutomationState.active,
  wire.AutomationState.paused => AutomationState.paused,
  wire.AutomationState.ended => AutomationState.ended,
  wire.AutomationState.unknown => null,
};
