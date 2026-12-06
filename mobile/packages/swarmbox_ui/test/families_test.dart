import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Brightness, Color;
import 'package:swarmbox_ui/swarmbox_ui.dart';

// The sources the families copy (paths from this package's folder).
const _studioThemes = '../../../box/container/web/herdr/public/app/themes.js';
const _cockpitThemes = '../../../box/container/web/herdr/themes.mjs';

/// The text of [family]'s entry in a theme file (`nord: {` or `'tokyo-night': {`) up to [until].
String _entry(String path, SbFamily family, String until) {
  final text = File(path).readAsStringSync();
  final key = family.id.contains('-') ? "'${family.id}': {" : '${family.id}: {';
  final from = text.indexOf(key);
  expect(from, isNot(-1), reason: '$key not found in $path');
  return text.substring(from, text.indexOf(until, from));
}

Color _parse(String v) {
  if (v.startsWith('#')) return Color(0xFF000000 | int.parse(v.substring(1), radix: 16));
  final n = v.substring(5, v.length - 1).split(',').map((s) => double.parse(s.trim())).toList();
  return Color.fromARGB((n[3] * 255).round(), n[0].toInt(), n[1].toInt(), n[2].toInt());
}

/// The family's CSS variables in the Studio's themes.js.
Map<String, Color> _studio(SbFamily family) => {
  for (final m in RegExp(
    r"""'(--[a-z0-9-]+)':\s*'(#[0-9a-fA-F]{6}|rgba\([^)]*\))'""",
  ).allMatches(_entry(_studioThemes, family, 'xterm')))
    m.group(1)!: _parse(m.group(2)!),
};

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
};

/// The Studio's values the app lightens in their hue because they read under 4.5:1 on one of the family's surfaces.
const _lightenedForContrast = {
  SbFamily.tokyoNight: {'--text-dim'},
  SbFamily.nord: {'--text-dim', '--accent'},
};

/// Composites a translucent [fg] over an opaque [bg].
Color _over(Color fg, Color bg) => Color.from(
  alpha: 1,
  red: fg.r * fg.a + bg.r * (1 - fg.a),
  green: fg.g * fg.a + bg.g * (1 - fg.a),
  blue: fg.b * fg.a + bg.b * (1 - fg.a),
);

/// WCAG 2.1 contrast ratio between two opaque colours.
double _contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  test('each family\'s dark variant is the Studio\'s, but where it is lightened to read', () {
    for (final family in SbFamily.values) {
      final studio = _studio(family);
      final ours = _ours(family.palette(Brightness.dark));
      for (final MapEntry(key: name, value: colour) in ours.entries) {
        expect(studio, contains(name), reason: '${family.id} $name missing from themes.js');
        if (_lightenedForContrast[family]?.contains(name) ?? false) {
          expect(
            colour.computeLuminance(),
            greaterThan(studio[name]!.computeLuminance()),
            reason: '${family.id} $name',
          );
        } else {
          expect(colour.toARGB32(), studio[name]!.toARGB32(), reason: '${family.id} $name');
        }
      }
    }
  });

  test('each family\'s dark terminal is the Studio\'s xterm (themes.mjs)', () {
    for (final family in SbFamily.values) {
      final entry = _entry(_cockpitThemes, family, '],');
      final hex = RegExp(r"'(#[0-9a-f]{6})'");
      final fg = _parse(RegExp(r"termFg:\s*'(#[0-9a-f]{6})'").firstMatch(entry)!.group(1)!);
      final ansi = hex.allMatches(entry.substring(entry.indexOf('ansi16'))).map((m) => _parse(m.group(1)!).toARGB32());
      final term = family.termPalette(Brightness.dark);
      expect(term.fg, fg, reason: family.id);
      expect(term.ansi16.map((c) => c.toARGB32()), ansi, reason: family.id);
      expect(term.bg, family.palette(Brightness.dark).bg, reason: family.id);
    }
  });

  group('WCAG AA in every family, dark and light', () {
    for (final family in SbFamily.values) {
      for (final brightness in Brightness.values) {
        final name = '${family.label} ${brightness.name}';
        test('$name: text and signal colours read at 4.5:1 on every surface', () {
          final c = SbTheme.family(family, brightness).extension<SbColors>()!;
          final foregrounds = {
            'text': c.text,
            'textMuted': c.textMuted,
            'textDim': c.textDim,
            'accent': c.accent,
            'accentBright': c.accentBright,
            'success': c.success,
            'warning': c.warning,
            'danger': c.danger,
            'attention': c.attention,
          };
          final surfaces = {
            'background': c.background,
            'surface': c.surface,
            'surfaceRaised': c.surfaceRaised,
            'surfaceHover': c.surfaceHover,
            'band': c.band,
          };
          for (final fg in foregrounds.entries) {
            for (final bg in surfaces.entries) {
              final ratio = _contrast(fg.value, bg.value);
              expect(ratio, greaterThanOrEqualTo(4.5), reason: '$name ${fg.key} on ${bg.key}: $ratio');
            }
          }
          expect(_contrast(c.onAccentStrong, c.accentStrong), greaterThanOrEqualTo(4.5), reason: '$name button');
          expect(_contrast(c.accent, _over(c.accentBg, c.surfaceRaised)), greaterThanOrEqualTo(4.5), reason: name);
          expect(_contrast(c.danger, _over(c.dangerBg, c.surfaceRaised)), greaterThanOrEqualTo(4.5), reason: name);
          expect(
            _contrast(c.attention, _over(c.attentionBg, c.surfaceRaised)),
            greaterThanOrEqualTo(4.5),
            reason: name,
          );
        });

        test('$name: the terminal\'s text reads on its background', () {
          final term = SbTheme.family(family, brightness).extension<SbTermPalette>()!;
          expect(term, family.termPalette(brightness));
          expect(_contrast(term.fg, term.bg), greaterThanOrEqualTo(4.5), reason: name);
          if (brightness == Brightness.dark) return; // the Studio's own sixteen, as its xterm draws them
          for (var i = 0; i < 16; i++) {
            final want = i == 8 ? 3.0 : 4.5; // bright black is dim text
            expect(_contrast(term.ansi16[i], term.bg), greaterThanOrEqualTo(want), reason: '$name colour $i');
          }
        });
      }
    }
  });

  test('a family\'s theme has its brightness, its palette and the system bars that read over it', () {
    final theme = SbTheme.family(SbFamily.nord, Brightness.light);
    expect(theme.brightness, Brightness.light);
    expect(theme.extension<SbColors>()!.background, nordLightPalette.bg);
    expect(theme.appBarTheme.systemOverlayStyle!.statusBarIconBrightness, Brightness.dark);
    expect(SbTheme.family(SbFamily.catppuccin, Brightness.dark).extension<SbColors>()!.background, mochaPalette.bg);
  });

  test('a family is found by the Studio\'s key', () {
    expect(SbFamily.byId('rose-pine'), SbFamily.rosePine);
    expect(SbFamily.byId('solarized'), isNull);
    expect(SbFamily.values.map((f) => f.id), ['catppuccin', 'purple-glow', 'tokyo-night', 'nord', 'rose-pine']);
  });
}
