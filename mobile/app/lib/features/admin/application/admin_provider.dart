import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/box_link.dart';
import '../../../core/connection/demo_link.dart';
import '../../../core/connection/paired_link.dart';
import '../../../core/feedback/haptics.dart';
import '../../../core/l10n/generated/app_localizations.dart';
import '../../../core/security/step_up.dart';
import '../../../router/routes.dart';
import '../../notifications/application/notification_prefs_provider.dart';
import '../../notifications/domain/notification_item.dart';
import '../../settings/application/locale_choice.dart';
import '../../sysop/application/commands.dart' show CommandFailure, CommandFailureKind, failureOf;
import '../data/admin_source.dart';
import '../data/box_admin_source.dart';
import '../data/demo_admin_source.dart';
import '../domain/admin.dart';

/// How long the demo box takes to come back after a restart.
const demoRestartDowntime = Duration(seconds: 3);

/// The linked box's administration, or null where this app has none: the demo box acts it out; a paired box of m-v1
/// 1.14 serves it behind its `box.admin` capability ([BoxAdminSource]).
final adminSourceProvider = Provider<AdminSource?>((ref) {
  final link = ref.watch(boxLinkProvider);
  if (link is PairedLink) return ref.watch(_adminServedProvider) ? BoxAdminSource(link) : null;
  if (link is! DemoLink) return null;
  Timer? back;
  final source = DemoAdminSource(
    empty: link.snapshot.folders.isEmpty,
    onRestart: () {
      link.offline = true;
      back?.cancel();
      back = Timer(demoRestartDowntime, () => link.offline = false);
    },
  );
  ref.onDispose(() {
    back?.cancel();
    source.dispose();
  });
  return source;
});

/// Whether the linked box serves administration to this phone: its capabilities arrive with its meta, after the link.
final _adminServedProvider = Provider<bool>((ref) {
  ref.watch(boxLinkStatusProvider);
  return ref.watch(boxLinkProvider)?.capabilities.contains(BoxCapability.boxAdmin) ?? false;
});

/// Whether this phone administers its box ([AdminAccess]).
final adminAccessProvider = Provider<AdminAccess>((ref) {
  final link = ref.watch(boxLinkProvider);
  if (link == null) return AdminAccess.absent;
  ref.watch(boxLinkStatusProvider); // the capabilities arrive with the box's meta, after the link
  if (ref.watch(adminSourceProvider) != null) return AdminAccess.allowed;
  // A box of 1.14 or later serves administration; without the capability, this phone was not given it at pairing.
  if (link.kind == LinkKind.box &&
      speaksAtLeast(link.meta.apiVersion, 1, 14) &&
      !link.capabilities.contains(BoxCapability.boxAdmin)) {
    return AdminAccess.notAllowed;
  }
  return AdminAccess.absent;
});

/// Whether [version] (`1.12`) is [major].[minor] or later.
bool speaksAtLeast(String version, int major, int minor) {
  final parts = version.split('.').map(int.tryParse).toList();
  final a = parts.isNotEmpty ? parts[0] ?? 0 : 0;
  final b = parts.length > 1 ? parts[1] ?? 0 : 0;
  return a > major || (a == major && b >= minor);
}

AdminSource _source(Ref ref) => ref.watch(adminSourceProvider) ?? (throw const CommandFailure(_unsupported));

/// What a missing administration reads as.
const _unsupported = CommandFailureKind.refused;

Future<T> _refusals<T>(Future<T> Function() read) async {
  try {
    return await read();
  } on LinkRefusal catch (r) {
    throw CommandFailure(failureOf(r.code));
  }
}

final adminStacksProvider = FutureProvider.autoDispose<StacksInfo>((ref) => _refusals(_source(ref).stacks));
final adminPackagesProvider = FutureProvider.autoDispose<PackagesInfo>((ref) => _refusals(_source(ref).packages));
final adminAddonsProvider = FutureProvider.autoDispose<List<AdminAddon>>((ref) => _refusals(_source(ref).addons));
final adminModelsProvider = FutureProvider.autoDispose<ModelsInfo>((ref) => _refusals(_source(ref).models));

/// The packages a search finds (nothing for an empty query).
final packageSearchProvider = FutureProvider.autoDispose.family<List<AdminPackage>, String>((ref, query) async {
  if (query.trim().isEmpty) return const [];
  // A query typed on: wait for a pause before asking the box.
  await Future<void>.delayed(searchPause);
  if (!ref.mounted) return const [];
  return _refusals(() => _source(ref).searchPackages(query));
});

