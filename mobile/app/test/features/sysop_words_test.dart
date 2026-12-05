import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every word the sysop's screens show comes from the ARB (`context.l10n`): no `Text` of theirs, and no dialog title or
/// body, is an English literal. Signs and numbers (`↑2`, `● 3`, `>_`) are not words.
void main() {
  final words = RegExp('[A-Za-z]{2,}');
  final shown = RegExp(r"""(?:Text\(|^)\s*('(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*")\s*[,)]""", multiLine: true);
  final interpolation = RegExp(r'\$\{[^}]*\}|\$\w+');

  for (final file in Directory('lib/features/sysop/presentation').listSync().whereType<File>()) {
    if (!file.path.endsWith('.dart')) continue;
    test('${file.uri.pathSegments.last} shows only ARB words', () {
      final literals = [
        for (final m in shown.allMatches(file.readAsStringSync()))
          if (words.hasMatch(m.group(1)!.replaceAll(interpolation, ''))) m.group(1),
      ];
      expect(literals, isEmpty);
    });
  }
}
