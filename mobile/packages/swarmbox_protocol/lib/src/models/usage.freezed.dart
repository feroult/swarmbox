// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'usage.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$UsageReport {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  @JsonKey(unknownEnumValue: UsagePeriod.unknown)
  UsagePeriod get period;

  /// Where the period starts; null for all.
  @NullableTimestampConverter()
  DateTime? get since;

  /// The oldest record of the ledger; null when it is empty.
  @NullableTimestampConverter()
  DateTime? get firstRecord;

  /// The date of the list prices (`2026-11-15`).
  String get pricesAsOf;
  UsageTotal get total;

  /// The span of the same length just before; null for all.
  UsagePrevious? get previous;
  @JsonKey(unknownEnumValue: UsageBucket.unknown)
  UsageBucket get bucket;

  /// Per bucket, oldest first; a bucket with no usage is left out.
  List<UsagePoint> get series;
  List<UsageAgentRow> get agents;
  List<UsageModelRow> get models;
  List<UsageWorktreeRow> get worktrees;

  /// A list or the series was cut; [total] still counts everything.
  bool get truncated;

  /// Create a copy of UsageReport
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $UsageReportCopyWith<UsageReport> get copyWith =>
      _$UsageReportCopyWithImpl<UsageReport>(this as UsageReport, _$identity);

  /// Serializes this UsageReport to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as UsageReport;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is UsageReport &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.period, _this.period) || other.period == _this.period) &&
            (identical(other.since, _this.since) || other.since == _this.since) &&
            (identical(other.firstRecord, _this.firstRecord) || other.firstRecord == _this.firstRecord) &&
            (identical(other.pricesAsOf, _this.pricesAsOf) || other.pricesAsOf == _this.pricesAsOf) &&
            (identical(other.total, _this.total) || other.total == _this.total) &&
            (identical(other.previous, _this.previous) || other.previous == _this.previous) &&
            (identical(other.bucket, _this.bucket) || other.bucket == _this.bucket) &&
            const DeepCollectionEquality().equals(other.series, _this.series) &&
            const DeepCollectionEquality().equals(other.agents, _this.agents) &&
            const DeepCollectionEquality().equals(other.models, _this.models) &&
            const DeepCollectionEquality().equals(other.worktrees, _this.worktrees) &&
            (identical(other.truncated, _this.truncated) || other.truncated == _this.truncated));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as UsageReport;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.period,
      _this.since,
      _this.firstRecord,
      _this.pricesAsOf,
      _this.total,
      _this.previous,
      _this.bucket,
      const DeepCollectionEquality().hash(_this.series),
      const DeepCollectionEquality().hash(_this.agents),
      const DeepCollectionEquality().hash(_this.models),
      const DeepCollectionEquality().hash(_this.worktrees),
      _this.truncated,
    );
  }

  @override
  String toString() {
    final _this = this as UsageReport;
    return 'UsageReport(serverTime: ${_this.serverTime}, seq: ${_this.seq}, period: ${_this.period}, since: ${_this.since}, firstRecord: ${_this.firstRecord}, pricesAsOf: ${_this.pricesAsOf}, total: ${_this.total}, previous: ${_this.previous}, bucket: ${_this.bucket}, series: ${_this.series}, agents: ${_this.agents}, models: ${_this.models}, worktrees: ${_this.worktrees}, truncated: ${_this.truncated})';
  }
}

/// @nodoc
abstract mixin class $UsageReportCopyWith<$Res> {
  factory $UsageReportCopyWith(UsageReport value, $Res Function(UsageReport) _then) = _$UsageReportCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    @JsonKey(unknownEnumValue: UsagePeriod.unknown) UsagePeriod period,
    @NullableTimestampConverter() DateTime? since,
    @NullableTimestampConverter() DateTime? firstRecord,
    String pricesAsOf,
    UsageTotal total,
    UsagePrevious? previous,
    @JsonKey(unknownEnumValue: UsageBucket.unknown) UsageBucket bucket,
    List<UsagePoint> series,
    List<UsageAgentRow> agents,
    List<UsageModelRow> models,
    List<UsageWorktreeRow> worktrees,
    bool truncated,
  });

  $UsageTotalCopyWith<$Res> get total;
  $UsagePreviousCopyWith<$Res>? get previous;
}

/// @nodoc
class _$UsageReportCopyWithImpl<$Res> implements $UsageReportCopyWith<$Res> {
  _$UsageReportCopyWithImpl(this._self, this._then);

  final UsageReport _self;
  final $Res Function(UsageReport) _then;

  /// Create a copy of UsageReport
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? period = null,
    Object? since = freezed,
    Object? firstRecord = freezed,
    Object? pricesAsOf = null,
    Object? total = null,
    Object? previous = freezed,
    Object? bucket = null,
    Object? series = null,
    Object? agents = null,
    Object? models = null,
    Object? worktrees = null,
    Object? truncated = null,
  }) {
    return _then(
      UsageReport(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        period: null == period
            ? _self.period
            : period // ignore: cast_nullable_to_non_nullable
                  as UsagePeriod,
        since: freezed == since
            ? _self.since
            : since // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        firstRecord: freezed == firstRecord
            ? _self.firstRecord
            : firstRecord // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        pricesAsOf: null == pricesAsOf
            ? _self.pricesAsOf
            : pricesAsOf // ignore: cast_nullable_to_non_nullable
                  as String,
        total: null == total
            ? _self.total
            : total // ignore: cast_nullable_to_non_nullable
                  as UsageTotal,
        previous: freezed == previous
            ? _self.previous
            : previous // ignore: cast_nullable_to_non_nullable
                  as UsagePrevious?,
        bucket: null == bucket
            ? _self.bucket
            : bucket // ignore: cast_nullable_to_non_nullable
                  as UsageBucket,
        series: null == series
            ? _self.series
            : series // ignore: cast_nullable_to_non_nullable
                  as List<UsagePoint>,
        agents: null == agents
            ? _self.agents
            : agents // ignore: cast_nullable_to_non_nullable
                  as List<UsageAgentRow>,
        models: null == models
            ? _self.models
            : models // ignore: cast_nullable_to_non_nullable
                  as List<UsageModelRow>,
        worktrees: null == worktrees
            ? _self.worktrees
            : worktrees // ignore: cast_nullable_to_non_nullable
                  as List<UsageWorktreeRow>,
        truncated: null == truncated
            ? _self.truncated
            : truncated // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }

  /// Create a copy of UsageReport
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $UsageTotalCopyWith<$Res> get total {
    return $UsageTotalCopyWith<$Res>(_self.total, (value) {
      return _then(_self.copyWith(total: value));
    });
  }

  /// Create a copy of UsageReport
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $UsagePreviousCopyWith<$Res>? get previous {
    if (_self.previous == null) {
      return null;
    }

    return $UsagePreviousCopyWith<$Res>(_self.previous!, (value) {
      return _then(_self.copyWith(previous: value));
    });
  }
}

/// Adds pattern-matching-related methods to [UsageReport].
extension UsageReportPatterns on UsageReport {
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
    TResult Function(_UsageReport value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsageReport() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_UsageReport value) $default) {
    final _that = this;
    switch (_that) {
      case _UsageReport():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_UsageReport value)? $default) {
    final _that = this;
    switch (_that) {
      case _UsageReport() when $default != null:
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
      @JsonKey(unknownEnumValue: UsagePeriod.unknown) UsagePeriod period,
      @NullableTimestampConverter() DateTime? since,
      @NullableTimestampConverter() DateTime? firstRecord,
      String pricesAsOf,
      UsageTotal total,
      UsagePrevious? previous,
      @JsonKey(unknownEnumValue: UsageBucket.unknown) UsageBucket bucket,
      List<UsagePoint> series,
      List<UsageAgentRow> agents,
      List<UsageModelRow> models,
      List<UsageWorktreeRow> worktrees,
      bool truncated,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsageReport() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.period,
          _that.since,
          _that.firstRecord,
          _that.pricesAsOf,
          _that.total,
          _that.previous,
          _that.bucket,
          _that.series,
          _that.agents,
          _that.models,
          _that.worktrees,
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
      @JsonKey(unknownEnumValue: UsagePeriod.unknown) UsagePeriod period,
      @NullableTimestampConverter() DateTime? since,
      @NullableTimestampConverter() DateTime? firstRecord,
      String pricesAsOf,
      UsageTotal total,
      UsagePrevious? previous,
      @JsonKey(unknownEnumValue: UsageBucket.unknown) UsageBucket bucket,
      List<UsagePoint> series,
      List<UsageAgentRow> agents,
      List<UsageModelRow> models,
      List<UsageWorktreeRow> worktrees,
      bool truncated,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsageReport():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.period,
          _that.since,
          _that.firstRecord,
          _that.pricesAsOf,
          _that.total,
          _that.previous,
          _that.bucket,
          _that.series,
          _that.agents,
          _that.models,
          _that.worktrees,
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
      @JsonKey(unknownEnumValue: UsagePeriod.unknown) UsagePeriod period,
      @NullableTimestampConverter() DateTime? since,
      @NullableTimestampConverter() DateTime? firstRecord,
      String pricesAsOf,
      UsageTotal total,
      UsagePrevious? previous,
      @JsonKey(unknownEnumValue: UsageBucket.unknown) UsageBucket bucket,
      List<UsagePoint> series,
      List<UsageAgentRow> agents,
      List<UsageModelRow> models,
      List<UsageWorktreeRow> worktrees,
      bool truncated,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsageReport() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.period,
          _that.since,
          _that.firstRecord,
          _that.pricesAsOf,
          _that.total,
          _that.previous,
          _that.bucket,
          _that.series,
          _that.agents,
          _that.models,
          _that.worktrees,
          _that.truncated,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _UsageReport implements UsageReport {
  const _UsageReport({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    @JsonKey(unknownEnumValue: UsagePeriod.unknown) required this.period,
    @NullableTimestampConverter() this.since,
    @NullableTimestampConverter() this.firstRecord,
    required this.pricesAsOf,
    required this.total,
    this.previous,
    @JsonKey(unknownEnumValue: UsageBucket.unknown) required this.bucket,
    List<UsagePoint> series = const <UsagePoint>[],
    List<UsageAgentRow> agents = const <UsageAgentRow>[],
    List<UsageModelRow> models = const <UsageModelRow>[],
    List<UsageWorktreeRow> worktrees = const <UsageWorktreeRow>[],
    required this.truncated,
  }) : _series = series,
       _agents = agents,
       _models = models,
       _worktrees = worktrees;
  factory _UsageReport.fromJson(Map<String, dynamic> json) => _$UsageReportFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  @JsonKey(unknownEnumValue: UsagePeriod.unknown)
  final UsagePeriod period;

  /// Where the period starts; null for all.
  @override
  @NullableTimestampConverter()
  final DateTime? since;

  /// The oldest record of the ledger; null when it is empty.
  @override
  @NullableTimestampConverter()
  final DateTime? firstRecord;

  /// The date of the list prices (`2026-11-15`).
  @override
  final String pricesAsOf;
  @override
  final UsageTotal total;

  /// The span of the same length just before; null for all.
  @override
  final UsagePrevious? previous;
  @override
  @JsonKey(unknownEnumValue: UsageBucket.unknown)
  final UsageBucket bucket;

  /// Per bucket, oldest first; a bucket with no usage is left out.
  final List<UsagePoint> _series;

  /// Per bucket, oldest first; a bucket with no usage is left out.
  @override
  @JsonKey()
  List<UsagePoint> get series {
    if (_series is EqualUnmodifiableListView) return _series;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_series);
  }

  final List<UsageAgentRow> _agents;
  @override
  @JsonKey()
  List<UsageAgentRow> get agents {
    if (_agents is EqualUnmodifiableListView) return _agents;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_agents);
  }

  final List<UsageModelRow> _models;
  @override
  @JsonKey()
  List<UsageModelRow> get models {
    if (_models is EqualUnmodifiableListView) return _models;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_models);
  }

  final List<UsageWorktreeRow> _worktrees;
  @override
  @JsonKey()
  List<UsageWorktreeRow> get worktrees {
    if (_worktrees is EqualUnmodifiableListView) return _worktrees;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_worktrees);
  }

  /// A list or the series was cut; [total] still counts everything.
  @override
  final bool truncated;

  /// Create a copy of UsageReport
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$UsageReportCopyWith<_UsageReport> get copyWith => __$UsageReportCopyWithImpl<_UsageReport>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$UsageReportToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _UsageReport &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.period, period) || other.period == period) &&
            (identical(other.since, since) || other.since == since) &&
            (identical(other.firstRecord, firstRecord) || other.firstRecord == firstRecord) &&
            (identical(other.pricesAsOf, pricesAsOf) || other.pricesAsOf == pricesAsOf) &&
            (identical(other.total, total) || other.total == total) &&
            (identical(other.previous, previous) || other.previous == previous) &&
            (identical(other.bucket, bucket) || other.bucket == bucket) &&
            const DeepCollectionEquality().equals(other.series, _series) &&
            const DeepCollectionEquality().equals(other.agents, _agents) &&
            const DeepCollectionEquality().equals(other.models, _models) &&
            const DeepCollectionEquality().equals(other.worktrees, _worktrees) &&
            (identical(other.truncated, truncated) || other.truncated == truncated));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      serverTime,
      seq,
      period,
      since,
      firstRecord,
      pricesAsOf,
      total,
      previous,
      bucket,
      const DeepCollectionEquality().hash(_series),
      const DeepCollectionEquality().hash(_agents),
      const DeepCollectionEquality().hash(_models),
      const DeepCollectionEquality().hash(_worktrees),
      truncated,
    );
  }

  @override
  String toString() {
    return 'UsageReport(serverTime: $serverTime, seq: $seq, period: $period, since: $since, firstRecord: $firstRecord, pricesAsOf: $pricesAsOf, total: $total, previous: $previous, bucket: $bucket, series: $series, agents: $agents, models: $models, worktrees: $worktrees, truncated: $truncated)';
  }
}

