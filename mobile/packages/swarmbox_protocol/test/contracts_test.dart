// The contract of /m/v1 (contracts/m-v1 at the repository root) checks itself here: every example is valid against the
// schema of its folder, every example under invalid/ is not, and every schema the box answers with has examples. The box's
// own tests check its responses against the same files (wave 3 of mobile/docs/plan.md).
import 'dart:convert';
import 'dart:io';

import 'package:json_schema/json_schema.dart';
import 'package:test/test.dart';

const _contracts = '../../../contracts/m-v1';
const _base = 'https://swarmbox.dev/contracts/m-v1/';

/// The schemas that are not a message of their own (only referred to), so they need no examples.
const _definitionsOnly = {
  'common',
  'agent',
  'folder',
  'worktree',
  'parked',
  'sysop',
  'goal',
  'step',
  'approval',
  'question',
  'summary',
  'dialog',
  'file',
};

Object? _json(File f) => jsonDecode(f.readAsStringSync());

String _name(FileSystemEntity e) => e.uri.pathSegments.where((s) => s.isNotEmpty).last;

final Map<String, Object?> _schemaFiles = {
  for (final f in Directory('$_contracts/schemas').listSync().whereType<File>().where((f) => f.path.endsWith('.json')))
    _name(f): _json(f),
};

JsonSchema _schema(String name) => JsonSchema.create(
  _schemaFiles['$name.schema.json']!,
  refProvider: RefProvider.sync((ref) {
    final file = Uri.parse(ref).removeFragment().toString().replaceFirst(_base, '');
    final json = _schemaFiles[file];
    if (json == null) throw StateError('unknown schema $ref');
    return json as Map<String, Object?>;
  }),
);

List<File> _examples(String dir) {
  final d = Directory(dir);
  if (!d.existsSync()) return const [];
  return d.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
}

void main() {
  test('every schema is draft 2020-12 with its own \$id under the contract base', () {
    expect(_schemaFiles, isNotEmpty);
    for (final MapEntry(:key, :value) in _schemaFiles.entries) {
      final s = value! as Map<String, Object?>;
      expect(s[r'$schema'], 'https://json-schema.org/draft/2020-12/schema', reason: key);
      expect(s[r'$id'], '$_base$key', reason: key);
    }
  });

  final folders = Directory('$_contracts/examples').listSync().whereType<Directory>().map(_name).toList()..sort();

  test('every example folder names a schema, and every message schema has examples', () {
    final messages = {for (final f in _schemaFiles.keys) f.replaceFirst('.schema.json', '')}
        .difference(_definitionsOnly);
    expect(folders.toSet(), messages);
    for (final name in messages) {
      expect(_examples('$_contracts/examples/$name'), isNotEmpty, reason: '$name has no example');
    }
  });

  for (final name in folders) {
    group(name, () {
      final schema = _schema(name);
      for (final file in _examples('$_contracts/examples/$name')) {
        test('${_name(file)} is valid', () {
          final result = schema.validate(_json(file));
          expect(result.errors, isEmpty, reason: result.errors.join('\n'));
        });
      }
      for (final file in _examples('$_contracts/examples/$name/invalid')) {
        test('invalid/${_name(file)} is refused', () {
          expect(schema.validate(_json(file)).isValid, isFalse);
        });
      }
    });
  }
}
