// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'admin.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$SysopEventList {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  List<SysopEventItem> get events;
  bool get truncated;

  /// Create a copy of SysopEventList
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $SysopEventListCopyWith<SysopEventList> get copyWith =>
      _$SysopEventListCopyWithImpl<SysopEventList>(this as SysopEventList, _$identity);

  /// Serializes this SysopEventList to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as SysopEventList;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is SysopEventList &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            const DeepCollectionEquality().equals(other.events, _this.events) &&
            (identical(other.truncated, _this.truncated) || other.truncated == _this.truncated));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as SysopEventList;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      const DeepCollectionEquality().hash(_this.events),
      _this.truncated,
    );
  }

  @override
  String toString() {
    final _this = this as SysopEventList;
    return 'SysopEventList(serverTime: ${_this.serverTime}, seq: ${_this.seq}, events: ${_this.events}, truncated: ${_this.truncated})';
  }
}

/// @nodoc
abstract mixin class $SysopEventListCopyWith<$Res> {
  factory $SysopEventListCopyWith(SysopEventList value, $Res Function(SysopEventList) _then) =
      _$SysopEventListCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    List<SysopEventItem> events,
    bool truncated,
  });
}

/// @nodoc
class _$SysopEventListCopyWithImpl<$Res> implements $SysopEventListCopyWith<$Res> {
  _$SysopEventListCopyWithImpl(this._self, this._then);

  final SysopEventList _self;
  final $Res Function(SysopEventList) _then;

  /// Create a copy of SysopEventList
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? serverTime = null, Object? seq = null, Object? events = null, Object? truncated = null}) {
    return _then(
      SysopEventList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        events: null == events
            ? _self.events
            : events // ignore: cast_nullable_to_non_nullable
                  as List<SysopEventItem>,
        truncated: null == truncated
            ? _self.truncated
            : truncated // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [SysopEventList].
extension SysopEventListPatterns on SysopEventList {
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
    TResult Function(_SysopEventList value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SysopEventList() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_SysopEventList value) $default) {
    final _that = this;
    switch (_that) {
      case _SysopEventList():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_SysopEventList value)? $default) {
    final _that = this;
    switch (_that) {
      case _SysopEventList() when $default != null:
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
      List<SysopEventItem> events,
      bool truncated,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SysopEventList() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.events, _that.truncated);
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
      List<SysopEventItem> events,
      bool truncated,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SysopEventList():
        return $default(_that.serverTime, _that.seq, _that.events, _that.truncated);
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
      List<SysopEventItem> events,
      bool truncated,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SysopEventList() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.events, _that.truncated);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _SysopEventList implements SysopEventList {
  const _SysopEventList({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    List<SysopEventItem> events = const <SysopEventItem>[],
    required this.truncated,
  }) : _events = events;
  factory _SysopEventList.fromJson(Map<String, dynamic> json) => _$SysopEventListFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  final List<SysopEventItem> _events;
  @override
  @JsonKey()
  List<SysopEventItem> get events {
    if (_events is EqualUnmodifiableListView) return _events;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_events);
  }

  @override
  final bool truncated;

  /// Create a copy of SysopEventList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$SysopEventListCopyWith<_SysopEventList> get copyWith =>
      __$SysopEventListCopyWithImpl<_SysopEventList>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$SysopEventListToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _SysopEventList &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            const DeepCollectionEquality().equals(other.events, _events) &&
            (identical(other.truncated, truncated) || other.truncated == truncated));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, const DeepCollectionEquality().hash(_events), truncated);
  }

  @override
  String toString() {
    return 'SysopEventList(serverTime: $serverTime, seq: $seq, events: $events, truncated: $truncated)';
  }
}

/// @nodoc
abstract mixin class _$SysopEventListCopyWith<$Res> implements $SysopEventListCopyWith<$Res> {
  factory _$SysopEventListCopyWith(_SysopEventList value, $Res Function(_SysopEventList) _then) =
      __$SysopEventListCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    List<SysopEventItem> events,
    bool truncated,
  });
}

/// @nodoc
class __$SysopEventListCopyWithImpl<$Res> implements _$SysopEventListCopyWith<$Res> {
  __$SysopEventListCopyWithImpl(this._self, this._then);

  final _SysopEventList _self;
  final $Res Function(_SysopEventList) _then;

  /// Create a copy of SysopEventList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? serverTime = null, Object? seq = null, Object? events = null, Object? truncated = null}) {
    return _then(
      _SysopEventList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        events: null == events
            ? _self._events
            : events // ignore: cast_nullable_to_non_nullable
                  as List<SysopEventItem>,
        truncated: null == truncated
            ? _self.truncated
            : truncated // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// @nodoc
mixin _$SysopEventItem {
  String get id;
  @JsonKey(unknownEnumValue: SysopEventKind.unknown)
  SysopEventKind get kind;
  @TimestampConverter()
  DateTime get ts;
  String get text;
  String? get agentId;
  String? get repo;
  String? get phase;
  @JsonKey(unknownEnumValue: NotifyLevel.unknown)
  NotifyLevel? get level;
  String? get automationId;
  String? get error;
  int? get tookMs;

  /// Create a copy of SysopEventItem
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $SysopEventItemCopyWith<SysopEventItem> get copyWith =>
      _$SysopEventItemCopyWithImpl<SysopEventItem>(this as SysopEventItem, _$identity);

  /// Serializes this SysopEventItem to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as SysopEventItem;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is SysopEventItem &&
            (identical(other.id, _this.id) || other.id == _this.id) &&
            (identical(other.kind, _this.kind) || other.kind == _this.kind) &&
            (identical(other.ts, _this.ts) || other.ts == _this.ts) &&
            (identical(other.text, _this.text) || other.text == _this.text) &&
            (identical(other.agentId, _this.agentId) || other.agentId == _this.agentId) &&
            (identical(other.repo, _this.repo) || other.repo == _this.repo) &&
            (identical(other.phase, _this.phase) || other.phase == _this.phase) &&
            (identical(other.level, _this.level) || other.level == _this.level) &&
            (identical(other.automationId, _this.automationId) || other.automationId == _this.automationId) &&
            (identical(other.error, _this.error) || other.error == _this.error) &&
            (identical(other.tookMs, _this.tookMs) || other.tookMs == _this.tookMs));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as SysopEventItem;
    return Object.hash(
      runtimeType,
      _this.id,
      _this.kind,
      _this.ts,
      _this.text,
      _this.agentId,
      _this.repo,
      _this.phase,
      _this.level,
      _this.automationId,
      _this.error,
      _this.tookMs,
    );
  }

  @override
  String toString() {
    final _this = this as SysopEventItem;
    return 'SysopEventItem(id: ${_this.id}, kind: ${_this.kind}, ts: ${_this.ts}, text: ${_this.text}, agentId: ${_this.agentId}, repo: ${_this.repo}, phase: ${_this.phase}, level: ${_this.level}, automationId: ${_this.automationId}, error: ${_this.error}, tookMs: ${_this.tookMs})';
  }
}

/// @nodoc
abstract mixin class $SysopEventItemCopyWith<$Res> {
  factory $SysopEventItemCopyWith(SysopEventItem value, $Res Function(SysopEventItem) _then) =
      _$SysopEventItemCopyWithImpl;
  @useResult
  $Res call({
    String id,
    @JsonKey(unknownEnumValue: SysopEventKind.unknown) SysopEventKind kind,
    @TimestampConverter() DateTime ts,
    String text,
    String? agentId,
    String? repo,
    String? phase,
    @JsonKey(unknownEnumValue: NotifyLevel.unknown) NotifyLevel? level,
    String? automationId,
    String? error,
    int? tookMs,
  });
}

/// @nodoc
class _$SysopEventItemCopyWithImpl<$Res> implements $SysopEventItemCopyWith<$Res> {
  _$SysopEventItemCopyWithImpl(this._self, this._then);

  final SysopEventItem _self;
  final $Res Function(SysopEventItem) _then;

  /// Create a copy of SysopEventItem
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? id = null,
    Object? kind = null,
    Object? ts = null,
    Object? text = null,
    Object? agentId = freezed,
    Object? repo = freezed,
    Object? phase = freezed,
    Object? level = freezed,
    Object? automationId = freezed,
    Object? error = freezed,
    Object? tookMs = freezed,
  }) {
    return _then(
      SysopEventItem(
        id: null == id
            ? _self.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as SysopEventKind,
        ts: null == ts
            ? _self.ts
            : ts // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        agentId: freezed == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String?,
        repo: freezed == repo
            ? _self.repo
            : repo // ignore: cast_nullable_to_non_nullable
                  as String?,
        phase: freezed == phase
            ? _self.phase
            : phase // ignore: cast_nullable_to_non_nullable
                  as String?,
        level: freezed == level
            ? _self.level
            : level // ignore: cast_nullable_to_non_nullable
                  as NotifyLevel?,
        automationId: freezed == automationId
            ? _self.automationId
            : automationId // ignore: cast_nullable_to_non_nullable
                  as String?,
        error: freezed == error
            ? _self.error
            : error // ignore: cast_nullable_to_non_nullable
                  as String?,
        tookMs: freezed == tookMs
            ? _self.tookMs
            : tookMs // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [SysopEventItem].
extension SysopEventItemPatterns on SysopEventItem {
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
    TResult Function(_SysopEventItem value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SysopEventItem() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_SysopEventItem value) $default) {
    final _that = this;
    switch (_that) {
      case _SysopEventItem():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_SysopEventItem value)? $default) {
    final _that = this;
    switch (_that) {
      case _SysopEventItem() when $default != null:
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
      String id,
      @JsonKey(unknownEnumValue: SysopEventKind.unknown) SysopEventKind kind,
      @TimestampConverter() DateTime ts,
      String text,
      String? agentId,
      String? repo,
      String? phase,
      @JsonKey(unknownEnumValue: NotifyLevel.unknown) NotifyLevel? level,
      String? automationId,
      String? error,
      int? tookMs,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SysopEventItem() when $default != null:
        return $default(
          _that.id,
          _that.kind,
          _that.ts,
          _that.text,
          _that.agentId,
          _that.repo,
          _that.phase,
          _that.level,
          _that.automationId,
          _that.error,
          _that.tookMs,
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
      String id,
      @JsonKey(unknownEnumValue: SysopEventKind.unknown) SysopEventKind kind,
      @TimestampConverter() DateTime ts,
      String text,
      String? agentId,
      String? repo,
      String? phase,
      @JsonKey(unknownEnumValue: NotifyLevel.unknown) NotifyLevel? level,
      String? automationId,
      String? error,
      int? tookMs,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SysopEventItem():
        return $default(
          _that.id,
          _that.kind,
          _that.ts,
          _that.text,
          _that.agentId,
          _that.repo,
          _that.phase,
          _that.level,
          _that.automationId,
          _that.error,
          _that.tookMs,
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
      String id,
      @JsonKey(unknownEnumValue: SysopEventKind.unknown) SysopEventKind kind,
      @TimestampConverter() DateTime ts,
      String text,
      String? agentId,
      String? repo,
      String? phase,
      @JsonKey(unknownEnumValue: NotifyLevel.unknown) NotifyLevel? level,
      String? automationId,
      String? error,
      int? tookMs,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SysopEventItem() when $default != null:
        return $default(
          _that.id,
          _that.kind,
          _that.ts,
          _that.text,
          _that.agentId,
          _that.repo,
          _that.phase,
          _that.level,
          _that.automationId,
          _that.error,
          _that.tookMs,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _SysopEventItem implements SysopEventItem {
  const _SysopEventItem({
    required this.id,
    @JsonKey(unknownEnumValue: SysopEventKind.unknown) required this.kind,
    @TimestampConverter() required this.ts,
    required this.text,
    this.agentId,
    this.repo,
    this.phase,
    @JsonKey(unknownEnumValue: NotifyLevel.unknown) this.level,
    this.automationId,
    this.error,
    this.tookMs,
  });
  factory _SysopEventItem.fromJson(Map<String, dynamic> json) => _$SysopEventItemFromJson(json);

  @override
  final String id;
  @override
  @JsonKey(unknownEnumValue: SysopEventKind.unknown)
  final SysopEventKind kind;
  @override
  @TimestampConverter()
  final DateTime ts;
  @override
  final String text;
  @override
  final String? agentId;
  @override
  final String? repo;
  @override
  final String? phase;
  @override
  @JsonKey(unknownEnumValue: NotifyLevel.unknown)
  final NotifyLevel? level;
  @override
  final String? automationId;
  @override
  final String? error;
  @override
  final int? tookMs;

  /// Create a copy of SysopEventItem
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$SysopEventItemCopyWith<_SysopEventItem> get copyWith =>
      __$SysopEventItemCopyWithImpl<_SysopEventItem>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$SysopEventItemToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _SysopEventItem &&
            (identical(other.id, id) || other.id == id) &&
            (identical(other.kind, kind) || other.kind == kind) &&
            (identical(other.ts, ts) || other.ts == ts) &&
            (identical(other.text, text) || other.text == text) &&
            (identical(other.agentId, agentId) || other.agentId == agentId) &&
            (identical(other.repo, repo) || other.repo == repo) &&
            (identical(other.phase, phase) || other.phase == phase) &&
            (identical(other.level, level) || other.level == level) &&
            (identical(other.automationId, automationId) || other.automationId == automationId) &&
            (identical(other.error, error) || other.error == error) &&
            (identical(other.tookMs, tookMs) || other.tookMs == tookMs));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, id, kind, ts, text, agentId, repo, phase, level, automationId, error, tookMs);
  }

  @override
  String toString() {
    return 'SysopEventItem(id: $id, kind: $kind, ts: $ts, text: $text, agentId: $agentId, repo: $repo, phase: $phase, level: $level, automationId: $automationId, error: $error, tookMs: $tookMs)';
  }
}

/// @nodoc
abstract mixin class _$SysopEventItemCopyWith<$Res> implements $SysopEventItemCopyWith<$Res> {
  factory _$SysopEventItemCopyWith(_SysopEventItem value, $Res Function(_SysopEventItem) _then) =
      __$SysopEventItemCopyWithImpl;
  @override
  @useResult
  $Res call({
    String id,
    @JsonKey(unknownEnumValue: SysopEventKind.unknown) SysopEventKind kind,
    @TimestampConverter() DateTime ts,
    String text,
    String? agentId,
    String? repo,
    String? phase,
    @JsonKey(unknownEnumValue: NotifyLevel.unknown) NotifyLevel? level,
    String? automationId,
    String? error,
    int? tookMs,
  });
}

/// @nodoc
class __$SysopEventItemCopyWithImpl<$Res> implements _$SysopEventItemCopyWith<$Res> {
  __$SysopEventItemCopyWithImpl(this._self, this._then);

  final _SysopEventItem _self;
  final $Res Function(_SysopEventItem) _then;

  /// Create a copy of SysopEventItem
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? id = null,
    Object? kind = null,
    Object? ts = null,
    Object? text = null,
    Object? agentId = freezed,
    Object? repo = freezed,
    Object? phase = freezed,
    Object? level = freezed,
    Object? automationId = freezed,
    Object? error = freezed,
    Object? tookMs = freezed,
  }) {
    return _then(
      _SysopEventItem(
        id: null == id
            ? _self.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as SysopEventKind,
        ts: null == ts
            ? _self.ts
            : ts // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        agentId: freezed == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String?,
        repo: freezed == repo
            ? _self.repo
            : repo // ignore: cast_nullable_to_non_nullable
                  as String?,
        phase: freezed == phase
            ? _self.phase
            : phase // ignore: cast_nullable_to_non_nullable
                  as String?,
        level: freezed == level
            ? _self.level
            : level // ignore: cast_nullable_to_non_nullable
                  as NotifyLevel?,
        automationId: freezed == automationId
            ? _self.automationId
            : automationId // ignore: cast_nullable_to_non_nullable
                  as String?,
        error: freezed == error
            ? _self.error
            : error // ignore: cast_nullable_to_non_nullable
                  as String?,
        tookMs: freezed == tookMs
            ? _self.tookMs
            : tookMs // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}

/// @nodoc
mixin _$AutomationList {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  List<AutomationItem> get automations;

  /// Create a copy of AutomationList
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AutomationListCopyWith<AutomationList> get copyWith =>
      _$AutomationListCopyWithImpl<AutomationList>(this as AutomationList, _$identity);

  /// Serializes this AutomationList to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AutomationList;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AutomationList &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            const DeepCollectionEquality().equals(other.automations, _this.automations));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AutomationList;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      const DeepCollectionEquality().hash(_this.automations),
    );
  }

  @override
  String toString() {
    final _this = this as AutomationList;
    return 'AutomationList(serverTime: ${_this.serverTime}, seq: ${_this.seq}, automations: ${_this.automations})';
  }
}

/// @nodoc
abstract mixin class $AutomationListCopyWith<$Res> {
  factory $AutomationListCopyWith(AutomationList value, $Res Function(AutomationList) _then) =
      _$AutomationListCopyWithImpl;
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<AutomationItem> automations});
}

/// @nodoc
class _$AutomationListCopyWithImpl<$Res> implements $AutomationListCopyWith<$Res> {
  _$AutomationListCopyWithImpl(this._self, this._then);

  final AutomationList _self;
  final $Res Function(AutomationList) _then;

  /// Create a copy of AutomationList
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? serverTime = null, Object? seq = null, Object? automations = null}) {
    return _then(
      AutomationList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        automations: null == automations
            ? _self.automations
            : automations // ignore: cast_nullable_to_non_nullable
                  as List<AutomationItem>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AutomationList].
extension AutomationListPatterns on AutomationList {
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
    TResult Function(_AutomationList value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AutomationList() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AutomationList value) $default) {
    final _that = this;
    switch (_that) {
      case _AutomationList():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AutomationList value)? $default) {
    final _that = this;
    switch (_that) {
      case _AutomationList() when $default != null:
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
      List<AutomationItem> automations,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AutomationList() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.automations);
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
      List<AutomationItem> automations,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AutomationList():
        return $default(_that.serverTime, _that.seq, _that.automations);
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
      List<AutomationItem> automations,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AutomationList() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.automations);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AutomationList implements AutomationList {
  const _AutomationList({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    List<AutomationItem> automations = const <AutomationItem>[],
  }) : _automations = automations;
  factory _AutomationList.fromJson(Map<String, dynamic> json) => _$AutomationListFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  final List<AutomationItem> _automations;
  @override
  @JsonKey()
  List<AutomationItem> get automations {
    if (_automations is EqualUnmodifiableListView) return _automations;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_automations);
  }

  /// Create a copy of AutomationList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AutomationListCopyWith<_AutomationList> get copyWith =>
      __$AutomationListCopyWithImpl<_AutomationList>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AutomationListToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AutomationList &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            const DeepCollectionEquality().equals(other.automations, _automations));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, const DeepCollectionEquality().hash(_automations));
  }

  @override
  String toString() {
    return 'AutomationList(serverTime: $serverTime, seq: $seq, automations: $automations)';
  }
}

/// @nodoc
abstract mixin class _$AutomationListCopyWith<$Res> implements $AutomationListCopyWith<$Res> {
  factory _$AutomationListCopyWith(_AutomationList value, $Res Function(_AutomationList) _then) =
      __$AutomationListCopyWithImpl;
  @override
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<AutomationItem> automations});
}

/// @nodoc
class __$AutomationListCopyWithImpl<$Res> implements _$AutomationListCopyWith<$Res> {
  __$AutomationListCopyWithImpl(this._self, this._then);

  final _AutomationList _self;
  final $Res Function(_AutomationList) _then;

  /// Create a copy of AutomationList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? serverTime = null, Object? seq = null, Object? automations = null}) {
    return _then(
      _AutomationList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        automations: null == automations
            ? _self._automations
            : automations // ignore: cast_nullable_to_non_nullable
                  as List<AutomationItem>,
      ),
    );
  }
}

/// @nodoc
mixin _$AutomationItem {
  String get id;
  @JsonKey(unknownEnumValue: AutomationKind.unknown)
  AutomationKind get kind;
  @JsonKey(unknownEnumValue: AutomationState.unknown)
  AutomationState get state;
  String get description;
  String get prompt;
  int get runs;
  @NullableTimestampConverter()
  DateTime? get nextAt;
  @NullableTimestampConverter()
  DateTime? get lastAt;
  @NullableTimestampConverter()
  DateTime? get expiresAt;
  @NullableTimestampConverter()
  DateTime? get endedAt;
  String? get agentId;
  String? get why;

  /// 1.17: its short name; absent for one without a name.
  @JsonKey(includeIfNull: false)
  String? get name;

  /// 1.17: what it does, in one plain line of the box language.
  @JsonKey(includeIfNull: false)
  String? get about;

  /// 1.17: who paused it; only on a paused one.
  @JsonKey(includeIfNull: false, unknownEnumValue: AutomationPausedBy.unknown)
  AutomationPausedBy? get pausedBy;

  /// 1.17: how many runs it makes before it ends.
  @JsonKey(includeIfNull: false)
  int? get maxRuns;

  /// 1.17: how many of its runs failed for a reason of the box (they do not count toward [maxRuns]).
  @JsonKey(includeIfNull: false)
  int? get failedRuns;

  /// Create a copy of AutomationItem
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AutomationItemCopyWith<AutomationItem> get copyWith =>
      _$AutomationItemCopyWithImpl<AutomationItem>(this as AutomationItem, _$identity);

  /// Serializes this AutomationItem to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AutomationItem;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AutomationItem &&
            (identical(other.id, _this.id) || other.id == _this.id) &&
            (identical(other.kind, _this.kind) || other.kind == _this.kind) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.description, _this.description) || other.description == _this.description) &&
            (identical(other.prompt, _this.prompt) || other.prompt == _this.prompt) &&
            (identical(other.runs, _this.runs) || other.runs == _this.runs) &&
            (identical(other.nextAt, _this.nextAt) || other.nextAt == _this.nextAt) &&
            (identical(other.lastAt, _this.lastAt) || other.lastAt == _this.lastAt) &&
            (identical(other.expiresAt, _this.expiresAt) || other.expiresAt == _this.expiresAt) &&
            (identical(other.endedAt, _this.endedAt) || other.endedAt == _this.endedAt) &&
            (identical(other.agentId, _this.agentId) || other.agentId == _this.agentId) &&
            (identical(other.why, _this.why) || other.why == _this.why) &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.about, _this.about) || other.about == _this.about) &&
            (identical(other.pausedBy, _this.pausedBy) || other.pausedBy == _this.pausedBy) &&
            (identical(other.maxRuns, _this.maxRuns) || other.maxRuns == _this.maxRuns) &&
            (identical(other.failedRuns, _this.failedRuns) || other.failedRuns == _this.failedRuns));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AutomationItem;
    return Object.hash(
      runtimeType,
      _this.id,
      _this.kind,
      _this.state,
      _this.description,
      _this.prompt,
      _this.runs,
      _this.nextAt,
      _this.lastAt,
      _this.expiresAt,
      _this.endedAt,
      _this.agentId,
      _this.why,
      _this.name,
      _this.about,
      _this.pausedBy,
      _this.maxRuns,
      _this.failedRuns,
    );
  }

  @override
  String toString() {
    final _this = this as AutomationItem;
    return 'AutomationItem(id: ${_this.id}, kind: ${_this.kind}, state: ${_this.state}, description: ${_this.description}, prompt: ${_this.prompt}, runs: ${_this.runs}, nextAt: ${_this.nextAt}, lastAt: ${_this.lastAt}, expiresAt: ${_this.expiresAt}, endedAt: ${_this.endedAt}, agentId: ${_this.agentId}, why: ${_this.why}, name: ${_this.name}, about: ${_this.about}, pausedBy: ${_this.pausedBy}, maxRuns: ${_this.maxRuns}, failedRuns: ${_this.failedRuns})';
  }
}

/// @nodoc
abstract mixin class $AutomationItemCopyWith<$Res> {
  factory $AutomationItemCopyWith(AutomationItem value, $Res Function(AutomationItem) _then) =
      _$AutomationItemCopyWithImpl;
  @useResult
  $Res call({
    String id,
    @JsonKey(unknownEnumValue: AutomationKind.unknown) AutomationKind kind,
    @JsonKey(unknownEnumValue: AutomationState.unknown) AutomationState state,
    String description,
    String prompt,
    int runs,
    @NullableTimestampConverter() DateTime? nextAt,
    @NullableTimestampConverter() DateTime? lastAt,
    @NullableTimestampConverter() DateTime? expiresAt,
    @NullableTimestampConverter() DateTime? endedAt,
    String? agentId,
    String? why,
    @JsonKey(includeIfNull: false) String? name,
    @JsonKey(includeIfNull: false) String? about,
    @JsonKey(includeIfNull: false, unknownEnumValue: AutomationPausedBy.unknown) AutomationPausedBy? pausedBy,
    @JsonKey(includeIfNull: false) int? maxRuns,
    @JsonKey(includeIfNull: false) int? failedRuns,
  });
}

/// @nodoc
class _$AutomationItemCopyWithImpl<$Res> implements $AutomationItemCopyWith<$Res> {
  _$AutomationItemCopyWithImpl(this._self, this._then);

  final AutomationItem _self;
  final $Res Function(AutomationItem) _then;