/// @nodoc
abstract mixin class _$UsageReportCopyWith<$Res> implements $UsageReportCopyWith<$Res> {
  factory _$UsageReportCopyWith(_UsageReport value, $Res Function(_UsageReport) _then) = __$UsageReportCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    @JsonKey(unknownEnumValue: UsagePeriod.unknown) UsagePeriod period,
    @NullableTimestampConverter() DateTime? since,
    @NullableTimestampConverter() DateTime? firstRecord,
    String pricesAsOf,
    UsageTotal total,
    UsagePrevious? previous,
    @JsonKey(unknownEnumValue: UsageBucket.unknown) UsageBucket bucket,
    List<UsagePoint> series,
    List<UsageAgentRow> agents,
    List<UsageModelRow> models,
    List<UsageWorktreeRow> worktrees,
    bool truncated,
  });

  @override
  $UsageTotalCopyWith<$Res> get total;
  @override
  $UsagePreviousCopyWith<$Res>? get previous;
}

/// @nodoc
class __$UsageReportCopyWithImpl<$Res> implements _$UsageReportCopyWith<$Res> {
  __$UsageReportCopyWithImpl(this._self, this._then);

  final _UsageReport _self;
  final $Res Function(_UsageReport) _then;

  /// Create a copy of UsageReport
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? period = null,
    Object? since = freezed,
    Object? firstRecord = freezed,
    Object? pricesAsOf = null,
    Object? total = null,
    Object? previous = freezed,
    Object? bucket = null,
    Object? series = null,
    Object? agents = null,
    Object? models = null,
    Object? worktrees = null,
    Object? truncated = null,
  }) {
    return _then(
      _UsageReport(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        period: null == period
            ? _self.period
            : period // ignore: cast_nullable_to_non_nullable
                  as UsagePeriod,
        since: freezed == since
            ? _self.since
            : since // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        firstRecord: freezed == firstRecord
            ? _self.firstRecord
            : firstRecord // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        pricesAsOf: null == pricesAsOf
            ? _self.pricesAsOf
            : pricesAsOf // ignore: cast_nullable_to_non_nullable
                  as String,
        total: null == total
            ? _self.total
            : total // ignore: cast_nullable_to_non_nullable
                  as UsageTotal,
        previous: freezed == previous
            ? _self.previous
            : previous // ignore: cast_nullable_to_non_nullable
                  as UsagePrevious?,
        bucket: null == bucket
            ? _self.bucket
            : bucket // ignore: cast_nullable_to_non_nullable
                  as UsageBucket,
        series: null == series
            ? _self._series
            : series // ignore: cast_nullable_to_non_nullable
                  as List<UsagePoint>,
        agents: null == agents
            ? _self._agents
            : agents // ignore: cast_nullable_to_non_nullable
                  as List<UsageAgentRow>,
        models: null == models
            ? _self._models
            : models // ignore: cast_nullable_to_non_nullable
                  as List<UsageModelRow>,
        worktrees: null == worktrees
            ? _self._worktrees
            : worktrees // ignore: cast_nullable_to_non_nullable
                  as List<UsageWorktreeRow>,
        truncated: null == truncated
            ? _self.truncated
            : truncated // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }

  /// Create a copy of UsageReport
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $UsageTotalCopyWith<$Res> get total {
    return $UsageTotalCopyWith<$Res>(_self.total, (value) {
      return _then(_self.copyWith(total: value));
    });
  }

  /// Create a copy of UsageReport
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $UsagePreviousCopyWith<$Res>? get previous {
    if (_self.previous == null) {
      return null;
    }

    return $UsagePreviousCopyWith<$Res>(_self.previous!, (value) {
      return _then(_self.copyWith(previous: value));
    });
  }
}

/// @nodoc
mixin _$UsageTokens {
  int get input;
  int get output;
  int get cacheRead;
  int get cacheWrite;

  /// Create a copy of UsageTokens
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $UsageTokensCopyWith<UsageTokens> get copyWith =>
      _$UsageTokensCopyWithImpl<UsageTokens>(this as UsageTokens, _$identity);

  /// Serializes this UsageTokens to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as UsageTokens;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is UsageTokens &&
            (identical(other.input, _this.input) || other.input == _this.input) &&
            (identical(other.output, _this.output) || other.output == _this.output) &&
            (identical(other.cacheRead, _this.cacheRead) || other.cacheRead == _this.cacheRead) &&
            (identical(other.cacheWrite, _this.cacheWrite) || other.cacheWrite == _this.cacheWrite));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as UsageTokens;
    return Object.hash(runtimeType, _this.input, _this.output, _this.cacheRead, _this.cacheWrite);
  }

  @override
  String toString() {
    final _this = this as UsageTokens;
    return 'UsageTokens(input: ${_this.input}, output: ${_this.output}, cacheRead: ${_this.cacheRead}, cacheWrite: ${_this.cacheWrite})';
  }
}

/// @nodoc
abstract mixin class $UsageTokensCopyWith<$Res> {
  factory $UsageTokensCopyWith(UsageTokens value, $Res Function(UsageTokens) _then) = _$UsageTokensCopyWithImpl;
  @useResult
  $Res call({int input, int output, int cacheRead, int cacheWrite});
}

/// @nodoc
class _$UsageTokensCopyWithImpl<$Res> implements $UsageTokensCopyWith<$Res> {
  _$UsageTokensCopyWithImpl(this._self, this._then);

  final UsageTokens _self;
  final $Res Function(UsageTokens) _then;

