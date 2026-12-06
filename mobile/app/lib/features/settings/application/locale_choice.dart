import 'dart:async';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' show UiLanguage;

import '../../../core/connection/box_link.dart';
import '../../../core/storage/local_cache.dart';
import '../data/system_settings.dart';

/// The app's language: the phone's (System), or one chosen in Settings › Language.
enum AppLanguage {
  system(null),
  english('en'),
  portuguese('pt');

  const AppLanguage(this.code);

  /// The language code kept and read from `?lang=`; null for the phone's language.
  final String? code;

  /// What `MaterialApp.locale` gets: null follows the phone (resolved against the ARB files' languages).
  Locale? get locale => code == null ? null : Locale(code!);

  /// The language the app shows for the phone's [device] locale while this is [system].
  static AppLanguage forDevice(Locale device) => device.languageCode == 'pt' ? portuguese : english;
}

/// A language the app must start with, whatever was chosen before: `main` sets it from `?lang=pt` on the web, so a
/// preview can open in either language. Null: the language chosen in Settings, else the phone's.
final initialLanguageProvider = Provider<AppLanguage?>((ref) => null);

/// The language Settings › Language chose, kept across launches; [AppLanguage.system] by default.
final appLanguageProvider = NotifierProvider<AppLanguageChoice, AppLanguage>(AppLanguageChoice.new);

class AppLanguageChoice extends Notifier<AppLanguage> {
  /// A choice made in this run: the kept one, read a moment later, must not undo it.
  bool _chosen = false;

  @override
  AppLanguage build() {
    final forced = ref.read(initialLanguageProvider);
    if (forced != null) return forced;
    unawaited(_restore());
    return AppLanguage.system;
  }

  Future<void> _restore() async {
    final kept = languageFromName(await ref.read(localCacheStoreProvider).read(localeChoiceKey));
    if (!ref.mounted || _chosen || kept == null) return;
    state = kept;
  }

  void set(AppLanguage language) {
    _chosen = true;
    state = language;
    unawaited(ref.read(localCacheStoreProvider).write(localeChoiceKey, language.code ?? 'system'));
  }
}

/// The language called [name] (`system`, `en`, `pt`, or a tag such as `pt-BR`), or null.
AppLanguage? languageFromName(String? name) {
  if (name == 'system') return AppLanguage.system;
  final code = name?.split(RegExp('[-_]')).first.toLowerCase();
  for (final l in AppLanguage.values) {
    if (l.code != null && l.code == code) return l;
  }
  return null;
}

/// Where this device chooses the app's language: in the system's own settings (iOS; Android 13+, per-app
/// languages), or, where the system cannot (the web, older Android), in the app's list.
enum LanguagePicker { ios, android, inApp }

/// The system's settings, a fake in tests.
final systemSettingsProvider = Provider<SystemSettings>((ref) => const SystemSettings());

/// Where the language is chosen on this device (`main` forces it from `?platform=ios|android` for a web preview).
final languagePickerProvider = FutureProvider<LanguagePicker>((ref) async {
  if (kIsWeb) return LanguagePicker.inApp;
  return switch (defaultTargetPlatform) {
    TargetPlatform.iOS => LanguagePicker.ios,
    TargetPlatform.android =>
      (await ref.read(systemSettingsProvider).androidSdk() ?? 0) >= 33 ? LanguagePicker.android : LanguagePicker.inApp,
    _ => LanguagePicker.inApp,
  };
});

/// The language the box asks for (its `meta.ui_language`, contract m-v1 1.9), used when the phone's language is none
/// of the app's. Null when the box does not say, or says `auto`.
final boxLanguageProvider = Provider<String?>(
  (ref) => switch (ref.watch(boxLinkProvider.select((l) => l?.meta.uiLanguage))) {
    UiLanguage.enUs => 'en',
    UiLanguage.ptBr => 'pt',
    _ => null,
  },
);

/// What `MaterialApp.locale` gets: the in-app choice where the app chooses (null: the phone's language), and always
/// null where the system chooses (its per-app language arrives as the phone's locale).
final appLocaleProvider = Provider<Locale?>((ref) {
  final forced = ref.watch(initialLanguageProvider);
  if (forced != null) return forced.locale; // a preview's `?lang=`
  final picker = ref.watch(languagePickerProvider).value ?? LanguagePicker.inApp;
  return picker == LanguagePicker.inApp ? ref.watch(appLanguageProvider).locale : null;
});

/// The app's language for the phone's [device] locales: the first the app has, else the box's [box] language when the
/// app has it, else English (the template).
Locale resolveAppLocale(List<Locale>? device, Iterable<Locale> supported, {String? box}) {
  final codes = {for (final l in supported) l.languageCode: l};
  for (final l in device ?? const <Locale>[]) {
    final match = codes[l.languageCode];
    if (match != null) return match;
  }
  final boxCode = box?.split(RegExp('[-_]')).first.toLowerCase();
  return codes[boxCode] ?? codes['en'] ?? supported.first;
}

/// Opens the system's per-app language (iOS app settings, Android 13+ App languages).
final openSystemLanguageProvider = Provider<Future<void> Function()>(
  (ref) => ref.read(systemSettingsProvider).openAppLanguage,
);