  /// Create a copy of AutomationItem
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? id = null,
    Object? kind = null,
    Object? state = null,
    Object? description = null,
    Object? prompt = null,
    Object? runs = null,
    Object? nextAt = freezed,
    Object? lastAt = freezed,
    Object? expiresAt = freezed,
    Object? endedAt = freezed,
    Object? agentId = freezed,
    Object? why = freezed,
    Object? name = freezed,
    Object? about = freezed,
    Object? pausedBy = freezed,
    Object? maxRuns = freezed,
    Object? failedRuns = freezed,
  }) {
    return _then(
      AutomationItem(
        id: null == id
            ? _self.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as AutomationKind,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as AutomationState,
        description: null == description
            ? _self.description
            : description // ignore: cast_nullable_to_non_nullable
                  as String,
        prompt: null == prompt
            ? _self.prompt
            : prompt // ignore: cast_nullable_to_non_nullable
                  as String,
        runs: null == runs
            ? _self.runs
            : runs // ignore: cast_nullable_to_non_nullable
                  as int,
        nextAt: freezed == nextAt
            ? _self.nextAt
            : nextAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        lastAt: freezed == lastAt
            ? _self.lastAt
            : lastAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        expiresAt: freezed == expiresAt
            ? _self.expiresAt
            : expiresAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        endedAt: freezed == endedAt
            ? _self.endedAt
            : endedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        agentId: freezed == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String?,
        why: freezed == why
            ? _self.why
            : why // ignore: cast_nullable_to_non_nullable
                  as String?,
        name: freezed == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String?,
        about: freezed == about
            ? _self.about
            : about // ignore: cast_nullable_to_non_nullable
                  as String?,
        pausedBy: freezed == pausedBy
            ? _self.pausedBy
            : pausedBy // ignore: cast_nullable_to_non_nullable
                  as AutomationPausedBy?,
        maxRuns: freezed == maxRuns
            ? _self.maxRuns
            : maxRuns // ignore: cast_nullable_to_non_nullable
                  as int?,
        failedRuns: freezed == failedRuns
            ? _self.failedRuns
            : failedRuns // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AutomationItem].
extension AutomationItemPatterns on AutomationItem {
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
    TResult Function(_AutomationItem value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AutomationItem() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AutomationItem value) $default) {
    final _that = this;
    switch (_that) {
      case _AutomationItem():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AutomationItem value)? $default) {
    final _that = this;
    switch (_that) {
      case _AutomationItem() when $default != null:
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
      String id,
      @JsonKey(unknownEnumValue: AutomationKind.unknown) AutomationKind kind,
      @JsonKey(unknownEnumValue: AutomationState.unknown) AutomationState state,
      String description,
      String prompt,
      int runs,
      @NullableTimestampConverter() DateTime? nextAt,
      @NullableTimestampConverter() DateTime? lastAt,
      @NullableTimestampConverter() DateTime? expiresAt,
      @NullableTimestampConverter() DateTime? endedAt,
      String? agentId,
      String? why,
      @JsonKey(includeIfNull: false) String? name,
      @JsonKey(includeIfNull: false) String? about,
      @JsonKey(includeIfNull: false, unknownEnumValue: AutomationPausedBy.unknown) AutomationPausedBy? pausedBy,
      @JsonKey(includeIfNull: false) int? maxRuns,
      @JsonKey(includeIfNull: false) int? failedRuns,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AutomationItem() when $default != null:
        return $default(
          _that.id,
          _that.kind,
          _that.state,
          _that.description,
          _that.prompt,
          _that.runs,
          _that.nextAt,
          _that.lastAt,
          _that.expiresAt,
          _that.endedAt,
          _that.agentId,
          _that.why,
          _that.name,
          _that.about,
          _that.pausedBy,
          _that.maxRuns,
          _that.failedRuns,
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
      String id,
      @JsonKey(unknownEnumValue: AutomationKind.unknown) AutomationKind kind,
      @JsonKey(unknownEnumValue: AutomationState.unknown) AutomationState state,
      String description,
      String prompt,
      int runs,
      @NullableTimestampConverter() DateTime? nextAt,
      @NullableTimestampConverter() DateTime? lastAt,
      @NullableTimestampConverter() DateTime? expiresAt,
      @NullableTimestampConverter() DateTime? endedAt,
      String? agentId,
      String? why,
      @JsonKey(includeIfNull: false) String? name,
      @JsonKey(includeIfNull: false) String? about,
      @JsonKey(includeIfNull: false, unknownEnumValue: AutomationPausedBy.unknown) AutomationPausedBy? pausedBy,
      @JsonKey(includeIfNull: false) int? maxRuns,
      @JsonKey(includeIfNull: false) int? failedRuns,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AutomationItem():
        return $default(
          _that.id,
          _that.kind,
          _that.state,
          _that.description,
          _that.prompt,
          _that.runs,
          _that.nextAt,
          _that.lastAt,
          _that.expiresAt,
          _that.endedAt,
          _that.agentId,
          _that.why,
          _that.name,
          _that.about,
          _that.pausedBy,
          _that.maxRuns,
          _that.failedRuns,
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
      String id,
      @JsonKey(unknownEnumValue: AutomationKind.unknown) AutomationKind kind,
      @JsonKey(unknownEnumValue: AutomationState.unknown) AutomationState state,
      String description,
      String prompt,
      int runs,
      @NullableTimestampConverter() DateTime? nextAt,
      @NullableTimestampConverter() DateTime? lastAt,
      @NullableTimestampConverter() DateTime? expiresAt,
      @NullableTimestampConverter() DateTime? endedAt,
      String? agentId,
      String? why,
      @JsonKey(includeIfNull: false) String? name,
      @JsonKey(includeIfNull: false) String? about,
      @JsonKey(includeIfNull: false, unknownEnumValue: AutomationPausedBy.unknown) AutomationPausedBy? pausedBy,
      @JsonKey(includeIfNull: false) int? maxRuns,
      @JsonKey(includeIfNull: false) int? failedRuns,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AutomationItem() when $default != null:
        return $default(
          _that.id,
          _that.kind,
          _that.state,
          _that.description,
          _that.prompt,
          _that.runs,
          _that.nextAt,
          _that.lastAt,
          _that.expiresAt,
          _that.endedAt,
          _that.agentId,
          _that.why,
          _that.name,
          _that.about,
          _that.pausedBy,
          _that.maxRuns,
          _that.failedRuns,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AutomationItem implements AutomationItem {
  const _AutomationItem({
    required this.id,
    @JsonKey(unknownEnumValue: AutomationKind.unknown) required this.kind,
    @JsonKey(unknownEnumValue: AutomationState.unknown) required this.state,
    required this.description,
    required this.prompt,
    required this.runs,
    @NullableTimestampConverter() this.nextAt,
    @NullableTimestampConverter() this.lastAt,
    @NullableTimestampConverter() this.expiresAt,
    @NullableTimestampConverter() this.endedAt,
    this.agentId,
    this.why,
    @JsonKey(includeIfNull: false) this.name,
    @JsonKey(includeIfNull: false) this.about,
    @JsonKey(includeIfNull: false, unknownEnumValue: AutomationPausedBy.unknown) this.pausedBy,
    @JsonKey(includeIfNull: false) this.maxRuns,
    @JsonKey(includeIfNull: false) this.failedRuns,
  });
  factory _AutomationItem.fromJson(Map<String, dynamic> json) => _$AutomationItemFromJson(json);

  @override
  final String id;
  @override
  @JsonKey(unknownEnumValue: AutomationKind.unknown)
  final AutomationKind kind;
  @override
  @JsonKey(unknownEnumValue: AutomationState.unknown)
  final AutomationState state;
  @override
  final String description;
  @override
  final String prompt;
  @override
  final int runs;
  @override
  @NullableTimestampConverter()
  final DateTime? nextAt;
  @override
  @NullableTimestampConverter()
  final DateTime? lastAt;
  @override
  @NullableTimestampConverter()
  final DateTime? expiresAt;
  @override
  @NullableTimestampConverter()
  final DateTime? endedAt;
  @override
  final String? agentId;
  @override
  final String? why;

  /// 1.17: its short name; absent for one without a name.
  @override
  @JsonKey(includeIfNull: false)
  final String? name;

  /// 1.17: what it does, in one plain line of the box language.
  @override
  @JsonKey(includeIfNull: false)
  final String? about;

  /// 1.17: who paused it; only on a paused one.
  @override
  @JsonKey(includeIfNull: false, unknownEnumValue: AutomationPausedBy.unknown)
  final AutomationPausedBy? pausedBy;

  /// 1.17: how many runs it makes before it ends.
  @override
  @JsonKey(includeIfNull: false)
  final int? maxRuns;

  /// 1.17: how many of its runs failed for a reason of the box (they do not count toward [maxRuns]).
  @override
  @JsonKey(includeIfNull: false)
  final int? failedRuns;

  /// Create a copy of AutomationItem
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AutomationItemCopyWith<_AutomationItem> get copyWith =>
      __$AutomationItemCopyWithImpl<_AutomationItem>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AutomationItemToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AutomationItem &&
            (identical(other.id, id) || other.id == id) &&
            (identical(other.kind, kind) || other.kind == kind) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.description, description) || other.description == description) &&
            (identical(other.prompt, prompt) || other.prompt == prompt) &&
            (identical(other.runs, runs) || other.runs == runs) &&
            (identical(other.nextAt, nextAt) || other.nextAt == nextAt) &&
            (identical(other.lastAt, lastAt) || other.lastAt == lastAt) &&
            (identical(other.expiresAt, expiresAt) || other.expiresAt == expiresAt) &&
            (identical(other.endedAt, endedAt) || other.endedAt == endedAt) &&
            (identical(other.agentId, agentId) || other.agentId == agentId) &&
            (identical(other.why, why) || other.why == why) &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.about, about) || other.about == about) &&
            (identical(other.pausedBy, pausedBy) || other.pausedBy == pausedBy) &&
            (identical(other.maxRuns, maxRuns) || other.maxRuns == maxRuns) &&
            (identical(other.failedRuns, failedRuns) || other.failedRuns == failedRuns));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      id,
      kind,
      state,
      description,
      prompt,
      runs,
      nextAt,
      lastAt,
      expiresAt,
      endedAt,
      agentId,
      why,
      name,
      about,
      pausedBy,
      maxRuns,
      failedRuns,
    );
  }

  @override
  String toString() {
    return 'AutomationItem(id: $id, kind: $kind, state: $state, description: $description, prompt: $prompt, runs: $runs, nextAt: $nextAt, lastAt: $lastAt, expiresAt: $expiresAt, endedAt: $endedAt, agentId: $agentId, why: $why, name: $name, about: $about, pausedBy: $pausedBy, maxRuns: $maxRuns, failedRuns: $failedRuns)';
  }
}

/// @nodoc
abstract mixin class _$AutomationItemCopyWith<$Res> implements $AutomationItemCopyWith<$Res> {
  factory _$AutomationItemCopyWith(_AutomationItem value, $Res Function(_AutomationItem) _then) =
      __$AutomationItemCopyWithImpl;
  @override
  @useResult
  $Res call({
    String id,
    @JsonKey(unknownEnumValue: AutomationKind.unknown) AutomationKind kind,
    @JsonKey(unknownEnumValue: AutomationState.unknown) AutomationState state,
    String description,
    String prompt,
    int runs,
    @NullableTimestampConverter() DateTime? nextAt,
    @NullableTimestampConverter() DateTime? lastAt,
    @NullableTimestampConverter() DateTime? expiresAt,
    @NullableTimestampConverter() DateTime? endedAt,
    String? agentId,
    String? why,
    @JsonKey(includeIfNull: false) String? name,
    @JsonKey(includeIfNull: false) String? about,
    @JsonKey(includeIfNull: false, unknownEnumValue: AutomationPausedBy.unknown) AutomationPausedBy? pausedBy,
    @JsonKey(includeIfNull: false) int? maxRuns,
    @JsonKey(includeIfNull: false) int? failedRuns,
  });
}

/// @nodoc
class __$AutomationItemCopyWithImpl<$Res> implements _$AutomationItemCopyWith<$Res> {
  __$AutomationItemCopyWithImpl(this._self, this._then);

  final _AutomationItem _self;
  final $Res Function(_AutomationItem) _then;

  /// Create a copy of AutomationItem
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? id = null,
    Object? kind = null,
    Object? state = null,
    Object? description = null,
    Object? prompt = null,
    Object? runs = null,
    Object? nextAt = freezed,
    Object? lastAt = freezed,
    Object? expiresAt = freezed,
    Object? endedAt = freezed,
    Object? agentId = freezed,
    Object? why = freezed,
    Object? name = freezed,
    Object? about = freezed,
    Object? pausedBy = freezed,
    Object? maxRuns = freezed,
    Object? failedRuns = freezed,
  }) {
    return _then(
      _AutomationItem(
        id: null == id
            ? _self.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as AutomationKind,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as AutomationState,
        description: null == description
            ? _self.description
            : description // ignore: cast_nullable_to_non_nullable
                  as String,
        prompt: null == prompt
            ? _self.prompt
            : prompt // ignore: cast_nullable_to_non_nullable
                  as String,
        runs: null == runs
            ? _self.runs
            : runs // ignore: cast_nullable_to_non_nullable
                  as int,
        nextAt: freezed == nextAt
            ? _self.nextAt
            : nextAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        lastAt: freezed == lastAt
            ? _self.lastAt
            : lastAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        expiresAt: freezed == expiresAt
            ? _self.expiresAt
            : expiresAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        endedAt: freezed == endedAt
            ? _self.endedAt
            : endedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        agentId: freezed == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String?,
        why: freezed == why
            ? _self.why
            : why // ignore: cast_nullable_to_non_nullable
                  as String?,
        name: freezed == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String?,
        about: freezed == about
            ? _self.about
            : about // ignore: cast_nullable_to_non_nullable
                  as String?,
        pausedBy: freezed == pausedBy
            ? _self.pausedBy
            : pausedBy // ignore: cast_nullable_to_non_nullable
                  as AutomationPausedBy?,
        maxRuns: freezed == maxRuns
            ? _self.maxRuns
            : maxRuns // ignore: cast_nullable_to_non_nullable
                  as int?,
        failedRuns: freezed == failedRuns
            ? _self.failedRuns
            : failedRuns // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}

/// @nodoc
mixin _$AutomationActionRequest {
  @JsonKey(unknownEnumValue: AutomationAction.unknown)
  AutomationAction get action;
  @JsonKey(includeIfNull: false)
  bool? get confirm;

  /// Create a copy of AutomationActionRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AutomationActionRequestCopyWith<AutomationActionRequest> get copyWith =>
      _$AutomationActionRequestCopyWithImpl<AutomationActionRequest>(this as AutomationActionRequest, _$identity);

  /// Serializes this AutomationActionRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AutomationActionRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AutomationActionRequest &&
            (identical(other.action, _this.action) || other.action == _this.action) &&
            (identical(other.confirm, _this.confirm) || other.confirm == _this.confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AutomationActionRequest;
    return Object.hash(runtimeType, _this.action, _this.confirm);
  }

  @override
  String toString() {
    final _this = this as AutomationActionRequest;
    return 'AutomationActionRequest(action: ${_this.action}, confirm: ${_this.confirm})';
  }
}

/// @nodoc
abstract mixin class $AutomationActionRequestCopyWith<$Res> {
  factory $AutomationActionRequestCopyWith(
    AutomationActionRequest value,
    $Res Function(AutomationActionRequest) _then,
  ) = _$AutomationActionRequestCopyWithImpl;
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: AutomationAction.unknown) AutomationAction action,
    @JsonKey(includeIfNull: false) bool? confirm,
  });
}

/// @nodoc
class _$AutomationActionRequestCopyWithImpl<$Res> implements $AutomationActionRequestCopyWith<$Res> {
  _$AutomationActionRequestCopyWithImpl(this._self, this._then);

  final AutomationActionRequest _self;
  final $Res Function(AutomationActionRequest) _then;

  /// Create a copy of AutomationActionRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? action = null, Object? confirm = freezed}) {
    return _then(
      AutomationActionRequest(
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as AutomationAction,
        confirm: freezed == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AutomationActionRequest].
extension AutomationActionRequestPatterns on AutomationActionRequest {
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
    TResult Function(_AutomationActionRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AutomationActionRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AutomationActionRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _AutomationActionRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AutomationActionRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _AutomationActionRequest() when $default != null:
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
      @JsonKey(unknownEnumValue: AutomationAction.unknown) AutomationAction action,
      @JsonKey(includeIfNull: false) bool? confirm,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AutomationActionRequest() when $default != null:
        return $default(_that.action, _that.confirm);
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
      @JsonKey(unknownEnumValue: AutomationAction.unknown) AutomationAction action,
      @JsonKey(includeIfNull: false) bool? confirm,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AutomationActionRequest():
        return $default(_that.action, _that.confirm);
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
      @JsonKey(unknownEnumValue: AutomationAction.unknown) AutomationAction action,
      @JsonKey(includeIfNull: false) bool? confirm,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AutomationActionRequest() when $default != null:
        return $default(_that.action, _that.confirm);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AutomationActionRequest implements AutomationActionRequest {
  const _AutomationActionRequest({
    @JsonKey(unknownEnumValue: AutomationAction.unknown) required this.action,
    @JsonKey(includeIfNull: false) this.confirm,
  });
  factory _AutomationActionRequest.fromJson(Map<String, dynamic> json) => _$AutomationActionRequestFromJson(json);

  @override
  @JsonKey(unknownEnumValue: AutomationAction.unknown)
  final AutomationAction action;
  @override
  @JsonKey(includeIfNull: false)
  final bool? confirm;

  /// Create a copy of AutomationActionRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AutomationActionRequestCopyWith<_AutomationActionRequest> get copyWith =>
      __$AutomationActionRequestCopyWithImpl<_AutomationActionRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AutomationActionRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AutomationActionRequest &&
            (identical(other.action, action) || other.action == action) &&
            (identical(other.confirm, confirm) || other.confirm == confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, action, confirm);
  }

  @override
  String toString() {
    return 'AutomationActionRequest(action: $action, confirm: $confirm)';
  }
}

/// @nodoc
abstract mixin class _$AutomationActionRequestCopyWith<$Res> implements $AutomationActionRequestCopyWith<$Res> {
  factory _$AutomationActionRequestCopyWith(
    _AutomationActionRequest value,
    $Res Function(_AutomationActionRequest) _then,
  ) = __$AutomationActionRequestCopyWithImpl;
  @override
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: AutomationAction.unknown) AutomationAction action,
    @JsonKey(includeIfNull: false) bool? confirm,
  });
}

/// @nodoc
class __$AutomationActionRequestCopyWithImpl<$Res> implements _$AutomationActionRequestCopyWith<$Res> {
  __$AutomationActionRequestCopyWithImpl(this._self, this._then);

  final _AutomationActionRequest _self;
  final $Res Function(_AutomationActionRequest) _then;

  /// Create a copy of AutomationActionRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? action = null, Object? confirm = freezed}) {
    return _then(
      _AutomationActionRequest(
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as AutomationAction,
        confirm: freezed == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// @nodoc
mixin _$SysopNoteList {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  List<SysopNoteItem> get notes;

  /// Create a copy of SysopNoteList
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $SysopNoteListCopyWith<SysopNoteList> get copyWith =>
      _$SysopNoteListCopyWithImpl<SysopNoteList>(this as SysopNoteList, _$identity);

  /// Serializes this SysopNoteList to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as SysopNoteList;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is SysopNoteList &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            const DeepCollectionEquality().equals(other.notes, _this.notes));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as SysopNoteList;
    return Object.hash(runtimeType, _this.serverTime, _this.seq, const DeepCollectionEquality().hash(_this.notes));
  }

  @override
  String toString() {
    final _this = this as SysopNoteList;
    return 'SysopNoteList(serverTime: ${_this.serverTime}, seq: ${_this.seq}, notes: ${_this.notes})';
  }
}

/// @nodoc
abstract mixin class $SysopNoteListCopyWith<$Res> {
  factory $SysopNoteListCopyWith(SysopNoteList value, $Res Function(SysopNoteList) _then) = _$SysopNoteListCopyWithImpl;
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<SysopNoteItem> notes});
}

/// @nodoc
class _$SysopNoteListCopyWithImpl<$Res> implements $SysopNoteListCopyWith<$Res> {
  _$SysopNoteListCopyWithImpl(this._self, this._then);

  final SysopNoteList _self;
  final $Res Function(SysopNoteList) _then;

  /// Create a copy of SysopNoteList
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? serverTime = null, Object? seq = null, Object? notes = null}) {
    return _then(
      SysopNoteList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        notes: null == notes
            ? _self.notes
            : notes // ignore: cast_nullable_to_non_nullable
                  as List<SysopNoteItem>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [SysopNoteList].
extension SysopNoteListPatterns on SysopNoteList {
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
    TResult Function(_SysopNoteList value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SysopNoteList() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_SysopNoteList value) $default) {
    final _that = this;
    switch (_that) {
      case _SysopNoteList():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_SysopNoteList value)? $default) {
    final _that = this;
    switch (_that) {
      case _SysopNoteList() when $default != null:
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
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<SysopNoteItem> notes)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SysopNoteList() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.notes);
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
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<SysopNoteItem> notes)
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SysopNoteList():
        return $default(_that.serverTime, _that.seq, _that.notes);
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
    TResult? Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<SysopNoteItem> notes)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SysopNoteList() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.notes);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _SysopNoteList implements SysopNoteList {
  const _SysopNoteList({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    List<SysopNoteItem> notes = const <SysopNoteItem>[],
  }) : _notes = notes;
  factory _SysopNoteList.fromJson(Map<String, dynamic> json) => _$SysopNoteListFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  final List<SysopNoteItem> _notes;
  @override
  @JsonKey()
  List<SysopNoteItem> get notes {
    if (_notes is EqualUnmodifiableListView) return _notes;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_notes);
  }

  /// Create a copy of SysopNoteList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$SysopNoteListCopyWith<_SysopNoteList> get copyWith =>
      __$SysopNoteListCopyWithImpl<_SysopNoteList>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$SysopNoteListToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _SysopNoteList &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            const DeepCollectionEquality().equals(other.notes, _notes));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, const DeepCollectionEquality().hash(_notes));
  }

  @override
  String toString() {
    return 'SysopNoteList(serverTime: $serverTime, seq: $seq, notes: $notes)';
  }
}

/// @nodoc
abstract mixin class _$SysopNoteListCopyWith<$Res> implements $SysopNoteListCopyWith<$Res> {
  factory _$SysopNoteListCopyWith(_SysopNoteList value, $Res Function(_SysopNoteList) _then) =
      __$SysopNoteListCopyWithImpl;
  @override
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<SysopNoteItem> notes});
}

/// @nodoc
class __$SysopNoteListCopyWithImpl<$Res> implements _$SysopNoteListCopyWith<$Res> {
  __$SysopNoteListCopyWithImpl(this._self, this._then);

  final _SysopNoteList _self;
  final $Res Function(_SysopNoteList) _then;

  /// Create a copy of SysopNoteList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? serverTime = null, Object? seq = null, Object? notes = null}) {
    return _then(
      _SysopNoteList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        notes: null == notes
            ? _self._notes
            : notes // ignore: cast_nullable_to_non_nullable
                  as List<SysopNoteItem>,
      ),
    );
  }
}

/// @nodoc
mixin _$SysopNoteItem {
  String get name;
  String get preview;
  @TimestampConverter()
  DateTime get updatedAt;

  /// Create a copy of SysopNoteItem
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $SysopNoteItemCopyWith<SysopNoteItem> get copyWith =>
      _$SysopNoteItemCopyWithImpl<SysopNoteItem>(this as SysopNoteItem, _$identity);

  /// Serializes this SysopNoteItem to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as SysopNoteItem;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is SysopNoteItem &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.preview, _this.preview) || other.preview == _this.preview) &&
            (identical(other.updatedAt, _this.updatedAt) || other.updatedAt == _this.updatedAt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as SysopNoteItem;
    return Object.hash(runtimeType, _this.name, _this.preview, _this.updatedAt);
  }

  @override
  String toString() {
    final _this = this as SysopNoteItem;
    return 'SysopNoteItem(name: ${_this.name}, preview: ${_this.preview}, updatedAt: ${_this.updatedAt})';
  }
}

/// @nodoc
abstract mixin class $SysopNoteItemCopyWith<$Res> {
  factory $SysopNoteItemCopyWith(SysopNoteItem value, $Res Function(SysopNoteItem) _then) = _$SysopNoteItemCopyWithImpl;
  @useResult
  $Res call({String name, String preview, @TimestampConverter() DateTime updatedAt});
}

/// @nodoc
class _$SysopNoteItemCopyWithImpl<$Res> implements $SysopNoteItemCopyWith<$Res> {
  _$SysopNoteItemCopyWithImpl(this._self, this._then);

  final SysopNoteItem _self;
  final $Res Function(SysopNoteItem) _then;

  /// Create a copy of SysopNoteItem
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? name = null, Object? preview = null, Object? updatedAt = null}) {
    return _then(
      SysopNoteItem(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        preview: null == preview
            ? _self.preview
            : preview // ignore: cast_nullable_to_non_nullable
                  as String,
        updatedAt: null == updatedAt
            ? _self.updatedAt
            : updatedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [SysopNoteItem].
extension SysopNoteItemPatterns on SysopNoteItem {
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
    TResult Function(_SysopNoteItem value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SysopNoteItem() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_SysopNoteItem value) $default) {
    final _that = this;
    switch (_that) {
      case _SysopNoteItem():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_SysopNoteItem value)? $default) {
    final _that = this;
    switch (_that) {
      case _SysopNoteItem() when $default != null:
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
    TResult Function(String name, String preview, @TimestampConverter() DateTime updatedAt)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SysopNoteItem() when $default != null:
        return $default(_that.name, _that.preview, _that.updatedAt);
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
    TResult Function(String name, String preview, @TimestampConverter() DateTime updatedAt) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SysopNoteItem():
        return $default(_that.name, _that.preview, _that.updatedAt);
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
    TResult? Function(String name, String preview, @TimestampConverter() DateTime updatedAt)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SysopNoteItem() when $default != null:
        return $default(_that.name, _that.preview, _that.updatedAt);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _SysopNoteItem implements SysopNoteItem {
  const _SysopNoteItem({required this.name, required this.preview, @TimestampConverter() required this.updatedAt});
  factory _SysopNoteItem.fromJson(Map<String, dynamic> json) => _$SysopNoteItemFromJson(json);

  @override
  final String name;
  @override
  final String preview;
  @override
  @TimestampConverter()
  final DateTime updatedAt;

  /// Create a copy of SysopNoteItem
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$SysopNoteItemCopyWith<_SysopNoteItem> get copyWith =>
      __$SysopNoteItemCopyWithImpl<_SysopNoteItem>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$SysopNoteItemToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _SysopNoteItem &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.preview, preview) || other.preview == preview) &&
            (identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, name, preview, updatedAt);
  }

  @override
  String toString() {
    return 'SysopNoteItem(name: $name, preview: $preview, updatedAt: $updatedAt)';
  }
}

/// @nodoc
abstract mixin class _$SysopNoteItemCopyWith<$Res> implements $SysopNoteItemCopyWith<$Res> {
  factory _$SysopNoteItemCopyWith(_SysopNoteItem value, $Res Function(_SysopNoteItem) _then) =
      __$SysopNoteItemCopyWithImpl;
  @override
  @useResult
  $Res call({String name, String preview, @TimestampConverter() DateTime updatedAt});
}

/// @nodoc
class __$SysopNoteItemCopyWithImpl<$Res> implements _$SysopNoteItemCopyWith<$Res> {
  __$SysopNoteItemCopyWithImpl(this._self, this._then);

  final _SysopNoteItem _self;
  final $Res Function(_SysopNoteItem) _then;

  /// Create a copy of SysopNoteItem
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? name = null, Object? preview = null, Object? updatedAt = null}) {
    return _then(
      _SysopNoteItem(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        preview: null == preview
            ? _self.preview
            : preview // ignore: cast_nullable_to_non_nullable
                  as String,
        updatedAt: null == updatedAt
            ? _self.updatedAt
            : updatedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
      ),
    );
  }
}

/// @nodoc
mixin _$DeleteSysopNoteRequest {
  bool get confirm;

  /// Create a copy of DeleteSysopNoteRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $DeleteSysopNoteRequestCopyWith<DeleteSysopNoteRequest> get copyWith =>
      _$DeleteSysopNoteRequestCopyWithImpl<DeleteSysopNoteRequest>(this as DeleteSysopNoteRequest, _$identity);

  /// Serializes this DeleteSysopNoteRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as DeleteSysopNoteRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is DeleteSysopNoteRequest &&
            (identical(other.confirm, _this.confirm) || other.confirm == _this.confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as DeleteSysopNoteRequest;
    return Object.hash(runtimeType, _this.confirm);
  }

  @override
  String toString() {
    final _this = this as DeleteSysopNoteRequest;
    return 'DeleteSysopNoteRequest(confirm: ${_this.confirm})';
  }
}

/// @nodoc
abstract mixin class $DeleteSysopNoteRequestCopyWith<$Res> {
  factory $DeleteSysopNoteRequestCopyWith(DeleteSysopNoteRequest value, $Res Function(DeleteSysopNoteRequest) _then) =
      _$DeleteSysopNoteRequestCopyWithImpl;
  @useResult
  $Res call({bool confirm});
}

/// @nodoc
class _$DeleteSysopNoteRequestCopyWithImpl<$Res> implements $DeleteSysopNoteRequestCopyWith<$Res> {
  _$DeleteSysopNoteRequestCopyWithImpl(this._self, this._then);

  final DeleteSysopNoteRequest _self;
  final $Res Function(DeleteSysopNoteRequest) _then;

