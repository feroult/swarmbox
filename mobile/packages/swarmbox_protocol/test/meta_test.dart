import 'dart:convert';
import 'dart:io';

import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:test/test.dart';

/// An example of the contract (contracts/m-v1/examples/meta), the same file the box's tests check its answer against.
Map<String, Object?> _example(String name) =>
    jsonDecode(File('../../../contracts/m-v1/examples/meta/$name').readAsStringSync()) as Map<String, Object?>;

void main() {
  test('reads GET /m/v1/meta and ignores the fields it does not model yet', () {
    final meta = BoxMeta.fromJson(_example('box-with-sysop.json'));
    expect(meta.apiVersion, '1.0');
    expect(meta.boxVersion, '0.1.3');
    expect(meta.capabilities, {'sysop', 'voice.box_stt', 'terminal', 'worktrees', 'automations'});
    expect(meta.has('terminal'), isTrue);
    expect(meta.has('push.relay'), isFalse);
  });

  test('a capability of a newer box is kept as text', () {
    final meta = BoxMeta.fromJson({
      'api_version': '1.4',
      'box_version': '0.9.0',
      'capabilities': ['sysop', 'hologram.future'],
    });
    expect(meta.has('hologram.future'), isTrue);
  });

  test('no capabilities, or entries that are not strings, read as fewer capabilities', () {
    expect(BoxMeta.fromJson({'api_version': '1.0', 'box_version': '1'}).capabilities, isEmpty);
    final meta = BoxMeta.fromJson({
      'api_version': '1.0',
      'box_version': '1',
      'capabilities': ['sysop', 7, null],
    });
    expect(meta.capabilities, {'sysop'});
  });

  test('a missing or non-string version is a FormatException', () {
    expect(() => BoxMeta.fromJson({'box_version': '1'}), throwsFormatException);
    expect(() => BoxMeta.fromJson({'api_version': 1, 'box_version': '1'}), throwsFormatException);
  });

  test('toJson reads back to the same meta', () {
    final meta = BoxMeta.fromJson(_example('box-with-sysop.json'));
    final again = BoxMeta.fromJson(jsonDecode(jsonEncode(meta.toJson())) as Map<String, Object?>);
    expect(again.apiVersion, meta.apiVersion);
    expect(again.boxVersion, meta.boxVersion);
    expect(again.capabilities, meta.capabilities);
  });

  test('the app speaks the v1 major of the path', () {
    expect(apiBasePath, '/m/v${protocolVersion.split('.').first}');
  });
}
