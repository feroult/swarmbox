/// What a dev server's row says about it (preview-list.schema.json `state`).
enum PreviewHealth {
  /// It answers HTTP.
  up,

  /// Something listens on the port, but no HTTP answer.
  listening,

  /// Nothing listens any more.
  down,

  /// A state this app does not know yet.
  unknown,
}

/// One dev server of the box, as the Previews screen shows it.
class PreviewRow {
  const PreviewRow({
    required this.port,
    required this.shared,
    required this.health,
    this.name,
    this.latencyMs,
    this.title,
    this.publicUrl,
    this.localUrl,
    this.repoName,
    this.branch,
    this.isWorktree = false,
    this.command,
  });

  final int port;

  /// The name it was shared with (`shop-web`).
  final String? name;

  /// Shared with `swarmbox-preview` (it has a public address), or only detected.
  final bool shared;
  final PreviewHealth health;
  final int? latencyMs;

  /// The page's `<title>`.
  final String? title;

  /// The first address through the box's domains: what the app opens and shares. Null when only detected.
  final String? publicUrl;

  /// Its address on the box itself (not reachable from the phone).
  final String? localUrl;
  final String? repoName;
  final String? branch;
  final bool isWorktree;

  /// The program that listens (`vite`), never its arguments.
  final String? command;

  /// What a tap opens: the public address of a shared server that is not down; null when there is nothing to open.
  String? get openUrl => shared && health != PreviewHealth.down ? publicUrl : null;

  /// The link Copy and Share give: the public address, else the box's own.
  String? get link => publicUrl ?? localUrl;

  /// The command that shares it from the box.
  String get shareCommand => '$previewCommand $port';

  /// Whether it answers now (up or listening).
  bool get alive => health == PreviewHealth.up || health == PreviewHealth.listening;
}

/// The box's command that shares a port as a preview.
const previewCommand = 'swarmbox-preview';

/// The list in its two sections: shared first, then only detected; each in the box's order.
class PreviewSections {
  const PreviewSections({this.shared = const [], this.detected = const []});

  factory PreviewSections.of(Iterable<PreviewRow> rows) => PreviewSections(
    shared: [
      for (final r in rows)
        if (r.shared) r,
    ],
    detected: [
      for (final r in rows)
        if (!r.shared) r,
    ],
  );

  final List<PreviewRow> shared;
  final List<PreviewRow> detected;

  /// Shared previews where nothing answers anymore (eligible for prune).
  List<PreviewRow> get downShared => [
    for (final r in shared)
      if (r.health == PreviewHealth.down) r,
  ];

  bool get isEmpty => shared.isEmpty && detected.isEmpty;
  int get length => shared.length + detected.length;
}

/// The ports of [now] that came up since [before]: new in the list and alive, alive again after being down, or newly
/// shared from Detected. Empty on the first read ([before] null), so nothing slides in when the screen opens.
Set<int> cameUp(List<PreviewRow>? before, List<PreviewRow> now) {
  if (before == null) return const {};
  final was = {for (final r in before) r.port: r};
  return {
    for (final r in now)
      if ((r.alive && was[r.port]?.alive != true) || (r.shared && was[r.port]?.shared == false)) r.port,
  };
}
