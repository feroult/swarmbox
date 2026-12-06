import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connection/application/connection_provider.dart';
import '../../sysop/application/link_banner_provider.dart';
import '../../sysop/domain/link_banner.dart';

/// The box is lost: what the screens show is its last word, as it was at [lastLive] (null when the app never saw it
/// live).
final class Stale {
  const Stale(this.lastLive);

  final DateTime? lastLive;

  @override
  bool operator ==(Object other) => other is Stale && other.lastLive == lastLive;

  @override
  int get hashCode => lastLive.hashCode;
}

/// Whether the screens show stale data (mobile plan M59), and since when; null while the box is followed live.
final staleProvider = Provider<Stale?>((ref) {
  if (!ref.watch(linkBannerProvider).offline) return null;
  return Stale(ref.watch(connectionInfoProvider.select((i) => i?.lastLive))?.toLocal());
});

/// What the link's last change said aloud, so that the banners on screen (home and a detail beside it, a pushed screen
/// over home) speak and buzz once per change, not once each.
final staleSpokenProvider = NotifierProvider<StaleSpoken, LinkBanner>(StaleSpoken.new);

class StaleSpoken extends Notifier<LinkBanner> {
  @override
  LinkBanner build() => LinkBanner.none;

  /// True for the first banner to see [next] as a change worth saying: the box lost, or back. "Still trying" is the
  /// same loss, said already.
  bool claim(LinkBanner next) {
    LinkBanner phase(LinkBanner b) => b == LinkBanner.stuck ? LinkBanner.lost : b;
    if (phase(next) == phase(state)) return false;
    state = next;
    return next != LinkBanner.none;
  }
}
