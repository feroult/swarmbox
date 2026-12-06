// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'files.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$FileStat {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;

  /// Resolved (symlinks followed), with the home as `~`.
  String get path;
  String get name;

  /// [path] for a folder, else the folder it is in.
  String get dir;
  @JsonKey(unknownEnumValue: FileKind.unknown)
  FileKind get kind;
  @JsonKey(unknownEnumValue: FileCategory.unknown)
  FileCategory get category;
  String get mime;
  int get size;
  @TimestampConverter()
  DateTime get mtime;

  /// The line the path pointed at (`:12`, `#L12-L30`), from 1.
  int? get line;
  int? get endLine;
  int? get col;

  /// Create a copy of FileStat
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $FileStatCopyWith<FileStat> get copyWith => _$FileStatCopyWithImpl<FileStat>(this as FileStat, _$identity);

  /// Serializes this FileStat to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as FileStat;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is FileStat &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.path, _this.path) || other.path == _this.path) &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.dir, _this.dir) || other.dir == _this.dir) &&
            (identical(other.kind, _this.kind) || other.kind == _this.kind) &&
            (identical(other.category, _this.category) || other.category == _this.category) &&
            (identical(other.mime, _this.mime) || other.mime == _this.mime) &&
            (identical(other.size, _this.size) || other.size == _this.size) &&
            (identical(other.mtime, _this.mtime) || other.mtime == _this.mtime) &&
            (identical(other.line, _this.line) || other.line == _this.line) &&
            (identical(other.endLine, _this.endLine) || other.endLine == _this.endLine) &&
            (identical(other.col, _this.col) || other.col == _this.col));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as FileStat;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.path,
      _this.name,
      _this.dir,
      _this.kind,
      _this.category,
      _this.mime,
      _this.size,
      _this.mtime,
      _this.line,
      _this.endLine,
      _this.col,
    );
  }

  @override
  String toString() {
    final _this = this as FileStat;
    return 'FileStat(serverTime: ${_this.serverTime}, seq: ${_this.seq}, path: ${_this.path}, name: ${_this.name}, dir: ${_this.dir}, kind: ${_this.kind}, category: ${_this.category}, mime: ${_this.mime}, size: ${_this.size}, mtime: ${_this.mtime}, line: ${_this.line}, endLine: ${_this.endLine}, col: ${_this.col})';
  }
}

/// @nodoc
abstract mixin class $FileStatCopyWith<$Res> {
  factory $FileStatCopyWith(FileStat value, $Res Function(FileStat) _then) = _$FileStatCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String path,
    String name,
    String dir,
    @JsonKey(unknownEnumValue: FileKind.unknown) FileKind kind,
    @JsonKey(unknownEnumValue: FileCategory.unknown) FileCategory category,
    String mime,
    int size,
    @TimestampConverter() DateTime mtime,
    int? line,
    int? endLine,
    int? col,
  });
}

/// @nodoc
class _$FileStatCopyWithImpl<$Res> implements $FileStatCopyWith<$Res> {
  _$FileStatCopyWithImpl(this._self, this._then);

  final FileStat _self;
  final $Res Function(FileStat) _then;

