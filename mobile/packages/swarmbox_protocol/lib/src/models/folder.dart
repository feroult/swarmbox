import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import 'enums.dart';

part 'folder.freezed.dart';
part 'folder.g.dart';

/// A folder the tabs run in: a repository or a plain folder (folder.schema.json). The snapshot keeps the Studio's
/// order, which gives each group its accent.
@freezed
abstract class Folder with _$Folder {
  const factory Folder({
    required String folderId,
    required String name,

    /// With the box user's home as `~`.
    required String path,
    required bool git,
    String? branch,

    /// Changes not committed in the main checkout.
    int? uncommitted,

    /// Commits of the main branch not on its upstream: commits to push.
    int? ahead,
    int? behind,
    String? upstream,
    RepoContext? context,
  }) = _Folder;

  factory Folder.fromJson(Map<String, Object?> json) => _$FolderFromJson(json);
}

/// The sysop's context of a repository.
@freezed
abstract class RepoContext with _$RepoContext {
  const factory RepoContext({
    @JsonKey(unknownEnumValue: RepoContextState.unknown) required RepoContextState state,
    @NullableTimestampConverter() DateTime? writtenAt,
  }) = _RepoContext;

  factory RepoContext.fromJson(Map<String, Object?> json) => _$RepoContextFromJson(json);
}
