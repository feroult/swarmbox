import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swarmbox/core/connection/box_link.dart';
import 'package:swarmbox/core/connection/demo_link.dart';
import 'package:swarmbox/core/storage/local_cache.dart';
import 'package:swarmbox/features/sysop/application/new_session.dart';
import 'package:swarmbox/features/sysop/presentation/new_session/new_folder.dart';
import 'package:swarmbox_fake/swarmbox_fake.dart';
import 'package:swarmbox_protocol/swarmbox_protocol.dart';

import '../support/app_harness.dart';

/// The demo box, with what New session asked of it, and a refusal to give when one is set.
class _Link extends DemoLink {
  _Link() : super(box: FakeBox.design(clock: () => designMoment));

  final created = <({String kind, String? cwd, String? worktreeChoice})>[];
  final newFolders = <NewFolderRequest?>[];
  final sent = <(String, String)>[];
  LinkRefusal? refuse;

  /// Capabilities the box is made not to serve.
  Set<String> lacks = const {};

  @override
  Set<String> get capabilities => super.capabilities.difference(lacks);

  @override
  Future<CreateAgentResult> createAgent({
    required String kind,
    String? cwd,
    String? title,
    String? worktreeChoice,
    String? resume,
    NewFolderRequest? newFolder,
  }) {
    created.add((kind: kind, cwd: cwd, worktreeChoice: worktreeChoice));
    newFolders.add(newFolder);
    final r = refuse;
    if (r != null) throw r;
    return super.createAgent(
      kind: kind,
      cwd: cwd,
      title: title,
      worktreeChoice: worktreeChoice,
      resume: resume,
      newFolder: newFolder,
    );
  }