  /// Create a copy of FileStat
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? path = null,
    Object? name = null,
    Object? dir = null,
    Object? kind = null,
    Object? category = null,
    Object? mime = null,
    Object? size = null,
    Object? mtime = null,
    Object? line = freezed,
    Object? endLine = freezed,
    Object? col = freezed,
  }) {
    return _then(
      FileStat(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        dir: null == dir
            ? _self.dir
            : dir // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as FileKind,
        category: null == category
            ? _self.category
            : category // ignore: cast_nullable_to_non_nullable
                  as FileCategory,
        mime: null == mime
            ? _self.mime
            : mime // ignore: cast_nullable_to_non_nullable
                  as String,
        size: null == size
            ? _self.size
            : size // ignore: cast_nullable_to_non_nullable
                  as int,
        mtime: null == mtime
            ? _self.mtime
            : mtime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        line: freezed == line
            ? _self.line
            : line // ignore: cast_nullable_to_non_nullable
                  as int?,
        endLine: freezed == endLine
            ? _self.endLine
            : endLine // ignore: cast_nullable_to_non_nullable
                  as int?,
        col: freezed == col
            ? _self.col
            : col // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [FileStat].
extension FileStatPatterns on FileStat {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_FileStat value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _FileStat() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_FileStat value) $default) {
    final _that = this;
    switch (_that) {
      case _FileStat():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_FileStat value)? $default) {
    final _that = this;
    switch (_that) {
      case _FileStat() when $default != null:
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
      String path,
      String name,
      String dir,
      @JsonKey(unknownEnumValue: FileKind.unknown) FileKind kind,
      @JsonKey(unknownEnumValue: FileCategory.unknown) FileCategory category,
      String mime,
      int size,
      @TimestampConverter() DateTime mtime,
      int? line,
      int? endLine,
      int? col,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _FileStat() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.path,
          _that.name,
          _that.dir,
          _that.kind,
          _that.category,
          _that.mime,
          _that.size,
          _that.mtime,
          _that.line,
          _that.endLine,
          _that.col,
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
      String path,
      String name,
      String dir,
      @JsonKey(unknownEnumValue: FileKind.unknown) FileKind kind,
      @JsonKey(unknownEnumValue: FileCategory.unknown) FileCategory category,
      String mime,
      int size,
      @TimestampConverter() DateTime mtime,
      int? line,
      int? endLine,
      int? col,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _FileStat():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.path,
          _that.name,
          _that.dir,
          _that.kind,
          _that.category,
          _that.mime,
          _that.size,
          _that.mtime,
          _that.line,
          _that.endLine,
          _that.col,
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
      String path,
      String name,
      String dir,
      @JsonKey(unknownEnumValue: FileKind.unknown) FileKind kind,
      @JsonKey(unknownEnumValue: FileCategory.unknown) FileCategory category,
      String mime,
      int size,
      @TimestampConverter() DateTime mtime,
      int? line,
      int? endLine,
      int? col,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _FileStat() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.path,
          _that.name,
          _that.dir,
          _that.kind,
          _that.category,
          _that.mime,
          _that.size,
          _that.mtime,
          _that.line,
          _that.endLine,
          _that.col,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _FileStat implements FileStat {
  const _FileStat({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.path,
    required this.name,
    required this.dir,
    @JsonKey(unknownEnumValue: FileKind.unknown) required this.kind,
    @JsonKey(unknownEnumValue: FileCategory.unknown) required this.category,
    required this.mime,
    required this.size,
    @TimestampConverter() required this.mtime,
    this.line,
    this.endLine,
    this.col,
  });
  factory _FileStat.fromJson(Map<String, dynamic> json) => _$FileStatFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;

  /// Resolved (symlinks followed), with the home as `~`.
  @override
  final String path;
  @override
  final String name;

  /// [path] for a folder, else the folder it is in.
  @override
  final String dir;
  @override
  @JsonKey(unknownEnumValue: FileKind.unknown)
  final FileKind kind;
  @override
  @JsonKey(unknownEnumValue: FileCategory.unknown)
  final FileCategory category;
  @override
  final String mime;
  @override
  final int size;
  @override
  @TimestampConverter()
  final DateTime mtime;

  /// The line the path pointed at (`:12`, `#L12-L30`), from 1.
  @override
  final int? line;
  @override
  final int? endLine;
  @override
  final int? col;

  /// Create a copy of FileStat
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$FileStatCopyWith<_FileStat> get copyWith => __$FileStatCopyWithImpl<_FileStat>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$FileStatToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _FileStat &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.path, path) || other.path == path) &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.dir, dir) || other.dir == dir) &&
            (identical(other.kind, kind) || other.kind == kind) &&
            (identical(other.category, category) || other.category == category) &&
            (identical(other.mime, mime) || other.mime == mime) &&
            (identical(other.size, size) || other.size == size) &&
            (identical(other.mtime, mtime) || other.mtime == mtime) &&
            (identical(other.line, line) || other.line == line) &&
            (identical(other.endLine, endLine) || other.endLine == endLine) &&
            (identical(other.col, col) || other.col == col));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      serverTime,
      seq,
      path,
      name,
      dir,
      kind,
      category,
      mime,
      size,
      mtime,
      line,
      endLine,
      col,
    );
  }

  @override
  String toString() {
    return 'FileStat(serverTime: $serverTime, seq: $seq, path: $path, name: $name, dir: $dir, kind: $kind, category: $category, mime: $mime, size: $size, mtime: $mtime, line: $line, endLine: $endLine, col: $col)';
  }
}