/// The models a search finds, each with its headroom check.
final modelSearchProvider = FutureProvider.autoDispose.family<List<ModelHit>, String>((ref, query) async {
  if (query.trim().isEmpty) return const [];
  await Future<void>.delayed(searchPause);
  if (!ref.mounted) return const [];
  return _refusals(() => _source(ref).searchModels(query));
});

/// How long a search waits for the typing to pause.
const searchPause = Duration(milliseconds: 250);

/// The projects that wait for the person to trust their devenv: the Inbox lists each (with no job of its own running).
final trustRequestsProvider = Provider.autoDispose<List<StackProject>>((ref) {
  if (ref.watch(adminAccessProvider) != AdminAccess.allowed) return const [];
  final stacks = ref.watch(adminStacksProvider).value;
  if (stacks == null) return const [];
  final busy = {
    for (final j in ref.watch(adminJobsProvider))
      if (j.running) j.target,
  };
  return [
    for (final p in stacks.projects)
      if (p.waitsForTrust && !busy.contains(p.path)) p,
  ];
});

/// How often a running job is read again.
const jobPollEvery = Duration(milliseconds: 700);

/// The box's jobs, running first, kept up to date while one runs. When one ends, the lists it changed are read again,
/// a haptic says so, and, with the app in the background, a local notification (mobile plan M26).
final adminJobsProvider = NotifierProvider<AdminJobs, List<AdminJob>>(AdminJobs.new);

class AdminJobs extends Notifier<List<AdminJob>> {
  Timer? _poll;

  @override
  List<AdminJob> build() {
    final source = ref.watch(adminSourceProvider);
    ref.onDispose(() => _poll?.cancel());
    if (source != null) unawaited(_read(source));
    return const [];
  }

  /// The jobs that run now.
  List<AdminJob> get running => [...state.where((j) => j.running)];

  Future<void> _read(AdminSource source) async {
    try {
      final jobs = await source.jobs();
      if (!ref.mounted) return;
      _set(jobs);
    } on Object {
      // The hub shows no jobs; the next write reads them again.
    }
  }

  /// A job the app just started (or read): kept, and followed until it ends.
  void track(AdminJob job) {
    final i = state.indexWhere((j) => j.id == job.id);
    _set(i < 0 ? [job, ...state] : [for (final j in state) j.id == job.id ? job : j]);
  }

  /// The latest of [id], as the box has it now.
  AdminJob? byId(String id) => state.where((j) => j.id == id).firstOrNull;

  void _set(List<AdminJob> jobs) {
    final before = {for (final j in state) j.id: j};
    state = [...jobs.where((j) => j.running), ...jobs.where((j) => !j.running)];
    for (final j in state) {
      if (before[j.id]?.running == true && j.state.done) _ended(j);
    }
    _schedule();
  }

  void _schedule() {
    final source = ref.read(adminSourceProvider);
    if (source == null || !state.any((j) => j.running)) {
      _poll?.cancel();
      _poll = null;
      return;
    }
    _poll ??= Timer(jobPollEvery, () async {
      _poll = null;
      final fresh = <AdminJob>[];
      for (final j in state) {
        if (!j.running) {
          fresh.add(j);
          continue;
        }
        try {
          fresh.add(await source.job(j.id));
        } on Object {
          fresh.add(j);
        }
      }
      if (ref.mounted) _set(fresh);
    });
  }

  void _ended(AdminJob job) {
    switch (job.kind) {
      case AdminJobKind.stackTrust || AdminJobKind.stackBuild || AdminJobKind.stackGc:
        ref.invalidate(adminStacksProvider);
      case AdminJobKind.packageAdd || AdminJobKind.packageRemove:
        ref
          ..invalidate(adminPackagesProvider)
          ..invalidate(packageSearchProvider);
      case AdminJobKind.addonEnable || AdminJobKind.addonDisable:
        ref.invalidate(adminAddonsProvider);
      case AdminJobKind.modelLoad ||
          AdminJobKind.modelUnload ||
          AdminJobKind.modelDefault ||
          AdminJobKind.modelRemove ||
          AdminJobKind.modelAdd:
        ref
          ..invalidate(adminModelsProvider)
          ..invalidate(modelSearchProvider);
      case AdminJobKind.restart || AdminJobKind.other:
        break;
    }
    ref.read(hapticsProvider).notify();
    _notify(job);
  }

