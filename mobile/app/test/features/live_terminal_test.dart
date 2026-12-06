import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/features/agent_detail/application/live_terminal.dart';
import 'package:swarmbox/features/agent_detail/domain/terminal_links.dart';
import 'package:swarmbox/features/agent_detail/presentation/live_terminal_view.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:swarmbox_terminal/swarmbox_terminal.dart';

import '../support/app_harness.dart';
import '../support/links.dart';

Future<ProviderContainer> _openTerminal(WidgetTester tester, TestLink link, {String agentId = 't1'}) async {
  await pumpDemoApp(tester, link: link);
  final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
  container.read(routerProvider).go(Routes.terminal(agentId));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 800));
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('a box that streams: the terminal is live, its history above, and the screen reads stop', (tester) async {
    final link = TestLink(stream: true);
    final container = await _openTerminal(tester, link);
    expect(container.read(liveTerminalProvider('t1')), LiveTerminalPhase.live);
    expect(find.byKey(const Key('terminal-live')), findsOneWidget);
    expect(find.byKey(const Key('lens-screen-text')), findsNothing);
    final buffer = container.read(liveTerminalProvider('t1').notifier).buffer;
    final text = [for (var y = 0; y < buffer.lineCount; y++) buffer.lineText(y)].join('\n');
    expect(text, contains('Welcome back'), reason: 'the session so far, to scroll back through');
    expect(text, contains('auth retry fix'), reason: 'the screen');
    final reads = link.screenReads;
    await tester.pump(const Duration(seconds: 3));
    expect(link.screenReads, reads, reason: 'the stream is the screen');
  });

  testWidgets('the tab moves on: the live terminal repaints in place', (tester) async {
    final link = TestLink(stream: true);
    final container = await _openTerminal(tester, link);
    final buffer = container.read(liveTerminalProvider('t1').notifier).buffer;
    final lines = buffer.lineCount;
    link.box.setStatus('t1', AgentState.working, progress: 96, message: 'pytest -q');
    await tester.pumpAndSettle();
    final text = [for (var y = 0; y < buffer.lineCount; y++) buffer.lineText(y)].join('\n');
    expect(text, contains('96%'));
    expect(buffer.lineCount - lines, lessThan(3), reason: 'the screen is redrawn, not printed again below');
  });

  testWidgets('a tap on the live terminal puts the keyboard up in the field', (tester) async {
    await _openTerminal(tester, TestLink(stream: true));
    EditableText field() => tester.widget<EditableText>(
      find.descendant(of: find.byKey(const Key('shell-input')), matching: find.byType(EditableText)),
    );
    expect(field().focusNode.hasFocus, isFalse);
    // On the frame of the welcome, not on a link (a path, a URL) of the session.
    await tester.tapAt(tester.getTopLeft(find.byKey(const Key('terminal-live'))) + const Offset(14, 12));
    await tester.pumpAndSettle();
    expect(field().focusNode.hasFocus, isTrue);
    await tester.pump(const Duration(milliseconds: 400)); // the emulator's double-tap wait
  });

  testWidgets('a box without the stream: the polled screen, as before', (tester) async {
    final link = TestLink();
    final container = await _openTerminal(tester, link);
    expect(container.read(liveTerminalProvider('t1')), LiveTerminalPhase.unsupported);
    expect(find.byKey(const Key('terminal-live')), findsNothing);
    expect(find.byKey(const Key('lens-screen-text')), findsOneWidget);
  });

  testWidgets('the tab closes: the stream ends for good', (tester) async {
    final link = TestLink(stream: true);
    final container = await _openTerminal(tester, link, agentId: 't5');
    expect(container.read(liveTerminalProvider('t5')), LiveTerminalPhase.live);
    link.box.closeAgent('t5');
    await tester.pumpAndSettle();
    expect(container.read(liveTerminalProvider('t5')), LiveTerminalPhase.ended);
  });

  testWidgets('from one tab\'s terminal straight to another\'s: that one goes live', (tester) async {
    final link = TestLink(stream: true);
    final container = await _openTerminal(tester, link);
    container.read(routerProvider).go(Routes.terminal('t5'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(container.read(liveTerminalProvider('t5')), LiveTerminalPhase.live);
    final buffer = container.read(liveTerminalProvider('t5').notifier).buffer;
    expect(buffer.lineText(0), contains('git status'), reason: 't5\'s session, not t1\'s');
  });

  test('a tap on a URL or a path of the live terminal finds it, a wrapped URL whole', () {
    final b = TerminalBuffer()..reset(30, 6);
    b.write(utf8.encode('see https://swarmbox.dev/docs/\r\nlive-terminal now\r\nopen ~/shop-api/README.md'));
    expect(liveLinkAt(b, 10, 0)?.text, 'https://swarmbox.dev/docs/live-terminal');
    expect(liveLinkAt(b, 3, 1)?.text, 'https://swarmbox.dev/docs/live-terminal');
    expect(liveLinkAt(b, 8, 2)?.kind, TerminalLinkKind.path);
    expect(liveLinkAt(b, 1, 0), isNull);
  });
}
