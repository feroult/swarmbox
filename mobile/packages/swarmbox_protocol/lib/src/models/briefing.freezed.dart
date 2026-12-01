// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'briefing.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Briefing {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  String get headline;
  List<BriefingItem> get needsYou;
  List<BriefingItem> get completed;
  List<BriefingItem> get working;
  List<BriefingWorktree> get worktreesReady;
  @NullableSeqConverter()
  Seq? get sinceSeq;

  /// Create a copy of Briefing
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $BriefingCopyWith<Briefing> get copyWith => _$BriefingCopyWithImpl<Briefing>(this as Briefing, _$identity);

  /// Serializes this Briefing to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as Briefing;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is Briefing &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.headline, _this.headline) || other.headline == _this.headline) &&
            const DeepCollectionEquality().equals(other.needsYou, _this.needsYou) &&
            const DeepCollectionEquality().equals(other.completed, _this.completed) &&
            const DeepCollectionEquality().equals(other.working, _this.working) &&
            const DeepCollectionEquality().equals(other.worktreesReady, _this.worktreesReady) &&
            (identical(other.sinceSeq, _this.sinceSeq) || other.sinceSeq == _this.sinceSeq));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as Briefing;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.headline,
      const DeepCollectionEquality().hash(_this.needsYou),
      const DeepCollectionEquality().hash(_this.completed),
      const DeepCollectionEquality().hash(_this.working),
      const DeepCollectionEquality().hash(_this.worktreesReady),
      _this.sinceSeq,
    );
  }

  @override
  String toString() {
    final _this = this as Briefing;
    return 'Briefing(serverTime: ${_this.serverTime}, seq: ${_this.seq}, headline: ${_this.headline}, needsYou: ${_this.needsYou}, completed: ${_this.completed}, working: ${_this.working}, worktreesReady: ${_this.worktreesReady}, sinceSeq: ${_this.sinceSeq})';
  }
}

/// @nodoc
abstract mixin class $BriefingCopyWith<$Res> {
  factory $BriefingCopyWith(Briefing value, $Res Function(Briefing) _then) = _$BriefingCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String headline,
    List<BriefingItem> needsYou,
    List<BriefingItem> completed,
    List<BriefingItem> working,
    List<BriefingWorktree> worktreesReady,
    @NullableSeqConverter() Seq? sinceSeq,
  });
}

/// @nodoc
class _$BriefingCopyWithImpl<$Res> implements $BriefingCopyWith<$Res> {
  _$BriefingCopyWithImpl(this._self, this._then);

  final Briefing _self;
  final $Res Function(Briefing) _then;

