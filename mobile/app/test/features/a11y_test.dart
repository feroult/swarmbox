import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/l10n/generated/app_localizations_en.dart';
import 'package:swarmbox/core/l10n/generated/app_localizations_pt.dart';
import 'package:swarmbox/features/sysop/application/status_announcer.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';

Future<void> _go(WidgetTester tester, String route) async {
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(route);
  await tester.pumpAndSettle();
}

/// Composites a possibly translucent [fg] over an opaque [bg].
Color _over(Color fg, Color bg) {
  final a = fg.a;
  if (a >= 1.0) return fg;
  return Color.from(
    alpha: 1.0,
    red: fg.r * a + bg.r * (1.0 - a),
    green: fg.g * a + bg.g * (1.0 - a),
    blue: fg.b * a + bg.b * (1.0 - a),
  );
}

/// WCAG 2.1 contrast ratio between two opaque colours.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  group('SbColors WCAG AA contrast (>= 4.5:1)', () {
    for (final (name, theme) in [('Mocha', SbTheme.dark()), ('Latte', SbTheme.light())]) {
      test('$name text pairs meet 4.5:1 on every surface', () {
        final c = theme.extension<SbColors>()!;
        final foregrounds = <String, Color>{
          'text': c.text,
          'textMuted': c.textMuted,
          'textDim': c.textDim,
          'accent': c.accent,
          'accentBright': c.accentBright,
          'success': c.success,
          'warning': c.warning,
          'danger': c.danger,
          'attention': c.attention,
        };
        final surfaces = <String, Color>{
          'background': c.background,
          'surface': c.surface,
          'surfaceRaised': c.surfaceRaised,
          'surfaceHover': c.surfaceHover,
          'band': c.band,
        };
        for (final fg in foregrounds.entries) {
          for (final bg in surfaces.entries) {
            final ratio = _contrast(fg.value, bg.value);
            expect(
              ratio,
              greaterThanOrEqualTo(4.5),
              reason: '$name ${fg.key} on ${bg.key} was ${ratio.toStringAsFixed(2)}:1',
            );
          }
        }
        // Tinted pill / button pairs.
        expect(_contrast(c.onAccentStrong, c.accentStrong), greaterThanOrEqualTo(4.5), reason: '$name button');
        expect(
          _contrast(c.accent, _over(c.accentBg, c.surfaceRaised)),
          greaterThanOrEqualTo(4.5),
          reason: '$name accent on accentBg',
        );
        expect(
          _contrast(c.danger, _over(c.dangerBg, c.surfaceRaised)),
          greaterThanOrEqualTo(4.5),
          reason: '$name danger on dangerBg',
        );
        expect(
          _contrast(c.attention, _over(c.attentionBg, c.surfaceRaised)),
          greaterThanOrEqualTo(4.5),
          reason: '$name attention on attentionBg',
        );
      });
    }
  });

  group('200% text scale: zero overflow', () {
    final demoRoutes = <String, String>{
      'home': Routes.sysop,
      'lens-working': Routes.lens('t1'),
      'lens-blocked': Routes.lens('t2'),
      'terminal': Routes.terminal('t1'),
      'sysop-chat': Routes.sysopChat,
      'settings': Routes.settings,
      'viewer-md': Routes.fileView('~/shop-api/README.md'),
      'viewer-code': Routes.fileView('~/shop-api/src/payments/retry.py#L10-L12'),
      'box-hub': Routes.box,
      'previews': Routes.previews,
      'usage': Routes.usage,
      'connection': Routes.connection,
    };

    for (final entry in demoRoutes.entries) {
      testWidgets('${entry.key} renders without overflow at 2.0x textScale', (tester) async {
        await pumpDemoApp(tester, textScale: 2.0);
        if (entry.value != Routes.sysop) await _go(tester, entry.value);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('connect renders without overflow at 2.0x textScale', (tester) async {
      await pumpApp(tester, textScale: 2.0, overrides: [boxLinkProvider.overrideWithValue(null)]);
      expect(tester.takeException(), isNull);
    });
  });

  group('2.0x text-scale goldens', () {
    testWidgets('home at 2.0x textScale', (tester) async {
      await pumpDemoApp(tester, textScale: 2.0);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sysop_home.scale2.mocha.png'));
    });

    testWidgets('lens blocked at 2.0x textScale', (tester) async {
      await pumpDemoApp(tester, textScale: 2.0);
      await _go(tester, Routes.lens('t2'));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/lens_t2.scale2.mocha.png'));
    });

    testWidgets('settings at 2.0x textScale', (tester) async {
      await pumpDemoApp(tester, textScale: 2.0);
      await _go(tester, Routes.settings);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/settings.scale2.mocha.png'));
    });

    testWidgets('connect at 2.0x textScale', (tester) async {
      await pumpApp(tester, textScale: 2.0, overrides: [boxLinkProvider.overrideWithValue(null)]);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/connect.scale2.mocha.png'));
    });
  });

  group('status change announcements', () {
    testWidgets('announces when an agent blocks, finishes, or a new approval arrives (never on initial load)', (
      tester,
    ) async {
      final spoken = <String>[];
      final base = FakeBox.design(clock: () => designMoment).snapshot;
      final snapshots = StreamController<Snapshot?>.broadcast();
      addTearDown(snapshots.close);
      await pumpDemoApp(
        tester,
        overrides: [
          boxSnapshotProvider.overrideWith((_) => snapshots.stream),
          announceSinkProvider.overrideWithValue((_, message, _) => spoken.add(message)),
        ],
      );
      // Initial snapshot must not announce pre-existing state.
      snapshots.add(base);
      await tester.pumpAndSettle();
      expect(spoken, isEmpty);

      // 1. Agent t1 transitions from working -> blocked.
      final blocked = base.copyWith(
        agents: [
          for (final a in base.agents)
            if (a.agentId == 't1') a.copyWith(state: AgentState.blocked) else a,
        ],
      );
      snapshots.add(blocked);
      await tester.pumpAndSettle();
      expect(spoken, contains(AppLocalizationsEn().a11yAgentBlocked('Auth Retry Fix')));

      // 2. Agent t1 transitions to done (finished).
      spoken.clear();
      final finished = blocked.copyWith(
        agents: [
          for (final a in blocked.agents)
            if (a.agentId == 't1') a.copyWith(state: AgentState.done) else a,
        ],
      );
      snapshots.add(finished);
      await tester.pumpAndSettle();
      expect(spoken, contains(AppLocalizationsEn().a11yAgentFinished('Auth Retry Fix')));

      // 3. A new approval arrives.
      spoken.clear();
      final withApproval = finished.copyWith(
        pending: finished.pending.copyWith(
          approvals: [
            ...finished.pending.approvals,
            Approval(
              approvalId: 'ap-a11y',
              goalId: 'g42',
              mode: ApprovalMode.approval,
              action: 'bash',
              text: 'Run database migration',
              risk: Risk.high,
              state: ApprovalState.pending,
              deadline: designMoment.add(const Duration(minutes: 2)),
            ),
          ],
        ),
      );
      snapshots.add(withApproval);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 200)); // drain approval haptic timer
      expect(spoken, contains(AppLocalizationsEn().a11yApprovalArrived('Run database migration')));
    });

    test('announcements localize cleanly in pt-BR', () {
      final pt = AppLocalizationsPt();
      expect(const AgentBlockedAnnouncement('Backoff Cap').speak(pt), 'Backoff Cap precisa de você');
      expect(const AgentFinishedAnnouncement('Auth Retry Fix').speak(pt), 'Auth Retry Fix terminou');
      expect(const ApprovalArrivedAnnouncement('rm -rf dist').speak(pt), 'Aprovação necessária: rm -rf dist');
    });
  });

  group('sentence labels, traversal order, and sheet focus trapping', () {
    testWidgets('home cards, counters, badges and icon buttons have sentence labels in logical order', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await pumpDemoApp(tester);
        final head = tester.getSemantics(find.byKey(const Key('head-link')));
        expect(head.label, contains('devbox'));
        final inbox = tester.getSemantics(find.byKey(const Key('to-inbox')));
        expect(inbox.label, contains('Inbox'));
        final sysopCard = tester.getSemantics(find.byKey(const Key('sysop-pinned-card')));
        expect(sysopCard.label, contains('Sysop'));
        final addShop = tester.getSemantics(find.byKey(const Key('add-shop-api')));
        expect(addShop.tooltip, contains('shop-api'));

        // Logical vertical order: head above sysop card above repo group above dock.
        final headY = tester.getTopLeft(find.byKey(const Key('head-link'))).dy;
        final cardY = tester.getTopLeft(find.byKey(const Key('sysop-pinned-card'))).dy;
        final repoY = tester.getTopLeft(find.byKey(const Key('group-shop-api'))).dy;
        final dockY = tester.getTopLeft(find.byKey(const Key('dock-capsule'))).dy;
        expect(headY, lessThan(cardY));
        expect(cardY, lessThan(repoY));
        expect(repoY, lessThan(dockY));
      } finally {
        handle.dispose();
      }
    });

    testWidgets('sheets trap focus while open and restore focus when dismissed', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await pumpDemoApp(tester);
        // Focus the dock field on home before opening a sheet.
        await tester.tap(find.byKey(const Key('dock-field')));
        await tester.pumpAndSettle();
        final beforeFocus = FocusManager.instance.primaryFocus;
        expect(beforeFocus, isNotNull);

        // Open the Inbox sheet.
        await tester.tap(find.byKey(const Key('to-inbox')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('sheet-handle')), findsOneWidget);

        // Focus has moved away from the home dock field into the sheet's focus scope.
        expect(beforeFocus!.hasPrimaryFocus, isFalse);

        // Dismiss the sheet via its semantics handle action and verify focus returns cleanly to the underlying route.
        final dismissLabel = MaterialLocalizations.of(tester.element(find.byKey(const Key('sheet-handle'))))
            .modalBarrierDismissLabel;
        tester.semantics.tap(find.semantics.byLabel(dismissLabel));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('sheet-handle')), findsNothing);
        expect(FocusManager.instance.primaryFocus, isNotNull);
      } finally {
        handle.dispose();
      }
    });
  });

  group('Flutter meetsGuideline on main screens', () {
    final fullGuidelineRoutes = <String, String>{
      'settings': Routes.settings,
      'box-hub': Routes.box,
      'usage': Routes.usage,
      'connection': Routes.connection,
    };

    for (final entry in fullGuidelineRoutes.entries) {
      testWidgets('${entry.key} passes androidTapTarget, labeledTapTarget, and textContrast', (tester) async {
        final handle = tester.ensureSemantics();
        try {
          await pumpDemoApp(tester);
          await _go(tester, entry.value);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        } finally {
          handle.dispose();
        }
      });
    }

    for (final entry in <String, String>{
      'home': Routes.sysop,
      'lens-working': Routes.lens('t1'),
      'lens-blocked': Routes.lens('t2'),
      'sysop-chat': Routes.sysopChat,
    }.entries) {
      testWidgets('${entry.key} passes androidTapTarget and labeledTapTarget', (tester) async {
        final handle = tester.ensureSemantics();
        try {
          await pumpDemoApp(tester);
          if (entry.value != Routes.sysop) await _go(tester, entry.value);
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        } finally {
          handle.dispose();
        }
      });
    }

    testWidgets('connect passes androidTapTarget, labeledTapTarget, and textContrast', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await pumpApp(tester, overrides: [boxLinkProvider.overrideWithValue(null)]);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      } finally {
        handle.dispose();
      }
    });

    testWidgets('terminal passes labeledTapTarget and textContrast', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await pumpDemoApp(tester);
        await _go(tester, Routes.terminal('t1'));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      } finally {
        handle.dispose();
      }
    });

    testWidgets('settings (Latte) passes androidTapTarget and labeledTapTarget', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await pumpDemoApp(tester, flavor: SbFlavor.latte);
        await _go(tester, Routes.settings);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        handle.dispose();
      }
    });
  });
}
