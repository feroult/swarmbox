import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../sysop/application/commands.dart';

/// What came of asking the sysop for a tab's summary: asked (it comes in a moment), or why it was not.
final class SummaryAsk {
  const SummaryAsk.asked() : failure = null;
  const SummaryAsk.failed(CommandFailureKind this.failure);

  /// Why it was not asked; null when it was.
  final CommandFailureKind? failure;
}

/// A tab's summary, asked for now: by the Lens's pull to refresh, or a screen reader's action on the summary. Null
/// until asked; the Lens's summary says what came of it.
final summaryAskProvider = NotifierProvider.autoDispose.family<SummaryAsker, SummaryAsk?, String>(SummaryAsker.new);

class SummaryAsker extends Notifier<SummaryAsk?> {
  SummaryAsker(this.agentId);

  final String agentId;

  @override
  SummaryAsk? build() => null;

  Future<void> ask() async {
    state = null;
    try {
      await ref.read(sysopCommandsProvider).requestSummary(agentId);
      if (ref.mounted) state = const SummaryAsk.asked();
    } on CommandFailure catch (f) {
      if (ref.mounted) state = SummaryAsk.failed(f.kind);
    }
  }
}