  /// Create a copy of Briefing
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? headline = null,
    Object? needsYou = null,
    Object? completed = null,
    Object? working = null,
    Object? worktreesReady = null,
    Object? sinceSeq = freezed,
  }) {
    return _then(
      Briefing(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        headline: null == headline
            ? _self.headline
            : headline // ignore: cast_nullable_to_non_nullable
                  as String,
        needsYou: null == needsYou
            ? _self.needsYou
            : needsYou // ignore: cast_nullable_to_non_nullable
                  as List<BriefingItem>,
        completed: null == completed
            ? _self.completed
            : completed // ignore: cast_nullable_to_non_nullable
                  as List<BriefingItem>,
        working: null == working
            ? _self.working
            : working // ignore: cast_nullable_to_non_nullable
                  as List<BriefingItem>,
        worktreesReady: null == worktreesReady
            ? _self.worktreesReady
            : worktreesReady // ignore: cast_nullable_to_non_nullable
                  as List<BriefingWorktree>,
        sinceSeq: freezed == sinceSeq
            ? _self.sinceSeq
            : sinceSeq // ignore: cast_nullable_to_non_nullable
                  as Seq?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [Briefing].
extension BriefingPatterns on Briefing {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_Briefing value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _Briefing() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_Briefing value) $default) {
    final _that = this;
    switch (_that) {
      case _Briefing():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_Briefing value)? $default) {
    final _that = this;
    switch (_that) {
      case _Briefing() when $default != null:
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
      String headline,
      List<BriefingItem> needsYou,
      List<BriefingItem> completed,
      List<BriefingItem> working,
      List<BriefingWorktree> worktreesReady,
      @NullableSeqConverter() Seq? sinceSeq,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Briefing() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.headline,
          _that.needsYou,
          _that.completed,
          _that.working,
          _that.worktreesReady,
          _that.sinceSeq,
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
      String headline,
      List<BriefingItem> needsYou,
      List<BriefingItem> completed,
      List<BriefingItem> working,
      List<BriefingWorktree> worktreesReady,
      @NullableSeqConverter() Seq? sinceSeq,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Briefing():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.headline,
          _that.needsYou,
          _that.completed,
          _that.working,
          _that.worktreesReady,
          _that.sinceSeq,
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
      String headline,
      List<BriefingItem> needsYou,
      List<BriefingItem> completed,
      List<BriefingItem> working,
      List<BriefingWorktree> worktreesReady,
      @NullableSeqConverter() Seq? sinceSeq,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Briefing() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.headline,
          _that.needsYou,
          _that.completed,
          _that.working,
          _that.worktreesReady,
          _that.sinceSeq,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _Briefing implements Briefing {
  const _Briefing({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.headline,
    List<BriefingItem> needsYou = const <BriefingItem>[],
    List<BriefingItem> completed = const <BriefingItem>[],
    List<BriefingItem> working = const <BriefingItem>[],
    List<BriefingWorktree> worktreesReady = const <BriefingWorktree>[],
    @NullableSeqConverter() this.sinceSeq,
  }) : _needsYou = needsYou,
       _completed = completed,
       _working = working,
       _worktreesReady = worktreesReady;
  factory _Briefing.fromJson(Map<String, dynamic> json) => _$BriefingFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final String headline;
  final List<BriefingItem> _needsYou;
  @override
  @JsonKey()
  List<BriefingItem> get needsYou {
    if (_needsYou is EqualUnmodifiableListView) return _needsYou;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_needsYou);
  }

  final List<BriefingItem> _completed;
  @override
  @JsonKey()
  List<BriefingItem> get completed {
    if (_completed is EqualUnmodifiableListView) return _completed;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_completed);
  }

  final List<BriefingItem> _working;
  @override
  @JsonKey()
  List<BriefingItem> get working {
    if (_working is EqualUnmodifiableListView) return _working;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_working);
  }

  final List<BriefingWorktree> _worktreesReady;
  @override
  @JsonKey()
  List<BriefingWorktree> get worktreesReady {
    if (_worktreesReady is EqualUnmodifiableListView) return _worktreesReady;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_worktreesReady);
  }

  @override
  @NullableSeqConverter()
  final Seq? sinceSeq;

  /// Create a copy of Briefing
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$BriefingCopyWith<_Briefing> get copyWith => __$BriefingCopyWithImpl<_Briefing>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$BriefingToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Briefing &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.headline, headline) || other.headline == headline) &&
            const DeepCollectionEquality().equals(other.needsYou, _needsYou) &&
            const DeepCollectionEquality().equals(other.completed, _completed) &&
            const DeepCollectionEquality().equals(other.working, _working) &&
            const DeepCollectionEquality().equals(other.worktreesReady, _worktreesReady) &&
            (identical(other.sinceSeq, sinceSeq) || other.sinceSeq == sinceSeq));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      serverTime,
      seq,
      headline,
      const DeepCollectionEquality().hash(_needsYou),
      const DeepCollectionEquality().hash(_completed),
      const DeepCollectionEquality().hash(_working),
      const DeepCollectionEquality().hash(_worktreesReady),
      sinceSeq,
    );
  }

  @override
  String toString() {
    return 'Briefing(serverTime: $serverTime, seq: $seq, headline: $headline, needsYou: $needsYou, completed: $completed, working: $working, worktreesReady: $worktreesReady, sinceSeq: $sinceSeq)';
  }
}

/// @nodoc
abstract mixin class _$BriefingCopyWith<$Res> implements $BriefingCopyWith<$Res> {
  factory _$BriefingCopyWith(_Briefing value, $Res Function(_Briefing) _then) = __$BriefingCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String headline,
    List<BriefingItem> needsYou,
    List<BriefingItem> completed,
    List<BriefingItem> working,
    List<BriefingWorktree> worktreesReady,
    @NullableSeqConverter() Seq? sinceSeq,
  });
}

