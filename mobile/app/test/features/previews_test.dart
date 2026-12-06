import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/features/common/application/link_actions.dart';
import 'package:swarmbox/features/previews/domain/preview_rows.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../support/app_harness.dart';

/// The demo box, with its previews scripted: [lists] answer the reads in turn (the last one again), [capable] says
/// whether its meta has `previews`.
class _Link extends DemoLink {
  _Link({this.lists, this.capable = true}) : super(box: FakeBox.design(clock: () => designMoment));

  final List<PreviewList>? lists;
  final bool capable;
  int reads = 0;

  @override
  Set<String> get capabilities =>
      capable ? super.capabilities : {...super.capabilities.where((c) => c != BoxCapability.previews)};

  @override
  Future<PreviewList> previews() async {
    final scripted = lists;
    reads++;
    if (scripted == null) return super.previews();
    return scripted[(reads - 1).clamp(0, scripted.length - 1)];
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

  group('cameUp', () {
    PreviewRow row(int port, PreviewHealth health) => PreviewRow(port: port, shared: true, health: health);

    test('nothing on the first read', () {
      expect(cameUp(null, [row(1, PreviewHealth.up)]), isEmpty);
    });

    test('a new server that answers, and one alive again after being down', () {
      final before = [row(1, PreviewHealth.up), row(2, PreviewHealth.down)];
      final now = [row(1, PreviewHealth.up), row(2, PreviewHealth.up), row(3, PreviewHealth.listening)];
      expect(cameUp(before, now), {2, 3});
    });

    test('not a new server that is down', () {
      expect(cameUp(const [], [row(4, PreviewHealth.down)]), isEmpty);
    });
  });
}
