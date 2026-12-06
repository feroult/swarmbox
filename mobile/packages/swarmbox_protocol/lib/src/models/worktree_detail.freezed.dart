// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'worktree_detail.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$WorktreeDetail {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  String get worktreeId;
  String get folderId;

  /// With the home as `~`.
  String get path;

  /// Null on a detached HEAD.
  String? get branch;

  /// The branch it merges into.
  String get base;
  String get head;

  /// Its commits not on [base].
  int get ahead;

  /// Commits of [base] it does not have: what Sync brings.
  int get behind;
  int get uncommitted;
  bool get canMerge;
  @JsonKey(unknownEnumValue: MergeBlock.unknown)
  MergeBlock? get mergeBlock;

  /// Its changes are already in [base].
  bool get landed;
  List<String> get conflictFiles;

  /// Newest first, at most 50.
  List<WorktreeCommit> get commits;
  DiffStat get diffstat;

  /// At most 100; [diffstat] counts them all.
  List<ChangedFile> get files;
  MainCheckout get main;

  /// Create a copy of WorktreeDetail
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $WorktreeDetailCopyWith<WorktreeDetail> get copyWith =>
      _$WorktreeDetailCopyWithImpl<WorktreeDetail>(this as WorktreeDetail, _$identity);

  /// Serializes this WorktreeDetail to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as WorktreeDetail;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is WorktreeDetail &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.worktreeId, _this.worktreeId) || other.worktreeId == _this.worktreeId) &&
            (identical(other.folderId, _this.folderId) || other.folderId == _this.folderId) &&
            (identical(other.path, _this.path) || other.path == _this.path) &&
            (identical(other.branch, _this.branch) || other.branch == _this.branch) &&
            (identical(other.base, _this.base) || other.base == _this.base) &&
            (identical(other.head, _this.head) || other.head == _this.head) &&
            (identical(other.ahead, _this.ahead) || other.ahead == _this.ahead) &&
            (identical(other.behind, _this.behind) || other.behind == _this.behind) &&
            (identical(other.uncommitted, _this.uncommitted) || other.uncommitted == _this.uncommitted) &&
            (identical(other.canMerge, _this.canMerge) || other.canMerge == _this.canMerge) &&
            (identical(other.mergeBlock, _this.mergeBlock) || other.mergeBlock == _this.mergeBlock) &&
            (identical(other.landed, _this.landed) || other.landed == _this.landed) &&
            const DeepCollectionEquality().equals(other.conflictFiles, _this.conflictFiles) &&
            const DeepCollectionEquality().equals(other.commits, _this.commits) &&
            (identical(other.diffstat, _this.diffstat) || other.diffstat == _this.diffstat) &&
            const DeepCollectionEquality().equals(other.files, _this.files) &&
            (identical(other.main, _this.main) || other.main == _this.main));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as WorktreeDetail;
    return Object.hashAll([
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.worktreeId,
      _this.folderId,
      _this.path,
      _this.branch,
      _this.base,
      _this.head,
      _this.ahead,
      _this.behind,
      _this.uncommitted,
      _this.canMerge,
      _this.mergeBlock,
      _this.landed,
      const DeepCollectionEquality().hash(_this.conflictFiles),
      const DeepCollectionEquality().hash(_this.commits),
      _this.diffstat,
      const DeepCollectionEquality().hash(_this.files),
      _this.main,
    ]);
  }

  @override
  String toString() {
    final _this = this as WorktreeDetail;
    return 'WorktreeDetail(serverTime: ${_this.serverTime}, seq: ${_this.seq}, worktreeId: ${_this.worktreeId}, folderId: ${_this.folderId}, path: ${_this.path}, branch: ${_this.branch}, base: ${_this.base}, head: ${_this.head}, ahead: ${_this.ahead}, behind: ${_this.behind}, uncommitted: ${_this.uncommitted}, canMerge: ${_this.canMerge}, mergeBlock: ${_this.mergeBlock}, landed: ${_this.landed}, conflictFiles: ${_this.conflictFiles}, commits: ${_this.commits}, diffstat: ${_this.diffstat}, files: ${_this.files}, main: ${_this.main})';
  }
}

/// @nodoc
abstract mixin class $WorktreeDetailCopyWith<$Res> {
  factory $WorktreeDetailCopyWith(WorktreeDetail value, $Res Function(WorktreeDetail) _then) =
      _$WorktreeDetailCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String worktreeId,
    String folderId,
    String path,
    String? branch,
    String base,
    String head,
    int ahead,
    int behind,
    int uncommitted,
    bool canMerge,
    @JsonKey(unknownEnumValue: MergeBlock.unknown) MergeBlock? mergeBlock,
    bool landed,
    List<String> conflictFiles,
    List<WorktreeCommit> commits,
    DiffStat diffstat,
    List<ChangedFile> files,
    MainCheckout main,
  });

  $DiffStatCopyWith<$Res> get diffstat;
  $MainCheckoutCopyWith<$Res> get main;
}

/// @nodoc
class _$WorktreeDetailCopyWithImpl<$Res> implements $WorktreeDetailCopyWith<$Res> {
  _$WorktreeDetailCopyWithImpl(this._self, this._then);

  final WorktreeDetail _self;
  final $Res Function(WorktreeDetail) _then;

  /// Create a copy of WorktreeDetail
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? worktreeId = null,
    Object? folderId = null,
    Object? path = null,
    Object? branch = freezed,
    Object? base = null,
    Object? head = null,
    Object? ahead = null,
    Object? behind = null,
    Object? uncommitted = null,
    Object? canMerge = null,
    Object? mergeBlock = freezed,
    Object? landed = null,
    Object? conflictFiles = null,
    Object? commits = null,
    Object? diffstat = null,
    Object? files = null,
    Object? main = null,
  }) {
    return _then(
      WorktreeDetail(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        worktreeId: null == worktreeId
            ? _self.worktreeId
            : worktreeId // ignore: cast_nullable_to_non_nullable
                  as String,
        folderId: null == folderId
            ? _self.folderId
            : folderId // ignore: cast_nullable_to_non_nullable
                  as String,
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        branch: freezed == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String?,
        base: null == base
            ? _self.base
            : base // ignore: cast_nullable_to_non_nullable
                  as String,
        head: null == head
            ? _self.head
            : head // ignore: cast_nullable_to_non_nullable
                  as String,
        ahead: null == ahead
            ? _self.ahead
            : ahead // ignore: cast_nullable_to_non_nullable
                  as int,
        behind: null == behind
            ? _self.behind
            : behind // ignore: cast_nullable_to_non_nullable
                  as int,
        uncommitted: null == uncommitted
            ? _self.uncommitted
            : uncommitted // ignore: cast_nullable_to_non_nullable
                  as int,
        canMerge: null == canMerge
            ? _self.canMerge
            : canMerge // ignore: cast_nullable_to_non_nullable
                  as bool,
        mergeBlock: freezed == mergeBlock
            ? _self.mergeBlock
            : mergeBlock // ignore: cast_nullable_to_non_nullable
                  as MergeBlock?,
        landed: null == landed
            ? _self.landed
            : landed // ignore: cast_nullable_to_non_nullable
                  as bool,
        conflictFiles: null == conflictFiles
            ? _self.conflictFiles
            : conflictFiles // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        commits: null == commits
            ? _self.commits
            : commits // ignore: cast_nullable_to_non_nullable
                  as List<WorktreeCommit>,
        diffstat: null == diffstat
            ? _self.diffstat
            : diffstat // ignore: cast_nullable_to_non_nullable
                  as DiffStat,
        files: null == files
            ? _self.files
            : files // ignore: cast_nullable_to_non_nullable
                  as List<ChangedFile>,
        main: null == main
            ? _self.main
            : main // ignore: cast_nullable_to_non_nullable
                  as MainCheckout,
      ),
    );
  }

  /// Create a copy of WorktreeDetail
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $DiffStatCopyWith<$Res> get diffstat {
    return $DiffStatCopyWith<$Res>(_self.diffstat, (value) {
      return _then(_self.copyWith(diffstat: value));
    });
  }

  /// Create a copy of WorktreeDetail
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $MainCheckoutCopyWith<$Res> get main {
    return $MainCheckoutCopyWith<$Res>(_self.main, (value) {
      return _then(_self.copyWith(main: value));
    });
  }
}

