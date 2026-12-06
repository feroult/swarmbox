import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/known.dart';
import 'package:swarmbox/core/l10n/generated/app_localizations_en.dart';
import 'package:swarmbox/core/l10n/generated/app_localizations_pt.dart';
import 'package:swarmbox/core/platform/platform_look.dart';
import 'package:swarmbox/core/storage/local_cache.dart';
import 'package:swarmbox/features/common/presentation/screen_anchor.dart';
import 'package:swarmbox/features/hub/application/box_hub_provider.dart';
import 'package:swarmbox/features/search/application/quick_actions_controller.dart';
import 'package:swarmbox/features/search/application/search_provider.dart';
import 'package:swarmbox/features/search/data/quick_actions_driver.dart';
import 'package:swarmbox/features/search/domain/palette_match.dart';
import 'package:swarmbox/features/search/domain/quick_action.dart';
import 'package:swarmbox/features/search/domain/search_entry.dart';
import 'package:swarmbox/features/voice/application/speak_controller.dart';
import 'package:swarmbox/features/voice/domain/speech.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';

import '../support/app_harness.dart';

final class _FakeQuickActionsDriver implements QuickActionsDriver {
  QuickActionCallback? onAction;
  final List<List<QuickActionShortcut>> registered = [];

  @override
  Future<void> initialize(QuickActionCallback onAction) async {
    this.onAction = onAction;
  }

  @override
  Future<void> setShortcutItems(List<QuickActionShortcut> items) async {
    registered.add(items);
  }

  void trigger(String type) => onAction?.call(type);
}

