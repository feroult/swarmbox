import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/box_clock.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../domain/activity.dart';

/// Screen 09 from the linked box; null without one. Made from screen 04's state, so the bell's count and Needs you
/// always agree.
final activityProvider = Provider<Activity?>((ref) {
  final home = ref.watch(sysopHomeProvider);
  if (home == null) return null;
  // Today is the phone's own day; only the date is watched, not every second.
  final day = ref.watch(
    boxNowProvider.select((now) {
      final local = now.toLocal();
      return DateTime(local.year, local.month, local.day);
    }),
  );
  bool isToday(DateTime at) {
    final local = at.toLocal();
    return local.year == day.year && local.month == day.month && local.day == day.day;
  }

  return Activity(
    held: [
      for (final t in home.turns)
        if (t.held != null) t.held!,
    ],
    questions: [
      for (final t in home.turns)
        if (t.question != null) t.question!,
    ],
    agents: home.agentsInNeed,
    today: [
      for (final t in home.turns.reversed)
        if (isToday(t.createdAt)) t,
    ],
    hasSysop: home.hasSysop,
    sysopActivity: home.sysopActivity,
    sentence: home.sysopSentence,
    autonomy: home.autonomy,
  );
});
