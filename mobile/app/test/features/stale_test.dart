import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/core/feedback/haptics.dart';
import 'package:swarmbox/core/l10n/generated/app_localizations_en.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';

import '../support/app_harness.dart';
import '../support/fakes.dart';
import '../support/links.dart';

/// Offline, said once per screen and honestly (mobile plan M59).
void main() {
  final l10n = AppLocalizationsEn();

  void go(WidgetTester tester, String path) =>
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(path);

  String text(WidgetTester tester, Key key) {
    final widget = tester.widget(find.byKey(key));
    return switch (widget) {
      Text(data: final data?) => data,
      Text(textSpan: final span?) => span.toPlainText(),
      _ => throw StateError('not a text: $widget'),
    };
  }

  /// What a screen reader was told, in order.
  List<String> announcements(WidgetTester tester) {
    final said = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, (
      message,
    ) async {
      if (message case {'type': 'announce', 'data': {'message': final String words}}) said.add(words);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
        SystemChannels.accessibility,
        null,
      ),
    );
    return said;
  }

  testWidgets('the head says offline since when on one line, and the demo mark is a chip beside the name', (
    tester,
  ) async {
    await pumpDemoApp(tester, link: TestLink(health: LinkHealth.degraded));
    final sub = text(tester, const Key('head-sub'));
    expect(sub, startsWith(l10n.linkOfflineSince(designMoment.toLocal())));
    expect(sub, isNot(contains(l10n.demoBadge)));
    expect(find.byKey(const Key('head-mark')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('head-sub'))).maxLines, 1);
  });

  testWidgets('on a narrow phone the head drops the counts before it would wrap', (tester) async {
    await pumpDemoApp(tester, link: TestLink(health: LinkHealth.degraded), textScale: 1.6);
    tester.view.physicalSize = const Size(320 * 3, 844 * 3);
    await tester.pumpAndSettle();
    expect(text(tester, const Key('head-sub')), l10n.linkOfflineSince(designMoment.toLocal()));
  });

  testWidgets('home has one banner with Retry and Details, and Details opens Connection', (tester) async {
    await pumpDemoApp(tester, link: TestLink(health: LinkHealth.degraded));
    expect(find.byKey(const Key('link-banner-lost')), findsOneWidget);
    expect(find.byKey(const Key('link-retry')), findsOneWidget);
    await tester.tap(find.byKey(const Key('link-details')));
    await tester.pumpAndSettle();
    expect(find.text(l10n.connectionTitle), findsWidgets);
  });

  testWidgets('the dock is disabled and its placeholder says why, without a line above it', (tester) async {
    await pumpDemoApp(tester, link: TestLink(health: LinkHealth.degraded));
    expect(find.byKey(const Key('dock-line')), findsNothing);
    final field = tester.widget<TextField>(find.byType(TextField).last);
    expect(field.enabled, isFalse);
    expect(field.decoration?.hintText, l10n.staleDockOffline);
  });

  testWidgets('the Lens says when its terminal was last seen, under the same banner', (tester) async {
    await pumpDemoApp(tester, link: TestLink(health: LinkHealth.degraded));
    go(tester, Routes.lens('t1'));
    await tester.pumpAndSettle();
    expect(text(tester, const Key('agent-terminal-label')), l10n.staleLastSeen(designMoment.toLocal()));
    expect(find.byKey(const Key('link-banner-lost')), findsOneWidget);
  });

  testWidgets('live, the Lens terminal card says live', (tester) async {
    await pumpDemoApp(tester, link: TestLink());
    go(tester, Routes.lens('t1'));
    await tester.pumpAndSettle();
    expect(text(tester, const Key('agent-terminal-label')), l10n.agentTerminalLabel);
    expect(find.byKey(const Key('link-banner-lost')), findsNothing);
  });

  testWidgets('Previews dims its rows and shows no latency offline', (tester) async {
    await pumpDemoApp(tester, link: TestLink(health: LinkHealth.degraded));
    go(tester, Routes.previews);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('previews-stale')), findsWidgets);
    expect(find.textContaining(' ms'), findsNothing);
    expect(find.byKey(const Key('link-banner-lost')), findsOneWidget);
  });

  testWidgets('a screen reader hears the loss once and the return once; the return is felt', (tester) async {
    final said = announcements(tester);
    final felt = RecordingHaptics();
    final link = TestLink(health: LinkHealth.degraded);
    await pumpDemoApp(tester, link: link, overrides: [hapticEngineProvider.overrideWithValue(felt)]);
    // A second banner on screen (a pushed screen over home) does not say it again.
    go(tester, Routes.previews);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 10)); // still trying: the same loss
    await tester.pump();
    expect(said, [l10n.staleLost]);
    link.setHealth(LinkHealth.live);
    await tester.pump();
    await tester.pump();
    expect(said, [l10n.staleLost, l10n.homeStateBack]);
    expect(felt.played, [SbHaptic.notify]);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('link-banner-back')), findsNothing);
  });
}
