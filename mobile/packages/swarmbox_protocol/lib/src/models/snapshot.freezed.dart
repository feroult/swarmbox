// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'snapshot.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Snapshot {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  String get epoch;
  @SeqConverter()
  Seq get headSeq;
  String? get activeAgentId;

  /// In tab order.
  List<Agent> get agents;

  /// In the Studio's group order.
  List<Folder> get folders;
  List<Worktree> get worktrees;
  List<Parked> get parked;

  /// Null when the box has no sysop.
  Sysop? get sysop;
  Pending get pending;

  /// Highest journal seq acknowledged across devices (1.6); omitted when absent.
  @JsonKey(includeIfNull: false)
  @NullableSeqConverter()
  Seq? get seenSeq;

  /// Per-tab last seen timestamps across devices (1.6); omitted when absent.
  @JsonKey(includeIfNull: false)
  @NullableTimestampMapConverter()
  Map<String, DateTime>? get seenAgents;

  /// Create a copy of Snapshot
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $SnapshotCopyWith<Snapshot> get copyWith => _$SnapshotCopyWithImpl<Snapshot>(this as Snapshot, _$identity);

  /// Serializes this Snapshot to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as Snapshot;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is Snapshot &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.epoch, _this.epoch) || other.epoch == _this.epoch) &&
            (identical(other.headSeq, _this.headSeq) || other.headSeq == _this.headSeq) &&
            (identical(other.activeAgentId, _this.activeAgentId) || other.activeAgentId == _this.activeAgentId) &&
            const DeepCollectionEquality().equals(other.agents, _this.agents) &&
            const DeepCollectionEquality().equals(other.folders, _this.folders) &&
            const DeepCollectionEquality().equals(other.worktrees, _this.worktrees) &&
            const DeepCollectionEquality().equals(other.parked, _this.parked) &&
            (identical(other.sysop, _this.sysop) || other.sysop == _this.sysop) &&
            (identical(other.pending, _this.pending) || other.pending == _this.pending) &&
            (identical(other.seenSeq, _this.seenSeq) || other.seenSeq == _this.seenSeq) &&
            const DeepCollectionEquality().equals(other.seenAgents, _this.seenAgents));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as Snapshot;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.epoch,
      _this.headSeq,
      _this.activeAgentId,
      const DeepCollectionEquality().hash(_this.agents),
      const DeepCollectionEquality().hash(_this.folders),
      const DeepCollectionEquality().hash(_this.worktrees),
      const DeepCollectionEquality().hash(_this.parked),
      _this.sysop,
      _this.pending,
      _this.seenSeq,
      const DeepCollectionEquality().hash(_this.seenAgents),
    );
  }

  @override
  String toString() {
    final _this = this as Snapshot;
    return 'Snapshot(serverTime: ${_this.serverTime}, seq: ${_this.seq}, epoch: ${_this.epoch}, headSeq: ${_this.headSeq}, activeAgentId: ${_this.activeAgentId}, agents: ${_this.agents}, folders: ${_this.folders}, worktrees: ${_this.worktrees}, parked: ${_this.parked}, sysop: ${_this.sysop}, pending: ${_this.pending}, seenSeq: ${_this.seenSeq}, seenAgents: ${_this.seenAgents})';
  }
}

/// @nodoc
abstract mixin class $SnapshotCopyWith<$Res> {
  factory $SnapshotCopyWith(Snapshot value, $Res Function(Snapshot) _then) = _$SnapshotCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String epoch,
    @SeqConverter() Seq headSeq,
    String? activeAgentId,
    List<Agent> agents,
    List<Folder> folders,
    List<Worktree> worktrees,
    List<Parked> parked,
    Sysop? sysop,
    Pending pending,
    @JsonKey(includeIfNull: false) @NullableSeqConverter() Seq? seenSeq,
    @JsonKey(includeIfNull: false) @NullableTimestampMapConverter() Map<String, DateTime>? seenAgents,
  });

  $SysopCopyWith<$Res>? get sysop;
  $PendingCopyWith<$Res> get pending;
}

/// @nodoc
class _$SnapshotCopyWithImpl<$Res> implements $SnapshotCopyWith<$Res> {
  _$SnapshotCopyWithImpl(this._self, this._then);

  final Snapshot _self;
  final $Res Function(Snapshot) _then;