/// @nodoc
abstract mixin class _$FileStatCopyWith<$Res> implements $FileStatCopyWith<$Res> {
  factory _$FileStatCopyWith(_FileStat value, $Res Function(_FileStat) _then) = __$FileStatCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String path,
    String name,
    String dir,
    @JsonKey(unknownEnumValue: FileKind.unknown) FileKind kind,
    @JsonKey(unknownEnumValue: FileCategory.unknown) FileCategory category,
    String mime,
    int size,
    @TimestampConverter() DateTime mtime,
    int? line,
    int? endLine,
    int? col,
  });
}

/// @nodoc
class __$FileStatCopyWithImpl<$Res> implements _$FileStatCopyWith<$Res> {
  __$FileStatCopyWithImpl(this._self, this._then);

  final _FileStat _self;
  final $Res Function(_FileStat) _then;

  /// Create a copy of FileStat
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? path = null,
    Object? name = null,
    Object? dir = null,
    Object? kind = null,
    Object? category = null,
    Object? mime = null,
    Object? size = null,
    Object? mtime = null,
    Object? line = freezed,
    Object? endLine = freezed,
    Object? col = freezed,
  }) {
    return _then(
      _FileStat(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        dir: null == dir
            ? _self.dir
            : dir // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as FileKind,
        category: null == category
            ? _self.category
            : category // ignore: cast_nullable_to_non_nullable
                  as FileCategory,
        mime: null == mime
            ? _self.mime
            : mime // ignore: cast_nullable_to_non_nullable
                  as String,
        size: null == size
            ? _self.size
            : size // ignore: cast_nullable_to_non_nullable
                  as int,
        mtime: null == mtime
            ? _self.mtime
            : mtime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        line: freezed == line
            ? _self.line
            : line // ignore: cast_nullable_to_non_nullable
                  as int?,
        endLine: freezed == endLine
            ? _self.endLine
            : endLine // ignore: cast_nullable_to_non_nullable
                  as int?,
        col: freezed == col
            ? _self.col
            : col // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}

/// @nodoc
mixin _$FileList {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  String get path;
  List<FileEntry> get entries;

  /// The folder holds more than [entries].
  bool get truncated;

  /// Names read but not listed.
  int get omitted;

  /// The box stopped reading names: there are more than [entries] plus [omitted].
  bool get omittedAtLeast;

  /// Create a copy of FileList
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $FileListCopyWith<FileList> get copyWith => _$FileListCopyWithImpl<FileList>(this as FileList, _$identity);

  /// Serializes this FileList to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as FileList;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is FileList &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.path, _this.path) || other.path == _this.path) &&
            const DeepCollectionEquality().equals(other.entries, _this.entries) &&
            (identical(other.truncated, _this.truncated) || other.truncated == _this.truncated) &&
            (identical(other.omitted, _this.omitted) || other.omitted == _this.omitted) &&
            (identical(other.omittedAtLeast, _this.omittedAtLeast) || other.omittedAtLeast == _this.omittedAtLeast));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as FileList;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.path,
      const DeepCollectionEquality().hash(_this.entries),
      _this.truncated,
      _this.omitted,
      _this.omittedAtLeast,
    );
  }

  @override
  String toString() {
    final _this = this as FileList;
    return 'FileList(serverTime: ${_this.serverTime}, seq: ${_this.seq}, path: ${_this.path}, entries: ${_this.entries}, truncated: ${_this.truncated}, omitted: ${_this.omitted}, omittedAtLeast: ${_this.omittedAtLeast})';
  }
}

/// @nodoc
abstract mixin class $FileListCopyWith<$Res> {
  factory $FileListCopyWith(FileList value, $Res Function(FileList) _then) = _$FileListCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String path,
    List<FileEntry> entries,
    bool truncated,
    int omitted,
    bool omittedAtLeast,
  });
}

/// @nodoc
class _$FileListCopyWithImpl<$Res> implements $FileListCopyWith<$Res> {
  _$FileListCopyWithImpl(this._self, this._then);

  final FileList _self;
  final $Res Function(FileList) _then;