  /// Create a copy of DeleteSysopNoteRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? confirm = null}) {
    return _then(
      DeleteSysopNoteRequest(
        confirm: null == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [DeleteSysopNoteRequest].
extension DeleteSysopNoteRequestPatterns on DeleteSysopNoteRequest {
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
    TResult Function(_DeleteSysopNoteRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _DeleteSysopNoteRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_DeleteSysopNoteRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _DeleteSysopNoteRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_DeleteSysopNoteRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _DeleteSysopNoteRequest() when $default != null:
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
  TResult maybeWhen<TResult extends Object?>(TResult Function(bool confirm)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _DeleteSysopNoteRequest() when $default != null:
        return $default(_that.confirm);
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
  TResult when<TResult extends Object?>(TResult Function(bool confirm) $default) {
    final _that = this;
    switch (_that) {
      case _DeleteSysopNoteRequest():
        return $default(_that.confirm);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(bool confirm)? $default) {
    final _that = this;
    switch (_that) {
      case _DeleteSysopNoteRequest() when $default != null:
        return $default(_that.confirm);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _DeleteSysopNoteRequest implements DeleteSysopNoteRequest {
  const _DeleteSysopNoteRequest({this.confirm = true});
  factory _DeleteSysopNoteRequest.fromJson(Map<String, dynamic> json) => _$DeleteSysopNoteRequestFromJson(json);

  @override
  @JsonKey()
  final bool confirm;

  /// Create a copy of DeleteSysopNoteRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$DeleteSysopNoteRequestCopyWith<_DeleteSysopNoteRequest> get copyWith =>
      __$DeleteSysopNoteRequestCopyWithImpl<_DeleteSysopNoteRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$DeleteSysopNoteRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _DeleteSysopNoteRequest &&
            (identical(other.confirm, confirm) || other.confirm == confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, confirm);
  }

  @override
  String toString() {
    return 'DeleteSysopNoteRequest(confirm: $confirm)';
  }
}

/// @nodoc
abstract mixin class _$DeleteSysopNoteRequestCopyWith<$Res> implements $DeleteSysopNoteRequestCopyWith<$Res> {
  factory _$DeleteSysopNoteRequestCopyWith(
    _DeleteSysopNoteRequest value,
    $Res Function(_DeleteSysopNoteRequest) _then,
  ) = __$DeleteSysopNoteRequestCopyWithImpl;
  @override
  @useResult
  $Res call({bool confirm});
}

/// @nodoc
class __$DeleteSysopNoteRequestCopyWithImpl<$Res> implements _$DeleteSysopNoteRequestCopyWith<$Res> {
  __$DeleteSysopNoteRequestCopyWithImpl(this._self, this._then);

  final _DeleteSysopNoteRequest _self;
  final $Res Function(_DeleteSysopNoteRequest) _then;

  /// Create a copy of DeleteSysopNoteRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? confirm = null}) {
    return _then(
      _DeleteSysopNoteRequest(
        confirm: null == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// @nodoc
mixin _$RepoContextDetail {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  String get repo;
  String get name;
  @JsonKey(unknownEnumValue: RepoContextState.unknown)
  RepoContextState get state;
  String? get text;
  bool get truncated;
  @NullableTimestampConverter()
  DateTime? get writtenAt;
  int? get ageSec;
  String? get baseCommit;
  String? get error;

  /// Create a copy of RepoContextDetail
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $RepoContextDetailCopyWith<RepoContextDetail> get copyWith =>
      _$RepoContextDetailCopyWithImpl<RepoContextDetail>(this as RepoContextDetail, _$identity);

  /// Serializes this RepoContextDetail to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as RepoContextDetail;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is RepoContextDetail &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.repo, _this.repo) || other.repo == _this.repo) &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.text, _this.text) || other.text == _this.text) &&
            (identical(other.truncated, _this.truncated) || other.truncated == _this.truncated) &&
            (identical(other.writtenAt, _this.writtenAt) || other.writtenAt == _this.writtenAt) &&
            (identical(other.ageSec, _this.ageSec) || other.ageSec == _this.ageSec) &&
            (identical(other.baseCommit, _this.baseCommit) || other.baseCommit == _this.baseCommit) &&
            (identical(other.error, _this.error) || other.error == _this.error));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as RepoContextDetail;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.repo,
      _this.name,
      _this.state,
      _this.text,
      _this.truncated,
      _this.writtenAt,
      _this.ageSec,
      _this.baseCommit,
      _this.error,
    );
  }

  @override
  String toString() {
    final _this = this as RepoContextDetail;
    return 'RepoContextDetail(serverTime: ${_this.serverTime}, seq: ${_this.seq}, repo: ${_this.repo}, name: ${_this.name}, state: ${_this.state}, text: ${_this.text}, truncated: ${_this.truncated}, writtenAt: ${_this.writtenAt}, ageSec: ${_this.ageSec}, baseCommit: ${_this.baseCommit}, error: ${_this.error})';
  }
}

/// @nodoc
abstract mixin class $RepoContextDetailCopyWith<$Res> {
  factory $RepoContextDetailCopyWith(RepoContextDetail value, $Res Function(RepoContextDetail) _then) =
      _$RepoContextDetailCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String repo,
    String name,
    @JsonKey(unknownEnumValue: RepoContextState.unknown) RepoContextState state,
    String? text,
    bool truncated,
    @NullableTimestampConverter() DateTime? writtenAt,
    int? ageSec,
    String? baseCommit,
    String? error,
  });
}

/// @nodoc
class _$RepoContextDetailCopyWithImpl<$Res> implements $RepoContextDetailCopyWith<$Res> {
  _$RepoContextDetailCopyWithImpl(this._self, this._then);

  final RepoContextDetail _self;
  final $Res Function(RepoContextDetail) _then;

  /// Create a copy of RepoContextDetail
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? repo = null,
    Object? name = null,
    Object? state = null,
    Object? text = freezed,
    Object? truncated = null,
    Object? writtenAt = freezed,
    Object? ageSec = freezed,
    Object? baseCommit = freezed,
    Object? error = freezed,
  }) {
    return _then(
      RepoContextDetail(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        repo: null == repo
            ? _self.repo
            : repo // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as RepoContextState,
        text: freezed == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String?,
        truncated: null == truncated
            ? _self.truncated
            : truncated // ignore: cast_nullable_to_non_nullable
                  as bool,
        writtenAt: freezed == writtenAt
            ? _self.writtenAt
            : writtenAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        ageSec: freezed == ageSec
            ? _self.ageSec
            : ageSec // ignore: cast_nullable_to_non_nullable
                  as int?,
        baseCommit: freezed == baseCommit
            ? _self.baseCommit
            : baseCommit // ignore: cast_nullable_to_non_nullable
                  as String?,
        error: freezed == error
            ? _self.error
            : error // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [RepoContextDetail].
extension RepoContextDetailPatterns on RepoContextDetail {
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
    TResult Function(_RepoContextDetail value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _RepoContextDetail() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_RepoContextDetail value) $default) {
    final _that = this;
    switch (_that) {
      case _RepoContextDetail():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_RepoContextDetail value)? $default) {
    final _that = this;
    switch (_that) {
      case _RepoContextDetail() when $default != null:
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
      String repo,
      String name,
      @JsonKey(unknownEnumValue: RepoContextState.unknown) RepoContextState state,
      String? text,
      bool truncated,
      @NullableTimestampConverter() DateTime? writtenAt,
      int? ageSec,
      String? baseCommit,
      String? error,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _RepoContextDetail() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.repo,
          _that.name,
          _that.state,
          _that.text,
          _that.truncated,
          _that.writtenAt,
          _that.ageSec,
          _that.baseCommit,
          _that.error,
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
      String repo,
      String name,
      @JsonKey(unknownEnumValue: RepoContextState.unknown) RepoContextState state,
      String? text,
      bool truncated,
      @NullableTimestampConverter() DateTime? writtenAt,
      int? ageSec,
      String? baseCommit,
      String? error,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _RepoContextDetail():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.repo,
          _that.name,
          _that.state,
          _that.text,
          _that.truncated,
          _that.writtenAt,
          _that.ageSec,
          _that.baseCommit,
          _that.error,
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
      String repo,
      String name,
      @JsonKey(unknownEnumValue: RepoContextState.unknown) RepoContextState state,
      String? text,
      bool truncated,
      @NullableTimestampConverter() DateTime? writtenAt,
      int? ageSec,
      String? baseCommit,
      String? error,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _RepoContextDetail() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.repo,
          _that.name,
          _that.state,
          _that.text,
          _that.truncated,
          _that.writtenAt,
          _that.ageSec,
          _that.baseCommit,
          _that.error,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _RepoContextDetail implements RepoContextDetail {
  const _RepoContextDetail({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.repo,
    required this.name,
    @JsonKey(unknownEnumValue: RepoContextState.unknown) required this.state,
    this.text,
    required this.truncated,
    @NullableTimestampConverter() this.writtenAt,
    this.ageSec,
    this.baseCommit,
    this.error,
  });
  factory _RepoContextDetail.fromJson(Map<String, dynamic> json) => _$RepoContextDetailFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final String repo;
  @override
  final String name;
  @override
  @JsonKey(unknownEnumValue: RepoContextState.unknown)
  final RepoContextState state;
  @override
  final String? text;
  @override
  final bool truncated;
  @override
  @NullableTimestampConverter()
  final DateTime? writtenAt;
  @override
  final int? ageSec;
  @override
  final String? baseCommit;
  @override
  final String? error;

  /// Create a copy of RepoContextDetail
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$RepoContextDetailCopyWith<_RepoContextDetail> get copyWith =>
      __$RepoContextDetailCopyWithImpl<_RepoContextDetail>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$RepoContextDetailToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _RepoContextDetail &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.repo, repo) || other.repo == repo) &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.text, text) || other.text == text) &&
            (identical(other.truncated, truncated) || other.truncated == truncated) &&
            (identical(other.writtenAt, writtenAt) || other.writtenAt == writtenAt) &&
            (identical(other.ageSec, ageSec) || other.ageSec == ageSec) &&
            (identical(other.baseCommit, baseCommit) || other.baseCommit == baseCommit) &&
            (identical(other.error, error) || other.error == error));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      serverTime,
      seq,
      repo,
      name,
      state,
      text,
      truncated,
      writtenAt,
      ageSec,
      baseCommit,
      error,
    );
  }

  @override
  String toString() {
    return 'RepoContextDetail(serverTime: $serverTime, seq: $seq, repo: $repo, name: $name, state: $state, text: $text, truncated: $truncated, writtenAt: $writtenAt, ageSec: $ageSec, baseCommit: $baseCommit, error: $error)';
  }
}

/// @nodoc
abstract mixin class _$RepoContextDetailCopyWith<$Res> implements $RepoContextDetailCopyWith<$Res> {
  factory _$RepoContextDetailCopyWith(_RepoContextDetail value, $Res Function(_RepoContextDetail) _then) =
      __$RepoContextDetailCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String repo,
    String name,
    @JsonKey(unknownEnumValue: RepoContextState.unknown) RepoContextState state,
    String? text,
    bool truncated,
    @NullableTimestampConverter() DateTime? writtenAt,
    int? ageSec,
    String? baseCommit,
    String? error,
  });
}

/// @nodoc
class __$RepoContextDetailCopyWithImpl<$Res> implements _$RepoContextDetailCopyWith<$Res> {
  __$RepoContextDetailCopyWithImpl(this._self, this._then);

  final _RepoContextDetail _self;
  final $Res Function(_RepoContextDetail) _then;

  /// Create a copy of RepoContextDetail
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? repo = null,
    Object? name = null,
    Object? state = null,
    Object? text = freezed,
    Object? truncated = null,
    Object? writtenAt = freezed,
    Object? ageSec = freezed,
    Object? baseCommit = freezed,
    Object? error = freezed,
  }) {
    return _then(
      _RepoContextDetail(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        repo: null == repo
            ? _self.repo
            : repo // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as RepoContextState,
        text: freezed == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String?,
        truncated: null == truncated
            ? _self.truncated
            : truncated // ignore: cast_nullable_to_non_nullable
                  as bool,
        writtenAt: freezed == writtenAt
            ? _self.writtenAt
            : writtenAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        ageSec: freezed == ageSec
            ? _self.ageSec
            : ageSec // ignore: cast_nullable_to_non_nullable
                  as int?,
        baseCommit: freezed == baseCommit
            ? _self.baseCommit
            : baseCommit // ignore: cast_nullable_to_non_nullable
                  as String?,
        error: freezed == error
            ? _self.error
            : error // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$UploadResult {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get ok;
  String get path;
  String get name;
  int get bytes;
  String get mime;

  /// Create a copy of UploadResult
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $UploadResultCopyWith<UploadResult> get copyWith =>
      _$UploadResultCopyWithImpl<UploadResult>(this as UploadResult, _$identity);

  /// Serializes this UploadResult to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as UploadResult;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is UploadResult &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.ok, _this.ok) || other.ok == _this.ok) &&
            (identical(other.path, _this.path) || other.path == _this.path) &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.bytes, _this.bytes) || other.bytes == _this.bytes) &&
            (identical(other.mime, _this.mime) || other.mime == _this.mime));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as UploadResult;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.ok,
      _this.path,
      _this.name,
      _this.bytes,
      _this.mime,
    );
  }

  @override
  String toString() {
    final _this = this as UploadResult;
    return 'UploadResult(serverTime: ${_this.serverTime}, seq: ${_this.seq}, ok: ${_this.ok}, path: ${_this.path}, name: ${_this.name}, bytes: ${_this.bytes}, mime: ${_this.mime})';
  }
}

/// @nodoc
abstract mixin class $UploadResultCopyWith<$Res> {
  factory $UploadResultCopyWith(UploadResult value, $Res Function(UploadResult) _then) = _$UploadResultCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    String path,
    String name,
    int bytes,
    String mime,
  });
}

/// @nodoc
class _$UploadResultCopyWithImpl<$Res> implements $UploadResultCopyWith<$Res> {
  _$UploadResultCopyWithImpl(this._self, this._then);

  final UploadResult _self;
  final $Res Function(UploadResult) _then;

  /// Create a copy of UploadResult
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? path = null,
    Object? name = null,
    Object? bytes = null,
    Object? mime = null,
  }) {
    return _then(
      UploadResult(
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
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        bytes: null == bytes
            ? _self.bytes
            : bytes // ignore: cast_nullable_to_non_nullable
                  as int,
        mime: null == mime
            ? _self.mime
            : mime // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [UploadResult].
extension UploadResultPatterns on UploadResult {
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
    TResult Function(_UploadResult value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UploadResult() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_UploadResult value) $default) {
    final _that = this;
    switch (_that) {
      case _UploadResult():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_UploadResult value)? $default) {
    final _that = this;
    switch (_that) {
      case _UploadResult() when $default != null:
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
      String path,
      String name,
      int bytes,
      String mime,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UploadResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.path, _that.name, _that.bytes, _that.mime);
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
      String path,
      String name,
      int bytes,
      String mime,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UploadResult():
        return $default(_that.serverTime, _that.seq, _that.ok, _that.path, _that.name, _that.bytes, _that.mime);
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
      String path,
      String name,
      int bytes,
      String mime,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UploadResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.path, _that.name, _that.bytes, _that.mime);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _UploadResult implements UploadResult {
  const _UploadResult({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.ok,
    required this.path,
    required this.name,
    required this.bytes,
    required this.mime,
  });
  factory _UploadResult.fromJson(Map<String, dynamic> json) => _$UploadResultFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool ok;
  @override
  final String path;
  @override
  final String name;
  @override
  final int bytes;
  @override
  final String mime;

  /// Create a copy of UploadResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$UploadResultCopyWith<_UploadResult> get copyWith => __$UploadResultCopyWithImpl<_UploadResult>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$UploadResultToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _UploadResult &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.ok, ok) || other.ok == ok) &&
            (identical(other.path, path) || other.path == path) &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.bytes, bytes) || other.bytes == bytes) &&
            (identical(other.mime, mime) || other.mime == mime));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, ok, path, name, bytes, mime);
  }

  @override
  String toString() {
    return 'UploadResult(serverTime: $serverTime, seq: $seq, ok: $ok, path: $path, name: $name, bytes: $bytes, mime: $mime)';
  }
}

/// @nodoc
abstract mixin class _$UploadResultCopyWith<$Res> implements $UploadResultCopyWith<$Res> {
  factory _$UploadResultCopyWith(_UploadResult value, $Res Function(_UploadResult) _then) = __$UploadResultCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    String path,
    String name,
    int bytes,
    String mime,
  });
}

/// @nodoc
class __$UploadResultCopyWithImpl<$Res> implements _$UploadResultCopyWith<$Res> {
  __$UploadResultCopyWithImpl(this._self, this._then);

  final _UploadResult _self;
  final $Res Function(_UploadResult) _then;

  /// Create a copy of UploadResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? path = null,
    Object? name = null,
    Object? bytes = null,
    Object? mime = null,
  }) {
    return _then(
      _UploadResult(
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
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        bytes: null == bytes
            ? _self.bytes
            : bytes // ignore: cast_nullable_to_non_nullable
                  as int,
        mime: null == mime
            ? _self.mime
            : mime // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
mixin _$JobPhase {
  String get name;
  @JsonKey(unknownEnumValue: JobPhaseState.unknown)
  JobPhaseState get state;

  /// Create a copy of JobPhase
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $JobPhaseCopyWith<JobPhase> get copyWith => _$JobPhaseCopyWithImpl<JobPhase>(this as JobPhase, _$identity);

  /// Serializes this JobPhase to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as JobPhase;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is JobPhase &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.state, _this.state) || other.state == _this.state));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as JobPhase;
    return Object.hash(runtimeType, _this.name, _this.state);
  }

  @override
  String toString() {
    final _this = this as JobPhase;
    return 'JobPhase(name: ${_this.name}, state: ${_this.state})';
  }
}

/// @nodoc
abstract mixin class $JobPhaseCopyWith<$Res> {
  factory $JobPhaseCopyWith(JobPhase value, $Res Function(JobPhase) _then) = _$JobPhaseCopyWithImpl;
  @useResult
  $Res call({String name, @JsonKey(unknownEnumValue: JobPhaseState.unknown) JobPhaseState state});
}

/// @nodoc
class _$JobPhaseCopyWithImpl<$Res> implements $JobPhaseCopyWith<$Res> {
  _$JobPhaseCopyWithImpl(this._self, this._then);

  final JobPhase _self;
  final $Res Function(JobPhase) _then;

  /// Create a copy of JobPhase
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? name = null, Object? state = null}) {
    return _then(
      JobPhase(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as JobPhaseState,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [JobPhase].
extension JobPhasePatterns on JobPhase {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_JobPhase value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _JobPhase() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_JobPhase value) $default) {
    final _that = this;
    switch (_that) {
      case _JobPhase():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_JobPhase value)? $default) {
    final _that = this;
    switch (_that) {
      case _JobPhase() when $default != null:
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
    TResult Function(String name, @JsonKey(unknownEnumValue: JobPhaseState.unknown) JobPhaseState state)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _JobPhase() when $default != null:
        return $default(_that.name, _that.state);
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
    TResult Function(String name, @JsonKey(unknownEnumValue: JobPhaseState.unknown) JobPhaseState state) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _JobPhase():
        return $default(_that.name, _that.state);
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
    TResult? Function(String name, @JsonKey(unknownEnumValue: JobPhaseState.unknown) JobPhaseState state)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _JobPhase() when $default != null:
        return $default(_that.name, _that.state);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _JobPhase implements JobPhase {
  const _JobPhase({required this.name, @JsonKey(unknownEnumValue: JobPhaseState.unknown) required this.state});
  factory _JobPhase.fromJson(Map<String, dynamic> json) => _$JobPhaseFromJson(json);

  @override
  final String name;
  @override
  @JsonKey(unknownEnumValue: JobPhaseState.unknown)
  final JobPhaseState state;

  /// Create a copy of JobPhase
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$JobPhaseCopyWith<_JobPhase> get copyWith => __$JobPhaseCopyWithImpl<_JobPhase>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$JobPhaseToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _JobPhase &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.state, state) || other.state == state));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, name, state);
  }

  @override
  String toString() {
    return 'JobPhase(name: $name, state: $state)';
  }
}

/// @nodoc
abstract mixin class _$JobPhaseCopyWith<$Res> implements $JobPhaseCopyWith<$Res> {
  factory _$JobPhaseCopyWith(_JobPhase value, $Res Function(_JobPhase) _then) = __$JobPhaseCopyWithImpl;
  @override
  @useResult
  $Res call({String name, @JsonKey(unknownEnumValue: JobPhaseState.unknown) JobPhaseState state});
}

/// @nodoc
class __$JobPhaseCopyWithImpl<$Res> implements _$JobPhaseCopyWith<$Res> {
  __$JobPhaseCopyWithImpl(this._self, this._then);

  final _JobPhase _self;
  final $Res Function(_JobPhase) _then;

  /// Create a copy of JobPhase
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? name = null, Object? state = null}) {
    return _then(
      _JobPhase(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as JobPhaseState,
      ),
    );
  }
}

/// @nodoc
mixin _$AdminJob {
  String get id;
  String get key;
  String get action;
  String? get target;
  @JsonKey(unknownEnumValue: JobState.unknown)
  JobState get state;
  bool get cancellable;
  String? get phase;
  List<JobPhase> get phases;
  String? get progress;
  String get logTail;
  String? get message;
  String? get error;
  @TimestampConverter()
  DateTime get startedAt;
  @NullableTimestampConverter()
  DateTime? get endedAt;

  /// Create a copy of AdminJob
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AdminJobCopyWith<AdminJob> get copyWith => _$AdminJobCopyWithImpl<AdminJob>(this as AdminJob, _$identity);

  /// Serializes this AdminJob to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AdminJob;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AdminJob &&
            (identical(other.id, _this.id) || other.id == _this.id) &&
            (identical(other.key, _this.key) || other.key == _this.key) &&
            (identical(other.action, _this.action) || other.action == _this.action) &&
            (identical(other.target, _this.target) || other.target == _this.target) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.cancellable, _this.cancellable) || other.cancellable == _this.cancellable) &&
            (identical(other.phase, _this.phase) || other.phase == _this.phase) &&
            const DeepCollectionEquality().equals(other.phases, _this.phases) &&
            (identical(other.progress, _this.progress) || other.progress == _this.progress) &&
            (identical(other.logTail, _this.logTail) || other.logTail == _this.logTail) &&
            (identical(other.message, _this.message) || other.message == _this.message) &&
            (identical(other.error, _this.error) || other.error == _this.error) &&
            (identical(other.startedAt, _this.startedAt) || other.startedAt == _this.startedAt) &&
            (identical(other.endedAt, _this.endedAt) || other.endedAt == _this.endedAt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AdminJob;
    return Object.hash(
      runtimeType,
      _this.id,
      _this.key,
      _this.action,
      _this.target,
      _this.state,
      _this.cancellable,
      _this.phase,
      const DeepCollectionEquality().hash(_this.phases),
      _this.progress,
      _this.logTail,
      _this.message,
      _this.error,
      _this.startedAt,
      _this.endedAt,
    );
  }

  @override
  String toString() {
    final _this = this as AdminJob;
    return 'AdminJob(id: ${_this.id}, key: ${_this.key}, action: ${_this.action}, target: ${_this.target}, state: ${_this.state}, cancellable: ${_this.cancellable}, phase: ${_this.phase}, phases: ${_this.phases}, progress: ${_this.progress}, logTail: ${_this.logTail}, message: ${_this.message}, error: ${_this.error}, startedAt: ${_this.startedAt}, endedAt: ${_this.endedAt})';
  }
}

/// @nodoc
abstract mixin class $AdminJobCopyWith<$Res> {
  factory $AdminJobCopyWith(AdminJob value, $Res Function(AdminJob) _then) = _$AdminJobCopyWithImpl;
  @useResult
  $Res call({
    String id,
    String key,
    String action,
    String? target,
    @JsonKey(unknownEnumValue: JobState.unknown) JobState state,
    bool cancellable,
    String? phase,
    List<JobPhase> phases,
    String? progress,
    String logTail,
    String? message,
    String? error,
    @TimestampConverter() DateTime startedAt,
    @NullableTimestampConverter() DateTime? endedAt,
  });
}

/// @nodoc
class _$AdminJobCopyWithImpl<$Res> implements $AdminJobCopyWith<$Res> {
  _$AdminJobCopyWithImpl(this._self, this._then);

  final AdminJob _self;
  final $Res Function(AdminJob) _then;