void main() {
  group('palette_match', () {
    test('subsequence matches, word starts win, and misses return null', () {
      final nwt = fuzzyMatch('nwt', 'New worktree agent');
      expect(nwt, isNotNull);
      expect(nwt!.indices, [0, 4, 8]);
      expect(fuzzyMatch('xyz', 'New worktree agent'), isNull);
      expect(fuzzyMatch('tw', 'New worktree'), isNull);
      expect(fuzzyMatch('wo', 'New worktree')!.score, greaterThan(fuzzyMatch('wo', 'Nwo shell')!.score));
    });

    test('accent folding matches Portuguese words and keeps original indices', () {
      final hit = fuzzyMatch('configuracoes', 'Configurações');
      expect(hit, isNotNull);
      expect(hit!.indices, List.generate(13, (i) => i));
      expect(foldAccents('Nova sessão'), 'nova sessao');
    });

    test('rankItems requires every word, weights title hits first, and preserves order when empty', () {
      const items = [
        (id: 'a', title: 'Settings', sub: '', kw: ''),
        (id: 'b', title: 'Agent in shop-api', sub: '~/shop-api', kw: ''),
        (id: 'c', title: 'New shell', sub: 'shop', kw: ''),
      ];
      List<String> ids(String q) => rankItems(
        items,
        q,
        title: (i) => i.title,
        sub: (i) => i.sub,
        keywords: (i) => i.kw,
      ).map((r) => r.item.id).toList();

      expect(ids(''), ['a', 'b', 'c']);
      expect(ids('shop'), ['b', 'c']);
      expect(ids('agent shop'), ['b']);
      expect(ids('zzz'), isEmpty);
    });

    test('bilingual keywords find Usage and Previews in both English and Portuguese', () {
      final catalogPt = buildSearchEntries(
        sessions: null,
        home: null,
        hub: const BoxHub(previews: Known.present('1.9'), usage: Known.present('1.9')),
        l10n: AppLocalizationsPt(),
      );
      String? topId(List<SearchEntry> list, String q) {
        final ranked = rankItems(list, q, title: (e) => e.title, sub: (e) => e.subtitle, keywords: (e) => e.keywords);
        return ranked.isEmpty ? null : ranked.first.item.id;
      }

      expect(topId(catalogPt, 'custo'), 'action:usage');
      expect(topId(catalogPt, 'cost'), 'action:usage');
      expect(topId(catalogPt, 'servidor'), 'action:previews');
      expect(topId(catalogPt, 'preview'), 'action:previews');

      final catalogEn = buildSearchEntries(
        sessions: null,
        home: null,
        hub: const BoxHub(previews: Known.present('1.9'), usage: Known.present('1.9')),
        l10n: AppLocalizationsEn(),
      );
      expect(topId(catalogEn, 'custo'), 'action:usage');
      expect(topId(catalogEn, 'parar'), 'action:stop_sysop');
      expect(topId(catalogEn, 'nova conversa'), 'action:new_conversation');
    });

    test('groupSearchResults puts recents first when query is empty and omits them when filtering', () {
      final catalog = buildSearchEntries(
        sessions: null,
        home: null,
        hub: const BoxHub(previews: Known.present('1.9'), usage: Known.present('1.9')),
        l10n: AppLocalizationsEn(),
      );
      final empty = groupSearchResults(catalog: catalog, recentIds: const ['action:usage'], query: '');
      expect(empty.first.section, SearchSection.recent);
      expect(empty.first.items.map((r) => r.item.id), ['action:usage']);

      final filtered = groupSearchResults(catalog: catalog, recentIds: const ['action:usage'], query: 'usage');
      expect(filtered.map((g) => g.section), [SearchSection.actions]);
      expect(filtered.first.items.first.item.id, 'action:usage');
    });
  });

  group('Home search entry points and SearchScreen', () {
    testWidgets('Android shows search in the collapsing head and tapping pushes sectioned results', (tester) async {
      final cache = MemoryLocalCacheStore();
      await pumpDemoApp(
        tester,
        cache: cache,
        overrides: [platformLookProvider.overrideWithValue(TargetPlatform.android)],
      );

      expect(find.byKey(const Key('home-search-field')), findsOneWidget);
      await tester.tap(find.byKey(const Key('home-search-field')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('search-input')), findsOneWidget);
      expect(find.byKey(const Key('search-back')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('search-input')), 'custo');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-item-action:usage')), findsOneWidget);

      await tester.tap(find.byKey(const Key('search-item-action:usage')));
      await tester.pumpAndSettle();
      expect(cache.data[searchRecentsKey], contains('action:usage'));
    });

    testWidgets('iOS opens home scrolled past search; a pull down shows it; Cancel closes the results', (tester) async {
      await pumpDemoApp(tester, overrides: [platformLookProvider.overrideWithValue(TargetPlatform.iOS)]);

      final field = find.byKey(const Key('home-search-field'));
      expect(field.hitTestable(), findsNothing);

      await tester.drag(find.byKey(const Key('home-list')), const Offset(0, 60));
      await tester.pumpAndSettle();
      expect(field.hitTestable(), findsOneWidget);

      await tester.tap(field);
      await tester.pumpAndSettle();
      expect(find.bySemanticsIdentifier(ScreenAnchor.identifierOf(ScreenIds.search)), findsOneWidget);
      expect(find.byKey(const Key('search-cancel')), findsOneWidget);

      await tester.tap(find.byKey(const Key('search-cancel')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-input')), findsNothing);
    });

    testWidgets('Ctrl+K opens the search screen with its field ready to type in', (tester) async {
      await pumpDemoApp(tester, overrides: [platformLookProvider.overrideWithValue(TargetPlatform.iOS)]);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('search-input')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('search-input')), 'previews');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-item-action:previews')), findsOneWidget);
    });

    testWidgets('a file at the top of a repository is found by name and opens in the viewer', (tester) async {
      await pumpDemoApp(tester);

      await tester.tap(find.byKey(const Key('home-search-field')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('search-input')), 'readme');
      await tester.pumpAndSettle();

      final readme = find.byKey(const Key('search-item-file:~/shop-api/README.md'));
      expect(readme, findsOneWidget);
      await tester.tap(readme);
      await tester.pumpAndSettle();
      expect(find.bySemanticsIdentifier(ScreenAnchor.identifierOf(ScreenIds.fileViewer)), findsOneWidget);
    });
  });

  group('App icon quick actions', () {
    test('parseQuickActionType and routeForQuickAction map all three actions', () {
      expect(parseQuickActionType('new_session'), QuickActionKind.newSession);
      expect(parseQuickActionType('speak'), QuickActionKind.speak);
      expect(parseQuickActionType('inbox'), QuickActionKind.inbox);
      expect(parseQuickActionType('unknown'), isNull);

      expect(routeForQuickAction(QuickActionKind.newSession), '/?action=new_session');
      expect(routeForQuickAction(QuickActionKind.speak), '/?action=speak');
      expect(routeForQuickAction(QuickActionKind.inbox), '/?action=inbox');
    });

    testWidgets('registers localized shortcuts and routes new_session, inbox, and speak', (tester) async {
      final driver = _FakeQuickActionsDriver();
      await pumpDemoApp(tester, overrides: [quickActionsDriverProvider.overrideWithValue(driver)]);

      expect(driver.registered, isNotEmpty);
      expect(driver.registered.last.map((s) => s.kind), [
        QuickActionKind.newSession,
        QuickActionKind.speak,
        QuickActionKind.inbox,
      ]);

      // Trigger Inbox quick action.
      driver.trigger('inbox');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('inbox-sheet')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape); // closes the sheet, as its swipe down does
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('inbox-sheet')), findsNothing);

      // Trigger New session quick action.
      driver.trigger('new_session');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('new-session-sheet')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape); // closes the sheet, as its swipe down does
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('new-session-sheet')), findsNothing);

      // Trigger Speak quick action.
      driver.trigger('speak');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
      expect(container.read(speakProvider), isA<SpeechRecording>());
      await container.read(speakProvider.notifier).release(discard: true);
      await tester.pumpAndSettle();
    });

    testWidgets('a /?action= link does the action on home, over no other sheet, and leaves plain home in the address', (
      tester,
    ) async {
      await pumpDemoApp(tester);
      final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));

      container.read(routerProvider).go('/?action=new_session');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('new-session-sheet')), findsOneWidget);

      container.read(routerProvider).go('/?action=inbox');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('inbox-sheet')), findsOneWidget);
      expect(find.byKey(const Key('new-session-sheet')), findsNothing, reason: 'one sheet at a time');
      expect(container.read(routerProvider).state.uri.toString(), Routes.sysop);
    });
  });
}
