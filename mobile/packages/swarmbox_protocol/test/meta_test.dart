import 'dart:convert';
import 'dart:io';

import 'package:swarmbox_protocol/swarmbox_protocol.dart';
import 'package:test/test.dart';

Map<String, Object?> _fixture(String name) =>
    jsonDecode(File('test/fixtures/$name').readAsStringSync()) as Map<String, Object?>;

void main() {
  test('reads GET /m/v1/meta and ignores the fields it does not know', () {
    final meta = BoxMeta.fromJson(_fixture('meta.json'));
    expect(meta.apiVersion, '1.0');
    expect(meta.boxVersion, '0.42.0');
    expect(meta.capabilities, {'sysop', 'voice.box_stt', 'terminal', 'worktrees', 'hologram.future'});
    expect(meta.has('terminal'), isTrue);
    expect(meta.has('push.relay'), isFalse);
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
    final meta = BoxMeta.fromJson(_fixture('meta.json'));
    final again = BoxMeta.fromJson(jsonDecode(jsonEncode(meta.toJson())) as Map<String, Object?>);
    expect(again.apiVersion, meta.apiVersion);
    expect(again.boxVersion, meta.boxVersion);
    expect(again.capabilities, meta.capabilities);
  });

  test('the app speaks the v1 major of the path', () {
    expect(apiBasePath, '/m/v${protocolVersion.split('.').first}');
  });
}
