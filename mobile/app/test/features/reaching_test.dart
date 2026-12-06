import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart' show AgentPulseFrame, BoxMeta, BoxTheme, Snapshot;
import 'package:swarmbox_ui/swarmbox_ui.dart';

import '../support/app_harness.dart';

/// A box linked that has not answered yet: the demo box's name, no state.
class _Silent implements BoxLink {
  final _demo = DemoLink(box: FakeBox.design(clock: () => designMoment));

  @override
  LinkKind get kind => LinkKind.box;

  @override
  BoxMeta get meta => _demo.meta;

  @override
  bool get metaKnown => true;

  @override
  Snapshot? get snapshot => null;

  @override
  Stream<Snapshot> get changes => const Stream.empty();

  @override
  LinkStatus get status => LinkStatus(LinkHealth.connecting, since: designMoment);

  @override
  Stream<LinkStatus> get statusChanges => const Stream.empty();

  @override
  Set<String> get capabilities => const {};

  @override
  Stream<AgentPulseFrame> get pulses => const Stream.empty();

  @override
  Future<void> close() => _demo.close();

  @override
  Stream<BoxTheme> get boxThemes => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final flavor in SbFlavor.values) {
    testWidgets('reaching the box: the cube and its name (${flavor.label})', (tester) async {
      final link = _Silent();
      addTearDown(link.close);
      await pumpApp(tester, flavor: flavor, overrides: [boxLinkProvider.overrideWithValue(link)]);
      expect(find.byType(SbSwarmCube), findsOneWidget);
      expect(find.text('Reaching devbox…'), findsOneWidget);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/reaching.${flavor.name}.png'));
    });
  }
}