/// Adds pattern-matching-related methods to [WorktreeDetail].
extension WorktreeDetailPatterns on WorktreeDetail {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_WorktreeDetail value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _WorktreeDetail() when $default != null:
        return $default(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>(TResult Function(_WorktreeDetail value) $default) {
    final _that = this;
    switch (_that) {
      case _WorktreeDetail():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_WorktreeDetail value)? $default) {
    final _that = this;
    switch (_that) {
      case _WorktreeDetail() when $default != null:
        return $default(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      String worktreeId,
      String folderId,
      String path,
      String? branch,
      String base,
      String head,
      int ahead,
      int behind,
      int uncommitted,
      bool canMerge,
      @JsonKey(unknownEnumValue: MergeBlock.unknown) MergeBlock? mergeBlock,
      bool landed,
      List<String> conflictFiles,
      List<WorktreeCommit> commits,
      DiffStat diffstat,
      List<ChangedFile> files,
      MainCheckout main,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _WorktreeDetail() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.worktreeId,
          _that.folderId,
          _that.path,
          _that.branch,
          _that.base,
          _that.head,
          _that.ahead,
          _that.behind,
          _that.uncommitted,
          _that.canMerge,
          _that.mergeBlock,
          _that.landed,
          _that.conflictFiles,
          _that.commits,
          _that.diffstat,
          _that.files,
          _that.main,
        );
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>(
    TResult Function(
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      String worktreeId,
      String folderId,
      String path,
      String? branch,
      String base,
      String head,
      int ahead,
      int behind,
      int uncommitted,
      bool canMerge,
      @JsonKey(unknownEnumValue: MergeBlock.unknown) MergeBlock? mergeBlock,
      bool landed,
      List<String> conflictFiles,
      List<WorktreeCommit> commits,
      DiffStat diffstat,
      List<ChangedFile> files,
      MainCheckout main,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _WorktreeDetail():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.worktreeId,
          _that.folderId,
          _that.path,
          _that.branch,
          _that.base,
          _that.head,
          _that.ahead,
          _that.behind,
          _that.uncommitted,
          _that.canMerge,
          _that.mergeBlock,
          _that.landed,
          _that.conflictFiles,
          _that.commits,
          _that.diffstat,
          _that.files,
          _that.main,
        );
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      String worktreeId,
      String folderId,
      String path,
      String? branch,
      String base,
      String head,
      int ahead,
      int behind,
      int uncommitted,
      bool canMerge,
      @JsonKey(unknownEnumValue: MergeBlock.unknown) MergeBlock? mergeBlock,
      bool landed,
      List<String> conflictFiles,
      List<WorktreeCommit> commits,
      DiffStat diffstat,
      List<ChangedFile> files,
      MainCheckout main,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _WorktreeDetail() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.worktreeId,
          _that.folderId,
          _that.path,
          _that.branch,
          _that.base,
          _that.head,
          _that.ahead,
          _that.behind,
          _that.uncommitted,
          _that.canMerge,
          _that.mergeBlock,
          _that.landed,
          _that.conflictFiles,
          _that.commits,
          _that.diffstat,
          _that.files,
          _that.main,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _WorktreeDetail implements WorktreeDetail {
  const _WorktreeDetail({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.worktreeId,
    required this.folderId,
    required this.path,
    this.branch,
    required this.base,
    required this.head,
    required this.ahead,
    required this.behind,
    required this.uncommitted,
    required this.canMerge,
    @JsonKey(unknownEnumValue: MergeBlock.unknown) this.mergeBlock,
    required this.landed,
    List<String> conflictFiles = const <String>[],
    List<WorktreeCommit> commits = const <WorktreeCommit>[],
    required this.diffstat,
    List<ChangedFile> files = const <ChangedFile>[],
    required this.main,
  }) : _conflictFiles = conflictFiles,
       _commits = commits,
       _files = files;
  factory _WorktreeDetail.fromJson(Map<String, dynamic> json) => _$WorktreeDetailFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final String worktreeId;
  @override
  final String folderId;

  /// With the home as `~`.
  @override
  final String path;

  /// Null on a detached HEAD.
  @override
  final String? branch;

  /// The branch it merges into.
  @override
  final String base;
  @override
  final String head;

  /// Its commits not on [base].
  @override
  final int ahead;

  /// Commits of [base] it does not have: what Sync brings.
  @override
  final int behind;
  @override
  final int uncommitted;
  @override
  final bool canMerge;
  @override
  @JsonKey(unknownEnumValue: MergeBlock.unknown)
  final MergeBlock? mergeBlock;

  /// Its changes are already in [base].
  @override
  final bool landed;
  final List<String> _conflictFiles;
  @override
  @JsonKey()
  List<String> get conflictFiles {
    if (_conflictFiles is EqualUnmodifiableListView) return _conflictFiles;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_conflictFiles);
  }

  /// Newest first, at most 50.
  final List<WorktreeCommit> _commits;

  /// Newest first, at most 50.
  @override
  @JsonKey()
  List<WorktreeCommit> get commits {
    if (_commits is EqualUnmodifiableListView) return _commits;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_commits);
  }

  @override
  final DiffStat diffstat;

  /// At most 100; [diffstat] counts them all.
  final List<ChangedFile> _files;

  /// At most 100; [diffstat] counts them all.
  @override
  @JsonKey()
  List<ChangedFile> get files {
    if (_files is EqualUnmodifiableListView) return _files;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_files);
  }

  @override
  final MainCheckout main;

  /// Create a copy of WorktreeDetail
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$WorktreeDetailCopyWith<_WorktreeDetail> get copyWith =>
      __$WorktreeDetailCopyWithImpl<_WorktreeDetail>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$WorktreeDetailToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _WorktreeDetail &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.worktreeId, worktreeId) || other.worktreeId == worktreeId) &&
            (identical(other.folderId, folderId) || other.folderId == folderId) &&
            (identical(other.path, path) || other.path == path) &&
            (identical(other.branch, branch) || other.branch == branch) &&
            (identical(other.base, base) || other.base == base) &&
            (identical(other.head, head) || other.head == head) &&
            (identical(other.ahead, ahead) || other.ahead == ahead) &&
            (identical(other.behind, behind) || other.behind == behind) &&
            (identical(other.uncommitted, uncommitted) || other.uncommitted == uncommitted) &&
            (identical(other.canMerge, canMerge) || other.canMerge == canMerge) &&
            (identical(other.mergeBlock, mergeBlock) || other.mergeBlock == mergeBlock) &&
            (identical(other.landed, landed) || other.landed == landed) &&
            const DeepCollectionEquality().equals(other.conflictFiles, _conflictFiles) &&
            const DeepCollectionEquality().equals(other.commits, _commits) &&
            (identical(other.diffstat, diffstat) || other.diffstat == diffstat) &&
            const DeepCollectionEquality().equals(other.files, _files) &&
            (identical(other.main, main) || other.main == main));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hashAll([
      runtimeType,
      serverTime,
      seq,
      worktreeId,
      folderId,
      path,
      branch,
      base,
      head,
      ahead,
      behind,
      uncommitted,
      canMerge,
      mergeBlock,
      landed,
      const DeepCollectionEquality().hash(_conflictFiles),
      const DeepCollectionEquality().hash(_commits),
      diffstat,
      const DeepCollectionEquality().hash(_files),
      main,
    ]);
  }

  @override
  String toString() {
    return 'WorktreeDetail(serverTime: $serverTime, seq: $seq, worktreeId: $worktreeId, folderId: $folderId, path: $path, branch: $branch, base: $base, head: $head, ahead: $ahead, behind: $behind, uncommitted: $uncommitted, canMerge: $canMerge, mergeBlock: $mergeBlock, landed: $landed, conflictFiles: $conflictFiles, commits: $commits, diffstat: $diffstat, files: $files, main: $main)';
  }
}

/// @nodoc
abstract mixin class _$WorktreeDetailCopyWith<$Res> implements $WorktreeDetailCopyWith<$Res> {
  factory _$WorktreeDetailCopyWith(_WorktreeDetail value, $Res Function(_WorktreeDetail) _then) =
      __$WorktreeDetailCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String worktreeId,
    String folderId,
    String path,
    String? branch,
    String base,
    String head,
    int ahead,
    int behind,
    int uncommitted,
    bool canMerge,
    @JsonKey(unknownEnumValue: MergeBlock.unknown) MergeBlock? mergeBlock,
    bool landed,
    List<String> conflictFiles,
    List<WorktreeCommit> commits,
    DiffStat diffstat,
    List<ChangedFile> files,
    MainCheckout main,
  });

  @override
  $DiffStatCopyWith<$Res> get diffstat;
  @override
  $MainCheckoutCopyWith<$Res> get main;
}

/// @nodoc
class __$WorktreeDetailCopyWithImpl<$Res> implements _$WorktreeDetailCopyWith<$Res> {
  __$WorktreeDetailCopyWithImpl(this._self, this._then);

  final _WorktreeDetail _self;
  final $Res Function(_WorktreeDetail) _then;

  /// Create a copy of WorktreeDetail
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? worktreeId = null,
    Object? folderId = null,
    Object? path = null,
    Object? branch = freezed,
    Object? base = null,
    Object? head = null,
    Object? ahead = null,
    Object? behind = null,
    Object? uncommitted = null,
    Object? canMerge = null,
    Object? mergeBlock = freezed,
    Object? landed = null,
    Object? conflictFiles = null,
    Object? commits = null,
    Object? diffstat = null,
    Object? files = null,
    Object? main = null,
  }) {
    return _then(
      _WorktreeDetail(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        worktreeId: null == worktreeId
            ? _self.worktreeId
            : worktreeId // ignore: cast_nullable_to_non_nullable
                  as String,
        folderId: null == folderId
            ? _self.folderId
            : folderId // ignore: cast_nullable_to_non_nullable
                  as String,
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        branch: freezed == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String?,
        base: null == base
            ? _self.base
            : base // ignore: cast_nullable_to_non_nullable
                  as String,
        head: null == head
            ? _self.head
            : head // ignore: cast_nullable_to_non_nullable
                  as String,
        ahead: null == ahead
            ? _self.ahead
            : ahead // ignore: cast_nullable_to_non_nullable
                  as int,
        behind: null == behind
            ? _self.behind
            : behind // ignore: cast_nullable_to_non_nullable
                  as int,
        uncommitted: null == uncommitted
            ? _self.uncommitted
            : uncommitted // ignore: cast_nullable_to_non_nullable
                  as int,
        canMerge: null == canMerge
            ? _self.canMerge
            : canMerge // ignore: cast_nullable_to_non_nullable
                  as bool,
        mergeBlock: freezed == mergeBlock
            ? _self.mergeBlock
            : mergeBlock // ignore: cast_nullable_to_non_nullable
                  as MergeBlock?,
        landed: null == landed
            ? _self.landed
            : landed // ignore: cast_nullable_to_non_nullable
                  as bool,
        conflictFiles: null == conflictFiles
            ? _self._conflictFiles
            : conflictFiles // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        commits: null == commits
            ? _self._commits
            : commits // ignore: cast_nullable_to_non_nullable
                  as List<WorktreeCommit>,
        diffstat: null == diffstat
            ? _self.diffstat
            : diffstat // ignore: cast_nullable_to_non_nullable
                  as DiffStat,
        files: null == files
            ? _self._files
            : files // ignore: cast_nullable_to_non_nullable
                  as List<ChangedFile>,
        main: null == main
            ? _self.main
            : main // ignore: cast_nullable_to_non_nullable
                  as MainCheckout,
      ),
    );
  }

  /// Create a copy of WorktreeDetail
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $DiffStatCopyWith<$Res> get diffstat {
    return $DiffStatCopyWith<$Res>(_self.diffstat, (value) {
      return _then(_self.copyWith(diffstat: value));
    });
  }

  /// Create a copy of WorktreeDetail
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $MainCheckoutCopyWith<$Res> get main {
    return $MainCheckoutCopyWith<$Res>(_self.main, (value) {
      return _then(_self.copyWith(main: value));
    });
  }
}

/// @nodoc
mixin _$WorktreeCommit {
  String get sha;
  String get subject;
  String get author;
  @TimestampConverter()
  DateTime get time;

  /// Create a copy of WorktreeCommit
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $WorktreeCommitCopyWith<WorktreeCommit> get copyWith =>
      _$WorktreeCommitCopyWithImpl<WorktreeCommit>(this as WorktreeCommit, _$identity);

  /// Serializes this WorktreeCommit to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as WorktreeCommit;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is WorktreeCommit &&
            (identical(other.sha, _this.sha) || other.sha == _this.sha) &&
            (identical(other.subject, _this.subject) || other.subject == _this.subject) &&
            (identical(other.author, _this.author) || other.author == _this.author) &&
            (identical(other.time, _this.time) || other.time == _this.time));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as WorktreeCommit;
    return Object.hash(runtimeType, _this.sha, _this.subject, _this.author, _this.time);
  }

  @override
  String toString() {
    final _this = this as WorktreeCommit;
    return 'WorktreeCommit(sha: ${_this.sha}, subject: ${_this.subject}, author: ${_this.author}, time: ${_this.time})';
  }
}

/// @nodoc
abstract mixin class $WorktreeCommitCopyWith<$Res> {
  factory $WorktreeCommitCopyWith(WorktreeCommit value, $Res Function(WorktreeCommit) _then) =
      _$WorktreeCommitCopyWithImpl;
  @useResult
  $Res call({String sha, String subject, String author, @TimestampConverter() DateTime time});
}

/// @nodoc
class _$WorktreeCommitCopyWithImpl<$Res> implements $WorktreeCommitCopyWith<$Res> {
  _$WorktreeCommitCopyWithImpl(this._self, this._then);

  final WorktreeCommit _self;
  final $Res Function(WorktreeCommit) _then;

