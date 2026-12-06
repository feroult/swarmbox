import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/features/common/application/link_actions.dart';
import 'package:swarmbox/features/files/application/folder_browser.dart';
import 'package:swarmbox/features/files/domain/folder.dart';
import 'package:swarmbox/features/files/presentation/folder_screen.dart' show pushedMatches;
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';

import '../../support/app_harness.dart';

/// The platform's link actions, recorded.
class _Actions extends LinkActions {
  final done = <(String, String)>[];

  @override
  Future<void> copy(String text) async => done.add(('copy', text));

  @override
  Future<void> share(String text, {Rect? origin}) async => done.add(('share', text));

  @override
  Future<void> shareFile(Uint8List bytes, {required String name, required String mime, Rect? origin}) async =>
      done.add(('share-file', name));
}

Future<(_Actions, GoRouter)> _open(WidgetTester tester, String path, {List<Override> overrides = const []}) async {
  final actions = _Actions();
  await pumpDemoApp(tester, overrides: [linkActionsProvider.overrideWithValue(actions), ...overrides]);
  final router = ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider);
  unawaited(router.push(Routes.filesBrowseAt(path)));
  await tester.pumpAndSettle();
  return (actions, router);
}

String _title(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('folder-title')).last).data!;

/// The entries' names, in the order shown.
List<String> _names(WidgetTester tester) => [
  for (final e in find.byWidgetPredicate((w) => '${w.key}'.contains("'folder-entry-")).evaluate())
    '${e.widget.key}'.replaceAll(RegExp(r"^\[<'folder-entry-|'>\]$"), ''),
];

/// Opens the app bar's menu and picks [key] in it.
Future<void> _pick(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(const Key('folder-menu')).last);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)).last);
  await tester.pumpAndSettle();
}

/// Types [text] in the search field (opening it first on Android).
Future<void> _search(WidgetTester tester, String text) async {
  final open = find.byKey(const Key('folder-search-open'));
  if (open.evaluate().isNotEmpty) {
    await tester.tap(open.last);
    await tester.pumpAndSettle();
  }
  await tester.enterText(find.byKey(const Key('folder-search')).last, text);
  await tester.pumpAndSettle();
}

void _onPlatform(TargetPlatform platform) {
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
}

