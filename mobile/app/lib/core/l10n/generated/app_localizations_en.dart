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

  @override
  String helloBoxSummary(String name, int tabs, int busy) {
    String _temp0 = intl.Intl.pluralLogic(tabs, locale: localeName, other: '$tabs tabs', one: '1 tab');
    return '$name · $_temp0 · $busy busy';
  }

  @override
  String helloWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count things wait for you',
      one: '1 thing waits for you',
      zero: 'nothing waits for you',
    );
    return '$_temp0';
  }

  @override
  String get demoBadge => 'DEMO';

  @override
  String get back => 'Back';

  @override
  String get sessionsTitle => 'Sessions';

  @override
  String get activityTitle => 'Activity';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get connectTitle => 'Connect';

  @override
  String get notFoundTitle => 'Nothing here';

  @override
  String lensTitle(String agentId) {
    return 'Agent $agentId';
  }
}
