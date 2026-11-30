import 'package:swarmbox_client/swarmbox_client.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'box_link.dart';

/// A real box read through its Web Studio, before `/m/v1` (plan D-l): its state, live, and no command. Allow,
/// answers and goals are refused (`read_only`) until the paired link of wave 3, which acts with the device's key.
class StudioLink implements BoxLink {
  StudioLink(Uri events, {required this.name, DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc()),
      _feed = StudioFeed(events, clock: clock) {
    _feed.start();
  }

  /// What the screens call the box.
  final String name;
  final StudioFeed _feed;
  final DateTime Function() _clock;

  @override
  LinkKind get kind => LinkKind.studio;

  @override
  Snapshot? get snapshot => _feed.latest;

  @override
  Stream<Snapshot> get changes => _feed.snapshots;

  @override
  BoxMeta get meta {
    final head = _feed.latest?.headSeq ?? const Seq('studio', 0);
    return BoxMeta(
      serverTime: _clock(),
      seq: head,
      apiVersion: '1.0',
      boxVersion: 'studio',
      boxId: 'studio',
      name: name,
      epoch: head.epoch,
      headSeq: head,
      minAppVersion: '0.0.0',
    );
  }

  static Never _readOnly() => throw const LinkRefusal('read_only', 'the Studio bridge only reads the box');

  @override
  Future<void> decide(String approvalId, {required bool allow}) async => _readOnly();

  @override
  Future<void> answer(String questionId, {int? option, String? text}) async => _readOnly();

  @override
  Future<Goal> sendGoal(String text, {String? targetAgentId}) async => _readOnly();

  @override
  Future<void> close() => _feed.close();
}