  /// Create a copy of AdminJob
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? id = null,
    Object? key = null,
    Object? action = null,
    Object? target = freezed,
    Object? state = null,
    Object? cancellable = null,
    Object? phase = freezed,
    Object? phases = null,
    Object? progress = freezed,
    Object? logTail = null,
    Object? message = freezed,
    Object? error = freezed,
    Object? startedAt = null,
    Object? endedAt = freezed,
  }) {
    return _then(
      AdminJob(
        id: null == id
            ? _self.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        key: null == key
            ? _self.key
            : key // ignore: cast_nullable_to_non_nullable
                  as String,
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as String,
        target: freezed == target
            ? _self.target
            : target // ignore: cast_nullable_to_non_nullable
                  as String?,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as JobState,
        cancellable: null == cancellable
            ? _self.cancellable
            : cancellable // ignore: cast_nullable_to_non_nullable
                  as bool,
        phase: freezed == phase
            ? _self.phase
            : phase // ignore: cast_nullable_to_non_nullable
                  as String?,
        phases: null == phases
            ? _self.phases
            : phases // ignore: cast_nullable_to_non_nullable
                  as List<JobPhase>,
        progress: freezed == progress
            ? _self.progress
            : progress // ignore: cast_nullable_to_non_nullable
                  as String?,
        logTail: null == logTail
            ? _self.logTail
            : logTail // ignore: cast_nullable_to_non_nullable
                  as String,
        message: freezed == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String?,
        error: freezed == error
            ? _self.error
            : error // ignore: cast_nullable_to_non_nullable
                  as String?,
        startedAt: null == startedAt
            ? _self.startedAt
            : startedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        endedAt: freezed == endedAt
            ? _self.endedAt
            : endedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AdminJob].
extension AdminJobPatterns on AdminJob {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_AdminJob value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _AdminJob() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AdminJob value) $default) {
    final _that = this;
    switch (_that) {
      case _AdminJob():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AdminJob value)? $default) {
    final _that = this;
    switch (_that) {
      case _AdminJob() when $default != null:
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
      String id,
      String key,
      String action,
      String? target,
      @JsonKey(unknownEnumValue: JobState.unknown) JobState state,
      bool cancellable,
      String? phase,
      List<JobPhase> phases,
      String? progress,
      String logTail,
      String? message,
      String? error,
      @TimestampConverter() DateTime startedAt,
      @NullableTimestampConverter() DateTime? endedAt,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AdminJob() when $default != null:
        return $default(
          _that.id,
          _that.key,
          _that.action,
          _that.target,
          _that.state,
          _that.cancellable,
          _that.phase,
          _that.phases,
          _that.progress,
          _that.logTail,
          _that.message,
          _that.error,
          _that.startedAt,
          _that.endedAt,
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
      String id,
      String key,
      String action,
      String? target,
      @JsonKey(unknownEnumValue: JobState.unknown) JobState state,
      bool cancellable,
      String? phase,
      List<JobPhase> phases,
      String? progress,
      String logTail,
      String? message,
      String? error,
      @TimestampConverter() DateTime startedAt,
      @NullableTimestampConverter() DateTime? endedAt,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AdminJob():
        return $default(
          _that.id,
          _that.key,
          _that.action,
          _that.target,
          _that.state,
          _that.cancellable,
          _that.phase,
          _that.phases,
          _that.progress,
          _that.logTail,
          _that.message,
          _that.error,
          _that.startedAt,
          _that.endedAt,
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
      String id,
      String key,
      String action,
      String? target,
      @JsonKey(unknownEnumValue: JobState.unknown) JobState state,
      bool cancellable,
      String? phase,
      List<JobPhase> phases,
      String? progress,
      String logTail,
      String? message,
      String? error,
      @TimestampConverter() DateTime startedAt,
      @NullableTimestampConverter() DateTime? endedAt,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AdminJob() when $default != null:
        return $default(
          _that.id,
          _that.key,
          _that.action,
          _that.target,
          _that.state,
          _that.cancellable,
          _that.phase,
          _that.phases,
          _that.progress,
          _that.logTail,
          _that.message,
          _that.error,
          _that.startedAt,
          _that.endedAt,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AdminJob implements AdminJob {
  const _AdminJob({
    required this.id,
    required this.key,
    required this.action,
    this.target,
    @JsonKey(unknownEnumValue: JobState.unknown) required this.state,
    required this.cancellable,
    this.phase,
    List<JobPhase> phases = const <JobPhase>[],
    this.progress,
    required this.logTail,
    this.message,
    this.error,
    @TimestampConverter() required this.startedAt,
    @NullableTimestampConverter() this.endedAt,
  }) : _phases = phases;
  factory _AdminJob.fromJson(Map<String, dynamic> json) => _$AdminJobFromJson(json);

  @override
  final String id;
  @override
  final String key;
  @override
  final String action;
  @override
  final String? target;
  @override
  @JsonKey(unknownEnumValue: JobState.unknown)
  final JobState state;
  @override
  final bool cancellable;
  @override
  final String? phase;
  final List<JobPhase> _phases;
  @override
  @JsonKey()
  List<JobPhase> get phases {
    if (_phases is EqualUnmodifiableListView) return _phases;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_phases);
  }

  @override
  final String? progress;
  @override
  final String logTail;
  @override
  final String? message;
  @override
  final String? error;
  @override
  @TimestampConverter()
  final DateTime startedAt;
  @override
  @NullableTimestampConverter()
  final DateTime? endedAt;

  /// Create a copy of AdminJob
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AdminJobCopyWith<_AdminJob> get copyWith => __$AdminJobCopyWithImpl<_AdminJob>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AdminJobToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AdminJob &&
            (identical(other.id, id) || other.id == id) &&
            (identical(other.key, key) || other.key == key) &&
            (identical(other.action, action) || other.action == action) &&
            (identical(other.target, target) || other.target == target) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.cancellable, cancellable) || other.cancellable == cancellable) &&
            (identical(other.phase, phase) || other.phase == phase) &&
            const DeepCollectionEquality().equals(other.phases, _phases) &&
            (identical(other.progress, progress) || other.progress == progress) &&
            (identical(other.logTail, logTail) || other.logTail == logTail) &&
            (identical(other.message, message) || other.message == message) &&
            (identical(other.error, error) || other.error == error) &&
            (identical(other.startedAt, startedAt) || other.startedAt == startedAt) &&
            (identical(other.endedAt, endedAt) || other.endedAt == endedAt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      id,
      key,
      action,
      target,
      state,
      cancellable,
      phase,
      const DeepCollectionEquality().hash(_phases),
      progress,
      logTail,
      message,
      error,
      startedAt,
      endedAt,
    );
  }

  @override
  String toString() {
    return 'AdminJob(id: $id, key: $key, action: $action, target: $target, state: $state, cancellable: $cancellable, phase: $phase, phases: $phases, progress: $progress, logTail: $logTail, message: $message, error: $error, startedAt: $startedAt, endedAt: $endedAt)';
  }
}

/// @nodoc
abstract mixin class _$AdminJobCopyWith<$Res> implements $AdminJobCopyWith<$Res> {
  factory _$AdminJobCopyWith(_AdminJob value, $Res Function(_AdminJob) _then) = __$AdminJobCopyWithImpl;
  @override
  @useResult
  $Res call({
    String id,
    String key,
    String action,
    String? target,
    @JsonKey(unknownEnumValue: JobState.unknown) JobState state,
    bool cancellable,
    String? phase,
    List<JobPhase> phases,
    String? progress,
    String logTail,
    String? message,
    String? error,
    @TimestampConverter() DateTime startedAt,
    @NullableTimestampConverter() DateTime? endedAt,
  });
}

/// @nodoc
class __$AdminJobCopyWithImpl<$Res> implements _$AdminJobCopyWith<$Res> {
  __$AdminJobCopyWithImpl(this._self, this._then);

  final _AdminJob _self;
  final $Res Function(_AdminJob) _then;

  /// Create a copy of AdminJob
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? id = null,
    Object? key = null,
    Object? action = null,
    Object? target = freezed,
    Object? state = null,
    Object? cancellable = null,
    Object? phase = freezed,
    Object? phases = null,
    Object? progress = freezed,
    Object? logTail = null,
    Object? message = freezed,
    Object? error = freezed,
    Object? startedAt = null,
    Object? endedAt = freezed,
  }) {
    return _then(
      _AdminJob(
        id: null == id
            ? _self.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        key: null == key
            ? _self.key
            : key // ignore: cast_nullable_to_non_nullable
                  as String,
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as String,
        target: freezed == target
            ? _self.target
            : target // ignore: cast_nullable_to_non_nullable
                  as String?,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as JobState,
        cancellable: null == cancellable
            ? _self.cancellable
            : cancellable // ignore: cast_nullable_to_non_nullable
                  as bool,
        phase: freezed == phase
            ? _self.phase
            : phase // ignore: cast_nullable_to_non_nullable
                  as String?,
        phases: null == phases
            ? _self._phases
            : phases // ignore: cast_nullable_to_non_nullable
                  as List<JobPhase>,
        progress: freezed == progress
            ? _self.progress
            : progress // ignore: cast_nullable_to_non_nullable
                  as String?,
        logTail: null == logTail
            ? _self.logTail
            : logTail // ignore: cast_nullable_to_non_nullable
                  as String,
        message: freezed == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String?,
        error: freezed == error
            ? _self.error
            : error // ignore: cast_nullable_to_non_nullable
                  as String?,
        startedAt: null == startedAt
            ? _self.startedAt
            : startedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        endedAt: freezed == endedAt
            ? _self.endedAt
            : endedAt // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
      ),
    );
  }
}

/// @nodoc
mixin _$JobResponse {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get ok;
  AdminJob get job;

  /// Create a copy of JobResponse
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $JobResponseCopyWith<JobResponse> get copyWith =>
      _$JobResponseCopyWithImpl<JobResponse>(this as JobResponse, _$identity);

  /// Serializes this JobResponse to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as JobResponse;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is JobResponse &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.ok, _this.ok) || other.ok == _this.ok) &&
            (identical(other.job, _this.job) || other.job == _this.job));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as JobResponse;
    return Object.hash(runtimeType, _this.serverTime, _this.seq, _this.ok, _this.job);
  }

  @override
  String toString() {
    final _this = this as JobResponse;
    return 'JobResponse(serverTime: ${_this.serverTime}, seq: ${_this.seq}, ok: ${_this.ok}, job: ${_this.job})';
  }
}

/// @nodoc
abstract mixin class $JobResponseCopyWith<$Res> {
  factory $JobResponseCopyWith(JobResponse value, $Res Function(JobResponse) _then) = _$JobResponseCopyWithImpl;
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, AdminJob job});

  $AdminJobCopyWith<$Res> get job;
}

/// @nodoc
class _$JobResponseCopyWithImpl<$Res> implements $JobResponseCopyWith<$Res> {
  _$JobResponseCopyWithImpl(this._self, this._then);

  final JobResponse _self;
  final $Res Function(JobResponse) _then;

  /// Create a copy of JobResponse
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? serverTime = null, Object? seq = null, Object? ok = null, Object? job = null}) {
    return _then(
      JobResponse(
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
                  as AdminJob,
      ),
    );
  }

  /// Create a copy of JobResponse
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AdminJobCopyWith<$Res> get job {
    return $AdminJobCopyWith<$Res>(_self.job, (value) {
      return _then(_self.copyWith(job: value));
    });
  }
}

/// Adds pattern-matching-related methods to [JobResponse].
extension JobResponsePatterns on JobResponse {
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
    TResult Function(_JobResponse value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _JobResponse() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_JobResponse value) $default) {
    final _that = this;
    switch (_that) {
      case _JobResponse():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_JobResponse value)? $default) {
    final _that = this;
    switch (_that) {
      case _JobResponse() when $default != null:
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
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, AdminJob job)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _JobResponse() when $default != null:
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
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, AdminJob job)
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _JobResponse():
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
    TResult? Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, AdminJob job)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _JobResponse() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.job);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _JobResponse implements JobResponse {
  const _JobResponse({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.ok,
    required this.job,
  });
  factory _JobResponse.fromJson(Map<String, dynamic> json) => _$JobResponseFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool ok;
  @override
  final AdminJob job;

  /// Create a copy of JobResponse
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$JobResponseCopyWith<_JobResponse> get copyWith => __$JobResponseCopyWithImpl<_JobResponse>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$JobResponseToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _JobResponse &&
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
    return 'JobResponse(serverTime: $serverTime, seq: $seq, ok: $ok, job: $job)';
  }
}

/// @nodoc
abstract mixin class _$JobResponseCopyWith<$Res> implements $JobResponseCopyWith<$Res> {
  factory _$JobResponseCopyWith(_JobResponse value, $Res Function(_JobResponse) _then) = __$JobResponseCopyWithImpl;
  @override
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, AdminJob job});

  @override
  $AdminJobCopyWith<$Res> get job;
}

/// @nodoc
class __$JobResponseCopyWithImpl<$Res> implements _$JobResponseCopyWith<$Res> {
  __$JobResponseCopyWithImpl(this._self, this._then);

  final _JobResponse _self;
  final $Res Function(_JobResponse) _then;

  /// Create a copy of JobResponse
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? serverTime = null, Object? seq = null, Object? ok = null, Object? job = null}) {
    return _then(
      _JobResponse(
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
                  as AdminJob,
      ),
    );
  }

  /// Create a copy of JobResponse
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AdminJobCopyWith<$Res> get job {
    return $AdminJobCopyWith<$Res>(_self.job, (value) {
      return _then(_self.copyWith(job: value));
    });
  }
}

/// @nodoc
mixin _$JobList {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  List<AdminJob> get jobs;

  /// Create a copy of JobList
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $JobListCopyWith<JobList> get copyWith => _$JobListCopyWithImpl<JobList>(this as JobList, _$identity);

  /// Serializes this JobList to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as JobList;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is JobList &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            const DeepCollectionEquality().equals(other.jobs, _this.jobs));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as JobList;
    return Object.hash(runtimeType, _this.serverTime, _this.seq, const DeepCollectionEquality().hash(_this.jobs));
  }

  @override
  String toString() {
    final _this = this as JobList;
    return 'JobList(serverTime: ${_this.serverTime}, seq: ${_this.seq}, jobs: ${_this.jobs})';
  }
}

/// @nodoc
abstract mixin class $JobListCopyWith<$Res> {
  factory $JobListCopyWith(JobList value, $Res Function(JobList) _then) = _$JobListCopyWithImpl;
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<AdminJob> jobs});
}

/// @nodoc
class _$JobListCopyWithImpl<$Res> implements $JobListCopyWith<$Res> {
  _$JobListCopyWithImpl(this._self, this._then);

  final JobList _self;
  final $Res Function(JobList) _then;

  /// Create a copy of JobList
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? serverTime = null, Object? seq = null, Object? jobs = null}) {
    return _then(
      JobList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        jobs: null == jobs
            ? _self.jobs
            : jobs // ignore: cast_nullable_to_non_nullable
                  as List<AdminJob>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [JobList].
extension JobListPatterns on JobList {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_JobList value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _JobList() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_JobList value) $default) {
    final _that = this;
    switch (_that) {
      case _JobList():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_JobList value)? $default) {
    final _that = this;
    switch (_that) {
      case _JobList() when $default != null:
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
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<AdminJob> jobs)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _JobList() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.jobs);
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
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<AdminJob> jobs) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _JobList():
        return $default(_that.serverTime, _that.seq, _that.jobs);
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
    TResult? Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<AdminJob> jobs)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _JobList() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.jobs);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _JobList implements JobList {
  const _JobList({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    List<AdminJob> jobs = const <AdminJob>[],
  }) : _jobs = jobs;
  factory _JobList.fromJson(Map<String, dynamic> json) => _$JobListFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  final List<AdminJob> _jobs;
  @override
  @JsonKey()
  List<AdminJob> get jobs {
    if (_jobs is EqualUnmodifiableListView) return _jobs;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_jobs);
  }

  /// Create a copy of JobList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$JobListCopyWith<_JobList> get copyWith => __$JobListCopyWithImpl<_JobList>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$JobListToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _JobList &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            const DeepCollectionEquality().equals(other.jobs, _jobs));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, const DeepCollectionEquality().hash(_jobs));
  }

  @override
  String toString() {
    return 'JobList(serverTime: $serverTime, seq: $seq, jobs: $jobs)';
  }
}

/// @nodoc
abstract mixin class _$JobListCopyWith<$Res> implements $JobListCopyWith<$Res> {
  factory _$JobListCopyWith(_JobList value, $Res Function(_JobList) _then) = __$JobListCopyWithImpl;
  @override
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<AdminJob> jobs});
}

/// @nodoc
class __$JobListCopyWithImpl<$Res> implements _$JobListCopyWith<$Res> {
  __$JobListCopyWithImpl(this._self, this._then);

  final _JobList _self;
  final $Res Function(_JobList) _then;

  /// Create a copy of JobList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? serverTime = null, Object? seq = null, Object? jobs = null}) {
    return _then(
      _JobList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        jobs: null == jobs
            ? _self._jobs
            : jobs // ignore: cast_nullable_to_non_nullable
                  as List<AdminJob>,
      ),
    );
  }
}

/// @nodoc
mixin _$CancelJobRequest {
  bool get confirm;

  /// Create a copy of CancelJobRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $CancelJobRequestCopyWith<CancelJobRequest> get copyWith =>
      _$CancelJobRequestCopyWithImpl<CancelJobRequest>(this as CancelJobRequest, _$identity);

  /// Serializes this CancelJobRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as CancelJobRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is CancelJobRequest &&
            (identical(other.confirm, _this.confirm) || other.confirm == _this.confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as CancelJobRequest;
    return Object.hash(runtimeType, _this.confirm);
  }

  @override
  String toString() {
    final _this = this as CancelJobRequest;
    return 'CancelJobRequest(confirm: ${_this.confirm})';
  }
}

/// @nodoc
abstract mixin class $CancelJobRequestCopyWith<$Res> {
  factory $CancelJobRequestCopyWith(CancelJobRequest value, $Res Function(CancelJobRequest) _then) =
      _$CancelJobRequestCopyWithImpl;
  @useResult
  $Res call({bool confirm});
}

/// @nodoc
class _$CancelJobRequestCopyWithImpl<$Res> implements $CancelJobRequestCopyWith<$Res> {
  _$CancelJobRequestCopyWithImpl(this._self, this._then);

  final CancelJobRequest _self;
  final $Res Function(CancelJobRequest) _then;

