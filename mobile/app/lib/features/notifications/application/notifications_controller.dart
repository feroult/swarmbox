import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' as wire;

import '../../../core/connection/box_link.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../router/router.dart';
import '../../settings/application/locale_choice.dart';
import '../../sysop/application/sysop_home_provider.dart';
import '../domain/notification_item.dart';
import 'notification_mapper.dart';
import 'notification_prefs_provider.dart';

/// Listens to box state transitions and live `sysop.notify` events while the app is running, maps them to local
/// notifications, and routes notification taps and Deny actions (mobile plan M26).
///
/// Started once from [SwarmBoxApp]. Never asks for notification permission on launch.
final notificationsRuntimeProvider = Provider<void>((ref) {
  final driver = ref.watch(notificationDriverProvider);
  wire.Snapshot? previous;
  final seenNotifySeqs = <String>{};
  StreamSubscription<SysopNotification>? notifySub;

  NotificationStrings currentStrings() {
    final locale =
        ref.read(appLocaleProvider) ??
        resolveAppLocale(
          WidgetsBinding.instance.platformDispatcher.locales,
          AppLocalizations.supportedLocales,
          box: ref.read(boxLanguageProvider),
        );
    final l10n = lookupAppLocalizations(locale);
    return NotificationStrings(
      approvalTitle: l10n.notifApprovalTitle,
      approvalForAgentTitle: l10n.notifApprovalForAgent,
      questionTitle: l10n.notifQuestionTitle,
      blockedTitle: l10n.notifBlockedTitle,
      blockedFallbackBody: l10n.notifBlockedFallback,
      goalFinishedTitle: l10n.notifGoalFinishedTitle,
      goalFailedTitle: l10n.notifGoalFailedTitle,
      sysopNoticeTitle: l10n.notifSysopNoticeTitle,
      denyLabel: l10n.deny,
      allowLabel: l10n.allow,
    );
  }

  void dispatch(NotificationItem item, NotificationStrings strings) {
    final prefs = ref.read(notificationPrefsProvider);
    if (!prefs.isEnabled(item.kind)) return;
    unawaited(driver.show(item, denyLabel: strings.denyLabel, allowLabel: strings.allowLabel));
  }

  void handleAction(NotificationActionEvent event) {
    if (event.isDeny && event.approvalId != null) {
      final link = ref.read(boxLinkProvider);
      if (link != null) {
        unawaited(link.decide(event.approvalId!, allow: false).catchError((Object _) {}));
      }
      return;
    }
    ref.read(routerProvider).go(event.route);
  }

  unawaited(driver.init(handleAction));

  void attachLink(BoxLink? link) {
    unawaited(notifySub?.cancel());
    notifySub = null;
    previous = null;
    seenNotifySeqs.clear();
    if (link == null) return;
    notifySub = link.notifications.listen((event) {
      final seqKey = event.seq.toString();
      if (!seenNotifySeqs.add(seqKey)) return;
      final strings = currentStrings();
      final item = mapSysopNotification(event, boxName: link.meta.name, strings: strings);
      dispatch(item, strings);
    });
  }

  attachLink(ref.read(boxLinkProvider));
  ref.listen<BoxLink?>(boxLinkProvider, (_, next) => attachLink(next));

  ref.listen<AsyncValue<wire.Snapshot?>>(boxSnapshotProvider, (_, next) {
    final snapshot = next.value;
    if (snapshot == null) return;
    final prev = previous;
    previous = snapshot;
    if (prev == null) return; // Initial snapshot is baseline, not news.
    final strings = currentStrings();
    for (final item in diffSnapshotNotifications(prev, snapshot, strings: strings)) {
      dispatch(item, strings);
    }
  }, fireImmediately: true);

  ref.onDispose(() {
    unawaited(notifySub?.cancel());
  });
});

/// Keeps the app icon badge equal to the Inbox count (`SysopHome.needsYouCount`), clearing it when 0 or disconnected.
final appBadgeProvider = Provider<void>((ref) {
  final driver = ref.watch(badgeDriverProvider);
  int? lastSent;

  void update(int count) {
    if (count == lastSent) return;
    lastSent = count;
    unawaited(driver.setCount(count));
  }

  ref.listen<int>(
    sysopHomeProvider.select((h) => h?.needsYouCount ?? 0),
    (_, next) => update(next),
    fireImmediately: true,
  );
});