/// @nodoc
class __$BriefingCopyWithImpl<$Res> implements _$BriefingCopyWith<$Res> {
  __$BriefingCopyWithImpl(this._self, this._then);

  final _Briefing _self;
  final $Res Function(_Briefing) _then;

  /// Create a copy of Briefing
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? headline = null,
    Object? needsYou = null,
    Object? completed = null,
    Object? working = null,
    Object? worktreesReady = null,
    Object? sinceSeq = freezed,
  }) {
    return _then(
      _Briefing(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        headline: null == headline
            ? _self.headline
            : headline // ignore: cast_nullable_to_non_nullable
                  as String,
        needsYou: null == needsYou
            ? _self._needsYou
            : needsYou // ignore: cast_nullable_to_non_nullable
                  as List<BriefingItem>,
        completed: null == completed
            ? _self._completed
            : completed // ignore: cast_nullable_to_non_nullable
                  as List<BriefingItem>,
        working: null == working
            ? _self._working
            : working // ignore: cast_nullable_to_non_nullable
                  as List<BriefingItem>,
        worktreesReady: null == worktreesReady
            ? _self._worktreesReady
            : worktreesReady // ignore: cast_nullable_to_non_nullable
                  as List<BriefingWorktree>,
        sinceSeq: freezed == sinceSeq
            ? _self.sinceSeq
            : sinceSeq // ignore: cast_nullable_to_non_nullable
                  as Seq?,
      ),
    );
  }
}

/// @nodoc
mixin _$BriefingItem {
  @JsonKey(unknownEnumValue: BriefingItemKind.unknown)
  BriefingItemKind get kind;
  String get id;
  String get title;
  String? get detail;
  String? get agentId;
  @NullableTimestampConverter()
  DateTime? get at;

  /// Create a copy of BriefingItem
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $BriefingItemCopyWith<BriefingItem> get copyWith =>
      _$BriefingItemCopyWithImpl<BriefingItem>(this as BriefingItem, _$identity);

  /// Serializes this BriefingItem to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as BriefingItem;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is BriefingItem &&
            (identical(other.kind, _this.kind) || other.kind == _this.kind) &&
            (identical(other.id, _this.id) || other.id == _this.id) &&
            (identical(other.title, _this.title) || other.title == _this.title) &&
            (identical(other.detail, _this.detail) || other.detail == _this.detail) &&
            (identical(other.agentId, _this.agentId) || other.agentId == _this.agentId) &&
            (identical(other.at, _this.at) || other.at == _this.at));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as BriefingItem;
    return Object.hash(runtimeType, _this.kind, _this.id, _this.title, _this.detail, _this.agentId, _this.at);
  }

  @override
  String toString() {
    final _this = this as BriefingItem;
    return 'BriefingItem(kind: ${_this.kind}, id: ${_this.id}, title: ${_this.title}, detail: ${_this.detail}, agentId: ${_this.agentId}, at: ${_this.at})';
  }
}

/// @nodoc
abstract mixin class $BriefingItemCopyWith<$Res> {
  factory $BriefingItemCopyWith(BriefingItem value, $Res Function(BriefingItem) _then) = _$BriefingItemCopyWithImpl;
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: BriefingItemKind.unknown) BriefingItemKind kind,
    String id,
    String title,
    String? detail,
    String? agentId,
    @NullableTimestampConverter() DateTime? at,
  });
}

/// @nodoc
class _$BriefingItemCopyWithImpl<$Res> implements $BriefingItemCopyWith<$Res> {
  _$BriefingItemCopyWithImpl(this._self, this._then);

  final BriefingItem _self;
  final $Res Function(BriefingItem) _then;

