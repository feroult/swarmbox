import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import '../wire/seq.dart';
import 'enums.dart';

part 'previews.freezed.dart';
part 'previews.g.dart';

/// `GET /m/v1/previews` (preview-list.schema.json, 1.9): the box's dev servers, shared first, each probed when asked.
@freezed
abstract class PreviewList with _$PreviewList {
  const factory PreviewList({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    @Default(<Preview>[]) List<Preview> previews,
  }) = _PreviewList;

  factory PreviewList.fromJson(Map<String, Object?> json) => _$PreviewListFromJson(json);
}

/// A dev server: a port shared with `swarmbox-preview`, or one only detected.
@freezed
abstract class Preview with _$Preview {
  const factory Preview({
    required int port,

    /// The name it was shared with.
    String? name,

    /// Shared (it has public addresses), or only detected.
    required bool shared,
    @JsonKey(unknownEnumValue: PreviewState.unknown) required PreviewState state,
    int? latencyMs,
    int? httpStatus,

    /// The page's `<title>`.
    String? title,
    required PreviewUrls urls,
    PreviewRepo? repo,

    /// The program that listens (`vite`), never its arguments.
    String? command,
    @NullableTimestampConverter() DateTime? addedAt,
  }) = _Preview;

  const Preview._();

  factory Preview.fromJson(Map<String, Object?> json) => _$PreviewFromJson(json);

  /// Detected, not shared yet.
  bool get detected => !shared;
}

/// A preview's addresses: [public] through the box's domains (what the app opens), [local] on the box itself.
@freezed
abstract class PreviewUrls with _$PreviewUrls {
  const factory PreviewUrls({@Default(<String>[]) List<String> public, @Default(<String>[]) List<String> local}) =
      _PreviewUrls;

  factory PreviewUrls.fromJson(Map<String, Object?> json) => _$PreviewUrlsFromJson(json);
}

/// The repository of the program that listens.
@freezed
abstract class PreviewRepo with _$PreviewRepo {
  const factory PreviewRepo({
    required String name,

    /// Its root, with the home as `~`.
    required String path,
    String? branch,
    required bool isWorktree,
  }) = _PreviewRepo;

  factory PreviewRepo.fromJson(Map<String, Object?> json) => _$PreviewRepoFromJson(json);
}