  /// Create a copy of CancelJobRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? confirm = null}) {
    return _then(
      CancelJobRequest(
        confirm: null == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [CancelJobRequest].
extension CancelJobRequestPatterns on CancelJobRequest {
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
    TResult Function(_CancelJobRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CancelJobRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_CancelJobRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _CancelJobRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_CancelJobRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _CancelJobRequest() when $default != null:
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
  TResult maybeWhen<TResult extends Object?>(TResult Function(bool confirm)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _CancelJobRequest() when $default != null:
        return $default(_that.confirm);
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
  TResult when<TResult extends Object?>(TResult Function(bool confirm) $default) {
    final _that = this;
    switch (_that) {
      case _CancelJobRequest():
        return $default(_that.confirm);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(bool confirm)? $default) {
    final _that = this;
    switch (_that) {
      case _CancelJobRequest() when $default != null:
        return $default(_that.confirm);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _CancelJobRequest implements CancelJobRequest {
  const _CancelJobRequest({this.confirm = true});
  factory _CancelJobRequest.fromJson(Map<String, dynamic> json) => _$CancelJobRequestFromJson(json);

  @override
  @JsonKey()
  final bool confirm;

  /// Create a copy of CancelJobRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$CancelJobRequestCopyWith<_CancelJobRequest> get copyWith =>
      __$CancelJobRequestCopyWithImpl<_CancelJobRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$CancelJobRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _CancelJobRequest &&
            (identical(other.confirm, confirm) || other.confirm == confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, confirm);
  }

  @override
  String toString() {
    return 'CancelJobRequest(confirm: $confirm)';
  }
}

/// @nodoc
abstract mixin class _$CancelJobRequestCopyWith<$Res> implements $CancelJobRequestCopyWith<$Res> {
  factory _$CancelJobRequestCopyWith(_CancelJobRequest value, $Res Function(_CancelJobRequest) _then) =
      __$CancelJobRequestCopyWithImpl;
  @override
  @useResult
  $Res call({bool confirm});
}

/// @nodoc
class __$CancelJobRequestCopyWithImpl<$Res> implements _$CancelJobRequestCopyWith<$Res> {
  __$CancelJobRequestCopyWithImpl(this._self, this._then);

  final _CancelJobRequest _self;
  final $Res Function(_CancelJobRequest) _then;

  /// Create a copy of CancelJobRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? confirm = null}) {
    return _then(
      _CancelJobRequest(
        confirm: null == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// @nodoc
mixin _$RestartBoxRequest {
  bool get confirm;

  /// Create a copy of RestartBoxRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $RestartBoxRequestCopyWith<RestartBoxRequest> get copyWith =>
      _$RestartBoxRequestCopyWithImpl<RestartBoxRequest>(this as RestartBoxRequest, _$identity);

  /// Serializes this RestartBoxRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as RestartBoxRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is RestartBoxRequest &&
            (identical(other.confirm, _this.confirm) || other.confirm == _this.confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as RestartBoxRequest;
    return Object.hash(runtimeType, _this.confirm);
  }

  @override
  String toString() {
    final _this = this as RestartBoxRequest;
    return 'RestartBoxRequest(confirm: ${_this.confirm})';
  }
}

/// @nodoc
abstract mixin class $RestartBoxRequestCopyWith<$Res> {
  factory $RestartBoxRequestCopyWith(RestartBoxRequest value, $Res Function(RestartBoxRequest) _then) =
      _$RestartBoxRequestCopyWithImpl;
  @useResult
  $Res call({bool confirm});
}

/// @nodoc
class _$RestartBoxRequestCopyWithImpl<$Res> implements $RestartBoxRequestCopyWith<$Res> {
  _$RestartBoxRequestCopyWithImpl(this._self, this._then);

  final RestartBoxRequest _self;
  final $Res Function(RestartBoxRequest) _then;

  /// Create a copy of RestartBoxRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? confirm = null}) {
    return _then(
      RestartBoxRequest(
        confirm: null == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [RestartBoxRequest].
extension RestartBoxRequestPatterns on RestartBoxRequest {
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
    TResult Function(_RestartBoxRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _RestartBoxRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_RestartBoxRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _RestartBoxRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_RestartBoxRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _RestartBoxRequest() when $default != null:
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
  TResult maybeWhen<TResult extends Object?>(TResult Function(bool confirm)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _RestartBoxRequest() when $default != null:
        return $default(_that.confirm);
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
  TResult when<TResult extends Object?>(TResult Function(bool confirm) $default) {
    final _that = this;
    switch (_that) {
      case _RestartBoxRequest():
        return $default(_that.confirm);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(bool confirm)? $default) {
    final _that = this;
    switch (_that) {
      case _RestartBoxRequest() when $default != null:
        return $default(_that.confirm);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _RestartBoxRequest implements RestartBoxRequest {
  const _RestartBoxRequest({this.confirm = true});
  factory _RestartBoxRequest.fromJson(Map<String, dynamic> json) => _$RestartBoxRequestFromJson(json);

  @override
  @JsonKey()
  final bool confirm;

  /// Create a copy of RestartBoxRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$RestartBoxRequestCopyWith<_RestartBoxRequest> get copyWith =>
      __$RestartBoxRequestCopyWithImpl<_RestartBoxRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$RestartBoxRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _RestartBoxRequest &&
            (identical(other.confirm, confirm) || other.confirm == confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, confirm);
  }

  @override
  String toString() {
    return 'RestartBoxRequest(confirm: $confirm)';
  }
}

/// @nodoc
abstract mixin class _$RestartBoxRequestCopyWith<$Res> implements $RestartBoxRequestCopyWith<$Res> {
  factory _$RestartBoxRequestCopyWith(_RestartBoxRequest value, $Res Function(_RestartBoxRequest) _then) =
      __$RestartBoxRequestCopyWithImpl;
  @override
  @useResult
  $Res call({bool confirm});
}

/// @nodoc
class __$RestartBoxRequestCopyWithImpl<$Res> implements _$RestartBoxRequestCopyWith<$Res> {
  __$RestartBoxRequestCopyWithImpl(this._self, this._then);

  final _RestartBoxRequest _self;
  final $Res Function(_RestartBoxRequest) _then;

  /// Create a copy of RestartBoxRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? confirm = null}) {
    return _then(
      _RestartBoxRequest(
        confirm: null == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// @nodoc
mixin _$StackProject {
  String get path;
  String? get repo;
  String? get part;
  String? get worktree;
  String? get recipe;
  bool get trusted;
  bool get built;
  bool get agentActive;
  bool get orphan;

  /// Create a copy of StackProject
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $StackProjectCopyWith<StackProject> get copyWith =>
      _$StackProjectCopyWithImpl<StackProject>(this as StackProject, _$identity);

  /// Serializes this StackProject to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as StackProject;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is StackProject &&
            (identical(other.path, _this.path) || other.path == _this.path) &&
            (identical(other.repo, _this.repo) || other.repo == _this.repo) &&
            (identical(other.part, _this.part) || other.part == _this.part) &&
            (identical(other.worktree, _this.worktree) || other.worktree == _this.worktree) &&
            (identical(other.recipe, _this.recipe) || other.recipe == _this.recipe) &&
            (identical(other.trusted, _this.trusted) || other.trusted == _this.trusted) &&
            (identical(other.built, _this.built) || other.built == _this.built) &&
            (identical(other.agentActive, _this.agentActive) || other.agentActive == _this.agentActive) &&
            (identical(other.orphan, _this.orphan) || other.orphan == _this.orphan));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as StackProject;
    return Object.hash(
      runtimeType,
      _this.path,
      _this.repo,
      _this.part,
      _this.worktree,
      _this.recipe,
      _this.trusted,
      _this.built,
      _this.agentActive,
      _this.orphan,
    );
  }

  @override
  String toString() {
    final _this = this as StackProject;
    return 'StackProject(path: ${_this.path}, repo: ${_this.repo}, part: ${_this.part}, worktree: ${_this.worktree}, recipe: ${_this.recipe}, trusted: ${_this.trusted}, built: ${_this.built}, agentActive: ${_this.agentActive}, orphan: ${_this.orphan})';
  }
}

/// @nodoc
abstract mixin class $StackProjectCopyWith<$Res> {
  factory $StackProjectCopyWith(StackProject value, $Res Function(StackProject) _then) = _$StackProjectCopyWithImpl;
  @useResult
  $Res call({
    String path,
    String? repo,
    String? part,
    String? worktree,
    String? recipe,
    bool trusted,
    bool built,
    bool agentActive,
    bool orphan,
  });
}

/// @nodoc
class _$StackProjectCopyWithImpl<$Res> implements $StackProjectCopyWith<$Res> {
  _$StackProjectCopyWithImpl(this._self, this._then);

  final StackProject _self;
  final $Res Function(StackProject) _then;

  /// Create a copy of StackProject
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? path = null,
    Object? repo = freezed,
    Object? part = freezed,
    Object? worktree = freezed,
    Object? recipe = freezed,
    Object? trusted = null,
    Object? built = null,
    Object? agentActive = null,
    Object? orphan = null,
  }) {
    return _then(
      StackProject(
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        repo: freezed == repo
            ? _self.repo
            : repo // ignore: cast_nullable_to_non_nullable
                  as String?,
        part: freezed == part
            ? _self.part
            : part // ignore: cast_nullable_to_non_nullable
                  as String?,
        worktree: freezed == worktree
            ? _self.worktree
            : worktree // ignore: cast_nullable_to_non_nullable
                  as String?,
        recipe: freezed == recipe
            ? _self.recipe
            : recipe // ignore: cast_nullable_to_non_nullable
                  as String?,
        trusted: null == trusted
            ? _self.trusted
            : trusted // ignore: cast_nullable_to_non_nullable
                  as bool,
        built: null == built
            ? _self.built
            : built // ignore: cast_nullable_to_non_nullable
                  as bool,
        agentActive: null == agentActive
            ? _self.agentActive
            : agentActive // ignore: cast_nullable_to_non_nullable
                  as bool,
        orphan: null == orphan
            ? _self.orphan
            : orphan // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [StackProject].
extension StackProjectPatterns on StackProject {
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
    TResult Function(_StackProject value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _StackProject() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_StackProject value) $default) {
    final _that = this;
    switch (_that) {
      case _StackProject():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_StackProject value)? $default) {
    final _that = this;
    switch (_that) {
      case _StackProject() when $default != null:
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
      String? repo,
      String? part,
      String? worktree,
      String? recipe,
      bool trusted,
      bool built,
      bool agentActive,
      bool orphan,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _StackProject() when $default != null:
        return $default(
          _that.path,
          _that.repo,
          _that.part,
          _that.worktree,
          _that.recipe,
          _that.trusted,
          _that.built,
          _that.agentActive,
          _that.orphan,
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
      String path,
      String? repo,
      String? part,
      String? worktree,
      String? recipe,
      bool trusted,
      bool built,
      bool agentActive,
      bool orphan,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _StackProject():
        return $default(
          _that.path,
          _that.repo,
          _that.part,
          _that.worktree,
          _that.recipe,
          _that.trusted,
          _that.built,
          _that.agentActive,
          _that.orphan,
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
      String path,
      String? repo,
      String? part,
      String? worktree,
      String? recipe,
      bool trusted,
      bool built,
      bool agentActive,
      bool orphan,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _StackProject() when $default != null:
        return $default(
          _that.path,
          _that.repo,
          _that.part,
          _that.worktree,
          _that.recipe,
          _that.trusted,
          _that.built,
          _that.agentActive,
          _that.orphan,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _StackProject implements StackProject {
  const _StackProject({
    required this.path,
    this.repo,
    this.part,
    this.worktree,
    this.recipe,
    required this.trusted,
    required this.built,
    required this.agentActive,
    required this.orphan,
  });
  factory _StackProject.fromJson(Map<String, dynamic> json) => _$StackProjectFromJson(json);

  @override
  final String path;
  @override
  final String? repo;
  @override
  final String? part;
  @override
  final String? worktree;
  @override
  final String? recipe;
  @override
  final bool trusted;
  @override
  final bool built;
  @override
  final bool agentActive;
  @override
  final bool orphan;

  /// Create a copy of StackProject
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$StackProjectCopyWith<_StackProject> get copyWith => __$StackProjectCopyWithImpl<_StackProject>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$StackProjectToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _StackProject &&
            (identical(other.path, path) || other.path == path) &&
            (identical(other.repo, repo) || other.repo == repo) &&
            (identical(other.part, part) || other.part == part) &&
            (identical(other.worktree, worktree) || other.worktree == worktree) &&
            (identical(other.recipe, recipe) || other.recipe == recipe) &&
            (identical(other.trusted, trusted) || other.trusted == trusted) &&
            (identical(other.built, built) || other.built == built) &&
            (identical(other.agentActive, agentActive) || other.agentActive == agentActive) &&
            (identical(other.orphan, orphan) || other.orphan == orphan));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, path, repo, part, worktree, recipe, trusted, built, agentActive, orphan);
  }

  @override
  String toString() {
    return 'StackProject(path: $path, repo: $repo, part: $part, worktree: $worktree, recipe: $recipe, trusted: $trusted, built: $built, agentActive: $agentActive, orphan: $orphan)';
  }
}

/// @nodoc
abstract mixin class _$StackProjectCopyWith<$Res> implements $StackProjectCopyWith<$Res> {
  factory _$StackProjectCopyWith(_StackProject value, $Res Function(_StackProject) _then) = __$StackProjectCopyWithImpl;
  @override
  @useResult
  $Res call({
    String path,
    String? repo,
    String? part,
    String? worktree,
    String? recipe,
    bool trusted,
    bool built,
    bool agentActive,
    bool orphan,
  });
}

/// @nodoc
class __$StackProjectCopyWithImpl<$Res> implements _$StackProjectCopyWith<$Res> {
  __$StackProjectCopyWithImpl(this._self, this._then);

  final _StackProject _self;
  final $Res Function(_StackProject) _then;

  /// Create a copy of StackProject
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? path = null,
    Object? repo = freezed,
    Object? part = freezed,
    Object? worktree = freezed,
    Object? recipe = freezed,
    Object? trusted = null,
    Object? built = null,
    Object? agentActive = null,
    Object? orphan = null,
  }) {
    return _then(
      _StackProject(
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        repo: freezed == repo
            ? _self.repo
            : repo // ignore: cast_nullable_to_non_nullable
                  as String?,
        part: freezed == part
            ? _self.part
            : part // ignore: cast_nullable_to_non_nullable
                  as String?,
        worktree: freezed == worktree
            ? _self.worktree
            : worktree // ignore: cast_nullable_to_non_nullable
                  as String?,
        recipe: freezed == recipe
            ? _self.recipe
            : recipe // ignore: cast_nullable_to_non_nullable
                  as String?,
        trusted: null == trusted
            ? _self.trusted
            : trusted // ignore: cast_nullable_to_non_nullable
                  as bool,
        built: null == built
            ? _self.built
            : built // ignore: cast_nullable_to_non_nullable
                  as bool,
        agentActive: null == agentActive
            ? _self.agentActive
            : agentActive // ignore: cast_nullable_to_non_nullable
                  as bool,
        orphan: null == orphan
            ? _self.orphan
            : orphan // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// @nodoc
mixin _$StackList {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get available;
  @JsonKey(unknownEnumValue: StackState.unknown)
  StackState get state;
  String? get nixVersion;
  int? get storeUsedBytes;
  int? get storeFreeBytes;
  int? get reclaimableBytes;
  List<StackProject> get projects;
  AdminJob? get runningJob;

  /// Create a copy of StackList
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $StackListCopyWith<StackList> get copyWith => _$StackListCopyWithImpl<StackList>(this as StackList, _$identity);

  /// Serializes this StackList to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as StackList;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is StackList &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.available, _this.available) || other.available == _this.available) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.nixVersion, _this.nixVersion) || other.nixVersion == _this.nixVersion) &&
            (identical(other.storeUsedBytes, _this.storeUsedBytes) || other.storeUsedBytes == _this.storeUsedBytes) &&
            (identical(other.storeFreeBytes, _this.storeFreeBytes) || other.storeFreeBytes == _this.storeFreeBytes) &&
            (identical(other.reclaimableBytes, _this.reclaimableBytes) ||
                other.reclaimableBytes == _this.reclaimableBytes) &&
            const DeepCollectionEquality().equals(other.projects, _this.projects) &&
            (identical(other.runningJob, _this.runningJob) || other.runningJob == _this.runningJob));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as StackList;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.available,
      _this.state,
      _this.nixVersion,
      _this.storeUsedBytes,
      _this.storeFreeBytes,
      _this.reclaimableBytes,
      const DeepCollectionEquality().hash(_this.projects),
      _this.runningJob,
    );
  }

  @override
  String toString() {
    final _this = this as StackList;
    return 'StackList(serverTime: ${_this.serverTime}, seq: ${_this.seq}, available: ${_this.available}, state: ${_this.state}, nixVersion: ${_this.nixVersion}, storeUsedBytes: ${_this.storeUsedBytes}, storeFreeBytes: ${_this.storeFreeBytes}, reclaimableBytes: ${_this.reclaimableBytes}, projects: ${_this.projects}, runningJob: ${_this.runningJob})';
  }
}

/// @nodoc
abstract mixin class $StackListCopyWith<$Res> {
  factory $StackListCopyWith(StackList value, $Res Function(StackList) _then) = _$StackListCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool available,
    @JsonKey(unknownEnumValue: StackState.unknown) StackState state,
    String? nixVersion,
    int? storeUsedBytes,
    int? storeFreeBytes,
    int? reclaimableBytes,
    List<StackProject> projects,
    AdminJob? runningJob,
  });

  $AdminJobCopyWith<$Res>? get runningJob;
}

/// @nodoc
class _$StackListCopyWithImpl<$Res> implements $StackListCopyWith<$Res> {
  _$StackListCopyWithImpl(this._self, this._then);

  final StackList _self;
  final $Res Function(StackList) _then;

  /// Create a copy of StackList
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? available = null,
    Object? state = null,
    Object? nixVersion = freezed,
    Object? storeUsedBytes = freezed,
    Object? storeFreeBytes = freezed,
    Object? reclaimableBytes = freezed,
    Object? projects = null,
    Object? runningJob = freezed,
  }) {
    return _then(
      StackList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        available: null == available
            ? _self.available
            : available // ignore: cast_nullable_to_non_nullable
                  as bool,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as StackState,
        nixVersion: freezed == nixVersion
            ? _self.nixVersion
            : nixVersion // ignore: cast_nullable_to_non_nullable
                  as String?,
        storeUsedBytes: freezed == storeUsedBytes
            ? _self.storeUsedBytes
            : storeUsedBytes // ignore: cast_nullable_to_non_nullable
                  as int?,
        storeFreeBytes: freezed == storeFreeBytes
            ? _self.storeFreeBytes
            : storeFreeBytes // ignore: cast_nullable_to_non_nullable
                  as int?,
        reclaimableBytes: freezed == reclaimableBytes
            ? _self.reclaimableBytes
            : reclaimableBytes // ignore: cast_nullable_to_non_nullable
                  as int?,
        projects: null == projects
            ? _self.projects
            : projects // ignore: cast_nullable_to_non_nullable
                  as List<StackProject>,
        runningJob: freezed == runningJob
            ? _self.runningJob
            : runningJob // ignore: cast_nullable_to_non_nullable
                  as AdminJob?,
      ),
    );
  }

  /// Create a copy of StackList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AdminJobCopyWith<$Res>? get runningJob {
    if (_self.runningJob == null) {
      return null;
    }

    return $AdminJobCopyWith<$Res>(_self.runningJob!, (value) {
      return _then(_self.copyWith(runningJob: value));
    });
  }
}

/// Adds pattern-matching-related methods to [StackList].
extension StackListPatterns on StackList {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_StackList value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _StackList() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_StackList value) $default) {
    final _that = this;
    switch (_that) {
      case _StackList():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_StackList value)? $default) {
    final _that = this;
    switch (_that) {
      case _StackList() when $default != null:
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
      bool available,
      @JsonKey(unknownEnumValue: StackState.unknown) StackState state,
      String? nixVersion,
      int? storeUsedBytes,
      int? storeFreeBytes,
      int? reclaimableBytes,
      List<StackProject> projects,
      AdminJob? runningJob,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _StackList() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.available,
          _that.state,
          _that.nixVersion,
          _that.storeUsedBytes,
          _that.storeFreeBytes,
          _that.reclaimableBytes,
          _that.projects,
          _that.runningJob,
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
      bool available,
      @JsonKey(unknownEnumValue: StackState.unknown) StackState state,
      String? nixVersion,
      int? storeUsedBytes,
      int? storeFreeBytes,
      int? reclaimableBytes,
      List<StackProject> projects,
      AdminJob? runningJob,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _StackList():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.available,
          _that.state,
          _that.nixVersion,
          _that.storeUsedBytes,
          _that.storeFreeBytes,
          _that.reclaimableBytes,
          _that.projects,
          _that.runningJob,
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
      bool available,
      @JsonKey(unknownEnumValue: StackState.unknown) StackState state,
      String? nixVersion,
      int? storeUsedBytes,
      int? storeFreeBytes,
      int? reclaimableBytes,
      List<StackProject> projects,
      AdminJob? runningJob,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _StackList() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.available,
          _that.state,
          _that.nixVersion,
          _that.storeUsedBytes,
          _that.storeFreeBytes,
          _that.reclaimableBytes,
          _that.projects,
          _that.runningJob,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _StackList implements StackList {
  const _StackList({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.available,
    @JsonKey(unknownEnumValue: StackState.unknown) required this.state,
    this.nixVersion,
    this.storeUsedBytes,
    this.storeFreeBytes,
    this.reclaimableBytes,
    List<StackProject> projects = const <StackProject>[],
    this.runningJob,
  }) : _projects = projects;
  factory _StackList.fromJson(Map<String, dynamic> json) => _$StackListFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool available;
  @override
  @JsonKey(unknownEnumValue: StackState.unknown)
  final StackState state;
  @override
  final String? nixVersion;
  @override
  final int? storeUsedBytes;
  @override
  final int? storeFreeBytes;
  @override
  final int? reclaimableBytes;
  final List<StackProject> _projects;
  @override
  @JsonKey()
  List<StackProject> get projects {
    if (_projects is EqualUnmodifiableListView) return _projects;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_projects);
  }

  @override
  final AdminJob? runningJob;

  /// Create a copy of StackList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$StackListCopyWith<_StackList> get copyWith => __$StackListCopyWithImpl<_StackList>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$StackListToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _StackList &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.available, available) || other.available == available) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.nixVersion, nixVersion) || other.nixVersion == nixVersion) &&
            (identical(other.storeUsedBytes, storeUsedBytes) || other.storeUsedBytes == storeUsedBytes) &&
            (identical(other.storeFreeBytes, storeFreeBytes) || other.storeFreeBytes == storeFreeBytes) &&
            (identical(other.reclaimableBytes, reclaimableBytes) || other.reclaimableBytes == reclaimableBytes) &&
            const DeepCollectionEquality().equals(other.projects, _projects) &&
            (identical(other.runningJob, runningJob) || other.runningJob == runningJob));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      serverTime,
      seq,
      available,
      state,
      nixVersion,
      storeUsedBytes,
      storeFreeBytes,
      reclaimableBytes,
      const DeepCollectionEquality().hash(_projects),
      runningJob,
    );
  }

  @override
  String toString() {
    return 'StackList(serverTime: $serverTime, seq: $seq, available: $available, state: $state, nixVersion: $nixVersion, storeUsedBytes: $storeUsedBytes, storeFreeBytes: $storeFreeBytes, reclaimableBytes: $reclaimableBytes, projects: $projects, runningJob: $runningJob)';
  }
}

/// @nodoc
abstract mixin class _$StackListCopyWith<$Res> implements $StackListCopyWith<$Res> {
  factory _$StackListCopyWith(_StackList value, $Res Function(_StackList) _then) = __$StackListCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool available,
    @JsonKey(unknownEnumValue: StackState.unknown) StackState state,
    String? nixVersion,
    int? storeUsedBytes,
    int? storeFreeBytes,
    int? reclaimableBytes,
    List<StackProject> projects,
    AdminJob? runningJob,
  });

  @override
  $AdminJobCopyWith<$Res>? get runningJob;
}

/// @nodoc
class __$StackListCopyWithImpl<$Res> implements _$StackListCopyWith<$Res> {
  __$StackListCopyWithImpl(this._self, this._then);

  final _StackList _self;
  final $Res Function(_StackList) _then;

  /// Create a copy of StackList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? available = null,
    Object? state = null,
    Object? nixVersion = freezed,
    Object? storeUsedBytes = freezed,
    Object? storeFreeBytes = freezed,
    Object? reclaimableBytes = freezed,
    Object? projects = null,
    Object? runningJob = freezed,
  }) {
    return _then(
      _StackList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        available: null == available
            ? _self.available
            : available // ignore: cast_nullable_to_non_nullable
                  as bool,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as StackState,
        nixVersion: freezed == nixVersion
            ? _self.nixVersion
            : nixVersion // ignore: cast_nullable_to_non_nullable
                  as String?,
        storeUsedBytes: freezed == storeUsedBytes
            ? _self.storeUsedBytes
            : storeUsedBytes // ignore: cast_nullable_to_non_nullable
                  as int?,
        storeFreeBytes: freezed == storeFreeBytes
            ? _self.storeFreeBytes
            : storeFreeBytes // ignore: cast_nullable_to_non_nullable
                  as int?,
        reclaimableBytes: freezed == reclaimableBytes
            ? _self.reclaimableBytes
            : reclaimableBytes // ignore: cast_nullable_to_non_nullable
                  as int?,
        projects: null == projects
            ? _self._projects
            : projects // ignore: cast_nullable_to_non_nullable
                  as List<StackProject>,
        runningJob: freezed == runningJob
            ? _self.runningJob
            : runningJob // ignore: cast_nullable_to_non_nullable
                  as AdminJob?,
      ),
    );
  }

  /// Create a copy of StackList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AdminJobCopyWith<$Res>? get runningJob {
    if (_self.runningJob == null) {
      return null;
    }

    return $AdminJobCopyWith<$Res>(_self.runningJob!, (value) {
      return _then(_self.copyWith(runningJob: value));
    });
  }
}

/// @nodoc
mixin _$StackProjectRequest {
  String get path;
  @JsonKey(unknownEnumValue: StackProjectAction.unknown)
  StackProjectAction get action;

  /// Create a copy of StackProjectRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $StackProjectRequestCopyWith<StackProjectRequest> get copyWith =>
      _$StackProjectRequestCopyWithImpl<StackProjectRequest>(this as StackProjectRequest, _$identity);

  /// Serializes this StackProjectRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as StackProjectRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is StackProjectRequest &&
            (identical(other.path, _this.path) || other.path == _this.path) &&
            (identical(other.action, _this.action) || other.action == _this.action));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as StackProjectRequest;
    return Object.hash(runtimeType, _this.path, _this.action);
  }

  @override
  String toString() {
    final _this = this as StackProjectRequest;
    return 'StackProjectRequest(path: ${_this.path}, action: ${_this.action})';
  }
}

/// @nodoc
abstract mixin class $StackProjectRequestCopyWith<$Res> {
  factory $StackProjectRequestCopyWith(StackProjectRequest value, $Res Function(StackProjectRequest) _then) =
      _$StackProjectRequestCopyWithImpl;
  @useResult
  $Res call({String path, @JsonKey(unknownEnumValue: StackProjectAction.unknown) StackProjectAction action});
}

/// @nodoc
class _$StackProjectRequestCopyWithImpl<$Res> implements $StackProjectRequestCopyWith<$Res> {
  _$StackProjectRequestCopyWithImpl(this._self, this._then);

  final StackProjectRequest _self;
  final $Res Function(StackProjectRequest) _then;

  /// Create a copy of StackProjectRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? path = null, Object? action = null}) {
    return _then(
      StackProjectRequest(
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as StackProjectAction,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [StackProjectRequest].
extension StackProjectRequestPatterns on StackProjectRequest {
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
    TResult Function(_StackProjectRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _StackProjectRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_StackProjectRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _StackProjectRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_StackProjectRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _StackProjectRequest() when $default != null:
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
    TResult Function(String path, @JsonKey(unknownEnumValue: StackProjectAction.unknown) StackProjectAction action)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _StackProjectRequest() when $default != null:
        return $default(_that.path, _that.action);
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
    TResult Function(String path, @JsonKey(unknownEnumValue: StackProjectAction.unknown) StackProjectAction action)
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _StackProjectRequest():
        return $default(_that.path, _that.action);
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
    TResult? Function(String path, @JsonKey(unknownEnumValue: StackProjectAction.unknown) StackProjectAction action)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _StackProjectRequest() when $default != null:
        return $default(_that.path, _that.action);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _StackProjectRequest implements StackProjectRequest {
  const _StackProjectRequest({
    required this.path,
    @JsonKey(unknownEnumValue: StackProjectAction.unknown) required this.action,
  });
  factory _StackProjectRequest.fromJson(Map<String, dynamic> json) => _$StackProjectRequestFromJson(json);

  @override
  final String path;
  @override
  @JsonKey(unknownEnumValue: StackProjectAction.unknown)
  final StackProjectAction action;

  /// Create a copy of StackProjectRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$StackProjectRequestCopyWith<_StackProjectRequest> get copyWith =>
      __$StackProjectRequestCopyWithImpl<_StackProjectRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$StackProjectRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _StackProjectRequest &&
            (identical(other.path, path) || other.path == path) &&
            (identical(other.action, action) || other.action == action));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, path, action);
  }

  @override
  String toString() {
    return 'StackProjectRequest(path: $path, action: $action)';
  }
}

/// @nodoc
abstract mixin class _$StackProjectRequestCopyWith<$Res> implements $StackProjectRequestCopyWith<$Res> {
  factory _$StackProjectRequestCopyWith(_StackProjectRequest value, $Res Function(_StackProjectRequest) _then) =
      __$StackProjectRequestCopyWithImpl;
  @override
  @useResult
  $Res call({String path, @JsonKey(unknownEnumValue: StackProjectAction.unknown) StackProjectAction action});
}

/// @nodoc
class __$StackProjectRequestCopyWithImpl<$Res> implements _$StackProjectRequestCopyWith<$Res> {
  __$StackProjectRequestCopyWithImpl(this._self, this._then);

  final _StackProjectRequest _self;
  final $Res Function(_StackProjectRequest) _then;

  /// Create a copy of StackProjectRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? path = null, Object? action = null}) {
    return _then(
      _StackProjectRequest(
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as StackProjectAction,
      ),
    );
  }
}

/// @nodoc
mixin _$StackGcRequest {
  bool get confirm;

  /// Create a copy of StackGcRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $StackGcRequestCopyWith<StackGcRequest> get copyWith =>
      _$StackGcRequestCopyWithImpl<StackGcRequest>(this as StackGcRequest, _$identity);

  /// Serializes this StackGcRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as StackGcRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is StackGcRequest &&
            (identical(other.confirm, _this.confirm) || other.confirm == _this.confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as StackGcRequest;
    return Object.hash(runtimeType, _this.confirm);
  }

  @override
  String toString() {
    final _this = this as StackGcRequest;
    return 'StackGcRequest(confirm: ${_this.confirm})';
  }
}

/// @nodoc
abstract mixin class $StackGcRequestCopyWith<$Res> {
  factory $StackGcRequestCopyWith(StackGcRequest value, $Res Function(StackGcRequest) _then) =
      _$StackGcRequestCopyWithImpl;
  @useResult
  $Res call({bool confirm});
}

/// @nodoc
class _$StackGcRequestCopyWithImpl<$Res> implements $StackGcRequestCopyWith<$Res> {
  _$StackGcRequestCopyWithImpl(this._self, this._then);

  final StackGcRequest _self;
  final $Res Function(StackGcRequest) _then;

  /// Create a copy of StackGcRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? confirm = null}) {
    return _then(
      StackGcRequest(
        confirm: null == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [StackGcRequest].
extension StackGcRequestPatterns on StackGcRequest {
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
    TResult Function(_StackGcRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _StackGcRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_StackGcRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _StackGcRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_StackGcRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _StackGcRequest() when $default != null:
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
  TResult maybeWhen<TResult extends Object?>(TResult Function(bool confirm)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _StackGcRequest() when $default != null:
        return $default(_that.confirm);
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
  TResult when<TResult extends Object?>(TResult Function(bool confirm) $default) {
    final _that = this;
    switch (_that) {
      case _StackGcRequest():
        return $default(_that.confirm);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(bool confirm)? $default) {
    final _that = this;
    switch (_that) {
      case _StackGcRequest() when $default != null:
        return $default(_that.confirm);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _StackGcRequest implements StackGcRequest {
  const _StackGcRequest({this.confirm = true});
  factory _StackGcRequest.fromJson(Map<String, dynamic> json) => _$StackGcRequestFromJson(json);

  @override
  @JsonKey()
  final bool confirm;

  /// Create a copy of StackGcRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$StackGcRequestCopyWith<_StackGcRequest> get copyWith =>
      __$StackGcRequestCopyWithImpl<_StackGcRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$StackGcRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _StackGcRequest &&
            (identical(other.confirm, confirm) || other.confirm == confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, confirm);
  }

  @override
  String toString() {
    return 'StackGcRequest(confirm: $confirm)';
  }
}

/// @nodoc
abstract mixin class _$StackGcRequestCopyWith<$Res> implements $StackGcRequestCopyWith<$Res> {
  factory _$StackGcRequestCopyWith(_StackGcRequest value, $Res Function(_StackGcRequest) _then) =
      __$StackGcRequestCopyWithImpl;
  @override
  @useResult
  $Res call({bool confirm});
}

/// @nodoc
class __$StackGcRequestCopyWithImpl<$Res> implements _$StackGcRequestCopyWith<$Res> {
  __$StackGcRequestCopyWithImpl(this._self, this._then);

  final _StackGcRequest _self;
  final $Res Function(_StackGcRequest) _then;

  /// Create a copy of StackGcRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? confirm = null}) {
    return _then(
      _StackGcRequest(
        confirm: null == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// @nodoc
mixin _$BoxPackage {
  String get name;
  String? get version;
  String? get description;

  /// Create a copy of BoxPackage
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $BoxPackageCopyWith<BoxPackage> get copyWith => _$BoxPackageCopyWithImpl<BoxPackage>(this as BoxPackage, _$identity);

  /// Serializes this BoxPackage to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as BoxPackage;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is BoxPackage &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.version, _this.version) || other.version == _this.version) &&
            (identical(other.description, _this.description) || other.description == _this.description));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as BoxPackage;
    return Object.hash(runtimeType, _this.name, _this.version, _this.description);
  }

  @override
  String toString() {
    final _this = this as BoxPackage;
    return 'BoxPackage(name: ${_this.name}, version: ${_this.version}, description: ${_this.description})';
  }
}

/// @nodoc
abstract mixin class $BoxPackageCopyWith<$Res> {
  factory $BoxPackageCopyWith(BoxPackage value, $Res Function(BoxPackage) _then) = _$BoxPackageCopyWithImpl;
  @useResult
  $Res call({String name, String? version, String? description});
}

/// @nodoc
class _$BoxPackageCopyWithImpl<$Res> implements $BoxPackageCopyWith<$Res> {
  _$BoxPackageCopyWithImpl(this._self, this._then);

  final BoxPackage _self;
  final $Res Function(BoxPackage) _then;

  /// Create a copy of BoxPackage
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? name = null, Object? version = freezed, Object? description = freezed}) {
    return _then(
      BoxPackage(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        version: freezed == version
            ? _self.version
            : version // ignore: cast_nullable_to_non_nullable
                  as String?,
        description: freezed == description
            ? _self.description
            : description // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [BoxPackage].
extension BoxPackagePatterns on BoxPackage {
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
    TResult Function(_BoxPackage value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _BoxPackage() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_BoxPackage value) $default) {
    final _that = this;
    switch (_that) {
      case _BoxPackage():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_BoxPackage value)? $default) {
    final _that = this;
    switch (_that) {
      case _BoxPackage() when $default != null:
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
    TResult Function(String name, String? version, String? description)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _BoxPackage() when $default != null:
        return $default(_that.name, _that.version, _that.description);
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
  TResult when<TResult extends Object?>(TResult Function(String name, String? version, String? description) $default) {
    final _that = this;
    switch (_that) {
      case _BoxPackage():
        return $default(_that.name, _that.version, _that.description);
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
    TResult? Function(String name, String? version, String? description)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BoxPackage() when $default != null:
        return $default(_that.name, _that.version, _that.description);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _BoxPackage implements BoxPackage {
  const _BoxPackage({required this.name, this.version, this.description});
  factory _BoxPackage.fromJson(Map<String, dynamic> json) => _$BoxPackageFromJson(json);

  @override
  final String name;
  @override
  final String? version;
  @override
  final String? description;

  /// Create a copy of BoxPackage
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$BoxPackageCopyWith<_BoxPackage> get copyWith => __$BoxPackageCopyWithImpl<_BoxPackage>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$BoxPackageToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _BoxPackage &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.version, version) || other.version == version) &&
            (identical(other.description, description) || other.description == description));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, name, version, description);
  }

  @override
  String toString() {
    return 'BoxPackage(name: $name, version: $version, description: $description)';
  }
}

/// @nodoc
abstract mixin class _$BoxPackageCopyWith<$Res> implements $BoxPackageCopyWith<$Res> {
  factory _$BoxPackageCopyWith(_BoxPackage value, $Res Function(_BoxPackage) _then) = __$BoxPackageCopyWithImpl;
  @override
  @useResult
  $Res call({String name, String? version, String? description});
}

/// @nodoc
class __$BoxPackageCopyWithImpl<$Res> implements _$BoxPackageCopyWith<$Res> {
  __$BoxPackageCopyWithImpl(this._self, this._then);

  final _BoxPackage _self;
  final $Res Function(_BoxPackage) _then;

  /// Create a copy of BoxPackage
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? name = null, Object? version = freezed, Object? description = freezed}) {
    return _then(
      _BoxPackage(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        version: freezed == version
            ? _self.version
            : version // ignore: cast_nullable_to_non_nullable
                  as String?,
        description: freezed == description
            ? _self.description
            : description // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$PackageList {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get available;
  bool get setUp;
  List<BoxPackage> get packages;
  AdminJob? get runningJob;

  /// Create a copy of PackageList
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PackageListCopyWith<PackageList> get copyWith =>
      _$PackageListCopyWithImpl<PackageList>(this as PackageList, _$identity);

  /// Serializes this PackageList to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as PackageList;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is PackageList &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.available, _this.available) || other.available == _this.available) &&
            (identical(other.setUp, _this.setUp) || other.setUp == _this.setUp) &&
            const DeepCollectionEquality().equals(other.packages, _this.packages) &&
            (identical(other.runningJob, _this.runningJob) || other.runningJob == _this.runningJob));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as PackageList;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.available,
      _this.setUp,
      const DeepCollectionEquality().hash(_this.packages),
      _this.runningJob,
    );
  }

  @override
  String toString() {
    final _this = this as PackageList;
    return 'PackageList(serverTime: ${_this.serverTime}, seq: ${_this.seq}, available: ${_this.available}, setUp: ${_this.setUp}, packages: ${_this.packages}, runningJob: ${_this.runningJob})';
  }
}

/// @nodoc
abstract mixin class $PackageListCopyWith<$Res> {
  factory $PackageListCopyWith(PackageList value, $Res Function(PackageList) _then) = _$PackageListCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool available,
    bool setUp,
    List<BoxPackage> packages,
    AdminJob? runningJob,
  });

  $AdminJobCopyWith<$Res>? get runningJob;
}

/// @nodoc
class _$PackageListCopyWithImpl<$Res> implements $PackageListCopyWith<$Res> {
  _$PackageListCopyWithImpl(this._self, this._then);

  final PackageList _self;
  final $Res Function(PackageList) _then;

  /// Create a copy of PackageList
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? available = null,
    Object? setUp = null,
    Object? packages = null,
    Object? runningJob = freezed,
  }) {
    return _then(
      PackageList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        available: null == available
            ? _self.available
            : available // ignore: cast_nullable_to_non_nullable
                  as bool,
        setUp: null == setUp
            ? _self.setUp
            : setUp // ignore: cast_nullable_to_non_nullable
                  as bool,
        packages: null == packages
            ? _self.packages
            : packages // ignore: cast_nullable_to_non_nullable
                  as List<BoxPackage>,
        runningJob: freezed == runningJob
            ? _self.runningJob
            : runningJob // ignore: cast_nullable_to_non_nullable
                  as AdminJob?,
      ),
    );
  }

  /// Create a copy of PackageList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AdminJobCopyWith<$Res>? get runningJob {
    if (_self.runningJob == null) {
      return null;
    }

    return $AdminJobCopyWith<$Res>(_self.runningJob!, (value) {
      return _then(_self.copyWith(runningJob: value));
    });
  }
}

/// Adds pattern-matching-related methods to [PackageList].
extension PackageListPatterns on PackageList {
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
    TResult Function(_PackageList value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PackageList() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_PackageList value) $default) {
    final _that = this;
    switch (_that) {
      case _PackageList():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_PackageList value)? $default) {
    final _that = this;
    switch (_that) {
      case _PackageList() when $default != null:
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
      bool available,
      bool setUp,
      List<BoxPackage> packages,
      AdminJob? runningJob,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PackageList() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.available, _that.setUp, _that.packages, _that.runningJob);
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
      bool available,
      bool setUp,
      List<BoxPackage> packages,
      AdminJob? runningJob,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PackageList():
        return $default(_that.serverTime, _that.seq, _that.available, _that.setUp, _that.packages, _that.runningJob);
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
      bool available,
      bool setUp,
      List<BoxPackage> packages,
      AdminJob? runningJob,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PackageList() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.available, _that.setUp, _that.packages, _that.runningJob);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _PackageList implements PackageList {
  const _PackageList({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.available,
    required this.setUp,
    List<BoxPackage> packages = const <BoxPackage>[],
    this.runningJob,
  }) : _packages = packages;
  factory _PackageList.fromJson(Map<String, dynamic> json) => _$PackageListFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool available;
  @override
  final bool setUp;
  final List<BoxPackage> _packages;
  @override
  @JsonKey()
  List<BoxPackage> get packages {
    if (_packages is EqualUnmodifiableListView) return _packages;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_packages);
  }

  @override
  final AdminJob? runningJob;

  /// Create a copy of PackageList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PackageListCopyWith<_PackageList> get copyWith => __$PackageListCopyWithImpl<_PackageList>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PackageListToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _PackageList &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.available, available) || other.available == available) &&
            (identical(other.setUp, setUp) || other.setUp == setUp) &&
            const DeepCollectionEquality().equals(other.packages, _packages) &&
            (identical(other.runningJob, runningJob) || other.runningJob == runningJob));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      serverTime,
      seq,
      available,
      setUp,
      const DeepCollectionEquality().hash(_packages),
      runningJob,
    );
  }

  @override
  String toString() {
    return 'PackageList(serverTime: $serverTime, seq: $seq, available: $available, setUp: $setUp, packages: $packages, runningJob: $runningJob)';
  }
}

/// @nodoc
abstract mixin class _$PackageListCopyWith<$Res> implements $PackageListCopyWith<$Res> {
  factory _$PackageListCopyWith(_PackageList value, $Res Function(_PackageList) _then) = __$PackageListCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool available,
    bool setUp,
    List<BoxPackage> packages,
    AdminJob? runningJob,
  });

  @override
  $AdminJobCopyWith<$Res>? get runningJob;
}

/// @nodoc
class __$PackageListCopyWithImpl<$Res> implements _$PackageListCopyWith<$Res> {
  __$PackageListCopyWithImpl(this._self, this._then);

  final _PackageList _self;
  final $Res Function(_PackageList) _then;

  /// Create a copy of PackageList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? available = null,
    Object? setUp = null,
    Object? packages = null,
    Object? runningJob = freezed,
  }) {
    return _then(
      _PackageList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        available: null == available
            ? _self.available
            : available // ignore: cast_nullable_to_non_nullable
                  as bool,
        setUp: null == setUp
            ? _self.setUp
            : setUp // ignore: cast_nullable_to_non_nullable
                  as bool,
        packages: null == packages
            ? _self._packages
            : packages // ignore: cast_nullable_to_non_nullable
                  as List<BoxPackage>,
        runningJob: freezed == runningJob
            ? _self.runningJob
            : runningJob // ignore: cast_nullable_to_non_nullable
                  as AdminJob?,
      ),
    );
  }

