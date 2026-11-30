import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../../agents/application/agent_cards.dart';
import '../domain/sysop_home.dart';

/// How many folded lines the conversation keeps.
const summaryNotesKept = 20;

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
