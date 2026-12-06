// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'files.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_FileStat _$FileStatFromJson(Map<String, dynamic> json) => $checkedCreate('_FileStat', json, ($checkedConvert) {
  final val = _FileStat(
    serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
    seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
    path: $checkedConvert('path', (v) => v as String),
    name: $checkedConvert('name', (v) => v as String),
    dir: $checkedConvert('dir', (v) => v as String),
    kind: $checkedConvert('kind', (v) => $enumDecode(_$FileKindEnumMap, v, unknownValue: FileKind.unknown)),
    category: $checkedConvert(
      'category',
      (v) => $enumDecode(_$FileCategoryEnumMap, v, unknownValue: FileCategory.unknown),
    ),
    mime: $checkedConvert('mime', (v) => v as String),
    size: $checkedConvert('size', (v) => (v as num).toInt()),
    mtime: $checkedConvert('mtime', (v) => const TimestampConverter().fromJson(v as String)),
    line: $checkedConvert('line', (v) => (v as num?)?.toInt()),
    endLine: $checkedConvert('end_line', (v) => (v as num?)?.toInt()),
    col: $checkedConvert('col', (v) => (v as num?)?.toInt()),
  );
  return val;
}, fieldKeyMap: const {'serverTime': 'server_time', 'endLine': 'end_line'});

Map<String, dynamic> _$FileStatToJson(_FileStat instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'path': instance.path,
  'name': instance.name,
  'dir': instance.dir,
  'kind': _$FileKindEnumMap[instance.kind]!,
  'category': _$FileCategoryEnumMap[instance.category]!,
  'mime': instance.mime,
  'size': instance.size,
  'mtime': const TimestampConverter().toJson(instance.mtime),
  'line': instance.line,
  'end_line': instance.endLine,
  'col': instance.col,
};

const _$FileKindEnumMap = {
  FileKind.dir: 'dir',
  FileKind.file: 'file',
  FileKind.other: 'other',
  FileKind.unknown: 'unknown',
};

const _$FileCategoryEnumMap = {
  FileCategory.dir: 'dir',
  FileCategory.image: 'image',
  FileCategory.markdown: 'markdown',
  FileCategory.html: 'html',
  FileCategory.pdf: 'pdf',
  FileCategory.video: 'video',
  FileCategory.audio: 'audio',
  FileCategory.json: 'json',
  FileCategory.code: 'code',
  FileCategory.binary: 'binary',
  FileCategory.unknown: 'unknown',
};

_FileList _$FileListFromJson(Map<String, dynamic> json) => $checkedCreate('_FileList', json, ($checkedConvert) {
  final val = _FileList(
    serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
    seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
    path: $checkedConvert('path', (v) => v as String),
    entries: $checkedConvert(
      'entries',
      (v) =>
          (v as List<dynamic>?)?.map((e) => FileEntry.fromJson(e as Map<String, dynamic>)).toList() ??
          const <FileEntry>[],
    ),
    truncated: $checkedConvert('truncated', (v) => v as bool),
    omitted: $checkedConvert('omitted', (v) => (v as num).toInt()),
    omittedAtLeast: $checkedConvert('omitted_at_least', (v) => v as bool),
  );
  return val;
}, fieldKeyMap: const {'serverTime': 'server_time', 'omittedAtLeast': 'omitted_at_least'});

Map<String, dynamic> _$FileListToJson(_FileList instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'path': instance.path,
  'entries': instance.entries.map((e) => e.toJson()).toList(),
  'truncated': instance.truncated,
  'omitted': instance.omitted,
  'omitted_at_least': instance.omittedAtLeast,
};

_FileEntry _$FileEntryFromJson(Map<String, dynamic> json) => $checkedCreate('_FileEntry', json, ($checkedConvert) {
  final val = _FileEntry(
    name: $checkedConvert('name', (v) => v as String),
    path: $checkedConvert('path', (v) => v as String),
    kind: $checkedConvert('kind', (v) => $enumDecode(_$FileKindEnumMap, v, unknownValue: FileKind.unknown)),
    category: $checkedConvert(
      'category',
      (v) => $enumDecode(_$FileCategoryEnumMap, v, unknownValue: FileCategory.unknown),
    ),
    size: $checkedConvert('size', (v) => (v as num).toInt()),
    mtime: $checkedConvert('mtime', (v) => const TimestampConverter().fromJson(v as String)),
  );
  return val;
});

Map<String, dynamic> _$FileEntryToJson(_FileEntry instance) => <String, dynamic>{
  'name': instance.name,
  'path': instance.path,
  'kind': _$FileKindEnumMap[instance.kind]!,
  'category': _$FileCategoryEnumMap[instance.category]!,
  'size': instance.size,
  'mtime': const TimestampConverter().toJson(instance.mtime),
};

_FileText _$FileTextFromJson(Map<String, dynamic> json) => $checkedCreate('_FileText', json, ($checkedConvert) {
  final val = _FileText(
    serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
    seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
    path: $checkedConvert('path', (v) => v as String),
    name: $checkedConvert('name', (v) => v as String),
    category: $checkedConvert(
      'category',
      (v) => $enumDecode(_$FileCategoryEnumMap, v, unknownValue: FileCategory.unknown),
    ),
    mime: $checkedConvert('mime', (v) => v as String),
    size: $checkedConvert('size', (v) => (v as num).toInt()),
    mtime: $checkedConvert('mtime', (v) => const TimestampConverter().fromJson(v as String)),
    text: $checkedConvert('text', (v) => v as String),
    truncated: $checkedConvert('truncated', (v) => v as bool),
    encoding: $checkedConvert(
      'encoding',
      (v) => $enumDecode(_$TextEncodingEnumMap, v, unknownValue: TextEncoding.unknown),
    ),
  );
  return val;
}, fieldKeyMap: const {'serverTime': 'server_time'});

Map<String, dynamic> _$FileTextToJson(_FileText instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'path': instance.path,
  'name': instance.name,
  'category': _$FileCategoryEnumMap[instance.category]!,
  'mime': instance.mime,
  'size': instance.size,
  'mtime': const TimestampConverter().toJson(instance.mtime),
  'text': instance.text,
  'truncated': instance.truncated,
  'encoding': _$TextEncodingEnumMap[instance.encoding]!,
};

const _$TextEncodingEnumMap = {TextEncoding.utf8: 'utf-8', TextEncoding.unknown: 'unknown'};
