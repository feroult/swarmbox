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
}
