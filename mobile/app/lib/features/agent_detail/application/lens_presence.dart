import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' show PresenceState;

import '../../../core/connection/box_link.dart';

/// What a Lens on screen tells the box: foreground presence with its agent while it shows, without it once it closes. The
/// agent is also kept in [activeLensProvider], so the presence sent when the app comes back to the foreground keeps it.
class LensPresence {
  LensPresence(this._link, this._tracker);

  final BoxLink? _link;
  final ActiveLensTracker _tracker;

  void show(String agentId) {
    _tracker.agentId = agentId;
    _link?.sendPresence(PresenceState.foreground, agentId: agentId);
  }

  void hide(String agentId) {
    if (_tracker.agentId == agentId) _tracker.agentId = null;
    _link?.sendPresence(PresenceState.foreground);
  }
}

final lensPresenceProvider = Provider<LensPresence>(
  (ref) => LensPresence(ref.watch(boxLinkProvider), ref.read(activeLensProvider)),
);