  /// Create a copy of FileList
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? path = null,
    Object? entries = null,
    Object? truncated = null,
    Object? omitted = null,
    Object? omittedAtLeast = null,
  }) {
    return _then(
      FileList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        entries: null == entries
            ? _self.entries
            : entries // ignore: cast_nullable_to_non_nullable
                  as List<FileEntry>,
        truncated: null == truncated
            ? _self.truncated
            : truncated // ignore: cast_nullable_to_non_nullable
                  as bool,
        omitted: null == omitted
            ? _self.omitted
            : omitted // ignore: cast_nullable_to_non_nullable
                  as int,
        omittedAtLeast: null == omittedAtLeast
            ? _self.omittedAtLeast
            : omittedAtLeast // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [FileList].
extension FileListPatterns on FileList {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_FileList value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _FileList() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_FileList value) $default) {
    final _that = this;
    switch (_that) {
      case _FileList():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_FileList value)? $default) {
    final _that = this;
    switch (_that) {
      case _FileList() when $default != null:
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
      String path,
      List<FileEntry> entries,
      bool truncated,
      int omitted,
      bool omittedAtLeast,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _FileList() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.path,
          _that.entries,
          _that.truncated,
          _that.omitted,
          _that.omittedAtLeast,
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
      String path,
      List<FileEntry> entries,
      bool truncated,
      int omitted,
      bool omittedAtLeast,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _FileList():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.path,
          _that.entries,
          _that.truncated,
          _that.omitted,
          _that.omittedAtLeast,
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
      String path,
      List<FileEntry> entries,
      bool truncated,
      int omitted,
      bool omittedAtLeast,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _FileList() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.path,
          _that.entries,
          _that.truncated,
          _that.omitted,
          _that.omittedAtLeast,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _FileList implements FileList {
  const _FileList({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.path,
    List<FileEntry> entries = const <FileEntry>[],
    required this.truncated,
    required this.omitted,
    required this.omittedAtLeast,
  }) : _entries = entries;
  factory _FileList.fromJson(Map<String, dynamic> json) => _$FileListFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final String path;
  final List<FileEntry> _entries;
  @override
  @JsonKey()
  List<FileEntry> get entries {
    if (_entries is EqualUnmodifiableListView) return _entries;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_entries);
  }

  /// The folder holds more than [entries].
  @override
  final bool truncated;

  /// Names read but not listed.
  @override
  final int omitted;

  /// The box stopped reading names: there are more than [entries] plus [omitted].
  @override
  final bool omittedAtLeast;

  /// Create a copy of FileList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$FileListCopyWith<_FileList> get copyWith => __$FileListCopyWithImpl<_FileList>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$FileListToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _FileList &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.path, path) || other.path == path) &&
            const DeepCollectionEquality().equals(other.entries, _entries) &&
            (identical(other.truncated, truncated) || other.truncated == truncated) &&
            (identical(other.omitted, omitted) || other.omitted == omitted) &&
            (identical(other.omittedAtLeast, omittedAtLeast) || other.omittedAtLeast == omittedAtLeast));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      serverTime,
      seq,
      path,
      const DeepCollectionEquality().hash(_entries),
      truncated,
      omitted,
      omittedAtLeast,
    );
  }

  @override
  String toString() {
    return 'FileList(serverTime: $serverTime, seq: $seq, path: $path, entries: $entries, truncated: $truncated, omitted: $omitted, omittedAtLeast: $omittedAtLeast)';
  }
}

/// @nodoc
abstract mixin class _$FileListCopyWith<$Res> implements $FileListCopyWith<$Res> {
  factory _$FileListCopyWith(_FileList value, $Res Function(_FileList) _then) = __$FileListCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String path,
    List<FileEntry> entries,
    bool truncated,
    int omitted,
    bool omittedAtLeast,
  });
}

/// @nodoc
class __$FileListCopyWithImpl<$Res> implements _$FileListCopyWith<$Res> {
  __$FileListCopyWithImpl(this._self, this._then);

  final _FileList _self;
  final $Res Function(_FileList) _then;

