// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'SwarmBox';

  @override
  String get helloGreeting => 'Hello from the box';

  @override
  String protocolVersion(String version) {
    return 'protocol $version';
  }

  @override
  String switchTheme(String theme) {
    return 'Switch to $theme';
  }
}
