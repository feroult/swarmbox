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
  String get demoBadge => 'Demo';

  @override
  String get back => 'Back';

  @override
  String get sessionsTitle => 'Sessions';

  @override
  String get activityTitle => 'Activity';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get sysopAllowAsk => 'allow?';

  @override
  String get activityButton => 'Activity';

  @override
  String railLabel(int count, int busy) {
    return 'AGENTS · $count · $busy busy';
  }

  @override
  String get railAll => 'all';

  @override
  String agentStatus(String status) {
    String _temp0 = intl.Intl.selectLogic(status, {
      'working': 'working',
      'blocked': 'blocked',
      'done': 'done',
      'idle': 'idle',
      'error': 'error',
      'other': 'unknown',
    });
    return '$_temp0';
  }

  @override
  String agentWorkingProgress(int progress) {
    return 'working $progress%';
  }

  @override
  String goalOrigin(String origin) {
    String _temp0 = intl.Intl.selectLogic(origin, {
      'voice': 'voice',
      'typed': 'typed',
      'studio': 'Studio',
      'cockpit': 'cockpit',
      'cli': 'command line',
      'agent': 'an agent',
      'schedule': 'schedule',
      'trigger': 'trigger',
      'other': 'elsewhere',
    });
    return '$_temp0';
  }

  @override
  String goalMeta(String origin, String target, String time) {
    return '$origin · $target · $time';
  }

  @override
  String goalMetaNoTarget(String origin, String time) {
    return '$origin · $time';
  }

  @override
  String get turnSysop => 'Sysop';

  @override
  String timerRunNumber(int run) {
    return 'run $run';
  }

  @override
  String get timerRunNothingNew => 'nothing new';

  @override
  String quietRuns(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count runs, nothing new',
      one: '1 run, nothing new',
    );
    return '$_temp0';
  }

  @override
  String quietRunsLast(String time) {
    return 'last $time';
  }

  @override
  String get quietRunsShow => 'show the runs';

  @override
  String get timerRunOpen => 'see what it was asked';

  @override
  String get timerRunPrompt => 'What it was asked';

  @override
  String get timerRunLate => 'late';

  @override
  String get goalFootQueued => 'Queued · after the current run';

  @override
  String get goalFootStopped => 'Stopped by you';

  @override
  String goalFootFailed(String reason) {
    return 'Failed · $reason';
  }

  @override
  String goalFailedShort(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'lost': 'the sysop restarted',
      'queueFull': 'the queue was full',
      'serviceStopped': 'the sysop was stopped',
      'diskFull': 'the box\'s disk is full',
      'internal': 'an error inside the sysop',
      'brainLogin': 'not logged in',
      'brainQuota': 'out of quota',
      'brainOverloaded': 'overloaded',
      'brainTimeout': 'out of time',
      'brainExit': 'stopped unexpectedly',
      'brainError': 'stopped with an error',
      'incomplete': 'didn\'t finish',
      'other': 'see why',
    });
    return '$_temp0';
  }

  @override
  String goalFailedWhy(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'lost': 'The sysop restarted while this goal was running, so it was lost.',
      'queueFull': 'Too many goals were waiting, so this one was dropped.',
      'serviceStopped': 'The sysop service was stopped.',
      'diskFull': 'The box\'s disk is full. Free some space first.',
      'internal': 'The sysop hit an internal error. The details are in its log.',
      'brainLogin': 'The sysop is not logged in. Log in to its agent on the box.',
      'brainQuota': 'The sysop is out of quota.',
      'brainOverloaded': 'The sysop is overloaded. Try again in a few minutes.',
      'brainTimeout': 'The sysop ran out of time and stopped.',
      'brainExit': 'The sysop stopped unexpectedly.',
      'brainError': 'The sysop stopped with an error.',
      'incomplete': 'The sysop didn\'t finish: it ended without its answer.',
      'other': 'The sysop could not finish it.',
    });
    return '$_temp0';
  }

  @override
  String get goalFailedTitle => 'This goal failed';

  @override
  String get goalFailedOpen => 'see why';

  @override
  String get goalSendAgain => 'Send again';

  @override
  String get goalSendAgainLine => 'The sysop gets the same words, as a new goal';

  @override
  String get goalSentAgain => 'Sent again';

  @override
  String get goalYourWords => 'What you asked';

  @override
  String heldAllowIn(String agent) {
    return 'Allow in $agent?';
  }

  @override
  String get heldAllowOnBox => 'Allow on the box?';

  @override
  String heldCountdownIn(String agent) {
    return '$agent: runs when the time is up';
  }

  @override
  String get heldCountdownOnBox => 'Runs on the box when the time is up';

  @override
  String risk(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'low': 'low risk',
      'medium': 'medium risk',
      'high': 'high risk',
      'other': 'risk',
    });
    return '$_temp0';
  }

  @override
  String get allow => 'Allow';

  @override
  String get runNow => 'Run now';

  @override
  String get cancel => 'Cancel';

  @override
  String get holdToAllow => 'Hold to allow';

  @override
  String get failureExpired => 'It ended before your answer';

  @override
  String get failureGone => 'It was already decided';

  @override
  String get failureRefused => 'The box refused it';

  @override
  String get dockSteer => 'Steer…';

  @override
  String get dockTell => 'Tell the sysop…';

  @override
  String get stop => 'Stop';

  @override
  String get speak => 'Speak';

  @override
  String get pointAt => 'Point at';

  @override
  String get open => 'Open';

  @override
  String get feedEmpty => 'Nothing yet. Tell the sysop what you want done.';

  @override
  String get feedNoSysop => 'This box has no sysop: install it in the box with swarmbox-addon install sysop.';

  @override
  String get readOnlyBadge => 'Read-only';

  @override
  String get failureReadOnly => 'This view only reads the box: decide in the Studio';

  @override
  String lensKind(String kind, int index) {
    return '$kind · tab $index';
  }

  @override
  String lensState(String status) {
    String _temp0 = intl.Intl.selectLogic(status, {
      'starting': 'Starting',
      'stuck': 'Stuck?',
      'working': 'Working',
      'blocked': 'Blocked',
      'done': 'Done',
      'idle': 'Idle',
      'error': 'Error',
      'other': 'Unknown',
    });
    return '$_temp0';
  }

  @override
  String lensProgressElapsed(int progress, String elapsed) {
    return '$progress% · $elapsed';
  }

  @override
  String durationSeconds(int s) {
    return '${s}s';
  }

  @override
  String durationMinutes(int m, int s) {
    return '${m}m ${s}s';
  }

  @override
  String durationHours(int h, int m) {
    return '${h}h ${m}m';
  }

  @override
  String branchToBase(String branch, String base) {
    return '$branch → $base';
  }

  @override
  String contextState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'ready': 'context',
      'preparing': 'preparing context…',
      'off': 'context off',
      'other': 'no context',
    });
    return '$_temp0';
  }

  @override
  String askAbout(String agent) {
    return 'Ask about $agent…';
  }

  @override
  String get tabClosed => 'This tab is closed.';

  @override
  String sessionsBusy(int busy) {
    return '$busy busy';
  }

  @override
  String filter(String which) {
    String _temp0 = intl.Intl.selectLogic(which, {'agents': 'Agents', 'shells': 'Shells', 'other': 'All'});
    return '$_temp0';
  }

  @override
  String get newAgent => 'New agent';

  @override
  String get groupShells => 'SHELLS';

  @override
  String get groupParked => 'PARKED';

  @override
  String age(String unit, int n) {
    String _temp0 = intl.Intl.selectLogic(unit, {'now': 'now', 'm': '${n}m', 'h': '${n}h', 'other': '${n}d'});
    return '$_temp0';
  }

  @override
  String repoContext(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {'writing': 'writing', 'stuck': 'no answer', 'other': 'failed'});
    return '$_temp0';
  }

  @override
  String rowContext(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'none': 'no context',
      'off': 'context off',
      'preparing': 'preparing…',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String tabIndex(int index) {
    return 'tab $index';
  }

  @override
  String worktreeWaits(String branch, String base, int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count commits', one: '1 commit');
    return '$branch → $base · $_temp0';
  }

  @override
  String get merge => 'merge';

  @override
  String get wake => 'wake';

  @override
  String parkedPlace(String place, String continues) {
    String _temp0 = intl.Intl.selectLogic(continues, {'yes': 'continues', 'other': 'fresh'});
    return '$place · $_temp0';
  }

  @override
  String get notYet => 'Not in this version yet';

  @override
  String get sessionsEmpty => 'No tabs yet.';

  @override
  String get connectWithCode => 'Connect to a box';

  @override
  String get connectAddress => 'Box address';

  @override
  String get connectAddressHint => 'devbox.example.com';

  @override
  String get connectDeviceName => 'This phone\'s name';

  @override
  String get connectPair => 'Pair';

  @override
  String get connectPairing => 'Pairing…';

  @override
  String get connectCancel => 'Cancel';

  @override
  String connectPairedOn(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'paired $dateString';
  }

  @override
  String get connectRevoked => 'unpaired by the box';

  @override
  String get connectCurrent => 'linked';

  @override
  String get pairBadAddress => 'That is not an address. Type the box\'s host name, or its IP and port.';

  @override
  String get pairBoxTooOld => 'This box still asks for a pairing code. Update it, then pair again.';

  @override
  String get pairUnreachable => 'Nothing answered at that address. Is the box on, and this phone on its network?';

  @override
  String get pairNotABox => 'That is not a box ready to pair. Check the address, and update the box.';

  @override
  String get pairBusy => 'Too many tries. Wait a minute, then try again.';

  @override
  String get pairRefused => 'The box refused to pair this phone.';

  @override
  String pairFull(String detail) {
    return 'The box keeps no more phones. Unpair one you no longer use with swarmbox mobile revoke on the box, then pair again. The box said: “$detail”';
  }

  @override
  String devicePhone(String platform) {
    return '$platform phone';
  }

  @override
  String get deviceBrowser => 'Browser';

  @override
  String get deviceComputer => 'Computer';

  @override
  String reachingBox(String name) {
    return 'Reaching $name…';
  }

  @override
  String get linkReconnecting => 'reconnecting';

  @override
  String linkOfflineSince(DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return 'Offline since $timeString';
  }

  @override
  String get linkNeedsLogin => 'sign-in needed';

  @override
  String get linkIncompatible => 'update needed';

  @override
  String get connectionTitle => 'Connection';

  @override
  String get connectionLive => 'Live';

  @override
  String get connectionConnecting => 'Connecting';

  @override
  String get connectionReconnecting => 'Reconnecting';

  @override
  String get connectionNeedsLogin => 'Sign-in needed';

  @override
  String get connectionIncompatible => 'Not compatible';

  @override
  String connectionLiveLine(String box) {
    return 'Following $box live.';
  }

  @override
  String connectionReconnectingLine(String box, int seconds) {
    return 'The screens show what $box said last. Trying again in $seconds s.';
  }

  @override
  String connectionConnectingLine(String box) {
    return 'Reaching $box…';
  }

  @override
  String connectionNeedsLoginLine(String box) {
    return 'Something in front of $box asks for a sign-in (Cloudflare Access?). Open the box\'s address in a browser, sign in, then try again.';
  }

  @override
  String connectionIncompatibleLine(String box) {
    return '$box and this app do not speak the same version. Update the app, or the box.';
  }

  @override
  String get connectionDemoLine => 'The demo box lives in the app: nothing goes over the network.';

  @override
  String get connectionStudioLine => 'Read through the Web Studio, read-only.';

  @override
  String get connectionBox => 'Box';

  @override
  String get connectionAddress => 'Address';

  @override
  String get connectionDevice => 'This phone';

  @override
  String get connectionApi => 'API';

  @override
  String get connectionBoxVersion => 'Box version';

  @override
  String get connectionJournal => 'Journal';

  @override
  String get connectionLastLive => 'Last live';

  @override
  String connectionLastLiveAt(DateTime date, DateTime time) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMd(localeName);
    final String dateString = dateDateFormat.format(date);
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return '$dateString, $timeString';
  }

  @override
  String get connectionProblem => 'Last problem';

  @override
  String get connectionOpen => 'Connection';

  @override
  String get settingsConnection => 'Connection';

  @override
  String get connectionSignIn => 'Sign in';

  @override
  String connectionSignInLine(String box) {
    return '$box is behind your Cloudflare sign-in. Sign in with the e-mail code, as for the Studio.';
  }

  @override
  String get pairSignInUnfinished =>
      'The Cloudflare sign-in did not finish. Try again, and enter the code from the e-mail.';

  @override
  String get dockSend => 'Send';

  @override
  String get sending => 'Sending…';

  @override
  String unable(String why) {
    String _temp0 = intl.Intl.selectLogic(why, {
      'readOnly': 'This view only reads the box',
      'connecting': 'Reaching the box…',
      'offline': 'Offline: nothing can be sent until the box is back',
      'signIn': 'Sign in to send anything',
      'update': 'Update the app to send anything',
      'noVoice': 'This box has no voice service',
      'other': 'Nothing can be sent now',
    });
    return '$_temp0';
  }

  @override
  String commandFailure(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'expired': 'It ended before your answer',
      'gone': 'It was already decided',
      'readOnly': 'This view only reads the box: decide in the Studio',
      'stepUpNeeded': 'The box wants your confirmation for this',
      'sysopDown': 'The sysop is not running',
      'busy': 'The tab is busy: try again in a moment',
      'dialogOpen': 'A dialog is open in that tab: answer it first',
      'voiceUnavailable': 'This box has no voice service',
      'duplicate': 'The box already had this',
      'clock': 'This phone\'s clock is off from the box\'s: check its time',
      'badSignature': 'The box does not recognise this phone: pair it again',
      'unreachable': 'The box could not be reached: nothing was sent',
      'unanswered': 'The box did not answer in time: it may have done it. Check before you send it again',
      'signIn': 'Sign in again to send anything',
      'noTab': 'That tab is closed',
      'other': 'The box refused it',
    });
    return '$_temp0';
  }

  @override
  String get stepUpCancelled => 'Not sent: you did not confirm it';

  @override
  String get stepUpTitle => 'Confirm exactly this';

  @override
  String get stepUpWhy => 'This device has no Face ID or fingerprint: your confirmation is the check.';

  @override
  String get stepUpConfirm => 'Confirm';

  @override
  String stepUpAllow(String action, String agent) {
    return 'Allow $action in $agent?';
  }

  @override
  String stepUpAllowOnBox(String action) {
    return 'Allow $action on the box?';
  }

  @override
  String stepUpSend(String keys, String agent) {
    return 'Send $keys to $agent\'s dialog?';
  }

  @override
  String get answerInWords => 'Or answer in your words…';

  @override
  String get questionAnswered => 'Answered';

  @override
  String get summaryStale => 'the tab has moved on since';

  @override
  String get summaryHeader => 'WHAT\'S HAPPENING';

  @override
  String get summaryNone => 'No summary yet.';

  @override
  String get summaryRefresh => 'Refresh the summary';

  @override
  String get summaryAsked => 'Asked: the summary comes in a moment';

  @override
  String summaryMeta(String age, String cause) {
    return 'sysop · $age · $cause';
  }

  @override
  String summaryCause(String cause) {
    String _temp0 = intl.Intl.selectLogic(cause, {
      'turn': 'turn ended',
      'done': 'done',
      'blocked': 'blocked',
      'cwd': 'new folder',
      'asked': 'you asked',
      'catchup': 'while you were away',
      'other': 'update',
    });
    return '$_temp0';
  }

  @override
  String ageSeconds(int s) {
    return '${s}s';
  }

  @override
  String ageMinutes(int m) {
    return '${m}m';
  }

  @override
  String ageHours(int h) {
    return '${h}h';
  }

  @override
  String summaryNote(String attention, String agent, String text) {
    String _temp0 = intl.Intl.selectLogic(attention, {
      'waiting': '$agent waits: $text',
      'failed': '$agent failed: $text',
      'review': '$agent finished: $text',
      'other': '$agent: $text',
    });
    return '$_temp0';
  }

  @override
  String get screenHeader => 'SCREEN';

  @override
  String get screenRedacted => 'redacted';

  @override
  String get screenLoading => 'Reading the screen…';

  @override
  String get screenEmpty => 'Nothing on the screen.';

  @override
  String get screenFailed => 'The screen could not be read.';

  @override
  String blockedAsks(String agent) {
    return '$agent asks';
  }

  @override
  String get blockedHow => 'Its own dialog: your answer goes to the tab as your keys. The sysop never answers it.';

  @override
  String get blockedAnswerHint => 'Type an answer…';

  @override
  String get keyEnter => 'Enter';

  @override
  String get keyEsc => 'Esc';

  @override
  String get sentToTab => 'Sent to the tab';

  @override
  String get voiceListening => 'LISTENING';

  @override
  String get voiceDiscarding => 'RELEASE TO DISCARD';

  @override
  String get voiceHint => 'Tap Send when done';

  @override
  String voiceOutcome(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'sent': 'Sent to the sysop',
      'sentToAgent': 'Typed into the agent\'s terminal',
      'nothingHeard': 'Nothing heard: nothing was sent',
      'noListener': 'Nobody is listening: the sysop is not running',
      'busy': 'The sysop is busy: try again in a moment',
      'busDown': 'The box\'s bus is down: nothing was sent',
      'unavailable': 'This box has no voice service',
      'noDirect': 'This box can\'t write speech down for an agent: speak through the sysop',
      'tooShort': 'Too short: say a few words, then send',
      'discarded': 'Discarded',
      'denied': 'Microphone access is off for SwarmBox',
      'noMicrophone': 'No microphone on this device',
      'micError': 'The microphone could not start',
      'failed': 'The recording could not be sent',
      'other': 'Done',
    });
    return '$_temp0';
  }

  @override
  String get voiceDeniedHow =>
      'Allow it in the phone\'s Settings → SwarmBox → Microphone, or in the browser\'s site settings, then hold Speak again.';

  @override
  String voiceTime(int m, String s) {
    return '$m:$s';
  }

  @override
  String get connectTagline => 'Your sysop and its agents, in your pocket.';

  @override
  String get connectFineAccess => 'You sign in with your box\'s Cloudflare login. No code.';

  @override
  String get connectDeviceNameOther => 'This device\'s name';

  @override
  String get cubeLabel => 'SwarmBox: a swarm of pixels that makes the SwarmBox cube';

  @override
  String headSysop(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'off': 'sysop off',
      'idle': 'sysop idle',
      'queued': 'sysop queued',
      'working': 'sysop working',
      'approval': 'sysop waits',
      'countdown': 'sysop sending',
      'done': 'sysop done',
      'stopped': 'sysop stopped',
      'failed': 'sysop failed',
      'other': 'sysop',
    });
    return '$_temp0';
  }

  @override
  String get headNoSysop => 'no sysop';

  @override
  String activityNeedsYouCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count things need you',
      one: '1 thing needs you',
      zero: 'nothing needs you',
    );
    return 'Activity, $_temp0';
  }

  @override
  String get quickPoint => 'Point the sysop at it';

  @override
  String get quickUnpoint => 'Stop pointing at it';

  @override
  String get quickOpen => 'Open its Lens';

  @override
  String lensSysopHereToday(int count) {
    return 'THE SYSOP HERE · $count TODAY';
  }

  @override
  String get activityKind => 'what needs you, what happened today';

  @override
  String get activityNeedsYou => 'NEEDS YOU';

  @override
  String get activityToday => 'TODAY';

  @override
  String get activitySysop => 'THE SYSOP';

  @override
  String get activityEmpty => 'Nothing needs you, and nothing was asked of the sysop today.';

  @override
  String get activityEmptyHint => 'What you tell the sysop, and what it does, shows here.';

  @override
  String get activityNothingNeedsYou => 'Nothing needs you.';

  @override
  String activityAgentNeeds(String why, String agent) {
    String _temp0 = intl.Intl.selectLogic(why, {
      'blocked': '$agent is blocked',
      'waiting': '$agent waits for you',
      'failed': '$agent failed',
      'other': '$agent',
    });
    return '$_temp0';
  }

  @override
  String get activityDialogOpen => 'its own dialog is open';

  @override
  String goalState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'queued': 'queued',
      'running': 'running',
      'waiting': 'waits for you',
      'done': 'done',
      'failed': 'failed',
      'stopped': 'stopped',
      'other': 'unknown',
    });
    return '$_temp0';
  }

  @override
  String goalLine(String origin, String state) {
    return '$origin · $state';
  }

  @override
  String autonomyName(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'fullAuto': 'Full auto',
      'auto': 'Auto',
      'confirmRisky': 'Confirm risky',
      'confirmAll': 'Confirm all',
      'other': 'Unknown',
    });
    return '$_temp0';
  }

  @override
  String autonomyMeaning(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'fullAuto': 'Everything runs at once, and is logged.',
      'auto': 'Low risk runs at once, medium after a few seconds; high risk asks you.',
      'confirmRisky': 'Low risk runs after a few seconds; medium and high risk ask you.',
      'confirmAll': 'Everything asks you first.',
      'other': 'The box did not say.',
    });
    return '$_temp0';
  }

  @override
  String autonomyLine(String level) {
    return 'Autonomy: $level';
  }

  @override
  String get settingsBoxSection => 'THIS BOX';

  @override
  String get settingsAppearance => 'APPEARANCE';

  @override
  String get settingsSysopSection => 'SYSOP AUTONOMY';

  @override
  String get settingsDeviceSection => 'THIS DEVICE';

  @override
  String get settingsAboutSection => 'ABOUT';

  @override
  String get settingsName => 'Name';

  @override
  String get settingsAddress => 'Address';

  @override
  String get settingsInTheApp => 'in the app';

  @override
  String get settingsAutonomy => 'Autonomy';

  @override
  String get settingsAutonomyWhere => 'Changed on the box, in the Studio\'s sysop settings.';

  @override
  String get settingsNoSysop => 'This box has no sysop.';

  @override
  String get settingsDeviceId => 'Device';

  @override
  String get settingsPaired => 'Paired';

  @override
  String get settingsForget => 'Forget this box';

  @override
  String get settingsForgetLine =>
      'This device stops following the box. The box keeps it listed until you remove it there.';

  @override
  String get settingsForgetNotHere => 'The demo box lives in the app: there is nothing to forget.';

  @override
  String forgetTitle(String box) {
    return 'Forget $box?';
  }

  @override
  String forgetBody(String box) {
    return 'This device forgets its pairing with $box and returns to Connect. To come back, pair it again.';
  }

  @override
  String get forgetConfirm => 'Forget';

  @override
  String get settingsAppVersion => 'App';

  @override
  String get settingsApiVersion => 'Box API';

  @override
  String get settingsBoxVersion => 'Box';

  @override
  String get dockTellTarget => 'Tell it…';

  @override
  String get inboxTitle => 'Inbox';

  @override
  String get inboxNeedsYouTitle => 'Inbox · Needs you';

  @override
  String get inboxAllClear => 'All clear';

  @override
  String get inboxAllClearSub => 'No agents waiting and no pending approvals.';

  @override
  String newUpdatesCount(int count) {
    return '$count new';
  }

  @override
  String shellsAndParked(int shells, int parked) {
    return 'Shells ($shells) · Parked ($parked)';
  }

  @override
  String get newSessionTitle => 'New session';

  @override
  String get newShellTitle => 'New shell';

  @override
  String get newSessionFirstTask => 'First task';

  @override
  String get newSessionFirstTaskHint => 'e.g. write webhook retry tests…';

  @override
  String newSessionStartInPlace(String kind, String place) {
    return 'Start $kind in $place';
  }

  @override
  String newSessionOpenShellInPlace(String place) {
    return 'Open a shell in $place';
  }

  @override
  String get agentTerminalLabel => 'AGENT TERMINAL · live';

  @override
  String get basicShellPrompt => 'Run in shell (e.g. git status, ls)…';

  @override
  String get todayLabel => 'TODAY';

  @override
  String get whileYouWereAway => 'WHILE YOU WERE AWAY';

  @override
  String get voiceDiscard => 'Discard';

  @override
  String get voiceSendArrow => 'Send ↑';

  @override
  String get voiceRecordingVisible => 'Recording · screen stays visible';

  @override
  String get voiceTranscribing => 'Transcribing audio via Whisper…';

  @override
  String sysopChatSub(String box, int repos, int agents) {
    return '$box · $repos repos · $agents agents';
  }

  @override
  String get sysopCoordinateHint => 'Coordinate agents or worktrees…';

  @override
  String sysopMultiAgentSummary(int busy, int done) {
    return '$busy working · $done done';
  }

  @override
  String sysopNeedsAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items need you in Inbox.',
      one: '1 item needs you in Inbox.',
    );
    return '$_temp0';
  }

  @override
  String get shellLabel => 'shell';

  @override
  String timelinePill(String cause) {
    String _temp0 = intl.Intl.selectLogic(cause, {
      'turn': 'Turn ended',
      'done': 'Done',
      'blocked': 'Blocked',
      'cwd': 'New folder',
      'asked': 'You asked',
      'catchup': 'Catch-up',
      'other': 'Update',
    });
    return '$_temp0';
  }

  @override
  String timelineStepPill(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'running': 'Sysop · running',
      'failed': 'Sysop · failed',
      'other': 'Sysop',
    });
    return '$_temp0';
  }

  @override
  String get permissionInTerminal => 'Permission dialog in terminal';

  @override
  String get deny => 'Deny';

  @override
  String get moreKeys => 'More keys';

  @override
  String catchUpSince(int count, String time) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count updates since $time:',
      one: '1 update since $time:',
    );
    return '$_temp0';
  }

  @override
  String catchUpMeta(String time) {
    return '$time · catch-up';
  }

  @override
  String get yesterdayLabel => 'YESTERDAY';

  @override
  String get keyTab => 'Tab';

  @override
  String get keyCtrlC => 'Ctrl+C';

  @override
  String get keyLeft => 'Left';

  @override
  String get keyUp => 'Up';

  @override
  String get keyDown => 'Down';

  @override
  String get keyRight => 'Right';

  @override
  String terminalTypeAgent(String agent) {
    return 'Type to $agent…';
  }

  @override
  String operatorWatching(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Watching $count agents',
      one: 'Watching 1 agent',
    );
    return '$_temp0';
  }

  @override
  String get workspacesLabel => 'WORKSPACES';

  @override
  String get newConversationTooltip => 'New conversation';

  @override
  String get sysopResetTitle => 'New Sysop conversation?';

  @override
  String get sysopResetBody => 'Starts a fresh Sysop session. Running agents stay open.';

  @override
  String get sysopResetConfirm => 'New conversation';

  @override
  String get sysopResetDone => 'Started a new Sysop conversation';

  @override
  String get mergeConflictTitle => 'Merge conflict';

  @override
  String mergeConflictBody(String branch, String base) {
    return '$branch → $base has conflicts and was left clean.';
  }

  @override
  String get mergeConflictEscalate => 'Resolve with Sysop';

  @override
  String mergedInto(String branch, String base) {
    return 'Merged $branch into $base';
  }

  @override
  String wokeParked(String title) {
    return 'Woke $title';
  }

  @override
  String get voiceUndo => 'Undo';

  @override
  String get voiceRetry => 'Retry';

  @override
  String connectForgetBox(String box) {
    return 'Forget $box';
  }

  @override
  String get languageSection => 'LANGUAGE';

  @override
  String get languageTitle => 'Language';

  @override
  String get languageAppLanguage => 'App language';

  @override
  String get languageSystem => 'System';

  @override
  String languageSystemNamed(String language) {
    return 'System ($language)';
  }

  @override
  String get languageEnglish => 'English';

  @override
  String get languagePortuguese => 'Português (Brasil)';

  @override
  String languageNote(String picker) {
    String _temp0 = intl.Intl.selectLogic(picker, {
      'ios': 'Chosen in the iPhone\'s Settings, as for any app.',
      'android': 'Chosen in Android\'s App languages, as for any app.',
      'other': 'On this device only.',
    });
    return '$_temp0 The box\'s own languages are box settings, not this device\'s.';
  }

  @override
  String linkProblem(String kind, String detail, String boxApi, String minApp, String thisApp) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'boxSaid': 'The box answered $detail',
      'signInAgain': 'Cloudflare Access: sign in again ($detail)',
      'accessRequired': 'The box is behind Cloudflare Access: sign in',
      'accessRefused': 'Cloudflare Access refused the sign-in',
      'unexpected': 'Unexpected answer: $detail',
      'unreachable': 'Unreachable: $detail',
      'socketClosed': 'The connection closed',
      'noAnswer': 'No answer in time: $detail',
      'otherApi': 'The box speaks /m/v$boxApi, this app /m/v1',
      'appTooOld': 'The box asks for the app $minApp or newer; this is $thisApp',
      'other': '$detail',
    });
    return '$_temp0';
  }

  @override
  String mergeConflictGoal(String branch, String base) {
    return 'Resolve the merge conflict of $branch into $base';
  }

  @override
  String mergeConflictGoalFiles(String branch, String base, String files) {
    return 'Resolve the merge conflict of $branch into $base (conflicts: $files)';
  }

  @override
  String get newSessionShell => 'Shell';

  @override
  String get appearanceSystem => 'System';

  @override
  String get linkOpen => 'Open';

  @override
  String get linkOpenInAnotherApp => 'Open in another app';

  @override
  String get linkCopy => 'Copy';

  @override
  String get linkShare => 'Share';

  @override
  String get linkOpenInViewer => 'Open in viewer';

  @override
  String get linkCopyPath => 'Copy path';

  @override
  String get linkSharePath => 'Share path';

  @override
  String get linkTellSysop => 'Tell the sysop about this';

  @override
  String get linkTellSysopHint => 'What should the sysop do with it?';

  @override
  String get linkToldSysop => 'Sent to the sysop';

  @override
  String get linkCopied => 'Copied';

  @override
  String get linkOpenFailed => 'Could not open this link';

  @override
  String get closedTabWake => 'Wake';

  @override
  String get closedTabHome => 'Back to home';

  @override
  String get closedTabUnknown => 'A closed session';

  @override
  String get sysopConfigTitle => 'Sysop autonomy';

  @override
  String get sysopConfigNote =>
      'Kept on the box, for every device; the sysop follows it from its next goal. More autonomy asks for Face ID, a fingerprint or your confirmation first.';

  @override
  String sysopConfigRaiseTitle(String level) {
    return 'Change the sysop to $level?';
  }

  @override
  String get sysopConfigRaise => 'Change';

  @override
  String sysopConfigChange(String from, String to) {
    return 'Autonomy: $from → $to';
  }

  @override
  String homeSubAgents(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count agents', one: '1 agent');
    return '$_temp0';
  }

  @override
  String homeSubBusy(int count) {
    return '$count busy';
  }

  @override
  String homeSubShells(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count shells', one: '1 shell');
    return '$_temp0';
  }

  @override
  String get homeHeadHint => 'Opens the box';

  @override
  String get hubTitle => 'Box';

  @override
  String get hubOnTheBox => 'ON THE BOX';

  @override
  String get hubPreviews => 'Previews';

  @override
  String get hubUsage => 'Usage';

  @override
  String hubUsageToday(String amount) {
    return '$amount today';
  }

  @override
  String get hubFiles => 'Files';

  @override
  String get previewsTitle => 'Previews';

  @override
  String get previewsShared => 'SHARED';

  @override
  String get previewsDetected => 'DETECTED, NOT SHARED';

  @override
  String get previewsDetectedNote =>
      'Servers listening in a repository of the box. Share one from the box to open it here.';

  @override
  String previewsState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'up': 'Up',
      'listening': 'Listening',
      'down': 'Down',
      'other': 'Unknown',
    });
    return '$_temp0';
  }

  @override
  String previewsLatency(int ms) {
    return '$ms ms';
  }

  @override
  String get previewsWorktree => 'worktree';

  @override
  String previewsRowLabel(String name, int port, String state) {
    return '$name, port $port, $state';
  }

  @override
  String get previewsOpen => 'Open';

  @override
  String get previewsOpenInAnotherApp => 'Open in another app';

  @override
  String get previewsCopyLink => 'Copy link';

  @override
  String get previewsCopy => 'Copy';

  @override
  String get previewsShare => 'Share';

  @override
  String get previewsCopyCommand => 'Copy command';

  @override
  String get previewsCopied => 'Copied';

  @override
  String get previewsOpenFailed => 'Could not open this preview';

  @override
  String get previewsDownLine => 'Nothing answers on this port now. Start its server in the box again.';

  @override
  String get previewsDetectedLine => 'Not shared yet: run this in the box to open it here and through the tunnel.';

  @override
  String get previewsEmptyTitle => 'No previews yet';

  @override
  String get previewsEmptyLine =>
      'Start a dev server in the box on 127.0.0.1, then share it with swarmbox-preview <port>. It shows up here.';

  @override
  String get previewsEmptyCommand => 'swarmbox-preview <port>';

  @override
  String get previewsFailed => 'The box did not answer: the list tries again in a few seconds.';

  @override
  String get previewsUnsupported => 'This box does not serve its previews to the app. Update the box to see them here.';

  @override
  String get previewsSettingsRow => 'Previews';

  @override
  String previewsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count up', one: '1 up', zero: 'none up');
    return '$_temp0';
  }

  @override
  String get usageTitle => 'Usage';

  @override
  String get usageRange24h => '24 h';

  @override
  String get usageRange7d => '7 d';

  @override
  String get usageRange30d => '30 d';

  @override
  String get usageRangeAll => 'All';

  @override
  String usageRangeLong(String range) {
    String _temp0 = intl.Intl.selectLogic(range, {
      'day': 'Last 24 hours',
      'week': 'Last 7 days',
      'month': 'Last 30 days',
      'other': 'All time',
    });
    return '$_temp0';
  }

  @override
  String get usageMeasureTokens => 'Tokens';

  @override
  String usageChangeUp(String pct, String range) {
    String _temp0 = intl.Intl.selectLogic(range, {'day': '24 hours', 'week': '7 days', 'other': '30 days'});
    return '$pct more than the $_temp0 before';
  }

  @override
  String usageChangeDown(String pct, String range) {
    String _temp0 = intl.Intl.selectLogic(range, {'day': '24 hours', 'week': '7 days', 'other': '30 days'});
    return '$pct less than the $_temp0 before';
  }

  @override
  String usageChangeSame(String range) {
    String _temp0 = intl.Intl.selectLogic(range, {'day': '24 hours', 'week': '7 days', 'other': '30 days'});
    return 'Same as the $_temp0 before';
  }

  @override
  String usagePaceMonth(String amount) {
    return '≈ $amount / 30 days at this pace';
  }

  @override
  String usagePaceDay(String amount) {
    return '≈ $amount a day';
  }

  @override
  String usageShareOfRange(String pct) {
    return '$pct of the period';
  }

  @override
  String usageWeekOf(String date) {
    return 'Week of $date';
  }

  @override
  String usageTokenCount(String count) {
    return '$count tokens';
  }

  @override
  String get usageShowAll => 'Show every agent';

  @override
  String usageChartSummary(String range, String total, String when, String peak) {
    return '$range, $total. Highest $when, $peak.';
  }

  @override
  String get usageChartHint => 'Touch and drag across the bars to read each one.';

  @override
  String get usageBreakdown => 'WHERE IT WENT';

  @override
  String get usageByAgent => 'By agent';

  @override
  String get usageByModel => 'By model';

  @override
  String get usageByWorktree => 'By worktree';

  @override
  String get usageCache => 'Cache';

  @override
  String usageCacheHit(String pct) {
    return '$pct cache hit';
  }

  @override
  String get usageCacheHitRate => 'Cache hit';

  @override
  String usageSessions(int count) {
    final intl.NumberFormat countNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$countString sessions', one: '1 session');
    return '$_temp0';
  }

  @override
  String usageMessages(int count) {
    final intl.NumberFormat countNumberFormat = intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$countString requests', one: '1 request');
    return '$_temp0';
  }

  @override
  String get usageNoPrice => 'no list price';

  @override
  String get usageByAgentHint => 'Tap an agent to show only it on the chart.';

  @override
  String get usageByWorktreeNote => 'A session counts for the folder it started in.';

  @override
  String usageCacheSaved(String amount) {
    return 'Saved ≈ $amount against the input price';
  }

  @override
  String get usageCacheReads => 'Cache read';

  @override
  String get usageCacheWrites => 'Cache write';

  @override
  String get usageCacheInput => 'Uncached input';

  @override
  String get usageCacheByModel => 'CACHE HIT BY MODEL';

  @override
  String get usageCacheDefinition =>
      'Cache hit = cache read ÷ input. It falls with a new session, a long pause or a change at the start of the prompt.';

  @override
  String usagePricesAsOf(String date) {
    return 'An estimate at list prices of $date, not a bill.';
  }

  @override
  String get usageTruncated => 'Some rows were left out; the totals count everything.';

  @override
  String get usageEmptyTitle => 'Nothing spent';

  @override
  String get usageEmptyBody => 'No agent used a model in this period. Try a longer one.';

  @override
  String get usageUnsupportedTitle => 'This box does not report usage';

  @override
  String get usageUnsupportedBody => 'Update SwarmBox on the box to see what the agents spend.';

  @override
  String get usageUnavailableTitle => 'No usage to read yet';

  @override
  String get usageUnavailableBody => 'The box has no usage report: update its image.';

  @override
  String get usageFailedTitle => 'Could not read the usage';

  @override
  String get usageFailedBody => 'Pull down to try again.';

  @override
  String get usageRetry => 'Try again';

  @override
  String get viewerShare => 'Share';

  @override
  String get viewerShowSource => 'Show source';

  @override
  String get viewerShowFormatted => 'Show formatted';

  @override
  String get viewerWrapLines => 'Wrap lines';

  @override
  String get viewerFullPath => 'Full path';

  @override
  String get viewerCopyPath => 'Copy path';

  @override
  String get viewerCopied => 'Copied';

  @override
  String get viewerCopyCode => 'Copy code';

  @override
  String get viewerDiagram => 'Mermaid diagram';

  @override
  String viewerTruncated(String shown, String size) {
    return 'Showing the first $shown of $size';
  }

  @override
  String get viewerLoadMore => 'Load more';

  @override
  String viewerRowsCut(int count) {
    return 'The first $count rows';
  }

  @override
  String viewerRowTitle(int number) {
    return 'Row $number';
  }

  @override
  String viewerJsonKeys(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count keys', one: '1 key');
    return '$_temp0';
  }

  @override
  String viewerJsonItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count items', one: '1 item');
    return '$_temp0';
  }

  @override
  String get viewerNotJson => 'This JSON could not be read: its source is shown';

  @override
  String viewerImageCount(int index, int count) {
    return '$index of $count';
  }

  @override
  String get viewerOpenIn => 'Open in…';

  @override
  String get viewerOtherHint => 'Another app on this device opens it.';

  @override
  String viewerKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'pdf': 'PDF document',
      'video': 'Video',
      'audio': 'Audio',
      'html': 'Web page',
      'other': 'File',
    });
    return '$_temp0';
  }

  @override
  String viewerProblem(String problem) {
    String _temp0 = intl.Intl.selectLogic(problem, {
      'notFound': 'This file is not there anymore',
      'outsideRoot': 'This file is outside the folders the box shares',
      'restricted': 'The box never shows this file',
      'tooLarge': 'This file is too large for the phone',
      'folder': 'This is a folder',
      'notText': 'This file is not text',
      'unsupported': 'This box does not show files yet',
      'unreachable': 'The box cannot be reached',
      'other': 'The file could not be read',
    });
    return '$_temp0';
  }

  @override
  String viewerProblemHint(String problem) {
    String _temp0 = intl.Intl.selectLogic(problem, {
      'restricted': 'Keys, logins and the box\'s own settings stay on the box.',
      'unsupported': 'Update the box to open files from the app.',
      'notFound': 'It may have moved or been deleted.',
      'unreachable': 'Pull down to try again.',
      'other': 'Pull down to try again.',
    });
    return '$_temp0';
  }

  @override
  String get viewerRetry => 'Try again';

  @override
  String get viewerShareFailed => 'Could not share this file';

  @override
  String get viewerImageFailed => 'This picture could not be shown';

  @override
  String get viewerChecked => 'done';

  @override
  String get viewerUnchecked => 'to do';

  @override
  String viewerAlert(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'note': 'Note',
      'tip': 'Tip',
      'important': 'Important',
      'warning': 'Warning',
      'caution': 'Caution',
      'other': 'Note',
    });
    return '$_temp0';
  }

  @override
  String get viewerLoading => 'Loading the file';

  @override
  String repoHeadContext(String state, String age) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'ready': 'ready · $age',
      'writing': 'writing',
      'stuck': 'no answer',
      'other': 'failed',
    });
    return '$_temp0';
  }

  @override
  String repoHeadToPush(int count) {
    return '$count to push';
  }

  @override
  String repoHeadChanged(int count) {
    return '$count changed';
  }

  @override
  String repoHeadAgents(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count agents', one: '1 agent');
    return '$_temp0';
  }

  @override
  String get repoHeadHint => 'Shows its status and actions';

  @override
  String repoFold(String name) {
    return 'Agents of $name';
  }

  @override
  String repoSpokenContext(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'ready': 'context ready',
      'writing': 'context being written',
      'stuck': 'context writing, no answer',
      'other': 'context failed',
    });
    return '$_temp0';
  }

  @override
  String get repoSpokenWrittenNow => 'written just now';

  @override
  String repoSpokenWrittenMinutes(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'written $n minutes ago',
      one: 'written 1 minute ago',
    );
    return '$_temp0';
  }

  @override
  String repoSpokenWrittenHours(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'written $n hours ago',
      one: 'written 1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String repoSpokenWrittenDays(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'written $n days ago',
      one: 'written 1 day ago',
    );
    return '$_temp0';
  }

  @override
  String repoSpokenToPush(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count commits to push',
      one: '1 commit to push',
    );
    return '$_temp0';
  }

  @override
  String repoSpokenBehind(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count commits behind its upstream',
      one: '1 commit behind its upstream',
    );
    return '$_temp0';
  }

  @override
  String repoSpokenChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count uncommitted changes',
      one: '1 uncommitted change',
    );
    return '$_temp0';
  }

  @override
  String get repoSheetStatus => 'STATUS';

  @override
  String repoSheetBehind(int count) {
    return '$count behind';
  }

  @override
  String get repoSheetUpToDate => 'up to date';

  @override
  String repoSheetTracks(String upstream) {
    return 'tracks $upstream';
  }

  @override
  String get repoSheetNoUpstream => 'no upstream';

  @override
  String get repoSheetContext => 'Repository context';

  @override
  String get repoSheetNewAgent => 'New agent here';

  @override
  String get repoSheetBrowse => 'Browse files';

  @override
  String get repoSheetMergeAll => 'Merge all with the sysop';

  @override
  String repoSheetWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count worktrees wait',
      one: '1 worktree waits',
    );
    return '$_temp0';
  }

  @override
  String repoMergeAllTitle(String repo) {
    return 'Merge every worktree of $repo?';
  }

  @override
  String repoMergeAllBody(String branches) {
    return 'The sysop merges $branches, one at a time, each into its base, and asks you when one conflicts.';
  }

  @override
  String get repoMergeAllConfirm => 'Ask the sysop';

  @override
  String repoMergeAllGoal(String repo, String branches) {
    return 'Merge every worktree of $repo that waits ($branches) into its base, one at a time. Stop and ask me if one conflicts.';
  }

  @override
  String get agentActionRename => 'Rename';

  @override
  String get agentActionInterrupt => 'Interrupt';

  @override
  String get agentActionCopyBranch => 'Copy branch';

  @override
  String get agentActionClose => 'Close';

  @override
  String get agentActionMenu => 'Agent actions';

  @override
  String get agentSwipePoint => 'Point';

  @override
  String get agentSwipeUnpoint => 'Unpoint';

  @override
  String agentInterrupted(String name) {
    return 'Interrupted $name';
  }

  @override
  String agentCloseTitle(String name) {
    return 'Close $name?';
  }

  @override
  String get agentCloseWorking => 'It is working: closing stops what it is doing.';

  @override
  String get agentCloseParked => 'Its session is parked, to wake later with its conversation.';

  @override
  String agentCloseParkedWorktree(String branch) {
    return 'Its session is parked with its worktree $branch and the commits in it, to wake later.';
  }

  @override
  String agentClosePending(String branch) {
    return 'Its worktree $branch and the commits in it are kept as pending, to merge or remove.';
  }

  @override
  String get agentCloseEnds => 'The tab closes, and nothing is kept to wake.';

  @override
  String agentClosed(String name) {
    return 'Closed $name';
  }

  @override
  String get agentRenameTitle => 'Rename the tab';

  @override
  String get agentRenameHint => 'Tab name';

  @override
  String get folderHome => 'Home';

  @override
  String folderItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
      zero: 'empty',
    );
    return '$_temp0';
  }

  @override
  String get folderSortName => 'Name';

  @override
  String get folderSortDate => 'Date';

  @override
  String get folderShowHidden => 'Show hidden files';

  @override
  String get folderEmpty => 'This folder is empty';

  @override
  String get folderOnlyHidden => 'Only hidden files here';

  @override
  String get folderActions => 'Actions';

  @override
  String folderTruncated(int count) {
    return 'Showing the first $count';
  }

  @override
  String folderOmitted(int count) {
    return '$count more not listed';
  }

  @override
  String folderOmittedAtLeast(int count) {
    return 'more than $count not listed';
  }

  @override
  String folderProblem(String problem) {
    String _temp0 = intl.Intl.selectLogic(problem, {
      'notFound': 'This folder is not there anymore',
      'outsideRoot': 'This folder is outside the folders the box shares',
      'restricted': 'The box never shows this folder',
      'unsupported': 'This box does not show files yet',
      'unreachable': 'The box cannot be reached',
      'other': 'The folder could not be read',
    });
    return '$_temp0';
  }

  @override
  String get folderLoading => 'Loading the folder';

  @override
  String get lensFiles => 'Files';

  @override
  String tabRefOpen(String name) {
    return '$name, open its tab';
  }

  @override
  String tabRefClosed(String name) {
    return '$name, closed';
  }

  @override
  String tabRefGone(String name) {
    return '$name, a tab no longer open';
  }

  @override
  String get terminalKeyCtrlD => 'Ctrl+D';

  @override
  String get terminalKeyCtrlZ => 'Ctrl+Z';

  @override
  String get terminalKeyCtrlL => 'Ctrl+L';

  @override
  String get terminalKeyCtrlR => 'Ctrl+R';

  @override
  String get terminalKeyCtrlA => 'Ctrl+A';

  @override
  String get terminalKeyCtrlE => 'Ctrl+E';

  @override
  String get terminalKeyShiftTab => 'Shift+Tab';

  @override
  String get terminalKeyHome => 'Home';

  @override
  String get terminalKeyEnd => 'End';

  @override
  String get terminalKeyPgUp => 'Page Up';

  @override
  String get terminalKeyPgDn => 'Page Down';

  @override
  String get terminalKeyPipe => 'Pipe';

  @override
  String get terminalKeyTilde => 'Tilde';

  @override
  String get terminalKeySlash => 'Slash';

  @override
  String get terminalKeyHyphen => 'Hyphen';

  @override
  String get terminalKeyUnderscore => 'Underscore';

  @override
  String get terminalKeyBacktick => 'Backtick';

  @override
  String terminalKeyPage(int page, int total) {
    return 'Keys page $page of $total';
  }

  @override
  String get terminalPaste => 'Paste';

  @override
  String get terminalCopyScreen => 'Copy screen';

  @override
  String get terminalScreenCopied => 'Screen copied';

  @override
  String get terminalClipboardEmpty => 'Clipboard is empty';

  @override
  String terminalPasteTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Paste $count lines?',
      one: 'Paste 1 line?',
    );
    return '$_temp0';
  }

  @override
  String get terminalPasteNote => 'Each line runs as if you pressed Enter in this terminal.';

  @override
  String get terminalPasteConfirm => 'Paste';

  @override
  String terminalFontSize(int size) {
    return '$size pt';
  }

  @override
  String terminalFontSizeReset(int size) {
    return 'Default · $size pt';
  }

  @override
  String get terminalCwdTitle => 'Working folder';

  @override
  String get terminalCwdCopy => 'Copy path';

  @override
  String get terminalCwdCopied => 'Path copied';

  @override
  String get terminalCwdBrowse => 'Browse files';

  @override
  String get feedbackSection => 'FEEDBACK';

  @override
  String get feedbackHaptics => 'Haptics';

  @override
  String get feedbackHapticsLine =>
      'Felt when you hold to allow, deny, speak, pull to refresh, and when an approval arrives.';

  @override
  String get feedbackHapticsNone => 'This device has no haptics.';

  @override
  String get homeStateLoading => 'Loading your box';

  @override
  String get homeStateEmptyTitle => 'No sessions yet';

  @override
  String get homeStateEmptyBody => 'Start an agent in one of your repositories, or tell the sysop what you want done.';

  @override
  String get homeStateAskSysop => 'Ask the sysop';

  @override
  String homeStateOfflineSince(DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return 'Offline since $timeString · showing what the box last said';
  }

  @override
  String get homeStateOffline => 'Offline · showing what the box last said';

  @override
  String get homeStateStuck => 'Still trying. Check the box is running (swarmbox on the host) or your tunnel.';

  @override
  String get homeStateRetry => 'Retry';

  @override
  String get homeStateBack => 'Back online';

  @override
  String get notifSection => 'NOTIFICATIONS';

  @override
  String get notifEnable => 'Allow notifications';

  @override
  String get notifEnableValue => 'Off';

  @override
  String get notifBlockedValue => 'Off in system';

  @override
  String get notifApprovals => 'Approvals';

  @override
  String get notifQuestions => 'Questions';

  @override
  String get notifBlockedAgents => 'Blocked agents';

  @override
  String get notifFinishedGoals => 'Finished goals';

  @override
  String get notifSysopNotices => 'Sysop notices';

  @override
  String get notifFootGranted => 'Sent while connected. The app icon badge matches the Inbox count.';

  @override
  String get notifFootAsk =>
      'Allow notifications to hear when an agent blocks, a goal finishes or the sysop asks. Until then, none of these is sent.';

  @override
  String get notifFootDeniedSystem =>
      'Notifications are off for SwarmBox in the system\'s settings, so none of these is sent.';

  @override
  String get notifFootDeniedWeb =>
      'Notifications are blocked in this browser, so none of these is sent. Allow them from the address bar.';

  @override
  String get notifFootUnsupported => 'This browser does not support notifications.';

  @override
  String get notifApprovalTitle => 'Approval needed';

  @override
  String notifApprovalForAgent(String agent) {
    return 'Approval needed · $agent';
  }

  @override
  String get notifQuestionTitle => 'Sysop asks';

  @override
  String notifBlockedTitle(String agent) {
    return '$agent needs you';
  }

  @override
  String get notifBlockedFallback => 'Waiting for permission';

  @override
  String get notifGoalFinishedTitle => 'Goal finished';

  @override
  String get notifGoalFailedTitle => 'Goal failed';

  @override
  String notifSysopNoticeTitle(String box) {
    return '$box · Sysop';
  }

  @override
  String a11yAgentBlocked(String name) {
    return '$name needs your input';
  }

  @override
  String a11yAgentFinished(String name) {
    return '$name finished';
  }

  @override
  String a11yApprovalArrived(String summary) {
    return 'Approval needed: $summary';
  }

  @override
  String a11yNewAgentInRepo(String repo) {
    return 'New agent in $repo';
  }

  @override
  String a11yWakeSession(String name) {
    return 'Wake $name';
  }

  @override
  String get a11yOpenSysopHint => 'Opens the sysop conversation';

  @override
  String cardAxis(String axis) {
    String _temp0 = intl.Intl.selectLogic(axis, {
      'starting': 'starting',
      'working': 'working',
      'blocked': 'blocked',
      'error': 'error',
      'stuck': 'stuck?',
      'done': 'done',
      'idle': 'idle',
      'other': 'unknown',
    });
    return '$_temp0';
  }

  @override
  String cardWorkingProgress(int progress) {
    return 'working $progress%';
  }

  @override
  String cardBackground(int n) {
    String _temp0 = intl.Intl.pluralLogic(n, locale: localeName, other: '$n in background', one: '1 in background');
    return '$_temp0';
  }

  @override
  String cardWork(String kind, int n, String base) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'changed': '$n uncommitted',
      'unmerged': '$n to merge',
      'conflict': 'conflict',
      'merged': 'in $base',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String cardNext(String step) {
    String _temp0 = intl.Intl.selectLogic(step, {
      'answer': 'Answer it',
      'readError': 'Read the error',
      'readAnswer': 'Read the answer',
      'resolve': 'Resolve the conflicts',
      'other': 'Open it',
    });
    return '$_temp0';
  }

  @override
  String get cardNextHint => 'Next step';

  @override
  String get cardStuckTitle => 'Possibly stuck';

  @override
  String cardStuckBody(int minutes) {
    return 'It is working, but has said nothing and shown no activity for $minutes min. Nothing is done automatically: choose below what to do.';
  }

  @override
  String get previewsDetectedNoteManage =>
      'Servers listening in a repository of the box. Swipe right or tap one to share it.';

  @override
  String get previewsShareServer => 'Share as a preview';

  @override
  String get previewsStopSharing => 'Stop sharing';

  @override
  String previewsStopConfirmTitle(String name) {
    return 'Stop sharing $name?';
  }

  @override
  String previewsStopConfirmBody(int port) {
    return ':$port stops being reachable at its public address. Its server keeps running.';
  }

  @override
  String previewsSharedDone(int port) {
    return 'Port $port is now shared.';
  }

  @override
  String previewsStoppedDone(int port) {
    return 'Stopped sharing :$port';
  }

  @override
  String get previewsUndo => 'Undo';

  @override
  String previewsRemoveDownButton(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Remove $count down previews',
      one: 'Remove 1 down preview',
    );
    return '$_temp0';
  }

  @override
  String previewsPruneConfirmTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Remove $count down previews?',
      one: 'Remove 1 down preview?',
    );
    return '$_temp0';
  }

  @override
  String previewsPruneConfirmBody(String list) {
    return 'Stop sharing ports nothing listens on anymore:\n\n$list';
  }

  @override
  String get previewsPruneConfirmAction => 'Remove';

  @override
  String previewsPrunedDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Removed $count down previews',
      one: 'Removed 1 down preview',
    );
    return '$_temp0';
  }

  @override
  String get previewsUnableNoCapability => 'Update the box to manage previews here';

  @override
  String get previewsUnableNotLive => 'Waiting for the box connection';

  @override
  String previewsShareFailed(int port) {
    return 'Could not share :$port';
  }

  @override
  String previewsStopFailed(int port) {
    return 'Could not stop sharing :$port';
  }

  @override
  String get previewsPruneFailed => 'Could not remove down previews';

  @override
  String get parkAction => 'Park';

  @override
  String get parkActionLine => 'Closes the terminal and keeps the conversation to wake later.';

  @override
  String parkConfirmTitle(String title) {
    return 'Park $title?';
  }

  @override
  String get parkConfirmBody => 'It is working: parking stops it mid-task. Its conversation is kept, to wake later.';

  @override
  String parkDone(String title) {
    return 'Parked $title';
  }

  @override
  String get parkUndo => 'Undo';

  @override
  String get parkWake => 'Wake';

  @override
  String get parkRename => 'Rename';

  @override
  String get parkRenameTitle => 'Rename the parked session';

  @override
  String get parkForget => 'Forget';

  @override
  String parkForgetTitle(String title) {
    return 'Forget $title?';
  }

  @override
  String get parkForgetBody => 'The conversation can\'t be woken again.';

  @override
  String parkForgot(String title) {
    return 'Forgot $title';
  }

  @override
  String get parkUnsupported => 'This box can\'t change parked sessions.';

  @override
  String get onboardingTryDemo => 'Try the demo box';

  @override
  String get onboardingDemoCapsule => 'Demo · Connect your box';

  @override
  String get onboardingDemoCapsuleHint => 'Opens Connect, to pair this phone with your own box';

  @override
  String get onboardingSkip => 'Skip';

  @override
  String get onboardingContinue => 'Continue';

  @override
  String get onboardingStart => 'Get started';

  @override
  String onboardingPage(int page, int count) {
    return 'Page $page of $count';
  }

  @override
  String get onboardingHomeTitle => 'The sysop is home';

  @override
  String get onboardingHomeBody =>
      'One agent looks after the box for you. Tell it what you want: it starts the agents, follows them and tells you what changed.';

  @override
  String get onboardingApprovalsTitle => 'Approvals in your hand';

  @override
  String get onboardingApprovalsBody =>
      'When an agent wants to run something risky, it waits for you. Press and hold to allow; a tap never does.';

  @override
  String get onboardingSpeakTitle => 'Speak to your box';

  @override
  String get onboardingSpeakBody => 'Hold Speak and say what you want. The sysop hears you and gets to work.';

  @override
  String get onboardingTipHoldToPoint => 'Hold an agent to point the sysop at it';

  @override
  String get onboardingTipHoldToAllow => 'Press and hold to allow';

  @override
  String get onboardingTipDismiss => 'Dismiss tip';

  @override
  String get onboardingHelpSection => 'Help';

  @override
  String get onboardingShowWelcome => 'Show the welcome again';

  @override
  String get onboardingResetTips => 'Reset tips';

  @override
  String get onboardingTipsReset => 'The tips will show again, once each';

  @override
  String get onboardingLeaveDemo => 'Leave the demo';

  @override
  String get onboardingHelpLine => 'Each tip shows once, where it helps.';

  @override
  String onboardingCounter(int count, int max) {
    return '$count of $max characters';
  }

  @override
  String get twoPaneEmptyTitle => 'Nothing open';

  @override
  String get twoPaneEmptyBody => 'Tap an agent, the sysop or the box on the left, and it opens here.';

  @override
  String get boxSettingsHead => 'BOX SETTINGS';

  @override
  String get boxSettingsAgentLanguage => 'Agents\' language';

  @override
  String get boxSettingsUiLanguage => 'Interface language';

  @override
  String get boxSettingsDefaultAgent => 'Default agent';

  @override
  String get boxSettingsNewSessions => 'New sessions in';

  @override
  String get boxSettingsAgentAuto => 'Same as the interface';

  @override
  String get boxSettingsUiAuto => 'Each device\'s own';

  @override
  String get boxSettingsAsk => 'Ask each time';

  @override
  String get boxSettingsWorktree => 'A new worktree';

  @override
  String get boxSettingsSameFolder => 'The same folder';

  @override
  String get boxSettingsAskDetail => 'Choose when you open one';

  @override
  String get boxSettingsWorktreeDetail => 'Its own branch and folder; main stays clean';

  @override
  String get boxSettingsSameFolderDetail => 'Works in the repository\'s folder';

  @override
  String get boxSettingsAgentLanguageFoot =>
      'What SwarmBox writes to agents in: its prompts and the sysop\'s words to them. Code, commits and docs keep the project\'s own language.';

  @override
  String get boxSettingsUiLanguageFoot =>
      'The Web Studio\'s words on every computer that opens it. This app keeps its own language.';

  @override
  String get boxSettingsDefaultAgentFoot =>
      'The agent a new session starts with: here, in the Studio and for the sysop.';

  @override
  String get boxSettingsNewSessionsFoot => 'Where an agent opened in a repository works.';

  @override
  String get boxSettingsNoAgents => 'No agent installed';

  @override
  String get boxSettingsFoot => 'Changes apply to the whole box, for every device.';

  @override
  String get boxSettingsLoadFailed => 'Couldn\'t read the box\'s settings';

  @override
  String get boxSettingsTryAgain => 'Try again';

  @override
  String get boxSettingsFactsHead => 'ABOUT THIS BOX';

  @override
  String get boxSettingsVersion => 'Version';

  @override
  String get boxSettingsImage => 'Image';

  @override
  String get boxSettingsCommit => 'Commit';

  @override
  String get boxSettingsVoiceModel => 'Voice model';

  @override
  String get boxSettingsPackages => 'Packages';

  @override
  String get boxSettingsLocalModels => 'Local models';

  @override
  String get boxSettingsAddons => 'Addons';

  @override
  String get boxSettingsFactsFoot => 'Touch and hold the version, image or commit to copy it.';

  @override
  String get boxSettingsCopied => 'Copied';

  @override
  String get boxSettingsMoreInStudio => 'More in the Web Studio';

  @override
  String get boxSettingsMoreFoot =>
      'Jobs, stacks, packages, addons and local models open in the Studio, inside the app.';

  @override
  String get boxSettingsOpenFailed => 'Couldn\'t open the Web Studio';

  @override
  String get shortcutsRow => 'Keyboard shortcuts';

  @override
  String get shortcutsTitle => 'Keyboard shortcuts';

  @override
  String get shortcutsSearch => 'Search';

  @override
  String get shortcutsNewSession => 'New session';

  @override
  String get shortcutsAgent => 'Open agent 1 to 9';

  @override
  String get shortcutsSettings => 'Settings';

  @override
  String get shortcutsBack => 'Back, or close the sheet';

  @override
  String get shortcutsMove => 'Move through a list';

  @override
  String get shortcutsOpen => 'Open the selection';

  @override
  String get shortcutsHelp => 'Show these shortcuts';

  @override
  String get shortcutsCtrl => 'Ctrl';

  @override
  String get shortcutsMeta => 'Meta';

  @override
  String shortcutsTerminalNote(String command) {
    return 'In the terminal every key goes to the program, Esc and Ctrl included. Shortcuts with $command still work there.';
  }

  @override
  String wtAhead(int count) {
    return '$count ahead';
  }

  @override
  String wtBehind(int count) {
    return '$count behind';
  }

  @override
  String wtChanged(int count) {
    return '$count changed';
  }

  @override
  String get wtConflictChip => 'conflict';

  @override
  String wtLandedChip(String base) {
    return 'already in $base';
  }

  @override
  String wtDetached(String head) {
    return 'detached at $head';
  }

  @override
  String get wtCommits => 'Commits';

  @override
  String wtCommitsMore(int shown, int total) {
    return '$shown of $total commits shown';
  }

  @override
  String get wtNoCommits => 'No commits of its own yet';

  @override
  String wtCommitSpoken(String subject, String sha, String author, String when) {
    return '$subject, commit $sha by $author, $when';
  }

  @override
  String wtFilesHead(int added, int deleted) {
    return 'Changed files · +$added −$deleted';
  }

  @override
  String wtFilesMore(int shown, int total) {
    return '$shown of $total files shown';
  }

  @override
  String wtNoFiles(String base) {
    return 'No changes against $base';
  }

  @override
  String wtUncommittedNote(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files are not committed yet: a merge brings in only commits.',
      one: '1 file is not committed yet: a merge brings in only commits.',
    );
    return '$_temp0';
  }

  @override
  String wtFileSpoken(String path, String change, int added, int deleted) {
    String _temp0 = intl.Intl.selectLogic(change, {
      'added': 'added',
      'modified': 'modified',
      'deleted': 'deleted',
      'renamed': 'renamed',
      'copied': 'copied',
      'typeChanged': 'type changed',
      'other': 'changed',
    });
    return '$path, $_temp0, $added lines added, $deleted removed';
  }

  @override
  String get wtMain => 'Main checkout';

  @override
  String wtMainToPush(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count commits to push',
      one: '1 commit to push',
      zero: 'Up to date',
    );
    return '$_temp0';
  }

  @override
  String get wtMainNoUpstream => 'No upstream to push to yet';

  @override
  String wtMainDirty(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files not committed',
      one: '1 file not committed',
    );
    return '$_temp0';
  }

  @override
  String get wtPush => 'Push';

  @override
  String get wtPushing => 'Pushing…';

  @override
  String get wtPushed => 'Pushed';

  @override
  String get wtPushFailed => 'Push failed';

  @override
  String wtPushTitle(String branch, String upstream) {
    return 'Push $branch to $upstream';
  }

  @override
  String wtPushStepHook(String hook) {
    return 'Run the $hook hook';
  }

  @override
  String wtPushStepSend(String upstream) {
    return 'Send to $upstream';
  }

  @override
  String wtPushStepDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Pushed $count commits',
      one: 'Pushed 1 commit',
      zero: 'Pushed',
    );
    return '$_temp0';
  }

  @override
  String wtPushElapsed(int seconds) {
    return '$seconds s';
  }

  @override
  String get wtPushOutput => 'Output';

  @override
  String get wtPushBackground => 'It goes on if you close this; you are told how it ends.';

  @override
  String get wtPushHide => 'Hide';

  @override
  String get wtPushDone => 'Done';

  @override
  String wtPushNoticePushed(String branch) {
    return 'Pushed $branch';
  }

  @override
  String wtPushNoticePushedBody(int count, String upstream) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count commits sent to $upstream',
      one: '1 commit sent to $upstream',
      zero: '$upstream is up to date',
    );
    return '$_temp0';
  }

  @override
  String wtPushNoticeFailed(String branch) {
    return 'Push of $branch failed';
  }

  @override
  String get wtPushNoticeFailedBody => 'Open the worktree to see its output';

  @override
  String wtMergeInto(String base) {
    return 'Merge into $base';
  }

  @override
  String get wtResolveSysop => 'Resolve with the Sysop';

  @override
  String wtNoMergeWhy(String reason, String base) {
    String _temp0 = intl.Intl.selectLogic(reason, {
      'nothingToMerge': 'Nothing to merge yet: no commits of its own.',
      'landed': 'Its changes are already in $base.',
      'mainDirty': '$base has uncommitted changes: commit them first.',
      'baseMissing': '$base no longer exists.',
      'detachedHead': 'Its HEAD is detached: there is no branch to merge.',
      'baseElsewhere': '$base is checked out in another worktree.',
      'other': 'The box will not merge it now.',
    });
    return '$_temp0';
  }

  @override
  String wtConflictTitle(String base) {
    return 'A merge into $base would conflict';
  }

  @override
  String get wtConflictBody => 'Nothing was changed. The Sysop can resolve it in the worktree.';

  @override
  String wtMergeSheetTitle(String branch, String base) {
    return 'Merge $branch into $base';
  }

  @override
  String wtMergeSummary(int commits, int files) {
    String _temp0 = intl.Intl.pluralLogic(commits, locale: localeName, other: '$commits commits', one: '1 commit');
    String _temp1 = intl.Intl.pluralLogic(files, locale: localeName, other: '$files files', one: '1 file');
    return '$_temp0 · $_temp1';
  }

  @override
  String get wtSquash => 'Squash';

  @override
  String wtSquashHint(String base) {
    return 'As one commit in $base';
  }

  @override
  String get wtCloseRemove => 'Close & remove';

  @override
  String get wtCloseRemoveHint => 'Delete the worktree and its branch after the merge';

  @override
  String get wtCloseRemoveDirty => 'Off: its uncommitted files would be lost';

  @override
  String get wtMergeButton => 'Merge';

  @override
  String wtMergeConfirmTitle(String branch) {
    return 'Merge and remove $branch?';
  }

  @override
  String wtMergeConfirmBody(String base, String branch) {
    return 'Its commits go into $base; then the worktree and the branch $branch are deleted.';
  }

  @override
  String get wtMergeConfirmOk => 'Merge and remove';

  @override
  String wtMergedRemoved(String branch, String base) {
    return 'Merged $branch into $base and removed it';
  }

  @override
  String get wtMore => 'More';

  @override
  String wtSync(String base) {
    return 'Sync with $base';
  }

  @override
  String wtSyncTitle(int count, String base) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Bring $count new commits of $base in',
      one: 'Bring 1 new commit of $base in',
      zero: '$base has nothing new',
    );
    return '$_temp0';
  }

  @override
  String wtSyncMerge(String base) {
    return 'Merge $base in';
  }

  @override
  String wtSyncRebase(String base) {
    return 'Rebase onto $base';
  }

  @override
  String wtSynced(String base) {
    return 'Synced with $base';
  }

  @override
  String get wtSyncConflictTitle => 'Sync stopped: conflicts';

  @override
  String wtSyncConflictBody(String base) {
    return 'Bringing $base in would conflict; nothing was changed.';
  }

  @override
  String wtSyncConflictGoal(String base, String branch, String files) {
    return 'Bring $base into the worktree $branch and resolve its conflicts ($files)';
  }

  @override
  String wtPushMain(String branch) {
    return 'Push $branch';
  }

  @override
  String get wtRemove => 'Remove worktree';

  @override
  String wtRemoveTitle(String branch) {
    return 'Remove $branch?';
  }

  @override
  String wtRemoveLoses(String what) {
    return 'Lost for good: $what. The folder and the branch are deleted.';
  }

  @override
  String wtRemoveLosesCommits(int count, String base) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count commits not in $base',
      one: '1 commit not in $base',
    );
    return '$_temp0';
  }

  @override
  String wtRemoveLosesFiles(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count uncommitted files',
      one: '1 uncommitted file',
    );
    return '$_temp0';
  }

  @override
  String wtRemoveAnd(String first, String second) {
    return '$first and $second';
  }

  @override
  String wtRemoveSafe(String base) {
    return 'Nothing is lost: its work is in $base. The folder and the branch are deleted.';
  }

  @override
  String get wtRemoveOk => 'Remove';

  @override
  String wtRemoveStepUp(String branch) {
    return 'Remove $branch and lose its work';
  }

  @override
  String wtRemoved(String branch) {
    return 'Removed $branch';
  }

  @override
  String get wtCommitCopy => 'Copy SHA';

  @override
  String get wtCommitCopied => 'SHA copied';

  @override
  String get wtCommitNote => 'The box shows the branch changes as a whole: see Changed files.';

  @override
  String wtDiffOf(int index, int count) {
    return '$index of $count';
  }

  @override
  String get wtDiffBinary => 'A binary file: no lines to show.';

  @override
  String get wtDiffEmpty => 'No line changed (only its mode or name).';

  @override
  String get wtDiffTruncated => 'The box sent only the start of this diff.';

  @override
  String get wtDiffFailed => 'Could not read this diff';

  @override
  String get wtRetry => 'Try again';

  @override
  String get wtGone => 'This worktree is gone';

  @override
  String get wtGoneBody => 'It was merged or removed.';

  @override
  String get wtLoadFailed => 'Could not read this worktree';

  @override
  String get wtUnsupported => 'This box does not show worktrees in full yet: update it.';

  @override
  String wtFailed(String code) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'dirty_worktree': 'It has uncommitted files',
      'unmerged_commits': 'It has commits not merged',
      'push_running': 'A push is already running',
      'dirty_base': 'The main checkout has uncommitted changes',
      'no_remote': 'The repository has no upstream to push to',
      'detached_head': 'The checkout is on a detached HEAD',
      'no_such_worktree': 'This worktree is gone',
      'unreachable': 'Could not reach the box: nothing was sent',
      'unsupported': 'This box does not do this yet: update it',
      'read_only': 'This view of the box only reads it',
      'other': 'The box said no',
    });
    return '$_temp0';
  }

  @override
  String wtFailedSaid(String words, String message) {
    return '$words: $message';
  }

  @override
  String get wtOpenHint => 'Opens the worktree';

  @override
  String get appearanceMode => 'Mode';

  @override
  String get appearanceLight => 'Light';

  @override
  String get appearanceDark => 'Dark';

  @override
  String get appearanceTheme => 'Theme';

  @override
  String get appearanceThemeBox => 'Same as the box';

  @override
  String appearanceThemeBoxNow(String family) {
    return '$family in the Studio now';
  }

  @override
  String appearanceThemeBoxSilent(String family) {
    return '$family: this box does not say its theme';
  }

  @override
  String get appearanceThemeFamiliesHead => 'THIS DEVICE';

  @override
  String get appearanceThemeFoot =>
      'Every theme has a light and a dark variant: Mode says which one shows. A theme chosen here stays on this device; the box and the Studio keep theirs.';

  @override
  String get appearanceModeLine => 'System follows this device\'s dark or light mode, in the theme you choose below.';

  @override
  String get notFoundLine => 'This page isn\'t in the app';

  @override
  String get notFoundHint => 'The link may come from an older version of the app, or be mistyped.';

  @override
  String get notFoundHome => 'Back to home';

  @override
  String get notFoundAsk => 'Ask the sysop';

  @override
  String notFoundAskDraft(String path) {
    return 'I opened a link the app doesn\'t know: $path. What was it for?';
  }

  @override
  String get notFoundDetails => 'Details';

  @override
  String closedTabParkedAt(String time) {
    return 'Closed at $time and parked: wake it to pick up where it left off.';
  }

  @override
  String closedTabGoneAt(String time) {
    return 'Closed at $time: its tab is gone from the box.';
  }

  @override
  String get closedTabParkedEarlier => 'Closed and parked: wake it to pick up where it left off.';

  @override
  String get closedTabGoneEarlier => 'It closed on the box before this app saw it.';

  @override
  String get closedTabState => 'closed';

  @override
  String get closedTabLastSummary => 'LAST SUMMARY';

  @override
  String get viewerMissingOpenFolder => 'Open its folder';

  @override
  String get viewerMissingAsk => 'Ask the sysop where it went';

  @override
  String viewerMissingAskDraft(String path) {
    return 'Where did $path go?';
  }

  @override
  String get connectionReconnect => 'Reconnect now';

  @override
  String get connectionPairAgain => 'Pair again';

  @override
  String connectionPairAgainTitle(String box) {
    return 'Pair again with $box?';
  }

  @override
  String connectionPairAgainBody(String box) {
    return 'This phone gets a new pairing with $box, at the same address. The old one stays listed on the box until it is removed there.';
  }

  @override
  String connectionPairAgainDone(String box) {
    return 'Paired again with $box';
  }

  @override
  String get connectionPairAgainFailed => 'Could not pair again: the old pairing stays.';

  @override
  String connectionForgetStepUp(String box) {
    return 'Forget $box on this phone';
  }

  @override
  String get connectionDetails => 'Technical details';

  @override
  String get connectionDetailsCopied => 'Technical details copied';

  @override
  String get connectionDetailsFoot => 'Press and hold to copy them for a bug report.';

  @override
  String get connectionDemoConnect => 'Connect your own box';

  @override
  String get adminHead => 'ADMINISTRATION';

  @override
  String get adminStacks => 'Stacks';

  @override
  String get adminPackages => 'Packages';

  @override
  String get adminAddons => 'Addons';

  @override
  String get adminModels => 'Local models';

  @override
  String get adminRestart => 'Restart the box';

  @override
  String adminStacksWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count to trust', one: '1 to trust');
    return '$_temp0';
  }

  @override
  String adminProjectsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count projects',
      one: '1 project',
      zero: 'No projects',
    );
    return '$_temp0';
  }

  @override
  String adminPackagesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count installed',
      one: '1 installed',
      zero: 'None',
    );
    return '$_temp0';
  }

  @override
  String adminAddonsOn(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count on', one: '1 on');
    return '$_temp0';
  }

  @override
  String adminModelLoadedValue(String model) {
    return '$model loaded';
  }

  @override
  String get adminNoModelLoaded => 'None loaded';

  @override
  String get adminFoot => 'Changes here apply to the whole box, and each asks you to confirm it is you.';

  @override
  String get adminNotAllowedRow => 'Administration';

  @override
  String get adminNotAllowedValue => 'Not allowed';

  @override
  String get adminNotAllowedFoot =>
      'This phone was paired without administration. To manage stacks, packages, addons and models from here, pair it again and allow Administration on the box\'s pairing screen.';

  @override
  String adminJobTitle(String kind, String target) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'stackTrust': 'Trust and build $target',
      'stackBuild': 'Build $target',
      'stackGc': 'Free space',
      'packageAdd': 'Add $target',
      'packageRemove': 'Remove $target',
      'addonEnable': 'Turn on $target',
      'addonDisable': 'Turn off $target',
      'modelLoad': 'Load $target',
      'modelUnload': 'Unload $target',
      'modelDefault': 'Make $target the default',
      'modelRemove': 'Remove $target',
      'modelAdd': 'Download $target',
      'restart': 'Restart the box',
      'other': 'A job on the box',
    });
    return '$_temp0';
  }

  @override
  String adminJobState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'running': 'Running',
      'ok': 'Done',
      'failed': 'Failed',
      'cancelled': 'Cancelled',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get adminJobPhases => 'STEPS';

  @override
  String get adminJobLog => 'LOG';

  @override
  String get adminJobBackground => 'Hide';

  @override
  String get adminJobClose => 'Close';

  @override
  String get adminJobBackgroundNote =>
      'You can close this: the job keeps running on the box, and the Box screen shows it.';

  @override
  String get adminJobCancel => 'Cancel job';

  @override
  String get adminJobCancelTitle => 'Cancel this job?';

  @override
  String get adminJobCancelBody => 'The box stops it where it is; what it finished stays.';

  @override
  String get adminJobKeepRunning => 'Keep running';

  @override
  String adminJobDoneSnack(String title) {
    return '$title: done';
  }

  @override
  String get adminNotifJobDone => 'Box job finished';

  @override
  String get adminNotifJobFailed => 'Box job failed';

  @override
  String get adminStepUpReason => 'Confirm it is you to change the box';

  @override
  String get adminLoadFailed => 'Could not read this from the box';

  @override
  String get adminTryAgain => 'Try again';

  @override
  String get adminStoreFree => 'Free on disk';

  @override
  String get adminStoreReclaimable => 'Unused by any stack';

  @override
  String get adminFreeSpace => 'Free space';

  @override
  String adminFreeSpaceTitle(String size) {
    return 'Free $size?';
  }

  @override
  String get adminFreeSpaceBody =>
      'Deletes from the Nix store what no stack uses. A project that needs it again downloads it again.';

  @override
  String get adminFreeSpaceNothing => 'Nothing to free';

  @override
  String get adminProjectsHead => 'PROJECTS';

  @override
  String adminProjectState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'waiting': 'Waits for trust',
      'ready': 'Ready',
      'notBuilt': 'Not built',
      'building': 'Building',
      'orphan': 'Folder gone',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get adminProjectsFoot =>
      'Swipe a project to build it again. A project you have not trusted yet asks in the Inbox.';

  @override
  String get adminBuildAgain => 'Build again';

  @override
  String get adminStacksUnavailable => 'This box has no stacks.';

  @override
  String get adminAgentHere => 'an agent works here';

  @override
  String adminTrustTitle(String path) {
    return '$path wants to load its devenv';
  }

  @override
  String get adminTrustBody => 'Loading it runs the project\'s code on the box.';

  @override
  String get adminTrustAction => 'Trust and build';

  @override
  String adminTrustConfirmTitle(String path) {
    return 'Trust $path?';
  }

  @override
  String get adminTrustConfirmBody =>
      'Its devenv runs as you on the box, with your files and keys. Trust only a project you know.';

  @override
  String get adminPackagesSearch => 'Search nixpkgs';

  @override
  String get adminPackagesInstalledHead => 'INSTALLED ON THE BOX';

  @override
  String get adminResultsHead => 'RESULTS';

  @override
  String adminNoResults(String query) {
    return 'Nothing matches “$query”';
  }

  @override
  String get adminPackagesNone => 'No packages installed yet. Search to add one.';

  @override
  String get adminPackagesFoot => 'For the whole box: every shell and agent has them. Swipe one to remove it.';

  @override
  String get adminPackageAdd => 'Add to the box';

  @override
  String get adminRemove => 'Remove';

  @override
  String adminRemoveTitle(String name) {
    return 'Remove $name?';
  }

  @override
  String get adminPackageRemoveBody =>
      'Shells and agents on the box stop finding it. A project\'s own stack keeps its copy.';

  @override
  String get adminPackageInstalled => 'Installed';

  @override
  String get adminVersion => 'Version';

  @override
  String get adminSearching => 'Searching…';

  @override
  String get adminAddonsAgentsHead => 'AGENTS';

  @override
  String get adminAddonsServicesHead => 'SERVICES';

  @override
  String get adminAddonsAgentsFoot => 'An agent turned off leaves New session; its open tabs keep running.';

  @override
  String adminAddonsRestartFoot(String names) {
    return 'Turning $names on or off restarts the box\'s web service for a moment: this app reconnects by itself.';
  }

  @override
  String get adminModelsRunsOn => 'Runs on';

  @override
  String get adminModelsHeadroom => 'Free memory';

  @override
  String adminModelsHeadroomValue(String free, String total) {
    return '$free of $total';
  }

  @override
  String get adminModelsHead => 'MODELS';

  @override
  String adminModelState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'loaded': 'Loaded',
      'downloaded': 'Downloaded',
      'missing': 'Not downloaded',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get adminModelDefault => 'Default';

  @override
  String get adminModelsFoot => 'Tap a model to load, unload or remove it.';

  @override
  String get adminModelAdd => 'Add a model';

  @override
  String get adminModelLoad => 'Load';

  @override
  String get adminModelUnload => 'Unload';

  @override
  String get adminModelMakeDefault => 'Make default';

  @override
  String adminModelRemoveBody(String size) {
    return 'Deletes its $size file from the box. Downloading it again takes a while.';
  }

  @override
  String adminModelSheetMessage(String size, String need) {
    return '$size · needs $need of memory';
  }

  @override
  String get adminModelsUnavailable => 'Local models are off. Turn on the local-models addon to use them.';

  @override
  String get adminModelSearch => 'Search Hugging Face';

  @override
  String get adminModelSearchHint => 'Type a model\'s name: qwen3, gemma, llama.';

  @override
  String get adminModelFits => 'Fits';

  @override
  String get adminModelTooBig => 'Too big';

  @override
  String get adminModelFile => 'File';

  @override
  String get adminModelSize => 'Size';

  @override
  String get adminModelNeeds => 'Needs';

  @override
  String get adminModelFreeNow => 'Box memory';

  @override
  String adminModelHeadroomOk(String need, String total) {
    return 'It fits: it needs $need of the box\'s $total.';
  }

  @override
  String adminModelHeadroomNo(String need, String total) {
    return 'It does not fit: it needs $need and the box has $total. It would run slowly, if at all.';
  }

  @override
  String adminModelDownload(String size) {
    return 'Download $size';
  }

  @override
  String get adminModelDownloadAnyway => 'Download anyway';

  @override
  String get adminRestartTitle => 'Restart the box?';

  @override
  String get adminRestartBody => 'Running sessions end; the pinned tabs come back. This app reconnects by itself.';

  @override
  String get adminRestartConfirm => 'Restart';

  @override
  String get adminRestartGoing => 'Restarting the box…';

  @override
  String get adminRestartWaiting => 'Waiting for the box to answer again…';

  @override
  String get adminRestartBack => 'The box is back';

  @override
  String get adminRestartNote => 'This comes back by itself: you can leave this screen.';

  @override
  String get inboxSysopAsks => 'The sysop asks';

  @override
  String get inboxAgentsAsk => 'Agents ask';

  @override
  String get inboxProjectsAsk => 'Projects ask';

  @override
  String get inboxOpenLens => 'Opens its Lens, to answer it there';

  @override
  String get sysopChatMenu => 'More';

  @override
  String get usageNeverTitle => 'No usage yet';

  @override
  String get usageNeverBody =>
      'Every request an agent makes to a model counts here, in tokens and in dollars at list prices.';

  @override
  String usageSoFar(String size) {
    String _temp0 = intl.Intl.selectLogic(size, {
      'hour': 'This hour so far',
      'week': 'This week so far',
      'other': 'Today so far',
    });
    return '$_temp0';
  }

  @override
  String usageTickNow(String size) {
    String _temp0 = intl.Intl.selectLogic(size, {'hour': 'Now', 'week': 'This week', 'other': 'Today'});
    return '$_temp0';
  }

  @override
  String usageChartScale(String value) {
    return 'Top line, $value';
  }

  @override
  String get hubWorktrees => 'Worktrees';

  @override
  String get hubWorktreesPick => 'Open a worktree';

  @override
  String hubWorktreeAction(String repo, String branch, String base) {
    return '$repo · $branch → $base';
  }

  @override
  String get hubConnectionHead => 'CONNECTION';

  @override
  String hubHeaderVersion(String version) {
    return 'SwarmBox $version';
  }

  @override
  String get settingsHubRowDetail => 'Its connection, previews, usage and settings';

  @override
  String get settingsAboutAppSection => 'ABOUT THE APP';

  @override
  String get staleLost => 'Lost the box. Showing what it last said.';

  @override
  String get staleShowing => 'Showing what the box last said';

  @override
  String get staleDetails => 'Details';

  @override
  String get staleDockOffline => 'Offline: can\'t send';

  @override
  String staleLastSeen(DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return 'TERMINAL · last seen $timeString';
  }

  @override
  String get staleLastSeenUnknown => 'TERMINAL · last seen earlier';

  @override
  String stalePreviewsCount(int count, DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count up at $timeString',
      one: '1 up at $timeString',
      zero: 'none up at $timeString',
    );
    return '$_temp0';
  }

  @override
  String get viewerJsonCopyValue => 'Copy value';

  @override
  String get viewerJsonCopyPath => 'Copy path';

  @override
  String get viewerJsonExpandAll => 'Expand all';

  @override
  String get viewerJsonCollapseAll => 'Collapse all';

  @override
  String viewerTableRows(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count rows', one: '1 row');
    return '$_temp0';
  }

  @override
  String viewerTableRowsCut(int count) {
    return 'First $count rows';
  }

  @override
  String viewerTableMoreColumns(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more columns',
      one: '1 more column',
    );
    return '$_temp0';
  }

  @override
  String get cardStuckWhy => 'Why it may be stuck';

  @override
  String get loadingLabel => 'Loading';

  @override
  String get loadingSlow => 'Taking longer than usual';

  @override
  String get loadingDetails => 'Connection details';

  @override
  String get loadingRetry => 'Retry';

  @override
  String get lensModeLabel => 'Where your words go';

  @override
  String get lensModeSysop => 'Through the sysop';

  @override
  String get lensModeDirect => 'Straight to the agent';

  @override
  String get lensComposerSysop => 'Tell the sysop…';

  @override
  String get lensComposerDirect => 'Type to the agent…';

  @override
  String get lensDialogAllowSession => 'Allow for this session';

  @override
  String get lensDialogHoldSession => 'Hold to allow for this session';

  @override
  String get lensDialogSayAnother => 'Say another way…';

  @override
  String lensDialogKeysTitle(String agent) {
    return 'Keys for $agent';
  }

  @override
  String get lensLastSeenWorking => 'Last seen working';

  @override
  String lensLastSeenWorkingAt(int progress) {
    return 'Last seen working · $progress%';
  }

  @override
  String lensLastSeenTime(String what, DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return '$what at $timeString';
  }

  @override
  String get stuckOpen => 'Open terminal';

  @override
  String get stuckOpenLine => 'See what its screen shows now';

  @override
  String get stuckNudge => 'Nudge';

  @override
  String get stuckNudgeLine => 'Sends Enter, in case it waits for one';

  @override
  String get stuckAsk => 'Ask the sysop to look';

  @override
  String get stuckAskLine => 'It reads the screen and tells you what it sees';

  @override
  String stuckAskGoal(String name) {
    return '$name may be stuck: it has been silent for a while. Look at its screen and tell me what it is doing.';
  }

  @override
  String stuckAsked(String name) {
    return 'Asked the sysop to look at $name';
  }

  @override
  String stuckNudged(String name) {
    return 'Sent Enter to $name';
  }

  @override
  String get stuckInterruptLine => 'Stops what it is doing now; the session stays open';

  @override
  String stuckInterruptTitle(String name) {
    return 'Interrupt $name?';
  }

  @override
  String get stuckInterruptBody =>
      'It stops what it is doing now, as Escape would. The session stays open and you can tell it what to do next.';

  @override
  String get newSessionAgent => 'Agent';

  @override
  String get newSessionWhere => 'Where';

  @override
  String get newSessionWorktreeSwitch => 'Work in a new worktree';

  @override
  String get newSessionWorktreeFootOn =>
      'Its own branch and folder beside the main checkout: nothing it does touches the checkout until you merge it.';

  @override
  String get newSessionWorktreeFootOff => 'It works in the folder itself, on its current branch.';

  @override
  String get newSessionWorktreeFootAsk =>
      'It works in the folder itself; if an agent already works there, the box asks first.';

  @override
  String get newSessionDefault => 'Default';

  @override
  String get newSessionRecent => 'Recent';

  @override
  String get newSessionRepositories => 'Repositories';

  @override
  String get newSessionFolders => 'Other places';

  @override
  String get newSessionHome => 'Home folder';

  @override
  String get newSessionAnotherFolder => 'Another folder…';

  @override
  String newSessionWhole(String repo) {
    return 'All of $repo';
  }

  @override
  String get newSessionParts => 'Parts';

  @override
  String newSessionPartsOf(String repo) {
    return 'Parts of $repo';
  }

  @override
  String get newSessionPartsFoot => 'Start in one part of the repository, with its own folder and stack.';

  @override
  String get newSessionNoFolders => 'No folders inside';

  @override
  String get newSessionUseFolder => 'Use this folder';

  @override
  String get newSessionNewFolder => 'New folder…';

  @override
  String get newSessionNewFolderTitle => 'New folder';

  @override
  String get newSessionNewFolderName => 'Name';

  @override
  String get newSessionNewFolderHint => 'my-app';

  @override
  String get newSessionNewFolderIn => 'In';

  @override
  String get newSessionNewFolderFoot => 'The box makes it when the session starts; nothing is made before.';

  @override
  String newSessionNewFolderWillMake(String path) {
    return 'Makes $path';
  }

  @override
  String get newSessionNewFolderOnlyName => 'Only the name: where it goes is In.';

  @override
  String get newSessionNewFolderNotAName => 'That is not a folder name.';

  @override
  String newSessionNewFolderThere(String path) {
    return '$path is already there.';
  }

  @override
  String get newSessionNewFolderUseThere => 'Use that folder';

  @override
  String get newSessionNewFolderUse => 'Use this name';

  @override
  String get newSessionNewFolderPutHere => 'Put it here';

  @override
  String newSessionNewPlace(String place) {
    return '$place · new';
  }

  @override
  String get newSessionGitInit => 'git init';

  @override
  String newSessionGitInitFootOn(String path) {
    return '$path starts as a repository, with no commits yet: the agent can commit from the first change.';
  }

  @override
  String newSessionGitInitFootOff(String path) {
    return '$path is a plain folder, with no git.';
  }

  @override
  String newSessionCreateAndStart(String place, String kind) {
    return 'Create $place and start $kind';
  }

  @override
  String newSessionCreateAndOpenShell(String place) {
    return 'Create $place and open a shell';
  }

  @override
  String newSessionFolderExists(String path) {
    return '$path is already there: choose it in Where, or another name.';
  }

  @override
  String newSessionFolderFailed(String path) {
    return 'The box could not make $path.';
  }

  @override
  String get newSessionGitInitFailed => 'git init failed, so the box kept nothing. Try again, or turn git init off.';

  @override
  String get newSessionPickTitle => 'Choose a folder';

  @override
  String get newSessionRefused => 'The box did not start it';

  @override
  String get newSessionOpenExisting => 'Open the existing one';

  @override
  String get newSessionUseWorktree => 'Start in a new worktree';

  @override
  String newSessionStarted(String kind, String place) {
    return 'Started $kind in $place';
  }

  @override
  String newSessionAgentLine(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'claude': 'Anthropic\'s coding agent',
      'codex': 'OpenAI\'s coding agent',
      'agy': 'Google\'s Antigravity agent',
      'opencode': 'Open source, any model',
      'shell': 'A terminal, no agent',
      'other': 'An agent of this box',
    });
    return '$_temp0';
  }

  @override
  String get folderSortSize => 'Size';

  @override
  String get folderViewOptions => 'View options';

  @override
  String get folderViewList => 'List';

  @override
  String get folderViewGrid => 'Icons';

  @override
  String get folderSearch => 'Search this folder';

  @override
  String get folderSearchClose => 'Close search';

  @override
  String folderNoMatch(String query) {
    return 'No results for “$query”';
  }

  @override
  String get folderNoMatchHint => 'Only the names in this folder are searched.';

  @override
  String get folderPathHint => 'Show the path';

  @override
  String get folderSwipeCopy => 'Copy';

  @override
  String get folderSwipeSysop => 'Sysop';

  @override
  String get viewerImageMenu => 'More';

  @override
  String get viewerImageInfo => 'Info';

  @override
  String get viewerImageDimensions => 'Dimensions';

  @override
  String viewerImagePixels(int width, int height) {
    return '$width × $height px';
  }

  @override
  String get viewerImageSize => 'Size';

  @override
  String get viewerImageModified => 'Modified';

  @override
  String get worktreeRowMerge => 'Merge';

  @override
  String get worktreeRowResolve => 'Resolve';

  @override
  String worktreeRowCommits(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count commits',
      one: '1 commit',
      zero: 'nothing to merge',
    );
    return '$_temp0';
  }

  @override
  String worktreeRowMergeTitle(String branch, String base) {
    return 'Merge $branch into $base?';
  }

  @override
  String worktreeRowMergeBody(int count, String base) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Its $count commits go',
      one: 'Its commit goes',
    );
    return '$_temp0 into $base. The worktree stays.';
  }

  @override
  String get worktreeRowMergeOk => 'Merge';

  @override
  String get voiceSpeakTo => 'SPEAK TO';

  @override
  String get voiceHintTap => 'Swipe left to discard';

  @override
  String get voiceHintHeld => 'Slide left to discard, lift to send';

  @override
  String get voiceHintLetGo => 'Let go to discard';

  @override
  String get voiceSend => 'Send';

  @override
  String voiceLanguage(String language) {
    return 'Speech in $language';
  }

  @override
  String get voiceMicSettings => 'Settings';

  @override
  String get voiceDeniedWeb => 'Allow it in the browser\'s site settings, then tap the mic again.';

  @override
  String voiceSpeakDirectHint(String agent) {
    return 'Hold to speak straight to $agent';
  }

  @override
  String get notifTurnOnIos => 'Turn on in Settings';

  @override
  String get notifTurnOnAndroid => 'Turn on in Settings';

  @override
  String get notifSendTest => 'Send a test notification';

  @override
  String get notifTestTitle => 'Test notification';

  @override
  String get notifTestBody => 'Notifications are on. This is how the box will reach you.';

  @override
  String refreshUpdated(DateTime time) {
    final intl.DateFormat timeDateFormat = intl.DateFormat.Hm(localeName);
    final String timeString = timeDateFormat.format(time);

    return 'Updated $timeString';
  }

  @override
  String get usageUnitDollars => '\$';

  @override
  String get usageUnitLabel => 'Unit';

  @override
  String get viewerDiagramShow => 'Show diagram';

  @override
  String get viewerDiagramFullScreen => 'Full screen';

  @override
  String get viewerDiagramShare => 'Share as image';

  @override
  String get viewerDiagramDrawing => 'Drawing the diagram…';

  @override
  String viewerDiagramFailed(String error) {
    return 'Could not draw this diagram: $error';
  }

  @override
  String get viewerDiagramFileName => 'diagram';

  @override
  String viewerHtmlPage(String name) {
    return 'Web page $name';
  }

  @override
  String get viewerHtmlShowPage => 'Show page';

  @override
  String get demoStoryEndTitle => 'You ran a box from your phone';

  @override
  String get demoStoryEndBody =>
      'You gave a goal, allowed a risky command with a hold, and merged the work. Your own box works the same way.';

  @override
  String get demoStoryEndConnect => 'Connect your own box';

  @override
  String get demoStoryEndStay => 'Keep exploring';

  @override
  String get terminalLiveJump => 'Back to live';

  @override
  String get lensStuckAction => 'What to do';

  @override
  String get lensStuckHint => 'Shows why it may be stuck and the ways out';

  @override
  String get lensOpenTerminal => 'Open terminal';

  @override
  String get summaryNoneStuck => 'No summary yet. Open its terminal to see where it stopped.';

  @override
  String get homeSysopCardHint => 'Opens the conversation';

  @override
  String get shortSideJumpToLive => 'Back to live';

  @override
  String get shortSideSysopExpand => 'Show the whole card';

  @override
  String get shortSideSysopCollapse => 'Show less';

  @override
  String get searchPlaceholder => 'Agents, repos, files, actions';

  @override
  String get searchTitle => 'Search';

  @override
  String get searchCancel => 'Cancel';

  @override
  String get searchClear => 'Clear search';

  @override
  String searchNoResults(String query) {
    return 'Nothing matches \"$query\".';
  }

  @override
  String get searchNoResultsHint =>
      'Try the name of an agent, a repository or a file, or an action such as Previews or Usage.';

  @override
  String get searchSectionRecent => 'RECENT';

  @override
  String get searchSectionAgents => 'AGENTS';

  @override
  String get searchSectionShells => 'SHELLS';

  @override
  String get searchSectionParked => 'PARKED';

  @override
  String get searchSectionRepos => 'REPOSITORIES';

  @override
  String get searchSectionFiles => 'FILES';

  @override
  String get searchSectionActions => 'ACTIONS';

  @override
  String searchNewAgentIn(String repo) {
    return 'New agent in $repo';
  }

  @override
  String get searchActionNewSession => 'New session';

  @override
  String get searchActionNewSessionSub => 'Open a new agent or shell';

  @override
  String get searchActionPreviews => 'Previews';

  @override
  String get searchActionPreviewsSub => 'Dev servers running on the box';

  @override
  String get searchActionUsage => 'Usage';

  @override
  String get searchActionUsageSub => 'Tokens and spend by agent or model';

  @override
  String get searchActionNewConversation => 'New conversation';

  @override
  String get searchActionNewConversationSub => 'Reset the Sysop conversation';

  @override
  String get searchActionStopSysop => 'Stop the sysop';

  @override
  String get searchActionStopSysopSub => 'End the Sysop\'s current turn';

  @override
  String get quickActionNewSession => 'New session';

  @override
  String get quickActionSpeak => 'Speak to the sysop';

  @override
  String get quickActionInbox => 'Inbox';

  @override
  String get edgeFadeScrollsSideways => 'Scrolls sideways';

  @override
  String get sysopActSegConversation => 'Conversation';

  @override
  String get sysopActSegActivity => 'Activity';

  @override
  String get sysopActAutomationsHead => 'AUTOMATIONS';

  @override
  String get sysopActAutomationsNone => 'None. Ask the sysop to do something every day, or when an agent finishes.';

  @override
  String get sysopActAutomationsFoot => 'Swipe a row to pause, resume or end it.';

  @override
  String sysopActKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {'trigger': 'Trigger', 'other': 'Schedule'});
    return '$_temp0';
  }

  @override
  String sysopActNext(String age) {
    return 'next in $age';
  }

  @override
  String sysopActRuns(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'ran $n times',
      one: 'ran once',
      zero: 'not run yet',
    );
    return '$_temp0';
  }

  @override
  String get sysopActPaused => 'paused';

  @override
  String get sysopActEnded => 'ended';

  @override
  String get sysopActPause => 'Pause';

  @override
  String get sysopActResume => 'Resume';

  @override
  String get sysopActEnd => 'End';

  @override
  String get sysopActEndTitle => 'End this automation?';

  @override
  String sysopActEndBody(String what) {
    return '“$what” stops for good. To stop it for a while, pause it instead.';
  }

  @override
  String get sysopActPausedDone => 'Paused';

  @override
  String get sysopActResumedDone => 'Resumed';

  @override
  String get sysopActEndedDone => 'Ended';

  @override
  String get sysopActNotesHead => 'NOTES';

  @override
  String get sysopActNotesNone => 'No notes. The sysop keeps here what it should remember across conversations.';

  @override
  String get sysopActNotesFoot => 'What the sysop keeps across conversations; New conversation keeps them.';

  @override
  String get sysopActDelete => 'Delete';

  @override
  String sysopActDeleteTitle(String name) {
    return 'Delete the note $name?';
  }

  @override
  String get sysopActDeleteBody => 'The sysop forgets it, in this conversation and the next ones.';

  @override
  String sysopActDeleted(String name) {
    return 'Forgot $name';
  }

  @override
  String get sysopActEventsHead => 'EVENTS';

  @override
  String get sysopActEventsNone =>
      'Nothing yet. When the sysop writes the context of a repository, names a tab, runs an automation or notifies you, it shows here.';

  @override
  String sysopActEventsNoneIn(String repo) {
    return 'Nothing in $repo.';
  }

  @override
  String get sysopActAllRepos => 'All';

  @override
  String get sysopActFilterLabel => 'Show events of';

  @override
  String get sysopActRenamed => 'Renamed a tab';

  @override
  String sysopActContext(String phase, String repo) {
    String _temp0 = intl.Intl.selectLogic(phase, {
      'started': 'Writing the context of $repo…',
      'failed': 'Could not write the context of $repo',
      'other': 'Wrote the context of $repo',
    });
    return '$_temp0';
  }

  @override
  String get sysopActARepo => 'a repository';

  @override
  String sysopActAutomation(String phase) {
    String _temp0 = intl.Intl.selectLogic(phase, {
      'skipped': 'Skipped a run',
      'ended': 'An automation ended',
      'other': 'Ran an automation',
    });
    return '$_temp0';
  }

  @override
  String sysopActNotify(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'urgent': 'Urgent notification',
      'warn': 'Warning',
      'other': 'Notification',
    });
    return '$_temp0';
  }

  @override
  String get sysopActOther => 'Something the sysop did';

  @override
  String sysopActTook(int s) {
    return 'in $s s';
  }

  @override
  String get sysopActOpenAgent => 'Opens the agent';

  @override
  String get settingsSysopHead => 'SYSOP';

  @override
  String get sysopBrain => 'Brain';

  @override
  String get sysopModel => 'Model';

  @override
  String get sysopCountdown => 'Countdown before acting';

  @override
  String get sysopSummaries => 'Summaries';

  @override
  String get sysopAutomatic => 'Automatic';

  @override
  String get sysopBrainCustom => 'Custom command';

  @override
  String get sysopBrainLocal => 'Local model';

  @override
  String get sysopBrainAutoDetail => 'The box picks an installed agent';

  @override
  String get sysopBrainCustomDetail => 'Set on the box as a command; choose another to replace it';

  @override
  String get sysopBrainFoot =>
      'The agent the sysop thinks with. Kept on the box, for every device; it applies from the sysop\'s next goal.';

  @override
  String get sysopModelFoot =>
      'The model its brain uses; Automatic lets the brain choose. It applies from the sysop\'s next goal.';

  @override
  String get sysopCountdownFoot =>
      'Before an action it takes alone, the sysop counts down, and you can stop it. Actions it asks you about wait for you.';

  @override
  String get sysopSummariesFoot => 'The short line under each agent on Home, written by the sysop.';

  @override
  String get sysopCountdownNone => 'At once';

  @override
  String sysopCountdownSeconds(String seconds) {
    return '$seconds s';
  }

  @override
  String get sysopCountdown0 => 'It acts as soon as it decides, with no time to stop it';

  @override
  String get sysopCountdown2 => 'A glance, to catch a slip';

  @override
  String get sysopCountdown4 => 'Time to read what it will do';

  @override
  String get sysopCountdown8 => 'Time to read it and stop it';

  @override
  String get sysopCountdown15 => 'Time to think it over';

  @override
  String get sysopCountdownOnBox => 'Set on the box';

  @override
  String get sysopSummariesAlways => 'Always';

  @override
  String get sysopSummariesNever => 'Never';

  @override
  String get sysopSummariesAutoDetail => 'While a phone watches the box';

  @override
  String get sysopSummariesAlwaysDetail => 'Even when no one watches; uses more of the brain';

  @override
  String get sysopSummariesNeverDetail => 'Cards show the agent\'s own title';

  @override
  String get sysopAutoname => 'Name sessions automatically';

  @override
  String get sysopAutonameFoot => 'The sysop gives each new session a short name from what it does.';

  @override
  String get sysopAutocontext => 'Write repo context automatically';

  @override
  String get sysopAutocontextFoot => 'The sysop keeps each repository\'s context up to date as agents work in it.';

  @override
  String get sysopSettingsFoot => 'Kept on the box, for every device.';

  @override
  String get sysopSettingsWhere => 'Changed on the box; this phone shows them.';

  @override
  String get sysopSettingsNone => 'The box offers no choices.';

  @override
  String get repoContextTitle => 'Context';

  @override
  String repoContextWritten(String age) {
    return 'Written $age ago';
  }

  @override
  String get repoContextWrittenNow => 'Written just now';

  @override
  String repoContextFrom(String commit) {
    return 'from $commit';
  }

  @override
  String get repoContextAbout => 'New agents here start with this orientation, written by the sysop.';

  @override
  String get repoContextCut => 'Only its first 256 KB is shown.';

  @override
  String get repoContextNoneTitle => 'No context yet';

  @override
  String get repoContextNoneBody =>
      'The sysop writes one when an agent starts here. Write it now and every agent that starts later reads it first.';

  @override
  String get repoContextFirstWriting => 'The sysop is writing the first one; it shows here when it is ready.';

  @override
  String get repoContextFailedTitle => 'The last write failed';

  @override
  String get repoContextLoadFailed => 'Could not read the context';

  @override
  String get repoContextUnsupported => 'This box does not show repository context yet: update it.';

  @override
  String get repoContextRetry => 'Try again';

  @override
  String get repoContextRewrite => 'Rewrite';

  @override
  String get repoContextWrite => 'Write the context';

  @override
  String repoContextConfirmTitle(String name) {
    return 'Rewrite the context of $name?';
  }

  @override
  String get repoContextConfirmBody =>
      'The sysop reads the repository again and writes a new orientation. It takes a minute or two; agents that start after it read the new one, running ones keep theirs.';

  @override
  String get repoContextConfirm => 'Rewrite';

  @override
  String repoContextWriting(String elapsed) {
    return 'The sysop is writing it… $elapsed';
  }

  @override
  String get repoContextWritingSpoken => 'The sysop is writing the context';

  @override
  String get repoContextDone => 'Context rewritten';

  @override
  String get repoContextFailed => 'The sysop could not write it';

  @override
  String get repoContextSlow => 'Still writing: pull down later to see the new one';

  @override
  String get repoContextNone => 'none';

  @override
  String a11yAgentStuck(String name) {
    return '$name may be stuck';
  }

  @override
  String get goalFootIncomplete => 'Didn\'t finish';

  @override
  String goalFailedQuotaUntil(String time) {
    return 'out of quota until $time';
  }

  @override
  String goalFailedWhyQuotaUntil(String time) {
    return 'The sysop is out of quota until $time.';
  }

  @override
  String goalFailedBack(String code, String time) {
    String _temp0 = intl.Intl.selectLogic(code, {
      'brainQuota': 'quota back $time',
      'brainLogin': 'signed in again $time',
      'other': 'working again $time',
    });
    return '$_temp0';
  }

  @override
  String get goalIncompleteTitle => 'This goal didn\'t finish';

  @override
  String get goalTryAgain => 'Try again';

  @override
  String runsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count runs', one: '1 run');
    return '$_temp0';
  }

  @override
  String runsNumbers(String range) {
    return 'runs $range';
  }

  @override
  String rowChanges(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count changes', one: '1 change');
    return '$_temp0';
  }

  @override
  String get runWorking => 'working…';

  @override
  String get runQueued => 'queued';

  @override
  String rowFailedLine(String why) {
    return 'failed: $why';
  }

  @override
  String rowEarlierNews(int count) {
    return '+$count earlier';
  }

  @override
  String get rowStopRun => 'Stop this run';

  @override
  String get rowStopRunLine => 'The schedule keeps its next runs';

  @override
  String get rowStopped => 'Run stopped';

  @override
  String sharedSchedules(int count) {
    return '$count schedules';
  }

  @override
  String get sharedSheetTitle => 'Quiet schedules';

  @override
  String get sysopDownTitle => 'Sysop stopped · restarting…';

  @override
  String get sysopDownBody => 'It starts again by itself. Your conversation stays here.';

  @override
  String sysopActPausedBy(String who) {
    String _temp0 = intl.Intl.selectLogic(who, {
      'user': 'paused by you',
      'sysop': 'paused by the sysop',
      'phone': 'paused from the phone',
      'brain': 'paused: the sysop is out of quota',
      'other': 'paused',
    });
    return '$_temp0';
  }

  @override
  String sysopActRunOf(int run, int max) {
    return 'run $run of $max';
  }

  @override
  String sysopActFailedRuns(int count) {
    String _temp0 = intl.Intl.pluralLogic(count, locale: localeName, other: '$count failed', one: '1 failed');
    return '$_temp0';
  }

  @override
  String get sysopActInstructions => 'Instructions';

  @override
  String get sysopActUndo => 'Undo';

  @override
  String get sysopActRestored => 'Restored';
}
