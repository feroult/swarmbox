import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox_ui/src/icons/icons.g.dart';
import 'package:swarmbox_ui/swarmbox_ui.dart';

import 'support/golden.dart';

void main() {
  test('every icon of the design is here, but its status-bar drawing', () {
    final html = File('../../docs/design/index.html').readAsStringSync();
    final block = html.substring(html.indexOf('  var ICO = {'), html.indexOf('\n  };', html.indexOf('  var ICO = {')));
    final names = RegExp(r"^\s+'([a-z-]+)':", multiLine: true).allMatches(block).map((m) => m.group(1)).toSet();
    expect(sbIcons.keys.toSet(), names.difference({'status'}));
  });

  test('an icon the design does not have is an error, not a blank', () {
    expect(SbIcon.has('hologram'), isFalse);
    expect(() => const SbIcon('hologram').build(_FakeContext()), throwsArgumentError);
  });

  testWidgets('the icons', (tester) async {
    await expectGoldens(
      tester,
      'icons',
      Builder(
        builder: (context) => Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [for (final name in sbIcons.keys) SbIcon(name, size: 24, color: SbColors.of(context).text)],
        ),
      ),
      size: const Size(360, 130),
    );
  });
}

class _FakeContext extends Fake implements BuildContext {}
