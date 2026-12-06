import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connection/application/connection_provider.dart';
import '../../connection/domain/connection_info.dart';
import '../domain/link_banner.dart';

/// Home's connection banner (mobile plan M23): `lost`, then `stuck` after 10 s, then `back` for 2 s once live again.
final linkBannerProvider = NotifierProvider<LinkBannerState, LinkBanner>(LinkBannerState.new);

class LinkBannerState extends Notifier<LinkBanner> {
  Timer? _timer;

  /// Lost since the box was last live: a try in between (`connecting`) is still lost.
  bool _lost = false;

  @override
  LinkBanner build() {
    ref.onDispose(() => _timer?.cancel());
    ref.listen<ConnectionHealth?>(connectionInfoProvider.select((i) => i?.health), (_, next) => _follow(next));
    _lost = ref.read(connectionInfoProvider)?.health == ConnectionHealth.reconnecting;
    if (_lost) _after(LinkBanner.stuckAfter, LinkBanner.stuck);
    return _lost ? LinkBanner.lost : LinkBanner.none;
  }

  void _follow(ConnectionHealth? health) {
    switch (health) {
      case ConnectionHealth.reconnecting:
        if (_lost) return; // already counting toward "still trying"
        _lost = true;
        _set(LinkBanner.lost);
        _after(LinkBanner.stuckAfter, LinkBanner.stuck);
      case ConnectionHealth.connecting when _lost:
        return; // a try on the way: still lost
      case ConnectionHealth.live when _lost:
        _lost = false;
        _set(LinkBanner.back);
        _after(LinkBanner.backFor, LinkBanner.none);
      case _:
        _lost = false;
        _set(LinkBanner.none);
    }
  }

  /// Retry: the link tries again now, and the banner counts its 10 s afresh.
  Future<void> retry() async {
    if (_lost) {
      _set(LinkBanner.lost);
      _after(LinkBanner.stuckAfter, LinkBanner.stuck);
    }
    await ref.read(connectionActionsProvider).tryAgain();
  }

  void _set(LinkBanner next) {
    _timer?.cancel();
    state = next;
  }

  void _after(Duration wait, LinkBanner next) {
    _timer?.cancel();
    _timer = Timer(wait, () => state = next);
  }
}