  /// Create a copy of PackageList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AdminJobCopyWith<$Res>? get runningJob {
    if (_self.runningJob == null) {
      return null;
    }

    return $AdminJobCopyWith<$Res>(_self.runningJob!, (value) {
      return _then(_self.copyWith(runningJob: value));
    });
  }
}

/// @nodoc
mixin _$PackageSearchHit {
  String get name;
  String? get version;
  String? get description;
  bool get installed;

  /// Create a copy of PackageSearchHit
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PackageSearchHitCopyWith<PackageSearchHit> get copyWith =>
      _$PackageSearchHitCopyWithImpl<PackageSearchHit>(this as PackageSearchHit, _$identity);

  /// Serializes this PackageSearchHit to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as PackageSearchHit;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is PackageSearchHit &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.version, _this.version) || other.version == _this.version) &&
            (identical(other.description, _this.description) || other.description == _this.description) &&
            (identical(other.installed, _this.installed) || other.installed == _this.installed));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as PackageSearchHit;
    return Object.hash(runtimeType, _this.name, _this.version, _this.description, _this.installed);
  }

  @override
  String toString() {
    final _this = this as PackageSearchHit;
    return 'PackageSearchHit(name: ${_this.name}, version: ${_this.version}, description: ${_this.description}, installed: ${_this.installed})';
  }
}

/// @nodoc
abstract mixin class $PackageSearchHitCopyWith<$Res> {
  factory $PackageSearchHitCopyWith(PackageSearchHit value, $Res Function(PackageSearchHit) _then) =
      _$PackageSearchHitCopyWithImpl;
  @useResult
  $Res call({String name, String? version, String? description, bool installed});
}

/// @nodoc
class _$PackageSearchHitCopyWithImpl<$Res> implements $PackageSearchHitCopyWith<$Res> {
  _$PackageSearchHitCopyWithImpl(this._self, this._then);

  final PackageSearchHit _self;
  final $Res Function(PackageSearchHit) _then;

  /// Create a copy of PackageSearchHit
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? name = null, Object? version = freezed, Object? description = freezed, Object? installed = null}) {
    return _then(
      PackageSearchHit(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        version: freezed == version
            ? _self.version
            : version // ignore: cast_nullable_to_non_nullable
                  as String?,
        description: freezed == description
            ? _self.description
            : description // ignore: cast_nullable_to_non_nullable
                  as String?,
        installed: null == installed
            ? _self.installed
            : installed // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [PackageSearchHit].
extension PackageSearchHitPatterns on PackageSearchHit {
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
    TResult Function(_PackageSearchHit value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PackageSearchHit() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_PackageSearchHit value) $default) {
    final _that = this;
    switch (_that) {
      case _PackageSearchHit():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_PackageSearchHit value)? $default) {
    final _that = this;
    switch (_that) {
      case _PackageSearchHit() when $default != null:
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
    TResult Function(String name, String? version, String? description, bool installed)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PackageSearchHit() when $default != null:
        return $default(_that.name, _that.version, _that.description, _that.installed);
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
    TResult Function(String name, String? version, String? description, bool installed) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PackageSearchHit():
        return $default(_that.name, _that.version, _that.description, _that.installed);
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
    TResult? Function(String name, String? version, String? description, bool installed)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PackageSearchHit() when $default != null:
        return $default(_that.name, _that.version, _that.description, _that.installed);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _PackageSearchHit implements PackageSearchHit {
  const _PackageSearchHit({required this.name, this.version, this.description, required this.installed});
  factory _PackageSearchHit.fromJson(Map<String, dynamic> json) => _$PackageSearchHitFromJson(json);

  @override
  final String name;
  @override
  final String? version;
  @override
  final String? description;
  @override
  final bool installed;

  /// Create a copy of PackageSearchHit
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PackageSearchHitCopyWith<_PackageSearchHit> get copyWith =>
      __$PackageSearchHitCopyWithImpl<_PackageSearchHit>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PackageSearchHitToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _PackageSearchHit &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.version, version) || other.version == version) &&
            (identical(other.description, description) || other.description == description) &&
            (identical(other.installed, installed) || other.installed == installed));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, name, version, description, installed);
  }

  @override
  String toString() {
    return 'PackageSearchHit(name: $name, version: $version, description: $description, installed: $installed)';
  }
}

/// @nodoc
abstract mixin class _$PackageSearchHitCopyWith<$Res> implements $PackageSearchHitCopyWith<$Res> {
  factory _$PackageSearchHitCopyWith(_PackageSearchHit value, $Res Function(_PackageSearchHit) _then) =
      __$PackageSearchHitCopyWithImpl;
  @override
  @useResult
  $Res call({String name, String? version, String? description, bool installed});
}

/// @nodoc
class __$PackageSearchHitCopyWithImpl<$Res> implements _$PackageSearchHitCopyWith<$Res> {
  __$PackageSearchHitCopyWithImpl(this._self, this._then);

  final _PackageSearchHit _self;
  final $Res Function(_PackageSearchHit) _then;

  /// Create a copy of PackageSearchHit
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? name = null, Object? version = freezed, Object? description = freezed, Object? installed = null}) {
    return _then(
      _PackageSearchHit(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        version: freezed == version
            ? _self.version
            : version // ignore: cast_nullable_to_non_nullable
                  as String?,
        description: freezed == description
            ? _self.description
            : description // ignore: cast_nullable_to_non_nullable
                  as String?,
        installed: null == installed
            ? _self.installed
            : installed // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// @nodoc
mixin _$PackageSearchResult {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  String get query;
  int get total;
  List<PackageSearchHit> get results;

  /// Create a copy of PackageSearchResult
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PackageSearchResultCopyWith<PackageSearchResult> get copyWith =>
      _$PackageSearchResultCopyWithImpl<PackageSearchResult>(this as PackageSearchResult, _$identity);

  /// Serializes this PackageSearchResult to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as PackageSearchResult;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is PackageSearchResult &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.query, _this.query) || other.query == _this.query) &&
            (identical(other.total, _this.total) || other.total == _this.total) &&
            const DeepCollectionEquality().equals(other.results, _this.results));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as PackageSearchResult;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.query,
      _this.total,
      const DeepCollectionEquality().hash(_this.results),
    );
  }

  @override
  String toString() {
    final _this = this as PackageSearchResult;
    return 'PackageSearchResult(serverTime: ${_this.serverTime}, seq: ${_this.seq}, query: ${_this.query}, total: ${_this.total}, results: ${_this.results})';
  }
}

/// @nodoc
abstract mixin class $PackageSearchResultCopyWith<$Res> {
  factory $PackageSearchResultCopyWith(PackageSearchResult value, $Res Function(PackageSearchResult) _then) =
      _$PackageSearchResultCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String query,
    int total,
    List<PackageSearchHit> results,
  });
}

/// @nodoc
class _$PackageSearchResultCopyWithImpl<$Res> implements $PackageSearchResultCopyWith<$Res> {
  _$PackageSearchResultCopyWithImpl(this._self, this._then);

  final PackageSearchResult _self;
  final $Res Function(PackageSearchResult) _then;

  /// Create a copy of PackageSearchResult
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? query = null,
    Object? total = null,
    Object? results = null,
  }) {
    return _then(
      PackageSearchResult(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        query: null == query
            ? _self.query
            : query // ignore: cast_nullable_to_non_nullable
                  as String,
        total: null == total
            ? _self.total
            : total // ignore: cast_nullable_to_non_nullable
                  as int,
        results: null == results
            ? _self.results
            : results // ignore: cast_nullable_to_non_nullable
                  as List<PackageSearchHit>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [PackageSearchResult].
extension PackageSearchResultPatterns on PackageSearchResult {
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
    TResult Function(_PackageSearchResult value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PackageSearchResult() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_PackageSearchResult value) $default) {
    final _that = this;
    switch (_that) {
      case _PackageSearchResult():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_PackageSearchResult value)? $default) {
    final _that = this;
    switch (_that) {
      case _PackageSearchResult() when $default != null:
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
      String query,
      int total,
      List<PackageSearchHit> results,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PackageSearchResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.query, _that.total, _that.results);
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
      String query,
      int total,
      List<PackageSearchHit> results,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PackageSearchResult():
        return $default(_that.serverTime, _that.seq, _that.query, _that.total, _that.results);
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
      String query,
      int total,
      List<PackageSearchHit> results,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PackageSearchResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.query, _that.total, _that.results);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _PackageSearchResult implements PackageSearchResult {
  const _PackageSearchResult({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.query,
    required this.total,
    List<PackageSearchHit> results = const <PackageSearchHit>[],
  }) : _results = results;
  factory _PackageSearchResult.fromJson(Map<String, dynamic> json) => _$PackageSearchResultFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final String query;
  @override
  final int total;
  final List<PackageSearchHit> _results;
  @override
  @JsonKey()
  List<PackageSearchHit> get results {
    if (_results is EqualUnmodifiableListView) return _results;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_results);
  }

  /// Create a copy of PackageSearchResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PackageSearchResultCopyWith<_PackageSearchResult> get copyWith =>
      __$PackageSearchResultCopyWithImpl<_PackageSearchResult>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PackageSearchResultToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _PackageSearchResult &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.query, query) || other.query == query) &&
            (identical(other.total, total) || other.total == total) &&
            const DeepCollectionEquality().equals(other.results, _results));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, query, total, const DeepCollectionEquality().hash(_results));
  }

  @override
  String toString() {
    return 'PackageSearchResult(serverTime: $serverTime, seq: $seq, query: $query, total: $total, results: $results)';
  }
}

/// @nodoc
abstract mixin class _$PackageSearchResultCopyWith<$Res> implements $PackageSearchResultCopyWith<$Res> {
  factory _$PackageSearchResultCopyWith(_PackageSearchResult value, $Res Function(_PackageSearchResult) _then) =
      __$PackageSearchResultCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String query,
    int total,
    List<PackageSearchHit> results,
  });
}

/// @nodoc
class __$PackageSearchResultCopyWithImpl<$Res> implements _$PackageSearchResultCopyWith<$Res> {
  __$PackageSearchResultCopyWithImpl(this._self, this._then);

  final _PackageSearchResult _self;
  final $Res Function(_PackageSearchResult) _then;

  /// Create a copy of PackageSearchResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? query = null,
    Object? total = null,
    Object? results = null,
  }) {
    return _then(
      _PackageSearchResult(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        query: null == query
            ? _self.query
            : query // ignore: cast_nullable_to_non_nullable
                  as String,
        total: null == total
            ? _self.total
            : total // ignore: cast_nullable_to_non_nullable
                  as int,
        results: null == results
            ? _self._results
            : results // ignore: cast_nullable_to_non_nullable
                  as List<PackageSearchHit>,
      ),
    );
  }
}

/// @nodoc
mixin _$PackageActionRequest {
  @JsonKey(unknownEnumValue: PackageAction.unknown)
  PackageAction get action;
  @JsonKey(includeIfNull: false)
  bool? get confirm;

  /// Create a copy of PackageActionRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $PackageActionRequestCopyWith<PackageActionRequest> get copyWith =>
      _$PackageActionRequestCopyWithImpl<PackageActionRequest>(this as PackageActionRequest, _$identity);

  /// Serializes this PackageActionRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as PackageActionRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is PackageActionRequest &&
            (identical(other.action, _this.action) || other.action == _this.action) &&
            (identical(other.confirm, _this.confirm) || other.confirm == _this.confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as PackageActionRequest;
    return Object.hash(runtimeType, _this.action, _this.confirm);
  }

  @override
  String toString() {
    final _this = this as PackageActionRequest;
    return 'PackageActionRequest(action: ${_this.action}, confirm: ${_this.confirm})';
  }
}

/// @nodoc
abstract mixin class $PackageActionRequestCopyWith<$Res> {
  factory $PackageActionRequestCopyWith(PackageActionRequest value, $Res Function(PackageActionRequest) _then) =
      _$PackageActionRequestCopyWithImpl;
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: PackageAction.unknown) PackageAction action,
    @JsonKey(includeIfNull: false) bool? confirm,
  });
}

/// @nodoc
class _$PackageActionRequestCopyWithImpl<$Res> implements $PackageActionRequestCopyWith<$Res> {
  _$PackageActionRequestCopyWithImpl(this._self, this._then);

  final PackageActionRequest _self;
  final $Res Function(PackageActionRequest) _then;

  /// Create a copy of PackageActionRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? action = null, Object? confirm = freezed}) {
    return _then(
      PackageActionRequest(
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as PackageAction,
        confirm: freezed == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [PackageActionRequest].
extension PackageActionRequestPatterns on PackageActionRequest {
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
    TResult Function(_PackageActionRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PackageActionRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_PackageActionRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _PackageActionRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_PackageActionRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _PackageActionRequest() when $default != null:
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
      @JsonKey(unknownEnumValue: PackageAction.unknown) PackageAction action,
      @JsonKey(includeIfNull: false) bool? confirm,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _PackageActionRequest() when $default != null:
        return $default(_that.action, _that.confirm);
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
      @JsonKey(unknownEnumValue: PackageAction.unknown) PackageAction action,
      @JsonKey(includeIfNull: false) bool? confirm,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PackageActionRequest():
        return $default(_that.action, _that.confirm);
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
      @JsonKey(unknownEnumValue: PackageAction.unknown) PackageAction action,
      @JsonKey(includeIfNull: false) bool? confirm,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _PackageActionRequest() when $default != null:
        return $default(_that.action, _that.confirm);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _PackageActionRequest implements PackageActionRequest {
  const _PackageActionRequest({
    @JsonKey(unknownEnumValue: PackageAction.unknown) required this.action,
    @JsonKey(includeIfNull: false) this.confirm,
  });
  factory _PackageActionRequest.fromJson(Map<String, dynamic> json) => _$PackageActionRequestFromJson(json);

  @override
  @JsonKey(unknownEnumValue: PackageAction.unknown)
  final PackageAction action;
  @override
  @JsonKey(includeIfNull: false)
  final bool? confirm;

  /// Create a copy of PackageActionRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$PackageActionRequestCopyWith<_PackageActionRequest> get copyWith =>
      __$PackageActionRequestCopyWithImpl<_PackageActionRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$PackageActionRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _PackageActionRequest &&
            (identical(other.action, action) || other.action == action) &&
            (identical(other.confirm, confirm) || other.confirm == confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, action, confirm);
  }

  @override
  String toString() {
    return 'PackageActionRequest(action: $action, confirm: $confirm)';
  }
}

/// @nodoc
abstract mixin class _$PackageActionRequestCopyWith<$Res> implements $PackageActionRequestCopyWith<$Res> {
  factory _$PackageActionRequestCopyWith(_PackageActionRequest value, $Res Function(_PackageActionRequest) _then) =
      __$PackageActionRequestCopyWithImpl;
  @override
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: PackageAction.unknown) PackageAction action,
    @JsonKey(includeIfNull: false) bool? confirm,
  });
}

/// @nodoc
class __$PackageActionRequestCopyWithImpl<$Res> implements _$PackageActionRequestCopyWith<$Res> {
  __$PackageActionRequestCopyWithImpl(this._self, this._then);

  final _PackageActionRequest _self;
  final $Res Function(_PackageActionRequest) _then;

  /// Create a copy of PackageActionRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? action = null, Object? confirm = freezed}) {
    return _then(
      _PackageActionRequest(
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as PackageAction,
        confirm: freezed == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// @nodoc
mixin _$BoxAddon {
  String get name;
  String get description;
  bool get installed;
  String? get version;
  bool get isAgent;
  bool get canRemove;
  bool get canUpdate;
  bool get updateAvailable;
  bool get restartsService;

  /// Create a copy of BoxAddon
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $BoxAddonCopyWith<BoxAddon> get copyWith => _$BoxAddonCopyWithImpl<BoxAddon>(this as BoxAddon, _$identity);

  /// Serializes this BoxAddon to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as BoxAddon;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is BoxAddon &&
            (identical(other.name, _this.name) || other.name == _this.name) &&
            (identical(other.description, _this.description) || other.description == _this.description) &&
            (identical(other.installed, _this.installed) || other.installed == _this.installed) &&
            (identical(other.version, _this.version) || other.version == _this.version) &&
            (identical(other.isAgent, _this.isAgent) || other.isAgent == _this.isAgent) &&
            (identical(other.canRemove, _this.canRemove) || other.canRemove == _this.canRemove) &&
            (identical(other.canUpdate, _this.canUpdate) || other.canUpdate == _this.canUpdate) &&
            (identical(other.updateAvailable, _this.updateAvailable) ||
                other.updateAvailable == _this.updateAvailable) &&
            (identical(other.restartsService, _this.restartsService) ||
                other.restartsService == _this.restartsService));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as BoxAddon;
    return Object.hash(
      runtimeType,
      _this.name,
      _this.description,
      _this.installed,
      _this.version,
      _this.isAgent,
      _this.canRemove,
      _this.canUpdate,
      _this.updateAvailable,
      _this.restartsService,
    );
  }

  @override
  String toString() {
    final _this = this as BoxAddon;
    return 'BoxAddon(name: ${_this.name}, description: ${_this.description}, installed: ${_this.installed}, version: ${_this.version}, isAgent: ${_this.isAgent}, canRemove: ${_this.canRemove}, canUpdate: ${_this.canUpdate}, updateAvailable: ${_this.updateAvailable}, restartsService: ${_this.restartsService})';
  }
}

/// @nodoc
abstract mixin class $BoxAddonCopyWith<$Res> {
  factory $BoxAddonCopyWith(BoxAddon value, $Res Function(BoxAddon) _then) = _$BoxAddonCopyWithImpl;
  @useResult
  $Res call({
    String name,
    String description,
    bool installed,
    String? version,
    bool isAgent,
    bool canRemove,
    bool canUpdate,
    bool updateAvailable,
    bool restartsService,
  });
}

/// @nodoc
class _$BoxAddonCopyWithImpl<$Res> implements $BoxAddonCopyWith<$Res> {
  _$BoxAddonCopyWithImpl(this._self, this._then);

  final BoxAddon _self;
  final $Res Function(BoxAddon) _then;

  /// Create a copy of BoxAddon
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? name = null,
    Object? description = null,
    Object? installed = null,
    Object? version = freezed,
    Object? isAgent = null,
    Object? canRemove = null,
    Object? canUpdate = null,
    Object? updateAvailable = null,
    Object? restartsService = null,
  }) {
    return _then(
      BoxAddon(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        description: null == description
            ? _self.description
            : description // ignore: cast_nullable_to_non_nullable
                  as String,
        installed: null == installed
            ? _self.installed
            : installed // ignore: cast_nullable_to_non_nullable
                  as bool,
        version: freezed == version
            ? _self.version
            : version // ignore: cast_nullable_to_non_nullable
                  as String?,
        isAgent: null == isAgent
            ? _self.isAgent
            : isAgent // ignore: cast_nullable_to_non_nullable
                  as bool,
        canRemove: null == canRemove
            ? _self.canRemove
            : canRemove // ignore: cast_nullable_to_non_nullable
                  as bool,
        canUpdate: null == canUpdate
            ? _self.canUpdate
            : canUpdate // ignore: cast_nullable_to_non_nullable
                  as bool,
        updateAvailable: null == updateAvailable
            ? _self.updateAvailable
            : updateAvailable // ignore: cast_nullable_to_non_nullable
                  as bool,
        restartsService: null == restartsService
            ? _self.restartsService
            : restartsService // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [BoxAddon].
extension BoxAddonPatterns on BoxAddon {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_BoxAddon value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _BoxAddon() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_BoxAddon value) $default) {
    final _that = this;
    switch (_that) {
      case _BoxAddon():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_BoxAddon value)? $default) {
    final _that = this;
    switch (_that) {
      case _BoxAddon() when $default != null:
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
      String description,
      bool installed,
      String? version,
      bool isAgent,
      bool canRemove,
      bool canUpdate,
      bool updateAvailable,
      bool restartsService,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _BoxAddon() when $default != null:
        return $default(
          _that.name,
          _that.description,
          _that.installed,
          _that.version,
          _that.isAgent,
          _that.canRemove,
          _that.canUpdate,
          _that.updateAvailable,
          _that.restartsService,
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
      String name,
      String description,
      bool installed,
      String? version,
      bool isAgent,
      bool canRemove,
      bool canUpdate,
      bool updateAvailable,
      bool restartsService,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BoxAddon():
        return $default(
          _that.name,
          _that.description,
          _that.installed,
          _that.version,
          _that.isAgent,
          _that.canRemove,
          _that.canUpdate,
          _that.updateAvailable,
          _that.restartsService,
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
      String name,
      String description,
      bool installed,
      String? version,
      bool isAgent,
      bool canRemove,
      bool canUpdate,
      bool updateAvailable,
      bool restartsService,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BoxAddon() when $default != null:
        return $default(
          _that.name,
          _that.description,
          _that.installed,
          _that.version,
          _that.isAgent,
          _that.canRemove,
          _that.canUpdate,
          _that.updateAvailable,
          _that.restartsService,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _BoxAddon implements BoxAddon {
  const _BoxAddon({
    required this.name,
    required this.description,
    required this.installed,
    this.version,
    required this.isAgent,
    required this.canRemove,
    required this.canUpdate,
    required this.updateAvailable,
    required this.restartsService,
  });
  factory _BoxAddon.fromJson(Map<String, dynamic> json) => _$BoxAddonFromJson(json);

  @override
  final String name;
  @override
  final String description;
  @override
  final bool installed;
  @override
  final String? version;
  @override
  final bool isAgent;
  @override
  final bool canRemove;
  @override
  final bool canUpdate;
  @override
  final bool updateAvailable;
  @override
  final bool restartsService;

  /// Create a copy of BoxAddon
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$BoxAddonCopyWith<_BoxAddon> get copyWith => __$BoxAddonCopyWithImpl<_BoxAddon>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$BoxAddonToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _BoxAddon &&
            (identical(other.name, name) || other.name == name) &&
            (identical(other.description, description) || other.description == description) &&
            (identical(other.installed, installed) || other.installed == installed) &&
            (identical(other.version, version) || other.version == version) &&
            (identical(other.isAgent, isAgent) || other.isAgent == isAgent) &&
            (identical(other.canRemove, canRemove) || other.canRemove == canRemove) &&
            (identical(other.canUpdate, canUpdate) || other.canUpdate == canUpdate) &&
            (identical(other.updateAvailable, updateAvailable) || other.updateAvailable == updateAvailable) &&
            (identical(other.restartsService, restartsService) || other.restartsService == restartsService));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      name,
      description,
      installed,
      version,
      isAgent,
      canRemove,
      canUpdate,
      updateAvailable,
      restartsService,
    );
  }

  @override
  String toString() {
    return 'BoxAddon(name: $name, description: $description, installed: $installed, version: $version, isAgent: $isAgent, canRemove: $canRemove, canUpdate: $canUpdate, updateAvailable: $updateAvailable, restartsService: $restartsService)';
  }
}

/// @nodoc
abstract mixin class _$BoxAddonCopyWith<$Res> implements $BoxAddonCopyWith<$Res> {
  factory _$BoxAddonCopyWith(_BoxAddon value, $Res Function(_BoxAddon) _then) = __$BoxAddonCopyWithImpl;
  @override
  @useResult
  $Res call({
    String name,
    String description,
    bool installed,
    String? version,
    bool isAgent,
    bool canRemove,
    bool canUpdate,
    bool updateAvailable,
    bool restartsService,
  });
}

/// @nodoc
class __$BoxAddonCopyWithImpl<$Res> implements _$BoxAddonCopyWith<$Res> {
  __$BoxAddonCopyWithImpl(this._self, this._then);

  final _BoxAddon _self;
  final $Res Function(_BoxAddon) _then;

  /// Create a copy of BoxAddon
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? name = null,
    Object? description = null,
    Object? installed = null,
    Object? version = freezed,
    Object? isAgent = null,
    Object? canRemove = null,
    Object? canUpdate = null,
    Object? updateAvailable = null,
    Object? restartsService = null,
  }) {
    return _then(
      _BoxAddon(
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
        description: null == description
            ? _self.description
            : description // ignore: cast_nullable_to_non_nullable
                  as String,
        installed: null == installed
            ? _self.installed
            : installed // ignore: cast_nullable_to_non_nullable
                  as bool,
        version: freezed == version
            ? _self.version
            : version // ignore: cast_nullable_to_non_nullable
                  as String?,
        isAgent: null == isAgent
            ? _self.isAgent
            : isAgent // ignore: cast_nullable_to_non_nullable
                  as bool,
        canRemove: null == canRemove
            ? _self.canRemove
            : canRemove // ignore: cast_nullable_to_non_nullable
                  as bool,
        canUpdate: null == canUpdate
            ? _self.canUpdate
            : canUpdate // ignore: cast_nullable_to_non_nullable
                  as bool,
        updateAvailable: null == updateAvailable
            ? _self.updateAvailable
            : updateAvailable // ignore: cast_nullable_to_non_nullable
                  as bool,
        restartsService: null == restartsService
            ? _self.restartsService
            : restartsService // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// @nodoc
mixin _$AddonList {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  List<BoxAddon> get addons;

  /// Create a copy of AddonList
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AddonListCopyWith<AddonList> get copyWith => _$AddonListCopyWithImpl<AddonList>(this as AddonList, _$identity);

  /// Serializes this AddonList to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AddonList;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AddonList &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            const DeepCollectionEquality().equals(other.addons, _this.addons));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AddonList;
    return Object.hash(runtimeType, _this.serverTime, _this.seq, const DeepCollectionEquality().hash(_this.addons));
  }

  @override
  String toString() {
    final _this = this as AddonList;
    return 'AddonList(serverTime: ${_this.serverTime}, seq: ${_this.seq}, addons: ${_this.addons})';
  }
}

/// @nodoc
abstract mixin class $AddonListCopyWith<$Res> {
  factory $AddonListCopyWith(AddonList value, $Res Function(AddonList) _then) = _$AddonListCopyWithImpl;
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<BoxAddon> addons});
}

/// @nodoc
class _$AddonListCopyWithImpl<$Res> implements $AddonListCopyWith<$Res> {
  _$AddonListCopyWithImpl(this._self, this._then);

  final AddonList _self;
  final $Res Function(AddonList) _then;

  /// Create a copy of AddonList
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? serverTime = null, Object? seq = null, Object? addons = null}) {
    return _then(
      AddonList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        addons: null == addons
            ? _self.addons
            : addons // ignore: cast_nullable_to_non_nullable
                  as List<BoxAddon>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AddonList].
extension AddonListPatterns on AddonList {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_AddonList value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _AddonList() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AddonList value) $default) {
    final _that = this;
    switch (_that) {
      case _AddonList():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AddonList value)? $default) {
    final _that = this;
    switch (_that) {
      case _AddonList() when $default != null:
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
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<BoxAddon> addons)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AddonList() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.addons);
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
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<BoxAddon> addons)
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AddonList():
        return $default(_that.serverTime, _that.seq, _that.addons);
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
    TResult? Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<BoxAddon> addons)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AddonList() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.addons);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AddonList implements AddonList {
  const _AddonList({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    List<BoxAddon> addons = const <BoxAddon>[],
  }) : _addons = addons;
  factory _AddonList.fromJson(Map<String, dynamic> json) => _$AddonListFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  final List<BoxAddon> _addons;
  @override
  @JsonKey()
  List<BoxAddon> get addons {
    if (_addons is EqualUnmodifiableListView) return _addons;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_addons);
  }

  /// Create a copy of AddonList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AddonListCopyWith<_AddonList> get copyWith => __$AddonListCopyWithImpl<_AddonList>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AddonListToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AddonList &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            const DeepCollectionEquality().equals(other.addons, _addons));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, const DeepCollectionEquality().hash(_addons));
  }

  @override
  String toString() {
    return 'AddonList(serverTime: $serverTime, seq: $seq, addons: $addons)';
  }
}

