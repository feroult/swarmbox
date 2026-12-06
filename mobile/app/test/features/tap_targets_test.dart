import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/l10n/generated/app_localizations_en.dart';
import 'package:swarmbox/router/router.dart';
import 'package:swarmbox/router/routes.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../support/app_harness.dart';

/// The controls of the sysop's screens, the Lens and the terminal are a thumb's size (Android's 48 × 48 guideline;
/// 06-quality.md) and each says what it does; the icons in them keep their drawn size. The screens also hold
/// `swarmbox_ui`'s and other features' controls, which are not these: the guideline runs on the nodes of the controls
/// named here, and the labels on the whole screen.
Future<void> _go(WidgetTester tester, String route) async {
  ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go(route);
  await tester.pumpAndSettle();
}

final _android = androidTapTargetGuideline as MinimumTapTargetGuideline;

/// Android's tap target guideline, on the semantics nodes under [controls] only.
class _TapTargetsOf extends MinimumTapTargetGuideline {
  _TapTargetsOf(this.ids) : super(size: _android.size, link: _android.link);

  final Set<int> ids;

  @override
  bool shouldSkipNode(SemanticsNode node) => !ids.contains(node.id) || super.shouldSkipNode(node);
}

/// The tappable semantics node at the centre of each of [controls]: the innermost one there, in physical pixels.
Set<int> _nodesAt(WidgetTester tester, List<Finder> controls) {
  final view = tester.binding.renderViews.first;
  final root = view.owner!.semanticsOwner!.rootSemanticsNode!;
  final dpr = view.flutterView.devicePixelRatio;
  final ids = <int>{};
  for (final control in controls) {
    expect(control, findsOneWidget);
    final centre = tester.getCenter(control) * dpr;
    int? found;
    void visit(SemanticsNode node, Matrix4 toView) {
      final transform = node.transform == null ? toView : (toView.clone()..multiply(node.transform!));
      final data = node.getSemanticsData();
      if (!node.isMergedIntoParent &&
          data.hasAction(SemanticsAction.tap) &&
          MatrixUtils.transformRect(transform, node.rect).contains(centre)) {
        found = node.id;
      }
      node.visitChildren((child) {
        visit(child, transform);
        return true;
      });
    }

    visit(root, Matrix4.identity());
    expect(found, isNotNull, reason: '$control has a tappable node');
    ids.add(found!);
  }
  return ids;
}

Future<void> _meetsGuidelines(WidgetTester tester, List<Key> controls) async {
  final ids = _nodesAt(tester, [for (final k in controls) find.byKey(k)]);
  await expectLater(tester, meetsGuideline(_TapTargetsOf(ids)));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}

void main() {
  testWidgets('the sysop screen: its head, a group, a worktree and the dock', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpDemoApp(tester);
    await _meetsGuidelines(tester, const [
      Key('head-link'),
      Key('to-inbox'),
      Key('to-new-session'),
      Key('group-shop-api'),
      Key('add-shop-api'),
      Key('fold-shop-api'),
      Key('home-search-field'),
    ]);
    await tester.ensureVisible(find.byKey(const Key('merge-wt_retry-jitter')));
    await tester.pumpAndSettle();
    await _meetsGuidelines(tester, const [Key('merge-wt_retry-jitter')]);
    handle.dispose();
  });

  testWidgets('the sysop chat: its header, the question block and the capsule', (tester) async {
    final handle = tester.ensureSemantics();
    final demo = await pumpDemoApp(tester);
    await _go(tester, Routes.sysopChat);
    demo.box.ask(
      Question(
        questionId: 'q7',
        goalId: 'g42',
        text: 'Which shell installs libpq-dev?',
        options: const ['shop-api', 'podman'],
        state: QuestionState.pending,
        deadline: designMoment.add(const Duration(minutes: 4)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('answer-words')));
    await tester.enterText(find.byKey(const Key('answer-words')), 'a new shell');
    await tester.pumpAndSettle();
    await _meetsGuidelines(tester, const [Key('sysop-chat-menu'), Key('answer-send')]);
    // No live goal and nobody pointed at: the dock is the capsule, the mic inside it, Send once there is text.
    demo.box.stop();
    await tester.pumpAndSettle();
    await _meetsGuidelines(tester, const [Key('dock-speak')]);
    await tester.enterText(find.byKey(const Key('dock-field')), 'ship it');
    await tester.pumpAndSettle();
    await _meetsGuidelines(tester, const [Key('dock-send')]);
    handle.dispose();
  });

  testWidgets('the Lens: its terminal button and More keys', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpDemoApp(tester);
    await _go(tester, Routes.lens('t2'));
    await _meetsGuidelines(tester, const [Key('open-agent-terminal'), Key('dialog-more-keys')]);
    handle.dispose();
  });

  testWidgets('the terminal screen: its mic', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpDemoApp(tester);
    await _go(tester, Routes.terminal('t1'));
    await _meetsGuidelines(tester, const [Key('terminal-speak')]);
    handle.dispose();
  });

  testWidgets('the reset dialog and its snack bar read the ARB', (tester) async {
    final en = AppLocalizationsEn();
    await pumpDemoApp(tester);
    await _go(tester, Routes.sysopChat);
    await tester.tap(find.byKey(const Key('sysop-chat-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sysop-reset-button')));
    await tester.pumpAndSettle();
    expect(find.text(en.sysopResetTitle), findsOneWidget);
    expect(find.text(en.sysopResetBody), findsOneWidget);
    expect(find.text(en.sysopResetConfirm), findsOneWidget);
    await tester.tap(find.byKey(const Key('sysop-reset-confirm')));
    await tester.pumpAndSettle();
    expect(find.text(en.sysopResetDone), findsOneWidget);
  });
}
