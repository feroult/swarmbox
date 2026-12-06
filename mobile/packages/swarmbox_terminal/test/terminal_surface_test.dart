import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_terminal/swarmbox_terminal.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

void main() {
  Future<TerminalBuffer> pump(WidgetTester t, {TerminalTap? onTap, VoidCallback? onJump}) async {
    final b = TerminalBuffer()..reset(40, 10);
    b.write(utf8.encode(List.generate(60, (i) => 'line $i').join('\r\n')));
    await t.pumpWidget(
      MaterialApp(
        theme: SbTheme.dark(),
        home: Scaffold(
          body: SizedBox(
            width: 400,
            height: 200,
            child: SbTerminalSurface(
              buffer: b,
              fontSize: 12,
              lineHeight: 17 / 12,
              background: const Color(0xFF181825),
              jumpLabel: 'Back to live',
              onTap: onTap,
              onJump: onJump,
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return b;
  }

  testWidgets('at the live bottom there is no pill; scrolled back, a pill brings it back', (t) async {
    var jumped = 0;
    await pump(t, onJump: () => jumped++);
    expect(find.byKey(const Key('terminal-jump-live')), findsNothing);
    await t.fling(find.byType(SbTerminalSurface), const Offset(0, 600), 2000);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('terminal-jump-live')), findsOneWidget);
    await t.tap(find.byKey(const Key('terminal-jump-live')));
    await t.pumpAndSettle();
    expect(jumped, 1);
    expect(find.byKey(const Key('terminal-jump-live')), findsNothing);
  });

  testWidgets('a fresh replay starts at its live bottom, wherever the last one was scrolled', (t) async {
    final b = await pump(t);
    await t.fling(find.byType(SbTerminalSurface), const Offset(0, 600), 2000);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('terminal-jump-live')), findsOneWidget);
    b
      ..reset(36, 10)
      ..write(utf8.encode(List.generate(90, (i) => 'again $i').join('\r\n')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('terminal-jump-live')), findsNothing);
  });

  testWidgets('a tap gives the cell and the text of its line', (t) async {
    (int, int, String)? tapped;
    await pump(t, onTap: (col, line, text, _) => tapped = (col, line, text));
    await t.tapAt(t.getTopLeft(find.byType(SbTerminalSurface)) + const Offset(3, 3));
    await t.pump(const Duration(milliseconds: 400));
    expect(tapped, isNotNull);
    expect(tapped!.$1, 0);
    expect(tapped!.$3, 'line ${tapped!.$2}');
  });
}
