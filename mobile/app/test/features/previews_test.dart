import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/connection/link_status.dart';
import 'package:swarmbox/features/common/application/link_actions.dart';
import 'package:swarmbox/features/previews/domain/preview_rows.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../support/app_harness.dart';

/// The demo box, with its previews scripted: [lists] answer the reads in turn (the last one again), [capable] says
/// whether its meta has `previews`, [canManage] whether it has `previews.manage`, [health] overrides link health, and
/// [shareRefusal] / [removeRefusal] inject box refusals.
class _Link extends DemoLink {
  _Link({
    this.lists,
    this.capable = true,
    this.canManage = true,
    this.health = LinkHealth.live,
    this.shareRefusal,
    this.removeRefusal,
  }) : super(box: FakeBox.design(clock: () => designMoment));

  final List<PreviewList>? lists;
  final bool capable;
  final bool canManage;
  final LinkHealth health;
  final LinkRefusal? shareRefusal;
  final LinkRefusal? removeRefusal;
  int reads = 0;

  @override
  LinkStatus get status => LinkStatus(health, since: designMoment);

  @override
  Set<String> get capabilities => {
    for (final c in super.capabilities)
      if ((capable || c != BoxCapability.previews) && (canManage || c != BoxCapability.previewsManage)) c,
  };

  @override
  Future<PreviewList> previews() async {
    final scripted = lists;
    reads++;
    if (scripted == null) return super.previews();
    return scripted[(reads - 1).clamp(0, scripted.length - 1)];
  }

  @override
  Future<PreviewShareResult> sharePreview(int port) async {
    if (shareRefusal != null) throw shareRefusal!;
    return super.sharePreview(port);
  }

  @override
  Future<PreviewRemoveResult> removePreview(int port, {bool confirm = false}) async {
    if (removeRefusal != null) throw removeRefusal!;
    return super.removePreview(port, confirm: confirm);
  }
}

class _Actions extends LinkActions {
  final done = <(String, String)>[];

  @override
  Future<bool> openInApp(String url) async {
    done.add(('in-app', url));
    return true;
  }

  @override
  Future<bool> openExternally(String url) async {
    done.add(('external', url));
    return true;
  }

  @override
  Future<void> copy(String text) async => done.add(('copy', text));

  @override
  Future<void> share(String text, {Rect? origin}) async => done.add(('share', text));
}

PreviewList _list(List<Preview> previews) =>
    PreviewList(serverTime: designMoment, seq: Seq.parse('e7:1'), previews: previews);

Preview _shared(int port, {PreviewState state = PreviewState.up}) => Preview(
  port: port,
  name: 'web-$port',
  shared: true,
  state: state,
  latencyMs: 3,
  urls: PreviewUrls(public: ['https://$port-devbox.example.dev/'], local: ['http://127.0.0.1:$port/']),
);

Future<(_Actions, _Link)> _open(WidgetTester tester, {_Link? link, String route = Routes.previews}) async {
  final actions = _Actions();
  final box = link ?? _Link();
  await pumpDemoApp(tester, link: box, overrides: [linkActionsProvider.overrideWithValue(actions)]);
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(route);
  await tester.pumpAndSettle();
  return (actions, box);
}

/// The haptics asked of the platform.
List<String> _haptics(WidgetTester tester) {
  final felt = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'HapticFeedback.vibrate') felt.add('${call.arguments ?? 'vibrate'}');
    return null;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
  return felt;
}

