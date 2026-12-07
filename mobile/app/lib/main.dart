import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/connection/box_link.dart';
import 'core/connection/demo_link.dart';
import 'core/connection/demo_mode.dart';
import 'core/connection/studio_link.dart';
import 'core/l10n/l10n.dart';
import 'core/platform/platform_look.dart';
import 'features/notifications/application/notification_prefs_provider.dart';
import 'features/onboarding/application/onboarding_provider.dart';
import 'features/search/application/quick_actions_controller.dart';
import 'features/search/data/quick_actions_driver.dart';
import 'features/settings/application/locale_choice.dart';
import 'features/settings/application/theme_flavor.dart';

/// The demo mode: the design's box in memory, alive. `--dart-define=SB_DEMO=true`, or `?demo` on the web.
const _demoDefine = bool.fromEnvironment('SB_DEMO');

/// A real box read through its Web Studio, read-only (plan D-l): `--dart-define=SB_STUDIO=ws://<studio>/ws/events`,
/// or on the web `?studio` (the Studio behind the page's own origin: scripts/dev-studio.mjs) or `?studio=<ws url>`.
const _studioDefine = String.fromEnvironment('SB_STUDIO');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final query = Uri.base.queryParameters;
  final flavor = flavorFromQuery(query);
  final family = familyFromQuery(query); // `?family=nord` on the web: a preview in that family
  final language = languageFromName(query['lang']); // `?lang=pt` on the web: a preview in that language
  // `?platform=ios|android` on the web: a preview of where that system chooses the language (Settings › Language).
  final picker = switch (query['platform']) {
    'ios' => LanguagePicker.ios,
    'android' => LanguagePicker.android,
    _ => null,
  };
  final studio = studioEvents(query, Uri.base, define: _studioDefine);
  final demo = _demoDefine || query.containsKey('demo');
  final platform = debugPlatform(query);
  // App icon quick actions driver (iOS/Android home screen shortcuts; no-op on web/desktop).
  final quickActionsDriver = createQuickActionsDriver();
  // `?notif=ask|denied|granted` on the web (and in debug builds): Settings › Notifications in that permission state.
  final notif = kIsWeb || kDebugMode ? notificationPreviewFromName(query['notif']) : null;
  runApp(
    ProviderScope(
      overrides: [
        quickActionsDriverProvider.overrideWithValue(quickActionsDriver),
        if (flavor != null) initialFlavorProvider.overrideWithValue(flavor),
        if (family != null) initialFamilyProvider.overrideWithValue(family),
        if (platform != null) platformLookProvider.overrideWithValue(platform),
        if (notif != null) notificationPreviewProvider.overrideWithValue(notif),
        if (language != null) initialLanguageProvider.overrideWithValue(language),
        // The demo box speaks the app's language from its first line (M93); app.dart keeps it after the first frame.
        firstShownLanguageProvider.overrideWith(
          (ref) =>
              (ref.read(appLocaleProvider) ??
                      resolveAppLocale(
                        WidgetsBinding.instance.platformDispatcher.locales,
                        AppLocalizations.supportedLocales,
                      ))
                  .languageCode,
        ),
        if (picker != null) languagePickerProvider.overrideWith((ref) => picker),
        // `?store`: the store's screenshots, as with a box of one's own (no demo capsule; scripts/shots/store.json).
        if (query.containsKey('store')) storeShotsProvider.overrideWithValue(true),
        if (studio != null)
          boxLinkProvider.overrideWith((ref) {
            final link = StudioLink(studio, name: query['name'] ?? studio.host);
            ref.onDispose(link.close);
            return link;
          })
        // `?demo=loading`: the paired boxes never finish loading, so home shows its skeleton.
        else if (demo && DemoMode.of(query['demo']) == DemoMode.loading)
          boxLinkSettledProvider.overrideWithValue(false)
        // `?demo`, `?demo=empty`, `?demo=offline`, `?demo=story`: the demo on from the start, with that box (DemoMode).
        else if (demo) ...[
          initialDemoProvider.overrideWithValue(true),
          demoLinkFactoryProvider.overrideWith(
            (ref) => () {
              final link = DemoLink.mode(
                DemoMode.of(query['demo']),
                beat: const Duration(seconds: 2),
                language: () => ref.read(shownLanguageProvider),
              );
              if (query['demo'] == 'states') link.box.addStateGallery(); // `?demo=states`: a card in every state
              if (query['demo'] == 'timers') link.box.addTimerRunGallery(); // `?demo=timers`: a schedule's runs
              if (query['demo'] == 'ends') link.box.addGoalEndsGallery(); // `?demo=ends`: how turns end
              if (query['demo'] == 'rows') link.box.addScheduleRowsGallery(); // `?demo=rows`: schedule rows
              if (query['demo'] == 'failures') link.box.addFailureGallery(); // `?demo=failures`: every failure's words
              return link;
            },
          ),
        ],
      ],
      child: withTextScale(debugTextScale(query), const SwarmBoxApp()),
    ),
  );
}

/// A text scale forced by `?textScale=2` (on the web and in debug builds only), so a screenshot can show the app at a
/// large accessibility size; null when absent or not a positive number.
double? debugTextScale(Map<String, String> query) {
  if (!kIsWeb && !kDebugMode) return null;
  final scale = double.tryParse(query['textScale'] ?? '');
  return scale != null && scale > 0 ? scale : null;
}

/// The platform the app should look like, forced by `?platform=ios|android` (on the web and in debug builds only), so
/// a screenshot taken in a desktop browser shows the iOS or the Android idioms (dialogs, sheets, transitions, scroll);
/// null when absent or another value.
TargetPlatform? debugPlatform(Map<String, String> query) {
  if (!kIsWeb && !kDebugMode) return null;
  return switch (query['platform']) {
    'ios' => TargetPlatform.iOS,
    'android' => TargetPlatform.android,
    _ => null,
  };
}

/// [app] with the platform's text scale replaced by [scale]. It reads the view's MediaQuery (which `runApp`'s View
/// provides), so it follows the window as it changes size.
Widget withTextScale(double? scale, Widget app) => scale == null
    ? app
    : Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: app,
        ),
      );

/// The Studio's `/ws/events` the app should read, or null: [define] first, then `?studio=<url>`, then `?studio` alone
/// for the page's own origin.
Uri? studioEvents(Map<String, String> query, Uri page, {String define = ''}) {
  if (define.isNotEmpty) return Uri.parse(define);
  final value = query['studio'];
  if (value == null) return null;
  if (value.isNotEmpty) return Uri.parse(value);
  return Uri(
    scheme: page.scheme == 'https' ? 'wss' : 'ws',
    host: page.host,
    port: page.hasPort ? page.port : null,
    path: '/ws/events',
  );
}
