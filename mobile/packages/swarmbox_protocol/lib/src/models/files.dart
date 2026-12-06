import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import '../wire/seq.dart';
import 'enums.dart';

part 'files.freezed.dart';
part 'files.g.dart';

/// `GET /m/v1/files/stat?path=&cwd=` (file-stat.schema.json, 1.9): what a path points at. Paths come with the home as
/// `~` and go back to the box as they came.
@freezed
abstract class FileStat with _$FileStat {
  const factory FileStat({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,

    /// Resolved (symlinks followed), with the home as `~`.
    required String path,
    required String name,

    /// [path] for a folder, else the folder it is in.
    required String dir,
    @JsonKey(unknownEnumValue: FileKind.unknown) required FileKind kind,
    @JsonKey(unknownEnumValue: FileCategory.unknown) required FileCategory category,
    required String mime,
    required int size,
    @TimestampConverter() required DateTime mtime,

    /// The line the path pointed at (`:12`, `#L12-L30`), from 1.
    int? line,
    int? endLine,
    int? col,
  }) = _FileStat;

  factory FileStat.fromJson(Map<String, Object?> json) => _$FileStatFromJson(json);
}

/// `GET /m/v1/files/list?path=` (file-list.schema.json, 1.9): a folder's first 500 entries, folders first.
@freezed
abstract class FileList with _$FileList {
  const factory FileList({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required String path,
    @Default(<FileEntry>[]) List<FileEntry> entries,

    /// The folder holds more than [entries].
    required bool truncated,

    /// Names read but not listed.
    required int omitted,

    /// The box stopped reading names: there are more than [entries] plus [omitted].
    required bool omittedAtLeast,
  }) = _FileList;

  factory FileList.fromJson(Map<String, Object?> json) => _$FileListFromJson(json);
}

/// One entry of a [FileList].
@freezed
abstract class FileEntry with _$FileEntry {
  const factory FileEntry({
    required String name,
    required String path,
    @JsonKey(unknownEnumValue: FileKind.unknown) required FileKind kind,
    @JsonKey(unknownEnumValue: FileCategory.unknown) required FileCategory category,
    required int size,
    @TimestampConverter() required DateTime mtime,
  }) = _FileEntry;

  factory FileEntry.fromJson(Map<String, Object?> json) => _$FileEntryFromJson(json);
}

/// `GET /m/v1/files/read?path=&max=` (file-text.schema.json, 1.9): a text file's first bytes.
@freezed
abstract class FileText with _$FileText {
  const factory FileText({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    required String path,
    required String name,
    @JsonKey(unknownEnumValue: FileCategory.unknown) required FileCategory category,
    required String mime,

    /// The whole file's bytes.
    required int size,
    @TimestampConverter() required DateTime mtime,
    required String text,

    /// The file is longer than [text].
    required bool truncated,
    @JsonKey(unknownEnumValue: TextEncoding.unknown) required TextEncoding encoding,
  }) = _FileText;

  factory FileText.fromJson(Map<String, Object?> json) => _$FileTextFromJson(json);
}