void main() {
  testWidgets('a folder lists its folders first, without hidden files, and a tap on one pushes it', (tester) async {
    await _open(tester, '~/shop-api');
    expect(_names(tester), ['data', 'docs', 'src', 'tests', 'openapi.json', 'pyproject.toml', 'README.md']);
    await tester.tap(find.byKey(const Key('folder-entry-src')));
    await tester.pumpAndSettle();
    expect(_title(tester), 'src');
    expect(_names(tester), ['auth', 'payments', 'app.py']);
  });

  testWidgets('the title\'s menu goes back up to its folder, the way the person came', (tester) async {
    final (_, router) = await _open(tester, '~/shop-api');
    unawaited(router.push(Routes.filesBrowseAt('~/shop-api/src')));
    await tester.pumpAndSettle();
    unawaited(router.push(Routes.filesBrowseAt('~/shop-api/src/payments')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('folder-title-menu')).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('folder-crumb-~/shop-api')).last);
    await tester.pumpAndSettle();
    expect(_title(tester), 'shop-api');
    expect(pushedMatches(router.routerDelegate.currentConfiguration.matches), hasLength(1));
  });

  testWidgets('a long press on Back offers the folders above; one above where the browser opened is pushed', (
    tester,
  ) async {
    final (_, router) = await _open(tester, '~/shop-api/docs');
    await tester.longPress(find.byKey(const Key('back')).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('folder-crumb-~')).last);
    await tester.pumpAndSettle();
    expect(_title(tester), 'Home');
    expect(_names(tester), containsAll(['shop-api', 'swarmbox']));
    expect(pushedMatches(router.routerDelegate.currentConfiguration.matches), hasLength(2));
  });

  testWidgets('a tap on a file opens it in the viewer', (tester) async {
    await _open(tester, '~/shop-api');
    await tester.tap(find.byKey(const Key('folder-entry-README.md')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('file-viewer')), findsOneWidget);
  });

  testWidgets('the grid shows a small picture as its own thumbnail', (tester) async {
    await _open(tester, '~/shop-api/docs/img');
    expect(find.byKey(const Key('folder-list')), findsOneWidget);
    await _pick(tester, 'folder-view-grid');
    expect(find.byKey(const Key('folder-grid')), findsOneWidget);
    expect(find.byKey(const Key('folder-thumb-backoff.png')), findsOneWidget);
  });

  testWidgets('sorting by date puts the newest file first', (tester) async {
    await _open(tester, '~/shop-api');
    await _pick(tester, 'folder-sort-date');
    expect(_names(tester).sublist(4), ['README.md', 'openapi.json', 'pyproject.toml']);
  });

  testWidgets('sorting by size puts the largest file first, folders still first by name', (tester) async {
    final now = DateTime.utc(2026, 12, 5);
    FolderItem file(String name, int size) =>
        FolderItem(name: name, path: '~/s/$name', kind: FolderItemKind.code, size: size, mtime: now);
    await _open(
      tester,
      '~/s',
      overrides: [
        folderProvider.overrideWith(
          (ref, path) async => Folder(
            path: path,
            items: [
              file('a.txt', 10),
              file('b.txt', 3000),
              file('c.txt', 200),
              FolderItem(name: 'z', path: '~/s/z', kind: FolderItemKind.folder, size: 0, mtime: now),
            ],
          ),
        ),
      ],
    );
    await _pick(tester, 'folder-sort-size');
    expect(_names(tester), ['z', 'b.txt', 'c.txt', 'a.txt']);
  });

  testWidgets('Show hidden files in the menu shows dot files', (tester) async {
    await _open(tester, '~/shop-api');
    await _pick(tester, 'folder-hidden');
    expect(_names(tester), containsAll(['.worktrees', '.gitignore']));
  });

  testWidgets('a long press gives the entry\'s actions: Copy path copies it', (tester) async {
    final (actions, _) = await _open(tester, '~/shop-api');
    await tester.longPress(find.byKey(const Key('folder-entry-README.md')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('folder-tell-sysop')), findsOneWidget);
    await tester.tap(find.byKey(const Key('folder-copy-path')));
    await tester.pumpAndSettle();
    expect(actions.done.single, ('copy', '~/shop-api/README.md'));
  });

  testWidgets('Share on a file shares the file itself', (tester) async {
    final (actions, _) = await _open(tester, '~/shop-api');
    await tester.longPress(find.byKey(const Key('folder-entry-README.md')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('folder-share')));
    await tester.pumpAndSettle();
    expect(actions.done.single, ('share-file', 'README.md'));
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets('search filters the folder as the person types (${platform.name})', (tester) async {
      _onPlatform(platform);
      await _open(tester, '~/shop-api');
      await _search(tester, 'READ');
      expect(_names(tester), ['README.md']);
    });
  }

  testWidgets('a search that matches nothing is not an empty folder', (tester) async {
    await _open(tester, '~/shop-api');
    await _search(tester, 'nothing-like-this');
    expect(find.byKey(const Key('folder-no-match')), findsOneWidget);
    expect(find.byKey(const Key('folder-empty')), findsNothing);
  });

  testWidgets('on iOS the search field is out of sight until the list is pulled down', (tester) async {
    _onPlatform(TargetPlatform.iOS);
    await _open(tester, '~/shop-api');
    final scroll = tester.state<ScrollableState>(
      find.descendant(of: find.byKey(const Key('folder-scroll')).last, matching: find.byType(Scrollable)).first,
    );
    expect(scroll.position.pixels, greaterThan(0));
    await tester.drag(find.byKey(const Key('folder-entry-docs')), const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, 0);
  });

  testWidgets('a row swiped left copies its path', (tester) async {
    final (actions, _) = await _open(tester, '~/shop-api');
    await tester.drag(find.byKey(const Key('folder-entry-README.md')), const Offset(-160, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('folder-swipe-copy-README.md')));
    await tester.pumpAndSettle();
    expect(actions.done.single, ('copy', '~/shop-api/README.md'));
  });

  testWidgets('a row swiped right offers to tell the sysop', (tester) async {
    await _open(tester, '~/shop-api');
    await tester.drag(find.byKey(const Key('folder-entry-README.md')), const Offset(100, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('folder-swipe-tell-README.md')), findsOneWidget);
  });

  testWidgets('a listing the box cut says so', (tester) async {
    final now = DateTime.utc(2026, 12, 5);
    await _open(
      tester,
      '~/big',
      overrides: [
        folderProvider.overrideWith(
          (ref, path) async => Folder(
            path: path,
            items: [
              for (var i = 0; i < 3; i++)
                FolderItem(name: 'f$i.txt', path: '$path/f$i.txt', kind: FolderItemKind.code, size: 10, mtime: now),
            ],
            truncated: true,
            omitted: 1200,
          ),
        ),
      ],
    );
    expect(find.byKey(const Key('folder-truncated')), findsOneWidget);
  });

  testWidgets('a folder the box refuses says why', (tester) async {
    await _open(tester, '~/nowhere');
    expect(find.byKey(const Key('viewer-problem-notFound')), findsOneWidget);
  });

  testWidgets('Files in the Lens\'s actions opens the agent\'s folder', (tester) async {
    await pumpDemoApp(tester);
    final router = ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider);
    router.go(Routes.lens('t2'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lens-actions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('agent-action-files')));
    await tester.pumpAndSettle();
    expect(_title(tester), 'backoff-cap');
  });

  test('breadcrumbs start at the root the box shares the folder under', () {
    expect(folderCrumbs('~/shop-api/src').map((c) => c.path), ['~', '~/shop-api', '~/shop-api/src']);
    expect(folderCrumbs('/tmp/shots/').map((c) => c.label), ['/tmp', 'shots']);
    expect(folderCrumbs('/etc').map((c) => c.path), ['/', '/etc']);
  });

  test('names sort as a person counts them', () {
    final names = ['f10', 'F2', 'f1'];
    expect(names..sort(compareNatural), ['f1', 'F2', 'f10']);
  });
}
