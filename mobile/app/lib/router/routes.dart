/// The app's paths. The shape is the design's (mobile/docs/ux/README.md §4): the sysop is home and everything opens
/// from it; Back always returns towards it. A path is also a deep link (a notification opens an agent's Lens).
abstract final class Routes {
  /// 04 · Home: pinned Sysop, repositories & worktrees, shells, quiet Inbox, and New session (+).
  static const sysop = '/';

  /// Dedicated multi-agent Sysop conversation screen.
  static const sysopChat = '/sysop';

  /// 10 · the box, the sysop's autonomy, the phone's own settings.
  static const settings = '/settings';

  /// The link to the box: its state and diagnostics (from Settings, or a tap on 04's head).
  static const connection = '/connection';

  /// 01 · pair with a box.
  static const connect = '/connect';

  /// 06 · one agent's Lens (07, its blocked dialog, is the Lens while the agent waits).
  static String lens(String agentId) => '/agents/$agentId';
  static const lensPattern = '/agents/:agentId';

  /// A tab's terminal, full screen (an agent's `>_`, its preview; a shell opens straight into it).
  static String terminal(String agentId) => '/agents/$agentId/terminal';
  static const terminalPattern = 'terminal';

  /// Settings › Language's list, where the system has no per-app language (the web, Android before 13).
  static const language = '/language';

  /// Settings › Autonomy: the sysop's levels, to change it.
  static const autonomy = '/autonomy';

  /// One of Settings › Sysop's lists (brain, model, countdown, summaries), to change it.
  static String sysopSetting(String kind) => '/sysop-settings/$kind';
  static const sysopSettingPattern = '/sysop-settings/:kind';

  /// The Box hub: the box's connection, previews, usage, files and Settings, as a grouped list (a tap on 04's head).
  static const box = '/box';

  /// The box's dev servers (shared and detected), opened in the browser view inside the app.
  static const previews = '/previews';

  /// What the agents spent: the period, a hero number, a bar per day, and the drill-downs it pushes.
  static const usage = '/usage';

  /// One of Usage's drill-downs: `agents`, `models`, `worktrees` or `cache`.
  static String usageBreakdown(String kind) => '/usage/$kind';
  static const usageBreakdownPattern = ':kind';

  /// A file of the box in the viewer: [path] as tapped (`~/…`, `/tmp/…`, a `:12` or `#L12-L30` kept), relative to
  /// [cwd] when it is relative.
  static String fileView(String path, {String? cwd}) =>
      Uri(path: fileViewPath, queryParameters: {'path': path, 'cwd': ?cwd}).toString();
  static const fileViewPath = '/files/view';

  /// The box's folders, from the home folder (M20). The hub lists the row once a screen answers this path.
  static const filesBrowse = '/files/browse';

  /// The folder browser at [path] (`~`, `~/…`, `/tmp/…`); [agentId] when it was opened from that agent's Lens, so
  /// "Tell the sysop" is about that agent.
  static String filesBrowseAt(String path, {String? agentId}) =>
      Uri(path: filesBrowse, queryParameters: {'path': path, 'agent': ?agentId}).toString();

  /// Native search screen pushed from home's pull-down (iOS) or collapsing-head (Android) search field.
  static const search = '/search';

  /// Search screen opened with an initial query (e.g. when typing directly into home's search field).
  static String searchWith(String query) =>
      query.isEmpty ? search : Uri(path: search, queryParameters: {'q': query}).toString();

  /// Home opened with a quick-action deep link (`new_session`, `speak`, `inbox`).
  static String homeAction(String action) => Uri(path: sysop, queryParameters: {'action': action}).toString();

  /// The welcome pager again, from Settings › Help (home shows it by itself on the first run).
  static const welcome = '/welcome';

  /// One of Settings › This box's lists (`agentLanguage`, `uiLanguage`, `defaultAgent`, `newSessions`), to change it.
  static String boxSetting(String kind) => '/box-settings/$kind';
  static const boxSettingPattern = '/box-settings/:kind';

  /// A worktree's screen: its commits and changed files, Merge (or Resolve with the sysop) at the bottom, Sync, Push
  /// and Remove (M18). With [merge], the screen opens its merge sheet as it arrives (home's Merge, M71).
  static String worktree(String worktreeId, {bool merge = false}) =>
      merge ? '/worktrees/$worktreeId?then=merge' : '/worktrees/$worktreeId';
  static const worktreePattern = '/worktrees/:worktreeId';

  /// One changed file's diff in a worktree, swiped to the next or previous file.
  static String worktreeDiff(String worktreeId, String file) =>
      Uri(path: '/worktrees/$worktreeId/diff', queryParameters: {'file': file}).toString();
  static const worktreeDiffPattern = 'diff';

  /// Settings › Appearance › Theme: the box's family or one of this device's own.
  static const settingsTheme = '/settings-theme';

  /// The box's administration (M56, m-v1 1.11 `box.admin`), from the Box hub: stacks, packages, addons, local models,
  /// adding a model, and the restart's reconnecting screen.
  static const adminStacks = '/box/admin/stacks';
  static const adminPackages = '/box/admin/packages';
  static const adminAddons = '/box/admin/addons';
  static const adminModels = '/box/admin/models';
  static const adminModelAdd = '/box/admin/models/add';
  static const adminRestart = '/box/admin/restart';

  /// A Mermaid diagram full screen (M77): its source in the address, so a reload or a deep link draws it again.
  static String diagram(String source) => Uri(path: diagramPath, queryParameters: {'source': source}).toString();
  static const diagramPath = '/files/diagram';

  /// The sysop's conversation opened on its Activity view: its events, automations and notes (M88).
  static const sysopActivity = '/sysop?view=activity';

  /// A repository's context (M89, m-v1 1.14 `repos.context`), from its repo sheet: the sysop's orientation, Rewrite.
  static String repoContext(String repoId) => '/repos/$repoId/context';
  static const repoContextPattern = '/repos/:repoId/context';
}