  /// Create a copy of BriefingItem
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? kind = null,
    Object? id = null,
    Object? title = null,
    Object? detail = freezed,
    Object? agentId = freezed,
    Object? at = freezed,
  }) {
    return _then(
      BriefingItem(
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as BriefingItemKind,
        id: null == id
            ? _self.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
        detail: freezed == detail
            ? _self.detail
            : detail // ignore: cast_nullable_to_non_nullable
                  as String?,
        agentId: freezed == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String?,
        at: freezed == at
            ? _self.at
            : at // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [BriefingItem].
extension BriefingItemPatterns on BriefingItem {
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
    TResult Function(_BriefingItem value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _BriefingItem() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_BriefingItem value) $default) {
    final _that = this;
    switch (_that) {
      case _BriefingItem():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_BriefingItem value)? $default) {
    final _that = this;
    switch (_that) {
      case _BriefingItem() when $default != null:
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
      @JsonKey(unknownEnumValue: BriefingItemKind.unknown) BriefingItemKind kind,
      String id,
      String title,
      String? detail,
      String? agentId,
      @NullableTimestampConverter() DateTime? at,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _BriefingItem() when $default != null:
        return $default(_that.kind, _that.id, _that.title, _that.detail, _that.agentId, _that.at);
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
      @JsonKey(unknownEnumValue: BriefingItemKind.unknown) BriefingItemKind kind,
      String id,
      String title,
      String? detail,
      String? agentId,
      @NullableTimestampConverter() DateTime? at,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BriefingItem():
        return $default(_that.kind, _that.id, _that.title, _that.detail, _that.agentId, _that.at);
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
      @JsonKey(unknownEnumValue: BriefingItemKind.unknown) BriefingItemKind kind,
      String id,
      String title,
      String? detail,
      String? agentId,
      @NullableTimestampConverter() DateTime? at,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BriefingItem() when $default != null:
        return $default(_that.kind, _that.id, _that.title, _that.detail, _that.agentId, _that.at);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _BriefingItem implements BriefingItem {
  const _BriefingItem({
    @JsonKey(unknownEnumValue: BriefingItemKind.unknown) required this.kind,
    required this.id,
    required this.title,
    this.detail,
    this.agentId,
    @NullableTimestampConverter() this.at,
  });
  factory _BriefingItem.fromJson(Map<String, dynamic> json) => _$BriefingItemFromJson(json);

  @override
  @JsonKey(unknownEnumValue: BriefingItemKind.unknown)
  final BriefingItemKind kind;
  @override
  final String id;
  @override
  final String title;
  @override
  final String? detail;
  @override
  final String? agentId;
  @override
  @NullableTimestampConverter()
  final DateTime? at;

  /// Create a copy of BriefingItem
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$BriefingItemCopyWith<_BriefingItem> get copyWith => __$BriefingItemCopyWithImpl<_BriefingItem>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$BriefingItemToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _BriefingItem &&
            (identical(other.kind, kind) || other.kind == kind) &&
            (identical(other.id, id) || other.id == id) &&
            (identical(other.title, title) || other.title == title) &&
            (identical(other.detail, detail) || other.detail == detail) &&
            (identical(other.agentId, agentId) || other.agentId == agentId) &&
            (identical(other.at, at) || other.at == at));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, kind, id, title, detail, agentId, at);
  }

  @override
  String toString() {
    return 'BriefingItem(kind: $kind, id: $id, title: $title, detail: $detail, agentId: $agentId, at: $at)';
  }
}

/// @nodoc
abstract mixin class _$BriefingItemCopyWith<$Res> implements $BriefingItemCopyWith<$Res> {
  factory _$BriefingItemCopyWith(_BriefingItem value, $Res Function(_BriefingItem) _then) = __$BriefingItemCopyWithImpl;
  @override
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: BriefingItemKind.unknown) BriefingItemKind kind,
    String id,
    String title,
    String? detail,
    String? agentId,
    @NullableTimestampConverter() DateTime? at,
  });
}

/// @nodoc
class __$BriefingItemCopyWithImpl<$Res> implements _$BriefingItemCopyWith<$Res> {
  __$BriefingItemCopyWithImpl(this._self, this._then);

  final _BriefingItem _self;
  final $Res Function(_BriefingItem) _then;

  /// Create a copy of BriefingItem
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? kind = null,
    Object? id = null,
    Object? title = null,
    Object? detail = freezed,
    Object? agentId = freezed,
    Object? at = freezed,
  }) {
    return _then(
      _BriefingItem(
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as BriefingItemKind,
        id: null == id
            ? _self.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
        detail: freezed == detail
            ? _self.detail
            : detail // ignore: cast_nullable_to_non_nullable
                  as String?,
        agentId: freezed == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String?,
        at: freezed == at
            ? _self.at
            : at // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
      ),
    );
  }
}