  /// Create a copy of UsageTokens
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? input = null, Object? output = null, Object? cacheRead = null, Object? cacheWrite = null}) {
    return _then(
      UsageTokens(
        input: null == input
            ? _self.input
            : input // ignore: cast_nullable_to_non_nullable
                  as int,
        output: null == output
            ? _self.output
            : output // ignore: cast_nullable_to_non_nullable
                  as int,
        cacheRead: null == cacheRead
            ? _self.cacheRead
            : cacheRead // ignore: cast_nullable_to_non_nullable
                  as int,
        cacheWrite: null == cacheWrite
            ? _self.cacheWrite
            : cacheWrite // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [UsageTokens].
extension UsageTokensPatterns on UsageTokens {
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
    TResult Function(_UsageTokens value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsageTokens() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_UsageTokens value) $default) {
    final _that = this;
    switch (_that) {
      case _UsageTokens():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_UsageTokens value)? $default) {
    final _that = this;
    switch (_that) {
      case _UsageTokens() when $default != null:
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
    TResult Function(int input, int output, int cacheRead, int cacheWrite)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsageTokens() when $default != null:
        return $default(_that.input, _that.output, _that.cacheRead, _that.cacheWrite);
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
    TResult Function(int input, int output, int cacheRead, int cacheWrite) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsageTokens():
        return $default(_that.input, _that.output, _that.cacheRead, _that.cacheWrite);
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
    TResult? Function(int input, int output, int cacheRead, int cacheWrite)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsageTokens() when $default != null:
        return $default(_that.input, _that.output, _that.cacheRead, _that.cacheWrite);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _UsageTokens implements UsageTokens {
  const _UsageTokens({required this.input, required this.output, required this.cacheRead, required this.cacheWrite});
  factory _UsageTokens.fromJson(Map<String, dynamic> json) => _$UsageTokensFromJson(json);

  @override
  final int input;
  @override
  final int output;
  @override
  final int cacheRead;
  @override
  final int cacheWrite;

  /// Create a copy of UsageTokens
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$UsageTokensCopyWith<_UsageTokens> get copyWith => __$UsageTokensCopyWithImpl<_UsageTokens>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$UsageTokensToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _UsageTokens &&
            (identical(other.input, input) || other.input == input) &&
            (identical(other.output, output) || other.output == output) &&
            (identical(other.cacheRead, cacheRead) || other.cacheRead == cacheRead) &&
            (identical(other.cacheWrite, cacheWrite) || other.cacheWrite == cacheWrite));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, input, output, cacheRead, cacheWrite);
  }

  @override
  String toString() {
    return 'UsageTokens(input: $input, output: $output, cacheRead: $cacheRead, cacheWrite: $cacheWrite)';
  }
}

/// @nodoc
abstract mixin class _$UsageTokensCopyWith<$Res> implements $UsageTokensCopyWith<$Res> {
  factory _$UsageTokensCopyWith(_UsageTokens value, $Res Function(_UsageTokens) _then) = __$UsageTokensCopyWithImpl;
  @override
  @useResult
  $Res call({int input, int output, int cacheRead, int cacheWrite});
}

/// @nodoc
class __$UsageTokensCopyWithImpl<$Res> implements _$UsageTokensCopyWith<$Res> {
  __$UsageTokensCopyWithImpl(this._self, this._then);

  final _UsageTokens _self;
  final $Res Function(_UsageTokens) _then;

  /// Create a copy of UsageTokens
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? input = null, Object? output = null, Object? cacheRead = null, Object? cacheWrite = null}) {
    return _then(
      _UsageTokens(
        input: null == input
            ? _self.input
            : input // ignore: cast_nullable_to_non_nullable
                  as int,
        output: null == output
            ? _self.output
            : output // ignore: cast_nullable_to_non_nullable
                  as int,
        cacheRead: null == cacheRead
            ? _self.cacheRead
            : cacheRead // ignore: cast_nullable_to_non_nullable
                  as int,
        cacheWrite: null == cacheWrite
            ? _self.cacheWrite
            : cacheWrite // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// @nodoc
mixin _$UsageCostKinds {
  double get input;
  double get output;
  double get cacheRead;
  double get cacheWrite;
  double get webSearch;

  /// Create a copy of UsageCostKinds
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $UsageCostKindsCopyWith<UsageCostKinds> get copyWith =>
      _$UsageCostKindsCopyWithImpl<UsageCostKinds>(this as UsageCostKinds, _$identity);

  /// Serializes this UsageCostKinds to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as UsageCostKinds;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is UsageCostKinds &&
            (identical(other.input, _this.input) || other.input == _this.input) &&
            (identical(other.output, _this.output) || other.output == _this.output) &&
            (identical(other.cacheRead, _this.cacheRead) || other.cacheRead == _this.cacheRead) &&
            (identical(other.cacheWrite, _this.cacheWrite) || other.cacheWrite == _this.cacheWrite) &&
            (identical(other.webSearch, _this.webSearch) || other.webSearch == _this.webSearch));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as UsageCostKinds;
    return Object.hash(runtimeType, _this.input, _this.output, _this.cacheRead, _this.cacheWrite, _this.webSearch);
  }

  @override
  String toString() {
    final _this = this as UsageCostKinds;
    return 'UsageCostKinds(input: ${_this.input}, output: ${_this.output}, cacheRead: ${_this.cacheRead}, cacheWrite: ${_this.cacheWrite}, webSearch: ${_this.webSearch})';
  }
}

/// @nodoc
abstract mixin class $UsageCostKindsCopyWith<$Res> {
  factory $UsageCostKindsCopyWith(UsageCostKinds value, $Res Function(UsageCostKinds) _then) =
      _$UsageCostKindsCopyWithImpl;
  @useResult
  $Res call({double input, double output, double cacheRead, double cacheWrite, double webSearch});
}

/// @nodoc
class _$UsageCostKindsCopyWithImpl<$Res> implements $UsageCostKindsCopyWith<$Res> {
  _$UsageCostKindsCopyWithImpl(this._self, this._then);

  final UsageCostKinds _self;
  final $Res Function(UsageCostKinds) _then;

  /// Create a copy of UsageCostKinds
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? input = null,
    Object? output = null,
    Object? cacheRead = null,
    Object? cacheWrite = null,
    Object? webSearch = null,
  }) {
    return _then(
      UsageCostKinds(
        input: null == input
            ? _self.input
            : input // ignore: cast_nullable_to_non_nullable
                  as double,
        output: null == output
            ? _self.output
            : output // ignore: cast_nullable_to_non_nullable
                  as double,
        cacheRead: null == cacheRead
            ? _self.cacheRead
            : cacheRead // ignore: cast_nullable_to_non_nullable
                  as double,
        cacheWrite: null == cacheWrite
            ? _self.cacheWrite
            : cacheWrite // ignore: cast_nullable_to_non_nullable
                  as double,
        webSearch: null == webSearch
            ? _self.webSearch
            : webSearch // ignore: cast_nullable_to_non_nullable
                  as double,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [UsageCostKinds].
extension UsageCostKindsPatterns on UsageCostKinds {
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
    TResult Function(_UsageCostKinds value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsageCostKinds() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_UsageCostKinds value) $default) {
    final _that = this;
    switch (_that) {
      case _UsageCostKinds():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_UsageCostKinds value)? $default) {
    final _that = this;
    switch (_that) {
      case _UsageCostKinds() when $default != null:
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
    TResult Function(double input, double output, double cacheRead, double cacheWrite, double webSearch)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsageCostKinds() when $default != null:
        return $default(_that.input, _that.output, _that.cacheRead, _that.cacheWrite, _that.webSearch);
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
    TResult Function(double input, double output, double cacheRead, double cacheWrite, double webSearch) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsageCostKinds():
        return $default(_that.input, _that.output, _that.cacheRead, _that.cacheWrite, _that.webSearch);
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
    TResult? Function(double input, double output, double cacheRead, double cacheWrite, double webSearch)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsageCostKinds() when $default != null:
        return $default(_that.input, _that.output, _that.cacheRead, _that.cacheWrite, _that.webSearch);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _UsageCostKinds implements UsageCostKinds {
  const _UsageCostKinds({
    required this.input,
    required this.output,
    required this.cacheRead,
    required this.cacheWrite,
    required this.webSearch,
  });
  factory _UsageCostKinds.fromJson(Map<String, dynamic> json) => _$UsageCostKindsFromJson(json);

  @override
  final double input;
  @override
  final double output;
  @override
  final double cacheRead;
  @override
  final double cacheWrite;
  @override
  final double webSearch;

  /// Create a copy of UsageCostKinds
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$UsageCostKindsCopyWith<_UsageCostKinds> get copyWith =>
      __$UsageCostKindsCopyWithImpl<_UsageCostKinds>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$UsageCostKindsToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _UsageCostKinds &&
            (identical(other.input, input) || other.input == input) &&
            (identical(other.output, output) || other.output == output) &&
            (identical(other.cacheRead, cacheRead) || other.cacheRead == cacheRead) &&
            (identical(other.cacheWrite, cacheWrite) || other.cacheWrite == cacheWrite) &&
            (identical(other.webSearch, webSearch) || other.webSearch == webSearch));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, input, output, cacheRead, cacheWrite, webSearch);
  }

  @override
  String toString() {
    return 'UsageCostKinds(input: $input, output: $output, cacheRead: $cacheRead, cacheWrite: $cacheWrite, webSearch: $webSearch)';
  }
}

/// @nodoc
abstract mixin class _$UsageCostKindsCopyWith<$Res> implements $UsageCostKindsCopyWith<$Res> {
  factory _$UsageCostKindsCopyWith(_UsageCostKinds value, $Res Function(_UsageCostKinds) _then) =
      __$UsageCostKindsCopyWithImpl;
  @override
  @useResult
  $Res call({double input, double output, double cacheRead, double cacheWrite, double webSearch});
}

/// @nodoc
class __$UsageCostKindsCopyWithImpl<$Res> implements _$UsageCostKindsCopyWith<$Res> {
  __$UsageCostKindsCopyWithImpl(this._self, this._then);

  final _UsageCostKinds _self;
  final $Res Function(_UsageCostKinds) _then;

  /// Create a copy of UsageCostKinds
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? input = null,
    Object? output = null,
    Object? cacheRead = null,
    Object? cacheWrite = null,
    Object? webSearch = null,
  }) {
    return _then(
      _UsageCostKinds(
        input: null == input
            ? _self.input
            : input // ignore: cast_nullable_to_non_nullable
                  as double,
        output: null == output
            ? _self.output
            : output // ignore: cast_nullable_to_non_nullable
                  as double,
        cacheRead: null == cacheRead
            ? _self.cacheRead
            : cacheRead // ignore: cast_nullable_to_non_nullable
                  as double,
        cacheWrite: null == cacheWrite
            ? _self.cacheWrite
            : cacheWrite // ignore: cast_nullable_to_non_nullable
                  as double,
        webSearch: null == webSearch
            ? _self.webSearch
            : webSearch // ignore: cast_nullable_to_non_nullable
                  as double,
      ),
    );
  }
}

/// @nodoc
mixin _$UsageTotal {
  double get cost;
  int get totalTokens;
  UsageTokens get tokens;

  /// Tokens of models with no price: in no cost.
  int get unpricedTokens;
  UsageCostKinds get costKinds;

  /// Cache reads over the prompt, 0 to 1; null with no prompt.
  double? get cacheHit;

  /// What the cache saved against the input price.
  double get cacheSaved;
  int get sessions;
  int get messages;

  /// Create a copy of UsageTotal
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $UsageTotalCopyWith<UsageTotal> get copyWith => _$UsageTotalCopyWithImpl<UsageTotal>(this as UsageTotal, _$identity);

  /// Serializes this UsageTotal to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as UsageTotal;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is UsageTotal &&
            (identical(other.cost, _this.cost) || other.cost == _this.cost) &&
            (identical(other.totalTokens, _this.totalTokens) || other.totalTokens == _this.totalTokens) &&
            (identical(other.tokens, _this.tokens) || other.tokens == _this.tokens) &&
            (identical(other.unpricedTokens, _this.unpricedTokens) || other.unpricedTokens == _this.unpricedTokens) &&
            (identical(other.costKinds, _this.costKinds) || other.costKinds == _this.costKinds) &&
            (identical(other.cacheHit, _this.cacheHit) || other.cacheHit == _this.cacheHit) &&
            (identical(other.cacheSaved, _this.cacheSaved) || other.cacheSaved == _this.cacheSaved) &&
            (identical(other.sessions, _this.sessions) || other.sessions == _this.sessions) &&
            (identical(other.messages, _this.messages) || other.messages == _this.messages));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as UsageTotal;
    return Object.hash(
      runtimeType,
      _this.cost,
      _this.totalTokens,
      _this.tokens,
      _this.unpricedTokens,
      _this.costKinds,
      _this.cacheHit,
      _this.cacheSaved,
      _this.sessions,
      _this.messages,
    );
  }

  @override
  String toString() {
    final _this = this as UsageTotal;
    return 'UsageTotal(cost: ${_this.cost}, totalTokens: ${_this.totalTokens}, tokens: ${_this.tokens}, unpricedTokens: ${_this.unpricedTokens}, costKinds: ${_this.costKinds}, cacheHit: ${_this.cacheHit}, cacheSaved: ${_this.cacheSaved}, sessions: ${_this.sessions}, messages: ${_this.messages})';
  }
}

/// @nodoc
abstract mixin class $UsageTotalCopyWith<$Res> {
  factory $UsageTotalCopyWith(UsageTotal value, $Res Function(UsageTotal) _then) = _$UsageTotalCopyWithImpl;
  @useResult
  $Res call({
    double cost,
    int totalTokens,
    UsageTokens tokens,
    int unpricedTokens,
    UsageCostKinds costKinds,
    double? cacheHit,
    double cacheSaved,
    int sessions,
    int messages,
  });

  $UsageTokensCopyWith<$Res> get tokens;
  $UsageCostKindsCopyWith<$Res> get costKinds;
}

/// @nodoc
class _$UsageTotalCopyWithImpl<$Res> implements $UsageTotalCopyWith<$Res> {
  _$UsageTotalCopyWithImpl(this._self, this._then);

  final UsageTotal _self;
  final $Res Function(UsageTotal) _then;

