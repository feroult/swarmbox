import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/connection/box_link.dart';
import 'core/connection/demo_link.dart';
import 'core/connection/studio_link.dart';
import 'core/platform/platform_look.dart';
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
  runApp(
    ProviderScope(
      overrides: [
        quickActionsDriverProvider.overrideWithValue(quickActionsDriver),
        if (flavor != null) initialFlavorProvider.overrideWithValue(flavor),
        if (platform != null) platformLookProvider.overrideWithValue(platform),
        if (language != null) initialLanguageProvider.overrideWithValue(language),
        if (picker != null) languagePickerProvider.overrideWith((ref) => picker),
        if (studio != null)
          boxLinkProvider.overrideWith((ref) {
            final link = StudioLink(studio, name: query['name'] ?? studio.host);
            ref.onDispose(link.close);
            return link;
          })
        else if (demo)
          boxLinkProvider.overrideWith((ref) {
            final link = DemoLink(beat: const Duration(seconds: 2));
            if (query['demo'] == 'empty') link.box.hasPreviews = false; // `?demo=empty`: the empty states
            ref.onDispose(link.close);
            return link;
          }),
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
