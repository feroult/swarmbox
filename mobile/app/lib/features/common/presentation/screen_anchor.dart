import 'package:material_ui/material_ui.dart';

/// A screen's root, named `screen.<id>` in the semantics tree (`Semantics.identifier`): a stable anchor for widget
/// tests, the screenshot walk (`["screen","<id>"]`, scripts/shots/README.md) and UI automation on iOS and Android
/// (an accessibility identifier, a resource id), which no label change or button moved into a menu breaks. It is not
/// read aloud: it carries no label.
class ScreenAnchor extends StatelessWidget {
  const ScreenAnchor(this.id, {super.key, required this.child});

  /// The screen's name, kebab-case (`sysop-chat`, `lens`; a sheet's ends in `-sheet`, as `inbox-sheet`).
  final String id;
  final Widget child;

  /// The identifier a screen named [id] has in the semantics tree.
  static String identifierOf(String id) => 'screen.$id';

  @override
  Widget build(BuildContext context) =>
      Semantics(container: true, identifier: identifierOf(id), explicitChildNodes: true, child: child);
}

/// The names of the screens and sheets with a [ScreenAnchor]: the walk's `["screen","<name>"]` (scripts/shots/README.md
/// lists them too).
abstract final class ScreenIds {
  static const adminAddons = 'admin-addons';
  static const adminModelAdd = 'admin-model-add';
  static const adminModels = 'admin-models';
  static const adminPackages = 'admin-packages';
  static const adminRestart = 'admin-restart';
  static const adminStacks = 'admin-stacks';
  static const agentActionsSheet = 'agent-actions-sheet';
  static const autonomy = 'autonomy';
  static const sysopSetting = 'sysop-setting';
  static const boxHub = 'box-hub';
  static const boxSetting = 'box-setting';
  static const browse = 'browse';
  static const connect = 'connect';
  static const diagram = 'diagram';
  static const connection = 'connection';
  static const demoStoryEndSheet = 'demo-story-end-sheet';
  static const fileViewer = 'file-viewer';
  static const home = 'home';
  static const inboxSheet = 'inbox-sheet';
  static const language = 'language';
  static const lens = 'lens';
  static const newSessionSheet = 'new-session-sheet';
  static const notFound = 'not-found';
  static const previews = 'previews';
  static const repoContext = 'repo-context';
  static const search = 'search';
  static const settings = 'settings';
  static const settingsTheme = 'settings-theme';
  static const sysopChat = 'sysop-chat';
  static const terminal = 'terminal';
  static const usage = 'usage';
  static const usageBreakdown = 'usage-breakdown';
  static const welcome = 'welcome';
  static const worktree = 'worktree';
  static const worktreeDiff = 'worktree-diff';
}
