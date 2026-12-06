import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/l10n/generated/app_localizations_en.dart';
import 'package:swarmbox/features/usage/application/usage_provider.dart';
import 'package:swarmbox/features/usage/domain/usage.dart';
import 'package:swarmbox/features/usage/presentation/usage_chart.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';

/// The demo box, with usage refused, failing, empty (a quiet period, or no ledger at all), or missing from its
/// capabilities.
class _UsageLink extends DemoLink {
  _UsageLink({this.refusal, this.empty = false, this.served = true, bool ledger = true, this.spend, this.requests})
    : super(box: FakeBox.design(clock: () => designMoment)..hasUsage = ledger);

  LinkRefusal? refusal;
  final bool empty;
  final bool served;

  /// The period's total, as a big box spends it; and every agent's requests.
  final double? spend;
  final int? requests;
  int reads = 0;

  @override
  Set<String> get capabilities => served ? super.capabilities : ({...super.capabilities}..remove(BoxCapability.usage));

  @override
  Future<UsageReport> usage({UsagePeriod period = UsagePeriod.week}) async {
    reads += 1;
    if (refusal != null) throw refusal!;
    var r = await super.usage(period: period);
    if (spend != null) r = r.copyWith(total: r.total.copyWith(cost: spend!));
    if (requests != null) r = r.copyWith(agents: [for (final a in r.agents) a.copyWith(messages: requests!)]);
    if (!empty) return r;
    return r.copyWith(
      total: r.total.copyWith(cost: 0, totalTokens: 0),
      series: const [],
      agents: const [],
      models: const [],
      worktrees: const [],
    );
  }
}

void _go(WidgetTester tester, String path) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(path);

Future<void> _open(WidgetTester tester, {DemoLink? link, SbFlavor flavor = SbFlavor.mocha, Locale? locale}) async {
  await pumpDemoApp(tester, link: link, flavor: flavor, locale: locale);
  _go(tester, Routes.usage);
  await tester.pumpAndSettle();
}

String _hero(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('usage-hero-number'))).data!;

String _money(double v) =>
    NumberFormat.simpleCurrency(locale: 'en', name: 'USD', decimalDigits: v >= 100 ? 0 : 2).format(v);

UsageSummary _demo(UsagePeriod period, UsageRange range) =>
    usageSummaryOf(FakeBox.design(clock: () => designMoment).usage(period: period), range);

/// Where bar [i] of [n] is, on the chart.
Offset _bar(WidgetTester tester, int i, int n) {
  final r = tester.getRect(find.byKey(const Key('usage-chart')));
  return Offset(r.left + r.width / n * (i + 0.5), r.center.dy);
}