  /// Create a copy of Snapshot
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? epoch = null,
    Object? headSeq = null,
    Object? activeAgentId = freezed,
    Object? agents = null,
    Object? folders = null,
    Object? worktrees = null,
    Object? parked = null,
    Object? sysop = freezed,
    Object? pending = null,
    Object? seenSeq = freezed,
    Object? seenAgents = freezed,
  }) {
    return _then(
      Snapshot(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        epoch: null == epoch
            ? _self.epoch
            : epoch // ignore: cast_nullable_to_non_nullable
                  as String,
        headSeq: null == headSeq
            ? _self.headSeq
            : headSeq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        activeAgentId: freezed == activeAgentId
            ? _self.activeAgentId
            : activeAgentId // ignore: cast_nullable_to_non_nullable
                  as String?,
        agents: null == agents
            ? _self.agents
            : agents // ignore: cast_nullable_to_non_nullable
                  as List<Agent>,
        folders: null == folders
            ? _self.folders
            : folders // ignore: cast_nullable_to_non_nullable
                  as List<Folder>,
        worktrees: null == worktrees
            ? _self.worktrees
            : worktrees // ignore: cast_nullable_to_non_nullable
                  as List<Worktree>,
        parked: null == parked
            ? _self.parked
            : parked // ignore: cast_nullable_to_non_nullable
                  as List<Parked>,
        sysop: freezed == sysop
            ? _self.sysop
            : sysop // ignore: cast_nullable_to_non_nullable
                  as Sysop?,
        pending: null == pending
            ? _self.pending
            : pending // ignore: cast_nullable_to_non_nullable
                  as Pending,
        seenSeq: freezed == seenSeq
            ? _self.seenSeq
            : seenSeq // ignore: cast_nullable_to_non_nullable
                  as Seq?,
        seenAgents: freezed == seenAgents
            ? _self.seenAgents
            : seenAgents // ignore: cast_nullable_to_non_nullable
                  as Map<String, DateTime>?,
      ),
    );
  }

  /// Create a copy of Snapshot
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $SysopCopyWith<$Res>? get sysop {
    if (_self.sysop == null) {
      return null;
    }

    return $SysopCopyWith<$Res>(_self.sysop!, (value) {
      return _then(_self.copyWith(sysop: value));
    });
  }

  /// Create a copy of Snapshot
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PendingCopyWith<$Res> get pending {
    return $PendingCopyWith<$Res>(_self.pending, (value) {
      return _then(_self.copyWith(pending: value));
    });
  }
}

