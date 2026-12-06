import 'dart:async';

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

void main() {
  testWidgets('a folder lists its folders first, without hidden files, and a tap on one pushes it', (tester) async {
    await _open(tester, '~/shop-api');
    expect(_names(tester), ['data', 'docs', 'src', 'tests', 'openapi.json', 'pyproject.toml', 'README.md']);
    await tester.tap(find.byKey(const Key('folder-entry-src')));
    await tester.pumpAndSettle();
    expect(_title(tester), 'src');
    expect(_names(tester), ['auth', 'payments', 'app.py']);
  });

  testWidgets('a breadcrumb goes back up to its folder, the way the person came', (tester) async {
    final (_, router) = await _open(tester, '~/shop-api');
    unawaited(router.push(Routes.filesBrowseAt('~/shop-api/src')));
    await tester.pumpAndSettle();
    unawaited(router.push(Routes.filesBrowseAt('~/shop-api/src/payments')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('folder-crumb-~/shop-api')).last);
    await tester.pumpAndSettle();
    expect(_title(tester), 'shop-api');
    expect(pushedMatches(router.routerDelegate.currentConfiguration.matches), hasLength(1));
  });

  testWidgets('a breadcrumb above where the browser opened pushes that folder', (tester) async {
    final (_, router) = await _open(tester, '~/shop-api/docs');
    await tester.tap(find.byKey(const Key('folder-crumb-~')));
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
    await tester.tap(find.byKey(const Key('folder-layout')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('folder-grid')), findsOneWidget);
    expect(find.byKey(const Key('folder-thumb-backoff.png')), findsOneWidget);
  });

  testWidgets('sorting by date puts the newest file first', (tester) async {
    await _open(tester, '~/shop-api');
    await tester.tap(find.text('Date'));
    await tester.pumpAndSettle();
    expect(_names(tester).sublist(4), ['README.md', 'openapi.json', 'pyproject.toml']);
  });

  testWidgets('the hidden files toggle shows dot files', (tester) async {
    await _open(tester, '~/shop-api');
    await tester.tap(find.byKey(const Key('folder-hidden')));
    await tester.pumpAndSettle();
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