/// @nodoc
mixin _$BriefingWorktree {
  String get worktreeId;
  String get folderId;
  String get branch;
  String get base;
  int get ahead;
  bool get canMerge;
  int get conflicts;

  /// Create a copy of BriefingWorktree
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $BriefingWorktreeCopyWith<BriefingWorktree> get copyWith =>
      _$BriefingWorktreeCopyWithImpl<BriefingWorktree>(this as BriefingWorktree, _$identity);

  /// Serializes this BriefingWorktree to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as BriefingWorktree;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is BriefingWorktree &&
            (identical(other.worktreeId, _this.worktreeId) || other.worktreeId == _this.worktreeId) &&
            (identical(other.folderId, _this.folderId) || other.folderId == _this.folderId) &&
            (identical(other.branch, _this.branch) || other.branch == _this.branch) &&
            (identical(other.base, _this.base) || other.base == _this.base) &&
            (identical(other.ahead, _this.ahead) || other.ahead == _this.ahead) &&
            (identical(other.canMerge, _this.canMerge) || other.canMerge == _this.canMerge) &&
            (identical(other.conflicts, _this.conflicts) || other.conflicts == _this.conflicts));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as BriefingWorktree;
    return Object.hash(
      runtimeType,
      _this.worktreeId,
      _this.folderId,
      _this.branch,
      _this.base,
      _this.ahead,
      _this.canMerge,
      _this.conflicts,
    );
  }

  @override
  String toString() {
    final _this = this as BriefingWorktree;
    return 'BriefingWorktree(worktreeId: ${_this.worktreeId}, folderId: ${_this.folderId}, branch: ${_this.branch}, base: ${_this.base}, ahead: ${_this.ahead}, canMerge: ${_this.canMerge}, conflicts: ${_this.conflicts})';
  }
}

/// @nodoc
abstract mixin class $BriefingWorktreeCopyWith<$Res> {
  factory $BriefingWorktreeCopyWith(BriefingWorktree value, $Res Function(BriefingWorktree) _then) =
      _$BriefingWorktreeCopyWithImpl;
  @useResult
  $Res call({String worktreeId, String folderId, String branch, String base, int ahead, bool canMerge, int conflicts});
}

/// @nodoc
class _$BriefingWorktreeCopyWithImpl<$Res> implements $BriefingWorktreeCopyWith<$Res> {
  _$BriefingWorktreeCopyWithImpl(this._self, this._then);

  final BriefingWorktree _self;
  final $Res Function(BriefingWorktree) _then;

