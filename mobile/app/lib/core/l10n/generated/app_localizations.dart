import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// The app's name: the window and task switcher title, and the hello screen's title. A brand: keep it as is.
  ///
  /// In en, this message translates to:
  /// **'SwarmBox'**
  String get appTitle;

  /// The hello screen's line under the title.
  ///
  /// In en, this message translates to:
  /// **'Hello from the box'**
  String get helloGreeting;

  /// The chip with the Mobile API version the app speaks, in mono. 'protocol' is a technical word.
  ///
  /// In en, this message translates to:
  /// **'protocol {version}'**
  String protocolVersion(String version);

  /// The button that toggles the theme. {theme} is the other theme's name, Mocha or Latte (Catppuccin flavours: not translated).
  ///
  /// In en, this message translates to:
  /// **'Switch to {theme}'**
  String switchTheme(String theme);

  /// The linked box in one line on the hello screen: its name, how many tabs it has, how many agents work or wait.
  ///
  /// In en, this message translates to:
  /// **'{name} · {tabs, plural, =1{1 tab} other{{tabs} tabs}} · {busy} busy'**
  String helloBoxSummary(String name, int tabs, int busy);

  /// Under the box line: how many approvals and questions wait for the person.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{nothing waits for you} =1{1 thing waits for you} other{{count} things wait for you}}'**
  String helloWaiting(int count);

  /// A small mark on screens fed by the demo box, not a real one. Upper case, a word mark in mono.
  ///
  /// In en, this message translates to:
  /// **'DEMO'**
  String get demoBadge;

  /// The Back button's label for screen readers (an arrow, top left).
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// Screen 05's title: every tab of the box, by repository.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get sessionsTitle;

  /// Screen 09's title: what needs you, the day's events, automations, notes.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get activityTitle;

  /// Screen 10's title.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// Screen 01's title: pair the phone with a box.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connectTitle;

  /// The title of the screen for a link the app does not know.
  ///
  /// In en, this message translates to:
  /// **'Nothing here'**
  String get notFoundTitle;

  /// The Lens's title until it shows the agent's own name: its tab address.
  ///
  /// In en, this message translates to:
  /// **'Agent {agentId}'**
  String lensTitle(String agentId);
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
