import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/storage/local_cache.dart';
import 'package:swarmbox/features/agent_detail/application/terminal_prefs.dart';
import 'package:swarmbox/features/agent_detail/domain/terminal_smart_copy.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';

import '../support/app_harness.dart';
import '../support/links.dart';

Future<TestLink> _openTerminal(
  WidgetTester tester, {
  String agentId = 't1',
  MemoryLocalCacheStore? cache,
  Size? landscapeSize,
}) async {
  final link = TestLink();
  await pumpDemoApp(tester, link: link, cache: cache);
  if (landscapeSize != null) {
    tester.view.physicalSize = landscapeSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }
  final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
  container.read(routerProvider).go(Routes.terminal(agentId));
  await tester.pumpAndSettle();
  // Let the initial 700ms resize settle timer complete so the terminal text is visible.
  await tester.pump(const Duration(milliseconds: 800));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('terminal-screen')), findsOneWidget);
  return link;
}

void _mockClipboard(WidgetTester tester, String? initial, void Function(String) onWrite) {
  String? current = initial;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.getData') {
      return current == null ? null : <String, dynamic>{'text': current};
    }
    if (call.method == 'Clipboard.setData') {
      final args = call.arguments as Map<Object?, Object?>;
      current = args['text'] as String?;
      if (current != null) onWrite(current!);
      return null;
    }
    return null;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
}