/// Adds pattern-matching-related methods to [Snapshot].
extension SnapshotPatterns on Snapshot {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_Snapshot value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _Snapshot() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_Snapshot value) $default) {
    final _that = this;
    switch (_that) {
      case _Snapshot():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_Snapshot value)? $default) {
    final _that = this;
    switch (_that) {
      case _Snapshot() when $default != null:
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
      String epoch,
      @SeqConverter() Seq headSeq,
      String? activeAgentId,
      List<Agent> agents,
      List<Folder> folders,
      List<Worktree> worktrees,
      List<Parked> parked,
      Sysop? sysop,
      Pending pending,
      @JsonKey(includeIfNull: false) @NullableSeqConverter() Seq? seenSeq,
      @JsonKey(includeIfNull: false) @NullableTimestampMapConverter() Map<String, DateTime>? seenAgents,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Snapshot() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.epoch,
          _that.headSeq,
          _that.activeAgentId,
          _that.agents,
          _that.folders,
          _that.worktrees,
          _that.parked,
          _that.sysop,
          _that.pending,
          _that.seenSeq,
          _that.seenAgents,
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
      String epoch,
      @SeqConverter() Seq headSeq,
      String? activeAgentId,
      List<Agent> agents,
      List<Folder> folders,
      List<Worktree> worktrees,
      List<Parked> parked,
      Sysop? sysop,
      Pending pending,
      @JsonKey(includeIfNull: false) @NullableSeqConverter() Seq? seenSeq,
      @JsonKey(includeIfNull: false) @NullableTimestampMapConverter() Map<String, DateTime>? seenAgents,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Snapshot():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.epoch,
          _that.headSeq,
          _that.activeAgentId,
          _that.agents,
          _that.folders,
          _that.worktrees,
          _that.parked,
          _that.sysop,
          _that.pending,
          _that.seenSeq,
          _that.seenAgents,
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
      String epoch,
      @SeqConverter() Seq headSeq,
      String? activeAgentId,
      List<Agent> agents,
      List<Folder> folders,
      List<Worktree> worktrees,
      List<Parked> parked,
      Sysop? sysop,
      Pending pending,
      @JsonKey(includeIfNull: false) @NullableSeqConverter() Seq? seenSeq,
      @JsonKey(includeIfNull: false) @NullableTimestampMapConverter() Map<String, DateTime>? seenAgents,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Snapshot() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.epoch,
          _that.headSeq,
          _that.activeAgentId,
          _that.agents,
          _that.folders,
          _that.worktrees,
          _that.parked,
          _that.sysop,
          _that.pending,
          _that.seenSeq,
          _that.seenAgents,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _Snapshot implements Snapshot {
  const _Snapshot({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.epoch,
    @SeqConverter() required this.headSeq,
    this.activeAgentId,
    List<Agent> agents = const <Agent>[],
    List<Folder> folders = const <Folder>[],
    List<Worktree> worktrees = const <Worktree>[],
    List<Parked> parked = const <Parked>[],
    this.sysop,
    this.pending = const Pending(),
    @JsonKey(includeIfNull: false) @NullableSeqConverter() this.seenSeq,
    @JsonKey(includeIfNull: false) @NullableTimestampMapConverter() Map<String, DateTime>? seenAgents,
  }) : _agents = agents,
       _folders = folders,
       _worktrees = worktrees,
       _parked = parked,
       _seenAgents = seenAgents;
  factory _Snapshot.fromJson(Map<String, dynamic> json) => _$SnapshotFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final String epoch;
  @override
  @SeqConverter()
  final Seq headSeq;
  @override
  final String? activeAgentId;

  /// In tab order.
  final List<Agent> _agents;

  /// In tab order.
  @override
  @JsonKey()
  List<Agent> get agents {
    if (_agents is EqualUnmodifiableListView) return _agents;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_agents);
  }

  /// In the Studio's group order.
  final List<Folder> _folders;

  /// In the Studio's group order.
  @override
  @JsonKey()
  List<Folder> get folders {
    if (_folders is EqualUnmodifiableListView) return _folders;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_folders);
  }

  final List<Worktree> _worktrees;
  @override
  @JsonKey()
  List<Worktree> get worktrees {
    if (_worktrees is EqualUnmodifiableListView) return _worktrees;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_worktrees);
  }

  final List<Parked> _parked;
  @override
  @JsonKey()
  List<Parked> get parked {
    if (_parked is EqualUnmodifiableListView) return _parked;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_parked);
  }

  /// Null when the box has no sysop.
  @override
  final Sysop? sysop;
  @override
  @JsonKey()
  final Pending pending;

  /// Highest journal seq acknowledged across devices (1.6); omitted when absent.
  @override
  @JsonKey(includeIfNull: false)
  @NullableSeqConverter()
  final Seq? seenSeq;

  /// Per-tab last seen timestamps across devices (1.6); omitted when absent.
  final Map<String, DateTime>? _seenAgents;

  /// Per-tab last seen timestamps across devices (1.6); omitted when absent.
  @override
  @JsonKey(includeIfNull: false)
  @NullableTimestampMapConverter()
  Map<String, DateTime>? get seenAgents {
    final value = _seenAgents;
    if (value == null) return null;
    if (_seenAgents is EqualUnmodifiableMapView) return _seenAgents;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableMapView(value);
  }

  /// Create a copy of Snapshot
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$SnapshotCopyWith<_Snapshot> get copyWith => __$SnapshotCopyWithImpl<_Snapshot>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$SnapshotToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Snapshot &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.epoch, epoch) || other.epoch == epoch) &&
            (identical(other.headSeq, headSeq) || other.headSeq == headSeq) &&
            (identical(other.activeAgentId, activeAgentId) || other.activeAgentId == activeAgentId) &&
            const DeepCollectionEquality().equals(other.agents, _agents) &&
            const DeepCollectionEquality().equals(other.folders, _folders) &&
            const DeepCollectionEquality().equals(other.worktrees, _worktrees) &&
            const DeepCollectionEquality().equals(other.parked, _parked) &&
            (identical(other.sysop, sysop) || other.sysop == sysop) &&
            (identical(other.pending, pending) || other.pending == pending) &&
            (identical(other.seenSeq, seenSeq) || other.seenSeq == seenSeq) &&
            const DeepCollectionEquality().equals(other.seenAgents, _seenAgents));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      serverTime,
      seq,
      epoch,
      headSeq,
      activeAgentId,
      const DeepCollectionEquality().hash(_agents),
      const DeepCollectionEquality().hash(_folders),
      const DeepCollectionEquality().hash(_worktrees),
      const DeepCollectionEquality().hash(_parked),
      sysop,
      pending,
      seenSeq,
      const DeepCollectionEquality().hash(_seenAgents),
    );
  }

  @override
  String toString() {
    return 'Snapshot(serverTime: $serverTime, seq: $seq, epoch: $epoch, headSeq: $headSeq, activeAgentId: $activeAgentId, agents: $agents, folders: $folders, worktrees: $worktrees, parked: $parked, sysop: $sysop, pending: $pending, seenSeq: $seenSeq, seenAgents: $seenAgents)';
  }
}

