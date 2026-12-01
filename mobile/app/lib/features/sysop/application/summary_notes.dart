import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../../agents/application/agent_cards.dart';
import '../domain/sysop_home.dart';

/// How many folded lines the conversation keeps.
const summaryNotesKept = 20;

/// Live `sysop.notify` notices received from the box's event stream (1.6).
final sysopNoticesProvider = NotifierProvider<SysopNoticesNotifier, List<SysopNotice>>(SysopNoticesNotifier.new);

class SysopNoticesNotifier extends Notifier<List<SysopNotice>> {
  final Set<String> _seenSeqs = {};

  @override
  List<SysopNotice> build() {
    final link = ref.watch(boxLinkProvider);
    _seenSeqs.clear();
    if (link != null) {
      final sub = link.notifications.listen(_take);
      ref.onDispose(() => unawaited(sub.cancel()));
    }
    return const [];
  }

  void _take(SysopNotification event) {
    final seqKey = event.seq.toString();
    if (!_seenSeqs.add(seqKey)) return;
    final notice = SysopNotice(
      text: event.notify.text,
      level: switch (event.notify.level) {
        wire.NotifyLevel.ok => NoticeLevel.ok,
        wire.NotifyLevel.warn => NoticeLevel.warn,
        wire.NotifyLevel.urgent => NoticeLevel.urgent,
        wire.NotifyLevel.unknown => NoticeLevel.unknown,
      },
      at: event.at,
      seq: seqKey,
    );
    final all = [...stateOrEmpty, notice];
    state = all.length > summaryNotesKept ? all.sublist(all.length - summaryNotesKept) : all;
  }

  List<SysopNotice> get stateOrEmpty => stateOrNull ?? const [];
}

/// The conversation's folded sysop lines (sysop-first-design §5): when an agent's summary arrives with attention
/// `waiting`, `failed` or `review`, one line, once per summary (its `at`). Made in the app from the state's changes;
/// the summaries already there when the box is first read are its starting point, not news.
final summaryNotesProvider = NotifierProvider<SummaryNotesNotifier, List<SummaryNote>>(SummaryNotesNotifier.new);

class SummaryNotesNotifier extends Notifier<List<SummaryNote>> {
  /// The `at` of the last summary seen, by agent.
  final Map<String, DateTime> _seen = {};
  bool _started = false;

  @override
  List<SummaryNote> build() {
    ref.watch(boxLinkProvider); // a new box starts over
    _seen.clear();
    _started = false;
    ref.listen(boxSnapshotProvider, (_, next) {
      final snapshot = next.value;
      if (snapshot != null) _take(snapshot);
    }, fireImmediately: true);
    return const [];
  }

  void _take(wire.Snapshot snapshot) {
    final fresh = <SummaryNote>[];
    for (final a in snapshot.agents) {
      final s = a.summary;
      if (s == null || _seen[a.agentId] == s.at) continue;
      _seen[a.agentId] = s.at;
      if (!_started) continue;
      final card = agentCard(a);
      final summary = card.summary!;
      if (!summary.needsYou) continue;
      fresh.add(SummaryNote(agent: card, text: summary.firstSentence, attention: summary.attention, at: s.at));
    }
    _started = true;
    if (fresh.isEmpty) return;
    final all = [...stateOrEmpty, ...fresh]..sort((a, b) => a.at.compareTo(b.at));
    state = all.length > summaryNotesKept ? all.sublist(all.length - summaryNotesKept) : all;
  }

  List<SummaryNote> get stateOrEmpty => stateOrNull ?? const [];
}