  /// Create a copy of UsageTotal
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? cost = null,
    Object? totalTokens = null,
    Object? tokens = null,
    Object? unpricedTokens = null,
    Object? costKinds = null,
    Object? cacheHit = freezed,
    Object? cacheSaved = null,
    Object? sessions = null,
    Object? messages = null,
  }) {
    return _then(
      UsageTotal(
        cost: null == cost
            ? _self.cost
            : cost // ignore: cast_nullable_to_non_nullable
                  as double,
        totalTokens: null == totalTokens
            ? _self.totalTokens
            : totalTokens // ignore: cast_nullable_to_non_nullable
                  as int,
        tokens: null == tokens
            ? _self.tokens
            : tokens // ignore: cast_nullable_to_non_nullable
                  as UsageTokens,
        unpricedTokens: null == unpricedTokens
            ? _self.unpricedTokens
            : unpricedTokens // ignore: cast_nullable_to_non_nullable
                  as int,
        costKinds: null == costKinds
            ? _self.costKinds
            : costKinds // ignore: cast_nullable_to_non_nullable
                  as UsageCostKinds,
        cacheHit: freezed == cacheHit
            ? _self.cacheHit
            : cacheHit // ignore: cast_nullable_to_non_nullable
                  as double?,
        cacheSaved: null == cacheSaved
            ? _self.cacheSaved
            : cacheSaved // ignore: cast_nullable_to_non_nullable
                  as double,
        sessions: null == sessions
            ? _self.sessions
            : sessions // ignore: cast_nullable_to_non_nullable
                  as int,
        messages: null == messages
            ? _self.messages
            : messages // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }

  /// Create a copy of UsageTotal
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $UsageTokensCopyWith<$Res> get tokens {
    return $UsageTokensCopyWith<$Res>(_self.tokens, (value) {
      return _then(_self.copyWith(tokens: value));
    });
  }

  /// Create a copy of UsageTotal
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $UsageCostKindsCopyWith<$Res> get costKinds {
    return $UsageCostKindsCopyWith<$Res>(_self.costKinds, (value) {
      return _then(_self.copyWith(costKinds: value));
    });
  }
}

/// Adds pattern-matching-related methods to [UsageTotal].
extension UsageTotalPatterns on UsageTotal {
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
    TResult Function(_UsageTotal value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsageTotal() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_UsageTotal value) $default) {
    final _that = this;
    switch (_that) {
      case _UsageTotal():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_UsageTotal value)? $default) {
    final _that = this;
    switch (_that) {
      case _UsageTotal() when $default != null:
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
      double cost,
      int totalTokens,
      UsageTokens tokens,
      int unpricedTokens,
      UsageCostKinds costKinds,
      double? cacheHit,
      double cacheSaved,
      int sessions,
      int messages,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsageTotal() when $default != null:
        return $default(
          _that.cost,
          _that.totalTokens,
          _that.tokens,
          _that.unpricedTokens,
          _that.costKinds,
          _that.cacheHit,
          _that.cacheSaved,
          _that.sessions,
          _that.messages,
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
      double cost,
      int totalTokens,
      UsageTokens tokens,
      int unpricedTokens,
      UsageCostKinds costKinds,
      double? cacheHit,
      double cacheSaved,
      int sessions,
      int messages,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsageTotal():
        return $default(
          _that.cost,
          _that.totalTokens,
          _that.tokens,
          _that.unpricedTokens,
          _that.costKinds,
          _that.cacheHit,
          _that.cacheSaved,
          _that.sessions,
          _that.messages,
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
      double cost,
      int totalTokens,
      UsageTokens tokens,
      int unpricedTokens,
      UsageCostKinds costKinds,
      double? cacheHit,
      double cacheSaved,
      int sessions,
      int messages,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsageTotal() when $default != null:
        return $default(
          _that.cost,
          _that.totalTokens,
          _that.tokens,
          _that.unpricedTokens,
          _that.costKinds,
          _that.cacheHit,
          _that.cacheSaved,
          _that.sessions,
          _that.messages,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _UsageTotal implements UsageTotal {
  const _UsageTotal({
    required this.cost,
    required this.totalTokens,
    required this.tokens,
    required this.unpricedTokens,
    required this.costKinds,
    this.cacheHit,
    required this.cacheSaved,
    required this.sessions,
    required this.messages,
  });
  factory _UsageTotal.fromJson(Map<String, dynamic> json) => _$UsageTotalFromJson(json);

  @override
  final double cost;
  @override
  final int totalTokens;
  @override
  final UsageTokens tokens;

  /// Tokens of models with no price: in no cost.
  @override
  final int unpricedTokens;
  @override
  final UsageCostKinds costKinds;

  /// Cache reads over the prompt, 0 to 1; null with no prompt.
  @override
  final double? cacheHit;

  /// What the cache saved against the input price.
  @override
  final double cacheSaved;
  @override
  final int sessions;
  @override
  final int messages;

  /// Create a copy of UsageTotal
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$UsageTotalCopyWith<_UsageTotal> get copyWith => __$UsageTotalCopyWithImpl<_UsageTotal>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$UsageTotalToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _UsageTotal &&
            (identical(other.cost, cost) || other.cost == cost) &&
            (identical(other.totalTokens, totalTokens) || other.totalTokens == totalTokens) &&
            (identical(other.tokens, tokens) || other.tokens == tokens) &&
            (identical(other.unpricedTokens, unpricedTokens) || other.unpricedTokens == unpricedTokens) &&
            (identical(other.costKinds, costKinds) || other.costKinds == costKinds) &&
            (identical(other.cacheHit, cacheHit) || other.cacheHit == cacheHit) &&
            (identical(other.cacheSaved, cacheSaved) || other.cacheSaved == cacheSaved) &&
            (identical(other.sessions, sessions) || other.sessions == sessions) &&
            (identical(other.messages, messages) || other.messages == messages));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      cost,
      totalTokens,
      tokens,
      unpricedTokens,
      costKinds,
      cacheHit,
      cacheSaved,
      sessions,
      messages,
    );
  }

  @override
  String toString() {
    return 'UsageTotal(cost: $cost, totalTokens: $totalTokens, tokens: $tokens, unpricedTokens: $unpricedTokens, costKinds: $costKinds, cacheHit: $cacheHit, cacheSaved: $cacheSaved, sessions: $sessions, messages: $messages)';
  }
}

/// @nodoc
abstract mixin class _$UsageTotalCopyWith<$Res> implements $UsageTotalCopyWith<$Res> {
  factory _$UsageTotalCopyWith(_UsageTotal value, $Res Function(_UsageTotal) _then) = __$UsageTotalCopyWithImpl;
  @override
  @useResult
  $Res call({
    double cost,
    int totalTokens,
    UsageTokens tokens,
    int unpricedTokens,
    UsageCostKinds costKinds,
    double? cacheHit,
    double cacheSaved,
    int sessions,
    int messages,
  });

  @override
  $UsageTokensCopyWith<$Res> get tokens;
  @override
  $UsageCostKindsCopyWith<$Res> get costKinds;
}

/// @nodoc
class __$UsageTotalCopyWithImpl<$Res> implements _$UsageTotalCopyWith<$Res> {
  __$UsageTotalCopyWithImpl(this._self, this._then);

  final _UsageTotal _self;
  final $Res Function(_UsageTotal) _then;

  /// Create a copy of UsageTotal
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? cost = null,
    Object? totalTokens = null,
    Object? tokens = null,
    Object? unpricedTokens = null,
    Object? costKinds = null,
    Object? cacheHit = freezed,
    Object? cacheSaved = null,
    Object? sessions = null,
    Object? messages = null,
  }) {
    return _then(
      _UsageTotal(
        cost: null == cost
            ? _self.cost
            : cost // ignore: cast_nullable_to_non_nullable
                  as double,
        totalTokens: null == totalTokens
            ? _self.totalTokens
            : totalTokens // ignore: cast_nullable_to_non_nullable
                  as int,
        tokens: null == tokens
            ? _self.tokens
            : tokens // ignore: cast_nullable_to_non_nullable
                  as UsageTokens,
        unpricedTokens: null == unpricedTokens
            ? _self.unpricedTokens
            : unpricedTokens // ignore: cast_nullable_to_non_nullable
                  as int,
        costKinds: null == costKinds
            ? _self.costKinds
            : costKinds // ignore: cast_nullable_to_non_nullable
                  as UsageCostKinds,
        cacheHit: freezed == cacheHit
            ? _self.cacheHit
            : cacheHit // ignore: cast_nullable_to_non_nullable
                  as double?,
        cacheSaved: null == cacheSaved
            ? _self.cacheSaved
            : cacheSaved // ignore: cast_nullable_to_non_nullable
                  as double,
        sessions: null == sessions
            ? _self.sessions
            : sessions // ignore: cast_nullable_to_non_nullable
                  as int,
        messages: null == messages
            ? _self.messages
            : messages // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }

  /// Create a copy of UsageTotal
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $UsageTokensCopyWith<$Res> get tokens {
    return $UsageTokensCopyWith<$Res>(_self.tokens, (value) {
      return _then(_self.copyWith(tokens: value));
    });
  }

  /// Create a copy of UsageTotal
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $UsageCostKindsCopyWith<$Res> get costKinds {
    return $UsageCostKindsCopyWith<$Res>(_self.costKinds, (value) {
      return _then(_self.copyWith(costKinds: value));
    });
  }
}

/// @nodoc
mixin _$UsagePrevious {
  @TimestampConverter()
  DateTime get start;
  @TimestampConverter()
  DateTime get end;
  double get cost;
  int get totalTokens;
  UsageTokens get tokens;
  int get unpricedTokens;
  double? get cacheHit;
  int get sessions;

  /// Create a copy of UsagePrevious
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $UsagePreviousCopyWith<UsagePrevious> get copyWith =>
      _$UsagePreviousCopyWithImpl<UsagePrevious>(this as UsagePrevious, _$identity);

  /// Serializes this UsagePrevious to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as UsagePrevious;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is UsagePrevious &&
            (identical(other.start, _this.start) || other.start == _this.start) &&
            (identical(other.end, _this.end) || other.end == _this.end) &&
            (identical(other.cost, _this.cost) || other.cost == _this.cost) &&
            (identical(other.totalTokens, _this.totalTokens) || other.totalTokens == _this.totalTokens) &&
            (identical(other.tokens, _this.tokens) || other.tokens == _this.tokens) &&
            (identical(other.unpricedTokens, _this.unpricedTokens) || other.unpricedTokens == _this.unpricedTokens) &&
            (identical(other.cacheHit, _this.cacheHit) || other.cacheHit == _this.cacheHit) &&
            (identical(other.sessions, _this.sessions) || other.sessions == _this.sessions));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as UsagePrevious;
    return Object.hash(
      runtimeType,
      _this.start,
      _this.end,
      _this.cost,
      _this.totalTokens,
      _this.tokens,
      _this.unpricedTokens,
      _this.cacheHit,
      _this.sessions,
    );
  }

  @override
  String toString() {
    final _this = this as UsagePrevious;
    return 'UsagePrevious(start: ${_this.start}, end: ${_this.end}, cost: ${_this.cost}, totalTokens: ${_this.totalTokens}, tokens: ${_this.tokens}, unpricedTokens: ${_this.unpricedTokens}, cacheHit: ${_this.cacheHit}, sessions: ${_this.sessions})';
  }
}

/// @nodoc
abstract mixin class $UsagePreviousCopyWith<$Res> {
  factory $UsagePreviousCopyWith(UsagePrevious value, $Res Function(UsagePrevious) _then) = _$UsagePreviousCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime start,
    @TimestampConverter() DateTime end,
    double cost,
    int totalTokens,
    UsageTokens tokens,
    int unpricedTokens,
    double? cacheHit,
    int sessions,
  });

  $UsageTokensCopyWith<$Res> get tokens;
}

/// @nodoc
class _$UsagePreviousCopyWithImpl<$Res> implements $UsagePreviousCopyWith<$Res> {
  _$UsagePreviousCopyWithImpl(this._self, this._then);

  final UsagePrevious _self;
  final $Res Function(UsagePrevious) _then;

  /// Create a copy of UsagePrevious
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? start = null,
    Object? end = null,
    Object? cost = null,
    Object? totalTokens = null,
    Object? tokens = null,
    Object? unpricedTokens = null,
    Object? cacheHit = freezed,
    Object? sessions = null,
  }) {
    return _then(
      UsagePrevious(
        start: null == start
            ? _self.start
            : start // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        end: null == end
            ? _self.end
            : end // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        cost: null == cost
            ? _self.cost
            : cost // ignore: cast_nullable_to_non_nullable
                  as double,
        totalTokens: null == totalTokens
            ? _self.totalTokens
            : totalTokens // ignore: cast_nullable_to_non_nullable
                  as int,
        tokens: null == tokens
            ? _self.tokens
            : tokens // ignore: cast_nullable_to_non_nullable
                  as UsageTokens,
        unpricedTokens: null == unpricedTokens
            ? _self.unpricedTokens
            : unpricedTokens // ignore: cast_nullable_to_non_nullable
                  as int,
        cacheHit: freezed == cacheHit
            ? _self.cacheHit
            : cacheHit // ignore: cast_nullable_to_non_nullable
                  as double?,
        sessions: null == sessions
            ? _self.sessions
            : sessions // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }

  /// Create a copy of UsagePrevious
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $UsageTokensCopyWith<$Res> get tokens {
    return $UsageTokensCopyWith<$Res>(_self.tokens, (value) {
      return _then(_self.copyWith(tokens: value));
    });
  }
}

/// Adds pattern-matching-related methods to [UsagePrevious].
extension UsagePreviousPatterns on UsagePrevious {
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
    TResult Function(_UsagePrevious value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsagePrevious() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_UsagePrevious value) $default) {
    final _that = this;
    switch (_that) {
      case _UsagePrevious():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_UsagePrevious value)? $default) {
    final _that = this;
    switch (_that) {
      case _UsagePrevious() when $default != null:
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
      @TimestampConverter() DateTime start,
      @TimestampConverter() DateTime end,
      double cost,
      int totalTokens,
      UsageTokens tokens,
      int unpricedTokens,
      double? cacheHit,
      int sessions,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsagePrevious() when $default != null:
        return $default(
          _that.start,
          _that.end,
          _that.cost,
          _that.totalTokens,
          _that.tokens,
          _that.unpricedTokens,
          _that.cacheHit,
          _that.sessions,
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
      @TimestampConverter() DateTime start,
      @TimestampConverter() DateTime end,
      double cost,
      int totalTokens,
      UsageTokens tokens,
      int unpricedTokens,
      double? cacheHit,
      int sessions,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsagePrevious():
        return $default(
          _that.start,
          _that.end,
          _that.cost,
          _that.totalTokens,
          _that.tokens,
          _that.unpricedTokens,
          _that.cacheHit,
          _that.sessions,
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
      @TimestampConverter() DateTime start,
      @TimestampConverter() DateTime end,
      double cost,
      int totalTokens,
      UsageTokens tokens,
      int unpricedTokens,
      double? cacheHit,
      int sessions,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsagePrevious() when $default != null:
        return $default(
          _that.start,
          _that.end,
          _that.cost,
          _that.totalTokens,
          _that.tokens,
          _that.unpricedTokens,
          _that.cacheHit,
          _that.sessions,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _UsagePrevious implements UsagePrevious {
  const _UsagePrevious({
    @TimestampConverter() required this.start,
    @TimestampConverter() required this.end,
    required this.cost,
    required this.totalTokens,
    required this.tokens,
    required this.unpricedTokens,
    this.cacheHit,
    required this.sessions,
  });
  factory _UsagePrevious.fromJson(Map<String, dynamic> json) => _$UsagePreviousFromJson(json);

  @override
  @TimestampConverter()
  final DateTime start;
  @override
  @TimestampConverter()
  final DateTime end;
  @override
  final double cost;
  @override
  final int totalTokens;
  @override
  final UsageTokens tokens;
  @override
  final int unpricedTokens;
  @override
  final double? cacheHit;
  @override
  final int sessions;

  /// Create a copy of UsagePrevious
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$UsagePreviousCopyWith<_UsagePrevious> get copyWith =>
      __$UsagePreviousCopyWithImpl<_UsagePrevious>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$UsagePreviousToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _UsagePrevious &&
            (identical(other.start, start) || other.start == start) &&
            (identical(other.end, end) || other.end == end) &&
            (identical(other.cost, cost) || other.cost == cost) &&
            (identical(other.totalTokens, totalTokens) || other.totalTokens == totalTokens) &&
            (identical(other.tokens, tokens) || other.tokens == tokens) &&
            (identical(other.unpricedTokens, unpricedTokens) || other.unpricedTokens == unpricedTokens) &&
            (identical(other.cacheHit, cacheHit) || other.cacheHit == cacheHit) &&
            (identical(other.sessions, sessions) || other.sessions == sessions));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, start, end, cost, totalTokens, tokens, unpricedTokens, cacheHit, sessions);
  }

  @override
  String toString() {
    return 'UsagePrevious(start: $start, end: $end, cost: $cost, totalTokens: $totalTokens, tokens: $tokens, unpricedTokens: $unpricedTokens, cacheHit: $cacheHit, sessions: $sessions)';
  }
}

/// @nodoc
abstract mixin class _$UsagePreviousCopyWith<$Res> implements $UsagePreviousCopyWith<$Res> {
  factory _$UsagePreviousCopyWith(_UsagePrevious value, $Res Function(_UsagePrevious) _then) =
      __$UsagePreviousCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime start,
    @TimestampConverter() DateTime end,
    double cost,
    int totalTokens,
    UsageTokens tokens,
    int unpricedTokens,
    double? cacheHit,
    int sessions,
  });

  @override
  $UsageTokensCopyWith<$Res> get tokens;
}

/// @nodoc
class __$UsagePreviousCopyWithImpl<$Res> implements _$UsagePreviousCopyWith<$Res> {
  __$UsagePreviousCopyWithImpl(this._self, this._then);

  final _UsagePrevious _self;
  final $Res Function(_UsagePrevious) _then;

  /// Create a copy of UsagePrevious
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? start = null,
    Object? end = null,
    Object? cost = null,
    Object? totalTokens = null,
    Object? tokens = null,
    Object? unpricedTokens = null,
    Object? cacheHit = freezed,
    Object? sessions = null,
  }) {
    return _then(
      _UsagePrevious(
        start: null == start
            ? _self.start
            : start // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        end: null == end
            ? _self.end
            : end // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        cost: null == cost
            ? _self.cost
            : cost // ignore: cast_nullable_to_non_nullable
                  as double,
        totalTokens: null == totalTokens
            ? _self.totalTokens
            : totalTokens // ignore: cast_nullable_to_non_nullable
                  as int,
        tokens: null == tokens
            ? _self.tokens
            : tokens // ignore: cast_nullable_to_non_nullable
                  as UsageTokens,
        unpricedTokens: null == unpricedTokens
            ? _self.unpricedTokens
            : unpricedTokens // ignore: cast_nullable_to_non_nullable
                  as int,
        cacheHit: freezed == cacheHit
            ? _self.cacheHit
            : cacheHit // ignore: cast_nullable_to_non_nullable
                  as double?,
        sessions: null == sessions
            ? _self.sessions
            : sessions // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }

  /// Create a copy of UsagePrevious
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $UsageTokensCopyWith<$Res> get tokens {
    return $UsageTokensCopyWith<$Res>(_self.tokens, (value) {
      return _then(_self.copyWith(tokens: value));
    });
  }
}

/// @nodoc
mixin _$UsagePoint {
  @TimestampConverter()
  DateTime get start;
  double get cost;
  int get totalTokens;
  List<UsageAgentShare> get agents;

  /// Create a copy of UsagePoint
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $UsagePointCopyWith<UsagePoint> get copyWith => _$UsagePointCopyWithImpl<UsagePoint>(this as UsagePoint, _$identity);

  /// Serializes this UsagePoint to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as UsagePoint;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is UsagePoint &&
            (identical(other.start, _this.start) || other.start == _this.start) &&
            (identical(other.cost, _this.cost) || other.cost == _this.cost) &&
            (identical(other.totalTokens, _this.totalTokens) || other.totalTokens == _this.totalTokens) &&
            const DeepCollectionEquality().equals(other.agents, _this.agents));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as UsagePoint;
    return Object.hash(
      runtimeType,
      _this.start,
      _this.cost,
      _this.totalTokens,
      const DeepCollectionEquality().hash(_this.agents),
    );
  }

  @override
  String toString() {
    final _this = this as UsagePoint;
    return 'UsagePoint(start: ${_this.start}, cost: ${_this.cost}, totalTokens: ${_this.totalTokens}, agents: ${_this.agents})';
  }
}

/// @nodoc
abstract mixin class $UsagePointCopyWith<$Res> {
  factory $UsagePointCopyWith(UsagePoint value, $Res Function(UsagePoint) _then) = _$UsagePointCopyWithImpl;
  @useResult
  $Res call({@TimestampConverter() DateTime start, double cost, int totalTokens, List<UsageAgentShare> agents});
}

/// @nodoc
class _$UsagePointCopyWithImpl<$Res> implements $UsagePointCopyWith<$Res> {
  _$UsagePointCopyWithImpl(this._self, this._then);

  final UsagePoint _self;
  final $Res Function(UsagePoint) _then;

  /// Create a copy of UsagePoint
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? start = null, Object? cost = null, Object? totalTokens = null, Object? agents = null}) {
    return _then(
      UsagePoint(
        start: null == start
            ? _self.start
            : start // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        cost: null == cost
            ? _self.cost
            : cost // ignore: cast_nullable_to_non_nullable
                  as double,
        totalTokens: null == totalTokens
            ? _self.totalTokens
            : totalTokens // ignore: cast_nullable_to_non_nullable
                  as int,
        agents: null == agents
            ? _self.agents
            : agents // ignore: cast_nullable_to_non_nullable
                  as List<UsageAgentShare>,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [UsagePoint].
extension UsagePointPatterns on UsagePoint {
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
    TResult Function(_UsagePoint value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsagePoint() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_UsagePoint value) $default) {
    final _that = this;
    switch (_that) {
      case _UsagePoint():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_UsagePoint value)? $default) {
    final _that = this;
    switch (_that) {
      case _UsagePoint() when $default != null:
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
    TResult Function(@TimestampConverter() DateTime start, double cost, int totalTokens, List<UsageAgentShare> agents)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsagePoint() when $default != null:
        return $default(_that.start, _that.cost, _that.totalTokens, _that.agents);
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
    TResult Function(@TimestampConverter() DateTime start, double cost, int totalTokens, List<UsageAgentShare> agents)
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsagePoint():
        return $default(_that.start, _that.cost, _that.totalTokens, _that.agents);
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
    TResult? Function(@TimestampConverter() DateTime start, double cost, int totalTokens, List<UsageAgentShare> agents)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsagePoint() when $default != null:
        return $default(_that.start, _that.cost, _that.totalTokens, _that.agents);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _UsagePoint implements UsagePoint {
  const _UsagePoint({
    @TimestampConverter() required this.start,
    required this.cost,
    required this.totalTokens,
    List<UsageAgentShare> agents = const <UsageAgentShare>[],
  }) : _agents = agents;
  factory _UsagePoint.fromJson(Map<String, dynamic> json) => _$UsagePointFromJson(json);

  @override
  @TimestampConverter()
  final DateTime start;
  @override
  final double cost;
  @override
  final int totalTokens;
  final List<UsageAgentShare> _agents;
  @override
  @JsonKey()
  List<UsageAgentShare> get agents {
    if (_agents is EqualUnmodifiableListView) return _agents;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_agents);
  }

  /// Create a copy of UsagePoint
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$UsagePointCopyWith<_UsagePoint> get copyWith => __$UsagePointCopyWithImpl<_UsagePoint>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$UsagePointToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _UsagePoint &&
            (identical(other.start, start) || other.start == start) &&
            (identical(other.cost, cost) || other.cost == cost) &&
            (identical(other.totalTokens, totalTokens) || other.totalTokens == totalTokens) &&
            const DeepCollectionEquality().equals(other.agents, _agents));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, start, cost, totalTokens, const DeepCollectionEquality().hash(_agents));
  }

  @override
  String toString() {
    return 'UsagePoint(start: $start, cost: $cost, totalTokens: $totalTokens, agents: $agents)';
  }
}

/// @nodoc
abstract mixin class _$UsagePointCopyWith<$Res> implements $UsagePointCopyWith<$Res> {
  factory _$UsagePointCopyWith(_UsagePoint value, $Res Function(_UsagePoint) _then) = __$UsagePointCopyWithImpl;
  @override
  @useResult
  $Res call({@TimestampConverter() DateTime start, double cost, int totalTokens, List<UsageAgentShare> agents});
}

/// @nodoc
class __$UsagePointCopyWithImpl<$Res> implements _$UsagePointCopyWith<$Res> {
  __$UsagePointCopyWithImpl(this._self, this._then);

  final _UsagePoint _self;
  final $Res Function(_UsagePoint) _then;

  /// Create a copy of UsagePoint
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? start = null, Object? cost = null, Object? totalTokens = null, Object? agents = null}) {
    return _then(
      _UsagePoint(
        start: null == start
            ? _self.start
            : start // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        cost: null == cost
            ? _self.cost
            : cost // ignore: cast_nullable_to_non_nullable
                  as double,
        totalTokens: null == totalTokens
            ? _self.totalTokens
            : totalTokens // ignore: cast_nullable_to_non_nullable
                  as int,
        agents: null == agents
            ? _self._agents
            : agents // ignore: cast_nullable_to_non_nullable
                  as List<UsageAgentShare>,
      ),
    );
  }
}