  /// Create a copy of FileList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? path = null,
    Object? entries = null,
    Object? truncated = null,
    Object? omitted = null,
    Object? omittedAtLeast = null,
  }) {
    return _then(
      _FileList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        entries: null == entries
            ? _self._entries
            : entries // ignore: cast_nullable_to_non_nullable
                  as List<FileEntry>,
        truncated: null == truncated
            ? _self.truncated
            : truncated // ignore: cast_nullable_to_non_nullable
                  as bool,
        omitted: null == omitted
            ? _self.omitted
            : omitted // ignore: cast_nullable_to_non_nullable
                  as int,
        omittedAtLeast: null == omittedAtLeast
            ? _self.omittedAtLeast
            : omittedAtLeast // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// @nodoc
mixin _$FileEntry {
  String get name;
  String get path;
  @JsonKey(unknownEnumValue: FileKind.unknown)
  FileKind get kind;
  @JsonKey(unknownEnumValue: FileCategory.unknown)
  FileCategory get category;
  int get size;
  @TimestampConverter()
  DateTime get mtime;

  /// Create a copy of FileEntry
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $FileEntryCopyWith<FileEntry> get copyWith => _$FileEntryCopyWithImpl<FileEntry>(this as FileEntry, _$identity);

  /// Serializes this FileEntry to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as FileEntry;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is FileEntry &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.path, _this.path) || other.path == _this.path) &&
            (identical(other.kind, _this.kind) || other.kind == _this.kind) &&
            (identical(other.category, _this.category) || other.category == _this.category) &&
            (identical(other.size, _this.size) || other.size == _this.size) &&
            (identical(other.mtime, _this.mtime) || other.mtime == _this.mtime));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as FileEntry;
    return Object.hash(runtimeType, _this.name, _this.path, _this.kind, _this.category, _this.size, _this.mtime);
  }

  @override
  String toString() {
    final _this = this as FileEntry;
    return 'FileEntry(name: ${_this.name}, path: ${_this.path}, kind: ${_this.kind}, category: ${_this.category}, size: ${_this.size}, mtime: ${_this.mtime})';
  }
}

/// @nodoc
abstract mixin class $FileEntryCopyWith<$Res> {
  factory $FileEntryCopyWith(FileEntry value, $Res Function(FileEntry) _then) = _$FileEntryCopyWithImpl;
  @useResult
  $Res call({
    String name,
    String path,
    @JsonKey(unknownEnumValue: FileKind.unknown) FileKind kind,
    @JsonKey(unknownEnumValue: FileCategory.unknown) FileCategory category,
    int size,
    @TimestampConverter() DateTime mtime,
  });
}

/// @nodoc
class _$FileEntryCopyWithImpl<$Res> implements $FileEntryCopyWith<$Res> {
  _$FileEntryCopyWithImpl(this._self, this._then);

  final FileEntry _self;
  final $Res Function(FileEntry) _then;

