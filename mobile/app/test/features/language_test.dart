import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/storage/local_cache.dart';
import 'package:swarmbox/features/settings/application/locale_choice.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' show BoxMeta, UiLanguage;

import '../support/app_harness.dart';

const _ptBr = Locale('pt', 'BR');

/// The language the app shows now.
String _shown(WidgetTester tester) => Localizations.localeOf(tester.element(find.byType(Scaffold).first)).languageCode;

Override _picker(LanguagePicker picker) => languagePickerProvider.overrideWith((ref) => picker);

/// Settings, then its Language row.
Future<void> _openLanguage(WidgetTester tester) async {
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(Routes.settings);
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.byKey(const Key('language')), 200);
  await tester.tap(find.byKey(const Key('language')));
  await tester.pumpAndSettle();
}

Map<String, Object?> _arb(String file) =>
    (jsonDecode(File('lib/core/l10n/$file').readAsStringSync()) as Map).cast<String, Object?>();

/// The ARB's messages (no `@` metadata), each with the placeholders of the template ([declared]) it uses: a `{name}`
/// or `{name, select|plural, …}` (a case's own text, such as `now{now}`, is not one).
Map<String, Set<String>> _messages(Map<String, Object?> arb, Map<String, Object?> declared) {
  final names = RegExp(r'\{(\w+)[,}]');
  Set<String> placeholders(String key) =>
      ((declared['@$key'] as Map?)?['placeholders'] as Map?)?.keys.cast<String>().toSet() ?? const {};
  return {
    for (final MapEntry(:key, :value) in arb.entries)
      if (!key.startsWith('@'))
        key: {for (final m in names.allMatches(value! as String)) m[1]!}.intersection(placeholders(key)),
  };
}

/// The demo box, asking for pt-BR (`meta.ui_language`).
class _BoxInPortuguese extends DemoLink {
  _BoxInPortuguese() : super(box: FakeBox.design(clock: () => designMoment));

  @override
  BoxMeta get meta => super.meta.copyWith(uiLanguage: UiLanguage.ptBr);
}

void main() {
  test('the Portuguese file has every key of the English one, with the same placeholders', () {
    final template = _arb('app_en.arb');
    final en = _messages(template, template);
    final pt = _messages(_arb('app_pt.arb'), template);
    expect(pt.keys.toSet().difference(en.keys.toSet()), isEmpty, reason: 'keys only in app_pt.arb');
    expect(en.keys.toSet().difference(pt.keys.toSet()), isEmpty, reason: 'keys missing from app_pt.arb');
    for (final key in en.keys) {
      expect(pt[key], en[key], reason: 'the placeholders of $key');
    }
  });

  testWidgets('a phone in pt-BR shows the app in Portuguese', (tester) async {
    await pumpDemoApp(tester, locale: _ptBr);
    expect(_shown(tester), 'pt');
  });

  test('a phone language the app lacks falls back to the box\'s, else to English', () {
    const supported = [Locale('en'), Locale('pt')];
    expect(resolveAppLocale(const [Locale('de'), Locale('pt', 'PT')], supported), const Locale('pt'));
    expect(resolveAppLocale(const [Locale('de')], supported, box: 'pt-BR'), const Locale('pt'));
    expect(resolveAppLocale(const [Locale('de')], supported, box: 'fr'), const Locale('en'));
  });

  testWidgets('a phone in a language the app lacks follows the box\'s ui_language', (tester) async {
    await pumpDemoApp(tester, locale: const Locale('de', 'DE'), link: _BoxInPortuguese());
    expect(_shown(tester), 'pt');
  });

  testWidgets('where the system has no per-app language, a pushed list: Português applies at once and is kept', (
    tester,
  ) async {
    final cache = MemoryLocalCacheStore();
    await pumpDemoApp(tester, cache: cache, overrides: [_picker(LanguagePicker.inApp)]);
    expect(_shown(tester), 'en');
    await _openLanguage(tester);
    expect(find.byKey(const Key('language-list')), findsOneWidget);
    await tester.tap(find.byKey(const Key('language-portuguese')));
    await tester.pumpAndSettle();
    expect(_shown(tester), 'pt');
    expect(cache.data[localeChoiceKey], 'pt');
    await tester.tap(find.byKey(const Key('language-system')));
    await tester.pumpAndSettle();
    expect(_shown(tester), 'en');
    expect(cache.data[localeChoiceKey], 'system');
  });

  testWidgets('a kept in-app choice wins over the phone\'s language at the next launch', (tester) async {
    await pumpDemoApp(
      tester,
      locale: _ptBr,
      cache: MemoryLocalCacheStore({localeChoiceKey: 'en'}),
      overrides: [_picker(LanguagePicker.inApp)],
    );
    expect(_shown(tester), 'en');
  });

  for (final picker in [LanguagePicker.ios, LanguagePicker.android]) {
    testWidgets('on ${picker.name} the row opens the system\'s per-app language, and the phone\'s language rules', (
      tester,
    ) async {
      var opened = 0;
      await pumpDemoApp(
        tester,
        cache: MemoryLocalCacheStore({localeChoiceKey: 'pt'}),
        overrides: [_picker(picker), openSystemLanguageProvider.overrideWithValue(() async => opened++)],
      );
      expect(_shown(tester), 'en', reason: 'an in-app choice kept from before does not override the system');
      await _openLanguage(tester);
      expect(opened, 1);
      expect(find.byKey(const Key('language-list')), findsNothing);
    });
  }

  testWidgets('screen 04 in pt-BR', (tester) async {
    await pumpDemoApp(tester, locale: _ptBr);
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sysop_home.pt.mocha.png'));
  });
}
