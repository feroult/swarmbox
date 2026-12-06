// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'previews.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_PreviewList _$PreviewListFromJson(Map<String, dynamic> json) => $checkedCreate('_PreviewList', json, (
  $checkedConvert,
) {
  final val = _PreviewList(
    serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
    seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
    previews: $checkedConvert(
      'previews',
      (v) =>
          (v as List<dynamic>?)?.map((e) => Preview.fromJson(e as Map<String, dynamic>)).toList() ?? const <Preview>[],
    ),
  );
  return val;
}, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$PreviewListToJson(_PreviewList instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'previews': instance.previews.map((e) => e.toJson()).toList(),
};

_Preview _$PreviewFromJson(Map<String, dynamic> json) => $checkedCreate('_Preview', json, ($checkedConvert) {
  final val = _Preview(
    port: $checkedConvert('port', (v) => (v as num).toInt()),
    name: $checkedConvert('name', (v) => v as String?),
    shared: $checkedConvert('shared', (v) => v as bool),
    state: $checkedConvert('state', (v) => $enumDecode(_$PreviewStateEnumMap, v, unknownValue: PreviewState.unknown)),
    latencyMs: $checkedConvert('latency_ms', (v) => (v as num?)?.toInt()),
    httpStatus: $checkedConvert('http_status', (v) => (v as num?)?.toInt()),
    title: $checkedConvert('title', (v) => v as String?),
    urls: $checkedConvert('urls', (v) => PreviewUrls.fromJson(v as Map<String, dynamic>)),
    repo: $checkedConvert('repo', (v) => v == null ? null : PreviewRepo.fromJson(v as Map<String, dynamic>)),
    command: $checkedConvert('command', (v) => v as String?),
    addedAt: $checkedConvert('added_at', (v) => const NullableTimestampConverter().fromJson(v as String?)),
  );
  return val;
}, fieldKeyMap: const {'latencyMs': 'latency_ms', 'httpStatus': 'http_status', 'addedAt': 'added_at'});

Map<String, dynamic> _$PreviewToJson(_Preview instance) => <String, dynamic>{
  'port': instance.port,
  'name': instance.name,
  'shared': instance.shared,
  'state': _$PreviewStateEnumMap[instance.state]!,
  'latency_ms': instance.latencyMs,
  'http_status': instance.httpStatus,
  'title': instance.title,
  'urls': instance.urls.toJson(),
  'repo': instance.repo?.toJson(),
  'command': instance.command,
  'added_at': const NullableTimestampConverter().toJson(instance.addedAt),
};

const _$PreviewStateEnumMap = {
  PreviewState.up: 'up',
  PreviewState.listening: 'listening',
  PreviewState.down: 'down',
  PreviewState.unknown: 'unknown',
};

_PreviewUrls _$PreviewUrlsFromJson(Map<String, dynamic> json) => $checkedCreate('_PreviewUrls', json, (
  $checkedConvert,
) {
  final val = _PreviewUrls(
    public: $checkedConvert(
      'public',
      (v) => (v as List<dynamic>?)?.map((e) => e as String).toList() ?? const <String>[],
    ),
    local: $checkedConvert('local', (v) => (v as List<dynamic>?)?.map((e) => e as String).toList() ?? const <String>[]),
  );
  return val;
});

Map<String, dynamic> _$PreviewUrlsToJson(_PreviewUrls instance) => <String, dynamic>{
  'public': instance.public,
  'local': instance.local,
};

_PreviewRepo _$PreviewRepoFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_PreviewRepo', json, ($checkedConvert) {
      final val = _PreviewRepo(
        name: $checkedConvert('name', (v) => v as String),
        path: $checkedConvert('path', (v) => v as String),
        branch: $checkedConvert('branch', (v) => v as String?),
        isWorktree: $checkedConvert('is_worktree', (v) => v as bool),
      );
      return val;
    }, fieldKeyMap: const {'isWorktree': 'is_worktree'});

Map<String, dynamic> _$PreviewRepoToJson(_PreviewRepo instance) => <String, dynamic>{
  'name': instance.name,
  'path': instance.path,
  'branch': instance.branch,
  'is_worktree': instance.isWorktree,
};