  /// Create a copy of FileEntry
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? name = null,
    Object? path = null,
    Object? kind = null,
    Object? category = null,
    Object? size = null,
    Object? mtime = null,
  }) {
    return _then(
      FileEntry(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as FileKind,
        category: null == category
            ? _self.category
            : category // ignore: cast_nullable_to_non_nullable
                  as FileCategory,
        size: null == size
            ? _self.size
            : size // ignore: cast_nullable_to_non_nullable
                  as int,
        mtime: null == mtime
            ? _self.mtime
            : mtime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [FileEntry].
extension FileEntryPatterns on FileEntry {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_FileEntry value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _FileEntry() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_FileEntry value) $default) {
    final _that = this;
    switch (_that) {
      case _FileEntry():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_FileEntry value)? $default) {
    final _that = this;
    switch (_that) {
      case _FileEntry() when $default != null:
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
      String name,
      String path,
      @JsonKey(unknownEnumValue: FileKind.unknown) FileKind kind,
      @JsonKey(unknownEnumValue: FileCategory.unknown) FileCategory category,
      int size,
      @TimestampConverter() DateTime mtime,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _FileEntry() when $default != null:
        return $default(_that.name, _that.path, _that.kind, _that.category, _that.size, _that.mtime);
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
      String name,
      String path,
      @JsonKey(unknownEnumValue: FileKind.unknown) FileKind kind,
      @JsonKey(unknownEnumValue: FileCategory.unknown) FileCategory category,
      int size,
      @TimestampConverter() DateTime mtime,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _FileEntry():
        return $default(_that.name, _that.path, _that.kind, _that.category, _that.size, _that.mtime);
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
      String name,
      String path,
      @JsonKey(unknownEnumValue: FileKind.unknown) FileKind kind,
      @JsonKey(unknownEnumValue: FileCategory.unknown) FileCategory category,
      int size,
      @TimestampConverter() DateTime mtime,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _FileEntry() when $default != null:
        return $default(_that.name, _that.path, _that.kind, _that.category, _that.size, _that.mtime);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _FileEntry implements FileEntry {
  const _FileEntry({
    required this.name,
    required this.path,
    @JsonKey(unknownEnumValue: FileKind.unknown) required this.kind,
    @JsonKey(unknownEnumValue: FileCategory.unknown) required this.category,
    required this.size,
    @TimestampConverter() required this.mtime,
  });
  factory _FileEntry.fromJson(Map<String, dynamic> json) => _$FileEntryFromJson(json);

  @override
  final String name;
  @override
  final String path;
  @override
  @JsonKey(unknownEnumValue: FileKind.unknown)
  final FileKind kind;
  @override
  @JsonKey(unknownEnumValue: FileCategory.unknown)
  final FileCategory category;
  @override
  final int size;
  @override
  @TimestampConverter()
  final DateTime mtime;

  /// Create a copy of FileEntry
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$FileEntryCopyWith<_FileEntry> get copyWith => __$FileEntryCopyWithImpl<_FileEntry>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$FileEntryToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _FileEntry &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.path, path) || other.path == path) &&
            (identical(other.kind, kind) || other.kind == kind) &&
            (identical(other.category, category) || other.category == category) &&
            (identical(other.size, size) || other.size == size) &&
            (identical(other.mtime, mtime) || other.mtime == mtime));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, name, path, kind, category, size, mtime);
  }

  @override
  String toString() {
    return 'FileEntry(name: $name, path: $path, kind: $kind, category: $category, size: $size, mtime: $mtime)';
  }
}

/// @nodoc
abstract mixin class _$FileEntryCopyWith<$Res> implements $FileEntryCopyWith<$Res> {
  factory _$FileEntryCopyWith(_FileEntry value, $Res Function(_FileEntry) _then) = __$FileEntryCopyWithImpl;
  @override
  @useResult
  $Res call({
    String name,
    String path,
    @JsonKey(unknownEnumValue: FileKind.unknown) FileKind kind,
    @JsonKey(unknownEnumValue: FileCategory.unknown) FileCategory category,
    int size,
    @TimestampConverter() DateTime mtime,
  });
}

/// @nodoc
class __$FileEntryCopyWithImpl<$Res> implements _$FileEntryCopyWith<$Res> {
  __$FileEntryCopyWithImpl(this._self, this._then);

  final _FileEntry _self;
  final $Res Function(_FileEntry) _then;

  /// Create a copy of FileEntry
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? name = null,
    Object? path = null,
    Object? kind = null,
    Object? category = null,
    Object? size = null,
    Object? mtime = null,
  }) {
    return _then(
      _FileEntry(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as FileKind,
        category: null == category
            ? _self.category
            : category // ignore: cast_nullable_to_non_nullable
                  as FileCategory,
        size: null == size
            ? _self.size
            : size // ignore: cast_nullable_to_non_nullable
                  as int,
        mtime: null == mtime
            ? _self.mtime
            : mtime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
      ),
    );
  }
}