  /// Create a copy of BriefingWorktree
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? worktreeId = null,
    Object? folderId = null,
    Object? branch = null,
    Object? base = null,
    Object? ahead = null,
    Object? canMerge = null,
    Object? conflicts = null,
  }) {
    return _then(
      BriefingWorktree(
        worktreeId: null == worktreeId
            ? _self.worktreeId
            : worktreeId // ignore: cast_nullable_to_non_nullable
                  as String,
        folderId: null == folderId
            ? _self.folderId
            : folderId // ignore: cast_nullable_to_non_nullable
                  as String,
        branch: null == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String,
        base: null == base
            ? _self.base
            : base // ignore: cast_nullable_to_non_nullable
                  as String,
        ahead: null == ahead
            ? _self.ahead
            : ahead // ignore: cast_nullable_to_non_nullable
                  as int,
        canMerge: null == canMerge
            ? _self.canMerge
            : canMerge // ignore: cast_nullable_to_non_nullable
                  as bool,
        conflicts: null == conflicts
            ? _self.conflicts
            : conflicts // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [BriefingWorktree].
extension BriefingWorktreePatterns on BriefingWorktree {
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
    TResult Function(_BriefingWorktree value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _BriefingWorktree() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_BriefingWorktree value) $default) {
    final _that = this;
    switch (_that) {
      case _BriefingWorktree():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_BriefingWorktree value)? $default) {
    final _that = this;
    switch (_that) {
      case _BriefingWorktree() when $default != null:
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
      String worktreeId,
      String folderId,
      String branch,
      String base,
      int ahead,
      bool canMerge,
      int conflicts,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _BriefingWorktree() when $default != null:
        return $default(
          _that.worktreeId,
          _that.folderId,
          _that.branch,
          _that.base,
          _that.ahead,
          _that.canMerge,
          _that.conflicts,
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
      String worktreeId,
      String folderId,
      String branch,
      String base,
      int ahead,
      bool canMerge,
      int conflicts,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BriefingWorktree():
        return $default(
          _that.worktreeId,
          _that.folderId,
          _that.branch,
          _that.base,
          _that.ahead,
          _that.canMerge,
          _that.conflicts,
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
      String worktreeId,
      String folderId,
      String branch,
      String base,
      int ahead,
      bool canMerge,
      int conflicts,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BriefingWorktree() when $default != null:
        return $default(
          _that.worktreeId,
          _that.folderId,
          _that.branch,
          _that.base,
          _that.ahead,
          _that.canMerge,
          _that.conflicts,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _BriefingWorktree implements BriefingWorktree {
  const _BriefingWorktree({
    required this.worktreeId,
    required this.folderId,
    required this.branch,
    required this.base,
    required this.ahead,
    required this.canMerge,
    required this.conflicts,
  });
  factory _BriefingWorktree.fromJson(Map<String, dynamic> json) => _$BriefingWorktreeFromJson(json);

  @override
  final String worktreeId;
  @override
  final String folderId;
  @override
  final String branch;
  @override
  final String base;
  @override
  final int ahead;
  @override
  final bool canMerge;
  @override
  final int conflicts;

  /// Create a copy of BriefingWorktree
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$BriefingWorktreeCopyWith<_BriefingWorktree> get copyWith =>
      __$BriefingWorktreeCopyWithImpl<_BriefingWorktree>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$BriefingWorktreeToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _BriefingWorktree &&
            (identical(other.worktreeId, worktreeId) || other.worktreeId == worktreeId) &&
            (identical(other.folderId, folderId) || other.folderId == folderId) &&
            (identical(other.branch, branch) || other.branch == branch) &&
            (identical(other.base, base) || other.base == base) &&
            (identical(other.ahead, ahead) || other.ahead == ahead) &&
            (identical(other.canMerge, canMerge) || other.canMerge == canMerge) &&
            (identical(other.conflicts, conflicts) || other.conflicts == conflicts));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, worktreeId, folderId, branch, base, ahead, canMerge, conflicts);
  }

  @override
  String toString() {
    return 'BriefingWorktree(worktreeId: $worktreeId, folderId: $folderId, branch: $branch, base: $base, ahead: $ahead, canMerge: $canMerge, conflicts: $conflicts)';
  }
}

/// @nodoc
abstract mixin class _$BriefingWorktreeCopyWith<$Res> implements $BriefingWorktreeCopyWith<$Res> {
  factory _$BriefingWorktreeCopyWith(_BriefingWorktree value, $Res Function(_BriefingWorktree) _then) =
      __$BriefingWorktreeCopyWithImpl;
  @override
  @useResult
  $Res call({String worktreeId, String folderId, String branch, String base, int ahead, bool canMerge, int conflicts});
}

/// @nodoc
class __$BriefingWorktreeCopyWithImpl<$Res> implements _$BriefingWorktreeCopyWith<$Res> {
  __$BriefingWorktreeCopyWithImpl(this._self, this._then);

  final _BriefingWorktree _self;
  final $Res Function(_BriefingWorktree) _then;

  /// Create a copy of BriefingWorktree
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? worktreeId = null,
    Object? folderId = null,
    Object? branch = null,
    Object? base = null,
    Object? ahead = null,
    Object? canMerge = null,
    Object? conflicts = null,
  }) {
    return _then(
      _BriefingWorktree(
        worktreeId: null == worktreeId
            ? _self.worktreeId
            : worktreeId // ignore: cast_nullable_to_non_nullable
                  as String,
        folderId: null == folderId
            ? _self.folderId
            : folderId // ignore: cast_nullable_to_non_nullable
                  as String,
        branch: null == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String,
        base: null == base
            ? _self.base
            : base // ignore: cast_nullable_to_non_nullable
                  as String,
        ahead: null == ahead
            ? _self.ahead
            : ahead // ignore: cast_nullable_to_non_nullable
                  as int,
        canMerge: null == canMerge
            ? _self.canMerge
            : canMerge // ignore: cast_nullable_to_non_nullable
                  as bool,
        conflicts: null == conflicts
            ? _self.conflicts
            : conflicts // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}
