/// What `GET /m/v1/meta` says about a box.
///
/// A tolerant reader: fields it does not know are ignored, so a newer box
/// never breaks an older app; a capability it does not know is kept as text.
class BoxMeta {
  const BoxMeta({
    required this.apiVersion,
    required this.boxVersion,
    this.capabilities = const {},
  });

  /// Reads the JSON object of `GET /m/v1/meta`.
  ///
  /// Throws a [FormatException] when `api_version` or `box_version` is
  /// missing or not a string. `capabilities` may be missing (none); entries
  /// that are not strings are skipped.
  factory BoxMeta.fromJson(Map<String, Object?> json) {
    String text(String key) => switch (json[key]) {
          final String v => v,
          _ => throw FormatException('meta: "$key" must be a string', json),
        };
    final caps = switch (json['capabilities']) {
      final List<Object?> list => list.whereType<String>().toSet(),
      _ => const <String>{},
    };
    return BoxMeta(
      apiVersion: text('api_version'),
      boxVersion: text('box_version'),
      capabilities: Set.unmodifiable(caps),
    );
  }

  /// The Mobile API version the box serves, `major.minor` (for example `1.0`).
  final String apiVersion;

  /// The box's own version (its `VERSION` file).
  final String boxVersion;

  /// What this box can do: `sysop`, `voice.box_stt`, `terminal`, `push.relay`,
  /// `automations`, `worktrees`, and any the app does not know yet.
  final Set<String> capabilities;

  bool has(String capability) => capabilities.contains(capability);

  Map<String, Object?> toJson() => {
        'api_version': apiVersion,
        'box_version': boxVersion,
        'capabilities': capabilities.toList(),
      };

  @override
  String toString() =>
      'BoxMeta(api $apiVersion, box $boxVersion, ${capabilities.join(', ')})';
}
