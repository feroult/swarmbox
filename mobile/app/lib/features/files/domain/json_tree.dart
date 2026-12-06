import 'dart:convert';

/// What a JSON value is, for its row's colour and words.
enum JsonType { object, array, string, number, boolean, nul }

/// One row of a folded JSON tree: a value at [depth], under its [key] (a name, or `[3]` in an array).
final class JsonRow {
  const JsonRow({
    required this.id,
    required this.depth,
    required this.key,
    required this.type,
    this.value,
    this.path = '',
    this.count = 0,
    this.open = false,
    this.closing = false,
    this.source,
  });

  /// Where the value is (the root `$`, then each key or `[i]`): what [JsonTree.toggle] takes.
  final String id;
  final int depth;

  /// Null for the root (and for a closing row).
  final String? key;

  /// Where the value is, as people write it: `paths./orders`, `servers[0].url`; empty for the root.
  final String path;
  final JsonType type;

  /// A leaf's text as JSON writes it (`"shop-api"`, `3`, `true`, `null`).
  final String? value;

  /// An object's keys or an array's items.
  final int count;

  /// A container shown open.
  final bool open;

  /// The `}` or `]` under an open container: [id] is the container's, [depth] its depth.
  final bool closing;

  /// The value itself, for [copyText].
  final Object? source;

  bool get isContainer => type == JsonType.object || type == JsonType.array;

  /// The value to copy: a leaf as JSON writes it, a container as indented JSON.
  String get copyText => isContainer ? const JsonEncoder.withIndent('  ').convert(source) : (value ?? '');
}

/// A JSON document as rows that fold: the root and its first level start open.
final class JsonTree {
  JsonTree._(this._root, this._open, this._initial);

  /// [text] parsed; throws a [FormatException] when it is not JSON.
  factory JsonTree.parse(String text) {
    final root = jsonDecode(text);
    final open = <String>{r'$'};
    if (root is Map<String, Object?>) {
      for (final k in root.keys) {
        open.add(_child(r'$', k));
      }
    } else if (root is List<Object?>) {
      for (var i = 0; i < root.length; i++) {
        open.add('\$[$i]');
      }
    }
    return JsonTree._(root, open, {...open});
  }

  final Object? _root;
  final Set<String> _open;
  final Set<String> _initial;

  static String _child(String id, String key) => '$id\u0000$key'; // a key may hold dots and slashes

  /// Opens a closed container, closes an open one.
  void toggle(String id) => _open.contains(id) ? _open.remove(id) : _open.add(id);

  /// Every container open.
  void expandAll() {
    void walk(Object? value, String id) {
      switch (value) {
        case Map<String, Object?>():
          _open.add(id);
          for (final e in value.entries) {
            walk(e.value, _child(id, e.key));
          }
        case List<Object?>():
          _open.add(id);
          for (var i = 0; i < value.length; i++) {
            walk(value[i], '$id[$i]');
          }
      }
    }

    walk(_root, r'$');
  }

  /// Back to how it opened: the root and its first level.
  void collapseAll() => _open
    ..clear()
    ..addAll(_initial);

  /// Every non-empty container is open.
  bool get allOpen {
    bool walk(Object? value, String id) => switch (value) {
      Map<String, Object?>() =>
        (value.isEmpty || _open.contains(id)) && value.entries.every((e) => walk(e.value, _child(id, e.key))),
      List<Object?>() =>
        (value.isEmpty || _open.contains(id)) &&
            [for (var i = 0; i < value.length; i++) i].every((i) => walk(value[i], '$id[$i]')),
      _ => true,
    };
    return walk(_root, r'$');
  }

  /// The rows on screen now, depth first.
  List<JsonRow> get rows {
    final out = <JsonRow>[];
    void walk(Object? value, String id, String? key, String path, int depth) {
      final open = _open.contains(id);
      switch (value) {
        case Map<String, Object?>():
          final shown = open && value.isNotEmpty;
          out.add(
            JsonRow(
              id: id,
              depth: depth,
              key: key,
              path: path,
              type: JsonType.object,
              count: value.length,
              open: shown,
              source: value,
            ),
          );
          if (shown) {
            for (final e in value.entries) {
              walk(e.value, _child(id, e.key), e.key, path.isEmpty ? e.key : '$path.${e.key}', depth + 1);
            }
            out.add(JsonRow(id: id, depth: depth, key: null, path: path, type: JsonType.object, closing: true));
          }
        case List<Object?>():
          final shown = open && value.isNotEmpty;
          out.add(
            JsonRow(
              id: id,
              depth: depth,
              key: key,
              path: path,
              type: JsonType.array,
              count: value.length,
              open: shown,
              source: value,
            ),
          );
          if (shown) {
            for (var i = 0; i < value.length; i++) {
              walk(value[i], '$id[$i]', '[$i]', '$path[$i]', depth + 1);
            }
            out.add(JsonRow(id: id, depth: depth, key: null, path: path, type: JsonType.array, closing: true));
          }
        default:
          out.add(
            JsonRow(
              id: id,
              depth: depth,
              key: key,
              path: path,
              source: value,
              type: switch (value) {
                String() => JsonType.string,
                num() => JsonType.number,
                bool() => JsonType.boolean,
                _ => JsonType.nul,
              },
              value: jsonEncode(value),
            ),
          );
      }
    }

    walk(_root, r'$', null, '', 0);
    return out;
  }
}