  @override
  Future<void> send(String agentId, {required bool input, required String text, bool stepUp = false}) async {
    sent.add((agentId, text));
  }
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('to-new-session')));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Agent pushes the list of agents; the one chosen is what starts', (tester) async {
    final link = _Link();
    await pumpDemoApp(tester, link: link);
    await _open(tester);
    await _tap(tester, 'new-session-agent');
    expect(find.byKey(const Key('new-session-agent-list')), findsOneWidget);
    await _tap(tester, 'new-session-agent-shell');
    expect(find.byKey(const Key('new-session-task')), findsNothing, reason: 'a shell takes no first task');
    await _tap(tester, 'new-session-submit');
    expect(link.created.single.kind, 'shell');
  });

  testWidgets('Where pushes the places; a repository chosen is where it starts', (tester) async {
    final link = _Link();
    await pumpDemoApp(tester, link: link);
    await _open(tester);
    await _tap(tester, 'new-session-where');
    await _tap(tester, 'new-session-repo-swarmbox');
    await _tap(tester, 'new-session-submit');
    expect(link.created.single.cwd, '~/swarmbox');
  });

  testWidgets("a repository's parts are a level further, and a part is where it starts", (tester) async {
    final link = _Link();
    await pumpDemoApp(tester, link: link);
    await _open(tester);
    await _tap(tester, 'new-session-where');
    await _tap(tester, 'new-session-parts-shop-api');
    await _tap(tester, 'new-session-part-docs');
    await _tap(tester, 'new-session-submit');
    expect(link.created.single.cwd, '~/shop-api/docs');
  });

  testWidgets('Another folder… browses the folders and gives the one shown', (tester) async {
    final link = _Link();
    await pumpDemoApp(tester, link: link);
    await _open(tester);
    await _tap(tester, 'new-session-where');
    await _tap(tester, 'new-session-another');
    await _tap(tester, 'new-session-pick-shop-api');
    await _tap(tester, 'new-session-pick-tests');
    await _tap(tester, 'new-session-use-folder');
    await _tap(tester, 'new-session-submit');
    expect(link.created.single.cwd, '~/shop-api/tests');
  });

  testWidgets('the worktree switch starts in a new worktree when on, in the same folder when off', (tester) async {
    final link = _Link();
    await pumpDemoApp(tester, link: link);
    await _open(tester);
    await _tap(tester, 'new-session-worktree-switch');
    await _tap(tester, 'new-session-submit');
    await _open(tester);
    await _tap(tester, 'new-session-worktree-switch');
    await _tap(tester, 'new-session-submit');
    expect([for (final c in link.created) c.worktreeChoice], ['same', 'new']);
  });

  testWidgets('the last choice is remembered for this box', (tester) async {
    final link = _Link();
    final cache = MemoryLocalCacheStore();
    await pumpDemoApp(tester, link: link, cache: cache);
    await _open(tester);
    await _tap(tester, 'new-session-agent');
    await _tap(tester, 'new-session-agent-codex');
    await _tap(tester, 'new-session-where');
    await _tap(tester, 'new-session-repo-swarmbox');
    await _tap(tester, 'new-session-submit');
    expect(cache.data.keys, contains(newSessionMemoryKey(link.meta.boxId)));
    await _open(tester);
    await _tap(tester, 'new-session-submit');
    expect(link.created.last, (kind: 'codex', cwd: '~/swarmbox', worktreeChoice: 'new'));
  });

  testWidgets('the keyboard Done of the first task starts it, and the task goes to the new session', (tester) async {
    final link = _Link();
    await pumpDemoApp(tester, link: link);
    await _open(tester);
    await tester.enterText(find.byKey(const Key('new-session-task')), 'write the retry tests');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(link.created, hasLength(1));
    expect(link.sent.single.$2, 'write the retry tests');
  });

  testWidgets("a refusal is said in the box's words", (tester) async {
    final link = _Link()..refuse = const LinkRefusal('missing_cwd', 'directory no longer exists: ~/gone');
    await pumpDemoApp(tester, link: link);
    await _open(tester);
    await _tap(tester, 'new-session-submit');
    expect(find.text('directory no longer exists: ~/gone'), findsOneWidget);
    expect(find.byKey(const Key('new-session-sheet')), findsOneWidget, reason: 'the form stays, to change and retry');
  });

  testWidgets('when one already works there, Open the existing one opens it', (tester) async {
    final link = _Link();
    link.box.updateBoxSettings(const UpdateBoxSettingsRequest(worktreeMode: WorktreeMode.ask));
    await pumpDemoApp(tester, link: link);
    await _open(tester);
    expect(find.byKey(const Key('new-session-worktree-switch')), findsOneWidget);
    await _tap(tester, 'new-session-submit');
    expect(link.created.single.worktreeChoice, isNull, reason: 'set to ask, the box decides');
    await _tap(tester, 'new-session-open-existing');
    expect(find.byKey(const Key('new-session-sheet')), findsNothing);
    expect(find.byKey(const Key('lens-screen')), findsOneWidget);
  });

  testWidgets('when one already works there, Start in a new worktree starts it there', (tester) async {
    final link = _Link();
    link.box.updateBoxSettings(const UpdateBoxSettingsRequest(worktreeMode: WorktreeMode.ask));
    await pumpDemoApp(tester, link: link);
    await _open(tester);
    await _tap(tester, 'new-session-submit');
    await _tap(tester, 'new-session-use-worktree');
    expect([for (final c in link.created) c.worktreeChoice], [null, 'new']);
    expect(find.byKey(const Key('new-session-sheet')), findsNothing);
  });

  testWidgets('set to ask, a repository whose agents all work in worktrees starts the next one in a new worktree', (
    tester,
  ) async {
    final link = _Link();
    final box = link.box..updateBoxSettings(const UpdateBoxSettingsRequest(worktreeMode: WorktreeMode.ask));
    final folder = box.snapshot.folders.first;
    void closeAll() {
      for (final a in box.snapshot.agents.where((a) => a.folderId == folder.folderId && a.kind != AgentKind.shell)) {
        box.closeTab(a.agentId);
      }
    }

    final model = box.snapshot.agents.firstWhere((a) => a.folderId == folder.folderId && a.kind != AgentKind.shell);
    closeAll();
    box.openTab(
      model.copyWith(
        agentId: 't-wt',
        cwd: '${folder.path}/.worktrees/sb/x',
        worktree: const AgentWorktree(branch: 'sb/x', base: 'main'),
      ),
    );
    await pumpDemoApp(tester, link: link);
    await _open(tester);
    await _tap(tester, 'new-session-submit');
    closeAll();
    await tester.pumpAndSettle();
    await _open(tester);
    await _tap(tester, 'new-session-submit');
    expect(
      [for (final c in link.created) c.worktreeChoice],
      ['new', null],
      reason: 'with none at work, the box decides',
    );
  });

  group('New folder', () {
    Future<void> named(WidgetTester tester, String name) async {
      await _tap(tester, 'new-session-where');
      await _tap(tester, 'new-session-new-folder');
      await tester.enterText(find.byKey(const Key('new-session-new-folder-name')), name);
      await tester.pumpAndSettle();
    }

    testWidgets('a new folder is made by the box with git init, and the session starts in it', (tester) async {
      final link = _Link();
      await pumpDemoApp(tester, link: link);
      await _open(tester);
      await named(tester, 'billing');
      await _tap(tester, 'new-session-new-folder-use');
      expect(find.text('billing · new'), findsOneWidget);
      expect(find.byKey(const Key('new-session-worktree-switch')), findsNothing, reason: 'no commits to branch from');
      expect(find.text('Create billing and start Claude'), findsOneWidget);
      await _tap(tester, 'new-session-submit');
      expect(link.created.single, (kind: 'claude', cwd: '~/billing', worktreeChoice: null));
      expect(link.newFolders.single, const NewFolderRequest(gitInit: true));
      expect(link.box.snapshot.folders.where((f) => f.path == '~/billing').single.git, isTrue);
      expect(find.byKey(const Key('new-session-sheet')), findsNothing);
    });

    testWidgets('git init off makes a plain folder', (tester) async {
      final link = _Link();
      await pumpDemoApp(tester, link: link);
      await _open(tester);
      await _tap(tester, 'new-session-agent');
      await _tap(tester, 'new-session-agent-shell');
      await named(tester, 'scratch');
      await _tap(tester, 'new-session-new-folder-use');
      await _tap(tester, 'new-session-git-init-switch');
      expect(find.text('Create scratch and open a shell'), findsOneWidget);
      await _tap(tester, 'new-session-submit');
      expect(link.newFolders.single, const NewFolderRequest(gitInit: false));
    });

    testWidgets('In › picks where it goes', (tester) async {
      final link = _Link();
      await pumpDemoApp(tester, link: link);
      await _open(tester);
      await named(tester, 'notes');
      await _tap(tester, 'new-session-new-folder-in');
      await _tap(tester, 'new-session-pick-shop-api');
      await _tap(tester, 'new-session-use-folder');
      expect(find.byKey(const Key('new-session-new-folder-page')), findsOneWidget, reason: 'back to the name');
      expect(find.text('Makes ~/shop-api/notes'), findsOneWidget);
      await _tap(tester, 'new-session-new-folder-use');
      await _tap(tester, 'new-session-submit');
      expect(link.created.single.cwd, '~/shop-api/notes');
    });

    testWidgets('a folder already there is said as typed, and Use that folder chooses it as it is', (tester) async {
      final link = _Link();
      await pumpDemoApp(tester, link: link);
      await _open(tester);
      await named(tester, 'swarmbox');
      expect(find.text('~/swarmbox is already there.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('new-session-new-folder-use'))).onPressed, isNull);
      await _tap(tester, 'new-session-new-folder-use-there');
      await _tap(tester, 'new-session-submit');
      expect(link.created.single.cwd, '~/swarmbox');
      expect(link.newFolders.single, isNull);
    });

    testWidgets('a path where the name goes is refused before the box', (tester) async {
      final link = _Link();
      await pumpDemoApp(tester, link: link);
      await _open(tester);
      await named(tester, '~/elsewhere');
      expect(find.text('Only the name: where it goes is In.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('new-session-new-folder-use'))).onPressed, isNull);
    });

    testWidgets("the box's refusal is said in the app's words, and the form stays", (tester) async {
      final link = _Link()
        ..refuse = const LinkRefusal('git_init_failed', 'git init failed, so the folder was not kept: x');
      await pumpDemoApp(tester, link: link);
      await _open(tester);
      await named(tester, 'billing');
      await _tap(tester, 'new-session-new-folder-use');
      await _tap(tester, 'new-session-submit');
      expect(find.textContaining('git init failed, so the box kept nothing'), findsOneWidget);
      expect(find.byKey(const Key('new-session-sheet')), findsOneWidget);
    });

    testWidgets('choosing another place leaves the new folder', (tester) async {
      final link = _Link();
      await pumpDemoApp(tester, link: link);
      await _open(tester);
      await named(tester, 'billing');
      await _tap(tester, 'new-session-new-folder-use');
      await _tap(tester, 'new-session-where');
      await _tap(tester, 'new-session-repo-swarmbox');
      await _tap(tester, 'new-session-submit');
      expect(link.newFolders.single, isNull);
      expect(link.created.single.worktreeChoice, isNotNull, reason: 'a repository has its worktree switch again');
    });

    testWidgets('a box without agents.new_folder does not offer it', (tester) async {
      final link = _Link()..lacks = {BoxCapability.agentsNewFolder};
      await pumpDemoApp(tester, link: link);
      await _open(tester);
      await _tap(tester, 'new-session-where');
      expect(find.byKey(const Key('new-session-new-folder')), findsNothing);
    });
  });

  test('a new folder goes where most repositories are, else in the home folder', () {
    expect(newFolderParent(['~/code/a', '~/code/b', '~/c']), '~/code');
    expect(newFolderParent(['~/a', '/srv/b']), '~');
    expect(newFolderParent(const []), '~');
  });

  test('a name with a path, . or .. is not a new folder name', () {
    expect(newFolderNameProblem('app'), isNull);
    expect(newFolderNameProblem('apps/web'), isNull, reason: 'the box makes the folders between');
    expect(newFolderNameProblem('/abs'), NewFolderProblem.onlyName);
    expect(newFolderNameProblem('..'), NewFolderProblem.notAName);
    expect(newFolderNameProblem('a/./b'), NewFolderProblem.notAName);
  });
}