/// @nodoc
mixin _$UsageAgentShare {
  String get agent;
  double get cost;
  int get totalTokens;

  /// Create a copy of UsageAgentShare
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $UsageAgentShareCopyWith<UsageAgentShare> get copyWith =>
      _$UsageAgentShareCopyWithImpl<UsageAgentShare>(this as UsageAgentShare, _$identity);

  /// Serializes this UsageAgentShare to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as UsageAgentShare;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is UsageAgentShare &&
            (identical(other.agent, _this.agent) || other.agent == _this.agent) &&
            (identical(other.cost, _this.cost) || other.cost == _this.cost) &&
            (identical(other.totalTokens, _this.totalTokens) || other.totalTokens == _this.totalTokens));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as UsageAgentShare;
    return Object.hash(runtimeType, _this.agent, _this.cost, _this.totalTokens);
  }

  @override
  String toString() {
    final _this = this as UsageAgentShare;
    return 'UsageAgentShare(agent: ${_this.agent}, cost: ${_this.cost}, totalTokens: ${_this.totalTokens})';
  }
}

/// @nodoc
abstract mixin class $UsageAgentShareCopyWith<$Res> {
  factory $UsageAgentShareCopyWith(UsageAgentShare value, $Res Function(UsageAgentShare) _then) =
      _$UsageAgentShareCopyWithImpl;
  @useResult
  $Res call({String agent, double cost, int totalTokens});
}

/// @nodoc
class _$UsageAgentShareCopyWithImpl<$Res> implements $UsageAgentShareCopyWith<$Res> {
  _$UsageAgentShareCopyWithImpl(this._self, this._then);

  final UsageAgentShare _self;
  final $Res Function(UsageAgentShare) _then;

