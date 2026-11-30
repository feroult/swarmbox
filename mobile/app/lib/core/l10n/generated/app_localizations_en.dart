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
  String switchTheme(String theme) {
    return 'Switch to $theme';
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
  String get notFoundTitle => 'Nothing here';

  @override
  String get sysopWord => 'SYSOP';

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
  String get readOnlyBadge => 'READ-ONLY';

  @override
  String get failureReadOnly => 'This view only reads the box: decide in the Studio';

  @override
  String lensKind(String kind, int index) {
    return '$kind · tab $index';
  }

  @override
  String lensState(String status) {
    String _temp0 = intl.Intl.selectLogic(status, {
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
  String get lensSysopHere => 'THE SYSOP HERE';

  @override
  String lensSysopActions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sysop actions',
      one: '1 sysop action',
      zero: 'no sysop action',
    );
    return '$_temp0';
  }

  @override
  String get today => 'today';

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
  String get connectHero => 'Your sysop,\nin your pocket';

  @override
  String get connectLead =>
      'Pair this phone with a box. The sysop and the agents run there; the phone is how you talk to them.';

  @override
  String get connectWithCode => 'Connect to a box';

  @override
  String get connectAddress => 'Box address';

  @override
  String get connectAddressHint => 'devbox.example.com';

  @override
  String get connectCode => 'Pairing code';

  @override
  String get connectDeviceName => 'This phone\'s name';

  @override
  String get connectPair => 'Pair';

  @override
  String get connectPairing => 'Pairing…';

  @override
  String get connectCancel => 'Cancel';

  @override
  String get connectFine => 'No code behind your Cloudflare login.  swarmbox mobile pair  gives one elsewhere';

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
  String get pairBadCode => 'The code is wrong, used or ended. Make a new one on the box.';

  @override
  String get pairUnreachable => 'Nothing answered at that address. Is the box on, and this phone on its network?';

  @override
  String get pairNotABox => 'That is not a box ready to pair. Update the box, or run swarmbox mobile pair on it first.';

  @override
  String get pairCodeNeeded =>
      'This box asks for a pairing code here. Run swarmbox mobile pair on it, and type the code.';

  @override
  String get pairBusy => 'Too many tries. Wait a minute, then try again.';

  @override
  String get pairRefused => 'The box refused to pair this phone.';

  @override
  String devicePhone(String platform) {
    return '$platform phone';
  }

  @override
  String get deviceBrowser => 'Browser';

  @override
  String get deviceComputer => 'Computer';

  @override
  String get settingsTheme => 'Theme';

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

    return 'offline since $timeString';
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
  String get connectionTryAgain => 'Try again';

  @override
  String get connectionTryNow => 'Try now';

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
}