void main() {
  group('the report as the screens read it', () {
    UsageReport report(UsageBucket bucket, DateTime since, List<DateTime> starts) => UsageReport(
      serverTime: DateTime.utc(2026, 11, 30, 9, 43),
      seq: const Seq('e', 1),
      period: bucket == UsageBucket.hour ? UsagePeriod.day : UsagePeriod.week,
      since: since,
      pricesAsOf: '2026-11-15',
      total: const UsageTotal(
        cost: 3,
        totalTokens: 300,
        tokens: UsageTokens(input: 100, output: 100, cacheRead: 50, cacheWrite: 50),
        unpricedTokens: 0,
        costKinds: UsageCostKinds(input: 1, output: 1, cacheRead: 0.5, cacheWrite: 0.5, webSearch: 0),
        cacheSaved: 0,
        sessions: 1,
        messages: 1,
      ),
      bucket: bucket,
      series: [for (final s in starts) UsagePoint(start: s, cost: 1, totalTokens: 100)],
      truncated: false,
    );

    test('every day of the range is a bar, the days the box left out as zero', () {
      final s = usageSummaryOf(
        report(UsageBucket.day, DateTime.utc(2026, 11, 23, 9, 43), [
          DateTime.utc(2026, 11, 24),
          DateTime.utc(2026, 11, 27),
        ]),
        UsageRange.week,
      );
      expect([for (final b in s.bars) b.start.toUtc().day], [23, 24, 25, 26, 27, 28, 29, 30]);
      expect([for (final b in s.bars) b.cost], [0, 1, 0, 0, 1, 0, 0, 0]);
      expect([for (final b in s.bars) b.partial], [...List.filled(7, false), true], reason: 'the box is on Nov 30');
    });

    test('24 hours is a bar per hour', () {
      final s = usageSummaryOf(
        report(UsageBucket.hour, DateTime.utc(2026, 11, 29, 9, 43), [DateTime.utc(2026, 11, 30, 2)]),
        UsageRange.day,
      );
      expect(s.barSize, UsageBarSize.hour);
      expect(s.bars, hasLength(25));
    });
  });

  testWidgets('the hero is the period\'s spend, and a finger on a bar shows that bar until it lifts', (tester) async {
    final haptics = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _open(tester);
    final week = _demo(UsagePeriod.week, UsageRange.week);
    expect(_hero(tester), _money(week.cost));

    final n = week.bars.length;
    final peak = week.bars.indexOf(week.bars.reduce((a, b) => a.cost >= b.cost ? a : b));
    final other = peak == 0 ? 1 : 0;
    final finger = await tester.startGesture(_bar(tester, other, n));
    await tester.pump();
    expect(_hero(tester), _money(week.bars[other].cost));
    await finger.moveTo(_bar(tester, peak, n));
    await tester.pump();
    expect(_hero(tester), _money(week.bars[peak].cost));
    expect(haptics.where((h) => h == 'HapticFeedbackType.selectionClick'), hasLength(greaterThanOrEqualTo(2)));
    await finger.up();
    await tester.pump();
    expect(_hero(tester), _money(week.cost));
  });

  testWidgets('another period reads that period', (tester) async {
    await _open(tester);
    await tester.tap(find.byKey(const Key('segment-30 d')));
    await tester.pumpAndSettle();
    expect(_hero(tester), _money(_demo(UsagePeriod.month, UsageRange.month).cost));
  });

  testWidgets('the unit toggle beside the hero counts in tokens, with a selection tick, and back in dollars', (
    tester,
  ) async {
    final haptics = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _open(tester);
    final week = _demo(UsagePeriod.week, UsageRange.week);
    await tester.tap(find.byKey(const Key('segment-Tokens')));
    await tester.pumpAndSettle();
    expect(_hero(tester), NumberFormat.compact(locale: 'en').format(week.tokens));
    expect(haptics, ['HapticFeedbackType.selectionClick']);
    await tester.tap(find.byKey(const Key('segment-\$')));
    await tester.pumpAndSettle();
    expect(_hero(tester), _money(week.cost));
  });

  testWidgets('today\'s bar is the partial one, and a finger on it reads today so far', (tester) async {
    await _open(tester);
    final week = _demo(UsagePeriod.week, UsageRange.week);
    final n = week.bars.length;
    expect(tester.widget<UsageChart>(find.byType(UsageChart)).partial, n - 1);
    final finger = await tester.startGesture(_bar(tester, n - 1, n));
    await tester.pump();
    expect(find.text(AppLocalizationsEn().usageSoFar('day')), findsOneWidget);
    await finger.up();
    await tester.pump();
    expect(find.text(AppLocalizationsEn().usageSoFar('day')), findsNothing);
  });

  testWidgets('the chart tells a screen reader its period, total and highest bar', (tester) async {
    final handle = tester.ensureSemantics();
    await _open(tester);
    final week = _demo(UsagePeriod.week, UsageRange.week);
    final data = tester.getSemantics(find.byKey(const Key('usage-chart'))).getSemanticsData();
    expect(data.label, startsWith('Last 7 days, ${_money(week.cost)}. Highest '));
    expect(data.value, AppLocalizationsEn().usageChartScale(r'$50'), reason: 'the top line is read with the chart');
    expect(data.hint, isNotEmpty);
    handle.dispose();
  });

  testWidgets('a tap on an agent in By agent shows only it, and the chip shows every agent again', (tester) async {
    await _open(tester);
    final week = _demo(UsagePeriod.week, UsageRange.week);
    final second = week.agents[1];
    await tester.tap(find.byKey(const Key('usage-by-agent')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('usage-agents')), findsOneWidget);
    await tester.tap(find.byKey(Key('usage-agent-${second.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('usage-hero')), findsOneWidget);
    expect(_hero(tester), _money(second.cost));
    await tester.tap(find.byKey(const Key('usage-filter')));
    await tester.pumpAndSettle();
    expect(_hero(tester), _money(week.cost));
    expect(find.byKey(const Key('usage-filter')), findsNothing);
  });

  testWidgets('the drill-downs rank models and worktrees, the cache shows its hit', (tester) async {
    await _open(tester);
    final week = _demo(UsagePeriod.week, UsageRange.week);
    for (final (row, list, first) in [
      ('usage-by-model', 'usage-models', week.models.first.model),
      ('usage-by-worktree', 'usage-worktrees', week.worktrees.first.name),
    ]) {
      await tester.tap(find.byKey(Key(row)));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byKey(Key(list)), matching: find.text(first)), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator).last).pop();
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('usage-cache')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('usage-cache-hit'))).data,
      NumberFormat.percentPattern('en').format(week.cache.hit),
    );
  });

  testWidgets(
    'in Portuguese a four-figure spend fits whole beside the toggle, the axis is in US\$, counts are grouped',
    (tester) async {
      // A real box's week, read on a phone in pt-BR: `US\$ 1.562` was cut to `US\$ 1...`, the axis said `\$ 500` (reais,
      // to a Brazilian reader) and the requests read `40484`.
      final handle = tester.ensureSemantics();
      await _open(tester, link: _UsageLink(spend: 1562.4, requests: 40484), locale: const Locale('pt'));
      final hero = find.byKey(const Key('usage-hero-number'));
      expect(
        _hero(tester),
        NumberFormat.currency(locale: 'pt', name: 'USD', symbol: r'US$', decimalDigits: 0).format(1562.4),
      );
      expect(tester.renderObject<RenderParagraph>(hero).didExceedMaxLines, isFalse, reason: 'no ellipsis');
      expect(
        tester.getRect(hero).right,
        lessThanOrEqualTo(tester.getRect(find.byKey(const Key('segment-Tokens'))).left),
      );
      final scale = tester.getSemantics(find.byKey(const Key('usage-chart'))).getSemanticsData().value;
      expect(scale, contains(r'US$'));
      await tester.tap(find.byKey(const Key('usage-by-agent')));
      await tester.pumpAndSettle();
      expect(find.textContaining('40.484'), findsWidgets);
      handle.dispose();
    },
  );

  testWidgets('a period with nothing spent says so, and keeps the periods to pick another', (tester) async {
    await _open(tester, link: _UsageLink(empty: true));
    expect(find.byKey(const Key('usage-empty')), findsOneWidget);
    expect(find.byKey(const Key('usage-chart')), findsNothing);
    expect(find.byKey(const Key('usage-range')), findsOneWidget);
  });

  testWidgets('a box where nothing ran yet says no usage yet, with no period to pick', (tester) async {
    await _open(tester, link: _UsageLink(ledger: false));
    expect(find.byKey(const Key('usage-never')), findsOneWidget);
    expect(find.byKey(const Key('usage-chart')), findsNothing);
    expect(find.byKey(const Key('usage-range')), findsNothing);
  });

  testWidgets('the empty demo has no usage', (tester) async {
    await _open(tester, link: DemoLink.mode(DemoMode.empty, clock: () => designMoment));
    expect(find.byKey(const Key('usage-never')), findsOneWidget);
  });

  testWidgets('a box without usage says to update it; one without a ledger says so', (tester) async {
    await _open(tester, link: _UsageLink(served: false));
    expect(find.byKey(const Key('usage-unsupported')), findsOneWidget);
    await _open(tester, link: _UsageLink(refusal: const LinkRefusal('unavailable', 'no swarmbox-usage')));
    expect(find.byKey(const Key('usage-unavailable')), findsOneWidget);
  });

  testWidgets('a failed read offers to try again, and trying again reads it', (tester) async {
    final link = _UsageLink(refusal: const LinkRefusal('unreachable', 'lost'));
    await _open(tester, link: link);
    expect(find.byKey(const Key('usage-failed')), findsOneWidget);
    link.refusal = null;
    await tester.tap(find.byKey(const Key('usage-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('usage-hero')), findsOneWidget);
  });

  testWidgets('the Box hub opens Usage on a box that reports it, and offers nothing on one that does not', (
    tester,
  ) async {
    await pumpDemoApp(tester);
    _go(tester, Routes.box);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('hub-usage')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('usage-hero')), findsOneWidget);

    await pumpDemoApp(tester, link: _UsageLink(served: false));
    _go(tester, Routes.box);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('hub-usage')), findsNothing);
  });

  for (final flavor in SbFlavor.values) {
    testWidgets('golden: the chart, a bar touched, today hatched (${flavor.name})', (tester) async {
      tester.view
        ..physicalSize = const Size(390 * 3, 260 * 3)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: SbTheme.of(flavor),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: UsageChart(
                values: const [4.2, 18.9, 27.4, 9.1, 0, 17.6, 16.2, 15.1],
                ticks: const {0: 'Nov 23', 4: 'Nov 27', 7: 'Nov 30'},
                topLabel: r'$50',
                summary: 'chart',
                hint: 'scrub',
                partial: 7,
                selected: 2,
              ),
            ),
          ),
        ),
      );
      await expectLater(find.byType(UsageChart), matchesGoldenFile('goldens/usage_chart.${flavor.name}.png'));
    });
  }
}
