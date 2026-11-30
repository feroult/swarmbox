import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/src/sprites/sprites.g.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import 'support/golden.dart';

/// The sprites as the design draws them (mobile/docs/design/index.html, PX): id → its rectangles.
Map<String, List<(int, int, int, int, int)>> _designSprites() {
  final html = File('../../docs/design/index.html').readAsStringSync();
  final block = html.substring(html.indexOf('var PX = {'), html.indexOf('};', html.indexOf('var PX = {')));
  final entry = RegExp(r"^\s+(\w+): '(.*)',?$", multiLine: true);
  final rect = RegExp(r'<rect ([^>]*)/>');
  final attr = RegExp(r'([a-z]+)="([^"]*)"');
  return {
    for (final e in entry.allMatches(block))
      e.group(1)!: [
        for (final r in rect.allMatches(e.group(2)!))
          () {
            final a = {for (final x in attr.allMatches(r.group(1)!)) x.group(1)!: x.group(2)!};
            final alpha = (double.parse(a['opacity'] ?? '1') * 255).round();
            final rgb = int.parse(a['fill']!.substring(1), radix: 16);
            return (
              int.parse(a['x']!),
              int.parse(a['y']!),
              int.parse(a['width']!),
              int.parse(a['height']!),
              alpha << 24 | rgb,
            );
          }(),
      ],
  };
}

void main() {
  test('every sprite the design draws is the same, pixel for pixel', () {
    final design = _designSprites();
    expect(design.keys, containsAll(['claude', 'codex', 'agy', 'opencode', 'shell', 'sysop']));
    for (final MapEntry(key: id, value: rects) in design.entries) {
      expect([for (final p in sbSprites[id]!) (p.x, p.y, p.width, p.height, p.argb)], rects, reason: id);
    }
  });

  test('an id without a sprite draws the generic agent', () {
    expect(SbSprite.has('gemini'), isFalse);
    expect(SbSprite.has('agent'), isTrue);
  });

  testWidgets('the sprites, at 16, 32 and 48', (tester) async {
    await expectGoldens(
      tester,
      'sprites',
      Column(
        children: [
          for (final size in [16.0, 32.0, 48.0])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  for (final id in sbSprites.keys)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: SbSprite(id, size: size),
                    ),
                ],
              ),
            ),
        ],
      ),
      size: const Size(480, 180),
    );
  });
}
