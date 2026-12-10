import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_pt.dart';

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
  static const List<Locale> supportedLocales = <Locale>[Locale('en'), Locale('pt')];

  /// The app's name: the window and task switcher title. A brand: keep it as is.
  ///
  /// In en, this message translates to:
  /// **'SwarmBox'**
  String get appTitle;

  /// Next to the box's name in the head of screen 04 when the box is the demo box, not a real one. Sentence case, mono.
  ///
  /// In en, this message translates to:
  /// **'Demo'**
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

  /// Next to the box's name in the head of screen 04 when an action waits for Allow.
  ///
  /// In en, this message translates to:
  /// **'allow?'**
  String get sysopAllowAsk;

  /// The bell's label for screen readers: it opens Activity (09).
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get activityButton;

  /// Above the rail of agents on screen 04: how many agents (not shells) and how many work or wait. Upper case word, mono.
  ///
  /// In en, this message translates to:
  /// **'AGENTS · {count} · {busy} busy'**
  String railLabel(int count, int busy);

  /// The link right of the rail's label: every tab, by repository (Sessions, 05).
  ///
  /// In en, this message translates to:
  /// **'all'**
  String get railAll;

  /// An agent's state in one word, on its tile and rows.
  ///
  /// In en, this message translates to:
  /// **'{status, select, working{working} blocked{blocked} done{done} idle{idle} error{error} other{unknown}}'**
  String agentStatus(String status);

  /// An agent's state while it works and reports how far it is.
  ///
  /// In en, this message translates to:
  /// **'working {progress}%'**
  String agentWorkingProgress(int progress);

  /// Where a goal came from, first on the line under your words (voice · Auth Retry Fix · 09:41).
  ///
  /// In en, this message translates to:
  /// **'{origin, select, voice{voice} typed{typed} studio{Studio} cockpit{cockpit} cli{command line} agent{an agent} schedule{schedule} trigger{trigger} other{elsewhere}}'**
  String goalOrigin(String origin);

  /// The line under your words: where the goal came from, the tab it names, when.
  ///
  /// In en, this message translates to:
  /// **'{origin} · {target} · {time}'**
  String goalMeta(String origin, String target, String time);

  /// The line under your words when the goal names no tab.
  ///
  /// In en, this message translates to:
  /// **'{origin} · {time}'**
  String goalMetaNoTarget(String origin, String time);

  /// The head of the sysop's turn in the conversation.
  ///
  /// In en, this message translates to:
  /// **'Sysop'**
  String get turnSysop;

  /// Which run of a schedule or trigger a timer run is, on its line in the conversation (shop-api build watch · run 4 · 10:00).
  ///
  /// In en, this message translates to:
  /// **'run {run}'**
  String timerRunNumber(int run);

  /// The end of a timer run's line when it ended with nothing new.
  ///
  /// In en, this message translates to:
  /// **'nothing new'**
  String get timerRunNothingNew;

  /// Consecutive timer runs that found nothing, folded into one line of the conversation.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 run, nothing new} other{{count} runs, nothing new}}'**
  String quietRuns(int count);

  /// When the newest of the folded quiet runs started (last 10:40).
  ///
  /// In en, this message translates to:
  /// **'last {time}'**
  String quietRunsLast(String time);

  /// What a tap on the folded quiet runs does, for a screen reader.
  ///
  /// In en, this message translates to:
  /// **'show the runs'**
  String get quietRunsShow;

  /// What a tap on a timer run's line does, for a screen reader: it opens the run's prompt.
  ///
  /// In en, this message translates to:
  /// **'see what it was asked'**
  String get timerRunOpen;

  /// The head of a timer run's prompt, in the sheet a tap on its line opens.
  ///
  /// In en, this message translates to:
  /// **'What it was asked'**
  String get timerRunPrompt;

  /// The end of a timer run's line when it ran late, once, after the sysop was down past its time (shop-api build watch · run 5 · 10:27 · late).
  ///
  /// In en, this message translates to:
  /// **'late'**
  String get timerRunLate;

  /// The foot of a goal waiting in the sysop's queue behind the goal it is working on.
  ///
  /// In en, this message translates to:
  /// **'Queued · after the current run'**
  String get goalFootQueued;

  /// The foot of a goal the sysop stopped before it finished.
  ///
  /// In en, this message translates to:
  /// **'Stopped by you'**
  String get goalFootStopped;

  /// The foot of a goal that failed, with why in a few words (Failed · the sysop restarted).
  ///
  /// In en, this message translates to:
  /// **'Failed · {reason}'**
  String goalFootFailed(String reason);

  /// Why a goal failed, in a few words, after 'Failed ·' on its foot.
  ///
  /// In en, this message translates to:
  /// **'{code, select, lost{the sysop restarted} queueFull{the queue was full} serviceStopped{the sysop was stopped} diskFull{the box\'s disk is full} internal{an error inside the sysop} brainLogin{not logged in} brainQuota{out of quota} brainOverloaded{overloaded} brainTimeout{out of time} brainExit{stopped unexpectedly} brainError{stopped with an error} incomplete{didn\'t finish} other{see why}}'**
  String goalFailedShort(String code);

  /// Why a goal failed, in a sentence, in the sheet a tap on its foot opens.
  ///
  /// In en, this message translates to:
  /// **'{code, select, lost{The sysop restarted while this goal was running, so it was lost.} queueFull{Too many goals were waiting, so this one was dropped.} serviceStopped{The sysop service was stopped.} diskFull{The box\'s disk is full. Free some space first.} internal{The sysop hit an internal error. The details are in its log.} brainLogin{The sysop is not logged in. Log in to its agent on the box.} brainQuota{The sysop is out of quota.} brainOverloaded{The sysop is overloaded. Try again in a few minutes.} brainTimeout{The sysop ran out of time and stopped.} brainExit{The sysop stopped unexpectedly.} brainError{The sysop stopped with an error.} incomplete{The sysop didn\'t finish: it ended without its answer.} other{The sysop could not finish it.}}'**
  String goalFailedWhy(String code);

  /// The head of the sheet a tap on a failed goal's foot opens.
  ///
  /// In en, this message translates to:
  /// **'This goal failed'**
  String get goalFailedTitle;

  /// What a tap on a failed goal's foot does, for a screen reader.
  ///
  /// In en, this message translates to:
  /// **'see why'**
  String get goalFailedOpen;

  /// The sheet of a failed goal: sends the same words to the sysop again.
  ///
  /// In en, this message translates to:
  /// **'Send again'**
  String get goalSendAgain;

  /// The sheet of a failed goal: the line under Send again.
  ///
  /// In en, this message translates to:
  /// **'The sysop gets the same words, as a new goal'**
  String get goalSendAgainLine;

  /// Said after Send again sent the failed goal's words again.
  ///
  /// In en, this message translates to:
  /// **'Sent again'**
  String get goalSentAgain;

  /// The sheet of a failed goal: the head of your words.
  ///
  /// In en, this message translates to:
  /// **'What you asked'**
  String get goalYourWords;

  /// An action of the sysop held for Allow, in a tab.
  ///
  /// In en, this message translates to:
  /// **'Allow in {agent}?'**
  String heldAllowIn(String agent);

  /// An action of the sysop held for Allow, outside any tab.
  ///
  /// In en, this message translates to:
  /// **'Allow on the box?'**
  String get heldAllowOnBox;

  /// An action of the sysop that runs unless cancelled, in a tab.
  ///
  /// In en, this message translates to:
  /// **'{agent}: runs when the time is up'**
  String heldCountdownIn(String agent);

  /// An action of the sysop that runs unless cancelled, outside any tab.
  ///
  /// In en, this message translates to:
  /// **'Runs on the box when the time is up'**
  String get heldCountdownOnBox;

  /// How risky a held action is, before its reasons.
  ///
  /// In en, this message translates to:
  /// **'{level, select, low{low risk} medium{medium risk} high{high risk} other{risk}}'**
  String risk(String level);

  /// The button that lets a held action happen.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get allow;

  /// The button that runs a counting-down action at once.
  ///
  /// In en, this message translates to:
  /// **'Run now'**
  String get runNow;

  /// The button that stops a held action.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// How Allow works: it must be held, not tapped. Said to screen readers and shown after a light tap.
  ///
  /// In en, this message translates to:
  /// **'Hold to allow'**
  String get holdToAllow;

  /// The decision came after the held action's time ran out.
  ///
  /// In en, this message translates to:
  /// **'It ended before your answer'**
  String get failureExpired;

  /// The held action was decided elsewhere, or is gone.
  ///
  /// In en, this message translates to:
  /// **'It was already decided'**
  String get failureGone;

  /// The box said no to a command.
  ///
  /// In en, this message translates to:
  /// **'The box refused it'**
  String get failureRefused;

  /// The empty capsule while a goal runs: what you say steers it.
  ///
  /// In en, this message translates to:
  /// **'Steer…'**
  String get dockSteer;

  /// The empty capsule when no goal runs.
  ///
  /// In en, this message translates to:
  /// **'Tell the sysop…'**
  String get dockTell;

  /// The button that stops the running goal.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stop;

  /// The strongest control: hold to speak to the sysop.
  ///
  /// In en, this message translates to:
  /// **'Speak'**
  String get speak;

  /// The screen reader's action on an agent: make it the target of what you say next.
  ///
  /// In en, this message translates to:
  /// **'Point at'**
  String get pointAt;

  /// The screen reader's action on an agent, and the first of its quick actions: open its Lens.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get open;

  /// The conversation before any goal.
  ///
  /// In en, this message translates to:
  /// **'Nothing yet. Tell the sysop what you want done.'**
  String get feedEmpty;

  /// Screen 04 on a box without the sysop addon.
  ///
  /// In en, this message translates to:
  /// **'This box has no sysop: install it in the box with swarmbox-addon install sysop.'**
  String get feedNoSysop;

  /// Next to the box's name in the head of screen 04 when the app reads a real box through its Web Studio and cannot act on it yet. Sentence case, mono.
  ///
  /// In en, this message translates to:
  /// **'Read-only'**
  String get readOnlyBadge;

  /// Said when Allow or Cancel is used on the read-only view of a real box.
  ///
  /// In en, this message translates to:
  /// **'This view only reads the box: decide in the Studio'**
  String get failureReadOnly;

  /// Next to the agent's name in its Lens: which agent and which tab.
  ///
  /// In en, this message translates to:
  /// **'{kind} · tab {index}'**
  String lensKind(String kind, int index);

  /// The agent's state, large, at the top of its Lens.
  ///
  /// In en, this message translates to:
  /// **'{status, select, starting{Starting} stuck{Stuck?} working{Working} blocked{Blocked} done{Done} idle{Idle} error{Error} other{Unknown}}'**
  String lensState(String status);

  /// After the state in the Lens: how far it is and for how long.
  ///
  /// In en, this message translates to:
  /// **'{progress}% · {elapsed}'**
  String lensProgressElapsed(int progress, String elapsed);

  /// A short duration under a minute.
  ///
  /// In en, this message translates to:
  /// **'{s}s'**
  String durationSeconds(int s);

  /// A short duration under an hour.
  ///
  /// In en, this message translates to:
  /// **'{m}m {s}s'**
  String durationMinutes(int m, int s);

  /// A duration of an hour or more.
  ///
  /// In en, this message translates to:
  /// **'{h}h {m}m'**
  String durationHours(int h, int m);

  /// A worktree's branch and the branch it merges into.
  ///
  /// In en, this message translates to:
  /// **'{branch} → {base}'**
  String branchToBase(String branch, String base);

  /// The sysop's context of this session, in the Lens's facts.
  ///
  /// In en, this message translates to:
  /// **'{state, select, ready{context} preparing{preparing context…} off{context off} other{no context}}'**
  String contextState(String state);

  /// The empty capsule of the Lens: a goal about this agent.
  ///
  /// In en, this message translates to:
  /// **'Ask about {agent}…'**
  String askAbout(String agent);

  /// The Lens of an agent whose tab closed while it was open.
  ///
  /// In en, this message translates to:
  /// **'This tab is closed.'**
  String get tabClosed;

  /// In the head of Sessions, after the box's name: how many agents work or wait.
  ///
  /// In en, this message translates to:
  /// **'{busy} busy'**
  String sessionsBusy(int busy);

  /// The filters above the list of Sessions.
  ///
  /// In en, this message translates to:
  /// **'{which, select, agents{Agents} shells{Shells} other{All}}'**
  String filter(String which);

  /// The + button of Sessions' head, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'New agent'**
  String get newAgent;

  /// The group of plain shells in Sessions. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'SHELLS'**
  String get groupShells;

  /// The group of parked sessions in Sessions: agents the box can wake. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'PARKED'**
  String get groupParked;

  /// How long ago, short: a repository's context written 2h ago.
  ///
  /// In en, this message translates to:
  /// **'{unit, select, now{now} m{{n}m} h{{n}h} other{{n}d}}'**
  String age(String unit, int n);

  /// A repository's context while it is not ready, in its group's head.
  ///
  /// In en, this message translates to:
  /// **'{state, select, writing{writing} stuck{no answer} other{failed}}'**
  String repoContext(String state);

  /// An agent's context on the last line of its row in Sessions (nothing when ready: the icon says it).
  ///
  /// In en, this message translates to:
  /// **'{state, select, none{no context} off{context off} preparing{preparing…} other{}}'**
  String rowContext(String state);

  /// Which tab an agent or shell is, right of its row.
  ///
  /// In en, this message translates to:
  /// **'tab {index}'**
  String tabIndex(int index);

  /// A worktree that waits to be merged, in its repository's group.
  ///
  /// In en, this message translates to:
  /// **'{branch} → {base} · {count, plural, =1{1 commit} other{{count} commits}}'**
  String worktreeWaits(String branch, String base, int count);

  /// The action of a worktree that waits: merge it into its base.
  ///
  /// In en, this message translates to:
  /// **'merge'**
  String get merge;

  /// The action of a parked session: wake it with its conversation.
  ///
  /// In en, this message translates to:
  /// **'wake'**
  String get wake;

  /// Under a parked session's name: where it lives, and whether it wakes with its conversation.
  ///
  /// In en, this message translates to:
  /// **'{place} · {continues, select, yes{continues} other{fresh}}'**
  String parkedPlace(String place, String continues);

  /// Said when a control of a later version is tapped (merge, wake, a new agent).
  ///
  /// In en, this message translates to:
  /// **'Not in this version yet'**
  String get notYet;

  /// Sessions on a box without tabs.
  ///
  /// In en, this message translates to:
  /// **'No tabs yet.'**
  String get sessionsEmpty;

  /// Screen 01's main button: opens the form with the box's address.
  ///
  /// In en, this message translates to:
  /// **'Connect to a box'**
  String get connectWithCode;

  /// The form's first field: where the box is (a host name or an IP and port).
  ///
  /// In en, this message translates to:
  /// **'Box address'**
  String get connectAddress;

  /// The address field's example. A host name: not translated.
  ///
  /// In en, this message translates to:
  /// **'devbox.example.com'**
  String get connectAddressHint;

  /// The form's second field: how the box lists this phone (swarmbox mobile devices).
  ///
  /// In en, this message translates to:
  /// **'This phone\'s name'**
  String get connectDeviceName;

  /// The form's button: pairs with the box.
  ///
  /// In en, this message translates to:
  /// **'Pair'**
  String get connectPair;

  /// The form's button while the pairing is on its way.
  ///
  /// In en, this message translates to:
  /// **'Pairing…'**
  String get connectPairing;

  /// Closes the form.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get connectCancel;

  /// A known box's line on screen 01: when it was paired. {date} is a short date.
  ///
  /// In en, this message translates to:
  /// **'paired {date}'**
  String connectPairedOn(DateTime date);

  /// A known box's line on screen 01 when the box unpaired this phone.
  ///
  /// In en, this message translates to:
  /// **'unpaired by the box'**
  String get connectRevoked;

  /// A known box's line on screen 01: the app shows this box now.
  ///
  /// In en, this message translates to:
  /// **'linked'**
  String get connectCurrent;

  /// Pairing failed: the address field is not an address.
  ///
  /// In en, this message translates to:
  /// **'That is not an address. Type the box\'s host name, or its IP and port.'**
  String get pairBadAddress;

  /// Pairing failed: the box is older than the app and wants a one-time code, which the app no longer sends.
  ///
  /// In en, this message translates to:
  /// **'This box still asks for a pairing code. Update it, then pair again.'**
  String get pairBoxTooOld;

  /// Pairing failed: no answer.
  ///
  /// In en, this message translates to:
  /// **'Nothing answered at that address. Is the box on, and this phone on its network?'**
  String get pairUnreachable;

  /// Pairing failed: something answered, but no box's mobile API.
  ///
  /// In en, this message translates to:
  /// **'That is not a box ready to pair. Check the address, and update the box.'**
  String get pairNotABox;

  /// Pairing failed: the box asks to wait.
  ///
  /// In en, this message translates to:
  /// **'Too many tries. Wait a minute, then try again.'**
  String get pairBusy;

  /// Pairing failed for another reason.
  ///
  /// In en, this message translates to:
  /// **'The box refused to pair this phone.'**
  String get pairRefused;

  /// Pairing failed: the box has as many paired phones as it keeps. 'swarmbox mobile revoke' is a command (not translated). {detail} is the box's own sentence, in English.
  ///
  /// In en, this message translates to:
  /// **'The box keeps no more phones. Unpair one you no longer use with swarmbox mobile revoke on the box, then pair again. The box said: “{detail}”'**
  String pairFull(String detail);

  /// The phone's default name for the box, as 'Android phone'. {platform} is the platform's name (not translated).
  ///
  /// In en, this message translates to:
  /// **'{platform} phone'**
  String devicePhone(String platform);

  /// The default name for the box when the app runs in a browser.
  ///
  /// In en, this message translates to:
  /// **'Browser'**
  String get deviceBrowser;

  /// The default name for the box when the app runs on a computer.
  ///
  /// In en, this message translates to:
  /// **'Computer'**
  String get deviceComputer;

  /// Screen 04 while a paired box has not answered yet. {name} is the box's name.
  ///
  /// In en, this message translates to:
  /// **'Reaching {name}…'**
  String reachingBox(String name);

  /// Screen 04's head, after the box's name, while the link tries again after it was lost. Lower case, mono.
  ///
  /// In en, this message translates to:
  /// **'reconnecting'**
  String get linkReconnecting;

  /// Screen 04's head while the link is lost: when the box was last seen live. {time} is a time of day.
  ///
  /// In en, this message translates to:
  /// **'Offline since {time}'**
  String linkOfflineSince(DateTime time);

  /// Screen 04's head when something in front of the box (Cloudflare Access) asks for a login.
  ///
  /// In en, this message translates to:
  /// **'sign-in needed'**
  String get linkNeedsLogin;

  /// Screen 04's head when the box and this app do not speak the same API.
  ///
  /// In en, this message translates to:
  /// **'update needed'**
  String get linkIncompatible;

  /// The connection screen's title: the link to the box and its diagnostics.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get connectionTitle;

  /// The connection's state: the box is followed live.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get connectionLive;

  /// The connection's state: the first state is on its way.
  ///
  /// In en, this message translates to:
  /// **'Connecting'**
  String get connectionConnecting;

  /// The connection's state: the link was lost and tries again.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting'**
  String get connectionReconnecting;

  /// The connection's state: a login page answers instead of the box.
  ///
  /// In en, this message translates to:
  /// **'Sign-in needed'**
  String get connectionNeedsLogin;

  /// The connection's state: the box and this app do not speak the same API.
  ///
  /// In en, this message translates to:
  /// **'Not compatible'**
  String get connectionIncompatible;

  /// Under the state, when live. {box} is the box's name.
  ///
  /// In en, this message translates to:
  /// **'Following {box} live.'**
  String connectionLiveLine(String box);

  /// Under the state, while reconnecting. {box} is the box's name; {seconds} until the next try.
  ///
  /// In en, this message translates to:
  /// **'The screens show what {box} said last. Trying again in {seconds} s.'**
  String connectionReconnectingLine(String box, int seconds);

  /// Under the state, while connecting. {box} is the box's name.
  ///
  /// In en, this message translates to:
  /// **'Reaching {box}…'**
  String connectionConnectingLine(String box);

  /// Under the state, when a login page answers. {box} is the box's name.
  ///
  /// In en, this message translates to:
  /// **'Something in front of {box} asks for a sign-in (Cloudflare Access?). Open the box\'s address in a browser, sign in, then try again.'**
  String connectionNeedsLoginLine(String box);

  /// Under the state, when the versions do not match. {box} is the box's name.
  ///
  /// In en, this message translates to:
  /// **'{box} and this app do not speak the same version. Update the app, or the box.'**
  String connectionIncompatibleLine(String box);

  /// Under the state, for the demo box.
  ///
  /// In en, this message translates to:
  /// **'The demo box lives in the app: nothing goes over the network.'**
  String get connectionDemoLine;

  /// Under the state, for the Studio bridge (a preview before pairing).
  ///
  /// In en, this message translates to:
  /// **'Read through the Web Studio, read-only.'**
  String get connectionStudioLine;

  /// A diagnostics row: the box's name.
  ///
  /// In en, this message translates to:
  /// **'Box'**
  String get connectionBox;

  /// A diagnostics row: where the box is.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get connectionAddress;

  /// A diagnostics row: this phone's id for the box.
  ///
  /// In en, this message translates to:
  /// **'This phone'**
  String get connectionDevice;

  /// A diagnostics row: the box's API version.
  ///
  /// In en, this message translates to:
  /// **'API'**
  String get connectionApi;

  /// A diagnostics row: the box's version.
  ///
  /// In en, this message translates to:
  /// **'Box version'**
  String get connectionBoxVersion;

  /// A diagnostics row: the journal position the app is at (technical).
  ///
  /// In en, this message translates to:
  /// **'Journal'**
  String get connectionJournal;

  /// A diagnostics row: when the box was last followed live.
  ///
  /// In en, this message translates to:
  /// **'Last live'**
  String get connectionLastLive;

  /// The last-live value: the day and the time.
  ///
  /// In en, this message translates to:
  /// **'{date}, {time}'**
  String connectionLastLiveAt(DateTime date, DateTime time);

  /// A diagnostics row: what went wrong last (technical, in English).
  ///
  /// In en, this message translates to:
  /// **'Last problem'**
  String get connectionProblem;

  /// The label for screen readers of 04's head line: it opens the connection's diagnostics.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get connectionOpen;

  /// Screen 10's row that opens the connection's diagnostics.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get settingsConnection;

  /// The button that opens the Cloudflare sign-in of the box in the browser (the e-mail code, as for the Studio).
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get connectionSignIn;

  /// Under the state, when the app can sign in to Cloudflare Access by itself. {box} is the box's name.
  ///
  /// In en, this message translates to:
  /// **'{box} is behind your Cloudflare sign-in. Sign in with the e-mail code, as for the Studio.'**
  String connectionSignInLine(String box);

  /// Pairing failed: the Cloudflare Access sign-in in the browser was cancelled or refused.
  ///
  /// In en, this message translates to:
  /// **'The Cloudflare sign-in did not finish. Try again, and enter the code from the e-mail.'**
  String get pairSignInUnfinished;

  /// The button that sends what you typed to the sysop, in place of Speak while there is text.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get dockSend;

  /// A command is on its way to the box.
  ///
  /// In en, this message translates to:
  /// **'Sending…'**
  String get sending;

  /// Why a control is disabled: beside it, in a line.
  ///
  /// In en, this message translates to:
  /// **'{why, select, readOnly{This view only reads the box} connecting{Reaching the box…} offline{Offline: nothing can be sent until the box is back} signIn{Sign in to send anything} update{Update the app to send anything} noVoice{This box has no voice service} other{Nothing can be sent now}}'**
  String unable(String why);

  /// Why a command did not go through, said inline where it was sent.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, expired{It ended before your answer} gone{It was already decided} readOnly{This view only reads the box: decide in the Studio} stepUpNeeded{The box wants your confirmation for this} sysopDown{The sysop is not running} busy{The tab is busy: try again in a moment} dialogOpen{A dialog is open in that tab: answer it first} voiceUnavailable{This box has no voice service} duplicate{The box already had this} clock{This phone\'s clock is off from the box\'s: check its time} badSignature{The box does not recognise this phone: pair it again} unreachable{The box could not be reached: nothing was sent} unanswered{The box did not answer in time: it may have done it. Check before you send it again} signIn{Sign in again to send anything} noTab{That tab is closed} other{The box refused it}}'**
  String commandFailure(String kind);

  /// A risky command whose step-up (Face ID, PIN, or the confirmation) was cancelled: nothing was sent.
  ///
  /// In en, this message translates to:
  /// **'Not sent: you did not confirm it'**
  String get stepUpCancelled;

  /// The head of the sheet that confirms a risky command where there is no biometric (the web, a desktop).
  ///
  /// In en, this message translates to:
  /// **'Confirm exactly this'**
  String get stepUpTitle;

  /// Under the action on the confirmation sheet: why it asks, and that it is the weaker step-up.
  ///
  /// In en, this message translates to:
  /// **'This device has no Face ID or fingerprint: your confirmation is the check.'**
  String get stepUpWhy;

  /// The confirmation sheet's button that sends the risky command.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get stepUpConfirm;

  /// The question of the step-up for allowing a high-risk action: the action exactly, and where.
  ///
  /// In en, this message translates to:
  /// **'Allow {action} in {agent}?'**
  String stepUpAllow(String action, String agent);

  /// The question of the step-up for allowing a high-risk action on the box itself.
  ///
  /// In en, this message translates to:
  /// **'Allow {action} on the box?'**
  String stepUpAllowOnBox(String action);

  /// The question of the step-up for answering an agent's own dialog: the keys exactly, and which agent.
  ///
  /// In en, this message translates to:
  /// **'Send {keys} to {agent}\'s dialog?'**
  String stepUpSend(String keys, String agent);

  /// The free answer of the sysop's question (screen 03).
  ///
  /// In en, this message translates to:
  /// **'Or answer in your words…'**
  String get answerInWords;

  /// Said briefly after you answered the sysop's question.
  ///
  /// In en, this message translates to:
  /// **'Answered'**
  String get questionAnswered;

  /// Beside a summary written before the agent changed state (back to work, a new dialog): it may be out of date.
  ///
  /// In en, this message translates to:
  /// **'the tab has moved on since'**
  String get summaryStale;

  /// The Lens's section with the sysop's summary of the tab. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'WHAT\'S HAPPENING'**
  String get summaryHeader;

  /// The Lens of a tab the sysop has not summed up.
  ///
  /// In en, this message translates to:
  /// **'No summary yet.'**
  String get summaryNone;

  /// Asks the sysop for a summary of this tab now.
  ///
  /// In en, this message translates to:
  /// **'Refresh the summary'**
  String get summaryRefresh;

  /// After Refresh: the box took the request.
  ///
  /// In en, this message translates to:
  /// **'Asked: the summary comes in a moment'**
  String get summaryAsked;

  /// The summary's line on the Lens: who wrote it, how long ago, and why.
  ///
  /// In en, this message translates to:
  /// **'sysop · {age} · {cause}'**
  String summaryMeta(String age, String cause);

  /// What made a summary, after its age on the Lens.
  ///
  /// In en, this message translates to:
  /// **'{cause, select, turn{turn ended} done{done} blocked{blocked} cwd{new folder} asked{you asked} catchup{while you were away} other{update}}'**
  String summaryCause(String cause);

  /// A short age, in seconds.
  ///
  /// In en, this message translates to:
  /// **'{s}s'**
  String ageSeconds(int s);

  /// A short age, in minutes.
  ///
  /// In en, this message translates to:
  /// **'{m}m'**
  String ageMinutes(int m);

  /// A short age, in hours.
  ///
  /// In en, this message translates to:
  /// **'{h}h'**
  String ageHours(int h);

  /// A folded line of the sysop in the conversation, from an agent's summary that needs you. A tap points at the agent.
  ///
  /// In en, this message translates to:
  /// **'{attention, select, waiting{{agent} waits: {text}} failed{{agent} failed: {text}} review{{agent} finished: {text}} other{{agent}: {text}}}'**
  String summaryNote(String attention, String agent, String text);

  /// The Lens's section with the tab's screen, redacted. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'SCREEN'**
  String get screenHeader;

  /// Beside the screen's header: secrets are replaced.
  ///
  /// In en, this message translates to:
  /// **'redacted'**
  String get screenRedacted;

  /// The Lens while the first screen is on its way.
  ///
  /// In en, this message translates to:
  /// **'Reading the screen…'**
  String get screenLoading;

  /// The Lens of a tab whose screen is empty.
  ///
  /// In en, this message translates to:
  /// **'Nothing on the screen.'**
  String get screenEmpty;

  /// The Lens when the box did not give the screen.
  ///
  /// In en, this message translates to:
  /// **'The screen could not be read.'**
  String get screenFailed;

  /// The head of an agent's own dialog on its Lens (screen 07).
  ///
  /// In en, this message translates to:
  /// **'{agent} asks'**
  String blockedAsks(String agent);

  /// Under the head of an agent's dialog on its Lens (screen 07).
  ///
  /// In en, this message translates to:
  /// **'Its own dialog: your answer goes to the tab as your keys. The sysop never answers it.'**
  String get blockedHow;

  /// The field that types an answer into an agent's dialog.
  ///
  /// In en, this message translates to:
  /// **'Type an answer…'**
  String get blockedAnswerHint;

  /// The Enter key, sent into an agent's dialog.
  ///
  /// In en, this message translates to:
  /// **'Enter'**
  String get keyEnter;

  /// The Escape key, sent into an agent's dialog.
  ///
  /// In en, this message translates to:
  /// **'Esc'**
  String get keyEsc;

  /// After a line or keys were typed into a tab.
  ///
  /// In en, this message translates to:
  /// **'Sent to the tab'**
  String get sentToTab;

  /// Speak is held: the app records. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'LISTENING'**
  String get voiceListening;

  /// Speak is held and the finger slid left: letting go discards. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'RELEASE TO DISCARD'**
  String get voiceDiscarding;

  /// How to end a recording, on the inline voice bar.
  ///
  /// In en, this message translates to:
  /// **'Tap Send when done'**
  String get voiceHint;

  /// What happened to a recording, in a line above the dock.
  ///
  /// In en, this message translates to:
  /// **'{state, select, sent{Sent to the sysop} sentToAgent{Typed into the agent\'s terminal} nothingHeard{Nothing heard: nothing was sent} noListener{Nobody is listening: the sysop is not running} busy{The sysop is busy: try again in a moment} busDown{The box\'s bus is down: nothing was sent} unavailable{This box has no voice service} noDirect{This box can\'t write speech down for an agent: speak through the sysop} tooShort{Too short: say a few words, then send} discarded{Discarded} denied{Microphone access is off for SwarmBox} noMicrophone{No microphone on this device} micError{The microphone could not start} failed{The recording could not be sent} other{Done}}'**
  String voiceOutcome(String state);

  /// After the microphone was refused: how to allow it.
  ///
  /// In en, this message translates to:
  /// **'Allow it in the phone\'s Settings → SwarmBox → Microphone, or in the browser\'s site settings, then hold Speak again.'**
  String get voiceDeniedHow;

  /// The time of a recording: minutes and two-digit seconds.
  ///
  /// In en, this message translates to:
  /// **'{m}:{s}'**
  String voiceTime(int m, String s);

  /// Screen 01, under the SwarmBox word mark: what the app is, in one short line.
  ///
  /// In en, this message translates to:
  /// **'Your sysop and its agents, in your pocket.'**
  String get connectTagline;

  /// Screen 01's fine print: the app pairs through the box's Cloudflare Access login (the Studio's e-mail login), with no pairing code.
  ///
  /// In en, this message translates to:
  /// **'You sign in with your box\'s Cloudflare login. No code.'**
  String get connectFineAccess;

  /// The pairing form's field for the name the box will know this device by, on a computer or in a browser (on a phone: connectDeviceName).
  ///
  /// In en, this message translates to:
  /// **'This device\'s name'**
  String get connectDeviceNameOther;

  /// What a screen reader says of the animated logo on screen 01.
  ///
  /// In en, this message translates to:
  /// **'SwarmBox: a swarm of pixels that makes the SwarmBox cube'**
  String get cubeLabel;

  /// In the head of screen 04, under the box's name: what the sysop is doing, in one or two words. Mono, lower case.
  ///
  /// In en, this message translates to:
  /// **'{state, select, off{sysop off} idle{sysop idle} queued{sysop queued} working{sysop working} approval{sysop waits} countdown{sysop sending} done{sysop done} stopped{sysop stopped} failed{sysop failed} other{sysop}}'**
  String headSysop(String state);

  /// In the head of screen 04 when the box has no sysop installed.
  ///
  /// In en, this message translates to:
  /// **'no sysop'**
  String get headNoSysop;

  /// The bell's label for screen readers: it opens Activity, and says how many things wait for you.
  ///
  /// In en, this message translates to:
  /// **'Activity, {count, plural, =0{nothing needs you} =1{1 thing needs you} other{{count} things need you}}'**
  String activityNeedsYouCount(int count);

  /// Quick actions of an agent (a long press): make it the target of what you say next to the sysop.
  ///
  /// In en, this message translates to:
  /// **'Point the sysop at it'**
  String get quickPoint;

  /// Quick actions of an agent that is pointed at already: clear the target.
  ///
  /// In en, this message translates to:
  /// **'Stop pointing at it'**
  String get quickUnpoint;

  /// Quick actions of an agent: open its Lens (screen 06).
  ///
  /// In en, this message translates to:
  /// **'Open its Lens'**
  String get quickOpen;

  /// The Lens's section of what the sysop did in this tab, with how many of its actions were today. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'THE SYSOP HERE · {count} TODAY'**
  String lensSysopHereToday(int count);

  /// Next to Activity's title: what the screen holds. Lower case, mono.
  ///
  /// In en, this message translates to:
  /// **'what needs you, what happened today'**
  String get activityKind;

  /// Activity's first section: what waits for you. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'NEEDS YOU'**
  String get activityNeedsYou;

  /// Activity's section of the day's goals. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'TODAY'**
  String get activityToday;

  /// Activity's section about the sysop itself: its state and how much it does alone. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'THE SYSOP'**
  String get activitySysop;

  /// Activity when it has nothing to show.
  ///
  /// In en, this message translates to:
  /// **'Nothing needs you, and nothing was asked of the sysop today.'**
  String get activityEmpty;

  /// Activity when it has nothing to show, under the first line.
  ///
  /// In en, this message translates to:
  /// **'What you tell the sysop, and what it does, shows here.'**
  String get activityEmptyHint;

  /// Activity's Needs-you section when it is empty (the day has goals).
  ///
  /// In en, this message translates to:
  /// **'Nothing needs you.'**
  String get activityNothingNeedsYou;

  /// A row of Activity's Needs you: an agent and why it is there. A tap opens its Lens.
  ///
  /// In en, this message translates to:
  /// **'{why, select, blocked{{agent} is blocked} waiting{{agent} waits for you} failed{{agent} failed} other{{agent}}}'**
  String activityAgentNeeds(String why, String agent);

  /// Under a blocked agent in Activity's Needs you, when the sysop has no reading of it.
  ///
  /// In en, this message translates to:
  /// **'its own dialog is open'**
  String get activityDialogOpen;

  /// A goal's state in Activity's Today. Mono, lower case.
  ///
  /// In en, this message translates to:
  /// **'{state, select, queued{queued} running{running} waiting{waits for you} done{done} failed{failed} stopped{stopped} other{unknown}}'**
  String goalState(String state);

  /// Under a goal in Activity's Today: where it came from and its state.
  ///
  /// In en, this message translates to:
  /// **'{origin} · {state}'**
  String goalLine(String origin, String state);

  /// The sysop's autonomy level, as the Studio names it.
  ///
  /// In en, this message translates to:
  /// **'{level, select, fullAuto{Full auto} auto{Auto} confirmRisky{Confirm risky} confirmAll{Confirm all} other{Unknown}}'**
  String autonomyName(String level);

  /// What an autonomy level means, in one line.
  ///
  /// In en, this message translates to:
  /// **'{level, select, fullAuto{Everything runs at once, and is logged.} auto{Low risk runs at once, medium after a few seconds; high risk asks you.} confirmRisky{Low risk runs after a few seconds; medium and high risk ask you.} confirmAll{Everything asks you first.} other{The box did not say.}}'**
  String autonomyMeaning(String level);

  /// Activity's sysop section: how much the sysop does alone.
  ///
  /// In en, this message translates to:
  /// **'Autonomy: {level}'**
  String autonomyLine(String level);

  /// Settings' section about the box the app follows. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'THIS BOX'**
  String get settingsBoxSection;

  /// Settings' section of the theme. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'APPEARANCE'**
  String get settingsAppearance;

  /// Settings' section about the sysop: how much it does alone. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'SYSOP AUTONOMY'**
  String get settingsSysopSection;

  /// Settings' section about this phone (or computer). Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'THIS DEVICE'**
  String get settingsDeviceSection;

  /// Settings' last section: versions. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'ABOUT'**
  String get settingsAboutSection;

  /// A Settings row: a name (the box's, this device's).
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get settingsName;

  /// A Settings row: where the box is.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get settingsAddress;

  /// The demo box's address in Settings: it lives in the app.
  ///
  /// In en, this message translates to:
  /// **'in the app'**
  String get settingsInTheApp;

  /// A Settings row: how much the sysop does alone.
  ///
  /// In en, this message translates to:
  /// **'Autonomy'**
  String get settingsAutonomy;

  /// Under the autonomy in Settings: the app only shows it.
  ///
  /// In en, this message translates to:
  /// **'Changed on the box, in the Studio\'s sysop settings.'**
  String get settingsAutonomyWhere;

  /// Settings' sysop section when the box has none.
  ///
  /// In en, this message translates to:
  /// **'This box has no sysop.'**
  String get settingsNoSysop;

  /// A Settings row: this device's id for the box (what swarmbox mobile devices lists).
  ///
  /// In en, this message translates to:
  /// **'Device'**
  String get settingsDeviceId;

  /// A Settings row: when this device was paired with the box.
  ///
  /// In en, this message translates to:
  /// **'Paired'**
  String get settingsPaired;

  /// Settings: unpair this device from the box, here only, and go back to Connect.
  ///
  /// In en, this message translates to:
  /// **'Forget this box'**
  String get settingsForget;

  /// Under Forget this box in Settings.
  ///
  /// In en, this message translates to:
  /// **'This device stops following the box. The box keeps it listed until you remove it there.'**
  String get settingsForgetLine;

  /// Settings, This device, for the demo box or the read-only Studio view: nothing is paired.
  ///
  /// In en, this message translates to:
  /// **'The demo box lives in the app: there is nothing to forget.'**
  String get settingsForgetNotHere;

  /// The confirmation of Forget this box.
  ///
  /// In en, this message translates to:
  /// **'Forget {box}?'**
  String forgetTitle(String box);

  /// The confirmation of Forget this box: what happens.
  ///
  /// In en, this message translates to:
  /// **'This device forgets its pairing with {box} and returns to Connect. To come back, pair it again.'**
  String forgetBody(String box);

  /// The confirmation of Forget this box: the button that forgets it.
  ///
  /// In en, this message translates to:
  /// **'Forget'**
  String get forgetConfirm;

  /// A Settings row: this app's version.
  ///
  /// In en, this message translates to:
  /// **'App'**
  String get settingsAppVersion;

  /// A Settings row: the version of the box's Mobile API.
  ///
  /// In en, this message translates to:
  /// **'Box API'**
  String get settingsApiVersion;

  /// A Settings row: the box's version.
  ///
  /// In en, this message translates to:
  /// **'Box'**
  String get settingsBoxVersion;

  /// The capsule's placeholder when an agent is pointed at (its chip is in the capsule, before this): what you say next is about it. Short: the chip takes most of the room.
  ///
  /// In en, this message translates to:
  /// **'Tell it…'**
  String get dockTellTarget;

  /// The quiet Inbox button in Home's head and the Inbox sheet's title.
  ///
  /// In en, this message translates to:
  /// **'Inbox'**
  String get inboxTitle;

  /// The Inbox sheet's title.
  ///
  /// In en, this message translates to:
  /// **'Inbox · Needs you'**
  String get inboxNeedsYouTitle;

  /// Shown in the Inbox sheet when nothing waits for you.
  ///
  /// In en, this message translates to:
  /// **'All clear'**
  String get inboxAllClear;

  /// Subtext under All clear in the Inbox sheet.
  ///
  /// In en, this message translates to:
  /// **'No agents waiting and no pending approvals.'**
  String get inboxAllClearSub;

  /// Badge on the pinned Sysop card when there are unread agent summaries.
  ///
  /// In en, this message translates to:
  /// **'{count} new'**
  String newUpdatesCount(int count);

  /// Collapsible secondary row on Home for plain shells and parked sessions.
  ///
  /// In en, this message translates to:
  /// **'Shells ({shells}) · Parked ({parked})'**
  String shellsAndParked(int shells, int parked);

  /// Title of the + bottom sheet when opening a new agent.
  ///
  /// In en, this message translates to:
  /// **'New session'**
  String get newSessionTitle;

  /// Title of the + bottom sheet when opening a new shell.
  ///
  /// In en, this message translates to:
  /// **'New shell'**
  String get newShellTitle;

  /// Label above the optional first prompt input in the New session sheet.
  ///
  /// In en, this message translates to:
  /// **'First task'**
  String get newSessionFirstTask;

  /// Placeholder for the optional first prompt input.
  ///
  /// In en, this message translates to:
  /// **'e.g. write webhook retry tests…'**
  String get newSessionFirstTaskHint;

  /// Primary CTA of the New session sheet for an agent.
  ///
  /// In en, this message translates to:
  /// **'Start {kind} in {place}'**
  String newSessionStartInPlace(String kind, String place);

  /// Primary CTA of the New session sheet for a shell.
  ///
  /// In en, this message translates to:
  /// **'Open a shell in {place}'**
  String newSessionOpenShellInPlace(String place);

  /// Header of the live terminal preview card inside an agent screen.
  ///
  /// In en, this message translates to:
  /// **'AGENT TERMINAL · live'**
  String get agentTerminalLabel;

  /// Placeholder of the direct input in a basic shell.
  ///
  /// In en, this message translates to:
  /// **'Run in shell (e.g. git status, ls)…'**
  String get basicShellPrompt;

  /// Day divider in an agent's reading timeline.
  ///
  /// In en, this message translates to:
  /// **'TODAY'**
  String get todayLabel;

  /// Catch-up divider in the Sysop multi-agent screen.
  ///
  /// In en, this message translates to:
  /// **'WHILE YOU WERE AWAY'**
  String get whileYouWereAway;

  /// Button on the inline voice recording bar.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get voiceDiscard;

  /// Button on the inline voice recording bar.
  ///
  /// In en, this message translates to:
  /// **'Send ↑'**
  String get voiceSendArrow;

  /// Hint on the inline voice recording bar.
  ///
  /// In en, this message translates to:
  /// **'Recording · screen stays visible'**
  String get voiceRecordingVisible;

  /// Shown in the inline voice bar while the box's Whisper transcribes the recording.
  ///
  /// In en, this message translates to:
  /// **'Transcribing audio via Whisper…'**
  String get voiceTranscribing;

  /// Subtitle in the Sysop multi-agent screen header.
  ///
  /// In en, this message translates to:
  /// **'{box} · {repos} repos · {agents} agents'**
  String sysopChatSub(String box, int repos, int agents);

  /// Placeholder in the Sysop multi-agent screen dock.
  ///
  /// In en, this message translates to:
  /// **'Coordinate agents or worktrees…'**
  String get sysopCoordinateHint;

  /// Fallback one-line summary on the pinned Sysop card on Home.
  ///
  /// In en, this message translates to:
  /// **'{busy} working · {done} done'**
  String sysopMultiAgentSummary(int busy, int done);

  /// One-line summary on the pinned Sysop card on Home when items are waiting.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item needs you in Inbox.} other{{count} items need you in Inbox.}}'**
  String sysopNeedsAttention(int count);

  /// Short mono tag for a plain shell row.
  ///
  /// In en, this message translates to:
  /// **'shell'**
  String get shellLabel;

  /// The badge of a summary in an agent's timeline: why the sysop wrote it. Sentence case, short: a quiet word beside an icon.
  ///
  /// In en, this message translates to:
  /// **'{cause, select, turn{Turn ended} done{Done} blocked{Blocked} cwd{New folder} asked{You asked} catchup{Catch-up} other{Update}}'**
  String timelinePill(String cause);

  /// The badge of something the sysop did in this tab, in an agent's timeline. Sentence case, short: a quiet word beside an icon.
  ///
  /// In en, this message translates to:
  /// **'{state, select, running{Sysop · running} failed{Sysop · failed} other{Sysop}}'**
  String timelineStepPill(String state);

  /// Title of the card when an agent's own permission dialog (1. Yes / 3. No) is open in its terminal.
  ///
  /// In en, this message translates to:
  /// **'Permission dialog in terminal'**
  String get permissionInTerminal;

  /// Answers an agent's permission dialog with No (its Esc).
  ///
  /// In en, this message translates to:
  /// **'Deny'**
  String get deny;

  /// Shows every key and a field to answer an agent's dialog.
  ///
  /// In en, this message translates to:
  /// **'More keys'**
  String get moreKeys;

  /// The sysop's catch-up in its chat, above the list of agents with a new summary.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 update since {time}:} other{{count} updates since {time}:}}'**
  String catchUpSince(int count, String time);

  /// Under the sysop's catch-up: the newest summary's time.
  ///
  /// In en, this message translates to:
  /// **'{time} · catch-up'**
  String catchUpMeta(String time);

  /// Day divider in an agent's timeline, for what happened yesterday.
  ///
  /// In en, this message translates to:
  /// **'YESTERDAY'**
  String get yesterdayLabel;

  /// The terminal key bar's Tab key.
  ///
  /// In en, this message translates to:
  /// **'Tab'**
  String get keyTab;

  /// What the terminal key bar's ^C key is called for a screen reader: it interrupts the program.
  ///
  /// In en, this message translates to:
  /// **'Ctrl+C'**
  String get keyCtrlC;

  /// The terminal key bar's left arrow, for a screen reader.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get keyLeft;

  /// The terminal key bar's up arrow, for a screen reader.
  ///
  /// In en, this message translates to:
  /// **'Up'**
  String get keyUp;

  /// The terminal key bar's down arrow, for a screen reader.
  ///
  /// In en, this message translates to:
  /// **'Down'**
  String get keyDown;

  /// The terminal key bar's right arrow, for a screen reader.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get keyRight;

  /// The full-screen terminal's field for an agent: what is typed goes into its terminal, with Enter.
  ///
  /// In en, this message translates to:
  /// **'Type to {agent}…'**
  String terminalTypeAgent(String agent);

  /// Header of the Sysop card on Home, beside its state dot: how many agents it watches. Sentence case, read aloud as is.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Watching 1 agent} other{Watching {count} agents}}'**
  String operatorWatching(int count);

  /// Section divider between the Sysop operator deck and repositories on Home.
  ///
  /// In en, this message translates to:
  /// **'WORKSPACES'**
  String get workspacesLabel;

  /// Tooltip for the header button that starts a fresh Sysop conversation.
  ///
  /// In en, this message translates to:
  /// **'New conversation'**
  String get newConversationTooltip;

  /// Title of the dialog that confirms starting a fresh Sysop conversation.
  ///
  /// In en, this message translates to:
  /// **'New Sysop conversation?'**
  String get sysopResetTitle;

  /// Body of the dialog that confirms starting a fresh Sysop conversation.
  ///
  /// In en, this message translates to:
  /// **'Starts a fresh Sysop session. Running agents stay open.'**
  String get sysopResetBody;

  /// The confirm button of the dialog that starts a fresh Sysop conversation.
  ///
  /// In en, this message translates to:
  /// **'New conversation'**
  String get sysopResetConfirm;

  /// Said briefly after a fresh Sysop conversation started.
  ///
  /// In en, this message translates to:
  /// **'Started a new Sysop conversation'**
  String get sysopResetDone;

  /// Title of the dialog when merging a worktree into its base hit conflicts.
  ///
  /// In en, this message translates to:
  /// **'Merge conflict'**
  String get mergeConflictTitle;

  /// Body of the merge-conflict dialog; the conflicting files follow it, one per line.
  ///
  /// In en, this message translates to:
  /// **'{branch} → {base} has conflicts and was left clean.'**
  String mergeConflictBody(String branch, String base);

  /// In the merge-conflict dialog: hands the conflict to the sysop.
  ///
  /// In en, this message translates to:
  /// **'Resolve with Sysop'**
  String get mergeConflictEscalate;

  /// Said briefly after a worktree was merged into its base.
  ///
  /// In en, this message translates to:
  /// **'Merged {branch} into {base}'**
  String mergedInto(String branch, String base);

  /// Said briefly after a parked session was woken.
  ///
  /// In en, this message translates to:
  /// **'Woke {title}'**
  String wokeParked(String title);

  /// In the dock, beside what was just sent by voice: takes it back.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get voiceUndo;

  /// In the dock, beside a voice recording that failed to send: sends it again.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get voiceRetry;

  /// What a screen reader says for Forget on a known box's line of screen 01 (one that unpaired this phone).
  ///
  /// In en, this message translates to:
  /// **'Forget {box}'**
  String connectForgetBox(String box);

  /// Settings' section head of the app's language, after Appearance. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'LANGUAGE'**
  String get languageSection;

  /// The title of the in-app language list (the web and Android before 13, where the system has no per-app language).
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageTitle;

  /// Settings › Language's row: the app's language now; a tap opens the system's per-app language (iOS, Android 13+) or the in-app list.
  ///
  /// In en, this message translates to:
  /// **'App language'**
  String get languageAppLanguage;

  /// The in-app list: follow the phone's language (its second line names the language that gives).
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get languageSystem;

  /// Settings › Language's value when the in-app choice is System: the language that gives.
  ///
  /// In en, this message translates to:
  /// **'System ({language})'**
  String languageSystemNamed(String language);

  /// English. Always written in English, whatever the app's language.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// Brazilian Portuguese. Always written in Portuguese, whatever the app's language.
  ///
  /// In en, this message translates to:
  /// **'Português (Brasil)'**
  String get languagePortuguese;

  /// Under Settings › Language: where the app's language is chosen on this device; the Studio has its own.
  ///
  /// In en, this message translates to:
  /// **'{picker, select, ios{Chosen in the iPhone\'s Settings, as for any app.} android{Chosen in Android\'s App languages, as for any app.} other{On this device only.}} The box\'s own languages are box settings, not this device\'s.'**
  String languageNote(String picker);

  /// Connection › Last problem: what went wrong last with the link. {detail} is the client's or the box's own technical words (not translated); /m/v1 is the protocol path.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, boxSaid{The box answered {detail}} signInAgain{Cloudflare Access: sign in again ({detail})} accessRequired{The box is behind Cloudflare Access: sign in} accessRefused{Cloudflare Access refused the sign-in} unexpected{Unexpected answer: {detail}} unreachable{Unreachable: {detail}} socketClosed{The connection closed} noAnswer{No answer in time: {detail}} otherApi{The box speaks /m/v{boxApi}, this app /m/v1} appTooOld{The box asks for the app {minApp} or newer; this is {thisApp}} other{{detail}}}'**
  String linkProblem(String kind, String detail, String boxApi, String minApp, String thisApp);

  /// The goal sent to the sysop by Resolve with Sysop, after a merge with conflicts (in the app's language: the sysop answers in it).
  ///
  /// In en, this message translates to:
  /// **'Resolve the merge conflict of {branch} into {base}'**
  String mergeConflictGoal(String branch, String base);

  /// As mergeConflictGoal, with the files in conflict, comma-separated.
  ///
  /// In en, this message translates to:
  /// **'Resolve the merge conflict of {branch} into {base} (conflicts: {files})'**
  String mergeConflictGoalFiles(String branch, String base, String files);

  /// The New session sheet's kind for a plain shell, beside the agents' names (Claude, Codex…).
  ///
  /// In en, this message translates to:
  /// **'Shell'**
  String get newSessionShell;

  /// Settings › Appearance › Mode: the choice that follows the phone's own dark or light setting, beside Light and Dark. pt-BR: Sistema.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get appearanceSystem;

  /// In a web address's action sheet (a long press on it in the terminal): opens it in the browser view inside the app.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get linkOpen;

  /// In a web address's action sheet: opens it in the phone's own browser, outside this app.
  ///
  /// In en, this message translates to:
  /// **'Open in another app'**
  String get linkOpenInAnotherApp;

  /// In a web address's action sheet: copies the address.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get linkCopy;

  /// In a web address's action sheet: opens the phone's share sheet with the address.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get linkShare;

  /// In a path's action sheet (a long press on it in the terminal): opens the file of the box in the app's file viewer.
  ///
  /// In en, this message translates to:
  /// **'Open in viewer'**
  String get linkOpenInViewer;

  /// In a path's action sheet: copies the path.
  ///
  /// In en, this message translates to:
  /// **'Copy path'**
  String get linkCopyPath;

  /// In a path's action sheet: opens the phone's share sheet with the path.
  ///
  /// In en, this message translates to:
  /// **'Share path'**
  String get linkSharePath;

  /// In a path's action sheet: writes a message to the sysop that starts with the path; also the title of that message's sheet.
  ///
  /// In en, this message translates to:
  /// **'Tell the sysop about this'**
  String get linkTellSysop;

  /// The hint in the message to the sysop about a path from the terminal.
  ///
  /// In en, this message translates to:
  /// **'What should the sysop do with it?'**
  String get linkTellSysopHint;

  /// Said briefly after a message about a path was sent to the sysop.
  ///
  /// In en, this message translates to:
  /// **'Sent to the sysop'**
  String get linkToldSysop;

  /// Said briefly after a link or path from the terminal was copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get linkCopied;

  /// Said briefly when the phone could not open a web address from the terminal.
  ///
  /// In en, this message translates to:
  /// **'Could not open this link'**
  String get linkOpenFailed;

  /// Button: wakes the parked session of a closed tab and opens it.
  ///
  /// In en, this message translates to:
  /// **'Wake'**
  String get closedTabWake;

  /// Button: leaves a closed tab's Lens for the home screen.
  ///
  /// In en, this message translates to:
  /// **'Back to home'**
  String get closedTabHome;

  /// Title of a closed tab this app never saw, so has no name for.
  ///
  /// In en, this message translates to:
  /// **'A closed session'**
  String get closedTabUnknown;

  /// Title of Settings › Autonomy: the list of the sysop's autonomy levels.
  ///
  /// In en, this message translates to:
  /// **'Sysop autonomy'**
  String get sysopConfigTitle;

  /// Footer under the list of autonomy levels: where the choice lives, when it applies, and that raising it is checked.
  ///
  /// In en, this message translates to:
  /// **'Kept on the box, for every device; the sysop follows it from its next goal. More autonomy asks for Face ID, a fingerprint or your confirmation first.'**
  String get sysopConfigNote;

  /// The confirm (and the biometric prompt's reason) before giving the sysop more autonomy.
  ///
  /// In en, this message translates to:
  /// **'Change the sysop to {level}?'**
  String sysopConfigRaiseTitle(String level);

  /// The button that confirms more autonomy for the sysop.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get sysopConfigRaise;

  /// The exact change, in the step-up sheet before more autonomy.
  ///
  /// In en, this message translates to:
  /// **'Autonomy: {from} → {to}'**
  String sysopConfigChange(String from, String to);

  /// Home's head, under the box's name: how many agents (the part always shown).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 agent} other{{count} agents}}'**
  String homeSubAgents(int count);

  /// Home's head: how many agents are working (dropped second when the line is narrow).
  ///
  /// In en, this message translates to:
  /// **'{count} busy'**
  String homeSubBusy(int count);

  /// Home's head: how many plain shells (dropped first when the line is narrow).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 shell} other{{count} shells}}'**
  String homeSubShells(int count);

  /// Screen reader hint on Home's head (box name and status): a tap opens the Box hub.
  ///
  /// In en, this message translates to:
  /// **'Opens the box'**
  String get homeHeadHint;

  /// The Box hub's title when the box has no name yet.
  ///
  /// In en, this message translates to:
  /// **'Box'**
  String get hubTitle;

  /// Box hub section head, over Previews, Usage and Files (uppercase like the other section heads).
  ///
  /// In en, this message translates to:
  /// **'ON THE BOX'**
  String get hubOnTheBox;

  /// Box hub row: the box's dev servers.
  ///
  /// In en, this message translates to:
  /// **'Previews'**
  String get hubPreviews;

  /// Box hub row: what the agents spent.
  ///
  /// In en, this message translates to:
  /// **'Usage'**
  String get hubUsage;

  /// Value of the Box hub's Usage row: the spend of the last 24 hours, already formatted as money.
  ///
  /// In en, this message translates to:
  /// **'{amount} today'**
  String hubUsageToday(String amount);

  /// Box hub row: browse the box's folders.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get hubFiles;

  /// Title of the Previews screen: the box's dev servers (web pages a program serves on a port).
  ///
  /// In en, this message translates to:
  /// **'Previews'**
  String get previewsTitle;

  /// Section of the Previews list: the dev servers shared with swarmbox-preview, which the phone can open.
  ///
  /// In en, this message translates to:
  /// **'SHARED'**
  String get previewsShared;

  /// Section of the Previews list: servers listening in a repository of the box, not shared yet.
  ///
  /// In en, this message translates to:
  /// **'DETECTED, NOT SHARED'**
  String get previewsDetected;

  /// Under the Detected section: what these rows are and how to reach one.
  ///
  /// In en, this message translates to:
  /// **'Servers listening in a repository of the box. Share one from the box to open it here.'**
  String get previewsDetectedNote;

  /// A dev server's state, one word beside its icon: up answers HTTP, listening has no HTTP answer, down has nothing listening.
  ///
  /// In en, this message translates to:
  /// **'{state, select, up{Up} listening{Listening} down{Down} other{Unknown}}'**
  String previewsState(String state);

  /// How long the dev server took to answer, in milliseconds.
  ///
  /// In en, this message translates to:
  /// **'{ms} ms'**
  String previewsLatency(int ms);

  /// Beside a repository's name: the server runs in a worktree.
  ///
  /// In en, this message translates to:
  /// **'worktree'**
  String get previewsWorktree;

  /// What a screen reader says for a preview row.
  ///
  /// In en, this message translates to:
  /// **'{name}, port {port}, {state}'**
  String previewsRowLabel(String name, int port, String state);

  /// Action: opens the preview in the browser view inside the app.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get previewsOpen;

  /// Action: opens the preview in the phone's browser, outside the app.
  ///
  /// In en, this message translates to:
  /// **'Open in another app'**
  String get previewsOpenInAnotherApp;

  /// Action: copies the preview's address.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get previewsCopyLink;

  /// Swipe action on a preview row: copies its address.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get previewsCopy;

  /// Action: shares the preview's address through the system's share sheet.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get previewsShare;

  /// Action: copies the command that shares a dev server from the box (swarmbox-preview <port>).
  ///
  /// In en, this message translates to:
  /// **'Copy command'**
  String get previewsCopyCommand;

  /// Said briefly after something was copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get previewsCopied;

  /// Said briefly when the phone could not open a preview's address.
  ///
  /// In en, this message translates to:
  /// **'Could not open this preview'**
  String get previewsOpenFailed;

  /// In a down preview's sheet: why it does not open.
  ///
  /// In en, this message translates to:
  /// **'Nothing answers on this port now. Start its server in the box again.'**
  String get previewsDownLine;

  /// In a detected server's sheet, above the command that shares it.
  ///
  /// In en, this message translates to:
  /// **'Not shared yet: run this in the box to open it here and through the tunnel.'**
  String get previewsDetectedLine;

  /// Title of the empty Previews screen.
  ///
  /// In en, this message translates to:
  /// **'No previews yet'**
  String get previewsEmptyTitle;

  /// The empty Previews screen: how a dev server gets here. Keep swarmbox-preview; translate <port>.
  ///
  /// In en, this message translates to:
  /// **'Start a dev server in the box on 127.0.0.1, then share it with swarmbox-preview <port>. It shows up here.'**
  String get previewsEmptyLine;

  /// The command shown and copied on the empty Previews screen; translate only <port>.
  ///
  /// In en, this message translates to:
  /// **'swarmbox-preview <port>'**
  String get previewsEmptyCommand;

  /// A line over the Previews list when the last read failed.
  ///
  /// In en, this message translates to:
  /// **'The box did not answer: the list tries again in a few seconds.'**
  String get previewsFailed;

  /// The Previews screen when the box is too old to list them.
  ///
  /// In en, this message translates to:
  /// **'This box does not serve its previews to the app. Update the box to see them here.'**
  String get previewsUnsupported;

  /// Settings › This box: the row that opens the Previews screen.
  ///
  /// In en, this message translates to:
  /// **'Previews'**
  String get previewsSettingsRow;

  /// Beside the Previews row: how many shared previews answer now.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{none up} =1{1 up} other{{count} up}}'**
  String previewsCount(int count);

  /// Title of the Usage screen (what the agents spent), and its row in Settings.
  ///
  /// In en, this message translates to:
  /// **'Usage'**
  String get usageTitle;

  /// Segment of Usage's period control: the last 24 hours. Short.
  ///
  /// In en, this message translates to:
  /// **'24 h'**
  String get usageRange24h;

  /// Segment of Usage's period control: the last 7 days. Short.
  ///
  /// In en, this message translates to:
  /// **'7 d'**
  String get usageRange7d;

  /// Segment of Usage's period control: the last 30 days. Short.
  ///
  /// In en, this message translates to:
  /// **'30 d'**
  String get usageRange30d;

  /// Segment of Usage's period control: all the history.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get usageRangeAll;

  /// The chosen period in words, under a drill-down's title and in the chart's spoken summary.
  ///
  /// In en, this message translates to:
  /// **'{range, select, day{Last 24 hours} week{Last 7 days} month{Last 30 days} other{All time}}'**
  String usageRangeLong(String range);

  /// Segment of Usage's switch: count in tokens.
  ///
  /// In en, this message translates to:
  /// **'Tokens'**
  String get usageMeasureTokens;

  /// Under the hero number: the spend went up against the previous period of the same length.
  ///
  /// In en, this message translates to:
  /// **'{pct} more than the {range, select, day{24 hours} week{7 days} other{30 days}} before'**
  String usageChangeUp(String pct, String range);

  /// Under the hero number: the spend went down against the previous period of the same length.
  ///
  /// In en, this message translates to:
  /// **'{pct} less than the {range, select, day{24 hours} week{7 days} other{30 days}} before'**
  String usageChangeDown(String pct, String range);

  /// Under the hero number: no change against the previous period.
  ///
  /// In en, this message translates to:
  /// **'Same as the {range, select, day{24 hours} week{7 days} other{30 days}} before'**
  String usageChangeSame(String range);

  /// The pace of spend: what 30 days would cost at the period's rate.
  ///
  /// In en, this message translates to:
  /// **'≈ {amount} / 30 days at this pace'**
  String usagePaceMonth(String amount);

  /// The pace of spend: the period's average per day.
  ///
  /// In en, this message translates to:
  /// **'≈ {amount} a day'**
  String usagePaceDay(String amount);

  /// While a finger is on a bar: that bar's share of the whole period.
  ///
  /// In en, this message translates to:
  /// **'{pct} of the period'**
  String usageShareOfRange(String pct);

  /// The label of a bar that covers a week.
  ///
  /// In en, this message translates to:
  /// **'Week of {date}'**
  String usageWeekOf(String date);

  /// A number of tokens, already shortened (12.4M).
  ///
  /// In en, this message translates to:
  /// **'{count} tokens'**
  String usageTokenCount(String count);

  /// What tapping the agent chip over the chart does (a screen reader's hint): drop the filter.
  ///
  /// In en, this message translates to:
  /// **'Show every agent'**
  String get usageShowAll;

  /// What a screen reader says for the bar chart.
  ///
  /// In en, this message translates to:
  /// **'{range}, {total}. Highest {when}, {peak}.'**
  String usageChartSummary(String range, String total, String when, String peak);

  /// A screen reader's hint for the bar chart.
  ///
  /// In en, this message translates to:
  /// **'Touch and drag across the bars to read each one.'**
  String get usageChartHint;

  /// Section head over the drill-downs (by agent, model, worktree, cache).
  ///
  /// In en, this message translates to:
  /// **'WHERE IT WENT'**
  String get usageBreakdown;

  /// Drill-down row and screen title: spend per agent.
  ///
  /// In en, this message translates to:
  /// **'By agent'**
  String get usageByAgent;

  /// Drill-down row and screen title: spend per model.
  ///
  /// In en, this message translates to:
  /// **'By model'**
  String get usageByModel;

  /// Drill-down row and screen title: spend per worktree (folder) and agent.
  ///
  /// In en, this message translates to:
  /// **'By worktree'**
  String get usageByWorktree;

  /// Drill-down row and screen title: what the prompt cache did.
  ///
  /// In en, this message translates to:
  /// **'Cache'**
  String get usageCache;

  /// The share of the input read back from the cache. 'cache hit' stays in English in pt-BR.
  ///
  /// In en, this message translates to:
  /// **'{pct} cache hit'**
  String usageCacheHit(String pct);

  /// Under the Cache screen's big percentage: the share of the input read back from the cache (kept in English in pt-BR).
  ///
  /// In en, this message translates to:
  /// **'Cache hit'**
  String get usageCacheHitRate;

  /// How many agent sessions.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 session} other{{count} sessions}}'**
  String usageSessions(int count);

  /// How many requests to the model.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 request} other{{count} requests}}'**
  String usageMessages(int count);

  /// A model the box has no price for: its tokens are in no cost.
  ///
  /// In en, this message translates to:
  /// **'no list price'**
  String get usageNoPrice;

  /// Under the list of agents in By agent.
  ///
  /// In en, this message translates to:
  /// **'Tap an agent to show only it on the chart.'**
  String get usageByAgentHint;

  /// Under the list of By worktree.
  ///
  /// In en, this message translates to:
  /// **'A session counts for the folder it started in.'**
  String get usageByWorktreeNote;

  /// Under the cache hit rate: what the cache saved.
  ///
  /// In en, this message translates to:
  /// **'Saved ≈ {amount} against the input price'**
  String usageCacheSaved(String amount);

  /// Row: tokens read back from the cache (the vendors' word, kept in English in pt-BR).
  ///
  /// In en, this message translates to:
  /// **'Cache read'**
  String get usageCacheReads;

  /// Row: tokens written to the cache (the vendors' word, kept in English in pt-BR).
  ///
  /// In en, this message translates to:
  /// **'Cache write'**
  String get usageCacheWrites;

  /// Row: input tokens that did not come from the cache.
  ///
  /// In en, this message translates to:
  /// **'Uncached input'**
  String get usageCacheInput;

  /// Section head of the Cache screen: the cache hit of each model.
  ///
  /// In en, this message translates to:
  /// **'CACHE HIT BY MODEL'**
  String get usageCacheByModel;

  /// Note at the foot of the Cache screen.
  ///
  /// In en, this message translates to:
  /// **'Cache hit = cache read ÷ input. It falls with a new session, a long pause or a change at the start of the prompt.'**
  String get usageCacheDefinition;

  /// Foot note of Usage.
  ///
  /// In en, this message translates to:
  /// **'An estimate at list prices of {date}, not a bill.'**
  String usagePricesAsOf(String date);

  /// Foot note when the box cut a list.
  ///
  /// In en, this message translates to:
  /// **'Some rows were left out; the totals count everything.'**
  String get usageTruncated;

  /// Usage with no usage in the period: title.
  ///
  /// In en, this message translates to:
  /// **'Nothing spent'**
  String get usageEmptyTitle;

  /// Usage with no usage in the period: the line under the title.
  ///
  /// In en, this message translates to:
  /// **'No agent used a model in this period. Try a longer one.'**
  String get usageEmptyBody;

  /// Usage on a box too old to serve it: title.
  ///
  /// In en, this message translates to:
  /// **'This box does not report usage'**
  String get usageUnsupportedTitle;

  /// Usage on a box too old to serve it: what to do.
  ///
  /// In en, this message translates to:
  /// **'Update SwarmBox on the box to see what the agents spend.'**
  String get usageUnsupportedBody;

  /// Usage when the box has no ledger: title.
  ///
  /// In en, this message translates to:
  /// **'No usage to read yet'**
  String get usageUnavailableTitle;

  /// Usage when the box has no ledger: what to do.
  ///
  /// In en, this message translates to:
  /// **'The box has no usage report: update its image.'**
  String get usageUnavailableBody;

  /// Usage when the read failed: title.
  ///
  /// In en, this message translates to:
  /// **'Could not read the usage'**
  String get usageFailedTitle;

  /// Usage when the read failed: what to do.
  ///
  /// In en, this message translates to:
  /// **'Pull down to try again.'**
  String get usageFailedBody;

  /// Button: read the usage again.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get usageRetry;

  /// App bar button of the file viewer: shares the file itself through the system's share sheet.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get viewerShare;

  /// App bar button of the file viewer: shows a Markdown, JSON or table file as its plain text.
  ///
  /// In en, this message translates to:
  /// **'Show source'**
  String get viewerShowSource;

  /// App bar button of the file viewer: back from the plain text to the formatted page, tree or table.
  ///
  /// In en, this message translates to:
  /// **'Show formatted'**
  String get viewerShowFormatted;

  /// App bar toggle of the code viewer: long lines wrap onto the next line instead of scrolling sideways.
  ///
  /// In en, this message translates to:
  /// **'Wrap lines'**
  String get viewerWrapLines;

  /// Title of the sheet a tap on the file viewer's title opens: the file's whole path, to copy.
  ///
  /// In en, this message translates to:
  /// **'Full path'**
  String get viewerFullPath;

  /// Button of the full-path sheet: copies the file's path.
  ///
  /// In en, this message translates to:
  /// **'Copy path'**
  String get viewerCopyPath;

  /// Said briefly after something of a file (its path, a code block, a value) was copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get viewerCopied;

  /// Button on a code block of a Markdown file: copies the code.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get viewerCopyCode;

  /// Chip over a Mermaid block of a Markdown file, whose source is shown (the diagram is not drawn yet).
  ///
  /// In en, this message translates to:
  /// **'Mermaid diagram'**
  String get viewerDiagram;

  /// Under a long file the viewer shows only the start of. shown and size are sizes such as '256 KB' and '1.2 MB'.
  ///
  /// In en, this message translates to:
  /// **'Showing the first {shown} of {size}'**
  String viewerTruncated(String shown, String size);

  /// Button under a truncated file: reads more of it.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get viewerLoadMore;

  /// Under a table of separated values when the file has more rows than shown.
  ///
  /// In en, this message translates to:
  /// **'The first {count} rows'**
  String viewerRowsCut(int count);

  /// Title of the sheet that shows one row of a table, field by field.
  ///
  /// In en, this message translates to:
  /// **'Row {number}'**
  String viewerRowTitle(int number);

  /// What a folded JSON object holds.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 key} other{{count} keys}}'**
  String viewerJsonKeys(int count);

  /// What a folded JSON array holds.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String viewerJsonItems(int count);

  /// Above the plain text of a .json file that does not parse.
  ///
  /// In en, this message translates to:
  /// **'This JSON could not be read: its source is shown'**
  String get viewerNotJson;

  /// Under a picture's name in the full-screen viewer: which picture of the folder it is.
  ///
  /// In en, this message translates to:
  /// **'{index} of {count}'**
  String viewerImageCount(int index, int count);

  /// The main button for a file the phone does not show itself: the share sheet, to open it in another app.
  ///
  /// In en, this message translates to:
  /// **'Open in…'**
  String get viewerOpenIn;

  /// Under the name and size of a PDF, video, web page or binary file in the viewer.
  ///
  /// In en, this message translates to:
  /// **'Another app on this device opens it.'**
  String get viewerOtherHint;

  /// What a file the viewer does not draw is, before its size.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, pdf{PDF document} video{Video} audio{Audio} html{Web page} other{File}}'**
  String viewerKind(String kind);

  /// Title of the viewer's error state, by why the file could not be read.
  ///
  /// In en, this message translates to:
  /// **'{problem, select, notFound{This file is not there anymore} outsideRoot{This file is outside the folders the box shares} restricted{The box never shows this file} tooLarge{This file is too large for the phone} folder{This is a folder} notText{This file is not text} unsupported{This box does not show files yet} unreachable{The box cannot be reached} other{The file could not be read}}'**
  String viewerProblem(String problem);

  /// Under the viewer's error title: what the person can do.
  ///
  /// In en, this message translates to:
  /// **'{problem, select, restricted{Keys, logins and the box\'s own settings stay on the box.} unsupported{Update the box to open files from the app.} notFound{It may have moved or been deleted.} unreachable{Pull down to try again.} other{Pull down to try again.}}'**
  String viewerProblemHint(String problem);

  /// Button of the viewer's error state.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get viewerRetry;

  /// Said briefly when the file could not be downloaded for the share sheet.
  ///
  /// In en, this message translates to:
  /// **'Could not share this file'**
  String get viewerShareFailed;

  /// In place of a picture that did not load.
  ///
  /// In en, this message translates to:
  /// **'This picture could not be shown'**
  String get viewerImageFailed;

  /// Read by screen readers for a ticked item of a Markdown task list.
  ///
  /// In en, this message translates to:
  /// **'done'**
  String get viewerChecked;

  /// Read by screen readers for an unticked item of a Markdown task list.
  ///
  /// In en, this message translates to:
  /// **'to do'**
  String get viewerUnchecked;

  /// Title of a GitHub alert block in a Markdown file.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, note{Note} tip{Tip} important{Important} warning{Warning} caution{Caution} other{Note}}'**
  String viewerAlert(String kind);

  /// Read by screen readers while the viewer's placeholder shows.
  ///
  /// In en, this message translates to:
  /// **'Loading the file'**
  String get viewerLoading;

  /// The sysop's context of a repository, in its group's head, after the book icon: ready with how long ago it was written (2h), or its state.
  ///
  /// In en, this message translates to:
  /// **'{state, select, ready{ready · {age}} writing{writing} stuck{no answer} other{failed}}'**
  String repoHeadContext(String state, String age);

  /// A repository's commits of its main branch not on its upstream, in its group's head after an up arrow.
  ///
  /// In en, this message translates to:
  /// **'{count} to push'**
  String repoHeadToPush(int count);

  /// A repository's changes not committed in its main checkout, in its group's head after a dot.
  ///
  /// In en, this message translates to:
  /// **'{count} changed'**
  String repoHeadChanged(int count);

  /// How many agents a folded repository group holds, in its head.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 agent} other{{count} agents}}'**
  String repoHeadAgents(int count);

  /// What a tap on a repository's group head does, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Shows its status and actions'**
  String get repoHeadHint;

  /// The chevron that shows or hides a repository's agents, for screen readers (they also say expanded or collapsed).
  ///
  /// In en, this message translates to:
  /// **'Agents of {name}'**
  String repoFold(String name);

  /// The sysop's context of a repository, as screen readers say it in the group head's sentence.
  ///
  /// In en, this message translates to:
  /// **'{state, select, ready{context ready} writing{context being written} stuck{context writing, no answer} other{context failed}}'**
  String repoSpokenContext(String state);

  /// After 'context ready', for screen readers.
  ///
  /// In en, this message translates to:
  /// **'written just now'**
  String get repoSpokenWrittenNow;

  /// After 'context ready', for screen readers.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{written 1 minute ago} other{written {n} minutes ago}}'**
  String repoSpokenWrittenMinutes(int n);

  /// After 'context ready', for screen readers.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{written 1 hour ago} other{written {n} hours ago}}'**
  String repoSpokenWrittenHours(int n);

  /// After 'context ready', for screen readers.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{written 1 day ago} other{written {n} days ago}}'**
  String repoSpokenWrittenDays(int n);

  /// Commits of a repository's main branch not on its upstream, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 commit to push} other{{count} commits to push}}'**
  String repoSpokenToPush(int count);

  /// Commits of the upstream the main branch does not have, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 commit behind its upstream} other{{count} commits behind its upstream}}'**
  String repoSpokenBehind(int count);

  /// Changes not committed in a repository's main checkout, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 uncommitted change} other{{count} uncommitted changes}}'**
  String repoSpokenChanged(int count);

  /// The repository sheet's first section: its main branch and its context.
  ///
  /// In en, this message translates to:
  /// **'STATUS'**
  String get repoSheetStatus;

  /// Commits of the upstream the main branch does not have, on the main branch's row of the repository sheet.
  ///
  /// In en, this message translates to:
  /// **'{count} behind'**
  String repoSheetBehind(int count);

  /// The main branch's row of the repository sheet when nothing is to push, pull or commit.
  ///
  /// In en, this message translates to:
  /// **'up to date'**
  String get repoSheetUpToDate;

  /// Under the main branch's name in the repository sheet: its upstream (origin/main).
  ///
  /// In en, this message translates to:
  /// **'tracks {upstream}'**
  String repoSheetTracks(String upstream);

  /// Under the main branch's name in the repository sheet, when it has no upstream.
  ///
  /// In en, this message translates to:
  /// **'no upstream'**
  String get repoSheetNoUpstream;

  /// The repository sheet's row of the sysop's context of the repository (what new sessions start with).
  ///
  /// In en, this message translates to:
  /// **'Repository context'**
  String get repoSheetContext;

  /// The repository sheet's action that opens New agent in this repository.
  ///
  /// In en, this message translates to:
  /// **'New agent here'**
  String get repoSheetNewAgent;

  /// The repository sheet's action that opens the repository's folder in the file browser.
  ///
  /// In en, this message translates to:
  /// **'Browse files'**
  String get repoSheetBrowse;

  /// The repository sheet's action that asks the sysop to merge every worktree that waits.
  ///
  /// In en, this message translates to:
  /// **'Merge all with the sysop'**
  String get repoSheetMergeAll;

  /// Under Merge all in the repository sheet.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 worktree waits} other{{count} worktrees wait}}'**
  String repoSheetWaiting(int count);

  /// Title of the confirm before asking the sysop to merge all of a repository's worktrees.
  ///
  /// In en, this message translates to:
  /// **'Merge every worktree of {repo}?'**
  String repoMergeAllTitle(String repo);

  /// Body of the confirm before Merge all: the branches, comma-separated.
  ///
  /// In en, this message translates to:
  /// **'The sysop merges {branches}, one at a time, each into its base, and asks you when one conflicts.'**
  String repoMergeAllBody(String branches);

  /// The confirm's button that sends Merge all to the sysop.
  ///
  /// In en, this message translates to:
  /// **'Ask the sysop'**
  String get repoMergeAllConfirm;

  /// The goal Merge all sends to the sysop, in the app's language (the sysop answers in it).
  ///
  /// In en, this message translates to:
  /// **'Merge every worktree of {repo} that waits ({branches}) into its base, one at a time. Stop and ask me if one conflicts.'**
  String repoMergeAllGoal(String repo, String branches);

  /// An action on an agent's tab: rename it (context sheet, rename sheet's button).
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get agentActionRename;

  /// An action on an agent's tab: interrupt what it is doing (swipe button, context sheet).
  ///
  /// In en, this message translates to:
  /// **'Interrupt'**
  String get agentActionInterrupt;

  /// An action on an agent: copy the name of its git branch.
  ///
  /// In en, this message translates to:
  /// **'Copy branch'**
  String get agentActionCopyBranch;

  /// An action on an agent's tab: close it (swipe button, context sheet, the confirm's button).
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get agentActionClose;

  /// The Lens header's button that opens the agent's actions (screen readers).
  ///
  /// In en, this message translates to:
  /// **'Agent actions'**
  String get agentActionMenu;

  /// The short word on the swipe button that points the sysop at this agent.
  ///
  /// In en, this message translates to:
  /// **'Point'**
  String get agentSwipePoint;

  /// The short word on the swipe button that stops pointing the sysop at this agent.
  ///
  /// In en, this message translates to:
  /// **'Unpoint'**
  String get agentSwipeUnpoint;

  /// Said after an interrupt was sent to an agent.
  ///
  /// In en, this message translates to:
  /// **'Interrupted {name}'**
  String agentInterrupted(String name);

  /// The destructive confirm's title before closing an agent's tab.
  ///
  /// In en, this message translates to:
  /// **'Close {name}?'**
  String agentCloseTitle(String name);

  /// In the close confirm, when the agent is working or blocked.
  ///
  /// In en, this message translates to:
  /// **'It is working: closing stops what it is doing.'**
  String get agentCloseWorking;

  /// In the close confirm: what happens to a pinned session.
  ///
  /// In en, this message translates to:
  /// **'Its session is parked, to wake later with its conversation.'**
  String get agentCloseParked;

  /// In the close confirm: a pinned session in a worktree.
  ///
  /// In en, this message translates to:
  /// **'Its session is parked with its worktree {branch} and the commits in it, to wake later.'**
  String agentCloseParkedWorktree(String branch);

  /// In the close confirm: an unpinned session in a worktree; the worktree waits on home.
  ///
  /// In en, this message translates to:
  /// **'Its worktree {branch} and the commits in it are kept as pending, to merge or remove.'**
  String agentClosePending(String branch);

  /// In the close confirm: neither a pin nor a worktree.
  ///
  /// In en, this message translates to:
  /// **'The tab closes, and nothing is kept to wake.'**
  String get agentCloseEnds;

  /// Said after an agent's tab was closed.
  ///
  /// In en, this message translates to:
  /// **'Closed {name}'**
  String agentClosed(String name);

  /// The rename sheet's title.
  ///
  /// In en, this message translates to:
  /// **'Rename the tab'**
  String get agentRenameTitle;

  /// The rename field's hint when empty.
  ///
  /// In en, this message translates to:
  /// **'Tab name'**
  String get agentRenameHint;

  /// The home folder's name in the folder browser's title and breadcrumbs.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get folderHome;

  /// Beside a folder's name: how many entries it shows.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{empty} =1{1 item} other{{count} items}}'**
  String folderItems(int count);

  /// A folder's entries ordered by name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get folderSortName;

  /// A folder's entries ordered by date changed, newest first.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get folderSortDate;

  /// The button of a folder that holds only hidden files.
  ///
  /// In en, this message translates to:
  /// **'Show hidden files'**
  String get folderShowHidden;

  /// In place of the entries of an empty folder.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty'**
  String get folderEmpty;

  /// In place of the entries of a folder whose entries are all hidden.
  ///
  /// In en, this message translates to:
  /// **'Only hidden files here'**
  String get folderOnlyHidden;

  /// Read by screen readers: what a long press on a folder entry does.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get folderActions;

  /// Under a folder's entries when the box listed only the first ones.
  ///
  /// In en, this message translates to:
  /// **'Showing the first {count}'**
  String folderTruncated(int count);

  /// After folderTruncated: how many entries were left out.
  ///
  /// In en, this message translates to:
  /// **'{count} more not listed'**
  String folderOmitted(int count);

  /// After folderTruncated, when the box stopped counting.
  ///
  /// In en, this message translates to:
  /// **'more than {count} not listed'**
  String folderOmittedAtLeast(int count);

  /// In place of a folder's entries when they could not be read.
  ///
  /// In en, this message translates to:
  /// **'{problem, select, notFound{This folder is not there anymore} outsideRoot{This folder is outside the folders the box shares} restricted{The box never shows this folder} unsupported{This box does not show files yet} unreachable{The box cannot be reached} other{The folder could not be read}}'**
  String folderProblem(String problem);

  /// Read by screen readers while the folder's placeholder shows.
  ///
  /// In en, this message translates to:
  /// **'Loading the folder'**
  String get folderLoading;

  /// The agent actions entry (Lens and home long press) that opens the agent's folder in the folder browser.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get lensFiles;

  /// Screen reader label of a tab chip in the sysop's words or a summary; a tap opens the tab's Lens.
  ///
  /// In en, this message translates to:
  /// **'{name}, open its tab'**
  String tabRefOpen(String name);

  /// Screen reader label of a dimmed chip of a tab the box has closed; a tap still opens its Lens.
  ///
  /// In en, this message translates to:
  /// **'{name}, closed'**
  String tabRefClosed(String name);

  /// Screen reader label of a dimmed chip of a tab the app never saw (closed before); not tappable.
  ///
  /// In en, this message translates to:
  /// **'{name}, a tab no longer open'**
  String tabRefGone(String name);

  /// Screen reader label for the ^D key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Ctrl+D'**
  String get terminalKeyCtrlD;

  /// Screen reader label for the ^Z key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Ctrl+Z'**
  String get terminalKeyCtrlZ;

  /// Screen reader label for the ^L key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Ctrl+L'**
  String get terminalKeyCtrlL;

  /// Screen reader label for the ^R key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Ctrl+R'**
  String get terminalKeyCtrlR;

  /// Screen reader label for the ^A key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Ctrl+A'**
  String get terminalKeyCtrlA;

  /// Screen reader label for the ^E key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Ctrl+E'**
  String get terminalKeyCtrlE;

  /// Screen reader label for the Shift+Tab key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Shift+Tab'**
  String get terminalKeyShiftTab;

  /// Label and screen reader name for the Home key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get terminalKeyHome;

  /// Label and screen reader name for the End key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get terminalKeyEnd;

  /// Screen reader label for the PgUp key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Page Up'**
  String get terminalKeyPgUp;

  /// Screen reader label for the PgDn key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Page Down'**
  String get terminalKeyPgDn;

  /// Screen reader label for the | symbol key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Pipe'**
  String get terminalKeyPipe;

  /// Screen reader label for the ~ symbol key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Tilde'**
  String get terminalKeyTilde;

  /// Screen reader label for the / symbol key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Slash'**
  String get terminalKeySlash;

  /// Screen reader label for the - symbol key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Hyphen'**
  String get terminalKeyHyphen;

  /// Screen reader label for the _ symbol key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Underscore'**
  String get terminalKeyUnderscore;

  /// Screen reader label for the ` symbol key on the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Backtick'**
  String get terminalKeyBacktick;

  /// Screen reader label for a page indicator dot of the terminal accessory bar.
  ///
  /// In en, this message translates to:
  /// **'Keys page {page} of {total}'**
  String terminalKeyPage(int page, int total);

  /// Action in the terminal context menu and key bar that pastes the clipboard.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get terminalPaste;

  /// Action in the terminal long-press context menu that copies the visible screen with wrapped lines rejoined.
  ///
  /// In en, this message translates to:
  /// **'Copy screen'**
  String get terminalCopyScreen;

  /// Confirmation shown after Copy screen writes to the clipboard.
  ///
  /// In en, this message translates to:
  /// **'Screen copied'**
  String get terminalScreenCopied;

  /// Notice shown when Paste is tapped and the clipboard has no text.
  ///
  /// In en, this message translates to:
  /// **'Clipboard is empty'**
  String get terminalClipboardEmpty;

  /// Heading of the confirmation sheet shown before pasting multiple lines into the terminal.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Paste 1 line?} other{Paste {count} lines?}}'**
  String terminalPasteTitle(int count);

  /// Short explanation inside the multi-line paste confirmation sheet.
  ///
  /// In en, this message translates to:
  /// **'Each line runs as if you pressed Enter in this terminal.'**
  String get terminalPasteNote;

  /// Confirm button of the multi-line paste confirmation sheet.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get terminalPasteConfirm;

  /// Transient badge shown over the terminal while pinching to change its font size.
  ///
  /// In en, this message translates to:
  /// **'{size} pt'**
  String terminalFontSize(int size);

  /// Transient badge shown when a two-finger double-tap resets the terminal font size.
  ///
  /// In en, this message translates to:
  /// **'Default · {size} pt'**
  String terminalFontSizeReset(int size);

  /// Heading of the sheet opened by tapping the truncated folder path in the terminal head.
  ///
  /// In en, this message translates to:
  /// **'Working folder'**
  String get terminalCwdTitle;

  /// Action in the terminal working-folder sheet that copies the full path.
  ///
  /// In en, this message translates to:
  /// **'Copy path'**
  String get terminalCwdCopy;

  /// Confirmation shown after copying the terminal working folder path.
  ///
  /// In en, this message translates to:
  /// **'Path copied'**
  String get terminalCwdCopied;

  /// Action in the terminal working-folder sheet that opens the folder in the file browser.
  ///
  /// In en, this message translates to:
  /// **'Browse files'**
  String get terminalCwdBrowse;

  /// Settings: the section of touch feedback (haptics).
  ///
  /// In en, this message translates to:
  /// **'FEEDBACK'**
  String get feedbackSection;

  /// Settings: the switch that turns the phone's touch feedback (vibrations) on or off.
  ///
  /// In en, this message translates to:
  /// **'Haptics'**
  String get feedbackHaptics;

  /// Settings: under the haptics switch, where they are felt.
  ///
  /// In en, this message translates to:
  /// **'Felt when you hold to allow, deny, speak, pull to refresh, and when an approval arrives.'**
  String get feedbackHapticsLine;

  /// Settings: under the haptics switch, on a device that cannot vibrate (the web).
  ///
  /// In en, this message translates to:
  /// **'This device has no haptics.'**
  String get feedbackHapticsNone;

  /// Screen reader label of home's skeleton while the app reads its paired boxes.
  ///
  /// In en, this message translates to:
  /// **'Loading your box'**
  String get homeStateLoading;

  /// Home, on a box with no agents, shells or parked sessions: the empty state's title.
  ///
  /// In en, this message translates to:
  /// **'No sessions yet'**
  String get homeStateEmptyTitle;

  /// Home's empty state: under the title, what to do next.
  ///
  /// In en, this message translates to:
  /// **'Start an agent in one of your repositories, or tell the sysop what you want done.'**
  String get homeStateEmptyBody;

  /// Home's empty state: the second button, which opens the conversation with the sysop.
  ///
  /// In en, this message translates to:
  /// **'Ask the sysop'**
  String get homeStateAskSysop;

  /// Home's banner while the link to the box is lost; the list under it is the last state, dimmed. {time} is when the box was last seen live.
  ///
  /// In en, this message translates to:
  /// **'Offline since {time} · showing what the box last said'**
  String homeStateOfflineSince(DateTime time);

  /// Home's banner while the link is lost, when the app never saw the box live.
  ///
  /// In en, this message translates to:
  /// **'Offline · showing what the box last said'**
  String get homeStateOffline;

  /// Home's banner, under the offline line, once the link has been lost for 10 seconds.
  ///
  /// In en, this message translates to:
  /// **'Still trying. Check the box is running (swarmbox on the host) or your tunnel.'**
  String get homeStateStuck;

  /// Home's offline banner: the button that makes the link try again now.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get homeStateRetry;

  /// Home's banner for 2 seconds after the link to the box came back.
  ///
  /// In en, this message translates to:
  /// **'Back online'**
  String get homeStateBack;

  /// Settings: the section for local notifications and the app icon badge.
  ///
  /// In en, this message translates to:
  /// **'NOTIFICATIONS'**
  String get notifSection;

  /// Settings › Notifications: row that asks the system or browser for notification permission in context.
  ///
  /// In en, this message translates to:
  /// **'Allow notifications'**
  String get notifEnable;

  /// Settings › Notifications: trailing state on the Allow notifications row before permission is granted.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get notifEnableValue;

  /// Settings › Notifications: trailing value when notifications are denied at the OS or browser level.
  ///
  /// In en, this message translates to:
  /// **'Off in system'**
  String get notifBlockedValue;

  /// Settings › Notifications: per-kind switch for held actions waiting for approval.
  ///
  /// In en, this message translates to:
  /// **'Approvals'**
  String get notifApprovals;

  /// Settings › Notifications: per-kind switch for questions from the sysop.
  ///
  /// In en, this message translates to:
  /// **'Questions'**
  String get notifQuestions;

  /// Settings › Notifications: per-kind switch for agents waiting on their own permission dialog.
  ///
  /// In en, this message translates to:
  /// **'Blocked agents'**
  String get notifBlockedAgents;

  /// Settings › Notifications: per-kind switch for sysop goals that finish or fail.
  ///
  /// In en, this message translates to:
  /// **'Finished goals'**
  String get notifFinishedGoals;

  /// Settings › Notifications: per-kind switch for sysop.notify messages.
  ///
  /// In en, this message translates to:
  /// **'Sysop notices'**
  String get notifSysopNotices;

  /// Settings › Notifications: footnote when permission is granted.
  ///
  /// In en, this message translates to:
  /// **'Sent while connected. The app icon badge matches the Inbox count.'**
  String get notifFootGranted;

  /// Settings › Notifications: footnote before permission is requested.
  ///
  /// In en, this message translates to:
  /// **'Allow notifications to hear when an agent blocks, a goal finishes or the sysop asks. Until then, none of these is sent.'**
  String get notifFootAsk;

  /// Settings › Notifications: footnote on mobile when system notification permission is denied.
  ///
  /// In en, this message translates to:
  /// **'Notifications are off for SwarmBox in the system\'s settings, so none of these is sent.'**
  String get notifFootDeniedSystem;

  /// Settings › Notifications: footnote on web when browser notification permission is denied.
  ///
  /// In en, this message translates to:
  /// **'Notifications are blocked in this browser, so none of these is sent. Allow them from the address bar.'**
  String get notifFootDeniedWeb;

  /// Settings › Notifications: footnote when the platform has no notification API.
  ///
  /// In en, this message translates to:
  /// **'This browser does not support notifications.'**
  String get notifFootUnsupported;

  /// Local notification title when an approval arrives without a specific agent.
  ///
  /// In en, this message translates to:
  /// **'Approval needed'**
  String get notifApprovalTitle;

  /// Local notification title when an approval arrives for a named agent.
  ///
  /// In en, this message translates to:
  /// **'Approval needed · {agent}'**
  String notifApprovalForAgent(String agent);

  /// Local notification title when the sysop asks a question.
  ///
  /// In en, this message translates to:
  /// **'Sysop asks'**
  String get notifQuestionTitle;

  /// Local notification title when an agent enters the blocked state.
  ///
  /// In en, this message translates to:
  /// **'{agent} needs you'**
  String notifBlockedTitle(String agent);

  /// Local notification body fallback when a blocked agent has no dialog text or message.
  ///
  /// In en, this message translates to:
  /// **'Waiting for permission'**
  String get notifBlockedFallback;

  /// Local notification title when a sysop goal finishes.
  ///
  /// In en, this message translates to:
  /// **'Goal finished'**
  String get notifGoalFinishedTitle;

  /// Local notification title when a sysop goal fails.
  ///
  /// In en, this message translates to:
  /// **'Goal failed'**
  String get notifGoalFailedTitle;

  /// Local notification title for a sysop.notify message from a box.
  ///
  /// In en, this message translates to:
  /// **'{box} · Sysop'**
  String notifSysopNoticeTitle(String box);

  /// Screen reader announcement when an agent enters the blocked state.
  ///
  /// In en, this message translates to:
  /// **'{name} needs your input'**
  String a11yAgentBlocked(String name);

  /// Screen reader announcement when an agent finishes its work.
  ///
  /// In en, this message translates to:
  /// **'{name} finished'**
  String a11yAgentFinished(String name);

  /// Screen reader announcement when a new approval arrives.
  ///
  /// In en, this message translates to:
  /// **'Approval needed: {summary}'**
  String a11yApprovalArrived(String summary);

  /// Tooltip and semantics label for the plus button on a repository header.
  ///
  /// In en, this message translates to:
  /// **'New agent in {repo}'**
  String a11yNewAgentInRepo(String repo);

  /// Semantics label for the Wake button on a parked session row.
  ///
  /// In en, this message translates to:
  /// **'Wake {name}'**
  String a11yWakeSession(String name);

  /// Semantics hint for the pinned sysop card on home.
  ///
  /// In en, this message translates to:
  /// **'Opens the sysop conversation'**
  String get a11yOpenSysopHint;

  /// What an agent is doing, in a word beside its icon on its card (the Studio's agent axis): starting (loading its environment), working, blocked on you, error, stuck (working but silent too long), done (its answer waits), idle.
  ///
  /// In en, this message translates to:
  /// **'{axis, select, starting{starting} working{working} blocked{blocked} error{error} stuck{stuck?} done{done} idle{idle} other{unknown}}'**
  String cardAxis(String axis);

  /// An agent's card while it works and says how far it is.
  ///
  /// In en, this message translates to:
  /// **'working {progress}%'**
  String cardWorkingProgress(int progress);

  /// Beside an idle agent whose last turn left jobs running (a dev server): how many.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 in background} other{{n} in background}}'**
  String cardBackground(int n);

  /// Where the work of a worktree stands, beside its icon (the Studio's work axis): files not committed, commits not merged into its base, a conflict with its base, everything already in its base.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, changed{{n} uncommitted} unmerged{{n} to merge} conflict{conflict} merged{in {base}} other{}}'**
  String cardWork(String kind, int n, String base);

  /// The one next step under a card that needs you; a tap does it (opens the dialog, the answer, the conflict).
  ///
  /// In en, this message translates to:
  /// **'{step, select, answer{Answer it} readError{Read the error} readAnswer{Read the answer} resolve{Resolve the conflicts} other{Open it}}'**
  String cardNext(String step);

  /// Screen reader hint of a card's next-step line.
  ///
  /// In en, this message translates to:
  /// **'Next step'**
  String get cardNextHint;

  /// Title of the sheet a tap on a card's 'stuck?' chip opens.
  ///
  /// In en, this message translates to:
  /// **'Possibly stuck'**
  String get cardStuckTitle;

  /// Body of the stuck sheet: why the card says 'stuck?'.
  ///
  /// In en, this message translates to:
  /// **'It is working, but has said nothing and shown no activity for {minutes} min. Nothing is done automatically: choose below what to do.'**
  String cardStuckBody(int minutes);

  /// Under the Detected section when the box supports managing previews: how to share a server.
  ///
  /// In en, this message translates to:
  /// **'Servers listening in a repository of the box. Swipe right or tap one to share it.'**
  String get previewsDetectedNoteManage;

  /// Action on a detected server: shares its port as a preview with a public address.
  ///
  /// In en, this message translates to:
  /// **'Share as a preview'**
  String get previewsShareServer;

  /// Destructive action on a shared preview: stops sharing its port.
  ///
  /// In en, this message translates to:
  /// **'Stop sharing'**
  String get previewsStopSharing;

  /// Title of the confirm dialog before stopping a live shared preview.
  ///
  /// In en, this message translates to:
  /// **'Stop sharing {name}?'**
  String previewsStopConfirmTitle(String name);

  /// Body of the confirm dialog before stopping a live shared preview.
  ///
  /// In en, this message translates to:
  /// **':{port} stops being reachable at its public address. Its server keeps running.'**
  String previewsStopConfirmBody(int port);

  /// Snackbar after sharing a detected port as a preview.
  ///
  /// In en, this message translates to:
  /// **'Port {port} is now shared.'**
  String previewsSharedDone(int port);

  /// Snackbar after removing a down preview (paired with Undo).
  ///
  /// In en, this message translates to:
  /// **'Stopped sharing :{port}'**
  String previewsStoppedDone(int port);

  /// Snackbar action to re-share a down preview that was just removed.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get previewsUndo;

  /// Footer button under Shared previews when one or more shared previews are down.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Remove 1 down preview} other{Remove {count} down previews}}'**
  String previewsRemoveDownButton(int count);

  /// Title of the confirm dialog before pruning down previews.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Remove 1 down preview?} other{Remove {count} down previews?}}'**
  String previewsPruneConfirmTitle(int count);

  /// Body of the prune confirm dialog listing the down previews' names and ports.
  ///
  /// In en, this message translates to:
  /// **'Stop sharing ports nothing listens on anymore:\n\n{list}'**
  String previewsPruneConfirmBody(String list);

  /// Destructive confirm button for pruning down previews.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get previewsPruneConfirmAction;

  /// Snackbar after pruning down previews.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Removed 1 down preview} other{Removed {count} down previews}}'**
  String previewsPrunedDone(int count);

  /// Reason under a disabled preview write when the box lacks previews.manage.
  ///
  /// In en, this message translates to:
  /// **'Update the box to manage previews here'**
  String get previewsUnableNoCapability;

  /// Reason under a disabled preview write when the link to the box is not live.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the box connection'**
  String get previewsUnableNotLive;

  /// Fallback error message when sharing a port fails without a box message.
  ///
  /// In en, this message translates to:
  /// **'Could not share :{port}'**
  String previewsShareFailed(int port);

  /// Fallback error message when stopping a preview fails without a box message.
  ///
  /// In en, this message translates to:
  /// **'Could not stop sharing :{port}'**
  String previewsStopFailed(int port);

  /// Fallback error message when pruning down previews fails without a box message.
  ///
  /// In en, this message translates to:
  /// **'Could not remove down previews'**
  String get previewsPruneFailed;

  /// An agent's action: close its terminal and keep its conversation to wake later (a swipe button and a sheet item).
  ///
  /// In en, this message translates to:
  /// **'Park'**
  String get parkAction;

  /// Under Park in an agent's actions sheet: what parking does.
  ///
  /// In en, this message translates to:
  /// **'Closes the terminal and keeps the conversation to wake later.'**
  String get parkActionLine;

  /// Title of the confirm before parking an agent that is working.
  ///
  /// In en, this message translates to:
  /// **'Park {title}?'**
  String parkConfirmTitle(String title);

  /// Body of the confirm before parking a working agent.
  ///
  /// In en, this message translates to:
  /// **'It is working: parking stops it mid-task. Its conversation is kept, to wake later.'**
  String get parkConfirmBody;

  /// Snackbar after an agent was parked.
  ///
  /// In en, this message translates to:
  /// **'Parked {title}'**
  String parkDone(String title);

  /// Snackbar action after parking: wakes the session again.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get parkUndo;

  /// A parked session's action: open its tab again with its conversation (swipe button and sheet item).
  ///
  /// In en, this message translates to:
  /// **'Wake'**
  String get parkWake;

  /// A parked session's action: give it another name.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get parkRename;

  /// Title of the sheet that renames a parked session.
  ///
  /// In en, this message translates to:
  /// **'Rename the parked session'**
  String get parkRenameTitle;

  /// A parked session's destructive action: remove it for good (swipe button, sheet item, confirm button).
  ///
  /// In en, this message translates to:
  /// **'Forget'**
  String get parkForget;

  /// Title of the destructive confirm before forgetting a parked session.
  ///
  /// In en, this message translates to:
  /// **'Forget {title}?'**
  String parkForgetTitle(String title);

  /// Body of the confirm before forgetting a parked session: what is lost.
  ///
  /// In en, this message translates to:
  /// **'The conversation can\'t be woken again.'**
  String get parkForgetBody;

  /// Snackbar after a parked session was forgotten.
  ///
  /// In en, this message translates to:
  /// **'Forgot {title}'**
  String parkForgot(String title);

  /// Under Rename and Forget of a parked session, dimmed, when the box is too old to do them.
  ///
  /// In en, this message translates to:
  /// **'This box can\'t change parked sessions.'**
  String get parkUnsupported;

  /// Connect's secondary button: opens the demo box that lives in the app.
  ///
  /// In en, this message translates to:
  /// **'Try the demo box'**
  String get onboardingTryDemo;

  /// The capsule above home's dock while the demo box is shown; a tap opens Connect.
  ///
  /// In en, this message translates to:
  /// **'Demo · Connect your box'**
  String get onboardingDemoCapsule;

  /// Screen-reader hint of the demo capsule.
  ///
  /// In en, this message translates to:
  /// **'Opens Connect, to pair this phone with your own box'**
  String get onboardingDemoCapsuleHint;

  /// The welcome pager's button that ends it at once.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get onboardingSkip;

  /// The welcome pager's button to the next page.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get onboardingContinue;

  /// The welcome pager's button on its last page.
  ///
  /// In en, this message translates to:
  /// **'Get started'**
  String get onboardingStart;

  /// Screen-reader label of the welcome pager's dots.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {count}'**
  String onboardingPage(int page, int count);

  /// Welcome page 1 title.
  ///
  /// In en, this message translates to:
  /// **'The sysop is home'**
  String get onboardingHomeTitle;

  /// Welcome page 1 body.
  ///
  /// In en, this message translates to:
  /// **'One agent looks after the box for you. Tell it what you want: it starts the agents, follows them and tells you what changed.'**
  String get onboardingHomeBody;

  /// Welcome page 2 title.
  ///
  /// In en, this message translates to:
  /// **'Approvals in your hand'**
  String get onboardingApprovalsTitle;

  /// Welcome page 2 body.
  ///
  /// In en, this message translates to:
  /// **'When an agent wants to run something risky, it waits for you. Press and hold to allow; a tap never does.'**
  String get onboardingApprovalsBody;

  /// Welcome page 3 title.
  ///
  /// In en, this message translates to:
  /// **'Speak to your box'**
  String get onboardingSpeakTitle;

  /// Welcome page 3 body.
  ///
  /// In en, this message translates to:
  /// **'Hold Speak and say what you want. The sysop hears you and gets to work.'**
  String get onboardingSpeakBody;

  /// One-time tip on home, the first time it shows an agent.
  ///
  /// In en, this message translates to:
  /// **'Hold an agent to point the sysop at it'**
  String get onboardingTipHoldToPoint;

  /// One-time tip above the first held approval.
  ///
  /// In en, this message translates to:
  /// **'Press and hold to allow'**
  String get onboardingTipHoldToAllow;

  /// The close button of a tip, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Dismiss tip'**
  String get onboardingTipDismiss;

  /// Settings section header.
  ///
  /// In en, this message translates to:
  /// **'Help'**
  String get onboardingHelpSection;

  /// Settings › Help row: opens the welcome pager.
  ///
  /// In en, this message translates to:
  /// **'Show the welcome again'**
  String get onboardingShowWelcome;

  /// Settings › Help row: every tip shows again.
  ///
  /// In en, this message translates to:
  /// **'Reset tips'**
  String get onboardingResetTips;

  /// Shown after Reset tips.
  ///
  /// In en, this message translates to:
  /// **'The tips will show again, once each'**
  String get onboardingTipsReset;

  /// Settings › Help row, in the demo: back to Connect or the paired box.
  ///
  /// In en, this message translates to:
  /// **'Leave the demo'**
  String get onboardingLeaveDemo;

  /// Settings › Help footer.
  ///
  /// In en, this message translates to:
  /// **'Each tip shows once, where it helps.'**
  String get onboardingHelpLine;

  /// Screen-reader label of a text field's counter, matching the visible count/max.
  ///
  /// In en, this message translates to:
  /// **'{count} of {max} characters'**
  String onboardingCounter(int count, int max);

  /// Tablet two-pane layout: the title of the right side when nothing is open in it yet.
  ///
  /// In en, this message translates to:
  /// **'Nothing open'**
  String get twoPaneEmptyTitle;

  /// Tablet two-pane layout: what to do when nothing is open on the right; home's list is on the left.
  ///
  /// In en, this message translates to:
  /// **'Tap an agent, the sysop or the box on the left, and it opens here.'**
  String get twoPaneEmptyBody;

  /// Settings › This box: the head of the group of the box's own settings (languages, default agent, new sessions).
  ///
  /// In en, this message translates to:
  /// **'BOX SETTINGS'**
  String get boxSettingsHead;

  /// Settings › This box: the row and screen title of the language the box writes to agents in.
  ///
  /// In en, this message translates to:
  /// **'Agents\' language'**
  String get boxSettingsAgentLanguage;

  /// Settings › This box: the row and screen title of the language of the Web Studio's words.
  ///
  /// In en, this message translates to:
  /// **'Interface language'**
  String get boxSettingsUiLanguage;

  /// Settings › This box: the row and screen title of the agent a new session starts with.
  ///
  /// In en, this message translates to:
  /// **'Default agent'**
  String get boxSettingsDefaultAgent;

  /// Settings › This box: the row and screen title of where a new session in a repository works.
  ///
  /// In en, this message translates to:
  /// **'New sessions in'**
  String get boxSettingsNewSessions;

  /// Agents' language choice: follow the interface language.
  ///
  /// In en, this message translates to:
  /// **'Same as the interface'**
  String get boxSettingsAgentAuto;

  /// Interface language choice: each device shows its own language.
  ///
  /// In en, this message translates to:
  /// **'Each device\'s own'**
  String get boxSettingsUiAuto;

  /// New sessions choice: ask whether to use a worktree each time.
  ///
  /// In en, this message translates to:
  /// **'Ask each time'**
  String get boxSettingsAsk;

  /// New sessions choice: each new session gets its own worktree.
  ///
  /// In en, this message translates to:
  /// **'A new worktree'**
  String get boxSettingsWorktree;

  /// New sessions choice: a new session works in the repository's own folder.
  ///
  /// In en, this message translates to:
  /// **'The same folder'**
  String get boxSettingsSameFolder;

  /// Detail under Ask each time.
  ///
  /// In en, this message translates to:
  /// **'Choose when you open one'**
  String get boxSettingsAskDetail;

  /// Detail under A new worktree.
  ///
  /// In en, this message translates to:
  /// **'Its own branch and folder; main stays clean'**
  String get boxSettingsWorktreeDetail;

  /// Detail under The same folder.
  ///
  /// In en, this message translates to:
  /// **'Works in the repository\'s folder'**
  String get boxSettingsSameFolderDetail;

  /// Footer of the Agents' language list.
  ///
  /// In en, this message translates to:
  /// **'What SwarmBox writes to agents in: its prompts and the sysop\'s words to them. Code, commits and docs keep the project\'s own language.'**
  String get boxSettingsAgentLanguageFoot;

  /// Footer of the Interface language list.
  ///
  /// In en, this message translates to:
  /// **'The Web Studio\'s words on every computer that opens it. This app keeps its own language.'**
  String get boxSettingsUiLanguageFoot;

  /// Footer of the Default agent list.
  ///
  /// In en, this message translates to:
  /// **'The agent a new session starts with: here, in the Studio and for the sysop.'**
  String get boxSettingsDefaultAgentFoot;

  /// Footer of the New sessions list.
  ///
  /// In en, this message translates to:
  /// **'Where an agent opened in a repository works.'**
  String get boxSettingsNewSessionsFoot;

  /// Default agent row value when the box has no agent installed.
  ///
  /// In en, this message translates to:
  /// **'No agent installed'**
  String get boxSettingsNoAgents;

  /// Footer under the box settings group.
  ///
  /// In en, this message translates to:
  /// **'Changes apply to the whole box, for every device.'**
  String get boxSettingsFoot;

  /// Row shown when GET /box/settings failed; tapping it tries again.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read the box\'s settings'**
  String get boxSettingsLoadFailed;

  /// Value of the failed-load row: tapping retries.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get boxSettingsTryAgain;

  /// Settings › This box: the head of the read-only facts (version, image, commit, counts).
  ///
  /// In en, this message translates to:
  /// **'ABOUT THIS BOX'**
  String get boxSettingsFactsHead;

  /// Fact row: the box's version.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get boxSettingsVersion;

  /// Fact row: the container image the box runs.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get boxSettingsImage;

  /// Fact row: the commit the image was built from.
  ///
  /// In en, this message translates to:
  /// **'Commit'**
  String get boxSettingsCommit;

  /// Fact row: the voice addon's speech-to-text model.
  ///
  /// In en, this message translates to:
  /// **'Voice model'**
  String get boxSettingsVoiceModel;

  /// Fact row: how many packages are installed for the whole box.
  ///
  /// In en, this message translates to:
  /// **'Packages'**
  String get boxSettingsPackages;

  /// Fact row: how many local models are downloaded.
  ///
  /// In en, this message translates to:
  /// **'Local models'**
  String get boxSettingsLocalModels;

  /// Fact row: how many addons are installed.
  ///
  /// In en, this message translates to:
  /// **'Addons'**
  String get boxSettingsAddons;

  /// Footer of the facts group: long press copies.
  ///
  /// In en, this message translates to:
  /// **'Touch and hold the version, image or commit to copy it.'**
  String get boxSettingsFactsFoot;

  /// Brief message after a fact was copied by a long press.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get boxSettingsCopied;

  /// Escape-hatch row that opens the box's Web Studio in the in-app browser view.
  ///
  /// In en, this message translates to:
  /// **'More in the Web Studio'**
  String get boxSettingsMoreInStudio;

  /// Footer of the escape-hatch row.
  ///
  /// In en, this message translates to:
  /// **'Jobs, stacks, packages, addons and local models open in the Studio, inside the app.'**
  String get boxSettingsMoreFoot;

  /// Brief message when the in-app browser could not open the Studio.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the Web Studio'**
  String get boxSettingsOpenFailed;

  /// Settings › Help: the row that lists the hardware keyboard's shortcuts.
  ///
  /// In en, this message translates to:
  /// **'Keyboard shortcuts'**
  String get shortcutsRow;

  /// Title of the sheet listing the hardware keyboard's shortcuts.
  ///
  /// In en, this message translates to:
  /// **'Keyboard shortcuts'**
  String get shortcutsTitle;

  /// Keyboard shortcut: focus home's search field.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get shortcutsSearch;

  /// Keyboard shortcut: open the New session sheet.
  ///
  /// In en, this message translates to:
  /// **'New session'**
  String get shortcutsNewSession;

  /// Keyboard shortcut: open the agent at that place on home (Cmd+1 … Cmd+9).
  ///
  /// In en, this message translates to:
  /// **'Open agent 1 to 9'**
  String get shortcutsAgent;

  /// Keyboard shortcut: open Settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get shortcutsSettings;

  /// Keyboard shortcut (Esc): go back, or close the sheet on top.
  ///
  /// In en, this message translates to:
  /// **'Back, or close the sheet'**
  String get shortcutsBack;

  /// Keyboard shortcut (arrow keys): move the selection in a list.
  ///
  /// In en, this message translates to:
  /// **'Move through a list'**
  String get shortcutsMove;

  /// Keyboard shortcut (Return): open the selected row.
  ///
  /// In en, this message translates to:
  /// **'Open the selection'**
  String get shortcutsOpen;

  /// Keyboard shortcut: open this list of shortcuts.
  ///
  /// In en, this message translates to:
  /// **'Show these shortcuts'**
  String get shortcutsHelp;

  /// The Control key's name on a key cap, on Android and PC keyboards.
  ///
  /// In en, this message translates to:
  /// **'Ctrl'**
  String get shortcutsCtrl;

  /// The Meta (Windows or Search) key's name, on Android and PC keyboards.
  ///
  /// In en, this message translates to:
  /// **'Meta'**
  String get shortcutsMeta;

  /// Under the shortcuts list: the terminal takes the keys; command is the key the app's shortcuts use there (⌘ or Meta).
  ///
  /// In en, this message translates to:
  /// **'In the terminal every key goes to the program, Esc and Ctrl included. Shortcuts with {command} still work there.'**
  String shortcutsTerminalNote(String command);

  /// Worktree screen chip: its commits not in its base.
  ///
  /// In en, this message translates to:
  /// **'{count} ahead'**
  String wtAhead(int count);

  /// Worktree screen chip: commits of its base it does not have.
  ///
  /// In en, this message translates to:
  /// **'{count} behind'**
  String wtBehind(int count);

  /// Worktree screen chip: files changed but not committed in it.
  ///
  /// In en, this message translates to:
  /// **'{count} changed'**
  String wtChanged(int count);

  /// Worktree screen chip: a merge into its base would conflict.
  ///
  /// In en, this message translates to:
  /// **'conflict'**
  String get wtConflictChip;

  /// Worktree screen chip: its changes are already in its base.
  ///
  /// In en, this message translates to:
  /// **'already in {base}'**
  String wtLandedChip(String base);

  /// A worktree whose HEAD is detached: its name.
  ///
  /// In en, this message translates to:
  /// **'detached at {head}'**
  String wtDetached(String head);

  /// Worktree screen: head of the list of its commits.
  ///
  /// In en, this message translates to:
  /// **'Commits'**
  String get wtCommits;

  /// Worktree screen: under the commits when the box sent only the newest.
  ///
  /// In en, this message translates to:
  /// **'{shown} of {total} commits shown'**
  String wtCommitsMore(int shown, int total);

  /// Worktree screen: the commits list is empty.
  ///
  /// In en, this message translates to:
  /// **'No commits of its own yet'**
  String get wtNoCommits;

  /// Screen reader: one commit row.
  ///
  /// In en, this message translates to:
  /// **'{subject}, commit {sha} by {author}, {when}'**
  String wtCommitSpoken(String subject, String sha, String author, String when);

  /// Worktree screen: head of the changed files, with the lines added and removed in all.
  ///
  /// In en, this message translates to:
  /// **'Changed files · +{added} −{deleted}'**
  String wtFilesHead(int added, int deleted);

  /// Worktree screen: under the files when the box sent only the first 100.
  ///
  /// In en, this message translates to:
  /// **'{shown} of {total} files shown'**
  String wtFilesMore(int shown, int total);

  /// Worktree screen: the changed files list is empty.
  ///
  /// In en, this message translates to:
  /// **'No changes against {base}'**
  String wtNoFiles(String base);

  /// Worktree screen: under the files when it has uncommitted changes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file is not committed yet: a merge brings in only commits.} other{{count} files are not committed yet: a merge brings in only commits.}}'**
  String wtUncommittedNote(int count);

  /// Screen reader: one changed file row; change is how it changed.
  ///
  /// In en, this message translates to:
  /// **'{path}, {change, select, added{added} modified{modified} deleted{deleted} renamed{renamed} copied{copied} typeChanged{type changed} other{changed}}, {added} lines added, {deleted} removed'**
  String wtFileSpoken(String path, String change, int added, int deleted);

  /// Worktree screen: head of the repository main checkout section (what Merge writes into and Push sends).
  ///
  /// In en, this message translates to:
  /// **'Main checkout'**
  String get wtMain;

  /// Worktree screen: what the main checkout would push (its upstream is in the row title).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Up to date} =1{1 commit to push} other{{count} commits to push}}'**
  String wtMainToPush(int count);

  /// Worktree screen: the main checkout has no upstream.
  ///
  /// In en, this message translates to:
  /// **'No upstream to push to yet'**
  String get wtMainNoUpstream;

  /// Worktree screen: the main checkout has uncommitted changes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file not committed} other{{count} files not committed}}'**
  String wtMainDirty(int count);

  /// Button: push the repository main checkout to its upstream.
  ///
  /// In en, this message translates to:
  /// **'Push'**
  String get wtPush;

  /// A push is running.
  ///
  /// In en, this message translates to:
  /// **'Pushing…'**
  String get wtPushing;

  /// A push ended well.
  ///
  /// In en, this message translates to:
  /// **'Pushed'**
  String get wtPushed;

  /// A push failed.
  ///
  /// In en, this message translates to:
  /// **'Push failed'**
  String get wtPushFailed;

  /// Title of the push progress sheet.
  ///
  /// In en, this message translates to:
  /// **'Push {branch} to {upstream}'**
  String wtPushTitle(String branch, String upstream);

  /// Push sheet: the step where the pre-push hook runs.
  ///
  /// In en, this message translates to:
  /// **'Run the {hook} hook'**
  String wtPushStepHook(String hook);

  /// Push sheet: the step where git sends the commits.
  ///
  /// In en, this message translates to:
  /// **'Send to {upstream}'**
  String wtPushStepSend(String upstream);

  /// Push sheet: the last step, once pushed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Pushed} =1{Pushed 1 commit} other{Pushed {count} commits}}'**
  String wtPushStepDone(int count);

  /// Push sheet: how long it has been running, in seconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s'**
  String wtPushElapsed(int seconds);

  /// Push sheet: head of the output tail.
  ///
  /// In en, this message translates to:
  /// **'Output'**
  String get wtPushOutput;

  /// Push sheet: under the steps while it runs.
  ///
  /// In en, this message translates to:
  /// **'It goes on if you close this; you are told how it ends.'**
  String get wtPushBackground;

  /// Push sheet button while it runs: close the sheet, the push goes on.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get wtPushHide;

  /// Push sheet button once it ended.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get wtPushDone;

  /// Notification title: a push ended well while the app was in the background.
  ///
  /// In en, this message translates to:
  /// **'Pushed {branch}'**
  String wtPushNoticePushed(String branch);

  /// Notification body of a push that ended well.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{{upstream} is up to date} =1{1 commit sent to {upstream}} other{{count} commits sent to {upstream}}}'**
  String wtPushNoticePushedBody(int count, String upstream);

  /// Notification title: a push failed while the app was in the background.
  ///
  /// In en, this message translates to:
  /// **'Push of {branch} failed'**
  String wtPushNoticeFailed(String branch);

  /// Notification body of a failed push, when the box gave no reason.
  ///
  /// In en, this message translates to:
  /// **'Open the worktree to see its output'**
  String get wtPushNoticeFailedBody;

  /// Worktree screen primary button.
  ///
  /// In en, this message translates to:
  /// **'Merge into {base}'**
  String wtMergeInto(String base);

  /// Worktree screen primary button when a merge would conflict: hands the conflict to the sysop.
  ///
  /// In en, this message translates to:
  /// **'Resolve with the Sysop'**
  String get wtResolveSysop;

  /// Worktree screen, above the bottom: why Merge is not offered.
  ///
  /// In en, this message translates to:
  /// **'{reason, select, nothingToMerge{Nothing to merge yet: no commits of its own.} landed{Its changes are already in {base}.} mainDirty{{base} has uncommitted changes: commit them first.} baseMissing{{base} no longer exists.} detachedHead{Its HEAD is detached: there is no branch to merge.} baseElsewhere{{base} is checked out in another worktree.} other{The box will not merge it now.}}'**
  String wtNoMergeWhy(String reason, String base);

  /// Worktree screen: the conflict card title.
  ///
  /// In en, this message translates to:
  /// **'A merge into {base} would conflict'**
  String wtConflictTitle(String base);

  /// Worktree screen: under the conflict card title, before the files.
  ///
  /// In en, this message translates to:
  /// **'Nothing was changed. The Sysop can resolve it in the worktree.'**
  String get wtConflictBody;

  /// Title of the merge options sheet.
  ///
  /// In en, this message translates to:
  /// **'Merge {branch} into {base}'**
  String wtMergeSheetTitle(String branch, String base);

  /// Merge sheet: what goes into the base.
  ///
  /// In en, this message translates to:
  /// **'{commits, plural, =1{1 commit} other{{commits} commits}} · {files, plural, =1{1 file} other{{files} files}}'**
  String wtMergeSummary(int commits, int files);

  /// Merge sheet switch: merge as one commit.
  ///
  /// In en, this message translates to:
  /// **'Squash'**
  String get wtSquash;

  /// Merge sheet: under the Squash switch.
  ///
  /// In en, this message translates to:
  /// **'As one commit in {base}'**
  String wtSquashHint(String base);

  /// Merge sheet switch: delete the worktree and its branch after the merge.
  ///
  /// In en, this message translates to:
  /// **'Close & remove'**
  String get wtCloseRemove;

  /// Merge sheet: under the Close & remove switch.
  ///
  /// In en, this message translates to:
  /// **'Delete the worktree and its branch after the merge'**
  String get wtCloseRemoveHint;

  /// Merge sheet: under the Close & remove switch when the worktree has uncommitted files (the switch is off and disabled).
  ///
  /// In en, this message translates to:
  /// **'Off: its uncommitted files would be lost'**
  String get wtCloseRemoveDirty;

  /// Merge sheet: the button that merges.
  ///
  /// In en, this message translates to:
  /// **'Merge'**
  String get wtMergeButton;

  /// Confirm after the merge sheet when Close & remove is on.
  ///
  /// In en, this message translates to:
  /// **'Merge and remove {branch}?'**
  String wtMergeConfirmTitle(String branch);

  /// Body of the merge-and-remove confirm.
  ///
  /// In en, this message translates to:
  /// **'Its commits go into {base}; then the worktree and the branch {branch} are deleted.'**
  String wtMergeConfirmBody(String base, String branch);

  /// The confirm button of the merge-and-remove confirm.
  ///
  /// In en, this message translates to:
  /// **'Merge and remove'**
  String get wtMergeConfirmOk;

  /// Said briefly after a merge that also removed the worktree.
  ///
  /// In en, this message translates to:
  /// **'Merged {branch} into {base} and removed it'**
  String wtMergedRemoved(String branch, String base);

  /// Worktree screen: the trailing menu button (sync, push, remove).
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get wtMore;

  /// Worktree screen menu: bring the base new commits in.
  ///
  /// In en, this message translates to:
  /// **'Sync with {base}'**
  String wtSync(String base);

  /// Title of the sync choices.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{{base} has nothing new} =1{Bring 1 new commit of {base} in} other{Bring {count} new commits of {base} in}}'**
  String wtSyncTitle(int count, String base);

  /// Sync choice: by a merge.
  ///
  /// In en, this message translates to:
  /// **'Merge {base} in'**
  String wtSyncMerge(String base);

  /// Sync choice: by a rebase.
  ///
  /// In en, this message translates to:
  /// **'Rebase onto {base}'**
  String wtSyncRebase(String base);

  /// Said briefly after a sync.
  ///
  /// In en, this message translates to:
  /// **'Synced with {base}'**
  String wtSynced(String base);

  /// Dialog title when bringing the base in would conflict.
  ///
  /// In en, this message translates to:
  /// **'Sync stopped: conflicts'**
  String get wtSyncConflictTitle;

  /// Dialog body when a sync would conflict (the files follow).
  ///
  /// In en, this message translates to:
  /// **'Bringing {base} in would conflict; nothing was changed.'**
  String wtSyncConflictBody(String base);

  /// The goal sent to the sysop after a sync conflict, in the app language.
  ///
  /// In en, this message translates to:
  /// **'Bring {base} into the worktree {branch} and resolve its conflicts ({files})'**
  String wtSyncConflictGoal(String base, String branch, String files);

  /// Worktree screen menu: push the main checkout.
  ///
  /// In en, this message translates to:
  /// **'Push {branch}'**
  String wtPushMain(String branch);

  /// Worktree screen: menu item and row that delete the worktree.
  ///
  /// In en, this message translates to:
  /// **'Remove worktree'**
  String get wtRemove;

  /// Destructive confirm title.
  ///
  /// In en, this message translates to:
  /// **'Remove {branch}?'**
  String wtRemoveTitle(String branch);

  /// Destructive confirm body when work is lost; what lists it.
  ///
  /// In en, this message translates to:
  /// **'Lost for good: {what}. The folder and the branch are deleted.'**
  String wtRemoveLoses(String what);

  /// Part of what Remove loses.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 commit not in {base}} other{{count} commits not in {base}}}'**
  String wtRemoveLosesCommits(int count, String base);

  /// Part of what Remove loses.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 uncommitted file} other{{count} uncommitted files}}'**
  String wtRemoveLosesFiles(int count);

  /// Joins the two parts of what Remove loses.
  ///
  /// In en, this message translates to:
  /// **'{first} and {second}'**
  String wtRemoveAnd(String first, String second);

  /// Destructive confirm body when no work is lost.
  ///
  /// In en, this message translates to:
  /// **'Nothing is lost: its work is in {base}. The folder and the branch are deleted.'**
  String wtRemoveSafe(String base);

  /// Destructive confirm button.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get wtRemoveOk;

  /// The reason the phone biometric prompt shows before a remove that loses work.
  ///
  /// In en, this message translates to:
  /// **'Remove {branch} and lose its work'**
  String wtRemoveStepUp(String branch);

  /// Said briefly after a worktree was removed.
  ///
  /// In en, this message translates to:
  /// **'Removed {branch}'**
  String wtRemoved(String branch);

  /// Commit sheet: copy its hash.
  ///
  /// In en, this message translates to:
  /// **'Copy SHA'**
  String get wtCommitCopy;

  /// Said briefly after the hash was copied.
  ///
  /// In en, this message translates to:
  /// **'SHA copied'**
  String get wtCommitCopied;

  /// Commit sheet: why there is no per-commit diff.
  ///
  /// In en, this message translates to:
  /// **'The box shows the branch changes as a whole: see Changed files.'**
  String get wtCommitNote;

  /// Diff screen head: which file of how many.
  ///
  /// In en, this message translates to:
  /// **'{index} of {count}'**
  String wtDiffOf(int index, int count);

  /// Diff screen: a binary file.
  ///
  /// In en, this message translates to:
  /// **'A binary file: no lines to show.'**
  String get wtDiffBinary;

  /// Diff screen: a file whose diff has no lines.
  ///
  /// In en, this message translates to:
  /// **'No line changed (only its mode or name).'**
  String get wtDiffEmpty;

  /// Diff screen: under a truncated diff.
  ///
  /// In en, this message translates to:
  /// **'The box sent only the start of this diff.'**
  String get wtDiffTruncated;

  /// Diff screen: the read failed.
  ///
  /// In en, this message translates to:
  /// **'Could not read this diff'**
  String get wtDiffFailed;

  /// Button: read again after a failure.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get wtRetry;

  /// Worktree screen: the box no longer has it.
  ///
  /// In en, this message translates to:
  /// **'This worktree is gone'**
  String get wtGone;

  /// Worktree screen: under wtGone.
  ///
  /// In en, this message translates to:
  /// **'It was merged or removed.'**
  String get wtGoneBody;

  /// Worktree screen: the read failed.
  ///
  /// In en, this message translates to:
  /// **'Could not read this worktree'**
  String get wtLoadFailed;

  /// Worktree screen: the box lacks the capability.
  ///
  /// In en, this message translates to:
  /// **'This box does not show worktrees in full yet: update it.'**
  String get wtUnsupported;

  /// Why a worktree command did not go through; code is the box refusal code.
  ///
  /// In en, this message translates to:
  /// **'{code, select, dirty_worktree{It has uncommitted files} unmerged_commits{It has commits not merged} push_running{A push is already running} dirty_base{The main checkout has uncommitted changes} no_remote{The repository has no upstream to push to} detached_head{The checkout is on a detached HEAD} no_such_worktree{This worktree is gone} unreachable{Could not reach the box: nothing was sent} unsupported{This box does not do this yet: update it} read_only{This view of the box only reads it} other{The box said no}}'**
  String wtFailed(String code);

  /// A refusal with the box own words after it.
  ///
  /// In en, this message translates to:
  /// **'{words}: {message}'**
  String wtFailedSaid(String words, String message);

  /// Screen reader hint of a home worktree row.
  ///
  /// In en, this message translates to:
  /// **'Opens the worktree'**
  String get wtOpenHint;

  /// Settings › Appearance: the label of the mode choice (System, Light, Dark).
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get appearanceMode;

  /// Settings › Appearance › Mode: always the theme's light variant.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get appearanceLight;

  /// Settings › Appearance › Mode: always the theme's dark variant.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get appearanceDark;

  /// Settings › Appearance: the row that opens the theme family list, and that list's title.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get appearanceTheme;

  /// The theme choice that shows the family the box's people chose in the Web Studio or the cockpit (the default).
  ///
  /// In en, this message translates to:
  /// **'Same as the box'**
  String get appearanceThemeBox;

  /// Under "Same as the box": the family the box shows now (a name: Catppuccin, Nord…).
  ///
  /// In en, this message translates to:
  /// **'{family} in the Studio now'**
  String appearanceThemeBoxNow(String family);

  /// Under "Same as the box" when the box is older or not a paired one: the family shown meanwhile.
  ///
  /// In en, this message translates to:
  /// **'{family}: this box does not say its theme'**
  String appearanceThemeBoxSilent(String family);

  /// The head over the five theme families of the list: a family chosen here applies to this device only. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'THIS DEVICE'**
  String get appearanceThemeFamiliesHead;

  /// The footer of the theme family list.
  ///
  /// In en, this message translates to:
  /// **'Every theme has a light and a dark variant: Mode says which one shows. A theme chosen here stays on this device; the box and the Studio keep theirs.'**
  String get appearanceThemeFoot;

  /// The note under Settings › Appearance's mode choice.
  ///
  /// In en, this message translates to:
  /// **'System follows this device\'s dark or light mode, in the theme you choose below.'**
  String get appearanceModeLine;

  /// The not-found screen's sentence, under its illustration: a path the app does not know.
  ///
  /// In en, this message translates to:
  /// **'This page isn\'t in the app'**
  String get notFoundLine;

  /// Under 'This page isn't in the app': why it can happen.
  ///
  /// In en, this message translates to:
  /// **'The link may come from an older version of the app, or be mistyped.'**
  String get notFoundHint;

  /// Not-found screen's primary button: goes to the home screen.
  ///
  /// In en, this message translates to:
  /// **'Back to home'**
  String get notFoundHome;

  /// Not-found screen's secondary button, when opened from a link outside the app: writes to the sysop about the link.
  ///
  /// In en, this message translates to:
  /// **'Ask the sysop'**
  String get notFoundAsk;

  /// The message to the sysop, already written, about an unknown link (path: the link's path).
  ///
  /// In en, this message translates to:
  /// **'I opened a link the app doesn\'t know: {path}. What was it for?'**
  String notFoundAskDraft(String path);

  /// The disclosure under the not-found screen that shows the raw path.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get notFoundDetails;

  /// A closed tab's Lens, one sentence: when it closed (time: 04:14), and that it can be woken.
  ///
  /// In en, this message translates to:
  /// **'Closed at {time} and parked: wake it to pick up where it left off.'**
  String closedTabParkedAt(String time);

  /// A closed tab's Lens, one sentence: when it closed (time: 04:14), with nothing to wake.
  ///
  /// In en, this message translates to:
  /// **'Closed at {time}: its tab is gone from the box.'**
  String closedTabGoneAt(String time);

  /// A closed tab's Lens when the app did not see it close: parked, to wake.
  ///
  /// In en, this message translates to:
  /// **'Closed and parked: wake it to pick up where it left off.'**
  String get closedTabParkedEarlier;

  /// A closed tab's Lens when the app did not see it close, and nothing to wake.
  ///
  /// In en, this message translates to:
  /// **'It closed on the box before this app saw it.'**
  String get closedTabGoneEarlier;

  /// After a closed tab's name in its app bar: its state (lower case, mono).
  ///
  /// In en, this message translates to:
  /// **'closed'**
  String get closedTabState;

  /// Label over a closed tab's last summary from the sysop. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'LAST SUMMARY'**
  String get closedTabLastSummary;

  /// Button on a file that is not there anymore: opens the nearest folder of its path that still exists.
  ///
  /// In en, this message translates to:
  /// **'Open its folder'**
  String get viewerMissingOpenFolder;

  /// Button on a file that is not there anymore: writes to the sysop about it.
  ///
  /// In en, this message translates to:
  /// **'Ask the sysop where it went'**
  String get viewerMissingAsk;

  /// The message to the sysop, already written, about a missing file (path: the file's path).
  ///
  /// In en, this message translates to:
  /// **'Where did {path} go?'**
  String viewerMissingAskDraft(String path);

  /// Connection screen row: tries the link to the box again now.
  ///
  /// In en, this message translates to:
  /// **'Reconnect now'**
  String get connectionReconnect;

  /// Connection screen row: makes a new pairing with the same box.
  ///
  /// In en, this message translates to:
  /// **'Pair again'**
  String get connectionPairAgain;

  /// Confirm title before pairing again (box: the box's name).
  ///
  /// In en, this message translates to:
  /// **'Pair again with {box}?'**
  String connectionPairAgainTitle(String box);

  /// Confirm body before pairing again (box: the box's name).
  ///
  /// In en, this message translates to:
  /// **'This phone gets a new pairing with {box}, at the same address. The old one stays listed on the box until it is removed there.'**
  String connectionPairAgainBody(String box);

  /// Said briefly after a new pairing (box: the box's name).
  ///
  /// In en, this message translates to:
  /// **'Paired again with {box}'**
  String connectionPairAgainDone(String box);

  /// Said briefly when pairing again failed.
  ///
  /// In en, this message translates to:
  /// **'Could not pair again: the old pairing stays.'**
  String get connectionPairAgainFailed;

  /// The step-up's reason and exact action before forgetting a box (box: its name).
  ///
  /// In en, this message translates to:
  /// **'Forget {box} on this phone'**
  String connectionForgetStepUp(String box);

  /// Connection screen: the disclosure over the API, journal and versions.
  ///
  /// In en, this message translates to:
  /// **'Technical details'**
  String get connectionDetails;

  /// Said briefly after a long press copied the technical details.
  ///
  /// In en, this message translates to:
  /// **'Technical details copied'**
  String get connectionDetailsCopied;

  /// Under the technical details.
  ///
  /// In en, this message translates to:
  /// **'Press and hold to copy them for a bug report.'**
  String get connectionDetailsFoot;

  /// Connection screen row in the demo: opens Connect to pair a real box.
  ///
  /// In en, this message translates to:
  /// **'Connect your own box'**
  String get connectionDemoConnect;

  /// Box hub: the head over the administration rows. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'ADMINISTRATION'**
  String get adminHead;

  /// Box hub › Administration: the stacks row, and the Stacks screen's title.
  ///
  /// In en, this message translates to:
  /// **'Stacks'**
  String get adminStacks;

  /// Box hub › Administration: the packages row and screen title.
  ///
  /// In en, this message translates to:
  /// **'Packages'**
  String get adminPackages;

  /// Box hub › Administration: the addons row and screen title.
  ///
  /// In en, this message translates to:
  /// **'Addons'**
  String get adminAddons;

  /// Box hub › Administration: the local models row and screen title.
  ///
  /// In en, this message translates to:
  /// **'Local models'**
  String get adminModels;

  /// Box hub › Administration: the row that restarts the box (red).
  ///
  /// In en, this message translates to:
  /// **'Restart the box'**
  String get adminRestart;

  /// The Stacks row's value: projects waiting for the person to trust them.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 to trust} other{{count} to trust}}'**
  String adminStacksWaiting(int count);

  /// The Stacks row's value: how many projects have a stack.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No projects} =1{1 project} other{{count} projects}}'**
  String adminProjectsCount(int count);

  /// The Packages row's value.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{None} =1{1 installed} other{{count} installed}}'**
  String adminPackagesCount(int count);

  /// The Addons row's value: how many addons are on.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 on} other{{count} on}}'**
  String adminAddonsOn(int count);

  /// The Local models row's value: the model loaded now.
  ///
  /// In en, this message translates to:
  /// **'{model} loaded'**
  String adminModelLoadedValue(String model);

  /// The Local models row's value when no model is loaded.
  ///
  /// In en, this message translates to:
  /// **'None loaded'**
  String get adminNoModelLoaded;

  /// Under the hub's administration rows.
  ///
  /// In en, this message translates to:
  /// **'Changes here apply to the whole box, and each asks you to confirm it is you.'**
  String get adminFoot;

  /// Box hub: the one row shown when this phone may not administer the box.
  ///
  /// In en, this message translates to:
  /// **'Administration'**
  String get adminNotAllowedRow;

  /// That row's value.
  ///
  /// In en, this message translates to:
  /// **'Not allowed'**
  String get adminNotAllowedValue;

  /// Under that row: how to allow administration at pairing.
  ///
  /// In en, this message translates to:
  /// **'This phone was paired without administration. To manage stacks, packages, addons and models from here, pair it again and allow Administration on the box\'s pairing screen.'**
  String get adminNotAllowedFoot;

  /// A job's title (sheet, hub row): what it does; target is a path, package, addon or model.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, stackTrust{Trust and build {target}} stackBuild{Build {target}} stackGc{Free space} packageAdd{Add {target}} packageRemove{Remove {target}} addonEnable{Turn on {target}} addonDisable{Turn off {target}} modelLoad{Load {target}} modelUnload{Unload {target}} modelDefault{Make {target} the default} modelRemove{Remove {target}} modelAdd{Download {target}} restart{Restart the box} other{A job on the box}}'**
  String adminJobTitle(String kind, String target);

  /// A job's state, under its title.
  ///
  /// In en, this message translates to:
  /// **'{state, select, running{Running} ok{Done} failed{Failed} cancelled{Cancelled} other{}}'**
  String adminJobState(String state);

  /// Job sheet: the head over its phases. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'STEPS'**
  String get adminJobPhases;

  /// Job sheet: the head over the end of its log. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'LOG'**
  String get adminJobLog;

  /// Job sheet: closes the sheet while the job keeps running.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get adminJobBackground;

  /// Job sheet: closes the sheet of a job that ended.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get adminJobClose;

  /// Job sheet, under the log while it runs.
  ///
  /// In en, this message translates to:
  /// **'You can close this: the job keeps running on the box, and the Box screen shows it.'**
  String get adminJobBackgroundNote;

  /// Job sheet: the destructive button that cancels the job, and its confirm.
  ///
  /// In en, this message translates to:
  /// **'Cancel job'**
  String get adminJobCancel;

  /// The cancel confirm's title.
  ///
  /// In en, this message translates to:
  /// **'Cancel this job?'**
  String get adminJobCancelTitle;

  /// The cancel confirm's body.
  ///
  /// In en, this message translates to:
  /// **'The box stops it where it is; what it finished stays.'**
  String get adminJobCancelBody;

  /// The cancel confirm's way out.
  ///
  /// In en, this message translates to:
  /// **'Keep running'**
  String get adminJobKeepRunning;

  /// Snackbar after a quick change that needed no progress sheet.
  ///
  /// In en, this message translates to:
  /// **'{title}: done'**
  String adminJobDoneSnack(String title);

  /// Local notification title when a box job ends well while the app is in the background.
  ///
  /// In en, this message translates to:
  /// **'Box job finished'**
  String get adminNotifJobDone;

  /// Local notification title when a box job fails while the app is in the background.
  ///
  /// In en, this message translates to:
  /// **'Box job failed'**
  String get adminNotifJobFailed;

  /// The biometric prompt's reason before an administration change.
  ///
  /// In en, this message translates to:
  /// **'Confirm it is you to change the box'**
  String get adminStepUpReason;

  /// An administration screen whose read failed.
  ///
  /// In en, this message translates to:
  /// **'Could not read this from the box'**
  String get adminLoadFailed;

  /// Under that line: read it again.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get adminTryAgain;

  /// Stacks: the box's free disk space.
  ///
  /// In en, this message translates to:
  /// **'Free on disk'**
  String get adminStoreFree;

  /// Stacks: the store space no stack uses (what Free space gives back).
  ///
  /// In en, this message translates to:
  /// **'Unused by any stack'**
  String get adminStoreReclaimable;

  /// Stacks: the row that frees the unused store space (gc).
  ///
  /// In en, this message translates to:
  /// **'Free space'**
  String get adminFreeSpace;

  /// The free-space confirm's title; size like 1.0 GB.
  ///
  /// In en, this message translates to:
  /// **'Free {size}?'**
  String adminFreeSpaceTitle(String size);

  /// The free-space confirm's body.
  ///
  /// In en, this message translates to:
  /// **'Deletes from the Nix store what no stack uses. A project that needs it again downloads it again.'**
  String get adminFreeSpaceBody;

  /// Stacks: the free-space row's value when nothing is unused.
  ///
  /// In en, this message translates to:
  /// **'Nothing to free'**
  String get adminFreeSpaceNothing;

  /// Stacks: the head over the projects. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'PROJECTS'**
  String get adminProjectsHead;

  /// A stack project's state.
  ///
  /// In en, this message translates to:
  /// **'{state, select, waiting{Waits for trust} ready{Ready} notBuilt{Not built} building{Building} orphan{Folder gone} other{}}'**
  String adminProjectState(String state);

  /// Under the projects.
  ///
  /// In en, this message translates to:
  /// **'Swipe a project to build it again. A project you have not trusted yet asks in the Inbox.'**
  String get adminProjectsFoot;

  /// The swipe action on a stack project.
  ///
  /// In en, this message translates to:
  /// **'Build again'**
  String get adminBuildAgain;

  /// Stacks on a box without Nix.
  ///
  /// In en, this message translates to:
  /// **'This box has no stacks.'**
  String get adminStacksUnavailable;

  /// A project's second line when an agent works in it.
  ///
  /// In en, this message translates to:
  /// **'an agent works here'**
  String get adminAgentHere;

  /// Inbox item: a project waiting for trust.
  ///
  /// In en, this message translates to:
  /// **'{path} wants to load its devenv'**
  String adminTrustTitle(String path);

  /// Under that title.
  ///
  /// In en, this message translates to:
  /// **'Loading it runs the project\'s code on the box.'**
  String get adminTrustBody;

  /// The Inbox item's button, and its confirm.
  ///
  /// In en, this message translates to:
  /// **'Trust and build'**
  String get adminTrustAction;

  /// The trust confirm's title.
  ///
  /// In en, this message translates to:
  /// **'Trust {path}?'**
  String adminTrustConfirmTitle(String path);

  /// The trust confirm's body.
  ///
  /// In en, this message translates to:
  /// **'Its devenv runs as you on the box, with your files and keys. Trust only a project you know.'**
  String get adminTrustConfirmBody;

  /// Packages: the search field's placeholder.
  ///
  /// In en, this message translates to:
  /// **'Search nixpkgs'**
  String get adminPackagesSearch;

  /// Packages: the head over the installed ones. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'INSTALLED ON THE BOX'**
  String get adminPackagesInstalledHead;

  /// A search's head over what it found. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'RESULTS'**
  String get adminResultsHead;

  /// A search that found nothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches “{query}”'**
  String adminNoResults(String query);

  /// Packages with none installed.
  ///
  /// In en, this message translates to:
  /// **'No packages installed yet. Search to add one.'**
  String get adminPackagesNone;

  /// Under the installed packages.
  ///
  /// In en, this message translates to:
  /// **'For the whole box: every shell and agent has them. Swipe one to remove it.'**
  String get adminPackagesFoot;

  /// Package sheet: adds it.
  ///
  /// In en, this message translates to:
  /// **'Add to the box'**
  String get adminPackageAdd;

  /// A destructive remove action (package, model) and its confirm.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get adminRemove;

  /// A remove confirm's title.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}?'**
  String adminRemoveTitle(String name);

  /// The package remove confirm's body.
  ///
  /// In en, this message translates to:
  /// **'Shells and agents on the box stop finding it. A project\'s own stack keeps its copy.'**
  String get adminPackageRemoveBody;

  /// Package sheet and results: it is on the box already.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get adminPackageInstalled;

  /// Package sheet: its version row.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get adminVersion;

  /// A search waiting for the box.
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get adminSearching;

  /// Addons: the head over the agents. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'AGENTS'**
  String get adminAddonsAgentsHead;

  /// Addons: the head over the services. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'SERVICES'**
  String get adminAddonsServicesHead;

  /// Under the agents.
  ///
  /// In en, this message translates to:
  /// **'An agent turned off leaves New session; its open tabs keep running.'**
  String get adminAddonsAgentsFoot;

  /// Under the services; names lists the addons that restart it.
  ///
  /// In en, this message translates to:
  /// **'Turning {names} on or off restarts the box\'s web service for a moment: this app reconnects by itself.'**
  String adminAddonsRestartFoot(String names);

  /// Local models: where models run (GPU or CPU).
  ///
  /// In en, this message translates to:
  /// **'Runs on'**
  String get adminModelsRunsOn;

  /// Local models: the memory free for a model.
  ///
  /// In en, this message translates to:
  /// **'Free memory'**
  String get adminModelsHeadroom;

  /// Its value, like 8.8 GB of 15.9 GB.
  ///
  /// In en, this message translates to:
  /// **'{free} of {total}'**
  String adminModelsHeadroomValue(String free, String total);

  /// Local models: the head over the catalogue. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'MODELS'**
  String get adminModelsHead;

  /// A local model's state.
  ///
  /// In en, this message translates to:
  /// **'{state, select, loaded{Loaded} downloaded{Downloaded} missing{Not downloaded} other{}}'**
  String adminModelState(String state);

  /// A local model's mark when it is the default.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get adminModelDefault;

  /// Under the models.
  ///
  /// In en, this message translates to:
  /// **'Tap a model to load, unload or remove it.'**
  String get adminModelsFoot;

  /// Local models: the row that opens the model search, and its title.
  ///
  /// In en, this message translates to:
  /// **'Add a model'**
  String get adminModelAdd;

  /// Model sheet: load it.
  ///
  /// In en, this message translates to:
  /// **'Load'**
  String get adminModelLoad;

  /// Model sheet: unload it.
  ///
  /// In en, this message translates to:
  /// **'Unload'**
  String get adminModelUnload;

  /// Model sheet: make it the default.
  ///
  /// In en, this message translates to:
  /// **'Make default'**
  String get adminModelMakeDefault;

  /// The model remove confirm's body.
  ///
  /// In en, this message translates to:
  /// **'Deletes its {size} file from the box. Downloading it again takes a while.'**
  String adminModelRemoveBody(String size);

  /// Model sheet's message.
  ///
  /// In en, this message translates to:
  /// **'{size} · needs {need} of memory'**
  String adminModelSheetMessage(String size, String need);

  /// Local models on a box without the addon.
  ///
  /// In en, this message translates to:
  /// **'Local models are off. Turn on the local-models addon to use them.'**
  String get adminModelsUnavailable;

  /// Add a model: the search field's placeholder.
  ///
  /// In en, this message translates to:
  /// **'Search Hugging Face'**
  String get adminModelSearch;

  /// Add a model before a search.
  ///
  /// In en, this message translates to:
  /// **'Type a model\'s name: qwen3, gemma, llama.'**
  String get adminModelSearchHint;

  /// A found model fits in the box's memory.
  ///
  /// In en, this message translates to:
  /// **'Fits'**
  String get adminModelFits;

  /// A found model does not fit.
  ///
  /// In en, this message translates to:
  /// **'Too big'**
  String get adminModelTooBig;

  /// Found model sheet: its file row.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get adminModelFile;

  /// Found model sheet: its download size.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get adminModelSize;

  /// Found model sheet: the memory it needs.
  ///
  /// In en, this message translates to:
  /// **'Needs'**
  String get adminModelNeeds;

  /// Found model sheet: the memory the box has for models (GPU or RAM).
  ///
  /// In en, this message translates to:
  /// **'Box memory'**
  String get adminModelFreeNow;

  /// The headroom check, when it fits.
  ///
  /// In en, this message translates to:
  /// **'It fits: it needs {need} of the box\'s {total}.'**
  String adminModelHeadroomOk(String need, String total);

  /// The headroom check, when it does not fit.
  ///
  /// In en, this message translates to:
  /// **'It does not fit: it needs {need} and the box has {total}. It would run slowly, if at all.'**
  String adminModelHeadroomNo(String need, String total);

  /// Found model sheet: starts the download job.
  ///
  /// In en, this message translates to:
  /// **'Download {size}'**
  String adminModelDownload(String size);

  /// Found model sheet: download a model that does not fit.
  ///
  /// In en, this message translates to:
  /// **'Download anyway'**
  String get adminModelDownloadAnyway;

  /// The restart confirm's title.
  ///
  /// In en, this message translates to:
  /// **'Restart the box?'**
  String get adminRestartTitle;

  /// The restart confirm's body (the Studio's own note).
  ///
  /// In en, this message translates to:
  /// **'Running sessions end; the pinned tabs come back. This app reconnects by itself.'**
  String get adminRestartBody;

  /// The restart confirm's destructive button.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get adminRestartConfirm;

  /// Restart screen: asked, before the box drops.
  ///
  /// In en, this message translates to:
  /// **'Restarting the box…'**
  String get adminRestartGoing;

  /// Restart screen: the box is down, the app reconnects.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the box to answer again…'**
  String get adminRestartWaiting;

  /// Restart screen: it answers again.
  ///
  /// In en, this message translates to:
  /// **'The box is back'**
  String get adminRestartBack;

  /// Restart screen: under the state.
  ///
  /// In en, this message translates to:
  /// **'This comes back by itself: you can leave this screen.'**
  String get adminRestartNote;

  /// Inbox: the section of what the Sysop holds for you or asks you, beside its sprite.
  ///
  /// In en, this message translates to:
  /// **'The sysop asks'**
  String get inboxSysopAsks;

  /// Inbox: the section of agents blocked on their own dialog.
  ///
  /// In en, this message translates to:
  /// **'Agents ask'**
  String get inboxAgentsAsk;

  /// Inbox: the section of projects waiting for their stack to be trusted.
  ///
  /// In en, this message translates to:
  /// **'Projects ask'**
  String get inboxProjectsAsk;

  /// Inbox: what a tap on a blocked agent does, for screen readers.
  ///
  /// In en, this message translates to:
  /// **'Opens its Lens, to answer it there'**
  String get inboxOpenLens;

  /// Sysop chat: the app bar's menu button (iOS pull-down, Android overflow), for screen readers.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get sysopChatMenu;

  /// Usage on a box where no agent has used a model yet: title.
  ///
  /// In en, this message translates to:
  /// **'No usage yet'**
  String get usageNeverTitle;

  /// Usage on a box where no agent has used a model yet: what counts, under the title.
  ///
  /// In en, this message translates to:
  /// **'Every request an agent makes to a model counts here, in tokens and in dollars at list prices.'**
  String get usageNeverBody;

  /// Usage, while a finger is on the bar still counting: what it covers, in place of its date. size is hour, day or week.
  ///
  /// In en, this message translates to:
  /// **'{size, select, hour{This hour so far} week{This week so far} other{Today so far}}'**
  String usageSoFar(String size);

  /// Usage chart: the tick under the bar still counting. size is hour, day or week.
  ///
  /// In en, this message translates to:
  /// **'{size, select, hour{Now} week{This week} other{Today}}'**
  String usageTickNow(String size);

  /// Usage chart, for a screen reader: the value of the line at the top of the plot ($50).
  ///
  /// In en, this message translates to:
  /// **'Top line, {value}'**
  String usageChartScale(String value);

  /// Box hub: the row that offers the box's worktrees.
  ///
  /// In en, this message translates to:
  /// **'Worktrees'**
  String get hubWorktrees;

  /// Box hub: the title of the sheet that lists the worktrees to open.
  ///
  /// In en, this message translates to:
  /// **'Open a worktree'**
  String get hubWorktreesPick;

  /// Box hub's worktree sheet: one worktree (its repository, its branch and the branch it merges into).
  ///
  /// In en, this message translates to:
  /// **'{repo} · {branch} → {base}'**
  String hubWorktreeAction(String repo, String branch, String base);

  /// Box hub: the section with the link to the box, its address and API.
  ///
  /// In en, this message translates to:
  /// **'CONNECTION'**
  String get hubConnectionHead;

  /// Box hub's header: the box's release.
  ///
  /// In en, this message translates to:
  /// **'SwarmBox {version}'**
  String hubHeaderVersion(String version);

  /// Settings: under the box's name in the top row that opens the Box hub.
  ///
  /// In en, this message translates to:
  /// **'Its connection, previews, usage and settings'**
  String get settingsHubRowDetail;

  /// Settings: the section with this app's version.
  ///
  /// In en, this message translates to:
  /// **'ABOUT THE APP'**
  String get settingsAboutAppSection;

  /// Said once by a screen reader when the link to the box is lost (mobile plan M59).
  ///
  /// In en, this message translates to:
  /// **'Lost the box. Showing what it last said.'**
  String get staleLost;

  /// Home's offline banner, whose head already says since when the box is offline.
  ///
  /// In en, this message translates to:
  /// **'Showing what the box last said'**
  String get staleShowing;

  /// Offline banner: the button that opens Connection, what the link is doing.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get staleDetails;

  /// The dock's field, disabled while the box is offline: its placeholder says why. Short: it sits beside a switch or an agent's chip.
  ///
  /// In en, this message translates to:
  /// **'Offline: can\'t send'**
  String get staleDockOffline;

  /// The Lens's terminal card, offline: its header instead of 'live'. {time} is when the box was last seen live.
  ///
  /// In en, this message translates to:
  /// **'TERMINAL · last seen {time}'**
  String staleLastSeen(DateTime time);

  /// The Lens's terminal card, offline, when the app never saw the box live.
  ///
  /// In en, this message translates to:
  /// **'TERMINAL · last seen earlier'**
  String get staleLastSeenUnknown;

  /// Previews' head, offline: how many shared previews answered when the box was last seen live.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{none up at {time}} =1{1 up at {time}} other{{count} up at {time}}}'**
  String stalePreviewsCount(int count, DateTime time);

  /// In the sheet a long press on a row of the JSON tree opens: copies the row's value (a container as indented JSON).
  ///
  /// In en, this message translates to:
  /// **'Copy value'**
  String get viewerJsonCopyValue;

  /// In the sheet a long press on a row of the JSON tree opens: copies where the value is, such as paths./orders.
  ///
  /// In en, this message translates to:
  /// **'Copy path'**
  String get viewerJsonCopyPath;

  /// App bar button of the JSON tree: opens every object and array.
  ///
  /// In en, this message translates to:
  /// **'Expand all'**
  String get viewerJsonExpandAll;

  /// App bar button of the JSON tree when everything is open: back to the first level.
  ///
  /// In en, this message translates to:
  /// **'Collapse all'**
  String get viewerJsonCollapseAll;

  /// The table viewer's subtitle, before the file's folder: how many rows the CSV has.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 row} other{{count} rows}}'**
  String viewerTableRows(int count);

  /// The table viewer's subtitle when the CSV has more rows than the viewer reads.
  ///
  /// In en, this message translates to:
  /// **'First {count} rows'**
  String viewerTableRowsCut(int count);

  /// At the right edge of the table's header while columns are hidden past it; a tap scrolls to them.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 more column} other{{count} more columns}}'**
  String viewerTableMoreColumns(int count);

  /// The footer row of a card that says stuck?: a tap explains why in a sheet, with the way to check on the agent.
  ///
  /// In en, this message translates to:
  /// **'Why it may be stuck'**
  String get cardStuckWhy;

  /// What a screen reader hears, once, for a screen's skeleton while it waits for the box.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get loadingLabel;

  /// Under a loading screen's skeleton after 8 s: the wait is longer than it should be.
  ///
  /// In en, this message translates to:
  /// **'Taking longer than usual'**
  String get loadingSlow;

  /// Beside 'Taking longer than usual': opens the Connection screen, what the link to the box is doing.
  ///
  /// In en, this message translates to:
  /// **'Connection details'**
  String get loadingDetails;

  /// At the bottom of a loading screen after 30 s: reads again (the link tries again now).
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get loadingRetry;

  /// Semantics label of the Lens composer's mode control (sysop or straight to the agent).
  ///
  /// In en, this message translates to:
  /// **'Where your words go'**
  String get lensModeLabel;

  /// Lens composer mode: what you type goes to the sysop, who acts on it.
  ///
  /// In en, this message translates to:
  /// **'Through the sysop'**
  String get lensModeSysop;

  /// Lens composer mode: what you type goes into the agent's terminal as typed.
  ///
  /// In en, this message translates to:
  /// **'Straight to the agent'**
  String get lensModeDirect;

  /// Placeholder of the Lens composer in sysop mode. Short: it never truncates on a 320 px phone.
  ///
  /// In en, this message translates to:
  /// **'Tell the sysop…'**
  String get lensComposerSysop;

  /// Placeholder of the Lens composer when it goes straight to the agent. Short: it never truncates.
  ///
  /// In en, this message translates to:
  /// **'Type to the agent…'**
  String get lensComposerDirect;

  /// Held button of an agent's permission dialog: yes, and do not ask again in this session.
  ///
  /// In en, this message translates to:
  /// **'Allow for this session'**
  String get lensDialogAllowSession;

  /// Screen reader hint and tap hint of the held Allow for this session button.
  ///
  /// In en, this message translates to:
  /// **'Hold to allow for this session'**
  String get lensDialogHoldSession;

  /// Button of an agent's permission dialog: answers No and opens the composer, straight to the agent, to tell it what to do instead.
  ///
  /// In en, this message translates to:
  /// **'Say another way…'**
  String get lensDialogSayAnother;

  /// Title of the sheet with the terminal's keys, opened from More keys on an agent's dialog.
  ///
  /// In en, this message translates to:
  /// **'Keys for {agent}'**
  String lensDialogKeysTitle(String agent);

  /// The Lens's status strip, offline, for an agent the box last showed working, with no progress known.
  ///
  /// In en, this message translates to:
  /// **'Last seen working'**
  String get lensLastSeenWorking;

  /// The Lens's status strip, offline: the agent was last seen working, this far.
  ///
  /// In en, this message translates to:
  /// **'Last seen working · {progress}%'**
  String lensLastSeenWorkingAt(int progress);

  /// The Lens's status strip, offline: {what} (the 'Last seen working' words) and when the box was last seen live.
  ///
  /// In en, this message translates to:
  /// **'{what} at {time}'**
  String lensLastSeenTime(String what, DateTime time);

  /// The stuck sheet: opens the agent's terminal full screen, to see what it does.
  ///
  /// In en, this message translates to:
  /// **'Open terminal'**
  String get stuckOpen;

  /// The stuck sheet: the line under Open terminal.
  ///
  /// In en, this message translates to:
  /// **'See what its screen shows now'**
  String get stuckOpenLine;

  /// The stuck sheet: sends one Enter to the agent, in case it waits for one.
  ///
  /// In en, this message translates to:
  /// **'Nudge'**
  String get stuckNudge;

  /// The stuck sheet: the line under Nudge.
  ///
  /// In en, this message translates to:
  /// **'Sends Enter, in case it waits for one'**
  String get stuckNudgeLine;

  /// The stuck sheet: asks the sysop to look at this agent and say what it does.
  ///
  /// In en, this message translates to:
  /// **'Ask the sysop to look'**
  String get stuckAsk;

  /// The stuck sheet: the line under Ask the sysop to look.
  ///
  /// In en, this message translates to:
  /// **'It reads the screen and tells you what it sees'**
  String get stuckAskLine;

  /// What the stuck sheet's Ask the sysop to look sends to the sysop. {name} is the tab's title.
  ///
  /// In en, this message translates to:
  /// **'{name} may be stuck: it has been silent for a while. Look at its screen and tell me what it is doing.'**
  String stuckAskGoal(String name);

  /// Said after Ask the sysop to look was sent.
  ///
  /// In en, this message translates to:
  /// **'Asked the sysop to look at {name}'**
  String stuckAsked(String name);

  /// Said after Nudge sent an Enter to the agent.
  ///
  /// In en, this message translates to:
  /// **'Sent Enter to {name}'**
  String stuckNudged(String name);

  /// The stuck sheet: the line under Interrupt.
  ///
  /// In en, this message translates to:
  /// **'Stops what it is doing now; the session stays open'**
  String get stuckInterruptLine;

  /// The confirm before the stuck sheet's Interrupt. {name} is the tab's title.
  ///
  /// In en, this message translates to:
  /// **'Interrupt {name}?'**
  String stuckInterruptTitle(String name);

  /// The body of the confirm before the stuck sheet's Interrupt.
  ///
  /// In en, this message translates to:
  /// **'It stops what it is doing now, as Escape would. The session stays open and you can tell it what to do next.'**
  String get stuckInterruptBody;

  /// Row of the New session form that pushes the list of agents.
  ///
  /// In en, this message translates to:
  /// **'Agent'**
  String get newSessionAgent;

  /// Row of the New session form that pushes the list of places (recent, repositories, another folder).
  ///
  /// In en, this message translates to:
  /// **'Where'**
  String get newSessionWhere;

  /// Switch of the New session form: the agent gets its own git worktree.
  ///
  /// In en, this message translates to:
  /// **'Work in a new worktree'**
  String get newSessionWorktreeSwitch;

  /// Footer under the worktree switch when it is on.
  ///
  /// In en, this message translates to:
  /// **'Its own branch and folder beside the main checkout: nothing it does touches the checkout until you merge it.'**
  String get newSessionWorktreeFootOn;

  /// Footer under the worktree switch when it is off.
  ///
  /// In en, this message translates to:
  /// **'It works in the folder itself, on its current branch.'**
  String get newSessionWorktreeFootOff;

  /// Footer under the worktree switch when it is off and the box is set to ask.
  ///
  /// In en, this message translates to:
  /// **'It works in the folder itself; if an agent already works there, the box asks first.'**
  String get newSessionWorktreeFootAsk;

  /// Mark beside the box's default agent in the New session Agent list.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get newSessionDefault;

  /// Section of the New session Where list: the last places used from this device.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get newSessionRecent;

  /// Section of the New session Where list: the box's repositories and folders.
  ///
  /// In en, this message translates to:
  /// **'Repositories'**
  String get newSessionRepositories;

  /// Section of the New session Where list: the home folder and Another folder…
  ///
  /// In en, this message translates to:
  /// **'Other places'**
  String get newSessionFolders;

  /// Row of the New session Where list: the box user's home folder.
  ///
  /// In en, this message translates to:
  /// **'Home folder'**
  String get newSessionHome;

  /// Row of the New session Where list: browse the box's folders to pick one.
  ///
  /// In en, this message translates to:
  /// **'Another folder…'**
  String get newSessionAnotherFolder;

  /// First row of a repository's parts: start at the repository's root.
  ///
  /// In en, this message translates to:
  /// **'All of {repo}'**
  String newSessionWhole(String repo);

  /// Section of a repository's parts list in the New session sheet: its folders.
  ///
  /// In en, this message translates to:
  /// **'Parts'**
  String get newSessionParts;

  /// Screen reader label of the button that pushes a repository's parts; also that list's title.
  ///
  /// In en, this message translates to:
  /// **'Parts of {repo}'**
  String newSessionPartsOf(String repo);

  /// Footer under a repository's parts in the New session sheet.
  ///
  /// In en, this message translates to:
  /// **'Start in one part of the repository, with its own folder and stack.'**
  String get newSessionPartsFoot;

  /// A folder of the New session pick list that holds no folders.
  ///
  /// In en, this message translates to:
  /// **'No folders inside'**
  String get newSessionNoFolders;

  /// Bottom button of the New session folder pick list: start the session in the folder shown.
  ///
  /// In en, this message translates to:
  /// **'Use this folder'**
  String get newSessionUseFolder;

  /// Row of the New session Where list: a folder the box makes when the session starts.
  ///
  /// In en, this message translates to:
  /// **'New folder…'**
  String get newSessionNewFolder;

  /// Title of the New session page that names a new folder.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get newSessionNewFolderTitle;

  /// Label of the new folder's name field.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get newSessionNewFolderName;

  /// Example in the empty new folder name field.
  ///
  /// In en, this message translates to:
  /// **'my-app'**
  String get newSessionNewFolderHint;

  /// Row of the New folder page: the folder the new one goes in; it opens a folder pick.
  ///
  /// In en, this message translates to:
  /// **'In'**
  String get newSessionNewFolderIn;

  /// Footer of the New folder page while the name is empty.
  ///
  /// In en, this message translates to:
  /// **'The box makes it when the session starts; nothing is made before.'**
  String get newSessionNewFolderFoot;

  /// Footer of the New folder page: the folder that will be made.
  ///
  /// In en, this message translates to:
  /// **'Makes {path}'**
  String newSessionNewFolderWillMake(String path);

  /// Footer of the New folder page when a path was typed where a name goes.
  ///
  /// In en, this message translates to:
  /// **'Only the name: where it goes is In.'**
  String get newSessionNewFolderOnlyName;

  /// Footer of the New folder page when the name is . or .. or ends with /.
  ///
  /// In en, this message translates to:
  /// **'That is not a folder name.'**
  String get newSessionNewFolderNotAName;

  /// Footer of the New folder page when the folder exists.
  ///
  /// In en, this message translates to:
  /// **'{path} is already there.'**
  String newSessionNewFolderThere(String path);

  /// Button under the New folder page's footer: start in the folder that is already there.
  ///
  /// In en, this message translates to:
  /// **'Use that folder'**
  String get newSessionNewFolderUseThere;

  /// Bottom button of the New folder page: back to the form with the new folder chosen.
  ///
  /// In en, this message translates to:
  /// **'Use this name'**
  String get newSessionNewFolderUse;

  /// Bottom button of the folder pick opened from New folder › In: the new folder goes in the folder shown.
  ///
  /// In en, this message translates to:
  /// **'Put it here'**
  String get newSessionNewFolderPutHere;

  /// Value of the Where row when the place is a new folder.
  ///
  /// In en, this message translates to:
  /// **'{place} · new'**
  String newSessionNewPlace(String place);

  /// Switch of the New session form for a new folder: run git init in it. Not translated.
  ///
  /// In en, this message translates to:
  /// **'git init'**
  String get newSessionGitInit;

  /// Footer under the git init switch when it is on.
  ///
  /// In en, this message translates to:
  /// **'{path} starts as a repository, with no commits yet: the agent can commit from the first change.'**
  String newSessionGitInitFootOn(String path);

  /// Footer under the git init switch when it is off.
  ///
  /// In en, this message translates to:
  /// **'{path} is a plain folder, with no git.'**
  String newSessionGitInitFootOff(String path);

  /// Primary CTA of the New session sheet for an agent in a new folder.
  ///
  /// In en, this message translates to:
  /// **'Create {place} and start {kind}'**
  String newSessionCreateAndStart(String place, String kind);

  /// Primary CTA of the New session sheet for a shell in a new folder.
  ///
  /// In en, this message translates to:
  /// **'Create {place} and open a shell'**
  String newSessionCreateAndOpenShell(String place);

  /// Error under the New session form when the new folder appeared meanwhile.
  ///
  /// In en, this message translates to:
  /// **'{path} is already there: choose it in Where, or another name.'**
  String newSessionFolderExists(String path);

  /// Error under the New session form when the box could not make the new folder.
  ///
  /// In en, this message translates to:
  /// **'The box could not make {path}.'**
  String newSessionFolderFailed(String path);

  /// Error under the New session form when git init failed in the new folder.
  ///
  /// In en, this message translates to:
  /// **'git init failed, so the box kept nothing. Try again, or turn git init off.'**
  String get newSessionGitInitFailed;

  /// Title of the folder pick list of the New session sheet, at the home folder.
  ///
  /// In en, this message translates to:
  /// **'Choose a folder'**
  String get newSessionPickTitle;

  /// Title above the box's own words when it refused to start a session.
  ///
  /// In en, this message translates to:
  /// **'The box did not start it'**
  String get newSessionRefused;

  /// Action when the box says an agent already works there: open that agent.
  ///
  /// In en, this message translates to:
  /// **'Open the existing one'**
  String get newSessionOpenExisting;

  /// Action when the box says an agent already works there: start this one in a new worktree.
  ///
  /// In en, this message translates to:
  /// **'Start in a new worktree'**
  String get newSessionUseWorktree;

  /// Shown after a New session started.
  ///
  /// In en, this message translates to:
  /// **'Started {kind} in {place}'**
  String newSessionStarted(String kind, String place);

  /// One line under each agent of the New session Agent list.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, claude{Anthropic\'s coding agent} codex{OpenAI\'s coding agent} agy{Google\'s Antigravity agent} opencode{Open source, any model} shell{A terminal, no agent} other{An agent of this box}}'**
  String newSessionAgentLine(String kind);

  /// A folder's entries ordered by size, largest first (in the folder browser's menu).
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get folderSortSize;

  /// Read by screen readers for the folder browser's menu (sort, hidden files, list or grid).
  ///
  /// In en, this message translates to:
  /// **'View options'**
  String get folderViewOptions;

  /// The folder browser's menu choice that shows entries as rows.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get folderViewList;

  /// The folder browser's menu choice that shows entries as tiles with thumbnails.
  ///
  /// In en, this message translates to:
  /// **'Icons'**
  String get folderViewGrid;

  /// The folder browser's search field (placeholder), and its search button on Android.
  ///
  /// In en, this message translates to:
  /// **'Search this folder'**
  String get folderSearch;

  /// Read by screen readers for the button that closes the folder browser's search on Android.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get folderSearchClose;

  /// In place of a folder's entries when none matches what the person searched.
  ///
  /// In en, this message translates to:
  /// **'No results for “{query}”'**
  String folderNoMatch(String query);

  /// Under folderNoMatch.
  ///
  /// In en, this message translates to:
  /// **'Only the names in this folder are searched.'**
  String get folderNoMatchHint;

  /// Read by screen readers: what a tap on the folder's title (or a long press on Back) does.
  ///
  /// In en, this message translates to:
  /// **'Show the path'**
  String get folderPathHint;

  /// The short word on a folder row's swipe action that copies its path.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get folderSwipeCopy;

  /// The short word on a folder row's swipe action that tells the sysop about the entry.
  ///
  /// In en, this message translates to:
  /// **'Sysop'**
  String get folderSwipeSysop;

  /// Read by screen readers for the image viewer's menu button (Info).
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get viewerImageMenu;

  /// The image viewer's menu item that opens a sheet with the picture's dimensions, size and modified time.
  ///
  /// In en, this message translates to:
  /// **'Info'**
  String get viewerImageInfo;

  /// A row label in a picture's Info sheet: its width and height in pixels.
  ///
  /// In en, this message translates to:
  /// **'Dimensions'**
  String get viewerImageDimensions;

  /// A picture's width and height in pixels, in its Info sheet.
  ///
  /// In en, this message translates to:
  /// **'{width} × {height} px'**
  String viewerImagePixels(int width, int height);

  /// A row label in a picture's Info sheet: the file's size (12.4 KB).
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get viewerImageSize;

  /// A row label in a picture's Info sheet: when the file last changed.
  ///
  /// In en, this message translates to:
  /// **'Modified'**
  String get viewerImageModified;

  /// Button on a worktree's row on home, and its swipe action: opens the merge sheet for its commits into the base.
  ///
  /// In en, this message translates to:
  /// **'Merge'**
  String get worktreeRowMerge;

  /// Button on a worktree's row on home when merging it would conflict, and its swipe action: hands the conflict to the Sysop.
  ///
  /// In en, this message translates to:
  /// **'Resolve'**
  String get worktreeRowResolve;

  /// Under a worktree's branch on home, when the box does not say where its work stands: its commits not in the base.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{nothing to merge} =1{1 commit} other{{count} commits}}'**
  String worktreeRowCommits(int count);

  /// Title of the confirm before home's Merge, where the box does not serve the worktree's own screen and its merge sheet.
  ///
  /// In en, this message translates to:
  /// **'Merge {branch} into {base}?'**
  String worktreeRowMergeTitle(String branch, String base);

  /// Body of that confirm.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Its commit goes} other{Its {count} commits go}} into {base}. The worktree stays.'**
  String worktreeRowMergeBody(int count, String base);

  /// Confirm button of that dialog.
  ///
  /// In en, this message translates to:
  /// **'Merge'**
  String get worktreeRowMergeOk;

  /// Recording straight to an agent (the Lens's long press on its mic): followed by the agent's name. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'SPEAK TO'**
  String get voiceSpeakTo;

  /// While a tapped recording runs, beside Discard and Send: the bar can be swiped away.
  ///
  /// In en, this message translates to:
  /// **'Swipe left to discard'**
  String get voiceHintTap;

  /// While Speak is held (long press): what the finger does next.
  ///
  /// In en, this message translates to:
  /// **'Slide left to discard, lift to send'**
  String get voiceHintHeld;

  /// The finger slid past the discard line.
  ///
  /// In en, this message translates to:
  /// **'Let go to discard'**
  String get voiceHintLetGo;

  /// Ends a tapped recording and sends it.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get voiceSend;

  /// Screen reader label of the small language tag on the recording bar: the box's agents' language.
  ///
  /// In en, this message translates to:
  /// **'Speech in {language}'**
  String voiceLanguage(String language);

  /// Button after the microphone was refused: opens the phone's settings for this app.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get voiceMicSettings;

  /// On the web, after the microphone was refused: how to allow it.
  ///
  /// In en, this message translates to:
  /// **'Allow it in the browser\'s site settings, then tap the mic again.'**
  String get voiceDeniedWeb;

  /// Screen reader hint of the Lens's mic: a long press records straight to the agent.
  ///
  /// In en, this message translates to:
  /// **'Hold to speak straight to {agent}'**
  String voiceSpeakDirectHint(String agent);

  /// Settings › Notifications on iOS, after the person denied the permission: the row that opens the system's Settings app for SwarmBox.
  ///
  /// In en, this message translates to:
  /// **'Turn on in Settings'**
  String get notifTurnOnIos;

  /// The same row on Android, where the system app is also called Settings.
  ///
  /// In en, this message translates to:
  /// **'Turn on in Settings'**
  String get notifTurnOnAndroid;

  /// Settings › Notifications, once allowed: the row that sends one notification at once, to see how they look.
  ///
  /// In en, this message translates to:
  /// **'Send a test notification'**
  String get notifSendTest;

  /// Title of that test notification.
  ///
  /// In en, this message translates to:
  /// **'Test notification'**
  String get notifTestTitle;

  /// Body of that test notification.
  ///
  /// In en, this message translates to:
  /// **'Notifications are on. This is how the box will reach you.'**
  String get notifTestBody;

  /// The quiet line at the end of a list that is not live: when it was last read from the box (pull down to read it again).
  ///
  /// In en, this message translates to:
  /// **'Updated {time}'**
  String refreshUpdated(DateTime time);

  /// Segment of the unit toggle beside Usage's hero number: count in dollars. Its other segment is usageMeasureTokens.
  ///
  /// In en, this message translates to:
  /// **'\$'**
  String get usageUnitDollars;

  /// Usage: the unit toggle's name for a screen reader (dollars or tokens).
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get usageUnitLabel;

  /// Button under a Mermaid block's source: draws it as a diagram.
  ///
  /// In en, this message translates to:
  /// **'Show diagram'**
  String get viewerDiagramShow;

  /// Button (and a tap on the diagram): opens the diagram full screen, to pinch and pan.
  ///
  /// In en, this message translates to:
  /// **'Full screen'**
  String get viewerDiagramFullScreen;

  /// Share button of a diagram: the diagram as a PNG, through the system's share sheet.
  ///
  /// In en, this message translates to:
  /// **'Share as image'**
  String get viewerDiagramShare;

  /// What a screen reader says while the diagram is being drawn.
  ///
  /// In en, this message translates to:
  /// **'Drawing the diagram…'**
  String get viewerDiagramDrawing;

  /// Under a Mermaid block whose diagram could not be drawn; error is Mermaid's own message, in English.
  ///
  /// In en, this message translates to:
  /// **'Could not draw this diagram: {error}'**
  String viewerDiagramFailed(String error);

  /// File name (without .png) of a diagram shared as an image.
  ///
  /// In en, this message translates to:
  /// **'diagram'**
  String get viewerDiagramFileName;

  /// What a screen reader says of an .html file drawn as its page.
  ///
  /// In en, this message translates to:
  /// **'Web page {name}'**
  String viewerHtmlPage(String name);

  /// Toggle of the viewer's bar on an .html file showing its source: back to the page.
  ///
  /// In en, this message translates to:
  /// **'Show page'**
  String get viewerHtmlShowPage;

  /// Title of the sheet at the end of the demo's story.
  ///
  /// In en, this message translates to:
  /// **'You ran a box from your phone'**
  String get demoStoryEndTitle;

  /// Body of that sheet: what the person just did.
  ///
  /// In en, this message translates to:
  /// **'You gave a goal, allowed a risky command with a hold, and merged the work. Your own box works the same way.'**
  String get demoStoryEndBody;

  /// Primary button of that sheet: opens Connect.
  ///
  /// In en, this message translates to:
  /// **'Connect your own box'**
  String get demoStoryEndConnect;

  /// Secondary button of that sheet: closes it, the demo stays.
  ///
  /// In en, this message translates to:
  /// **'Keep exploring'**
  String get demoStoryEndStay;

  /// Pill over the live terminal while it is scrolled back through its history: brings the live bottom back (the Studio's page.jump_live).
  ///
  /// In en, this message translates to:
  /// **'Back to live'**
  String get terminalLiveJump;

  /// The Lens's stuck strip: the words before its chevron; a tap opens the stuck sheet.
  ///
  /// In en, this message translates to:
  /// **'What to do'**
  String get lensStuckAction;

  /// Screen-reader hint of the Lens's stuck strip: what a tap does.
  ///
  /// In en, this message translates to:
  /// **'Shows why it may be stuck and the ways out'**
  String get lensStuckHint;

  /// The Lens: the terminal button's tooltip, and the hint of the terminal card (a tap opens it full screen).
  ///
  /// In en, this message translates to:
  /// **'Open terminal'**
  String get lensOpenTerminal;

  /// The Lens's timeline of a stuck agent the sysop has not summed up.
  ///
  /// In en, this message translates to:
  /// **'No summary yet. Open its terminal to see where it stopped.'**
  String get summaryNoneStuck;

  /// Screen-reader hint of the sysop's card on home: a tap opens the conversation with the sysop.
  ///
  /// In en, this message translates to:
  /// **'Opens the conversation'**
  String get homeSysopCardHint;

  /// The pill at the foot of a terminal scrolled back into its history: a tap scrolls to the newest lines.
  ///
  /// In en, this message translates to:
  /// **'Back to live'**
  String get shortSideJumpToLive;

  /// Button on the sysop's one-line card (a phone on its side): opens the full card in place.
  ///
  /// In en, this message translates to:
  /// **'Show the whole card'**
  String get shortSideSysopExpand;

  /// Button on the sysop's full card (a phone on its side): folds it back to one line.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get shortSideSysopCollapse;

  /// Placeholder text inside the home pull-down search bar and the search screen field.
  ///
  /// In en, this message translates to:
  /// **'Agents, repos, files, actions'**
  String get searchPlaceholder;

  /// Accessibility label and title for the search screen.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchTitle;

  /// iOS-style Cancel button beside the search bar on the search screen.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get searchCancel;

  /// Tooltip and accessibility label for the button that clears the search query.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get searchClear;

  /// Empty state title when no agents, repos, or actions match the search query.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches \"{query}\".'**
  String searchNoResults(String query);

  /// Empty state subtitle under searchNoResults.
  ///
  /// In en, this message translates to:
  /// **'Try the name of an agent, a repository or a file, or an action such as Previews or Usage.'**
  String get searchNoResultsHint;

  /// Section header on the search screen for recently opened items before a query is typed.
  ///
  /// In en, this message translates to:
  /// **'RECENT'**
  String get searchSectionRecent;

  /// Section header on the search screen for active agents.
  ///
  /// In en, this message translates to:
  /// **'AGENTS'**
  String get searchSectionAgents;

  /// Section header on the search screen for shell sessions.
  ///
  /// In en, this message translates to:
  /// **'SHELLS'**
  String get searchSectionShells;

  /// Section header on the search screen for parked sessions.
  ///
  /// In en, this message translates to:
  /// **'PARKED'**
  String get searchSectionParked;

  /// Section header on the search screen for repositories (New agent here).
  ///
  /// In en, this message translates to:
  /// **'REPOSITORIES'**
  String get searchSectionRepos;

  /// Section header on the search screen for the files and folders at the top of each repository, found by name.
  ///
  /// In en, this message translates to:
  /// **'FILES'**
  String get searchSectionFiles;

  /// Section header on the search screen for built-in app actions.
  ///
  /// In en, this message translates to:
  /// **'ACTIONS'**
  String get searchSectionActions;

  /// Search result row title to open a new agent in a repository.
  ///
  /// In en, this message translates to:
  /// **'New agent in {repo}'**
  String searchNewAgentIn(String repo);

  /// Search action row title to open the New session sheet.
  ///
  /// In en, this message translates to:
  /// **'New session'**
  String get searchActionNewSession;

  /// Search action row subtitle for New session.
  ///
  /// In en, this message translates to:
  /// **'Open a new agent or shell'**
  String get searchActionNewSessionSub;

  /// Search action row title to open Previews.
  ///
  /// In en, this message translates to:
  /// **'Previews'**
  String get searchActionPreviews;

  /// Search action row subtitle for Previews.
  ///
  /// In en, this message translates to:
  /// **'Dev servers running on the box'**
  String get searchActionPreviewsSub;

  /// Search action row title to open Usage.
  ///
  /// In en, this message translates to:
  /// **'Usage'**
  String get searchActionUsage;

  /// Search action row subtitle for Usage.
  ///
  /// In en, this message translates to:
  /// **'Tokens and spend by agent or model'**
  String get searchActionUsageSub;

  /// Search action row title to reset the Sysop conversation.
  ///
  /// In en, this message translates to:
  /// **'New conversation'**
  String get searchActionNewConversation;

  /// Search action row subtitle for New conversation.
  ///
  /// In en, this message translates to:
  /// **'Reset the Sysop conversation'**
  String get searchActionNewConversationSub;

  /// Search action row title to stop the Sysop's current turn.
  ///
  /// In en, this message translates to:
  /// **'Stop the sysop'**
  String get searchActionStopSysop;

  /// Search action row subtitle for Stop the sysop.
  ///
  /// In en, this message translates to:
  /// **'End the Sysop\'s current turn'**
  String get searchActionStopSysopSub;

  /// Home screen app icon quick action label to open the New session sheet.
  ///
  /// In en, this message translates to:
  /// **'New session'**
  String get quickActionNewSession;

  /// Home screen app icon quick action label to speak to the Sysop.
  ///
  /// In en, this message translates to:
  /// **'Speak to the sysop'**
  String get quickActionSpeak;

  /// Home screen app icon quick action label to open the Inbox.
  ///
  /// In en, this message translates to:
  /// **'Inbox'**
  String get quickActionInbox;

  /// Screen-reader hint of a wide code block or table that is wider than the screen: it scrolls left and right.
  ///
  /// In en, this message translates to:
  /// **'Scrolls sideways'**
  String get edgeFadeScrollsSideways;

  /// The conversation's segmented control: the chat with the sysop.
  ///
  /// In en, this message translates to:
  /// **'Conversation'**
  String get sysopActSegConversation;

  /// The conversation's segmented control: what the sysop did by itself, its automations and its notes.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get sysopActSegActivity;

  /// Section head in the sysop's Activity: its schedules and triggers. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'AUTOMATIONS'**
  String get sysopActAutomationsHead;

  /// Under the Automations head when the sysop runs none.
  ///
  /// In en, this message translates to:
  /// **'None. Ask the sysop to do something every day, or when an agent finishes.'**
  String get sysopActAutomationsNone;

  /// Footer of the Automations group: the swipe actions.
  ///
  /// In en, this message translates to:
  /// **'Swipe a row to pause, resume or end it.'**
  String get sysopActAutomationsFoot;

  /// An automation's kind, first on its second line.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, trigger{Trigger} other{Schedule}}'**
  String sysopActKind(String kind);

  /// When an active automation runs next; age is short (2h, 5m).
  ///
  /// In en, this message translates to:
  /// **'next in {age}'**
  String sysopActNext(String age);

  /// How many times an automation ran.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =0{not run yet} =1{ran once} other{ran {n} times}}'**
  String sysopActRuns(int n);

  /// A paused automation's state, on its second line.
  ///
  /// In en, this message translates to:
  /// **'paused'**
  String get sysopActPaused;

  /// An ended automation's state, on its second line.
  ///
  /// In en, this message translates to:
  /// **'ended'**
  String get sysopActEnded;

  /// Swipe action and sheet action: keep the automation, but do not run it.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get sysopActPause;

  /// Swipe action and sheet action: run a paused automation again.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get sysopActResume;

  /// Swipe action and sheet action: end an automation for good (destructive, confirmed).
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get sysopActEnd;

  /// Confirm before ending an automation.
  ///
  /// In en, this message translates to:
  /// **'End this automation?'**
  String get sysopActEndTitle;

  /// Body of the end confirm; what is the automation's description.
  ///
  /// In en, this message translates to:
  /// **'“{what}” stops for good. To stop it for a while, pause it instead.'**
  String sysopActEndBody(String what);

  /// Snack bar after an automation was paused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get sysopActPausedDone;

  /// Snack bar after an automation was resumed.
  ///
  /// In en, this message translates to:
  /// **'Resumed'**
  String get sysopActResumedDone;

  /// Snack bar after an automation was ended.
  ///
  /// In en, this message translates to:
  /// **'Ended'**
  String get sysopActEndedDone;

  /// Section head in the sysop's Activity: the notes it keeps. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'NOTES'**
  String get sysopActNotesHead;

  /// Under the Notes head when there are none.
  ///
  /// In en, this message translates to:
  /// **'No notes. The sysop keeps here what it should remember across conversations.'**
  String get sysopActNotesNone;

  /// Footer of the Notes group.
  ///
  /// In en, this message translates to:
  /// **'What the sysop keeps across conversations; New conversation keeps them.'**
  String get sysopActNotesFoot;

  /// Swipe action and sheet action: delete a note (destructive, confirmed).
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get sysopActDelete;

  /// Confirm before deleting a note.
  ///
  /// In en, this message translates to:
  /// **'Delete the note {name}?'**
  String sysopActDeleteTitle(String name);

  /// Body of the note delete confirm.
  ///
  /// In en, this message translates to:
  /// **'The sysop forgets it, in this conversation and the next ones.'**
  String get sysopActDeleteBody;

  /// Snack bar after a note was deleted.
  ///
  /// In en, this message translates to:
  /// **'Forgot {name}'**
  String sysopActDeleted(String name);

  /// Section head in the sysop's Activity: what it did by itself. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'EVENTS'**
  String get sysopActEventsHead;

  /// Under the Events head when there are none.
  ///
  /// In en, this message translates to:
  /// **'Nothing yet. When the sysop writes the context of a repository, names a tab, runs an automation or notifies you, it shows here.'**
  String get sysopActEventsNone;

  /// Under the Events head when the chosen repository has no events.
  ///
  /// In en, this message translates to:
  /// **'Nothing in {repo}.'**
  String sysopActEventsNoneIn(String repo);

  /// The first filter chip above the events: every repository.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get sysopActAllRepos;

  /// Screen-reader label of the repository filter above the events.
  ///
  /// In en, this message translates to:
  /// **'Show events of'**
  String get sysopActFilterLabel;

  /// An event: the sysop named a tab by itself.
  ///
  /// In en, this message translates to:
  /// **'Renamed a tab'**
  String get sysopActRenamed;

  /// An event: the sysop wrote (or is writing, or failed) a repository's context.
  ///
  /// In en, this message translates to:
  /// **'{phase, select, started{Writing the context of {repo}…} failed{Could not write the context of {repo}} other{Wrote the context of {repo}}}'**
  String sysopActContext(String phase, String repo);

  /// Stands for a repository an event does not name.
  ///
  /// In en, this message translates to:
  /// **'a repository'**
  String get sysopActARepo;

  /// An event: an automation ran, was skipped or ended.
  ///
  /// In en, this message translates to:
  /// **'{phase, select, skipped{Skipped a run} ended{An automation ended} other{Ran an automation}}'**
  String sysopActAutomation(String phase);

  /// An event's second line: the sysop notified you.
  ///
  /// In en, this message translates to:
  /// **'{level, select, urgent{Urgent notification} warn{Warning} other{Notification}}'**
  String sysopActNotify(String level);

  /// An event of a kind this app does not know, without words of its own.
  ///
  /// In en, this message translates to:
  /// **'Something the sysop did'**
  String get sysopActOther;

  /// How long a context write took.
  ///
  /// In en, this message translates to:
  /// **'in {s} s'**
  String sysopActTook(int s);

  /// Screen-reader hint of an event about an agent: a tap opens its Lens.
  ///
  /// In en, this message translates to:
  /// **'Opens the agent'**
  String get sysopActOpenAgent;

  /// Settings' section about the sysop when the box serves its 1.14 settings. Upper case, mono.
  ///
  /// In en, this message translates to:
  /// **'SYSOP'**
  String get settingsSysopHead;

  /// A Settings row and its pushed list: the agent the sysop thinks with.
  ///
  /// In en, this message translates to:
  /// **'Brain'**
  String get sysopBrain;

  /// A Settings row and its pushed list: the model the sysop's brain uses.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get sysopModel;

  /// A Settings row and its pushed list: seconds the sysop waits, stoppable, before it acts alone.
  ///
  /// In en, this message translates to:
  /// **'Countdown before acting'**
  String get sysopCountdown;

  /// A Settings row and its pushed list: whether the sysop sums up each tab.
  ///
  /// In en, this message translates to:
  /// **'Summaries'**
  String get sysopSummaries;

  /// The first choice of the sysop's lists: the box decides.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get sysopAutomatic;

  /// The sysop's brain when it is a command template set on the box.
  ///
  /// In en, this message translates to:
  /// **'Custom command'**
  String get sysopBrainCustom;

  /// The sysop's brain when it is the box's local model.
  ///
  /// In en, this message translates to:
  /// **'Local model'**
  String get sysopBrainLocal;

  /// Under Automatic in the brain list.
  ///
  /// In en, this message translates to:
  /// **'The box picks an installed agent'**
  String get sysopBrainAutoDetail;

  /// Under Custom command in the brain list: shown, not chosen here.
  ///
  /// In en, this message translates to:
  /// **'Set on the box as a command; choose another to replace it'**
  String get sysopBrainCustomDetail;

  /// Under the brain list.
  ///
  /// In en, this message translates to:
  /// **'The agent the sysop thinks with. Kept on the box, for every device; it applies from the sysop\'s next goal.'**
  String get sysopBrainFoot;

  /// Under the model list.
  ///
  /// In en, this message translates to:
  /// **'The model its brain uses; Automatic lets the brain choose. It applies from the sysop\'s next goal.'**
  String get sysopModelFoot;

  /// Under the countdown list.
  ///
  /// In en, this message translates to:
  /// **'Before an action it takes alone, the sysop counts down, and you can stop it. Actions it asks you about wait for you.'**
  String get sysopCountdownFoot;

  /// Under the summaries list.
  ///
  /// In en, this message translates to:
  /// **'The short line under each agent on Home, written by the sysop.'**
  String get sysopSummariesFoot;

  /// A countdown of 0 seconds.
  ///
  /// In en, this message translates to:
  /// **'At once'**
  String get sysopCountdownNone;

  /// A countdown in seconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s'**
  String sysopCountdownSeconds(String seconds);

  /// Under At once in the countdown list.
  ///
  /// In en, this message translates to:
  /// **'It acts as soon as it decides, with no time to stop it'**
  String get sysopCountdown0;

  /// Under 2 s in the countdown list.
  ///
  /// In en, this message translates to:
  /// **'A glance, to catch a slip'**
  String get sysopCountdown2;

  /// Under 4 s in the countdown list.
  ///
  /// In en, this message translates to:
  /// **'Time to read what it will do'**
  String get sysopCountdown4;

  /// Under 8 s in the countdown list.
  ///
  /// In en, this message translates to:
  /// **'Time to read it and stop it'**
  String get sysopCountdown8;

  /// Under 15 s in the countdown list.
  ///
  /// In en, this message translates to:
  /// **'Time to think it over'**
  String get sysopCountdown15;

  /// Under a countdown the list does not offer, which the box holds.
  ///
  /// In en, this message translates to:
  /// **'Set on the box'**
  String get sysopCountdownOnBox;

  /// A summaries choice: on.
  ///
  /// In en, this message translates to:
  /// **'Always'**
  String get sysopSummariesAlways;

  /// A summaries choice: off.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get sysopSummariesNever;

  /// Under Automatic in the summaries list.
  ///
  /// In en, this message translates to:
  /// **'While a phone watches the box'**
  String get sysopSummariesAutoDetail;

  /// Under Always in the summaries list.
  ///
  /// In en, this message translates to:
  /// **'Even when no one watches; uses more of the brain'**
  String get sysopSummariesAlwaysDetail;

  /// Under Never in the summaries list.
  ///
  /// In en, this message translates to:
  /// **'Cards show the agent\'s own title'**
  String get sysopSummariesNeverDetail;

  /// A Settings switch.
  ///
  /// In en, this message translates to:
  /// **'Name sessions automatically'**
  String get sysopAutoname;

  /// Under the auto-name switch.
  ///
  /// In en, this message translates to:
  /// **'The sysop gives each new session a short name from what it does.'**
  String get sysopAutonameFoot;

  /// A Settings switch.
  ///
  /// In en, this message translates to:
  /// **'Write repo context automatically'**
  String get sysopAutocontext;

  /// Under the auto-context switch.
  ///
  /// In en, this message translates to:
  /// **'The sysop keeps each repository\'s context up to date as agents work in it.'**
  String get sysopAutocontextFoot;

  /// Under the sysop's lists in Settings.
  ///
  /// In en, this message translates to:
  /// **'Kept on the box, for every device.'**
  String get sysopSettingsFoot;

  /// Under the sysop's settings when this phone cannot change them.
  ///
  /// In en, this message translates to:
  /// **'Changed on the box; this phone shows them.'**
  String get sysopSettingsWhere;

  /// A sysop list with nothing in it.
  ///
  /// In en, this message translates to:
  /// **'The box offers no choices.'**
  String get sysopSettingsNone;

  /// Repository context viewer: the screen's title; the repository's name follows it.
  ///
  /// In en, this message translates to:
  /// **'Context'**
  String get repoContextTitle;

  /// Repository context viewer, under the title: how long ago the sysop wrote the context.
  ///
  /// In en, this message translates to:
  /// **'Written {age} ago'**
  String repoContextWritten(String age);

  /// Repository context viewer, under the title: the context was written less than a minute ago.
  ///
  /// In en, this message translates to:
  /// **'Written just now'**
  String get repoContextWrittenNow;

  /// Repository context viewer, under the title after 'Written … ago': the commit it was written from.
  ///
  /// In en, this message translates to:
  /// **'from {commit}'**
  String repoContextFrom(String commit);

  /// Repository context viewer, under the title: what the context is.
  ///
  /// In en, this message translates to:
  /// **'New agents here start with this orientation, written by the sysop.'**
  String get repoContextAbout;

  /// Repository context viewer: the context is longer than the box sends.
  ///
  /// In en, this message translates to:
  /// **'Only its first 256 KB is shown.'**
  String get repoContextCut;

  /// Repository context viewer: the sysop has written none for this repository.
  ///
  /// In en, this message translates to:
  /// **'No context yet'**
  String get repoContextNoneTitle;

  /// Repository context viewer: what to do when there is none.
  ///
  /// In en, this message translates to:
  /// **'The sysop writes one when an agent starts here. Write it now and every agent that starts later reads it first.'**
  String get repoContextNoneBody;

  /// Repository context viewer: the empty state while the first context is being written.
  ///
  /// In en, this message translates to:
  /// **'The sysop is writing the first one; it shows here when it is ready.'**
  String get repoContextFirstWriting;

  /// Repository context viewer: the card when the sysop could not write the context; its error follows.
  ///
  /// In en, this message translates to:
  /// **'The last write failed'**
  String get repoContextFailedTitle;

  /// Repository context viewer: the read failed.
  ///
  /// In en, this message translates to:
  /// **'Could not read the context'**
  String get repoContextLoadFailed;

  /// Repository context viewer: the box lacks the capability.
  ///
  /// In en, this message translates to:
  /// **'This box does not show repository context yet: update it.'**
  String get repoContextUnsupported;

  /// Repository context viewer: retry a failed read.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get repoContextRetry;

  /// Repository context viewer: the bottom button that asks the sysop to write the context again.
  ///
  /// In en, this message translates to:
  /// **'Rewrite'**
  String get repoContextRewrite;

  /// Repository context viewer: the bottom button when there is no context yet.
  ///
  /// In en, this message translates to:
  /// **'Write the context'**
  String get repoContextWrite;

  /// Repository context viewer: the confirm before a rewrite.
  ///
  /// In en, this message translates to:
  /// **'Rewrite the context of {name}?'**
  String repoContextConfirmTitle(String name);

  /// Repository context viewer: the confirm's body.
  ///
  /// In en, this message translates to:
  /// **'The sysop reads the repository again and writes a new orientation. It takes a minute or two; agents that start after it read the new one, running ones keep theirs.'**
  String get repoContextConfirmBody;

  /// Repository context viewer: the confirm's button.
  ///
  /// In en, this message translates to:
  /// **'Rewrite'**
  String get repoContextConfirm;

  /// Repository context viewer: the progress row while the sysop writes it.
  ///
  /// In en, this message translates to:
  /// **'The sysop is writing it… {elapsed}'**
  String repoContextWriting(String elapsed);

  /// Repository context viewer: what a screen reader says of the progress row.
  ///
  /// In en, this message translates to:
  /// **'The sysop is writing the context'**
  String get repoContextWritingSpoken;

  /// Repository context viewer: said when the new context is ready.
  ///
  /// In en, this message translates to:
  /// **'Context rewritten'**
  String get repoContextDone;

  /// Repository context viewer: said when the rewrite failed.
  ///
  /// In en, this message translates to:
  /// **'The sysop could not write it'**
  String get repoContextFailed;

  /// Repository context viewer: said when the rewrite takes longer than the app waits.
  ///
  /// In en, this message translates to:
  /// **'Still writing: pull down later to see the new one'**
  String get repoContextSlow;

  /// Repo sheet: the Repository context row's value when the sysop has written none.
  ///
  /// In en, this message translates to:
  /// **'none'**
  String get repoContextNone;

  /// Screen reader announcement when an agent has gone quiet while working (possibly stuck).
  ///
  /// In en, this message translates to:
  /// **'{name} may be stuck'**
  String a11yAgentStuck(String name);

  /// The foot of a sysop goal that ended without its final answer (a warning, not an error).
  ///
  /// In en, this message translates to:
  /// **'Didn\'t finish'**
  String get goalFootIncomplete;

  /// Why a goal failed, in a few words, when the sysop is out of quota and the box said until when.
  ///
  /// In en, this message translates to:
  /// **'out of quota until {time}'**
  String goalFailedQuotaUntil(String time);

  /// Why a goal failed, in a sentence, when the sysop is out of quota until a time.
  ///
  /// In en, this message translates to:
  /// **'The sysop is out of quota until {time}.'**
  String goalFailedWhyQuotaUntil(String time);

  /// After a failure of the sysop that has passed: when a later goal worked again.
  ///
  /// In en, this message translates to:
  /// **'{code, select, brainQuota{quota back {time}} brainLogin{signed in again {time}} other{working again {time}}}'**
  String goalFailedBack(String code, String time);

  /// The head of the sheet a tap on a goal that did not finish opens.
  ///
  /// In en, this message translates to:
  /// **'This goal didn\'t finish'**
  String get goalIncompleteTitle;

  /// Sends a goal that did not finish again, with the same words.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get goalTryAgain;

  /// How many runs of a schedule.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 run} other{{count} runs}}'**
  String runsCount(int count);

  /// A schedule's runs by number, as a range (runs 1–5, runs 2–3, 5).
  ///
  /// In en, this message translates to:
  /// **'runs {range}'**
  String runsNumbers(String range);

  /// A schedule's row whose runs said different things: how many.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change} other{{count} changes}}'**
  String rowChanges(int count);

  /// A schedule's run that goes now, on its row.
  ///
  /// In en, this message translates to:
  /// **'working…'**
  String get runWorking;

  /// A schedule's run waiting its turn, on its row.
  ///
  /// In en, this message translates to:
  /// **'queued'**
  String get runQueued;

  /// A schedule's run that failed for a reason of the box, under its row.
  ///
  /// In en, this message translates to:
  /// **'failed: {why}'**
  String rowFailedLine(String why);

  /// Under a schedule's row: older news it holds, which its sheet shows.
  ///
  /// In en, this message translates to:
  /// **'+{count} earlier'**
  String rowEarlierNews(int count);

  /// Stops the schedule's run that goes now; the schedule goes on.
  ///
  /// In en, this message translates to:
  /// **'Stop this run'**
  String get rowStopRun;

  /// Under Stop this run, in a schedule's sheet.
  ///
  /// In en, this message translates to:
  /// **'The schedule keeps its next runs'**
  String get rowStopRunLine;

  /// After Stop this run: the box took it.
  ///
  /// In en, this message translates to:
  /// **'Run stopped'**
  String get rowStopped;

  /// Quiet schedules sharing one line, counted when there are many.
  ///
  /// In en, this message translates to:
  /// **'{count} schedules'**
  String sharedSchedules(int count);

  /// The head of the sheet a shared line of quiet schedules opens.
  ///
  /// In en, this message translates to:
  /// **'Quiet schedules'**
  String get sharedSheetTitle;

  /// The newest line of the conversation while the sysop's service is down.
  ///
  /// In en, this message translates to:
  /// **'Sysop stopped · restarting…'**
  String get sysopDownTitle;

  /// Under Sysop stopped · restarting…
  ///
  /// In en, this message translates to:
  /// **'It starts again by itself. Your conversation stays here.'**
  String get sysopDownBody;

  /// Who paused a schedule, on its row in Activity.
  ///
  /// In en, this message translates to:
  /// **'{who, select, user{paused by you} sysop{paused by the sysop} phone{paused from the phone} brain{paused: the sysop is out of quota} other{paused}}'**
  String sysopActPausedBy(String who);

  /// A schedule with a run limit, on its row.
  ///
  /// In en, this message translates to:
  /// **'run {run} of {max}'**
  String sysopActRunOf(int run, int max);

  /// How many runs of a schedule failed for a reason of the box.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 failed} other{{count} failed}}'**
  String sysopActFailedRuns(int count);

  /// A disclosure in a schedule's sheet that shows the sysop's own prompt for each run.
  ///
  /// In en, this message translates to:
  /// **'Instructions'**
  String get sysopActInstructions;

  /// In the snack bar after ending a schedule: brings it back as it was.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get sysopActUndo;

  /// After Undo: the schedule is back.
  ///
  /// In en, this message translates to:
  /// **'Restored'**
  String get sysopActRestored;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en', 'pt'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'pt':
      return AppLocalizationsPt();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