/// @nodoc
abstract mixin class _$AddonListCopyWith<$Res> implements $AddonListCopyWith<$Res> {
  factory _$AddonListCopyWith(_AddonList value, $Res Function(_AddonList) _then) = __$AddonListCopyWithImpl;
  @override
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, List<BoxAddon> addons});
}

/// @nodoc
class __$AddonListCopyWithImpl<$Res> implements _$AddonListCopyWith<$Res> {
  __$AddonListCopyWithImpl(this._self, this._then);

  final _AddonList _self;
  final $Res Function(_AddonList) _then;

  /// Create a copy of AddonList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? serverTime = null, Object? seq = null, Object? addons = null}) {
    return _then(
      _AddonList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        addons: null == addons
            ? _self._addons
            : addons // ignore: cast_nullable_to_non_nullable
                  as List<BoxAddon>,
      ),
    );
  }
}

/// @nodoc
mixin _$AddonActionRequest {
  @JsonKey(unknownEnumValue: AddonAction.unknown)
  AddonAction get action;

  /// Create a copy of AddonActionRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AddonActionRequestCopyWith<AddonActionRequest> get copyWith =>
      _$AddonActionRequestCopyWithImpl<AddonActionRequest>(this as AddonActionRequest, _$identity);

  /// Serializes this AddonActionRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AddonActionRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AddonActionRequest &&
            (identical(other.action, _this.action) || other.action == _this.action));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AddonActionRequest;
    return Object.hash(runtimeType, _this.action);
  }

  @override
  String toString() {
    final _this = this as AddonActionRequest;
    return 'AddonActionRequest(action: ${_this.action})';
  }
}

/// @nodoc
abstract mixin class $AddonActionRequestCopyWith<$Res> {
  factory $AddonActionRequestCopyWith(AddonActionRequest value, $Res Function(AddonActionRequest) _then) =
      _$AddonActionRequestCopyWithImpl;
  @useResult
  $Res call({@JsonKey(unknownEnumValue: AddonAction.unknown) AddonAction action});
}

/// @nodoc
class _$AddonActionRequestCopyWithImpl<$Res> implements $AddonActionRequestCopyWith<$Res> {
  _$AddonActionRequestCopyWithImpl(this._self, this._then);

  final AddonActionRequest _self;
  final $Res Function(AddonActionRequest) _then;

  /// Create a copy of AddonActionRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? action = null}) {
    return _then(
      AddonActionRequest(
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as AddonAction,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AddonActionRequest].
extension AddonActionRequestPatterns on AddonActionRequest {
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
    TResult Function(_AddonActionRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AddonActionRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AddonActionRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _AddonActionRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AddonActionRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _AddonActionRequest() when $default != null:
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
    TResult Function(@JsonKey(unknownEnumValue: AddonAction.unknown) AddonAction action)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AddonActionRequest() when $default != null:
        return $default(_that.action);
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
    TResult Function(@JsonKey(unknownEnumValue: AddonAction.unknown) AddonAction action) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AddonActionRequest():
        return $default(_that.action);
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
    TResult? Function(@JsonKey(unknownEnumValue: AddonAction.unknown) AddonAction action)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AddonActionRequest() when $default != null:
        return $default(_that.action);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AddonActionRequest implements AddonActionRequest {
  const _AddonActionRequest({@JsonKey(unknownEnumValue: AddonAction.unknown) required this.action});
  factory _AddonActionRequest.fromJson(Map<String, dynamic> json) => _$AddonActionRequestFromJson(json);

  @override
  @JsonKey(unknownEnumValue: AddonAction.unknown)
  final AddonAction action;

  /// Create a copy of AddonActionRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AddonActionRequestCopyWith<_AddonActionRequest> get copyWith =>
      __$AddonActionRequestCopyWithImpl<_AddonActionRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AddonActionRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AddonActionRequest &&
            (identical(other.action, action) || other.action == action));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, action);
  }

  @override
  String toString() {
    return 'AddonActionRequest(action: $action)';
  }
}

/// @nodoc
abstract mixin class _$AddonActionRequestCopyWith<$Res> implements $AddonActionRequestCopyWith<$Res> {
  factory _$AddonActionRequestCopyWith(_AddonActionRequest value, $Res Function(_AddonActionRequest) _then) =
      __$AddonActionRequestCopyWithImpl;
  @override
  @useResult
  $Res call({@JsonKey(unknownEnumValue: AddonAction.unknown) AddonAction action});
}

/// @nodoc
class __$AddonActionRequestCopyWithImpl<$Res> implements _$AddonActionRequestCopyWith<$Res> {
  __$AddonActionRequestCopyWithImpl(this._self, this._then);

  final _AddonActionRequest _self;
  final $Res Function(_AddonActionRequest) _then;

  /// Create a copy of AddonActionRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? action = null}) {
    return _then(
      _AddonActionRequest(
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as AddonAction,
      ),
    );
  }
}

/// @nodoc
mixin _$LocalModel {
  String get id;
  int? get sizeBytes;
  int? get context;
  int? get needMb;
  bool get downloaded;
  bool get loaded;
  bool get isDefault;

  /// Create a copy of LocalModel
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $LocalModelCopyWith<LocalModel> get copyWith => _$LocalModelCopyWithImpl<LocalModel>(this as LocalModel, _$identity);

  /// Serializes this LocalModel to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as LocalModel;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is LocalModel &&
            (identical(other.id, _this.id) || other.id == _this.id) &&
            (identical(other.sizeBytes, _this.sizeBytes) || other.sizeBytes == _this.sizeBytes) &&
            (identical(other.context, _this.context) || other.context == _this.context) &&
            (identical(other.needMb, _this.needMb) || other.needMb == _this.needMb) &&
            (identical(other.downloaded, _this.downloaded) || other.downloaded == _this.downloaded) &&
            (identical(other.loaded, _this.loaded) || other.loaded == _this.loaded) &&
            (identical(other.isDefault, _this.isDefault) || other.isDefault == _this.isDefault));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as LocalModel;
    return Object.hash(
      runtimeType,
      _this.id,
      _this.sizeBytes,
      _this.context,
      _this.needMb,
      _this.downloaded,
      _this.loaded,
      _this.isDefault,
    );
  }

  @override
  String toString() {
    final _this = this as LocalModel;
    return 'LocalModel(id: ${_this.id}, sizeBytes: ${_this.sizeBytes}, context: ${_this.context}, needMb: ${_this.needMb}, downloaded: ${_this.downloaded}, loaded: ${_this.loaded}, isDefault: ${_this.isDefault})';
  }
}

/// @nodoc
abstract mixin class $LocalModelCopyWith<$Res> {
  factory $LocalModelCopyWith(LocalModel value, $Res Function(LocalModel) _then) = _$LocalModelCopyWithImpl;
  @useResult
  $Res call({String id, int? sizeBytes, int? context, int? needMb, bool downloaded, bool loaded, bool isDefault});
}

/// @nodoc
class _$LocalModelCopyWithImpl<$Res> implements $LocalModelCopyWith<$Res> {
  _$LocalModelCopyWithImpl(this._self, this._then);

  final LocalModel _self;
  final $Res Function(LocalModel) _then;

  /// Create a copy of LocalModel
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? id = null,
    Object? sizeBytes = freezed,
    Object? context = freezed,
    Object? needMb = freezed,
    Object? downloaded = null,
    Object? loaded = null,
    Object? isDefault = null,
  }) {
    return _then(
      LocalModel(
        id: null == id
            ? _self.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        sizeBytes: freezed == sizeBytes
            ? _self.sizeBytes
            : sizeBytes // ignore: cast_nullable_to_non_nullable
                  as int?,
        context: freezed == context
            ? _self.context
            : context // ignore: cast_nullable_to_non_nullable
                  as int?,
        needMb: freezed == needMb
            ? _self.needMb
            : needMb // ignore: cast_nullable_to_non_nullable
                  as int?,
        downloaded: null == downloaded
            ? _self.downloaded
            : downloaded // ignore: cast_nullable_to_non_nullable
                  as bool,
        loaded: null == loaded
            ? _self.loaded
            : loaded // ignore: cast_nullable_to_non_nullable
                  as bool,
        isDefault: null == isDefault
            ? _self.isDefault
            : isDefault // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [LocalModel].
extension LocalModelPatterns on LocalModel {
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
    TResult Function(_LocalModel value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _LocalModel() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_LocalModel value) $default) {
    final _that = this;
    switch (_that) {
      case _LocalModel():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_LocalModel value)? $default) {
    final _that = this;
    switch (_that) {
      case _LocalModel() when $default != null:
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
      String id,
      int? sizeBytes,
      int? context,
      int? needMb,
      bool downloaded,
      bool loaded,
      bool isDefault,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _LocalModel() when $default != null:
        return $default(
          _that.id,
          _that.sizeBytes,
          _that.context,
          _that.needMb,
          _that.downloaded,
          _that.loaded,
          _that.isDefault,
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
    TResult Function(String id, int? sizeBytes, int? context, int? needMb, bool downloaded, bool loaded, bool isDefault)
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _LocalModel():
        return $default(
          _that.id,
          _that.sizeBytes,
          _that.context,
          _that.needMb,
          _that.downloaded,
          _that.loaded,
          _that.isDefault,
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
      String id,
      int? sizeBytes,
      int? context,
      int? needMb,
      bool downloaded,
      bool loaded,
      bool isDefault,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _LocalModel() when $default != null:
        return $default(
          _that.id,
          _that.sizeBytes,
          _that.context,
          _that.needMb,
          _that.downloaded,
          _that.loaded,
          _that.isDefault,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _LocalModel implements LocalModel {
  const _LocalModel({
    required this.id,
    this.sizeBytes,
    this.context,
    this.needMb,
    required this.downloaded,
    required this.loaded,
    required this.isDefault,
  });
  factory _LocalModel.fromJson(Map<String, dynamic> json) => _$LocalModelFromJson(json);

  @override
  final String id;
  @override
  final int? sizeBytes;
  @override
  final int? context;
  @override
  final int? needMb;
  @override
  final bool downloaded;
  @override
  final bool loaded;
  @override
  final bool isDefault;

  /// Create a copy of LocalModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$LocalModelCopyWith<_LocalModel> get copyWith => __$LocalModelCopyWithImpl<_LocalModel>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$LocalModelToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _LocalModel &&
            (identical(other.id, id) || other.id == id) &&
            (identical(other.sizeBytes, sizeBytes) || other.sizeBytes == sizeBytes) &&
            (identical(other.context, context) || other.context == context) &&
            (identical(other.needMb, needMb) || other.needMb == needMb) &&
            (identical(other.downloaded, downloaded) || other.downloaded == downloaded) &&
            (identical(other.loaded, loaded) || other.loaded == loaded) &&
            (identical(other.isDefault, isDefault) || other.isDefault == isDefault));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, id, sizeBytes, context, needMb, downloaded, loaded, isDefault);
  }

  @override
  String toString() {
    return 'LocalModel(id: $id, sizeBytes: $sizeBytes, context: $context, needMb: $needMb, downloaded: $downloaded, loaded: $loaded, isDefault: $isDefault)';
  }
}

/// @nodoc
abstract mixin class _$LocalModelCopyWith<$Res> implements $LocalModelCopyWith<$Res> {
  factory _$LocalModelCopyWith(_LocalModel value, $Res Function(_LocalModel) _then) = __$LocalModelCopyWithImpl;
  @override
  @useResult
  $Res call({String id, int? sizeBytes, int? context, int? needMb, bool downloaded, bool loaded, bool isDefault});
}

/// @nodoc
class __$LocalModelCopyWithImpl<$Res> implements _$LocalModelCopyWith<$Res> {
  __$LocalModelCopyWithImpl(this._self, this._then);

  final _LocalModel _self;
  final $Res Function(_LocalModel) _then;

  /// Create a copy of LocalModel
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? id = null,
    Object? sizeBytes = freezed,
    Object? context = freezed,
    Object? needMb = freezed,
    Object? downloaded = null,
    Object? loaded = null,
    Object? isDefault = null,
  }) {
    return _then(
      _LocalModel(
        id: null == id
            ? _self.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        sizeBytes: freezed == sizeBytes
            ? _self.sizeBytes
            : sizeBytes // ignore: cast_nullable_to_non_nullable
                  as int?,
        context: freezed == context
            ? _self.context
            : context // ignore: cast_nullable_to_non_nullable
                  as int?,
        needMb: freezed == needMb
            ? _self.needMb
            : needMb // ignore: cast_nullable_to_non_nullable
                  as int?,
        downloaded: null == downloaded
            ? _self.downloaded
            : downloaded // ignore: cast_nullable_to_non_nullable
                  as bool,
        loaded: null == loaded
            ? _self.loaded
            : loaded // ignore: cast_nullable_to_non_nullable
                  as bool,
        isDefault: null == isDefault
            ? _self.isDefault
            : isDefault // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// @nodoc
mixin _$ModelList {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get available;
  String? get activeModel;
  String? get loadedModel;
  String? get device;
  int? get gpuFreeMb;
  int? get gpuTotalMb;
  String? get problem;
  List<LocalModel> get models;
  AdminJob? get runningJob;

  /// Create a copy of ModelList
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ModelListCopyWith<ModelList> get copyWith => _$ModelListCopyWithImpl<ModelList>(this as ModelList, _$identity);

  /// Serializes this ModelList to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as ModelList;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ModelList &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.available, _this.available) || other.available == _this.available) &&
            (identical(other.activeModel, _this.activeModel) || other.activeModel == _this.activeModel) &&
            (identical(other.loadedModel, _this.loadedModel) || other.loadedModel == _this.loadedModel) &&
            (identical(other.device, _this.device) || other.device == _this.device) &&
            (identical(other.gpuFreeMb, _this.gpuFreeMb) || other.gpuFreeMb == _this.gpuFreeMb) &&
            (identical(other.gpuTotalMb, _this.gpuTotalMb) || other.gpuTotalMb == _this.gpuTotalMb) &&
            (identical(other.problem, _this.problem) || other.problem == _this.problem) &&
            const DeepCollectionEquality().equals(other.models, _this.models) &&
            (identical(other.runningJob, _this.runningJob) || other.runningJob == _this.runningJob));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as ModelList;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.available,
      _this.activeModel,
      _this.loadedModel,
      _this.device,
      _this.gpuFreeMb,
      _this.gpuTotalMb,
      _this.problem,
      const DeepCollectionEquality().hash(_this.models),
      _this.runningJob,
    );
  }

  @override
  String toString() {
    final _this = this as ModelList;
    return 'ModelList(serverTime: ${_this.serverTime}, seq: ${_this.seq}, available: ${_this.available}, activeModel: ${_this.activeModel}, loadedModel: ${_this.loadedModel}, device: ${_this.device}, gpuFreeMb: ${_this.gpuFreeMb}, gpuTotalMb: ${_this.gpuTotalMb}, problem: ${_this.problem}, models: ${_this.models}, runningJob: ${_this.runningJob})';
  }
}

/// @nodoc
abstract mixin class $ModelListCopyWith<$Res> {
  factory $ModelListCopyWith(ModelList value, $Res Function(ModelList) _then) = _$ModelListCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool available,
    String? activeModel,
    String? loadedModel,
    String? device,
    int? gpuFreeMb,
    int? gpuTotalMb,
    String? problem,
    List<LocalModel> models,
    AdminJob? runningJob,
  });

  $AdminJobCopyWith<$Res>? get runningJob;
}

/// @nodoc
class _$ModelListCopyWithImpl<$Res> implements $ModelListCopyWith<$Res> {
  _$ModelListCopyWithImpl(this._self, this._then);

  final ModelList _self;
  final $Res Function(ModelList) _then;

  /// Create a copy of ModelList
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? available = null,
    Object? activeModel = freezed,
    Object? loadedModel = freezed,
    Object? device = freezed,
    Object? gpuFreeMb = freezed,
    Object? gpuTotalMb = freezed,
    Object? problem = freezed,
    Object? models = null,
    Object? runningJob = freezed,
  }) {
    return _then(
      ModelList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        available: null == available
            ? _self.available
            : available // ignore: cast_nullable_to_non_nullable
                  as bool,
        activeModel: freezed == activeModel
            ? _self.activeModel
            : activeModel // ignore: cast_nullable_to_non_nullable
                  as String?,
        loadedModel: freezed == loadedModel
            ? _self.loadedModel
            : loadedModel // ignore: cast_nullable_to_non_nullable
                  as String?,
        device: freezed == device
            ? _self.device
            : device // ignore: cast_nullable_to_non_nullable
                  as String?,
        gpuFreeMb: freezed == gpuFreeMb
            ? _self.gpuFreeMb
            : gpuFreeMb // ignore: cast_nullable_to_non_nullable
                  as int?,
        gpuTotalMb: freezed == gpuTotalMb
            ? _self.gpuTotalMb
            : gpuTotalMb // ignore: cast_nullable_to_non_nullable
                  as int?,
        problem: freezed == problem
            ? _self.problem
            : problem // ignore: cast_nullable_to_non_nullable
                  as String?,
        models: null == models
            ? _self.models
            : models // ignore: cast_nullable_to_non_nullable
                  as List<LocalModel>,
        runningJob: freezed == runningJob
            ? _self.runningJob
            : runningJob // ignore: cast_nullable_to_non_nullable
                  as AdminJob?,
      ),
    );
  }

  /// Create a copy of ModelList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AdminJobCopyWith<$Res>? get runningJob {
    if (_self.runningJob == null) {
      return null;
    }

    return $AdminJobCopyWith<$Res>(_self.runningJob!, (value) {
      return _then(_self.copyWith(runningJob: value));
    });
  }
}

/// Adds pattern-matching-related methods to [ModelList].
extension ModelListPatterns on ModelList {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_ModelList value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _ModelList() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_ModelList value) $default) {
    final _that = this;
    switch (_that) {
      case _ModelList():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_ModelList value)? $default) {
    final _that = this;
    switch (_that) {
      case _ModelList() when $default != null:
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
      bool available,
      String? activeModel,
      String? loadedModel,
      String? device,
      int? gpuFreeMb,
      int? gpuTotalMb,
      String? problem,
      List<LocalModel> models,
      AdminJob? runningJob,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ModelList() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.available,
          _that.activeModel,
          _that.loadedModel,
          _that.device,
          _that.gpuFreeMb,
          _that.gpuTotalMb,
          _that.problem,
          _that.models,
          _that.runningJob,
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
      bool available,
      String? activeModel,
      String? loadedModel,
      String? device,
      int? gpuFreeMb,
      int? gpuTotalMb,
      String? problem,
      List<LocalModel> models,
      AdminJob? runningJob,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ModelList():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.available,
          _that.activeModel,
          _that.loadedModel,
          _that.device,
          _that.gpuFreeMb,
          _that.gpuTotalMb,
          _that.problem,
          _that.models,
          _that.runningJob,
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
      bool available,
      String? activeModel,
      String? loadedModel,
      String? device,
      int? gpuFreeMb,
      int? gpuTotalMb,
      String? problem,
      List<LocalModel> models,
      AdminJob? runningJob,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ModelList() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.available,
          _that.activeModel,
          _that.loadedModel,
          _that.device,
          _that.gpuFreeMb,
          _that.gpuTotalMb,
          _that.problem,
          _that.models,
          _that.runningJob,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _ModelList implements ModelList {
  const _ModelList({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.available,
    this.activeModel,
    this.loadedModel,
    this.device,
    this.gpuFreeMb,
    this.gpuTotalMb,
    this.problem,
    List<LocalModel> models = const <LocalModel>[],
    this.runningJob,
  }) : _models = models;
  factory _ModelList.fromJson(Map<String, dynamic> json) => _$ModelListFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool available;
  @override
  final String? activeModel;
  @override
  final String? loadedModel;
  @override
  final String? device;
  @override
  final int? gpuFreeMb;
  @override
  final int? gpuTotalMb;
  @override
  final String? problem;
  final List<LocalModel> _models;
  @override
  @JsonKey()
  List<LocalModel> get models {
    if (_models is EqualUnmodifiableListView) return _models;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_models);
  }

  @override
  final AdminJob? runningJob;

  /// Create a copy of ModelList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$ModelListCopyWith<_ModelList> get copyWith => __$ModelListCopyWithImpl<_ModelList>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$ModelListToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _ModelList &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.available, available) || other.available == available) &&
            (identical(other.activeModel, activeModel) || other.activeModel == activeModel) &&
            (identical(other.loadedModel, loadedModel) || other.loadedModel == loadedModel) &&
            (identical(other.device, device) || other.device == device) &&
            (identical(other.gpuFreeMb, gpuFreeMb) || other.gpuFreeMb == gpuFreeMb) &&
            (identical(other.gpuTotalMb, gpuTotalMb) || other.gpuTotalMb == gpuTotalMb) &&
            (identical(other.problem, problem) || other.problem == problem) &&
            const DeepCollectionEquality().equals(other.models, _models) &&
            (identical(other.runningJob, runningJob) || other.runningJob == runningJob));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      serverTime,
      seq,
      available,
      activeModel,
      loadedModel,
      device,
      gpuFreeMb,
      gpuTotalMb,
      problem,
      const DeepCollectionEquality().hash(_models),
      runningJob,
    );
  }

  @override
  String toString() {
    return 'ModelList(serverTime: $serverTime, seq: $seq, available: $available, activeModel: $activeModel, loadedModel: $loadedModel, device: $device, gpuFreeMb: $gpuFreeMb, gpuTotalMb: $gpuTotalMb, problem: $problem, models: $models, runningJob: $runningJob)';
  }
}

/// @nodoc
abstract mixin class _$ModelListCopyWith<$Res> implements $ModelListCopyWith<$Res> {
  factory _$ModelListCopyWith(_ModelList value, $Res Function(_ModelList) _then) = __$ModelListCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool available,
    String? activeModel,
    String? loadedModel,
    String? device,
    int? gpuFreeMb,
    int? gpuTotalMb,
    String? problem,
    List<LocalModel> models,
    AdminJob? runningJob,
  });

  @override
  $AdminJobCopyWith<$Res>? get runningJob;
}

/// @nodoc
class __$ModelListCopyWithImpl<$Res> implements _$ModelListCopyWith<$Res> {
  __$ModelListCopyWithImpl(this._self, this._then);

  final _ModelList _self;
  final $Res Function(_ModelList) _then;

  /// Create a copy of ModelList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? available = null,
    Object? activeModel = freezed,
    Object? loadedModel = freezed,
    Object? device = freezed,
    Object? gpuFreeMb = freezed,
    Object? gpuTotalMb = freezed,
    Object? problem = freezed,
    Object? models = null,
    Object? runningJob = freezed,
  }) {
    return _then(
      _ModelList(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        available: null == available
            ? _self.available
            : available // ignore: cast_nullable_to_non_nullable
                  as bool,
        activeModel: freezed == activeModel
            ? _self.activeModel
            : activeModel // ignore: cast_nullable_to_non_nullable
                  as String?,
        loadedModel: freezed == loadedModel
            ? _self.loadedModel
            : loadedModel // ignore: cast_nullable_to_non_nullable
                  as String?,
        device: freezed == device
            ? _self.device
            : device // ignore: cast_nullable_to_non_nullable
                  as String?,
        gpuFreeMb: freezed == gpuFreeMb
            ? _self.gpuFreeMb
            : gpuFreeMb // ignore: cast_nullable_to_non_nullable
                  as int?,
        gpuTotalMb: freezed == gpuTotalMb
            ? _self.gpuTotalMb
            : gpuTotalMb // ignore: cast_nullable_to_non_nullable
                  as int?,
        problem: freezed == problem
            ? _self.problem
            : problem // ignore: cast_nullable_to_non_nullable
                  as String?,
        models: null == models
            ? _self._models
            : models // ignore: cast_nullable_to_non_nullable
                  as List<LocalModel>,
        runningJob: freezed == runningJob
            ? _self.runningJob
            : runningJob // ignore: cast_nullable_to_non_nullable
                  as AdminJob?,
      ),
    );
  }

  /// Create a copy of ModelList
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AdminJobCopyWith<$Res>? get runningJob {
    if (_self.runningJob == null) {
      return null;
    }

    return $AdminJobCopyWith<$Res>(_self.runningJob!, (value) {
      return _then(_self.copyWith(runningJob: value));
    });
  }
}

/// @nodoc
mixin _$ModelActionRequest {
  @JsonKey(unknownEnumValue: ModelAction.unknown)
  ModelAction get action;
  @JsonKey(includeIfNull: false)
  bool? get confirm;

  /// Create a copy of ModelActionRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ModelActionRequestCopyWith<ModelActionRequest> get copyWith =>
      _$ModelActionRequestCopyWithImpl<ModelActionRequest>(this as ModelActionRequest, _$identity);

  /// Serializes this ModelActionRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as ModelActionRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ModelActionRequest &&
            (identical(other.action, _this.action) || other.action == _this.action) &&
            (identical(other.confirm, _this.confirm) || other.confirm == _this.confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as ModelActionRequest;
    return Object.hash(runtimeType, _this.action, _this.confirm);
  }

  @override
  String toString() {
    final _this = this as ModelActionRequest;
    return 'ModelActionRequest(action: ${_this.action}, confirm: ${_this.confirm})';
  }
}