/// @nodoc
abstract mixin class _$SnapshotCopyWith<$Res> implements $SnapshotCopyWith<$Res> {
  factory _$SnapshotCopyWith(_Snapshot value, $Res Function(_Snapshot) _then) = __$SnapshotCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String epoch,
    @SeqConverter() Seq headSeq,
    String? activeAgentId,
    List<Agent> agents,
    List<Folder> folders,
    List<Worktree> worktrees,
    List<Parked> parked,
    Sysop? sysop,
    Pending pending,
    @JsonKey(includeIfNull: false) @NullableSeqConverter() Seq? seenSeq,
    @JsonKey(includeIfNull: false) @NullableTimestampMapConverter() Map<String, DateTime>? seenAgents,
  });

  @override
  $SysopCopyWith<$Res>? get sysop;
  @override
  $PendingCopyWith<$Res> get pending;
}

/// @nodoc
class __$SnapshotCopyWithImpl<$Res> implements _$SnapshotCopyWith<$Res> {
  __$SnapshotCopyWithImpl(this._self, this._then);

  final _Snapshot _self;
  final $Res Function(_Snapshot) _then;

  /// Create a copy of Snapshot
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? epoch = null,
    Object? headSeq = null,
    Object? activeAgentId = freezed,
    Object? agents = null,
    Object? folders = null,
    Object? worktrees = null,
    Object? parked = null,
    Object? sysop = freezed,
    Object? pending = null,
    Object? seenSeq = freezed,
    Object? seenAgents = freezed,
  }) {
    return _then(
      _Snapshot(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        epoch: null == epoch
            ? _self.epoch
            : epoch // ignore: cast_nullable_to_non_nullable
                  as String,
        headSeq: null == headSeq
            ? _self.headSeq
            : headSeq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        activeAgentId: freezed == activeAgentId
            ? _self.activeAgentId
            : activeAgentId // ignore: cast_nullable_to_non_nullable
                  as String?,
        agents: null == agents
            ? _self._agents
            : agents // ignore: cast_nullable_to_non_nullable
                  as List<Agent>,
        folders: null == folders
            ? _self._folders
            : folders // ignore: cast_nullable_to_non_nullable
                  as List<Folder>,
        worktrees: null == worktrees
            ? _self._worktrees
            : worktrees // ignore: cast_nullable_to_non_nullable
                  as List<Worktree>,
        parked: null == parked
            ? _self._parked
            : parked // ignore: cast_nullable_to_non_nullable
                  as List<Parked>,
        sysop: freezed == sysop
            ? _self.sysop
            : sysop // ignore: cast_nullable_to_non_nullable
                  as Sysop?,
        pending: null == pending
            ? _self.pending
            : pending // ignore: cast_nullable_to_non_nullable
                  as Pending,
        seenSeq: freezed == seenSeq
            ? _self.seenSeq
            : seenSeq // ignore: cast_nullable_to_non_nullable
                  as Seq?,
        seenAgents: freezed == seenAgents
            ? _self._seenAgents
            : seenAgents // ignore: cast_nullable_to_non_nullable
                  as Map<String, DateTime>?,
      ),
    );
  }

  /// Create a copy of Snapshot
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $SysopCopyWith<$Res>? get sysop {
    if (_self.sysop == null) {
      return null;
    }

    return $SysopCopyWith<$Res>(_self.sysop!, (value) {
      return _then(_self.copyWith(sysop: value));
    });
  }

  /// Create a copy of Snapshot
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $PendingCopyWith<$Res> get pending {
    return $PendingCopyWith<$Res>(_self.pending, (value) {
      return _then(_self.copyWith(pending: value));
    });
  }
}
