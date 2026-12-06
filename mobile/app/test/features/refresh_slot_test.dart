import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/feedback/haptics.dart';
import 'package:swarmbox/features/common/presentation/screen_frame.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';

import '../support/app_harness.dart';
import '../support/fakes.dart';

/// Mobile plan M79: every list screen that is not live pulls to refresh through the same slot, says when it was read
/// at the end of its list, and is felt when the pull is done.
Future<RecordingHaptics> _open(WidgetTester tester, String path) async {
  final felt = RecordingHaptics();
  await pumpDemoApp(tester, overrides: [hapticEngineProvider.overrideWithValue(felt)]);
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(path);
  await tester.pumpAndSettle();
  return felt;
}

Future<void> _pull(WidgetTester tester) async {
  await tester.fling(find.byType(Scrollable).first, const Offset(0, 400), 1000);
  await tester.pumpAndSettle();
}

void main() {
  final lists = {
    'the Box hub': Routes.box,
    'Previews': Routes.previews,
    'Usage': Routes.usage,
    'Browse': Routes.filesBrowseAt('~/shop-api/src'),
    'a worktree': Routes.worktree('wt_retry-jitter'),
    'Connection': Routes.connection,
  };
  for (final MapEntry(key: name, value: path) in lists.entries) {
    testWidgets('$name: a refresh slot, and the time it was read at the end of its list', (tester) async {
      await _open(tester, path);
      expect(find.byType(RefreshSlot), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('refresh-stamp')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const Key('refresh-stamp')), findsOneWidget);
    });
  }

  testWidgets('a finished pull is felt as a light tap', (tester) async {
    final felt = await _open(tester, Routes.previews);
    await _pull(tester);
    expect(felt.played, [SbHaptic.light]);
  });

  testWidgets('a live screen (home) has no time line', (tester) async {
    await _open(tester, Routes.sysop);
    expect(find.byKey(const Key('refresh-stamp')), findsNothing);
  });
}