  /// The result as a local notification, when the app is not on screen (the person left while it ran).
  void _notify(AdminJob job) {
    final life = WidgetsBinding.instance.lifecycleState;
    if (life == null || life == AppLifecycleState.resumed) return;
    if (!ref.read(notificationPrefsProvider).isEnabled(NotificationKind.finishedGoal)) return;
    final locale =
        ref.read(appLocaleProvider) ??
        resolveAppLocale(
          WidgetsBinding.instance.platformDispatcher.locales,
          AppLocalizations.supportedLocales,
          box: ref.read(boxLanguageProvider),
        );
    final l10n = lookupAppLocalizations(locale);
    final key = 'admin-job:${job.id}:${job.state.name}';
    unawaited(
      ref
          .read(notificationDriverProvider)
          .show(
            NotificationItem(
              id: notificationIdFor(key),
              dedupeKey: key,
              kind: NotificationKind.finishedGoal,
              urgency: job.state == AdminJobState.ok ? NotificationUrgency.info : NotificationUrgency.warn,
              title: job.state == AdminJobState.ok ? l10n.adminNotifJobDone : l10n.adminNotifJobFailed,
              body: job.message ?? job.progress ?? '',
              route: Routes.box,
              tag: 'admin-job:${job.id}',
            ),
            denyLabel: l10n.deny,
            allowLabel: l10n.allow,
          ),
    );
  }
}

/// How long one step-up holds for the next administration writes (as a phone's own settings ask once, not per switch).
const stepUpHolds = Duration(minutes: 2);

/// The administration's writes. Each asks the step-up first ([stepUp]); a destructive one is confirmed by its screen
/// before, and sends `confirm: true`. Each answers its job, which [adminJobsProvider] follows.
final adminCommandsProvider = Provider<AdminCommands>(AdminCommands.new);

class AdminCommands {
  AdminCommands(this._ref);

  final Ref _ref;
  DateTime? _attested;

  /// The step-up before a write: the platform's biometric or PIN, saying [reason], on a phone (held [stepUpHolds]);
  /// where there is none, [confirm], the screen's explicit confirmation of the exact action, or the explicit tap that
  /// asked for it when the screen confirms nothing more. False: cancelled, and nothing is sent.
  Future<bool> stepUp({required String reason, Future<bool> Function()? confirm}) async {
    final at = _attested;
    if (at != null && DateTime.now().difference(at) < stepUpHolds) return true;
    final device = _ref.read(stepUpProvider);
    final ok = switch (await device.kind()) {
      StepUpKind.biometric => await device.biometric(reason),
      StepUpKind.confirm => confirm == null || await confirm(),
    };
    if (ok) {
      _attested = DateTime.now();
      _ref.read(hapticsProvider).medium();
    }
    return ok;
  }

  Future<AdminJob> _job(Future<AdminJob> Function(AdminSource s) write) async {
    final source = _ref.read(adminSourceProvider) ?? (throw const CommandFailure(_unsupported));
    final job = await _refusals(() => write(source));
    _ref.read(adminJobsProvider.notifier).track(job);
    return job;
  }

  Future<AdminJob> stack(String path, StackAction action) => _job((s) => s.stackProject(path, action));

  Future<AdminJob> freeSpace() => _job((s) => s.stackGc(confirm: true));

  Future<AdminJob> package(String name, {required bool add}) => _job((s) => s.package(name, add: add));

  Future<AdminJob> addon(String name, {required bool enable}) => _job((s) => s.addon(name, enable: enable));

  Future<AdminJob> model(String id, ModelAction action) =>
      _job((s) => s.model(id, action, confirm: action == ModelAction.remove));

  Future<AdminJob> addModel(String ref) => _job((s) => s.addModel(ref));

  Future<AdminJob> cancel(String jobId) => _job((s) => s.cancelJob(jobId));

  /// Restarts the box, confirmed by the screen: it answers, then the link drops and comes back by itself.
  Future<void> restart() async {
    final source = _ref.read(adminSourceProvider) ?? (throw const CommandFailure(_unsupported));
    await _refusals(source.restart);
  }
}

/// Reads the administration again (the hub pulled down).
void refreshAdmin(WidgetRef ref) {
  ref
    ..invalidate(adminStacksProvider)
    ..invalidate(adminPackagesProvider)
    ..invalidate(adminAddonsProvider)
    ..invalidate(adminModelsProvider);
}