/// @nodoc
abstract mixin class $ModelActionRequestCopyWith<$Res> {
  factory $ModelActionRequestCopyWith(ModelActionRequest value, $Res Function(ModelActionRequest) _then) =
      _$ModelActionRequestCopyWithImpl;
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: ModelAction.unknown) ModelAction action,
    @JsonKey(includeIfNull: false) bool? confirm,
  });
}

/// @nodoc
class _$ModelActionRequestCopyWithImpl<$Res> implements $ModelActionRequestCopyWith<$Res> {
  _$ModelActionRequestCopyWithImpl(this._self, this._then);

  final ModelActionRequest _self;
  final $Res Function(ModelActionRequest) _then;

  /// Create a copy of ModelActionRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? action = null, Object? confirm = freezed}) {
    return _then(
      ModelActionRequest(
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as ModelAction,
        confirm: freezed == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [ModelActionRequest].
extension ModelActionRequestPatterns on ModelActionRequest {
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
    TResult Function(_ModelActionRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ModelActionRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_ModelActionRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _ModelActionRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_ModelActionRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _ModelActionRequest() when $default != null:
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
      @JsonKey(unknownEnumValue: ModelAction.unknown) ModelAction action,
      @JsonKey(includeIfNull: false) bool? confirm,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ModelActionRequest() when $default != null:
        return $default(_that.action, _that.confirm);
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
      @JsonKey(unknownEnumValue: ModelAction.unknown) ModelAction action,
      @JsonKey(includeIfNull: false) bool? confirm,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ModelActionRequest():
        return $default(_that.action, _that.confirm);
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
      @JsonKey(unknownEnumValue: ModelAction.unknown) ModelAction action,
      @JsonKey(includeIfNull: false) bool? confirm,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ModelActionRequest() when $default != null:
        return $default(_that.action, _that.confirm);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _ModelActionRequest implements ModelActionRequest {
  const _ModelActionRequest({
    @JsonKey(unknownEnumValue: ModelAction.unknown) required this.action,
    @JsonKey(includeIfNull: false) this.confirm,
  });
  factory _ModelActionRequest.fromJson(Map<String, dynamic> json) => _$ModelActionRequestFromJson(json);

  @override
  @JsonKey(unknownEnumValue: ModelAction.unknown)
  final ModelAction action;
  @override
  @JsonKey(includeIfNull: false)
  final bool? confirm;

  /// Create a copy of ModelActionRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$ModelActionRequestCopyWith<_ModelActionRequest> get copyWith =>
      __$ModelActionRequestCopyWithImpl<_ModelActionRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$ModelActionRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _ModelActionRequest &&
            (identical(other.action, action) || other.action == action) &&
            (identical(other.confirm, confirm) || other.confirm == confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, action, confirm);
  }

  @override
  String toString() {
    return 'ModelActionRequest(action: $action, confirm: $confirm)';
  }
}

/// @nodoc
abstract mixin class _$ModelActionRequestCopyWith<$Res> implements $ModelActionRequestCopyWith<$Res> {
  factory _$ModelActionRequestCopyWith(_ModelActionRequest value, $Res Function(_ModelActionRequest) _then) =
      __$ModelActionRequestCopyWithImpl;
  @override
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: ModelAction.unknown) ModelAction action,
    @JsonKey(includeIfNull: false) bool? confirm,
  });
}

/// @nodoc
class __$ModelActionRequestCopyWithImpl<$Res> implements _$ModelActionRequestCopyWith<$Res> {
  __$ModelActionRequestCopyWithImpl(this._self, this._then);

  final _ModelActionRequest _self;
  final $Res Function(_ModelActionRequest) _then;

  /// Create a copy of ModelActionRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? action = null, Object? confirm = freezed}) {
    return _then(
      _ModelActionRequest(
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as ModelAction,
        confirm: freezed == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// @nodoc
mixin _$ModelSearchHit {
  String get repo;
  String? get ref;
  int? get sizeBytes;
  int? get needMb;
  bool? get fits;
  int? get score;

  /// Create a copy of ModelSearchHit
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ModelSearchHitCopyWith<ModelSearchHit> get copyWith =>
      _$ModelSearchHitCopyWithImpl<ModelSearchHit>(this as ModelSearchHit, _$identity);

  /// Serializes this ModelSearchHit to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as ModelSearchHit;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ModelSearchHit &&
            (identical(other.repo, _this.repo) || other.repo == _this.repo) &&
            (identical(other.ref, _this.ref) || other.ref == _this.ref) &&
            (identical(other.sizeBytes, _this.sizeBytes) || other.sizeBytes == _this.sizeBytes) &&
            (identical(other.needMb, _this.needMb) || other.needMb == _this.needMb) &&
            (identical(other.fits, _this.fits) || other.fits == _this.fits) &&
            (identical(other.score, _this.score) || other.score == _this.score));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as ModelSearchHit;
    return Object.hash(runtimeType, _this.repo, _this.ref, _this.sizeBytes, _this.needMb, _this.fits, _this.score);
  }

  @override
  String toString() {
    final _this = this as ModelSearchHit;
    return 'ModelSearchHit(repo: ${_this.repo}, ref: ${_this.ref}, sizeBytes: ${_this.sizeBytes}, needMb: ${_this.needMb}, fits: ${_this.fits}, score: ${_this.score})';
  }
}

/// @nodoc
abstract mixin class $ModelSearchHitCopyWith<$Res> {
  factory $ModelSearchHitCopyWith(ModelSearchHit value, $Res Function(ModelSearchHit) _then) =
      _$ModelSearchHitCopyWithImpl;
  @useResult
  $Res call({String repo, String? ref, int? sizeBytes, int? needMb, bool? fits, int? score});
}

/// @nodoc
class _$ModelSearchHitCopyWithImpl<$Res> implements $ModelSearchHitCopyWith<$Res> {
  _$ModelSearchHitCopyWithImpl(this._self, this._then);

  final ModelSearchHit _self;
  final $Res Function(ModelSearchHit) _then;

  /// Create a copy of ModelSearchHit
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? repo = null,
    Object? ref = freezed,
    Object? sizeBytes = freezed,
    Object? needMb = freezed,
    Object? fits = freezed,
    Object? score = freezed,
  }) {
    return _then(
      ModelSearchHit(
        repo: null == repo
            ? _self.repo
            : repo // ignore: cast_nullable_to_non_nullable
                  as String,
        ref: freezed == ref
            ? _self.ref
            : ref // ignore: cast_nullable_to_non_nullable
                  as String?,
        sizeBytes: freezed == sizeBytes
            ? _self.sizeBytes
            : sizeBytes // ignore: cast_nullable_to_non_nullable
                  as int?,
        needMb: freezed == needMb
            ? _self.needMb
            : needMb // ignore: cast_nullable_to_non_nullable
                  as int?,
        fits: freezed == fits
            ? _self.fits
            : fits // ignore: cast_nullable_to_non_nullable
                  as bool?,
        score: freezed == score
            ? _self.score
            : score // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [ModelSearchHit].
extension ModelSearchHitPatterns on ModelSearchHit {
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
    TResult Function(_ModelSearchHit value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ModelSearchHit() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_ModelSearchHit value) $default) {
    final _that = this;
    switch (_that) {
      case _ModelSearchHit():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_ModelSearchHit value)? $default) {
    final _that = this;
    switch (_that) {
      case _ModelSearchHit() when $default != null:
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
    TResult Function(String repo, String? ref, int? sizeBytes, int? needMb, bool? fits, int? score)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ModelSearchHit() when $default != null:
        return $default(_that.repo, _that.ref, _that.sizeBytes, _that.needMb, _that.fits, _that.score);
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
    TResult Function(String repo, String? ref, int? sizeBytes, int? needMb, bool? fits, int? score) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ModelSearchHit():
        return $default(_that.repo, _that.ref, _that.sizeBytes, _that.needMb, _that.fits, _that.score);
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
    TResult? Function(String repo, String? ref, int? sizeBytes, int? needMb, bool? fits, int? score)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ModelSearchHit() when $default != null:
        return $default(_that.repo, _that.ref, _that.sizeBytes, _that.needMb, _that.fits, _that.score);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _ModelSearchHit implements ModelSearchHit {
  const _ModelSearchHit({required this.repo, this.ref, this.sizeBytes, this.needMb, this.fits, this.score});
  factory _ModelSearchHit.fromJson(Map<String, dynamic> json) => _$ModelSearchHitFromJson(json);

  @override
  final String repo;
  @override
  final String? ref;
  @override
  final int? sizeBytes;
  @override
  final int? needMb;
  @override
  final bool? fits;
  @override
  final int? score;

  /// Create a copy of ModelSearchHit
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$ModelSearchHitCopyWith<_ModelSearchHit> get copyWith =>
      __$ModelSearchHitCopyWithImpl<_ModelSearchHit>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$ModelSearchHitToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _ModelSearchHit &&
            (identical(other.repo, repo) || other.repo == repo) &&
            (identical(other.ref, ref) || other.ref == ref) &&
            (identical(other.sizeBytes, sizeBytes) || other.sizeBytes == sizeBytes) &&
            (identical(other.needMb, needMb) || other.needMb == needMb) &&
            (identical(other.fits, fits) || other.fits == fits) &&
            (identical(other.score, score) || other.score == score));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, repo, ref, sizeBytes, needMb, fits, score);
  }

  @override
  String toString() {
    return 'ModelSearchHit(repo: $repo, ref: $ref, sizeBytes: $sizeBytes, needMb: $needMb, fits: $fits, score: $score)';
  }
}

/// @nodoc
abstract mixin class _$ModelSearchHitCopyWith<$Res> implements $ModelSearchHitCopyWith<$Res> {
  factory _$ModelSearchHitCopyWith(_ModelSearchHit value, $Res Function(_ModelSearchHit) _then) =
      __$ModelSearchHitCopyWithImpl;
  @override
  @useResult
  $Res call({String repo, String? ref, int? sizeBytes, int? needMb, bool? fits, int? score});
}

/// @nodoc
class __$ModelSearchHitCopyWithImpl<$Res> implements _$ModelSearchHitCopyWith<$Res> {
  __$ModelSearchHitCopyWithImpl(this._self, this._then);

  final _ModelSearchHit _self;
  final $Res Function(_ModelSearchHit) _then;

  /// Create a copy of ModelSearchHit
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? repo = null,
    Object? ref = freezed,
    Object? sizeBytes = freezed,
    Object? needMb = freezed,
    Object? fits = freezed,
    Object? score = freezed,
  }) {
    return _then(
      _ModelSearchHit(
        repo: null == repo
            ? _self.repo
            : repo // ignore: cast_nullable_to_non_nullable
                  as String,
        ref: freezed == ref
            ? _self.ref
            : ref // ignore: cast_nullable_to_non_nullable
                  as String?,
        sizeBytes: freezed == sizeBytes
            ? _self.sizeBytes
            : sizeBytes // ignore: cast_nullable_to_non_nullable
                  as int?,
        needMb: freezed == needMb
            ? _self.needMb
            : needMb // ignore: cast_nullable_to_non_nullable
                  as int?,
        fits: freezed == fits
            ? _self.fits
            : fits // ignore: cast_nullable_to_non_nullable
                  as bool?,
        score: freezed == score
            ? _self.score
            : score // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}

/// @nodoc
mixin _$ModelSearchResult {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  String get query;
  List<ModelSearchHit> get results;

  /// Create a copy of ModelSearchResult
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ModelSearchResultCopyWith<ModelSearchResult> get copyWith =>
      _$ModelSearchResultCopyWithImpl<ModelSearchResult>(this as ModelSearchResult, _$identity);

  /// Serializes this ModelSearchResult to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as ModelSearchResult;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ModelSearchResult &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.query, _this.query) || other.query == _this.query) &&
            const DeepCollectionEquality().equals(other.results, _this.results));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as ModelSearchResult;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.query,
      const DeepCollectionEquality().hash(_this.results),
    );
  }

  @override
  String toString() {
    final _this = this as ModelSearchResult;
    return 'ModelSearchResult(serverTime: ${_this.serverTime}, seq: ${_this.seq}, query: ${_this.query}, results: ${_this.results})';
  }
}

/// @nodoc
abstract mixin class $ModelSearchResultCopyWith<$Res> {
  factory $ModelSearchResultCopyWith(ModelSearchResult value, $Res Function(ModelSearchResult) _then) =
      _$ModelSearchResultCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String query,
    List<ModelSearchHit> results,
  });
}

/// @nodoc
class _$ModelSearchResultCopyWithImpl<$Res> implements $ModelSearchResultCopyWith<$Res> {
  _$ModelSearchResultCopyWithImpl(this._self, this._then);

  final ModelSearchResult _self;
  final $Res Function(ModelSearchResult) _then;

  /// Create a copy of ModelSearchResult
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? serverTime = null, Object? seq = null, Object? query = null, Object? results = null}) {
    return _then(
      ModelSearchResult(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        query: null == query
            ? _self.query
            : query // ignore: cast_nullable_to_non_nullable
                  as String,
        results: null == results
            ? _self.results
            : results // ignore: cast_nullable_to_non_nullable
                  as List<ModelSearchHit>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [ModelSearchResult].
extension ModelSearchResultPatterns on ModelSearchResult {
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
    TResult Function(_ModelSearchResult value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ModelSearchResult() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_ModelSearchResult value) $default) {
    final _that = this;
    switch (_that) {
      case _ModelSearchResult():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_ModelSearchResult value)? $default) {
    final _that = this;
    switch (_that) {
      case _ModelSearchResult() when $default != null:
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
      String query,
      List<ModelSearchHit> results,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ModelSearchResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.query, _that.results);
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
      String query,
      List<ModelSearchHit> results,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ModelSearchResult():
        return $default(_that.serverTime, _that.seq, _that.query, _that.results);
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
      String query,
      List<ModelSearchHit> results,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ModelSearchResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.query, _that.results);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _ModelSearchResult implements ModelSearchResult {
  const _ModelSearchResult({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.query,
    List<ModelSearchHit> results = const <ModelSearchHit>[],
  }) : _results = results;
  factory _ModelSearchResult.fromJson(Map<String, dynamic> json) => _$ModelSearchResultFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final String query;
  final List<ModelSearchHit> _results;
  @override
  @JsonKey()
  List<ModelSearchHit> get results {
    if (_results is EqualUnmodifiableListView) return _results;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_results);
  }

  /// Create a copy of ModelSearchResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$ModelSearchResultCopyWith<_ModelSearchResult> get copyWith =>
      __$ModelSearchResultCopyWithImpl<_ModelSearchResult>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$ModelSearchResultToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _ModelSearchResult &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.query, query) || other.query == query) &&
            const DeepCollectionEquality().equals(other.results, _results));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, query, const DeepCollectionEquality().hash(_results));
  }

  @override
  String toString() {
    return 'ModelSearchResult(serverTime: $serverTime, seq: $seq, query: $query, results: $results)';
  }
}

/// @nodoc
abstract mixin class _$ModelSearchResultCopyWith<$Res> implements $ModelSearchResultCopyWith<$Res> {
  factory _$ModelSearchResultCopyWith(_ModelSearchResult value, $Res Function(_ModelSearchResult) _then) =
      __$ModelSearchResultCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String query,
    List<ModelSearchHit> results,
  });
}

/// @nodoc
class __$ModelSearchResultCopyWithImpl<$Res> implements _$ModelSearchResultCopyWith<$Res> {
  __$ModelSearchResultCopyWithImpl(this._self, this._then);

  final _ModelSearchResult _self;
  final $Res Function(_ModelSearchResult) _then;

  /// Create a copy of ModelSearchResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? serverTime = null, Object? seq = null, Object? query = null, Object? results = null}) {
    return _then(
      _ModelSearchResult(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        query: null == query
            ? _self.query
            : query // ignore: cast_nullable_to_non_nullable
                  as String,
        results: null == results
            ? _self._results
            : results // ignore: cast_nullable_to_non_nullable
                  as List<ModelSearchHit>,
      ),
    );
  }
}

/// @nodoc
mixin _$ModelAddRequest {
  String get ref;
  @JsonKey(includeIfNull: false)
  String? get name;

  /// Create a copy of ModelAddRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ModelAddRequestCopyWith<ModelAddRequest> get copyWith =>
      _$ModelAddRequestCopyWithImpl<ModelAddRequest>(this as ModelAddRequest, _$identity);

  /// Serializes this ModelAddRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as ModelAddRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ModelAddRequest &&
            (identical(other.ref, _this.ref) || other.ref == _this.ref) &&
            (identical(other.name, _this.name) || other.name == _this.name));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as ModelAddRequest;
    return Object.hash(runtimeType, _this.ref, _this.name);
  }

  @override
  String toString() {
    final _this = this as ModelAddRequest;
    return 'ModelAddRequest(ref: ${_this.ref}, name: ${_this.name})';
  }
}

/// @nodoc
abstract mixin class $ModelAddRequestCopyWith<$Res> {
  factory $ModelAddRequestCopyWith(ModelAddRequest value, $Res Function(ModelAddRequest) _then) =
      _$ModelAddRequestCopyWithImpl;
  @useResult
  $Res call({String ref, @JsonKey(includeIfNull: false) String? name});
}

/// @nodoc
class _$ModelAddRequestCopyWithImpl<$Res> implements $ModelAddRequestCopyWith<$Res> {
  _$ModelAddRequestCopyWithImpl(this._self, this._then);

  final ModelAddRequest _self;
  final $Res Function(ModelAddRequest) _then;

  /// Create a copy of ModelAddRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? ref = null, Object? name = freezed}) {
    return _then(
      ModelAddRequest(
        ref: null == ref
            ? _self.ref
            : ref // ignore: cast_nullable_to_non_nullable
                  as String,
        name: freezed == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [ModelAddRequest].
extension ModelAddRequestPatterns on ModelAddRequest {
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
    TResult Function(_ModelAddRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ModelAddRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_ModelAddRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _ModelAddRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_ModelAddRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _ModelAddRequest() when $default != null:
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
    TResult Function(String ref, @JsonKey(includeIfNull: false) String? name)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ModelAddRequest() when $default != null:
        return $default(_that.ref, _that.name);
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
    TResult Function(String ref, @JsonKey(includeIfNull: false) String? name) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ModelAddRequest():
        return $default(_that.ref, _that.name);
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
    TResult? Function(String ref, @JsonKey(includeIfNull: false) String? name)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ModelAddRequest() when $default != null:
        return $default(_that.ref, _that.name);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _ModelAddRequest implements ModelAddRequest {
  const _ModelAddRequest({required this.ref, @JsonKey(includeIfNull: false) this.name});
  factory _ModelAddRequest.fromJson(Map<String, dynamic> json) => _$ModelAddRequestFromJson(json);

  @override
  final String ref;
  @override
  @JsonKey(includeIfNull: false)
  final String? name;

  /// Create a copy of ModelAddRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$ModelAddRequestCopyWith<_ModelAddRequest> get copyWith =>
      __$ModelAddRequestCopyWithImpl<_ModelAddRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$ModelAddRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _ModelAddRequest &&
            (identical(other.ref, ref) || other.ref == ref) &&
            (identical(other.name, name) || other.name == name));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, ref, name);
  }

  @override
  String toString() {
    return 'ModelAddRequest(ref: $ref, name: $name)';
  }
}

/// @nodoc
abstract mixin class _$ModelAddRequestCopyWith<$Res> implements $ModelAddRequestCopyWith<$Res> {
  factory _$ModelAddRequestCopyWith(_ModelAddRequest value, $Res Function(_ModelAddRequest) _then) =
      __$ModelAddRequestCopyWithImpl;
  @override
  @useResult
  $Res call({String ref, @JsonKey(includeIfNull: false) String? name});
}

/// @nodoc
class __$ModelAddRequestCopyWithImpl<$Res> implements _$ModelAddRequestCopyWith<$Res> {
  __$ModelAddRequestCopyWithImpl(this._self, this._then);

  final _ModelAddRequest _self;
  final $Res Function(_ModelAddRequest) _then;

  /// Create a copy of ModelAddRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? ref = null, Object? name = freezed}) {
    return _then(
      _ModelAddRequest(
        ref: null == ref
            ? _self.ref
            : ref // ignore: cast_nullable_to_non_nullable
                  as String,
        name: freezed == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$ModelEngineRequest {
  @JsonKey(unknownEnumValue: ModelEngineAction.unknown)
  ModelEngineAction get action;
  @JsonKey(includeIfNull: false, unknownEnumValue: ModelEngineBackend.unknown)
  ModelEngineBackend? get backend;
  @JsonKey(includeIfNull: false)
  String? get version;
  @JsonKey(includeIfNull: false)
  bool? get confirm;

  /// Create a copy of ModelEngineRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ModelEngineRequestCopyWith<ModelEngineRequest> get copyWith =>
      _$ModelEngineRequestCopyWithImpl<ModelEngineRequest>(this as ModelEngineRequest, _$identity);

  /// Serializes this ModelEngineRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as ModelEngineRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ModelEngineRequest &&
            (identical(other.action, _this.action) || other.action == _this.action) &&
            (identical(other.backend, _this.backend) || other.backend == _this.backend) &&
            (identical(other.version, _this.version) || other.version == _this.version) &&
            (identical(other.confirm, _this.confirm) || other.confirm == _this.confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as ModelEngineRequest;
    return Object.hash(runtimeType, _this.action, _this.backend, _this.version, _this.confirm);
  }

  @override
  String toString() {
    final _this = this as ModelEngineRequest;
    return 'ModelEngineRequest(action: ${_this.action}, backend: ${_this.backend}, version: ${_this.version}, confirm: ${_this.confirm})';
  }
}

/// @nodoc
abstract mixin class $ModelEngineRequestCopyWith<$Res> {
  factory $ModelEngineRequestCopyWith(ModelEngineRequest value, $Res Function(ModelEngineRequest) _then) =
      _$ModelEngineRequestCopyWithImpl;
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: ModelEngineAction.unknown) ModelEngineAction action,
    @JsonKey(includeIfNull: false, unknownEnumValue: ModelEngineBackend.unknown) ModelEngineBackend? backend,
    @JsonKey(includeIfNull: false) String? version,
    @JsonKey(includeIfNull: false) bool? confirm,
  });
}

/// @nodoc
class _$ModelEngineRequestCopyWithImpl<$Res> implements $ModelEngineRequestCopyWith<$Res> {
  _$ModelEngineRequestCopyWithImpl(this._self, this._then);

  final ModelEngineRequest _self;
  final $Res Function(ModelEngineRequest) _then;

  /// Create a copy of ModelEngineRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? action = null, Object? backend = freezed, Object? version = freezed, Object? confirm = freezed}) {
    return _then(
      ModelEngineRequest(
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as ModelEngineAction,
        backend: freezed == backend
            ? _self.backend
            : backend // ignore: cast_nullable_to_non_nullable
                  as ModelEngineBackend?,
        version: freezed == version
            ? _self.version
            : version // ignore: cast_nullable_to_non_nullable
                  as String?,
        confirm: freezed == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [ModelEngineRequest].
extension ModelEngineRequestPatterns on ModelEngineRequest {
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
    TResult Function(_ModelEngineRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ModelEngineRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_ModelEngineRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _ModelEngineRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_ModelEngineRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _ModelEngineRequest() when $default != null:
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
      @JsonKey(unknownEnumValue: ModelEngineAction.unknown) ModelEngineAction action,
      @JsonKey(includeIfNull: false, unknownEnumValue: ModelEngineBackend.unknown) ModelEngineBackend? backend,
      @JsonKey(includeIfNull: false) String? version,
      @JsonKey(includeIfNull: false) bool? confirm,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ModelEngineRequest() when $default != null:
        return $default(_that.action, _that.backend, _that.version, _that.confirm);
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
      @JsonKey(unknownEnumValue: ModelEngineAction.unknown) ModelEngineAction action,
      @JsonKey(includeIfNull: false, unknownEnumValue: ModelEngineBackend.unknown) ModelEngineBackend? backend,
      @JsonKey(includeIfNull: false) String? version,
      @JsonKey(includeIfNull: false) bool? confirm,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ModelEngineRequest():
        return $default(_that.action, _that.backend, _that.version, _that.confirm);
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
      @JsonKey(unknownEnumValue: ModelEngineAction.unknown) ModelEngineAction action,
      @JsonKey(includeIfNull: false, unknownEnumValue: ModelEngineBackend.unknown) ModelEngineBackend? backend,
      @JsonKey(includeIfNull: false) String? version,
      @JsonKey(includeIfNull: false) bool? confirm,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ModelEngineRequest() when $default != null:
        return $default(_that.action, _that.backend, _that.version, _that.confirm);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _ModelEngineRequest implements ModelEngineRequest {
  const _ModelEngineRequest({
    @JsonKey(unknownEnumValue: ModelEngineAction.unknown) required this.action,
    @JsonKey(includeIfNull: false, unknownEnumValue: ModelEngineBackend.unknown) this.backend,
    @JsonKey(includeIfNull: false) this.version,
    @JsonKey(includeIfNull: false) this.confirm,
  });
  factory _ModelEngineRequest.fromJson(Map<String, dynamic> json) => _$ModelEngineRequestFromJson(json);

  @override
  @JsonKey(unknownEnumValue: ModelEngineAction.unknown)
  final ModelEngineAction action;
  @override
  @JsonKey(includeIfNull: false, unknownEnumValue: ModelEngineBackend.unknown)
  final ModelEngineBackend? backend;
  @override
  @JsonKey(includeIfNull: false)
  final String? version;
  @override
  @JsonKey(includeIfNull: false)
  final bool? confirm;

  /// Create a copy of ModelEngineRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$ModelEngineRequestCopyWith<_ModelEngineRequest> get copyWith =>
      __$ModelEngineRequestCopyWithImpl<_ModelEngineRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$ModelEngineRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _ModelEngineRequest &&
            (identical(other.action, action) || other.action == action) &&
            (identical(other.backend, backend) || other.backend == backend) &&
            (identical(other.version, version) || other.version == version) &&
            (identical(other.confirm, confirm) || other.confirm == confirm));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, action, backend, version, confirm);
  }

  @override
  String toString() {
    return 'ModelEngineRequest(action: $action, backend: $backend, version: $version, confirm: $confirm)';
  }
}

/// @nodoc
abstract mixin class _$ModelEngineRequestCopyWith<$Res> implements $ModelEngineRequestCopyWith<$Res> {
  factory _$ModelEngineRequestCopyWith(_ModelEngineRequest value, $Res Function(_ModelEngineRequest) _then) =
      __$ModelEngineRequestCopyWithImpl;
  @override
  @useResult
  $Res call({
    @JsonKey(unknownEnumValue: ModelEngineAction.unknown) ModelEngineAction action,
    @JsonKey(includeIfNull: false, unknownEnumValue: ModelEngineBackend.unknown) ModelEngineBackend? backend,
    @JsonKey(includeIfNull: false) String? version,
    @JsonKey(includeIfNull: false) bool? confirm,
  });
}

/// @nodoc
class __$ModelEngineRequestCopyWithImpl<$Res> implements _$ModelEngineRequestCopyWith<$Res> {
  __$ModelEngineRequestCopyWithImpl(this._self, this._then);

  final _ModelEngineRequest _self;
  final $Res Function(_ModelEngineRequest) _then;

  /// Create a copy of ModelEngineRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? action = null, Object? backend = freezed, Object? version = freezed, Object? confirm = freezed}) {
    return _then(
      _ModelEngineRequest(
        action: null == action
            ? _self.action
            : action // ignore: cast_nullable_to_non_nullable
                  as ModelEngineAction,
        backend: freezed == backend
            ? _self.backend
            : backend // ignore: cast_nullable_to_non_nullable
                  as ModelEngineBackend?,
        version: freezed == version
            ? _self.version
            : version // ignore: cast_nullable_to_non_nullable
                  as String?,
        confirm: freezed == confirm
            ? _self.confirm
            : confirm // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}