  /// Create a copy of UsageAgentShare
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? agent = null, Object? cost = null, Object? totalTokens = null}) {
    return _then(
      UsageAgentShare(
        agent: null == agent
            ? _self.agent
            : agent // ignore: cast_nullable_to_non_nullable
                  as String,
        cost: null == cost
            ? _self.cost
            : cost // ignore: cast_nullable_to_non_nullable
                  as double,
        totalTokens: null == totalTokens
            ? _self.totalTokens
            : totalTokens // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [UsageAgentShare].
extension UsageAgentSharePatterns on UsageAgentShare {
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
    TResult Function(_UsageAgentShare value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsageAgentShare() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_UsageAgentShare value) $default) {
    final _that = this;
    switch (_that) {
      case _UsageAgentShare():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_UsageAgentShare value)? $default) {
    final _that = this;
    switch (_that) {
      case _UsageAgentShare() when $default != null:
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
    TResult Function(String agent, double cost, int totalTokens)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsageAgentShare() when $default != null:
        return $default(_that.agent, _that.cost, _that.totalTokens);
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
  TResult when<TResult extends Object?>(TResult Function(String agent, double cost, int totalTokens) $default) {
    final _that = this;
    switch (_that) {
      case _UsageAgentShare():
        return $default(_that.agent, _that.cost, _that.totalTokens);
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
    TResult? Function(String agent, double cost, int totalTokens)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsageAgentShare() when $default != null:
        return $default(_that.agent, _that.cost, _that.totalTokens);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _UsageAgentShare implements UsageAgentShare {
  const _UsageAgentShare({required this.agent, required this.cost, required this.totalTokens});
  factory _UsageAgentShare.fromJson(Map<String, dynamic> json) => _$UsageAgentShareFromJson(json);

  @override
  final String agent;
  @override
  final double cost;
  @override
  final int totalTokens;

  /// Create a copy of UsageAgentShare
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$UsageAgentShareCopyWith<_UsageAgentShare> get copyWith =>
      __$UsageAgentShareCopyWithImpl<_UsageAgentShare>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$UsageAgentShareToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _UsageAgentShare &&
            (identical(other.agent, agent) || other.agent == agent) &&
            (identical(other.cost, cost) || other.cost == cost) &&
            (identical(other.totalTokens, totalTokens) || other.totalTokens == totalTokens));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, agent, cost, totalTokens);
  }

  @override
  String toString() {
    return 'UsageAgentShare(agent: $agent, cost: $cost, totalTokens: $totalTokens)';
  }
}

/// @nodoc
abstract mixin class _$UsageAgentShareCopyWith<$Res> implements $UsageAgentShareCopyWith<$Res> {
  factory _$UsageAgentShareCopyWith(_UsageAgentShare value, $Res Function(_UsageAgentShare) _then) =
      __$UsageAgentShareCopyWithImpl;
  @override
  @useResult
  $Res call({String agent, double cost, int totalTokens});
}

/// @nodoc
class __$UsageAgentShareCopyWithImpl<$Res> implements _$UsageAgentShareCopyWith<$Res> {
  __$UsageAgentShareCopyWithImpl(this._self, this._then);

  final _UsageAgentShare _self;
  final $Res Function(_UsageAgentShare) _then;

  /// Create a copy of UsageAgentShare
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? agent = null, Object? cost = null, Object? totalTokens = null}) {
    return _then(
      _UsageAgentShare(
        agent: null == agent
            ? _self.agent
            : agent // ignore: cast_nullable_to_non_nullable
                  as String,
        cost: null == cost
            ? _self.cost
            : cost // ignore: cast_nullable_to_non_nullable
                  as double,
        totalTokens: null == totalTokens
            ? _self.totalTokens
            : totalTokens // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// @nodoc
mixin _$UsageAgentRow {
  /// The box's agent id (`claude`).
  String get agent;

  /// Its name as the Studio shows it (`Claude Code`).
  String get label;
  double get cost;
  int get totalTokens;
  UsageTokens get tokens;
  double? get cacheHit;
  int get sessions;
  int get messages;
  @NullableTimestampConverter()
  DateTime? get last;

  /// Create a copy of UsageAgentRow
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $UsageAgentRowCopyWith<UsageAgentRow> get copyWith =>
      _$UsageAgentRowCopyWithImpl<UsageAgentRow>(this as UsageAgentRow, _$identity);

  /// Serializes this UsageAgentRow to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as UsageAgentRow;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is UsageAgentRow &&
            (identical(other.agent, _this.agent) || other.agent == _this.agent) &&
            (identical(other.label, _this.label) || other.label == _this.label) &&
            (identical(other.cost, _this.cost) || other.cost == _this.cost) &&
            (identical(other.totalTokens, _this.totalTokens) || other.totalTokens == _this.totalTokens) &&
            (identical(other.tokens, _this.tokens) || other.tokens == _this.tokens) &&
            (identical(other.cacheHit, _this.cacheHit) || other.cacheHit == _this.cacheHit) &&
            (identical(other.sessions, _this.sessions) || other.sessions == _this.sessions) &&
            (identical(other.messages, _this.messages) || other.messages == _this.messages) &&
            (identical(other.last, _this.last) || other.last == _this.last));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as UsageAgentRow;
    return Object.hash(
      runtimeType,
      _this.agent,
      _this.label,
      _this.cost,
      _this.totalTokens,
      _this.tokens,
      _this.cacheHit,
      _this.sessions,
      _this.messages,
      _this.last,
    );
  }

  @override
  String toString() {
    final _this = this as UsageAgentRow;
    return 'UsageAgentRow(agent: ${_this.agent}, label: ${_this.label}, cost: ${_this.cost}, totalTokens: ${_this.totalTokens}, tokens: ${_this.tokens}, cacheHit: ${_this.cacheHit}, sessions: ${_this.sessions}, messages: ${_this.messages}, last: ${_this.last})';
  }
}

/// @nodoc
abstract mixin class $UsageAgentRowCopyWith<$Res> {
  factory $UsageAgentRowCopyWith(UsageAgentRow value, $Res Function(UsageAgentRow) _then) = _$UsageAgentRowCopyWithImpl;
  @useResult
  $Res call({
    String agent,
    String label,
    double cost,
    int totalTokens,
    UsageTokens tokens,
    double? cacheHit,
    int sessions,
    int messages,
    @NullableTimestampConverter() DateTime? last,
  });

  $UsageTokensCopyWith<$Res> get tokens;
}

/// @nodoc
class _$UsageAgentRowCopyWithImpl<$Res> implements $UsageAgentRowCopyWith<$Res> {
  _$UsageAgentRowCopyWithImpl(this._self, this._then);

  final UsageAgentRow _self;
  final $Res Function(UsageAgentRow) _then;

  /// Create a copy of UsageAgentRow
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? agent = null,
    Object? label = null,
    Object? cost = null,
    Object? totalTokens = null,
    Object? tokens = null,
    Object? cacheHit = freezed,
    Object? sessions = null,
    Object? messages = null,
    Object? last = freezed,
  }) {
    return _then(
      UsageAgentRow(
        agent: null == agent
            ? _self.agent
            : agent // ignore: cast_nullable_to_non_nullable
                  as String,
        label: null == label
            ? _self.label
            : label // ignore: cast_nullable_to_non_nullable
                  as String,
        cost: null == cost
            ? _self.cost
            : cost // ignore: cast_nullable_to_non_nullable
                  as double,
        totalTokens: null == totalTokens
            ? _self.totalTokens
            : totalTokens // ignore: cast_nullable_to_non_nullable
                  as int,
        tokens: null == tokens
            ? _self.tokens
            : tokens // ignore: cast_nullable_to_non_nullable
                  as UsageTokens,
        cacheHit: freezed == cacheHit
            ? _self.cacheHit
            : cacheHit // ignore: cast_nullable_to_non_nullable
                  as double?,
        sessions: null == sessions
            ? _self.sessions
            : sessions // ignore: cast_nullable_to_non_nullable
                  as int,
        messages: null == messages
            ? _self.messages
            : messages // ignore: cast_nullable_to_non_nullable
                  as int,
        last: freezed == last
            ? _self.last
            : last // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
      ),
    );
  }

  /// Create a copy of UsageAgentRow
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $UsageTokensCopyWith<$Res> get tokens {
    return $UsageTokensCopyWith<$Res>(_self.tokens, (value) {
      return _then(_self.copyWith(tokens: value));
    });
  }
}

/// Adds pattern-matching-related methods to [UsageAgentRow].
extension UsageAgentRowPatterns on UsageAgentRow {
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
    TResult Function(_UsageAgentRow value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsageAgentRow() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_UsageAgentRow value) $default) {
    final _that = this;
    switch (_that) {
      case _UsageAgentRow():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_UsageAgentRow value)? $default) {
    final _that = this;
    switch (_that) {
      case _UsageAgentRow() when $default != null:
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
      String agent,
      String label,
      double cost,
      int totalTokens,
      UsageTokens tokens,
      double? cacheHit,
      int sessions,
      int messages,
      @NullableTimestampConverter() DateTime? last,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsageAgentRow() when $default != null:
        return $default(
          _that.agent,
          _that.label,
          _that.cost,
          _that.totalTokens,
          _that.tokens,
          _that.cacheHit,
          _that.sessions,
          _that.messages,
          _that.last,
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
      String agent,
      String label,
      double cost,
      int totalTokens,
      UsageTokens tokens,
      double? cacheHit,
      int sessions,
      int messages,
      @NullableTimestampConverter() DateTime? last,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsageAgentRow():
        return $default(
          _that.agent,
          _that.label,
          _that.cost,
          _that.totalTokens,
          _that.tokens,
          _that.cacheHit,
          _that.sessions,
          _that.messages,
          _that.last,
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
      String agent,
      String label,
      double cost,
      int totalTokens,
      UsageTokens tokens,
      double? cacheHit,
      int sessions,
      int messages,
      @NullableTimestampConverter() DateTime? last,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsageAgentRow() when $default != null:
        return $default(
          _that.agent,
          _that.label,
          _that.cost,
          _that.totalTokens,
          _that.tokens,
          _that.cacheHit,
          _that.sessions,
          _that.messages,
          _that.last,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _UsageAgentRow implements UsageAgentRow {
  const _UsageAgentRow({
    required this.agent,
    required this.label,
    required this.cost,
    required this.totalTokens,
    required this.tokens,
    this.cacheHit,
    required this.sessions,
    required this.messages,
    @NullableTimestampConverter() this.last,
  });
  factory _UsageAgentRow.fromJson(Map<String, dynamic> json) => _$UsageAgentRowFromJson(json);

  /// The box's agent id (`claude`).
  @override
  final String agent;

  /// Its name as the Studio shows it (`Claude Code`).
  @override
  final String label;
  @override
  final double cost;
  @override
  final int totalTokens;
  @override
  final UsageTokens tokens;
  @override
  final double? cacheHit;
  @override
  final int sessions;
  @override
  final int messages;
  @override
  @NullableTimestampConverter()
  final DateTime? last;

  /// Create a copy of UsageAgentRow
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$UsageAgentRowCopyWith<_UsageAgentRow> get copyWith =>
      __$UsageAgentRowCopyWithImpl<_UsageAgentRow>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$UsageAgentRowToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _UsageAgentRow &&
            (identical(other.agent, agent) || other.agent == agent) &&
            (identical(other.label, label) || other.label == label) &&
            (identical(other.cost, cost) || other.cost == cost) &&
            (identical(other.totalTokens, totalTokens) || other.totalTokens == totalTokens) &&
            (identical(other.tokens, tokens) || other.tokens == tokens) &&
            (identical(other.cacheHit, cacheHit) || other.cacheHit == cacheHit) &&
            (identical(other.sessions, sessions) || other.sessions == sessions) &&
            (identical(other.messages, messages) || other.messages == messages) &&
            (identical(other.last, last) || other.last == last));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, agent, label, cost, totalTokens, tokens, cacheHit, sessions, messages, last);
  }

  @override
  String toString() {
    return 'UsageAgentRow(agent: $agent, label: $label, cost: $cost, totalTokens: $totalTokens, tokens: $tokens, cacheHit: $cacheHit, sessions: $sessions, messages: $messages, last: $last)';
  }
}

/// @nodoc
abstract mixin class _$UsageAgentRowCopyWith<$Res> implements $UsageAgentRowCopyWith<$Res> {
  factory _$UsageAgentRowCopyWith(_UsageAgentRow value, $Res Function(_UsageAgentRow) _then) =
      __$UsageAgentRowCopyWithImpl;
  @override
  @useResult
  $Res call({
    String agent,
    String label,
    double cost,
    int totalTokens,
    UsageTokens tokens,
    double? cacheHit,
    int sessions,
    int messages,
    @NullableTimestampConverter() DateTime? last,
  });

  @override
  $UsageTokensCopyWith<$Res> get tokens;
}

/// @nodoc
class __$UsageAgentRowCopyWithImpl<$Res> implements _$UsageAgentRowCopyWith<$Res> {
  __$UsageAgentRowCopyWithImpl(this._self, this._then);

  final _UsageAgentRow _self;
  final $Res Function(_UsageAgentRow) _then;

  /// Create a copy of UsageAgentRow
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? agent = null,
    Object? label = null,
    Object? cost = null,
    Object? totalTokens = null,
    Object? tokens = null,
    Object? cacheHit = freezed,
    Object? sessions = null,
    Object? messages = null,
    Object? last = freezed,
  }) {
    return _then(
      _UsageAgentRow(
        agent: null == agent
            ? _self.agent
            : agent // ignore: cast_nullable_to_non_nullable
                  as String,
        label: null == label
            ? _self.label
            : label // ignore: cast_nullable_to_non_nullable
                  as String,
        cost: null == cost
            ? _self.cost
            : cost // ignore: cast_nullable_to_non_nullable
                  as double,
        totalTokens: null == totalTokens
            ? _self.totalTokens
            : totalTokens // ignore: cast_nullable_to_non_nullable
                  as int,
        tokens: null == tokens
            ? _self.tokens
            : tokens // ignore: cast_nullable_to_non_nullable
                  as UsageTokens,
        cacheHit: freezed == cacheHit
            ? _self.cacheHit
            : cacheHit // ignore: cast_nullable_to_non_nullable
                  as double?,
        sessions: null == sessions
            ? _self.sessions
            : sessions // ignore: cast_nullable_to_non_nullable
                  as int,
        messages: null == messages
            ? _self.messages
            : messages // ignore: cast_nullable_to_non_nullable
                  as int,
        last: freezed == last
            ? _self.last
            : last // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
      ),
    );
  }

  /// Create a copy of UsageAgentRow
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $UsageTokensCopyWith<$Res> get tokens {
    return $UsageTokensCopyWith<$Res>(_self.tokens, (value) {
      return _then(_self.copyWith(tokens: value));
    });
  }
}

/// @nodoc
mixin _$UsageModelRow {
  String get model;
  double get cost;
  int get totalTokens;
  UsageTokens get tokens;
  double? get cacheHit;
  int get messages;

  /// Its list price; null when the box has none.
  UsagePrice? get price;

  /// Create a copy of UsageModelRow
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $UsageModelRowCopyWith<UsageModelRow> get copyWith =>
      _$UsageModelRowCopyWithImpl<UsageModelRow>(this as UsageModelRow, _$identity);

  /// Serializes this UsageModelRow to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as UsageModelRow;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is UsageModelRow &&
            (identical(other.model, _this.model) || other.model == _this.model) &&
            (identical(other.cost, _this.cost) || other.cost == _this.cost) &&
            (identical(other.totalTokens, _this.totalTokens) || other.totalTokens == _this.totalTokens) &&
            (identical(other.tokens, _this.tokens) || other.tokens == _this.tokens) &&
            (identical(other.cacheHit, _this.cacheHit) || other.cacheHit == _this.cacheHit) &&
            (identical(other.messages, _this.messages) || other.messages == _this.messages) &&
            (identical(other.price, _this.price) || other.price == _this.price));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as UsageModelRow;
    return Object.hash(
      runtimeType,
      _this.model,
      _this.cost,
      _this.totalTokens,
      _this.tokens,
      _this.cacheHit,
      _this.messages,
      _this.price,
    );
  }

  @override
  String toString() {
    final _this = this as UsageModelRow;
    return 'UsageModelRow(model: ${_this.model}, cost: ${_this.cost}, totalTokens: ${_this.totalTokens}, tokens: ${_this.tokens}, cacheHit: ${_this.cacheHit}, messages: ${_this.messages}, price: ${_this.price})';
  }
}