/// @nodoc
mixin _$FileText {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  String get path;
  String get name;
  @JsonKey(unknownEnumValue: FileCategory.unknown)
  FileCategory get category;
  String get mime;

  /// The whole file's bytes.
  int get size;
  @TimestampConverter()
  DateTime get mtime;
  String get text;

  /// The file is longer than [text].
  bool get truncated;
  @JsonKey(unknownEnumValue: TextEncoding.unknown)
  TextEncoding get encoding;

  /// Create a copy of FileText
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $FileTextCopyWith<FileText> get copyWith => _$FileTextCopyWithImpl<FileText>(this as FileText, _$identity);

  /// Serializes this FileText to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as FileText;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is FileText &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.path, _this.path) || other.path == _this.path) &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.category, _this.category) || other.category == _this.category) &&
            (identical(other.mime, _this.mime) || other.mime == _this.mime) &&
            (identical(other.size, _this.size) || other.size == _this.size) &&
            (identical(other.mtime, _this.mtime) || other.mtime == _this.mtime) &&
            (identical(other.text, _this.text) || other.text == _this.text) &&
            (identical(other.truncated, _this.truncated) || other.truncated == _this.truncated) &&
            (identical(other.encoding, _this.encoding) || other.encoding == _this.encoding));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as FileText;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.path,
      _this.name,
      _this.category,
      _this.mime,
      _this.size,
      _this.mtime,
      _this.text,
      _this.truncated,
      _this.encoding,
    );
  }

  @override
  String toString() {
    final _this = this as FileText;
    return 'FileText(serverTime: ${_this.serverTime}, seq: ${_this.seq}, path: ${_this.path}, name: ${_this.name}, category: ${_this.category}, mime: ${_this.mime}, size: ${_this.size}, mtime: ${_this.mtime}, text: ${_this.text}, truncated: ${_this.truncated}, encoding: ${_this.encoding})';
  }
}

/// @nodoc
abstract mixin class $FileTextCopyWith<$Res> {
  factory $FileTextCopyWith(FileText value, $Res Function(FileText) _then) = _$FileTextCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String path,
    String name,
    @JsonKey(unknownEnumValue: FileCategory.unknown) FileCategory category,
    String mime,
    int size,
    @TimestampConverter() DateTime mtime,
    String text,
    bool truncated,
    @JsonKey(unknownEnumValue: TextEncoding.unknown) TextEncoding encoding,
  });
}

/// @nodoc
class _$FileTextCopyWithImpl<$Res> implements $FileTextCopyWith<$Res> {
  _$FileTextCopyWithImpl(this._self, this._then);

  final FileText _self;
  final $Res Function(FileText) _then;

