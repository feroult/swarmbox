import 'dart:async';

import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import 'box_link.dart';
import 'link_status.dart';

/// The demo mode's box: the design's fake box, kept alive by a [DemoScript] beat (no beat in tests, which drive [box]).
class DemoLink implements BoxLink {
  DemoLink({FakeBox? box, Duration? beat}) : box = box ?? FakeBox.design() {
    if (beat != null) {
      final script = DemoScript(this.box);
      _timer = Timer.periodic(beat, (_) => script.beat());
    }
  }

  /// The fake box behind the link: tests script it directly.
  final FakeBox box;
  Timer? _timer;

  @override
  LinkKind get kind => LinkKind.demo;

  @override
  BoxMeta get meta => box.meta;

  /// The demo box is in memory: always live.
  @override
  late final LinkStatus status = LinkStatus(LinkHealth.live, since: box.meta.serverTime, lastLive: box.meta.serverTime);

  @override
  Stream<LinkStatus> get statusChanges => const Stream.empty();

  @override
  void wake() {}

  @override
  Future<void> retry() async {}

  @override
  Snapshot get snapshot => box.snapshot;

  @override
  Stream<Snapshot> get changes => box.events.map((_) => box.snapshot);

  @override
  Future<void> decide(String approvalId, {required bool allow}) async =>
      _refusals(() => box.decide(approvalId, allow: allow));

  @override
  Future<void> answer(String questionId, {int? option, String? text}) async =>
      _refusals(() => box.answer(questionId, option: option, text: text));

  @override
  Future<Goal> sendGoal(String text, {String? targetAgentId}) async =>
      _refusals(() => box.sendGoal(text, targetAgentId: targetAgentId));

  /// The fake box's refusals as every link reports them.
  static T _refusals<T>(T Function() command) {
    try {
      return command();
    } on FakeBoxRefusal catch (r) {
      throw LinkRefusal(r.error.code, r.error.message);
    }
  }

  @override
  Future<void> close() async {
    _timer?.cancel();
    box.close();
  }
}