/// @nodoc
abstract mixin class $UsageModelRowCopyWith<$Res> {
  factory $UsageModelRowCopyWith(UsageModelRow value, $Res Function(UsageModelRow) _then) = _$UsageModelRowCopyWithImpl;
  @useResult
  $Res call({
    String model,
    double cost,
    int totalTokens,
    UsageTokens tokens,
    double? cacheHit,
    int messages,
    UsagePrice? price,
  });

  $UsageTokensCopyWith<$Res> get tokens;
  $UsagePriceCopyWith<$Res>? get price;
}

/// @nodoc
class _$UsageModelRowCopyWithImpl<$Res> implements $UsageModelRowCopyWith<$Res> {
  _$UsageModelRowCopyWithImpl(this._self, this._then);

  final UsageModelRow _self;
  final $Res Function(UsageModelRow) _then;

  /// Create a copy of UsageModelRow
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? model = null,
    Object? cost = null,
    Object? totalTokens = null,
    Object? tokens = null,
    Object? cacheHit = freezed,
    Object? messages = null,
    Object? price = freezed,
  }) {
    return _then(
      UsageModelRow(
        model: null == model
            ? _self.model
            : model // ignore: cast_nullable_to_non_nullable
                  as String,
        cost: null == cost
            ? _self.cost
            : cost // ignore: cast_nullable_to_non_nullable
                  as double,
        totalTokens: null == totalTokens
            ? _self.totalTokens
            : totalTokens // ignore: cast_nullable_to_non_nullable
                  as int,
        tokens: null == tokens
            ? _self.tokens
            : tokens // ignore: cast_nullable_to_non_nullable
                  as UsageTokens,
        cacheHit: freezed == cacheHit
            ? _self.cacheHit
            : cacheHit // ignore: cast_nullable_to_non_nullable
                  as double?,
        messages: null == messages
            ? _self.messages
            : messages // ignore: cast_nullable_to_non_nullable
                  as int,
        price: freezed == price
            ? _self.price
            : price // ignore: cast_nullable_to_non_nullable
                  as UsagePrice?,
      ),
    );
  }

  /// Create a copy of UsageModelRow
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $UsageTokensCopyWith<$Res> get tokens {
    return $UsageTokensCopyWith<$Res>(_self.tokens, (value) {
      return _then(_self.copyWith(tokens: value));
    });
  }

  /// Create a copy of UsageModelRow
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $UsagePriceCopyWith<$Res>? get price {
    if (_self.price == null) {
      return null;
    }

    return $UsagePriceCopyWith<$Res>(_self.price!, (value) {
      return _then(_self.copyWith(price: value));
    });
  }
}

/// Adds pattern-matching-related methods to [UsageModelRow].
extension UsageModelRowPatterns on UsageModelRow {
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
    TResult Function(_UsageModelRow value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsageModelRow() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_UsageModelRow value) $default) {
    final _that = this;
    switch (_that) {
      case _UsageModelRow():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_UsageModelRow value)? $default) {
    final _that = this;
    switch (_that) {
      case _UsageModelRow() when $default != null:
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
      String model,
      double cost,
      int totalTokens,
      UsageTokens tokens,
      double? cacheHit,
      int messages,
      UsagePrice? price,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsageModelRow() when $default != null:
        return $default(
          _that.model,
          _that.cost,
          _that.totalTokens,
          _that.tokens,
          _that.cacheHit,
          _that.messages,
          _that.price,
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
      String model,
      double cost,
      int totalTokens,
      UsageTokens tokens,
      double? cacheHit,
      int messages,
      UsagePrice? price,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsageModelRow():
        return $default(
          _that.model,
          _that.cost,
          _that.totalTokens,
          _that.tokens,
          _that.cacheHit,
          _that.messages,
          _that.price,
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
      String model,
      double cost,
      int totalTokens,
      UsageTokens tokens,
      double? cacheHit,
      int messages,
      UsagePrice? price,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsageModelRow() when $default != null:
        return $default(
          _that.model,
          _that.cost,
          _that.totalTokens,
          _that.tokens,
          _that.cacheHit,
          _that.messages,
          _that.price,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _UsageModelRow implements UsageModelRow {
  const _UsageModelRow({
    required this.model,
    required this.cost,
    required this.totalTokens,
    required this.tokens,
    this.cacheHit,
    required this.messages,
    this.price,
  });
  factory _UsageModelRow.fromJson(Map<String, dynamic> json) => _$UsageModelRowFromJson(json);

  @override
  final String model;
  @override
  final double cost;
  @override
  final int totalTokens;
  @override
  final UsageTokens tokens;
  @override
  final double? cacheHit;
  @override
  final int messages;

  /// Its list price; null when the box has none.
  @override
  final UsagePrice? price;

  /// Create a copy of UsageModelRow
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$UsageModelRowCopyWith<_UsageModelRow> get copyWith =>
      __$UsageModelRowCopyWithImpl<_UsageModelRow>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$UsageModelRowToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _UsageModelRow &&
            (identical(other.model, model) || other.model == model) &&
            (identical(other.cost, cost) || other.cost == cost) &&
            (identical(other.totalTokens, totalTokens) || other.totalTokens == totalTokens) &&
            (identical(other.tokens, tokens) || other.tokens == tokens) &&
            (identical(other.cacheHit, cacheHit) || other.cacheHit == cacheHit) &&
            (identical(other.messages, messages) || other.messages == messages) &&
            (identical(other.price, price) || other.price == price));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, model, cost, totalTokens, tokens, cacheHit, messages, price);
  }

  @override
  String toString() {
    return 'UsageModelRow(model: $model, cost: $cost, totalTokens: $totalTokens, tokens: $tokens, cacheHit: $cacheHit, messages: $messages, price: $price)';
  }
}

/// @nodoc
abstract mixin class _$UsageModelRowCopyWith<$Res> implements $UsageModelRowCopyWith<$Res> {
  factory _$UsageModelRowCopyWith(_UsageModelRow value, $Res Function(_UsageModelRow) _then) =
      __$UsageModelRowCopyWithImpl;
  @override
  @useResult
  $Res call({
    String model,
    double cost,
    int totalTokens,
    UsageTokens tokens,
    double? cacheHit,
    int messages,
    UsagePrice? price,
  });

  @override
  $UsageTokensCopyWith<$Res> get tokens;
  @override
  $UsagePriceCopyWith<$Res>? get price;
}

/// @nodoc
class __$UsageModelRowCopyWithImpl<$Res> implements _$UsageModelRowCopyWith<$Res> {
  __$UsageModelRowCopyWithImpl(this._self, this._then);

  final _UsageModelRow _self;
  final $Res Function(_UsageModelRow) _then;

  /// Create a copy of UsageModelRow
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? model = null,
    Object? cost = null,
    Object? totalTokens = null,
    Object? tokens = null,
    Object? cacheHit = freezed,
    Object? messages = null,
    Object? price = freezed,
  }) {
    return _then(
      _UsageModelRow(
        model: null == model
            ? _self.model
            : model // ignore: cast_nullable_to_non_nullable
                  as String,
        cost: null == cost
            ? _self.cost
            : cost // ignore: cast_nullable_to_non_nullable
                  as double,
        totalTokens: null == totalTokens
            ? _self.totalTokens
            : totalTokens // ignore: cast_nullable_to_non_nullable
                  as int,
        tokens: null == tokens
            ? _self.tokens
            : tokens // ignore: cast_nullable_to_non_nullable
                  as UsageTokens,
        cacheHit: freezed == cacheHit
            ? _self.cacheHit
            : cacheHit // ignore: cast_nullable_to_non_nullable
                  as double?,
        messages: null == messages
            ? _self.messages
            : messages // ignore: cast_nullable_to_non_nullable
                  as int,
        price: freezed == price
            ? _self.price
            : price // ignore: cast_nullable_to_non_nullable
                  as UsagePrice?,
      ),
    );
  }

  /// Create a copy of UsageModelRow
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $UsageTokensCopyWith<$Res> get tokens {
    return $UsageTokensCopyWith<$Res>(_self.tokens, (value) {
      return _then(_self.copyWith(tokens: value));
    });
  }

  /// Create a copy of UsageModelRow
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $UsagePriceCopyWith<$Res>? get price {
    if (_self.price == null) {
      return null;
    }

    return $UsagePriceCopyWith<$Res>(_self.price!, (value) {
      return _then(_self.copyWith(price: value));
    });
  }
}

/// @nodoc
mixin _$UsagePrice {
  double get input;
  double get output;
  double get cacheRead;

  /// Create a copy of UsagePrice
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $UsagePriceCopyWith<UsagePrice> get copyWith => _$UsagePriceCopyWithImpl<UsagePrice>(this as UsagePrice, _$identity);

  /// Serializes this UsagePrice to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as UsagePrice;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is UsagePrice &&
            (identical(other.input, _this.input) || other.input == _this.input) &&
            (identical(other.output, _this.output) || other.output == _this.output) &&
            (identical(other.cacheRead, _this.cacheRead) || other.cacheRead == _this.cacheRead));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as UsagePrice;
    return Object.hash(runtimeType, _this.input, _this.output, _this.cacheRead);
  }

  @override
  String toString() {
    final _this = this as UsagePrice;
    return 'UsagePrice(input: ${_this.input}, output: ${_this.output}, cacheRead: ${_this.cacheRead})';
  }
}

/// @nodoc
abstract mixin class $UsagePriceCopyWith<$Res> {
  factory $UsagePriceCopyWith(UsagePrice value, $Res Function(UsagePrice) _then) = _$UsagePriceCopyWithImpl;
  @useResult
  $Res call({double input, double output, double cacheRead});
}

/// @nodoc
class _$UsagePriceCopyWithImpl<$Res> implements $UsagePriceCopyWith<$Res> {
  _$UsagePriceCopyWithImpl(this._self, this._then);

  final UsagePrice _self;
  final $Res Function(UsagePrice) _then;

