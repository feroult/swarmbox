import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/box_link.dart';
import '../../../core/connection/demo_mode.dart';
import '../../../core/storage/local_cache.dart';
import '../domain/onboarding.dart';

/// What this device has seen of the onboarding, read once at start (tests override it with [OnboardingState.done]).
final initialOnboardingProvider = Provider<OnboardingState?>((_) => null);

final onboardingProvider = NotifierProvider<Onboarding, OnboardingState>(Onboarding.new);

class Onboarding extends Notifier<OnboardingState> {
  /// Changes made in this run before the kept state was read: the read must not undo them.
  bool? _welcomeChosen;
  final Set<Tip> _tipsChosen = {};
  bool _tipsReset = false;

  @override
  OnboardingState build() {
    final initial = ref.read(initialOnboardingProvider);
    if (initial != null) return initial;
    unawaited(_restore());
    return OnboardingState.loading;
  }

  Future<void> _restore() async {
    final cache = ref.read(localCacheStoreProvider);
    final welcome = await cache.read(onboardingWelcomeKey);
    final tips = await cache.read(onboardingTipsKey);
    if (!ref.mounted) return;
    state = OnboardingState(
      loaded: true,
      welcomeSeen: _welcomeChosen ?? welcome == 'seen',
      seenTips: {if (!_tipsReset) ...decodeTips(tips), ..._tipsChosen},
    );
  }

  /// The welcome was seen to its end, or skipped: it does not show again by itself.
  void welcomeSeen() {
    _welcomeChosen = true;
    state = state.copyWith(welcomeSeen: true);
    unawaited(ref.read(localCacheStoreProvider).write(onboardingWelcomeKey, 'seen'));
  }

  /// [tip] was dismissed, or the person did what it says: it does not show again.
  void tipSeen(Tip tip) {
    if (state.seenTips.contains(tip)) return;
    _tipsChosen.add(tip);
    final seen = {...state.seenTips, tip};
    state = state.copyWith(seenTips: seen);
    unawaited(ref.read(localCacheStoreProvider).write(onboardingTipsKey, encodeTips(seen)));
  }

  /// Settings › Help › Reset tips: every tip shows again, once.
  void resetTips() {
    _tipsReset = true;
    _tipsChosen.clear();
    ref.read(tipPlacesProvider).clear();
    state = state.copyWith(seenTips: const {});
    unawaited(ref.read(localCacheStoreProvider).delete(onboardingTipsKey));
  }
}

/// Whether home shows the welcome pager now: on the first run, before a box (in front of Connect); null while this
/// device's state is read (a blank start, not a flash of Connect).
final welcomeDueProvider = Provider<bool?>((ref) {
  final state = ref.watch(onboardingProvider);
  return state.loaded ? !state.welcomeSeen : null;
});

/// Whether [Tip] should show now.
final tipDueProvider = Provider.family<bool, Tip>((ref, tip) => ref.watch(onboardingProvider).due(tip));

/// Where each tip is shown in this run: the first place that showed it keeps it, so a tip not yet dismissed shows once,
/// in one place, and not again on every screen that could show it (the Inbox and the chat show the same approval).
final tipPlacesProvider = Provider<TipPlaces>((_) => TipPlaces());

final class TipPlaces {
  final Map<Tip, Object> _places = {};

  /// Whether [place] shows [tip]: true for the first place that asks in this run, and for that place ever after.
  /// [place] is compared by equality (a route and an item, say).
  bool claim(Tip tip, Object place) => (_places[tip] ??= place) == place;

  /// Every tip may take a new place (Settings › Help › Reset tips).
  void clear() => _places.clear();
}

/// Whether the app shows the demo box now.
final inDemoProvider = Provider<bool>((ref) => ref.watch(boxLinkProvider)?.kind == LinkKind.demo);

/// Into and out of the demo box: Connect's "Try the demo box", Settings › Help's "Leave the demo"; pairing or choosing
/// a real box leaves it too (connect_controller.dart).
final demoActionsProvider = Provider<DemoActions>(DemoActions.new);

final class DemoActions {
  const DemoActions(this._ref);

  final Ref _ref;

  void enter() => _ref.read(demoModeProvider.notifier).enter();

  void leave() => _ref.read(demoModeProvider.notifier).leave();
}