  /// Create a copy of WorktreeCommit
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? sha = null, Object? subject = null, Object? author = null, Object? time = null}) {
    return _then(
      WorktreeCommit(
        sha: null == sha
            ? _self.sha
            : sha // ignore: cast_nullable_to_non_nullable
                  as String,
        subject: null == subject
            ? _self.subject
            : subject // ignore: cast_nullable_to_non_nullable
                  as String,
        author: null == author
            ? _self.author
            : author // ignore: cast_nullable_to_non_nullable
                  as String,
        time: null == time
            ? _self.time
            : time // ignore: cast_nullable_to_non_nullable
                  as DateTime,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [WorktreeCommit].
extension WorktreeCommitPatterns on WorktreeCommit {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_WorktreeCommit value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _WorktreeCommit() when $default != null:
        return $default(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>(TResult Function(_WorktreeCommit value) $default) {
    final _that = this;
    switch (_that) {
      case _WorktreeCommit():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_WorktreeCommit value)? $default) {
    final _that = this;
    switch (_that) {
      case _WorktreeCommit() when $default != null:
        return $default(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(String sha, String subject, String author, @TimestampConverter() DateTime time)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _WorktreeCommit() when $default != null:
        return $default(_that.sha, _that.subject, _that.author, _that.time);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>(
    TResult Function(String sha, String subject, String author, @TimestampConverter() DateTime time) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _WorktreeCommit():
        return $default(_that.sha, _that.subject, _that.author, _that.time);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(String sha, String subject, String author, @TimestampConverter() DateTime time)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _WorktreeCommit() when $default != null:
        return $default(_that.sha, _that.subject, _that.author, _that.time);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _WorktreeCommit implements WorktreeCommit {
  const _WorktreeCommit({
    required this.sha,
    required this.subject,
    required this.author,
    @TimestampConverter() required this.time,
  });
  factory _WorktreeCommit.fromJson(Map<String, dynamic> json) => _$WorktreeCommitFromJson(json);

  @override
  final String sha;
  @override
  final String subject;
  @override
  final String author;
  @override
  @TimestampConverter()
  final DateTime time;

  /// Create a copy of WorktreeCommit
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$WorktreeCommitCopyWith<_WorktreeCommit> get copyWith =>
      __$WorktreeCommitCopyWithImpl<_WorktreeCommit>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$WorktreeCommitToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _WorktreeCommit &&
            (identical(other.sha, sha) || other.sha == sha) &&
            (identical(other.subject, subject) || other.subject == subject) &&
            (identical(other.author, author) || other.author == author) &&
            (identical(other.time, time) || other.time == time));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, sha, subject, author, time);
  }

  @override
  String toString() {
    return 'WorktreeCommit(sha: $sha, subject: $subject, author: $author, time: $time)';
  }
}

/// @nodoc
abstract mixin class _$WorktreeCommitCopyWith<$Res> implements $WorktreeCommitCopyWith<$Res> {
  factory _$WorktreeCommitCopyWith(_WorktreeCommit value, $Res Function(_WorktreeCommit) _then) =
      __$WorktreeCommitCopyWithImpl;
  @override
  @useResult
  $Res call({String sha, String subject, String author, @TimestampConverter() DateTime time});
}

/// @nodoc
class __$WorktreeCommitCopyWithImpl<$Res> implements _$WorktreeCommitCopyWith<$Res> {
  __$WorktreeCommitCopyWithImpl(this._self, this._then);

  final _WorktreeCommit _self;
  final $Res Function(_WorktreeCommit) _then;

  /// Create a copy of WorktreeCommit
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? sha = null, Object? subject = null, Object? author = null, Object? time = null}) {
    return _then(
      _WorktreeCommit(
        sha: null == sha
            ? _self.sha
            : sha // ignore: cast_nullable_to_non_nullable
                  as String,
        subject: null == subject
            ? _self.subject
            : subject // ignore: cast_nullable_to_non_nullable
                  as String,
        author: null == author
            ? _self.author
            : author // ignore: cast_nullable_to_non_nullable
                  as String,
        time: null == time
            ? _self.time
            : time // ignore: cast_nullable_to_non_nullable
                  as DateTime,
      ),
    );
  }
}

/// @nodoc
mixin _$DiffStat {
  int get files;
  int get insertions;
  int get deletions;

  /// Create a copy of DiffStat
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $DiffStatCopyWith<DiffStat> get copyWith => _$DiffStatCopyWithImpl<DiffStat>(this as DiffStat, _$identity);

  /// Serializes this DiffStat to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as DiffStat;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is DiffStat &&
            (identical(other.files, _this.files) || other.files == _this.files) &&
            (identical(other.insertions, _this.insertions) || other.insertions == _this.insertions) &&
            (identical(other.deletions, _this.deletions) || other.deletions == _this.deletions));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as DiffStat;
    return Object.hash(runtimeType, _this.files, _this.insertions, _this.deletions);
  }

  @override
  String toString() {
    final _this = this as DiffStat;
    return 'DiffStat(files: ${_this.files}, insertions: ${_this.insertions}, deletions: ${_this.deletions})';
  }
}

/// @nodoc
abstract mixin class $DiffStatCopyWith<$Res> {
  factory $DiffStatCopyWith(DiffStat value, $Res Function(DiffStat) _then) = _$DiffStatCopyWithImpl;
  @useResult
  $Res call({int files, int insertions, int deletions});
}

/// @nodoc
class _$DiffStatCopyWithImpl<$Res> implements $DiffStatCopyWith<$Res> {
  _$DiffStatCopyWithImpl(this._self, this._then);

  final DiffStat _self;
  final $Res Function(DiffStat) _then;

  /// Create a copy of DiffStat
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? files = null, Object? insertions = null, Object? deletions = null}) {
    return _then(
      DiffStat(
        files: null == files
            ? _self.files
            : files // ignore: cast_nullable_to_non_nullable
                  as int,
        insertions: null == insertions
            ? _self.insertions
            : insertions // ignore: cast_nullable_to_non_nullable
                  as int,
        deletions: null == deletions
            ? _self.deletions
            : deletions // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [DiffStat].
extension DiffStatPatterns on DiffStat {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(TResult Function(_DiffStat value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _DiffStat() when $default != null:
        return $default(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>(TResult Function(_DiffStat value) $default) {
    final _that = this;
    switch (_that) {
      case _DiffStat():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_DiffStat value)? $default) {
    final _that = this;
    switch (_that) {
      case _DiffStat() when $default != null:
        return $default(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(int files, int insertions, int deletions)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _DiffStat() when $default != null:
        return $default(_that.files, _that.insertions, _that.deletions);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>(TResult Function(int files, int insertions, int deletions) $default) {
    final _that = this;
    switch (_that) {
      case _DiffStat():
        return $default(_that.files, _that.insertions, _that.deletions);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(int files, int insertions, int deletions)? $default) {
    final _that = this;
    switch (_that) {
      case _DiffStat() when $default != null:
        return $default(_that.files, _that.insertions, _that.deletions);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _DiffStat implements DiffStat {
  const _DiffStat({required this.files, required this.insertions, required this.deletions});
  factory _DiffStat.fromJson(Map<String, dynamic> json) => _$DiffStatFromJson(json);

  @override
  final int files;
  @override
  final int insertions;
  @override
  final int deletions;

  /// Create a copy of DiffStat
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$DiffStatCopyWith<_DiffStat> get copyWith => __$DiffStatCopyWithImpl<_DiffStat>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$DiffStatToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _DiffStat &&
            (identical(other.files, files) || other.files == files) &&
            (identical(other.insertions, insertions) || other.insertions == insertions) &&
            (identical(other.deletions, deletions) || other.deletions == deletions));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, files, insertions, deletions);
  }

  @override
  String toString() {
    return 'DiffStat(files: $files, insertions: $insertions, deletions: $deletions)';
  }
}

/// @nodoc
abstract mixin class _$DiffStatCopyWith<$Res> implements $DiffStatCopyWith<$Res> {
  factory _$DiffStatCopyWith(_DiffStat value, $Res Function(_DiffStat) _then) = __$DiffStatCopyWithImpl;
  @override
  @useResult
  $Res call({int files, int insertions, int deletions});
}

/// @nodoc
class __$DiffStatCopyWithImpl<$Res> implements _$DiffStatCopyWith<$Res> {
  __$DiffStatCopyWithImpl(this._self, this._then);

  final _DiffStat _self;
  final $Res Function(_DiffStat) _then;

  /// Create a copy of DiffStat
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? files = null, Object? insertions = null, Object? deletions = null}) {
    return _then(
      _DiffStat(
        files: null == files
            ? _self.files
            : files // ignore: cast_nullable_to_non_nullable
                  as int,
        insertions: null == insertions
            ? _self.insertions
            : insertions // ignore: cast_nullable_to_non_nullable
                  as int,
        deletions: null == deletions
            ? _self.deletions
            : deletions // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// @nodoc
mixin _$ChangedFile {
  /// Relative to the worktree's root.
  String get path;
  @JsonKey(unknownEnumValue: FileChange.unknown)
  FileChange get status;
  int get added;
  int get deleted;

  /// Create a copy of ChangedFile
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ChangedFileCopyWith<ChangedFile> get copyWith =>
      _$ChangedFileCopyWithImpl<ChangedFile>(this as ChangedFile, _$identity);

  /// Serializes this ChangedFile to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as ChangedFile;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ChangedFile &&
            (identical(other.path, _this.path) || other.path == _this.path) &&
            (identical(other.status, _this.status) || other.status == _this.status) &&
            (identical(other.added, _this.added) || other.added == _this.added) &&
            (identical(other.deleted, _this.deleted) || other.deleted == _this.deleted));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as ChangedFile;
    return Object.hash(runtimeType, _this.path, _this.status, _this.added, _this.deleted);
  }

  @override
  String toString() {
    final _this = this as ChangedFile;
    return 'ChangedFile(path: ${_this.path}, status: ${_this.status}, added: ${_this.added}, deleted: ${_this.deleted})';
  }
}

/// @nodoc
abstract mixin class $ChangedFileCopyWith<$Res> {
  factory $ChangedFileCopyWith(ChangedFile value, $Res Function(ChangedFile) _then) = _$ChangedFileCopyWithImpl;
  @useResult
  $Res call({String path, @JsonKey(unknownEnumValue: FileChange.unknown) FileChange status, int added, int deleted});
}

/// @nodoc
class _$ChangedFileCopyWithImpl<$Res> implements $ChangedFileCopyWith<$Res> {
  _$ChangedFileCopyWithImpl(this._self, this._then);

  final ChangedFile _self;
  final $Res Function(ChangedFile) _then;

  /// Create a copy of ChangedFile
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? path = null, Object? status = null, Object? added = null, Object? deleted = null}) {
    return _then(
      ChangedFile(
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        status: null == status
            ? _self.status
            : status // ignore: cast_nullable_to_non_nullable
                  as FileChange,
        added: null == added
            ? _self.added
            : added // ignore: cast_nullable_to_non_nullable
                  as int,
        deleted: null == deleted
            ? _self.deleted
            : deleted // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [ChangedFile].
extension ChangedFilePatterns on ChangedFile {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_ChangedFile value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ChangedFile() when $default != null:
        return $default(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>(TResult Function(_ChangedFile value) $default) {
    final _that = this;
    switch (_that) {
      case _ChangedFile():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_ChangedFile value)? $default) {
    final _that = this;
    switch (_that) {
      case _ChangedFile() when $default != null:
        return $default(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(
      String path,
      @JsonKey(unknownEnumValue: FileChange.unknown) FileChange status,
      int added,
      int deleted,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ChangedFile() when $default != null:
        return $default(_that.path, _that.status, _that.added, _that.deleted);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>(
    TResult Function(
      String path,
      @JsonKey(unknownEnumValue: FileChange.unknown) FileChange status,
      int added,
      int deleted,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ChangedFile():
        return $default(_that.path, _that.status, _that.added, _that.deleted);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(
      String path,
      @JsonKey(unknownEnumValue: FileChange.unknown) FileChange status,
      int added,
      int deleted,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ChangedFile() when $default != null:
        return $default(_that.path, _that.status, _that.added, _that.deleted);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _ChangedFile implements ChangedFile {
  const _ChangedFile({
    required this.path,
    @JsonKey(unknownEnumValue: FileChange.unknown) required this.status,
    required this.added,
    required this.deleted,
  });
  factory _ChangedFile.fromJson(Map<String, dynamic> json) => _$ChangedFileFromJson(json);

  /// Relative to the worktree's root.
  @override
  final String path;
  @override
  @JsonKey(unknownEnumValue: FileChange.unknown)
  final FileChange status;
  @override
  final int added;
  @override
  final int deleted;

  /// Create a copy of ChangedFile
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$ChangedFileCopyWith<_ChangedFile> get copyWith => __$ChangedFileCopyWithImpl<_ChangedFile>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$ChangedFileToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _ChangedFile &&
            (identical(other.path, path) || other.path == path) &&
            (identical(other.status, status) || other.status == status) &&
            (identical(other.added, added) || other.added == added) &&
            (identical(other.deleted, deleted) || other.deleted == deleted));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, path, status, added, deleted);
  }

  @override
  String toString() {
    return 'ChangedFile(path: $path, status: $status, added: $added, deleted: $deleted)';
  }
}

/// @nodoc
abstract mixin class _$ChangedFileCopyWith<$Res> implements $ChangedFileCopyWith<$Res> {
  factory _$ChangedFileCopyWith(_ChangedFile value, $Res Function(_ChangedFile) _then) = __$ChangedFileCopyWithImpl;
  @override
  @useResult
  $Res call({String path, @JsonKey(unknownEnumValue: FileChange.unknown) FileChange status, int added, int deleted});
}

/// @nodoc
class __$ChangedFileCopyWithImpl<$Res> implements _$ChangedFileCopyWith<$Res> {
  __$ChangedFileCopyWithImpl(this._self, this._then);

  final _ChangedFile _self;
  final $Res Function(_ChangedFile) _then;

  /// Create a copy of ChangedFile
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? path = null, Object? status = null, Object? added = null, Object? deleted = null}) {
    return _then(
      _ChangedFile(
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        status: null == status
            ? _self.status
            : status // ignore: cast_nullable_to_non_nullable
                  as FileChange,
        added: null == added
            ? _self.added
            : added // ignore: cast_nullable_to_non_nullable
                  as int,
        deleted: null == deleted
            ? _self.deleted
            : deleted // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// @nodoc
mixin _$MainCheckout {
  String? get branch;
  int get uncommitted;
  String? get upstream;

  /// Commits not on the upstream: what Push sends.
  int get ahead;
  int get behind;

  /// The last push while it is worth showing.
  PushJob? get push;

  /// Create a copy of MainCheckout
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $MainCheckoutCopyWith<MainCheckout> get copyWith =>
      _$MainCheckoutCopyWithImpl<MainCheckout>(this as MainCheckout, _$identity);

  /// Serializes this MainCheckout to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as MainCheckout;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is MainCheckout &&
            (identical(other.branch, _this.branch) || other.branch == _this.branch) &&
            (identical(other.uncommitted, _this.uncommitted) || other.uncommitted == _this.uncommitted) &&
            (identical(other.upstream, _this.upstream) || other.upstream == _this.upstream) &&
            (identical(other.ahead, _this.ahead) || other.ahead == _this.ahead) &&
            (identical(other.behind, _this.behind) || other.behind == _this.behind) &&
            (identical(other.push, _this.push) || other.push == _this.push));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as MainCheckout;
    return Object.hash(
      runtimeType,
      _this.branch,
      _this.uncommitted,
      _this.upstream,
      _this.ahead,
      _this.behind,
      _this.push,
    );
  }

  @override
  String toString() {
    final _this = this as MainCheckout;
    return 'MainCheckout(branch: ${_this.branch}, uncommitted: ${_this.uncommitted}, upstream: ${_this.upstream}, ahead: ${_this.ahead}, behind: ${_this.behind}, push: ${_this.push})';
  }
}

/// @nodoc
abstract mixin class $MainCheckoutCopyWith<$Res> {
  factory $MainCheckoutCopyWith(MainCheckout value, $Res Function(MainCheckout) _then) = _$MainCheckoutCopyWithImpl;
  @useResult
  $Res call({String? branch, int uncommitted, String? upstream, int ahead, int behind, PushJob? push});

  $PushJobCopyWith<$Res>? get push;
}

/// @nodoc
class _$MainCheckoutCopyWithImpl<$Res> implements $MainCheckoutCopyWith<$Res> {
  _$MainCheckoutCopyWithImpl(this._self, this._then);

  final MainCheckout _self;
  final $Res Function(MainCheckout) _then;

  /// Create a copy of MainCheckout
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? branch = freezed,
    Object? uncommitted = null,
    Object? upstream = freezed,
    Object? ahead = null,
    Object? behind = null,
    Object? push = freezed,
  }) {
    return _then(
      MainCheckout(
        branch: freezed == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String?,
        uncommitted: null == uncommitted
            ? _self.uncommitted
            : uncommitted // ignore: cast_nullable_to_non_nullable
                  as int,
        upstream: freezed == upstream
            ? _self.upstream
            : upstream // ignore: cast_nullable_to_non_nullable
                  as String?,
        ahead: null == ahead
            ? _self.ahead
            : ahead // ignore: cast_nullable_to_non_nullable
                  as int,
        behind: null == behind
            ? _self.behind
            : behind // ignore: cast_nullable_to_non_nullable
                  as int,
        push: freezed == push
            ? _self.push
            : push // ignore: cast_nullable_to_non_nullable
                  as PushJob?,
      ),
    );
  }

  /// Create a copy of MainCheckout
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PushJobCopyWith<$Res>? get push {
    if (_self.push == null) {
      return null;
    }

    return $PushJobCopyWith<$Res>(_self.push!, (value) {
      return _then(_self.copyWith(push: value));
    });
  }
}

/// Adds pattern-matching-related methods to [MainCheckout].
extension MainCheckoutPatterns on MainCheckout {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_MainCheckout value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _MainCheckout() when $default != null:
        return $default(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>(TResult Function(_MainCheckout value) $default) {
    final _that = this;
    switch (_that) {
      case _MainCheckout():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_MainCheckout value)? $default) {
    final _that = this;
    switch (_that) {
      case _MainCheckout() when $default != null:
        return $default(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(String? branch, int uncommitted, String? upstream, int ahead, int behind, PushJob? push)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _MainCheckout() when $default != null:
        return $default(_that.branch, _that.uncommitted, _that.upstream, _that.ahead, _that.behind, _that.push);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>(
    TResult Function(String? branch, int uncommitted, String? upstream, int ahead, int behind, PushJob? push) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _MainCheckout():
        return $default(_that.branch, _that.uncommitted, _that.upstream, _that.ahead, _that.behind, _that.push);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(String? branch, int uncommitted, String? upstream, int ahead, int behind, PushJob? push)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _MainCheckout() when $default != null:
        return $default(_that.branch, _that.uncommitted, _that.upstream, _that.ahead, _that.behind, _that.push);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _MainCheckout implements MainCheckout {
  const _MainCheckout({
    this.branch,
    required this.uncommitted,
    this.upstream,
    required this.ahead,
    required this.behind,
    this.push,
  });
  factory _MainCheckout.fromJson(Map<String, dynamic> json) => _$MainCheckoutFromJson(json);

  @override
  final String? branch;
  @override
  final int uncommitted;
  @override
  final String? upstream;

  /// Commits not on the upstream: what Push sends.
  @override
  final int ahead;
  @override
  final int behind;

  /// The last push while it is worth showing.
  @override
  final PushJob? push;

  /// Create a copy of MainCheckout
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$MainCheckoutCopyWith<_MainCheckout> get copyWith => __$MainCheckoutCopyWithImpl<_MainCheckout>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$MainCheckoutToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _MainCheckout &&
            (identical(other.branch, branch) || other.branch == branch) &&
            (identical(other.uncommitted, uncommitted) || other.uncommitted == uncommitted) &&
            (identical(other.upstream, upstream) || other.upstream == upstream) &&
            (identical(other.ahead, ahead) || other.ahead == ahead) &&
            (identical(other.behind, behind) || other.behind == behind) &&
            (identical(other.push, push) || other.push == push));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, branch, uncommitted, upstream, ahead, behind, push);
  }

  @override
  String toString() {
    return 'MainCheckout(branch: $branch, uncommitted: $uncommitted, upstream: $upstream, ahead: $ahead, behind: $behind, push: $push)';
  }
}

/// @nodoc
abstract mixin class _$MainCheckoutCopyWith<$Res> implements $MainCheckoutCopyWith<$Res> {
  factory _$MainCheckoutCopyWith(_MainCheckout value, $Res Function(_MainCheckout) _then) = __$MainCheckoutCopyWithImpl;
  @override
  @useResult
  $Res call({String? branch, int uncommitted, String? upstream, int ahead, int behind, PushJob? push});

  @override
  $PushJobCopyWith<$Res>? get push;
}

/// @nodoc
class __$MainCheckoutCopyWithImpl<$Res> implements _$MainCheckoutCopyWith<$Res> {
  __$MainCheckoutCopyWithImpl(this._self, this._then);

  final _MainCheckout _self;
  final $Res Function(_MainCheckout) _then;

  /// Create a copy of MainCheckout
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? branch = freezed,
    Object? uncommitted = null,
    Object? upstream = freezed,
    Object? ahead = null,
    Object? behind = null,
    Object? push = freezed,
  }) {
    return _then(
      _MainCheckout(
        branch: freezed == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String?,
        uncommitted: null == uncommitted
            ? _self.uncommitted
            : uncommitted // ignore: cast_nullable_to_non_nullable
                  as int,
        upstream: freezed == upstream
            ? _self.upstream
            : upstream // ignore: cast_nullable_to_non_nullable
                  as String?,
        ahead: null == ahead
            ? _self.ahead
            : ahead // ignore: cast_nullable_to_non_nullable
                  as int,
        behind: null == behind
            ? _self.behind
            : behind // ignore: cast_nullable_to_non_nullable
                  as int,
        push: freezed == push
            ? _self.push
            : push // ignore: cast_nullable_to_non_nullable
                  as PushJob?,
      ),
    );
  }

  /// Create a copy of MainCheckout
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PushJobCopyWith<$Res>? get push {
    if (_self.push == null) {
      return null;
    }

    return $PushJobCopyWith<$Res>(_self.push!, (value) {
      return _then(_self.copyWith(push: value));
    });
  }
}

/// @nodoc
mixin _$PushJob {
  String get jobId;
  @JsonKey(unknownEnumValue: PushState.unknown)
  PushState get state;
  @JsonKey(unknownEnumValue: PushPhase.unknown)
  PushPhase get phase;
  String? get hook;
  String get branch;
  String? get upstream;
  @TimestampConverter()
  DateTime get startedAt;
  @NullableTimestampConverter()
  DateTime? get finishedAt;

  /// By the box's clock.
  int get elapsedMs;

  /// The output's last 4096 characters.
  String get output;
  String? get error;

  /// Commits sent, once pushed.
  int? get commits;

  /// Create a copy of PushJob
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PushJobCopyWith<PushJob> get copyWith => _$PushJobCopyWithImpl<PushJob>(this as PushJob, _$identity);

  /// Serializes this PushJob to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as PushJob;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is PushJob &&
            (identical(other.jobId, _this.jobId) || other.jobId == _this.jobId) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.phase, _this.phase) || other.phase == _this.phase) &&
            (identical(other.hook, _this.hook) || other.hook == _this.hook) &&
            (identical(other.branch, _this.branch) || other.branch == _this.branch) &&
            (identical(other.upstream, _this.upstream) || other.upstream == _this.upstream) &&
            (identical(other.startedAt, _this.startedAt) || other.startedAt == _this.startedAt) &&
            (identical(other.finishedAt, _this.finishedAt) || other.finishedAt == _this.finishedAt) &&
            (identical(other.elapsedMs, _this.elapsedMs) || other.elapsedMs == _this.elapsedMs) &&
            (identical(other.output, _this.output) || other.output == _this.output) &&
            (identical(other.error, _this.error) || other.error == _this.error) &&
            (identical(other.commits, _this.commits) || other.commits == _this.commits));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as PushJob;
    return Object.hash(
      runtimeType,
      _this.jobId,
      _this.state,
      _this.phase,
      _this.hook,
      _this.branch,
      _this.upstream,
      _this.startedAt,
      _this.finishedAt,
      _this.elapsedMs,
      _this.output,
      _this.error,
      _this.commits,
    );
  }

  @override
  String toString() {
    final _this = this as PushJob;
    return 'PushJob(jobId: ${_this.jobId}, state: ${_this.state}, phase: ${_this.phase}, hook: ${_this.hook}, branch: ${_this.branch}, upstream: ${_this.upstream}, startedAt: ${_this.startedAt}, finishedAt: ${_this.finishedAt}, elapsedMs: ${_this.elapsedMs}, output: ${_this.output}, error: ${_this.error}, commits: ${_this.commits})';
  }
}

/// @nodoc
abstract mixin class $PushJobCopyWith<$Res> {
  factory $PushJobCopyWith(PushJob value, $Res Function(PushJob) _then) = _$PushJobCopyWithImpl;
  @useResult
  $Res call({
    String jobId,
    @JsonKey(unknownEnumValue: PushState.unknown) PushState state,
    @JsonKey(unknownEnumValue: PushPhase.unknown) PushPhase phase,
    String? hook,
    String branch,
    String? upstream,
    @TimestampConverter() DateTime startedAt,
    @NullableTimestampConverter() DateTime? finishedAt,
    int elapsedMs,
    String output,
    String? error,
    int? commits,
  });
}

/// @nodoc
class _$PushJobCopyWithImpl<$Res> implements $PushJobCopyWith<$Res> {
  _$PushJobCopyWithImpl(this._self, this._then);

  final PushJob _self;
  final $Res Function(PushJob) _then;

  /// Create a copy of PushJob
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? jobId = null,
    Object? state = null,
    Object? phase = null,
    Object? hook = freezed,
    Object? branch = null,
    Object? upstream = freezed,
    Object? startedAt = null,
    Object? finishedAt = freezed,
    Object? elapsedMs = null,
    Object? output = null,
    Object? error = freezed,
    Object? commits = freezed,
  }) {
    return _then(
      PushJob(
        jobId: null == jobId
            ? _self.jobId
            : jobId // ignore: cast_nullable_to_non_nullable
                  as String,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as PushState,
        phase: null == phase
            ? _self.phase
            : phase // ignore: cast_nullable_to_non_nullable
                  as PushPhase,
        hook: freezed == hook
            ? _self.hook
            : hook // ignore: cast_nullable_to_non_nullable
                  as String?,
        branch: null == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String,
        upstream: freezed == upstream
            ? _self.upstream
            : upstream // ignore: cast_nullable_to_non_nullable
                  as String?,
        startedAt: null == startedAt
            ? _self.startedAt
            : startedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        finishedAt: freezed == finishedAt
            ? _self.finishedAt
            : finishedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        elapsedMs: null == elapsedMs
            ? _self.elapsedMs
            : elapsedMs // ignore: cast_nullable_to_non_nullable
                  as int,
        output: null == output
            ? _self.output
            : output // ignore: cast_nullable_to_non_nullable
                  as String,
        error: freezed == error
            ? _self.error
            : error // ignore: cast_nullable_to_non_nullable
                  as String?,
        commits: freezed == commits
            ? _self.commits
            : commits // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [PushJob].
extension PushJobPatterns on PushJob {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(TResult Function(_PushJob value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _PushJob() when $default != null:
        return $default(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>(TResult Function(_PushJob value) $default) {
    final _that = this;
    switch (_that) {
      case _PushJob():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_PushJob value)? $default) {
    final _that = this;
    switch (_that) {
      case _PushJob() when $default != null:
        return $default(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(
      String jobId,
      @JsonKey(unknownEnumValue: PushState.unknown) PushState state,
      @JsonKey(unknownEnumValue: PushPhase.unknown) PushPhase phase,
      String? hook,
      String branch,
      String? upstream,
      @TimestampConverter() DateTime startedAt,
      @NullableTimestampConverter() DateTime? finishedAt,
      int elapsedMs,
      String output,
      String? error,
      int? commits,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PushJob() when $default != null:
        return $default(
          _that.jobId,
          _that.state,
          _that.phase,
          _that.hook,
          _that.branch,
          _that.upstream,
          _that.startedAt,
          _that.finishedAt,
          _that.elapsedMs,
          _that.output,
          _that.error,
          _that.commits,
        );
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>(
    TResult Function(
      String jobId,
      @JsonKey(unknownEnumValue: PushState.unknown) PushState state,
      @JsonKey(unknownEnumValue: PushPhase.unknown) PushPhase phase,
      String? hook,
      String branch,
      String? upstream,
      @TimestampConverter() DateTime startedAt,
      @NullableTimestampConverter() DateTime? finishedAt,
      int elapsedMs,
      String output,
      String? error,
      int? commits,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PushJob():
        return $default(
          _that.jobId,
          _that.state,
          _that.phase,
          _that.hook,
          _that.branch,
          _that.upstream,
          _that.startedAt,
          _that.finishedAt,
          _that.elapsedMs,
          _that.output,
          _that.error,
          _that.commits,
        );
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(
      String jobId,
      @JsonKey(unknownEnumValue: PushState.unknown) PushState state,
      @JsonKey(unknownEnumValue: PushPhase.unknown) PushPhase phase,
      String? hook,
      String branch,
      String? upstream,
      @TimestampConverter() DateTime startedAt,
      @NullableTimestampConverter() DateTime? finishedAt,
      int elapsedMs,
      String output,
      String? error,
      int? commits,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PushJob() when $default != null:
        return $default(
          _that.jobId,
          _that.state,
          _that.phase,
          _that.hook,
          _that.branch,
          _that.upstream,
          _that.startedAt,
          _that.finishedAt,
          _that.elapsedMs,
          _that.output,
          _that.error,
          _that.commits,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _PushJob implements PushJob {
  const _PushJob({
    required this.jobId,
    @JsonKey(unknownEnumValue: PushState.unknown) required this.state,
    @JsonKey(unknownEnumValue: PushPhase.unknown) required this.phase,
    this.hook,
    required this.branch,
    this.upstream,
    @TimestampConverter() required this.startedAt,
    @NullableTimestampConverter() this.finishedAt,
    required this.elapsedMs,
    required this.output,
    this.error,
    this.commits,
  });
  factory _PushJob.fromJson(Map<String, dynamic> json) => _$PushJobFromJson(json);

  @override
  final String jobId;
  @override
  @JsonKey(unknownEnumValue: PushState.unknown)
  final PushState state;
  @override
  @JsonKey(unknownEnumValue: PushPhase.unknown)
  final PushPhase phase;
  @override
  final String? hook;
  @override
  final String branch;
  @override
  final String? upstream;
  @override
  @TimestampConverter()
  final DateTime startedAt;
  @override
  @NullableTimestampConverter()
  final DateTime? finishedAt;

  /// By the box's clock.
  @override
  final int elapsedMs;

  /// The output's last 4096 characters.
  @override
  final String output;
  @override
  final String? error;

  /// Commits sent, once pushed.
  @override
  final int? commits;

  /// Create a copy of PushJob
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PushJobCopyWith<_PushJob> get copyWith => __$PushJobCopyWithImpl<_PushJob>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PushJobToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _PushJob &&
            (identical(other.jobId, jobId) || other.jobId == jobId) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.phase, phase) || other.phase == phase) &&
            (identical(other.hook, hook) || other.hook == hook) &&
            (identical(other.branch, branch) || other.branch == branch) &&
            (identical(other.upstream, upstream) || other.upstream == upstream) &&
            (identical(other.startedAt, startedAt) || other.startedAt == startedAt) &&
            (identical(other.finishedAt, finishedAt) || other.finishedAt == finishedAt) &&
            (identical(other.elapsedMs, elapsedMs) || other.elapsedMs == elapsedMs) &&
            (identical(other.output, output) || other.output == output) &&
            (identical(other.error, error) || other.error == error) &&
            (identical(other.commits, commits) || other.commits == commits));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      jobId,
      state,
      phase,
      hook,
      branch,
      upstream,
      startedAt,
      finishedAt,
      elapsedMs,
      output,
      error,
      commits,
    );
  }

  @override
  String toString() {
    return 'PushJob(jobId: $jobId, state: $state, phase: $phase, hook: $hook, branch: $branch, upstream: $upstream, startedAt: $startedAt, finishedAt: $finishedAt, elapsedMs: $elapsedMs, output: $output, error: $error, commits: $commits)';
  }
}

/// @nodoc
abstract mixin class _$PushJobCopyWith<$Res> implements $PushJobCopyWith<$Res> {
  factory _$PushJobCopyWith(_PushJob value, $Res Function(_PushJob) _then) = __$PushJobCopyWithImpl;
  @override
  @useResult
  $Res call({
    String jobId,
    @JsonKey(unknownEnumValue: PushState.unknown) PushState state,
    @JsonKey(unknownEnumValue: PushPhase.unknown) PushPhase phase,
    String? hook,
    String branch,
    String? upstream,
    @TimestampConverter() DateTime startedAt,
    @NullableTimestampConverter() DateTime? finishedAt,
    int elapsedMs,
    String output,
    String? error,
    int? commits,
  });
}

/// @nodoc
class __$PushJobCopyWithImpl<$Res> implements _$PushJobCopyWith<$Res> {
  __$PushJobCopyWithImpl(this._self, this._then);

  final _PushJob _self;
  final $Res Function(_PushJob) _then;

  /// Create a copy of PushJob
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? jobId = null,
    Object? state = null,
    Object? phase = null,
    Object? hook = freezed,
    Object? branch = null,
    Object? upstream = freezed,
    Object? startedAt = null,
    Object? finishedAt = freezed,
    Object? elapsedMs = null,
    Object? output = null,
    Object? error = freezed,
    Object? commits = freezed,
  }) {
    return _then(
      _PushJob(
        jobId: null == jobId
            ? _self.jobId
            : jobId // ignore: cast_nullable_to_non_nullable
                  as String,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as PushState,
        phase: null == phase
            ? _self.phase
            : phase // ignore: cast_nullable_to_non_nullable
                  as PushPhase,
        hook: freezed == hook
            ? _self.hook
            : hook // ignore: cast_nullable_to_non_nullable
                  as String?,
        branch: null == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String,
        upstream: freezed == upstream
            ? _self.upstream
            : upstream // ignore: cast_nullable_to_non_nullable
                  as String?,
        startedAt: null == startedAt
            ? _self.startedAt
            : startedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        finishedAt: freezed == finishedAt
            ? _self.finishedAt
            : finishedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        elapsedMs: null == elapsedMs
            ? _self.elapsedMs
            : elapsedMs // ignore: cast_nullable_to_non_nullable
                  as int,
        output: null == output
            ? _self.output
            : output // ignore: cast_nullable_to_non_nullable
                  as String,
        error: freezed == error
            ? _self.error
            : error // ignore: cast_nullable_to_non_nullable
                  as String?,
        commits: freezed == commits
            ? _self.commits
            : commits // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}

/// @nodoc
mixin _$PushStarted {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get ok;
  PushJob get job;

  /// Create a copy of PushStarted
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PushStartedCopyWith<PushStarted> get copyWith =>
      _$PushStartedCopyWithImpl<PushStarted>(this as PushStarted, _$identity);

  /// Serializes this PushStarted to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as PushStarted;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is PushStarted &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.ok, _this.ok) || other.ok == _this.ok) &&
            (identical(other.job, _this.job) || other.job == _this.job));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as PushStarted;
    return Object.hash(runtimeType, _this.serverTime, _this.seq, _this.ok, _this.job);
  }

  @override
  String toString() {
    final _this = this as PushStarted;
    return 'PushStarted(serverTime: ${_this.serverTime}, seq: ${_this.seq}, ok: ${_this.ok}, job: ${_this.job})';
  }
}

/// @nodoc
abstract mixin class $PushStartedCopyWith<$Res> {
  factory $PushStartedCopyWith(PushStarted value, $Res Function(PushStarted) _then) = _$PushStartedCopyWithImpl;
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, PushJob job});

  $PushJobCopyWith<$Res> get job;
}

/// @nodoc
class _$PushStartedCopyWithImpl<$Res> implements $PushStartedCopyWith<$Res> {
  _$PushStartedCopyWithImpl(this._self, this._then);

  final PushStarted _self;
  final $Res Function(PushStarted) _then;

  /// Create a copy of PushStarted
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? serverTime = null, Object? seq = null, Object? ok = null, Object? job = null}) {
    return _then(
      PushStarted(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        ok: null == ok
            ? _self.ok
            : ok // ignore: cast_nullable_to_non_nullable
                  as bool,
        job: null == job
            ? _self.job
            : job // ignore: cast_nullable_to_non_nullable
                  as PushJob,
      ),
    );
  }

  /// Create a copy of PushStarted
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PushJobCopyWith<$Res> get job {
    return $PushJobCopyWith<$Res>(_self.job, (value) {
      return _then(_self.copyWith(job: value));
    });
  }
}

/// Adds pattern-matching-related methods to [PushStarted].
extension PushStartedPatterns on PushStarted {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_PushStarted value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PushStarted() when $default != null:
        return $default(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>(TResult Function(_PushStarted value) $default) {
    final _that = this;
    switch (_that) {
      case _PushStarted():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_PushStarted value)? $default) {
    final _that = this;
    switch (_that) {
      case _PushStarted() when $default != null:
        return $default(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, PushJob job)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PushStarted() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.job);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>(
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, PushJob job) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PushStarted():
        return $default(_that.serverTime, _that.seq, _that.ok, _that.job);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, PushJob job)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PushStarted() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.job);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _PushStarted implements PushStarted {
  const _PushStarted({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.ok,
    required this.job,
  });
  factory _PushStarted.fromJson(Map<String, dynamic> json) => _$PushStartedFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool ok;
  @override
  final PushJob job;

  /// Create a copy of PushStarted
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PushStartedCopyWith<_PushStarted> get copyWith => __$PushStartedCopyWithImpl<_PushStarted>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PushStartedToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _PushStarted &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.ok, ok) || other.ok == ok) &&
            (identical(other.job, job) || other.job == job));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, ok, job);
  }

  @override
  String toString() {
    return 'PushStarted(serverTime: $serverTime, seq: $seq, ok: $ok, job: $job)';
  }
}

/// @nodoc
abstract mixin class _$PushStartedCopyWith<$Res> implements $PushStartedCopyWith<$Res> {
  factory _$PushStartedCopyWith(_PushStarted value, $Res Function(_PushStarted) _then) = __$PushStartedCopyWithImpl;
  @override
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, PushJob job});

  @override
  $PushJobCopyWith<$Res> get job;
}

/// @nodoc
class __$PushStartedCopyWithImpl<$Res> implements _$PushStartedCopyWith<$Res> {
  __$PushStartedCopyWithImpl(this._self, this._then);

  final _PushStarted _self;
  final $Res Function(_PushStarted) _then;

  /// Create a copy of PushStarted
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? serverTime = null, Object? seq = null, Object? ok = null, Object? job = null}) {
    return _then(
      _PushStarted(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        ok: null == ok
            ? _self.ok
            : ok // ignore: cast_nullable_to_non_nullable
                  as bool,
        job: null == job
            ? _self.job
            : job // ignore: cast_nullable_to_non_nullable
                  as PushJob,
      ),
    );
  }

  /// Create a copy of PushStarted
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PushJobCopyWith<$Res> get job {
    return $PushJobCopyWith<$Res>(_self.job, (value) {
      return _then(_self.copyWith(job: value));
    });
  }
}

/// @nodoc
mixin _$WorktreeDiff {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  String get worktreeId;
  String get base;
  String? get branch;

  /// The one file asked for.
  String? get file;
  String get text;
  bool get truncated;

  /// Create a copy of WorktreeDiff
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $WorktreeDiffCopyWith<WorktreeDiff> get copyWith =>
      _$WorktreeDiffCopyWithImpl<WorktreeDiff>(this as WorktreeDiff, _$identity);

  /// Serializes this WorktreeDiff to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as WorktreeDiff;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is WorktreeDiff &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.worktreeId, _this.worktreeId) || other.worktreeId == _this.worktreeId) &&
            (identical(other.base, _this.base) || other.base == _this.base) &&
            (identical(other.branch, _this.branch) || other.branch == _this.branch) &&
            (identical(other.file, _this.file) || other.file == _this.file) &&
            (identical(other.text, _this.text) || other.text == _this.text) &&
            (identical(other.truncated, _this.truncated) || other.truncated == _this.truncated));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as WorktreeDiff;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.worktreeId,
      _this.base,
      _this.branch,
      _this.file,
      _this.text,
      _this.truncated,
    );
  }

  @override
  String toString() {
    final _this = this as WorktreeDiff;
    return 'WorktreeDiff(serverTime: ${_this.serverTime}, seq: ${_this.seq}, worktreeId: ${_this.worktreeId}, base: ${_this.base}, branch: ${_this.branch}, file: ${_this.file}, text: ${_this.text}, truncated: ${_this.truncated})';
  }
}

/// @nodoc
abstract mixin class $WorktreeDiffCopyWith<$Res> {
  factory $WorktreeDiffCopyWith(WorktreeDiff value, $Res Function(WorktreeDiff) _then) = _$WorktreeDiffCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String worktreeId,
    String base,
    String? branch,
    String? file,
    String text,
    bool truncated,
  });
}

/// @nodoc
class _$WorktreeDiffCopyWithImpl<$Res> implements $WorktreeDiffCopyWith<$Res> {
  _$WorktreeDiffCopyWithImpl(this._self, this._then);

  final WorktreeDiff _self;
  final $Res Function(WorktreeDiff) _then;

  /// Create a copy of WorktreeDiff
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? worktreeId = null,
    Object? base = null,
    Object? branch = freezed,
    Object? file = freezed,
    Object? text = null,
    Object? truncated = null,
  }) {
    return _then(
      WorktreeDiff(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        worktreeId: null == worktreeId
            ? _self.worktreeId
            : worktreeId // ignore: cast_nullable_to_non_nullable
                  as String,
        base: null == base
            ? _self.base
            : base // ignore: cast_nullable_to_non_nullable
                  as String,
        branch: freezed == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String?,
        file: freezed == file
            ? _self.file
            : file // ignore: cast_nullable_to_non_nullable
                  as String?,
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        truncated: null == truncated
            ? _self.truncated
            : truncated // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [WorktreeDiff].
extension WorktreeDiffPatterns on WorktreeDiff {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_WorktreeDiff value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _WorktreeDiff() when $default != null:
        return $default(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>(TResult Function(_WorktreeDiff value) $default) {
    final _that = this;
    switch (_that) {
      case _WorktreeDiff():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_WorktreeDiff value)? $default) {
    final _that = this;
    switch (_that) {
      case _WorktreeDiff() when $default != null:
        return $default(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      String worktreeId,
      String base,
      String? branch,
      String? file,
      String text,
      bool truncated,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _WorktreeDiff() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.worktreeId,
          _that.base,
          _that.branch,
          _that.file,
          _that.text,
          _that.truncated,
        );
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>(
    TResult Function(
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      String worktreeId,
      String base,
      String? branch,
      String? file,
      String text,
      bool truncated,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _WorktreeDiff():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.worktreeId,
          _that.base,
          _that.branch,
          _that.file,
          _that.text,
          _that.truncated,
        );
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      String worktreeId,
      String base,
      String? branch,
      String? file,
      String text,
      bool truncated,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _WorktreeDiff() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.worktreeId,
          _that.base,
          _that.branch,
          _that.file,
          _that.text,
          _that.truncated,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _WorktreeDiff implements WorktreeDiff {
  const _WorktreeDiff({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.worktreeId,
    required this.base,
    this.branch,
    this.file,
    required this.text,
    required this.truncated,
  });
  factory _WorktreeDiff.fromJson(Map<String, dynamic> json) => _$WorktreeDiffFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final String worktreeId;
  @override
  final String base;
  @override
  final String? branch;

  /// The one file asked for.
  @override
  final String? file;
  @override
  final String text;
  @override
  final bool truncated;

  /// Create a copy of WorktreeDiff
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$WorktreeDiffCopyWith<_WorktreeDiff> get copyWith => __$WorktreeDiffCopyWithImpl<_WorktreeDiff>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$WorktreeDiffToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _WorktreeDiff &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.worktreeId, worktreeId) || other.worktreeId == worktreeId) &&
            (identical(other.base, base) || other.base == base) &&
            (identical(other.branch, branch) || other.branch == branch) &&
            (identical(other.file, file) || other.file == file) &&
            (identical(other.text, text) || other.text == text) &&
            (identical(other.truncated, truncated) || other.truncated == truncated));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, worktreeId, base, branch, file, text, truncated);
  }

  @override
  String toString() {
    return 'WorktreeDiff(serverTime: $serverTime, seq: $seq, worktreeId: $worktreeId, base: $base, branch: $branch, file: $file, text: $text, truncated: $truncated)';
  }
}

/// @nodoc
abstract mixin class _$WorktreeDiffCopyWith<$Res> implements $WorktreeDiffCopyWith<$Res> {
  factory _$WorktreeDiffCopyWith(_WorktreeDiff value, $Res Function(_WorktreeDiff) _then) = __$WorktreeDiffCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String worktreeId,
    String base,
    String? branch,
    String? file,
    String text,
    bool truncated,
  });
}

/// @nodoc
class __$WorktreeDiffCopyWithImpl<$Res> implements _$WorktreeDiffCopyWith<$Res> {
  __$WorktreeDiffCopyWithImpl(this._self, this._then);

  final _WorktreeDiff _self;
  final $Res Function(_WorktreeDiff) _then;

  /// Create a copy of WorktreeDiff
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? worktreeId = null,
    Object? base = null,
    Object? branch = freezed,
    Object? file = freezed,
    Object? text = null,
    Object? truncated = null,
  }) {
    return _then(
      _WorktreeDiff(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        worktreeId: null == worktreeId
            ? _self.worktreeId
            : worktreeId // ignore: cast_nullable_to_non_nullable
                  as String,
        base: null == base
            ? _self.base
            : base // ignore: cast_nullable_to_non_nullable
                  as String,
        branch: freezed == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String?,
        file: freezed == file
            ? _self.file
            : file // ignore: cast_nullable_to_non_nullable
                  as String?,
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        truncated: null == truncated
            ? _self.truncated
            : truncated // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// @nodoc
mixin _$SyncWorktreeRequest {
  @JsonKey(includeIfNull: false)
  bool? get rebase;

  /// Create a copy of SyncWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $SyncWorktreeRequestCopyWith<SyncWorktreeRequest> get copyWith =>
      _$SyncWorktreeRequestCopyWithImpl<SyncWorktreeRequest>(this as SyncWorktreeRequest, _$identity);

  /// Serializes this SyncWorktreeRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as SyncWorktreeRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is SyncWorktreeRequest &&
            (identical(other.rebase, _this.rebase) || other.rebase == _this.rebase));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as SyncWorktreeRequest;
    return Object.hash(runtimeType, _this.rebase);
  }

  @override
  String toString() {
    final _this = this as SyncWorktreeRequest;
    return 'SyncWorktreeRequest(rebase: ${_this.rebase})';
  }
}

/// @nodoc
abstract mixin class $SyncWorktreeRequestCopyWith<$Res> {
  factory $SyncWorktreeRequestCopyWith(SyncWorktreeRequest value, $Res Function(SyncWorktreeRequest) _then) =
      _$SyncWorktreeRequestCopyWithImpl;
  @useResult
  $Res call({@JsonKey(includeIfNull: false) bool? rebase});
}

/// @nodoc
class _$SyncWorktreeRequestCopyWithImpl<$Res> implements $SyncWorktreeRequestCopyWith<$Res> {
  _$SyncWorktreeRequestCopyWithImpl(this._self, this._then);

  final SyncWorktreeRequest _self;
  final $Res Function(SyncWorktreeRequest) _then;

  /// Create a copy of SyncWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? rebase = freezed}) {
    return _then(
      SyncWorktreeRequest(
        rebase: freezed == rebase
            ? _self.rebase
            : rebase // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [SyncWorktreeRequest].
extension SyncWorktreeRequestPatterns on SyncWorktreeRequest {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_SyncWorktreeRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SyncWorktreeRequest() when $default != null:
        return $default(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>(TResult Function(_SyncWorktreeRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _SyncWorktreeRequest():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_SyncWorktreeRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _SyncWorktreeRequest() when $default != null:
        return $default(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(@JsonKey(includeIfNull: false) bool? rebase)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SyncWorktreeRequest() when $default != null:
        return $default(_that.rebase);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>(TResult Function(@JsonKey(includeIfNull: false) bool? rebase) $default) {
    final _that = this;
    switch (_that) {
      case _SyncWorktreeRequest():
        return $default(_that.rebase);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(@JsonKey(includeIfNull: false) bool? rebase)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SyncWorktreeRequest() when $default != null:
        return $default(_that.rebase);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _SyncWorktreeRequest implements SyncWorktreeRequest {
  const _SyncWorktreeRequest({@JsonKey(includeIfNull: false) this.rebase});
  factory _SyncWorktreeRequest.fromJson(Map<String, dynamic> json) => _$SyncWorktreeRequestFromJson(json);

  @override
  @JsonKey(includeIfNull: false)
  final bool? rebase;

  /// Create a copy of SyncWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$SyncWorktreeRequestCopyWith<_SyncWorktreeRequest> get copyWith =>
      __$SyncWorktreeRequestCopyWithImpl<_SyncWorktreeRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$SyncWorktreeRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _SyncWorktreeRequest &&
            (identical(other.rebase, rebase) || other.rebase == rebase));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, rebase);
  }

  @override
  String toString() {
    return 'SyncWorktreeRequest(rebase: $rebase)';
  }
}

/// @nodoc
abstract mixin class _$SyncWorktreeRequestCopyWith<$Res> implements $SyncWorktreeRequestCopyWith<$Res> {
  factory _$SyncWorktreeRequestCopyWith(_SyncWorktreeRequest value, $Res Function(_SyncWorktreeRequest) _then) =
      __$SyncWorktreeRequestCopyWithImpl;
  @override
  @useResult
  $Res call({@JsonKey(includeIfNull: false) bool? rebase});
}

/// @nodoc
class __$SyncWorktreeRequestCopyWithImpl<$Res> implements _$SyncWorktreeRequestCopyWith<$Res> {
  __$SyncWorktreeRequestCopyWithImpl(this._self, this._then);

  final _SyncWorktreeRequest _self;
  final $Res Function(_SyncWorktreeRequest) _then;

  /// Create a copy of SyncWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? rebase = freezed}) {
    return _then(
      _SyncWorktreeRequest(
        rebase: freezed == rebase
            ? _self.rebase
            : rebase // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// @nodoc
mixin _$SyncWorktreeResult {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get ok;
  bool get synced;
  bool get conflict;
  @JsonKey(unknownEnumValue: SyncMode.unknown)
  SyncMode get mode;
  List<String> get files;
  int get ahead;
  int get behind;
  String? get message;

  /// Create a copy of SyncWorktreeResult
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $SyncWorktreeResultCopyWith<SyncWorktreeResult> get copyWith =>
      _$SyncWorktreeResultCopyWithImpl<SyncWorktreeResult>(this as SyncWorktreeResult, _$identity);

  /// Serializes this SyncWorktreeResult to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as SyncWorktreeResult;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is SyncWorktreeResult &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.ok, _this.ok) || other.ok == _this.ok) &&
            (identical(other.synced, _this.synced) || other.synced == _this.synced) &&
            (identical(other.conflict, _this.conflict) || other.conflict == _this.conflict) &&
            (identical(other.mode, _this.mode) || other.mode == _this.mode) &&
            const DeepCollectionEquality().equals(other.files, _this.files) &&
            (identical(other.ahead, _this.ahead) || other.ahead == _this.ahead) &&
            (identical(other.behind, _this.behind) || other.behind == _this.behind) &&
            (identical(other.message, _this.message) || other.message == _this.message));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as SyncWorktreeResult;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.ok,
      _this.synced,
      _this.conflict,
      _this.mode,
      const DeepCollectionEquality().hash(_this.files),
      _this.ahead,
      _this.behind,
      _this.message,
    );
  }

  @override
  String toString() {
    final _this = this as SyncWorktreeResult;
    return 'SyncWorktreeResult(serverTime: ${_this.serverTime}, seq: ${_this.seq}, ok: ${_this.ok}, synced: ${_this.synced}, conflict: ${_this.conflict}, mode: ${_this.mode}, files: ${_this.files}, ahead: ${_this.ahead}, behind: ${_this.behind}, message: ${_this.message})';
  }
}

/// @nodoc
abstract mixin class $SyncWorktreeResultCopyWith<$Res> {
  factory $SyncWorktreeResultCopyWith(SyncWorktreeResult value, $Res Function(SyncWorktreeResult) _then) =
      _$SyncWorktreeResultCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    bool synced,
    bool conflict,
    @JsonKey(unknownEnumValue: SyncMode.unknown) SyncMode mode,
    List<String> files,
    int ahead,
    int behind,
    String? message,
  });
}

/// @nodoc
class _$SyncWorktreeResultCopyWithImpl<$Res> implements $SyncWorktreeResultCopyWith<$Res> {
  _$SyncWorktreeResultCopyWithImpl(this._self, this._then);

  final SyncWorktreeResult _self;
  final $Res Function(SyncWorktreeResult) _then;

  /// Create a copy of SyncWorktreeResult
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? synced = null,
    Object? conflict = null,
    Object? mode = null,
    Object? files = null,
    Object? ahead = null,
    Object? behind = null,
    Object? message = freezed,
  }) {
    return _then(
      SyncWorktreeResult(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        ok: null == ok
            ? _self.ok
            : ok // ignore: cast_nullable_to_non_nullable
                  as bool,
        synced: null == synced
            ? _self.synced
            : synced // ignore: cast_nullable_to_non_nullable
                  as bool,
        conflict: null == conflict
            ? _self.conflict
            : conflict // ignore: cast_nullable_to_non_nullable
                  as bool,
        mode: null == mode
            ? _self.mode
            : mode // ignore: cast_nullable_to_non_nullable
                  as SyncMode,
        files: null == files
            ? _self.files
            : files // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        ahead: null == ahead
            ? _self.ahead
            : ahead // ignore: cast_nullable_to_non_nullable
                  as int,
        behind: null == behind
            ? _self.behind
            : behind // ignore: cast_nullable_to_non_nullable
                  as int,
        message: freezed == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [SyncWorktreeResult].
extension SyncWorktreeResultPatterns on SyncWorktreeResult {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_SyncWorktreeResult value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SyncWorktreeResult() when $default != null:
        return $default(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>(TResult Function(_SyncWorktreeResult value) $default) {
    final _that = this;
    switch (_that) {
      case _SyncWorktreeResult():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_SyncWorktreeResult value)? $default) {
    final _that = this;
    switch (_that) {
      case _SyncWorktreeResult() when $default != null:
        return $default(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      bool ok,
      bool synced,
      bool conflict,
      @JsonKey(unknownEnumValue: SyncMode.unknown) SyncMode mode,
      List<String> files,
      int ahead,
      int behind,
      String? message,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SyncWorktreeResult() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.ok,
          _that.synced,
          _that.conflict,
          _that.mode,
          _that.files,
          _that.ahead,
          _that.behind,
          _that.message,
        );
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>(
    TResult Function(
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      bool ok,
      bool synced,
      bool conflict,
      @JsonKey(unknownEnumValue: SyncMode.unknown) SyncMode mode,
      List<String> files,
      int ahead,
      int behind,
      String? message,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SyncWorktreeResult():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.ok,
          _that.synced,
          _that.conflict,
          _that.mode,
          _that.files,
          _that.ahead,
          _that.behind,
          _that.message,
        );
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(
      @TimestampConverter() DateTime serverTime,
      @SeqConverter() Seq seq,
      bool ok,
      bool synced,
      bool conflict,
      @JsonKey(unknownEnumValue: SyncMode.unknown) SyncMode mode,
      List<String> files,
      int ahead,
      int behind,
      String? message,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SyncWorktreeResult() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.ok,
          _that.synced,
          _that.conflict,
          _that.mode,
          _that.files,
          _that.ahead,
          _that.behind,
          _that.message,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _SyncWorktreeResult implements SyncWorktreeResult {
  const _SyncWorktreeResult({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.ok,
    required this.synced,
    required this.conflict,
    @JsonKey(unknownEnumValue: SyncMode.unknown) required this.mode,
    List<String> files = const <String>[],
    required this.ahead,
    required this.behind,
    this.message,
  }) : _files = files;
  factory _SyncWorktreeResult.fromJson(Map<String, dynamic> json) => _$SyncWorktreeResultFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool ok;
  @override
  final bool synced;
  @override
  final bool conflict;
  @override
  @JsonKey(unknownEnumValue: SyncMode.unknown)
  final SyncMode mode;
  final List<String> _files;
  @override
  @JsonKey()
  List<String> get files {
    if (_files is EqualUnmodifiableListView) return _files;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_files);
  }

  @override
  final int ahead;
  @override
  final int behind;
  @override
  final String? message;

  /// Create a copy of SyncWorktreeResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$SyncWorktreeResultCopyWith<_SyncWorktreeResult> get copyWith =>
      __$SyncWorktreeResultCopyWithImpl<_SyncWorktreeResult>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$SyncWorktreeResultToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _SyncWorktreeResult &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.ok, ok) || other.ok == ok) &&
            (identical(other.synced, synced) || other.synced == synced) &&
            (identical(other.conflict, conflict) || other.conflict == conflict) &&
            (identical(other.mode, mode) || other.mode == mode) &&
            const DeepCollectionEquality().equals(other.files, _files) &&
            (identical(other.ahead, ahead) || other.ahead == ahead) &&
            (identical(other.behind, behind) || other.behind == behind) &&
            (identical(other.message, message) || other.message == message));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      serverTime,
      seq,
      ok,
      synced,
      conflict,
      mode,
      const DeepCollectionEquality().hash(_files),
      ahead,
      behind,
      message,
    );
  }

  @override
  String toString() {
    return 'SyncWorktreeResult(serverTime: $serverTime, seq: $seq, ok: $ok, synced: $synced, conflict: $conflict, mode: $mode, files: $files, ahead: $ahead, behind: $behind, message: $message)';
  }
}

/// @nodoc
abstract mixin class _$SyncWorktreeResultCopyWith<$Res> implements $SyncWorktreeResultCopyWith<$Res> {
  factory _$SyncWorktreeResultCopyWith(_SyncWorktreeResult value, $Res Function(_SyncWorktreeResult) _then) =
      __$SyncWorktreeResultCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    bool synced,
    bool conflict,
    @JsonKey(unknownEnumValue: SyncMode.unknown) SyncMode mode,
    List<String> files,
    int ahead,
    int behind,
    String? message,
  });
}

/// @nodoc
class __$SyncWorktreeResultCopyWithImpl<$Res> implements _$SyncWorktreeResultCopyWith<$Res> {
  __$SyncWorktreeResultCopyWithImpl(this._self, this._then);

  final _SyncWorktreeResult _self;
  final $Res Function(_SyncWorktreeResult) _then;

  /// Create a copy of SyncWorktreeResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? synced = null,
    Object? conflict = null,
    Object? mode = null,
    Object? files = null,
    Object? ahead = null,
    Object? behind = null,
    Object? message = freezed,
  }) {
    return _then(
      _SyncWorktreeResult(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        ok: null == ok
            ? _self.ok
            : ok // ignore: cast_nullable_to_non_nullable
                  as bool,
        synced: null == synced
            ? _self.synced
            : synced // ignore: cast_nullable_to_non_nullable
                  as bool,
        conflict: null == conflict
            ? _self.conflict
            : conflict // ignore: cast_nullable_to_non_nullable
                  as bool,
        mode: null == mode
            ? _self.mode
            : mode // ignore: cast_nullable_to_non_nullable
                  as SyncMode,
        files: null == files
            ? _self._files
            : files // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        ahead: null == ahead
            ? _self.ahead
            : ahead // ignore: cast_nullable_to_non_nullable
                  as int,
        behind: null == behind
            ? _self.behind
            : behind // ignore: cast_nullable_to_non_nullable
                  as int,
        message: freezed == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$RemoveWorktreeRequest {
  bool get confirm;
  @JsonKey(includeIfNull: false)
  bool? get force;

  /// Create a copy of RemoveWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $RemoveWorktreeRequestCopyWith<RemoveWorktreeRequest> get copyWith =>
      _$RemoveWorktreeRequestCopyWithImpl<RemoveWorktreeRequest>(this as RemoveWorktreeRequest, _$identity);

  /// Serializes this RemoveWorktreeRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as RemoveWorktreeRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is RemoveWorktreeRequest &&
            (identical(other.confirm, _this.confirm) || other.confirm == _this.confirm) &&
            (identical(other.force, _this.force) || other.force == _this.force));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as RemoveWorktreeRequest;
    return Object.hash(runtimeType, _this.confirm, _this.force);
  }

  @override
  String toString() {
    final _this = this as RemoveWorktreeRequest;
    return 'RemoveWorktreeRequest(confirm: ${_this.confirm}, force: ${_this.force})';
  }
}

/// @nodoc
abstract mixin class $RemoveWorktreeRequestCopyWith<$Res> {
  factory $RemoveWorktreeRequestCopyWith(RemoveWorktreeRequest value, $Res Function(RemoveWorktreeRequest) _then) =
      _$RemoveWorktreeRequestCopyWithImpl;
  @useResult
  $Res call({bool confirm, @JsonKey(includeIfNull: false) bool? force});
}

/// @nodoc
class _$RemoveWorktreeRequestCopyWithImpl<$Res> implements $RemoveWorktreeRequestCopyWith<$Res> {
  _$RemoveWorktreeRequestCopyWithImpl(this._self, this._then);

  final RemoveWorktreeRequest _self;
  final $Res Function(RemoveWorktreeRequest) _then;

  /// Create a copy of RemoveWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? confirm = null, Object? force = freezed}) {
    return _then(
      RemoveWorktreeRequest(
        confirm: null == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool,
        force: freezed == force
            ? _self.force
            : force // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [RemoveWorktreeRequest].
extension RemoveWorktreeRequestPatterns on RemoveWorktreeRequest {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>(
    TResult Function(_RemoveWorktreeRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _RemoveWorktreeRequest() when $default != null:
        return $default(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>(TResult Function(_RemoveWorktreeRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _RemoveWorktreeRequest():
        return $default(_that);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_RemoveWorktreeRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _RemoveWorktreeRequest() when $default != null:
        return $default(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>(
    TResult Function(bool confirm, @JsonKey(includeIfNull: false) bool? force)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _RemoveWorktreeRequest() when $default != null:
        return $default(_that.confirm, _that.force);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>(
    TResult Function(bool confirm, @JsonKey(includeIfNull: false) bool? force) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _RemoveWorktreeRequest():
        return $default(_that.confirm, _that.force);
      case _:
        throw StateError('Unexpected subclass');
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>(
    TResult? Function(bool confirm, @JsonKey(includeIfNull: false) bool? force)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _RemoveWorktreeRequest() when $default != null:
        return $default(_that.confirm, _that.force);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _RemoveWorktreeRequest implements RemoveWorktreeRequest {
  const _RemoveWorktreeRequest({this.confirm = true, @JsonKey(includeIfNull: false) this.force});
  factory _RemoveWorktreeRequest.fromJson(Map<String, dynamic> json) => _$RemoveWorktreeRequestFromJson(json);

  @override
  @JsonKey()
  final bool confirm;
  @override
  @JsonKey(includeIfNull: false)
  final bool? force;

  /// Create a copy of RemoveWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$RemoveWorktreeRequestCopyWith<_RemoveWorktreeRequest> get copyWith =>
      __$RemoveWorktreeRequestCopyWithImpl<_RemoveWorktreeRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$RemoveWorktreeRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _RemoveWorktreeRequest &&
            (identical(other.confirm, confirm) || other.confirm == confirm) &&
            (identical(other.force, force) || other.force == force));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, confirm, force);
  }

  @override
  String toString() {
    return 'RemoveWorktreeRequest(confirm: $confirm, force: $force)';
  }
}

/// @nodoc
abstract mixin class _$RemoveWorktreeRequestCopyWith<$Res> implements $RemoveWorktreeRequestCopyWith<$Res> {
  factory _$RemoveWorktreeRequestCopyWith(_RemoveWorktreeRequest value, $Res Function(_RemoveWorktreeRequest) _then) =
      __$RemoveWorktreeRequestCopyWithImpl;
  @override
  @useResult
  $Res call({bool confirm, @JsonKey(includeIfNull: false) bool? force});
}

/// @nodoc
class __$RemoveWorktreeRequestCopyWithImpl<$Res> implements _$RemoveWorktreeRequestCopyWith<$Res> {
  __$RemoveWorktreeRequestCopyWithImpl(this._self, this._then);

  final _RemoveWorktreeRequest _self;
  final $Res Function(_RemoveWorktreeRequest) _then;

  /// Create a copy of RemoveWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? confirm = null, Object? force = freezed}) {
    return _then(
      _RemoveWorktreeRequest(
        confirm: null == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool,
        force: freezed == force
            ? _self.force
            : force // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}
