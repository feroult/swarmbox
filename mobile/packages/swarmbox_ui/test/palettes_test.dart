import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Brightness, Color;
import 'package:swarmbox_ui/swarmbox_ui.dart';

// The sources the palettes copy (paths from this package's folder).
const _studioThemes = '../../../box/container/web/herdr/public/app/themes.js';
const _studioCss = '../../../box/container/web/herdr/public/app.css';
const _designCss = '../../docs/design/design.css';

/// Reads `--name: value` pairs (CSS) or `'--name': 'value'` (themes.js) from
/// the text between [start] and the next closing brace.
Map<String, Color> _vars(String path, String start) {
  final text = File(path).readAsStringSync();
  final from = text.indexOf(start);
  expect(from, isNot(-1), reason: '$start not found in $path');
  final block = text.substring(from, text.indexOf('}', from));
  final out = <String, Color>{};
  final re = RegExp(r"""['"]?(--[a-z0-9-]+)['"]?\s*:\s*['"]?(#[0-9a-fA-F]{6}|rgba\([^)]*\))""");
  for (final m in re.allMatches(block)) {
    out[m.group(1)!] = _parse(m.group(2)!);
  }
  return out;
}

Color _parse(String v) {
  if (v.startsWith('#')) return Color(0xFF000000 | int.parse(v.substring(1), radix: 16));
  final n = v.substring(5, v.length - 1).split(',').map((s) => double.parse(s.trim())).toList();
  return Color.fromARGB((n[3] * 255).round(), n[0].toInt(), n[1].toInt(), n[2].toInt());
}

Map<String, Color> _ours(SbPalette p) => {
  '--bg': p.bg,
  '--surface': p.surface,
  '--sheet': p.sheet,
  '--band': p.band,
  '--surface-2': p.surface2,
  '--surface-hover': p.surfaceHover,
  '--border': p.border,
  '--border-strong': p.borderStrong,
  '--text': p.text,
  '--text-muted': p.textMuted,
  '--text-dim': p.textDim,
  '--accent': p.accent,
  '--accent-bright': p.accentBright,
  '--accent-deep': p.accentDeep,
  '--accent-bg': p.accentBg,
  '--btn-grad-1': p.btn,
  '--btn-text': p.btnText,
  '--green': p.green,
  '--amber': p.amber,
  '--red': p.red,
  '--peach': p.peach,
  '--cyan': p.cyan,
  '--glass': p.glass,
  '--glass-2': p.glass2,
  '--well': p.well,
  '--red-bg': p.redBg,
  '--peach-bg': p.peachBg,
  '--peach-line': p.peachLine,
};

void _expectSame(SbPalette p, Map<String, Color> source, List<String> names) {
  final ours = _ours(p);
  for (final name in names) {
    expect(source, contains(name), reason: '$name missing from the source');
    expect(ours[name]!.toARGB32(), source[name]!.toARGB32(), reason: name);
  }
}

void main() {
  test('Mocha matches the Web Studio default theme (themes.js)', () {
    final studio = _vars(_studioThemes, 'catppuccin:');
    _expectSame(mochaPalette, studio, [
      '--bg', '--surface', '--sheet', '--band', '--surface-2', '--surface-hover', '--border', //
      '--border-strong', '--text', '--text-muted', '--text-dim', '--accent', '--accent-bright',
      '--accent-deep', '--accent-bg', '--btn-grad-1', '--btn-text',
    ]);
  });

  test('Mocha signal colours match the Web Studio (app.css :root)', () {
    _expectSame(mochaPalette, _vars(_studioCss, ':root {'), ['--green', '--amber', '--red', '--peach']);
  });

  test('Mocha\'s own layers match the design (design.css .t-dark)', () {
    final design = _vars(_designCss, '.t-dark {');
    _expectSame(mochaPalette, design, [
      '--cyan',
      '--glass',
      '--glass-2',
      '--well',
      '--red-bg',
      '--peach-bg',
      '--peach-line',
    ]);
  });

  test('Latte matches the design (design.css .t-light)', () {
    final design = _vars(_designCss, '.t-light {');
    _expectSame(lattePalette, design, _ours(lattePalette).keys.toList());
  });

  test('the themes carry SbColors with the brightness of their flavour', () {
    final dark = SbTheme.dark();
    final light = SbTheme.light();
    expect(dark.brightness, Brightness.dark);
    expect(light.brightness, Brightness.light);
    expect(dark.extension<SbColors>()!.background, mochaPalette.bg);
    expect(light.extension<SbColors>()!.accent, lattePalette.accent);
  });

  test('the themes speak Inter by default, with JetBrains Mono at hand', () {
    for (final theme in [SbTheme.dark(), SbTheme.light()]) {
      expect(theme.textTheme.bodyMedium!.fontFamily, 'packages/swarmbox_ui/Inter');
      expect(theme.textTheme.labelLarge!.fontFamily, 'packages/swarmbox_ui/Inter');
    }
    expect(SbTheme.mono().fontFamily, 'packages/swarmbox_ui/JetBrains Mono');
    final button = SbTheme.dark().filledButtonTheme.style!.textStyle!.resolve({})!;
    expect(button.fontFamily, 'packages/swarmbox_ui/Inter');
  });

  test('Latte\'s terminal colours read on its well: 4.5:1, bright black (dim text) 3:1', () {
    double contrast(Color a, Color b) {
      final (x, y) = (a.computeLuminance(), b.computeLuminance());
      return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
    }

    final well = lattePalette.well;
    expect(contrast(latteTermPalette.fg, well), greaterThanOrEqualTo(4.5));
    for (var i = 0; i < 16; i++) {
      expect(contrast(latteTermPalette.ansi16[i], well), greaterThanOrEqualTo(i == 8 ? 3 : 4.5), reason: 'colour $i');
    }
    expect(SbTheme.light().extension<SbTermPalette>(), latteTermPalette);
    expect(SbTheme.dark().extension<SbTermPalette>(), mochaTermPalette);
  });

  test('the repository groups\' accents are the Studio\'s, in its order', () {
    final js = File('../../../box/container/web/herdr/public/app/icons.js').readAsStringSync();
    final list = RegExp(r'REPO_GROUP_ACCENTS\s*=\s*\[([^\]]*)\]').firstMatch(js)!.group(1)!;
    final studio = RegExp(r"'(#[0-9a-fA-F]{6})'").allMatches(list).map((m) => _parse(m.group(1)!).toARGB32()).toList();
    expect(groupAccents.map((c) => c.toARGB32()), studio);
    expect(groupAccent(6), groupAccents.first);
  });
}