void main() {
  testWidgets('shared servers come first, then the detected ones, each in its section', (tester) async {
    await _open(tester);
    final shared = tester.getTopLeft(find.byKey(const Key('preview-5173-row'))).dy;
    final down = tester.getTopLeft(find.byKey(const Key('preview-8080-row'))).dy;
    final detected = tester.getTopLeft(find.byKey(const Key('preview-8000-row'))).dy;
    final detectedHead = tester.getTopLeft(find.text('DETECTED, NOT SHARED')).dy;
    expect(shared < down && down < detectedHead && detectedHead < detected, isTrue);
  });

  testWidgets('a tap on a shared server that answers opens it in the browser view', (tester) async {
    final (actions, _) = await _open(tester);
    await tester.tap(find.byKey(const Key('preview-5173-row')));
    await tester.pumpAndSettle();
    expect(actions.done, [('in-app', 'https://5173-devbox.example.dev/')]);
    expect(find.byKey(const Key('preview-copy')), findsNothing); // no sheet
  });

  testWidgets('a tap on a server that is down gives its sheet, with nothing to open', (tester) async {
    final (actions, _) = await _open(tester);
    await tester.tap(find.byKey(const Key('preview-8080-row')));
    await tester.pumpAndSettle();
    expect(find.text('api-docs'), findsOneWidget); // the sheet's title (the row's name is rich text)
    expect(find.byKey(const Key('preview-open')), findsNothing);
    expect(find.byKey(const Key('preview-copy')), findsOneWidget);
    expect(actions.done, isEmpty);
  });

  testWidgets('a long press gives the sheet: Open, Open in another app, Copy link, Share', (tester) async {
    final felt = _haptics(tester);
    final (actions, _) = await _open(tester);
    await tester.longPress(find.byKey(const Key('preview-5173-row')));
    await tester.pumpAndSettle();
    expect(felt, isNotEmpty);
    for (final k in ['preview-open', 'preview-open-external', 'preview-copy', 'preview-share']) {
      expect(find.byKey(Key(k)), findsOneWidget, reason: k);
    }
    await tester.tap(find.byKey(const Key('preview-open-external')));
    await tester.pumpAndSettle();
    expect(actions.done, [('external', 'https://5173-devbox.example.dev/')]);
  });

  testWidgets('a detected server offers the command that shares it', (tester) async {
    final (actions, _) = await _open(tester);
    await tester.tap(find.byKey(const Key('preview-8000-row')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('preview-copy-command')));
    await tester.pumpAndSettle();
    expect(actions.done, [('copy', 'swarmbox-preview 8000')]);
  });

  testWidgets('swiping a row uncovers Share and Copy', (tester) async {
    final (actions, _) = await _open(tester);
    await tester.drag(find.byKey(const Key('preview-5173-row')), const Offset(-200, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('preview-5173-share')));
    await tester.pumpAndSettle();
    await tester.drag(find.byKey(const Key('preview-5173-row')), const Offset(-200, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('preview-5173-copy')));
    await tester.pumpAndSettle();
    expect(actions.done, [('share', 'https://5173-devbox.example.dev/'), ('copy', 'https://5173-devbox.example.dev/')]);
  });

  testWidgets('a short swipe springs back and a tap still opens', (tester) async {
    final (actions, _) = await _open(tester);
    await tester.drag(find.byKey(const Key('preview-5173-row')), const Offset(-30, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('preview-5173-row')));
    await tester.pumpAndSettle();
    expect(actions.done, [('in-app', 'https://5173-devbox.example.dev/')]);
  });

  testWidgets('with no server, the empty state copies the command', (tester) async {
    final (actions, _) = await _open(tester, link: _Link(lists: [_list(const [])]));
    expect(find.byKey(const Key('previews-empty')), findsOneWidget);
    await tester.tap(find.byKey(const Key('previews-copy-command')));
    await tester.pumpAndSettle();
    expect(actions.done, [('copy', 'swarmbox-preview <port>')]);
  });

  testWidgets('the list is read again every 10 s while it is seen, and on a pull', (tester) async {
    final (_, link) = await _open(tester);
    final first = link.reads;
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(link.reads, first + 1);
    await tester.fling(find.byKey(const Key('previews')), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(link.reads, first + 2);
  });

  testWidgets('a server that comes up while the list is seen arrives with a light haptic', (tester) async {
    final felt = _haptics(tester);
    final (_, _) = await _open(
      tester,
      link: _Link(
        lists: [
          _list([_shared(5173)]),
          _list([_shared(5173), _shared(3000)]),
        ],
      ),
    );
    expect(find.byKey(const Key('preview-3000-row')), findsNothing);
    expect(felt, isEmpty);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('preview-3000-row')), findsOneWidget);
    expect(felt, contains('HapticFeedbackType.lightImpact'));
  });

  testWidgets('without the capability, Settings has no way in', (tester) async {
    await _open(tester, link: _Link(capable: false), route: Routes.settings);
    expect(find.byKey(const Key('to-previews')), findsNothing);
  });

  testWidgets('with it, Settings › This box opens Previews', (tester) async {
    await _open(tester, route: Routes.settings);
    await tester.tap(find.byKey(const Key('to-previews')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('preview-5173-row')), findsOneWidget);
  });

  testWidgets('leading full swipe on a detected server shares it with haptic and offers its link', (tester) async {
    final felt = _haptics(tester);
    final (actions, _) = await _open(tester);
    expect(find.text('DETECTED, NOT SHARED'), findsOneWidget);
    // Full swipe right across the 800 px test viewport (> 65%).
    await tester.drag(find.byKey(const Key('preview-8000-row')), const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(felt, contains('HapticFeedbackType.mediumImpact'));
    expect(find.text('DETECTED, NOT SHARED'), findsNothing);
    expect(find.byKey(const Key('preview-8000-row')), findsOneWidget);
    // Snackbar offers its link immediately.
    await tester.tap(find.text('Copy link'));
    await tester.pumpAndSettle();
    expect(actions.done, [('copy', 'https://8000-devbox.example.dev/')]);
  });

  testWidgets('context sheet on a detected server shares it as a preview', (tester) async {
    await _open(tester);
    await tester.tap(find.byKey(const Key('preview-8000-row')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('preview-share-server')), findsOneWidget);
    await tester.tap(find.byKey(const Key('preview-share-server')));
    await tester.pumpAndSettle();
    expect(find.text('DETECTED, NOT SHARED'), findsNothing);
    expect(find.byKey(const Key('preview-8000-row')), findsOneWidget);
  });

  testWidgets('stopping a live shared preview opens a destructive confirm before removing', (tester) async {
    await _open(tester);
    // Full swipe left on live :5173 opens the confirm dialog.
    await tester.drag(find.byKey(const Key('preview-5173-row')), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('preview-stop-confirm')), findsOneWidget);
    expect(find.textContaining(':5173 stops being reachable'), findsOneWidget);
    // Cancel leaves it in Shared.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const Key('preview-5173-row'))).dy <
          tester.getTopLeft(find.text('DETECTED, NOT SHARED')).dy,
      isTrue,
    );
    // Confirm moves :5173 back to Detected.
    await tester.drag(find.byKey(const Key('preview-5173-row')), const Offset(-600, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('preview-stop-confirm-ok')));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const Key('preview-5173-row'))).dy >
          tester.getTopLeft(find.text('DETECTED, NOT SHARED')).dy,
      isTrue,
    );
  });

  testWidgets('stopping a down shared preview removes it at once with Undo that shares it again', (tester) async {
    await _open(tester);
    await tester.drag(find.byKey(const Key('preview-8080-row')), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('preview-stop-confirm')), findsNothing);
    expect(find.byKey(const Key('preview-8080-row')), findsNothing);
    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('preview-8080-row')), findsOneWidget);
  });

  testWidgets('prune footer button lists down previews in confirm and removes them', (tester) async {
    await _open(tester);
    expect(find.byKey(const Key('previews-prune')), findsOneWidget);
    await tester.tap(find.byKey(const Key('previews-prune')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('preview-prune-confirm')), findsOneWidget);
    expect(find.textContaining('api-docs'), findsWidgets);
    expect(find.textContaining(':8080'), findsWidgets);
    await tester.tap(find.byKey(const Key('preview-prune-confirm-ok')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('preview-8080-row')), findsNothing);
    expect(find.byKey(const Key('previews-prune')), findsNothing);
  });

  testWidgets('a box refusal on share or remove shows the box message in words', (tester) async {
    await _open(
      tester,
      link: _Link(
        shareRefusal: const LinkRefusal('preview_refused', 'cannot share the box web port'),
        removeRefusal: const LinkRefusal('not_shared', 'port 8080 is not shared'),
      ),
    );
    await tester.tap(find.byKey(const Key('preview-8000-row')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('preview-share-server')));
    await tester.pumpAndSettle();
    expect(find.text('cannot share the box web port'), findsOneWidget);

    await tester.drag(find.byKey(const Key('preview-8080-row')), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('port 8080 is not shared'), findsOneWidget);
  });

  testWidgets('without previews.manage, writes are hidden on swipes/footer and disabled with reason in sheet', (
    tester,
  ) async {
    final (actions, _) = await _open(tester, link: _Link(canManage: false));
    expect(find.byKey(const Key('previews-prune')), findsNothing);
    // Detected sheet disables Share as a preview with reason, keeps Copy command working.
    await tester.tap(find.byKey(const Key('preview-8000-row')));
    await tester.pumpAndSettle();
    expect(find.text('Update the box to manage previews here'), findsOneWidget);
    await tester.tap(find.byKey(const Key('preview-share-server')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('preview-copy-command')), findsOneWidget); // sheet stayed open
    await tester.tap(find.byKey(const Key('preview-copy-command')));
    await tester.pumpAndSettle();
    expect(actions.done, [('copy', 'swarmbox-preview 8000')]);
  });

  testWidgets('when the link is not live, writes explain why in the sheet and prune is disabled', (tester) async {
    await _open(tester, link: _Link(health: LinkHealth.degraded));
    expect(tester.widget<TextButton>(find.byKey(const Key('previews-prune'))).onPressed, isNull);
    expect(find.text('Waiting for the box connection'), findsNothing, reason: 'offline, the banner above says it');
    await tester.tap(find.byKey(const Key('preview-8080-row')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('preview-stop-sharing')), findsOneWidget);
    expect(find.text('Waiting for the box connection'), findsWidgets);
  });

  testWidgets('screen readers get preview writes as custom semantics actions', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await _open(tester);
      final detectedNode = tester.getSemantics(find.byKey(const ValueKey('preview-8000')));
      final detectedLabels = <String>[];
      void collect(SemanticsNode n, List<String> out) {
        final ids = n.getSemanticsData().customSemanticsActionIds;
        if (ids != null) {
          for (final id in ids) {
            final a = CustomSemanticsAction.getAction(id);
            if (a?.label != null) out.add(a!.label!);
          }
        }
        n.visitChildren((c) {
          collect(c, out);
          return true;
        });
      }

      collect(detectedNode, detectedLabels);
      expect(detectedLabels, containsAll(['Share as a preview', 'Copy command']));

      final sharedNode = tester.getSemantics(find.byKey(const ValueKey('preview-5173')));
      final sharedLabels = <String>[];
      collect(sharedNode, sharedLabels);
      expect(sharedLabels, containsAll(['Share', 'Copy link', 'Stop sharing']));
    } finally {
      semantics.dispose();
    }
  });

  group('cameUp', () {
    PreviewRow row(int port, PreviewHealth health, {bool shared = true}) =>
        PreviewRow(port: port, shared: shared, health: health);

    test('nothing on the first read', () {
      expect(cameUp(null, [row(1, PreviewHealth.up)]), isEmpty);
    });

    test('a new server that answers, and one alive again after being down', () {
      final before = [row(1, PreviewHealth.up), row(2, PreviewHealth.down)];
      final now = [row(1, PreviewHealth.up), row(2, PreviewHealth.up), row(3, PreviewHealth.listening)];
      expect(cameUp(before, now), {2, 3});
    });

    test('a detected server that was just shared', () {
      final before = [row(8000, PreviewHealth.listening, shared: false)];
      final now = [row(8000, PreviewHealth.listening)];
      expect(cameUp(before, now), {8000});
    });

    test('not a new server that is down', () {
      expect(cameUp(const [], [row(4, PreviewHealth.down)]), isEmpty);
    });
  });
}