  /// Create a copy of FileText
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? path = null,
    Object? name = null,
    Object? category = null,
    Object? mime = null,
    Object? size = null,
    Object? mtime = null,
    Object? text = null,
    Object? truncated = null,
    Object? encoding = null,
  }) {
    return _then(
      FileText(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        category: null == category
            ? _self.category
            : category // ignore: cast_nullable_to_non_nullable
                  as FileCategory,
        mime: null == mime
            ? _self.mime
            : mime // ignore: cast_nullable_to_non_nullable
                  as String,
        size: null == size
            ? _self.size
            : size // ignore: cast_nullable_to_non_nullable
                  as int,
        mtime: null == mtime
            ? _self.mtime
            : mtime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        truncated: null == truncated
            ? _self.truncated
            : truncated // ignore: cast_nullable_to_non_nullable
                  as bool,
        encoding: null == encoding
            ? _self.encoding
            : encoding // ignore: cast_nullable_to_non_nullable
                  as TextEncoding,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [FileText].
extension FileTextPatterns on FileText {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_FileText value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _FileText() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_FileText value) $default) {
    final _that = this;
    switch (_that) {
      case _FileText():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_FileText value)? $default) {
    final _that = this;
    switch (_that) {
      case _FileText() when $default != null:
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
      String path,
      String name,
      @JsonKey(unknownEnumValue: FileCategory.unknown) FileCategory category,
      String mime,
      int size,
      @TimestampConverter() DateTime mtime,
      String text,
      bool truncated,
      @JsonKey(unknownEnumValue: TextEncoding.unknown) TextEncoding encoding,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _FileText() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.path,
          _that.name,
          _that.category,
          _that.mime,
          _that.size,
          _that.mtime,
          _that.text,
          _that.truncated,
          _that.encoding,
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
      String path,
      String name,
      @JsonKey(unknownEnumValue: FileCategory.unknown) FileCategory category,
      String mime,
      int size,
      @TimestampConverter() DateTime mtime,
      String text,
      bool truncated,
      @JsonKey(unknownEnumValue: TextEncoding.unknown) TextEncoding encoding,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _FileText():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.path,
          _that.name,
          _that.category,
          _that.mime,
          _that.size,
          _that.mtime,
          _that.text,
          _that.truncated,
          _that.encoding,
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
      String path,
      String name,
      @JsonKey(unknownEnumValue: FileCategory.unknown) FileCategory category,
      String mime,
      int size,
      @TimestampConverter() DateTime mtime,
      String text,
      bool truncated,
      @JsonKey(unknownEnumValue: TextEncoding.unknown) TextEncoding encoding,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _FileText() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.path,
          _that.name,
          _that.category,
          _that.mime,
          _that.size,
          _that.mtime,
          _that.text,
          _that.truncated,
          _that.encoding,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _FileText implements FileText {
  const _FileText({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.path,
    required this.name,
    @JsonKey(unknownEnumValue: FileCategory.unknown) required this.category,
    required this.mime,
    required this.size,
    @TimestampConverter() required this.mtime,
    required this.text,
    required this.truncated,
    @JsonKey(unknownEnumValue: TextEncoding.unknown) required this.encoding,
  });
  factory _FileText.fromJson(Map<String, dynamic> json) => _$FileTextFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final String path;
  @override
  final String name;
  @override
  @JsonKey(unknownEnumValue: FileCategory.unknown)
  final FileCategory category;
  @override
  final String mime;

  /// The whole file's bytes.
  @override
  final int size;
  @override
  @TimestampConverter()
  final DateTime mtime;
  @override
  final String text;

  /// The file is longer than [text].
  @override
  final bool truncated;
  @override
  @JsonKey(unknownEnumValue: TextEncoding.unknown)
  final TextEncoding encoding;

  /// Create a copy of FileText
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$FileTextCopyWith<_FileText> get copyWith => __$FileTextCopyWithImpl<_FileText>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$FileTextToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _FileText &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.path, path) || other.path == path) &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.category, category) || other.category == category) &&
            (identical(other.mime, mime) || other.mime == mime) &&
            (identical(other.size, size) || other.size == size) &&
            (identical(other.mtime, mtime) || other.mtime == mtime) &&
            (identical(other.text, text) || other.text == text) &&
            (identical(other.truncated, truncated) || other.truncated == truncated) &&
            (identical(other.encoding, encoding) || other.encoding == encoding));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      serverTime,
      seq,
      path,
      name,
      category,
      mime,
      size,
      mtime,
      text,
      truncated,
      encoding,
    );
  }

  @override
  String toString() {
    return 'FileText(serverTime: $serverTime, seq: $seq, path: $path, name: $name, category: $category, mime: $mime, size: $size, mtime: $mtime, text: $text, truncated: $truncated, encoding: $encoding)';
  }
}

/// @nodoc
abstract mixin class _$FileTextCopyWith<$Res> implements $FileTextCopyWith<$Res> {
  factory _$FileTextCopyWith(_FileText value, $Res Function(_FileText) _then) = __$FileTextCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String path,
    String name,
    @JsonKey(unknownEnumValue: FileCategory.unknown) FileCategory category,
    String mime,
    int size,
    @TimestampConverter() DateTime mtime,
    String text,
    bool truncated,
    @JsonKey(unknownEnumValue: TextEncoding.unknown) TextEncoding encoding,
  });
}

/// @nodoc
class __$FileTextCopyWithImpl<$Res> implements _$FileTextCopyWith<$Res> {
  __$FileTextCopyWithImpl(this._self, this._then);

  final _FileText _self;
  final $Res Function(_FileText) _then;

  /// Create a copy of FileText
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? path = null,
    Object? name = null,
    Object? category = null,
    Object? mime = null,
    Object? size = null,
    Object? mtime = null,
    Object? text = null,
    Object? truncated = null,
    Object? encoding = null,
  }) {
    return _then(
      _FileText(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        category: null == category
            ? _self.category
            : category // ignore: cast_nullable_to_non_nullable
                  as FileCategory,
        mime: null == mime
            ? _self.mime
            : mime // ignore: cast_nullable_to_non_nullable
                  as String,
        size: null == size
            ? _self.size
            : size // ignore: cast_nullable_to_non_nullable
                  as int,
        mtime: null == mtime
            ? _self.mtime
            : mtime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        truncated: null == truncated
            ? _self.truncated
            : truncated // ignore: cast_nullable_to_non_nullable
                  as bool,
        encoding: null == encoding
            ? _self.encoding
            : encoding // ignore: cast_nullable_to_non_nullable
                  as TextEncoding,
      ),
    );
  }
}