  /// Create a copy of UsagePrice
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? input = null, Object? output = null, Object? cacheRead = null}) {
    return _then(
      UsagePrice(
        input: null == input
            ? _self.input
            : input // ignore: cast_nullable_to_non_nullable
                  as double,
        output: null == output
            ? _self.output
            : output // ignore: cast_nullable_to_non_nullable
                  as double,
        cacheRead: null == cacheRead
            ? _self.cacheRead
            : cacheRead // ignore: cast_nullable_to_non_nullable
                  as double,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [UsagePrice].
extension UsagePricePatterns on UsagePrice {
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
    TResult Function(_UsagePrice value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsagePrice() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_UsagePrice value) $default) {
    final _that = this;
    switch (_that) {
      case _UsagePrice():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_UsagePrice value)? $default) {
    final _that = this;
    switch (_that) {
      case _UsagePrice() when $default != null:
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
    TResult Function(double input, double output, double cacheRead)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsagePrice() when $default != null:
        return $default(_that.input, _that.output, _that.cacheRead);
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
  TResult when<TResult extends Object?>(TResult Function(double input, double output, double cacheRead) $default) {
    final _that = this;
    switch (_that) {
      case _UsagePrice():
        return $default(_that.input, _that.output, _that.cacheRead);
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
    TResult? Function(double input, double output, double cacheRead)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsagePrice() when $default != null:
        return $default(_that.input, _that.output, _that.cacheRead);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _UsagePrice implements UsagePrice {
  const _UsagePrice({required this.input, required this.output, required this.cacheRead});
  factory _UsagePrice.fromJson(Map<String, dynamic> json) => _$UsagePriceFromJson(json);

  @override
  final double input;
  @override
  final double output;
  @override
  final double cacheRead;

  /// Create a copy of UsagePrice
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$UsagePriceCopyWith<_UsagePrice> get copyWith => __$UsagePriceCopyWithImpl<_UsagePrice>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$UsagePriceToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _UsagePrice &&
            (identical(other.input, input) || other.input == input) &&
            (identical(other.output, output) || other.output == output) &&
            (identical(other.cacheRead, cacheRead) || other.cacheRead == cacheRead));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, input, output, cacheRead);
  }

  @override
  String toString() {
    return 'UsagePrice(input: $input, output: $output, cacheRead: $cacheRead)';
  }
}

/// @nodoc
abstract mixin class _$UsagePriceCopyWith<$Res> implements $UsagePriceCopyWith<$Res> {
  factory _$UsagePriceCopyWith(_UsagePrice value, $Res Function(_UsagePrice) _then) = __$UsagePriceCopyWithImpl;
  @override
  @useResult
  $Res call({double input, double output, double cacheRead});
}

/// @nodoc
class __$UsagePriceCopyWithImpl<$Res> implements _$UsagePriceCopyWith<$Res> {
  __$UsagePriceCopyWithImpl(this._self, this._then);

  final _UsagePrice _self;
  final $Res Function(_UsagePrice) _then;

  /// Create a copy of UsagePrice
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? input = null, Object? output = null, Object? cacheRead = null}) {
    return _then(
      _UsagePrice(
        input: null == input
            ? _self.input
            : input // ignore: cast_nullable_to_non_nullable
                  as double,
        output: null == output
            ? _self.output
            : output // ignore: cast_nullable_to_non_nullable
                  as double,
        cacheRead: null == cacheRead
            ? _self.cacheRead
            : cacheRead // ignore: cast_nullable_to_non_nullable
                  as double,
      ),
    );
  }
}

/// @nodoc
mixin _$UsageWorktreeRow {
  /// Its short name (`shop-api · retry-jitter`).
  String get worktree;

  /// With the home as `~`.
  String get path;
  String? get branch;
  String get agent;
  double get cost;
  int get totalTokens;
  int get sessions;
  @NullableTimestampConverter()
  DateTime? get last;

  /// Create a copy of UsageWorktreeRow
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $UsageWorktreeRowCopyWith<UsageWorktreeRow> get copyWith =>
      _$UsageWorktreeRowCopyWithImpl<UsageWorktreeRow>(this as UsageWorktreeRow, _$identity);

  /// Serializes this UsageWorktreeRow to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as UsageWorktreeRow;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is UsageWorktreeRow &&
            (identical(other.worktree, _this.worktree) || other.worktree == _this.worktree) &&
            (identical(other.path, _this.path) || other.path == _this.path) &&
            (identical(other.branch, _this.branch) || other.branch == _this.branch) &&
            (identical(other.agent, _this.agent) || other.agent == _this.agent) &&
            (identical(other.cost, _this.cost) || other.cost == _this.cost) &&
            (identical(other.totalTokens, _this.totalTokens) || other.totalTokens == _this.totalTokens) &&
            (identical(other.sessions, _this.sessions) || other.sessions == _this.sessions) &&
            (identical(other.last, _this.last) || other.last == _this.last));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as UsageWorktreeRow;
    return Object.hash(
      runtimeType,
      _this.worktree,
      _this.path,
      _this.branch,
      _this.agent,
      _this.cost,
      _this.totalTokens,
      _this.sessions,
      _this.last,
    );
  }

  @override
  String toString() {
    final _this = this as UsageWorktreeRow;
    return 'UsageWorktreeRow(worktree: ${_this.worktree}, path: ${_this.path}, branch: ${_this.branch}, agent: ${_this.agent}, cost: ${_this.cost}, totalTokens: ${_this.totalTokens}, sessions: ${_this.sessions}, last: ${_this.last})';
  }
}

/// @nodoc
abstract mixin class $UsageWorktreeRowCopyWith<$Res> {
  factory $UsageWorktreeRowCopyWith(UsageWorktreeRow value, $Res Function(UsageWorktreeRow) _then) =
      _$UsageWorktreeRowCopyWithImpl;
  @useResult
  $Res call({
    String worktree,
    String path,
    String? branch,
    String agent,
    double cost,
    int totalTokens,
    int sessions,
    @NullableTimestampConverter() DateTime? last,
  });
}

/// @nodoc
class _$UsageWorktreeRowCopyWithImpl<$Res> implements $UsageWorktreeRowCopyWith<$Res> {
  _$UsageWorktreeRowCopyWithImpl(this._self, this._then);

  final UsageWorktreeRow _self;
  final $Res Function(UsageWorktreeRow) _then;

  /// Create a copy of UsageWorktreeRow
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? worktree = null,
    Object? path = null,
    Object? branch = freezed,
    Object? agent = null,
    Object? cost = null,
    Object? totalTokens = null,
    Object? sessions = null,
    Object? last = freezed,
  }) {
    return _then(
      UsageWorktreeRow(
        worktree: null == worktree
            ? _self.worktree
            : worktree // ignore: cast_nullable_to_non_nullable
                  as String,
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        branch: freezed == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String?,
        agent: null == agent
            ? _self.agent
            : agent // ignore: cast_nullable_to_non_nullable
                  as String,
        cost: null == cost
            ? _self.cost
            : cost // ignore: cast_nullable_to_non_nullable
                  as double,
        totalTokens: null == totalTokens
            ? _self.totalTokens
            : totalTokens // ignore: cast_nullable_to_non_nullable
                  as int,
        sessions: null == sessions
            ? _self.sessions
            : sessions // ignore: cast_nullable_to_non_nullable
                  as int,
        last: freezed == last
            ? _self.last
            : last // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [UsageWorktreeRow].
extension UsageWorktreeRowPatterns on UsageWorktreeRow {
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
    TResult Function(_UsageWorktreeRow value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsageWorktreeRow() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_UsageWorktreeRow value) $default) {
    final _that = this;
    switch (_that) {
      case _UsageWorktreeRow():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_UsageWorktreeRow value)? $default) {
    final _that = this;
    switch (_that) {
      case _UsageWorktreeRow() when $default != null:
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
      String worktree,
      String path,
      String? branch,
      String agent,
      double cost,
      int totalTokens,
      int sessions,
      @NullableTimestampConverter() DateTime? last,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UsageWorktreeRow() when $default != null:
        return $default(
          _that.worktree,
          _that.path,
          _that.branch,
          _that.agent,
          _that.cost,
          _that.totalTokens,
          _that.sessions,
          _that.last,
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
      String worktree,
      String path,
      String? branch,
      String agent,
      double cost,
      int totalTokens,
      int sessions,
      @NullableTimestampConverter() DateTime? last,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsageWorktreeRow():
        return $default(
          _that.worktree,
          _that.path,
          _that.branch,
          _that.agent,
          _that.cost,
          _that.totalTokens,
          _that.sessions,
          _that.last,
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
      String worktree,
      String path,
      String? branch,
      String agent,
      double cost,
      int totalTokens,
      int sessions,
      @NullableTimestampConverter() DateTime? last,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UsageWorktreeRow() when $default != null:
        return $default(
          _that.worktree,
          _that.path,
          _that.branch,
          _that.agent,
          _that.cost,
          _that.totalTokens,
          _that.sessions,
          _that.last,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _UsageWorktreeRow implements UsageWorktreeRow {
  const _UsageWorktreeRow({
    required this.worktree,
    required this.path,
    this.branch,
    required this.agent,
    required this.cost,
    required this.totalTokens,
    required this.sessions,
    @NullableTimestampConverter() this.last,
  });
  factory _UsageWorktreeRow.fromJson(Map<String, dynamic> json) => _$UsageWorktreeRowFromJson(json);

  /// Its short name (`shop-api · retry-jitter`).
  @override
  final String worktree;

  /// With the home as `~`.
  @override
  final String path;
  @override
  final String? branch;
  @override
  final String agent;
  @override
  final double cost;
  @override
  final int totalTokens;
  @override
  final int sessions;
  @override
  @NullableTimestampConverter()
  final DateTime? last;

  /// Create a copy of UsageWorktreeRow
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$UsageWorktreeRowCopyWith<_UsageWorktreeRow> get copyWith =>
      __$UsageWorktreeRowCopyWithImpl<_UsageWorktreeRow>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$UsageWorktreeRowToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _UsageWorktreeRow &&
            (identical(other.worktree, worktree) || other.worktree == worktree) &&
            (identical(other.path, path) || other.path == path) &&
            (identical(other.branch, branch) || other.branch == branch) &&
            (identical(other.agent, agent) || other.agent == agent) &&
            (identical(other.cost, cost) || other.cost == cost) &&
            (identical(other.totalTokens, totalTokens) || other.totalTokens == totalTokens) &&
            (identical(other.sessions, sessions) || other.sessions == sessions) &&
            (identical(other.last, last) || other.last == last));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, worktree, path, branch, agent, cost, totalTokens, sessions, last);
  }

  @override
  String toString() {
    return 'UsageWorktreeRow(worktree: $worktree, path: $path, branch: $branch, agent: $agent, cost: $cost, totalTokens: $totalTokens, sessions: $sessions, last: $last)';
  }
}

/// @nodoc
abstract mixin class _$UsageWorktreeRowCopyWith<$Res> implements $UsageWorktreeRowCopyWith<$Res> {
  factory _$UsageWorktreeRowCopyWith(_UsageWorktreeRow value, $Res Function(_UsageWorktreeRow) _then) =
      __$UsageWorktreeRowCopyWithImpl;
  @override
  @useResult
  $Res call({
    String worktree,
    String path,
    String? branch,
    String agent,
    double cost,
    int totalTokens,
    int sessions,
    @NullableTimestampConverter() DateTime? last,
  });
}

/// @nodoc
class __$UsageWorktreeRowCopyWithImpl<$Res> implements _$UsageWorktreeRowCopyWith<$Res> {
  __$UsageWorktreeRowCopyWithImpl(this._self, this._then);

  final _UsageWorktreeRow _self;
  final $Res Function(_UsageWorktreeRow) _then;

  /// Create a copy of UsageWorktreeRow
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? worktree = null,
    Object? path = null,
    Object? branch = freezed,
    Object? agent = null,
    Object? cost = null,
    Object? totalTokens = null,
    Object? sessions = null,
    Object? last = freezed,
  }) {
    return _then(
      _UsageWorktreeRow(
        worktree: null == worktree
            ? _self.worktree
            : worktree // ignore: cast_nullable_to_non_nullable
                  as String,
        path: null == path
            ? _self.path
            : path // ignore: cast_nullable_to_non_nullable
                  as String,
        branch: freezed == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String?,
        agent: null == agent
            ? _self.agent
            : agent // ignore: cast_nullable_to_non_nullable
                  as String,
        cost: null == cost
            ? _self.cost
            : cost // ignore: cast_nullable_to_non_nullable
                  as double,
        totalTokens: null == totalTokens
            ? _self.totalTokens
            : totalTokens // ignore: cast_nullable_to_non_nullable
                  as int,
        sessions: null == sessions
            ? _self.sessions
            : sessions // ignore: cast_nullable_to_non_nullable
                  as int,
        last: freezed == last
            ? _self.last
            : last // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
      ),
    );
  }
}