void main() {
  group('terminal smart copy & helpers', () {
    test('rejoins full-width wrapped lines and preserves paragraph breaks and rules', () {
      const cols = 40;
      final lines = [
        'https://example.com/very/long/path/to/re',
        'source?foo=1&bar=2',
        '',
        '────────────────────────────────────────',
        '\$ git status',
      ];
      expect(
        smartCopyScreen(lines, cols),
        'https://example.com/very/long/path/to/resource?foo=1&bar=2\n\n────────────────────────────────────────\n\$ git status',
      );
    });

    test('strips uniform Unicode box gutters and rejoins wrapped prose inside them', () {
      const cols = 68;
      final lines = [
        '│ This is a long explanation wrapped neatly inside a bordered box',
        '│ so that smart copy joins it back into a single paragraph.',
        '│ - Bullet stays on its own line',
      ];
      expect(
        smartCopyScreen(lines, cols),
        'This is a long explanation wrapped neatly inside a bordered box so that smart copy joins it back into a single paragraph.\n- Bullet stays on its own line',
      );
    });

    test('middleTruncate keeps both the start and the end of a long path', () {
      const path = '~/shop-api/.worktrees/auth-retry-fix';
      final short = middleTruncate(path, 20);
      expect(short.length, 20);
      expect(short, startsWith('~/shop-a'));
      expect(short, endsWith('h-retry-fix'));
      expect(short, contains('…'));
      expect(middleTruncate(path, 50), path);
    });

    test('encodePasteForBox escapes braces and converts newlines to Enter tokens', () {
      expect(encodePasteForBox('echo {Esc} {C-c}\nls -la\r\n'), 'echo {{Esc}} {{C-c}}{Enter}ls -la{Enter}');
      expect(isMultiLinePaste('one line\n'), isFalse);
      expect(isMultiLinePaste('line 1\nline 2'), isTrue);
      expect(pasteLineCount('a\nb\nc\n'), 3);
    });
  });

  group('paged keyboard accessory bar', () {
    testWidgets('pages 2, 3 and 4 send the box key names and symbols', (tester) async {
      final link = await _openTerminal(tester, agentId: 't5');

      // Page 2: ^D ^Z ^L ^R ^A ^E
      await tester.tap(find.byKey(const Key('shell-key-page-1')));
      await tester.pumpAndSettle();
      for (final (slug, expected) in [
        ('ctrl-d', '{C-d}'),
        ('ctrl-z', '{C-z}'),
        ('ctrl-l', '{C-l}'),
        ('ctrl-r', '{C-r}'),
        ('ctrl-a', '{C-a}'),
        ('ctrl-e', '{C-e}'),
      ]) {
        await tester.tap(find.byKey(Key('shell-key-$slug')));
        await tester.pump();
        expect(link.sends.last, ('t5', true, expected));
      }

      // Page 3: ⇧Tab, Home, End, PgUp, PgDn
      await tester.tap(find.byKey(const Key('shell-key-page-2')));
      await tester.pumpAndSettle();
      for (final (slug, expected) in [
        ('shift-tab', '{BTab}'),
        ('home', '{Home}'),
        ('end', '{End}'),
        ('pgup', '{PgUp}'),
        ('pgdn', '{PgDn}'),
      ]) {
        await tester.tap(find.byKey(Key('shell-key-$slug')));
        await tester.pump();
        expect(link.sends.last, ('t5', true, expected));
      }

      // Page 4: | ~ / - _ `
      await tester.tap(find.byKey(const Key('shell-key-page-3')));
      await tester.pumpAndSettle();
      for (final (slug, expected) in [
        ('pipe', '|'),
        ('tilde', '~'),
        ('slash', '/'),
        ('hyphen', '-'),
        ('underscore', '_'),
        ('backtick', '`'),
      ]) {
        await tester.tap(find.byKey(Key('shell-key-$slug')));
        await tester.pump();
        expect(link.sends.last, ('t5', true, expected));
      }
    });

    testWidgets('holding an arrow key repeats it until released', (tester) async {
      final link = await _openTerminal(tester, agentId: 't5');
      final gesture = await tester.startGesture(tester.getCenter(find.byKey(const Key('shell-key-up'))));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 300));
      await gesture.up();
      await tester.pumpAndSettle();
      final ups = link.sends.where((s) => s == ('t5', true, '{Up}')).length;
      expect(ups, greaterThanOrEqualTo(3));
    });
  });

  group('font size pinch, persistence & reset', () {
    testWidgets('pinching changes font size, saves it, resizes PTY, and two-finger double-tap resets it', (
      tester,
    ) async {
      final cache = MemoryLocalCacheStore();
      final link = await _openTerminal(tester, agentId: 't5', cache: cache);
      final initialCols = link.sizes.whereType<(String, int, int)>().last.$2;

      final center = tester.getCenter(find.byKey(const Key('lens-screen-well')));
      final p1 = await tester.startGesture(center + const Offset(-30, 0), pointer: 10);
      final p2 = await tester.startGesture(center + const Offset(30, 0), pointer: 11);
      await tester.pump();
      await p1.moveBy(const Offset(-25, 0));
      await p2.moveBy(const Offset(25, 0));
      await tester.pump();
      await p1.up();
      await p2.up();
      await tester.pump();

      final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
      final enlarged = container.read(terminalFontSizeProvider);
      expect(enlarged, greaterThan(defaultTerminalFontSize));
      expect(cache.data[terminalFontSizeKey], enlarged.toInt().toString());
      expect(find.byKey(const Key('terminal-size-badge')), findsOneWidget);

      // Wait for the 350ms PTY resize debounce and verify fewer columns are reported.
      await tester.pump(const Duration(milliseconds: 450));
      final resizedCols = link.sizes.whereType<(String, int, int)>().last.$2;
      expect(resizedCols, lessThan(initialCols));

      // Two-finger double-tap resets back to the default size.
      for (var tap = 0; tap < 2; tap++) {
        final a = await tester.startGesture(center + const Offset(-20, 0), pointer: 20 + tap * 2);
        final b = await tester.startGesture(center + const Offset(20, 0), pointer: 21 + tap * 2);
        await tester.pump(const Duration(milliseconds: 40));
        await a.up();
        await b.up();
        await tester.pump(const Duration(milliseconds: 60));
      }
      expect(container.read(terminalFontSizeProvider), defaultTerminalFontSize);
      expect(cache.data[terminalFontSizeKey], defaultTerminalFontSize.toInt().toString());

      // Let transient timers expire cleanly.
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('restores saved font size from local cache on open', (tester) async {
      final cache = MemoryLocalCacheStore({terminalFontSizeKey: '16'});
      await _openTerminal(tester, agentId: 't5', cache: cache);
      final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
      expect(container.read(terminalFontSizeProvider), 16.0);
    });
  });

  group('paste & cwd sheet & landscape', () {
    testWidgets('single-line paste sends directly; multi-line paste asks confirmation in a sheet', (tester) async {
      String? copied;
      _mockClipboard(tester, 'git status', (v) => copied = v);
      final link = await _openTerminal(tester, agentId: 't5');

      await tester.tap(find.byKey(const Key('shell-key-paste')));
      await tester.pumpAndSettle();
      expect(link.sends.last, ('t5', true, 'git status'));
      expect(copied, isNull);

      // Now put multiple lines on the clipboard.
      _mockClipboard(tester, 'echo one\necho two\necho three', (v) => copied = v);
      await tester.tap(find.byKey(const Key('shell-key-paste')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('terminal-paste-sheet')), findsOneWidget);
      expect(find.byKey(const Key('terminal-paste-preview')), findsOneWidget);

      // Confirm sends the encoded multi-line payload.
      await tester.tap(find.byKey(const Key('terminal-paste-confirm')));
      await tester.pumpAndSettle();
      expect(link.sends.last, ('t5', true, 'echo one{Enter}echo two{Enter}echo three'));
    });

    testWidgets('tapping the truncated cwd opens the cwd sheet with Copy and Browse', (tester) async {
      String? copied;
      _mockClipboard(tester, null, (v) => copied = v);
      await _openTerminal(tester, agentId: 't1');

      await tester.tap(find.byKey(const Key('terminal-cwd-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('terminal-cwd-sheet')), findsOneWidget);
      final fullCwd = tester.widget<SelectableText>(find.byKey(const Key('terminal-cwd-full'))).data!;
      expect(fullCwd, contains('shop-api'));

      await tester.tap(find.byKey(const Key('terminal-cwd-copy')));
      await tester.pumpAndSettle();
      expect(copied, fullCwd);

      // Open again and tap Browse -> pushes the folder browser.
      await tester.tap(find.byKey(const Key('terminal-cwd-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('terminal-cwd-browse')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('terminal-screen')), findsNothing);
    });

    testWidgets('long-press context menu offers Paste and Copy screen (with smart copy)', (tester) async {
      String? copied;
      _mockClipboard(tester, 'pwd', (v) => copied = v);
      final link = TestLink()..screenAs = (['hello world from terminal'], null);
      await pumpDemoApp(tester, link: link);
      ProviderScope.containerOf(tester.element(find.byType(MaterialApp)))
          .read(routerProvider)
          .go(Routes.terminal('t5'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();

      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.byKey(const Key('lens-screen-text')), matching: find.byType(RichText)),
      );
      final start = paragraph.text.toPlainText().indexOf('world');
      final box = paragraph.getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: start + 5)).first;
      await tester.longPressAt(paragraph.localToGlobal(box.toRect().center));
      await tester.pumpAndSettle();

      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
      expect(
        find.descendant(of: find.byType(AdaptiveTextSelectionToolbar), matching: find.text('Copy')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(AdaptiveTextSelectionToolbar), matching: find.text('Paste')),
        findsOneWidget,
      );
      if (find.text('Copy screen').evaluate().isEmpty) {
        await tester.tap(find.byIcon(Icons.more_vert));
        await tester.pumpAndSettle();
      }
      expect(find.text('Copy screen'), findsOneWidget);
      await tester.tap(find.text('Copy screen'));
      await tester.pumpAndSettle();
      expect(copied, 'hello world from terminal');

      // Let the 2s "Screen copied" notice timer finish cleanly.
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('landscape gives the terminal the whole screen with only the accessory bar', (tester) async {
      await _openTerminal(tester, agentId: 't1', landscapeSize: const Size(844, 390));
      expect(find.byKey(const Key('lens-title')), findsNothing);
      expect(find.byKey(const Key('shell-input')), findsNothing);
      expect(find.byKey(const Key('terminal-accessory-bar')), findsOneWidget);
      expect(find.byKey(const Key('lens-screen-well')), findsOneWidget);
    });
  });
}
