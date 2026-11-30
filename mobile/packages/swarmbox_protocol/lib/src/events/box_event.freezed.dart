// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'box_event.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$BoxEvent {
  int get v;
  Seq get seq;
  DateTime get ts;
  EventSubject get subject;
  EventOrigin get origin;
  EventData get data;

  /// Create a copy of BoxEvent
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $BoxEventCopyWith<BoxEvent> get copyWith => _$BoxEventCopyWithImpl<BoxEvent>(this as BoxEvent, _$identity);

  @override
  bool operator ==(Object other) {
    final _this = this as BoxEvent;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is BoxEvent &&
            (identical(other.v, _this.v) || other.v == _this.v) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.ts, _this.ts) || other.ts == _this.ts) &&
            (identical(other.subject, _this.subject) || other.subject == _this.subject) &&
            (identical(other.origin, _this.origin) || other.origin == _this.origin) &&
            (identical(other.data, _this.data) || other.data == _this.data));
  }

  @override
  int get hashCode {
    final _this = this as BoxEvent;
    return Object.hash(runtimeType, _this.v, _this.seq, _this.ts, _this.subject, _this.origin, _this.data);
  }

  @override
  String toString() {
    final _this = this as BoxEvent;
    return 'BoxEvent(v: ${_this.v}, seq: ${_this.seq}, ts: ${_this.ts}, subject: ${_this.subject}, origin: ${_this.origin}, data: ${_this.data})';
  }
}

/// @nodoc
abstract mixin class $BoxEventCopyWith<$Res> {
  factory $BoxEventCopyWith(BoxEvent value, $Res Function(BoxEvent) _then) = _$BoxEventCopyWithImpl;
  @useResult
  $Res call({int v, Seq seq, DateTime ts, EventSubject subject, EventOrigin origin, EventData data});

  $EventSubjectCopyWith<$Res> get subject;
  $EventOriginCopyWith<$Res> get origin;
  $EventDataCopyWith<$Res> get data;
}

/// @nodoc
class _$BoxEventCopyWithImpl<$Res> implements $BoxEventCopyWith<$Res> {
  _$BoxEventCopyWithImpl(this._self, this._then);

  final BoxEvent _self;
  final $Res Function(BoxEvent) _then;

  /// Create a copy of BoxEvent
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? v = null,
    Object? seq = null,
    Object? ts = null,
    Object? subject = null,
    Object? origin = null,
    Object? data = null,
  }) {
    return _then(
      BoxEvent(
        v: null == v
            ? _self.v
            : v // ignore: cast_nullable_to_non_nullable
                  as int,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        ts: null == ts
            ? _self.ts
            : ts // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        subject: null == subject
            ? _self.subject
            : subject // ignore: cast_nullable_to_non_nullable
                  as EventSubject,
        origin: null == origin
            ? _self.origin
            : origin // ignore: cast_nullable_to_non_nullable
                  as EventOrigin,
        data: null == data
            ? _self.data
            : data // ignore: cast_nullable_to_non_nullable
                  as EventData,
      ),
    );
  }

  /// Create a copy of BoxEvent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $EventSubjectCopyWith<$Res> get subject {
    return $EventSubjectCopyWith<$Res>(_self.subject, (value) {
      return _then(_self.copyWith(subject: value));
    });
  }

  /// Create a copy of BoxEvent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $EventOriginCopyWith<$Res> get origin {
    return $EventOriginCopyWith<$Res>(_self.origin, (value) {
      return _then(_self.copyWith(origin: value));
    });
  }

  /// Create a copy of BoxEvent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $EventDataCopyWith<$Res> get data {
    return $EventDataCopyWith<$Res>(_self.data, (value) {
      return _then(_self.copyWith(data: value));
    });
  }
}

/// Adds pattern-matching-related methods to [BoxEvent].
extension BoxEventPatterns on BoxEvent {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_BoxEvent value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _BoxEvent() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_BoxEvent value) $default) {
    final _that = this;
    switch (_that) {
      case _BoxEvent():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_BoxEvent value)? $default) {
    final _that = this;
    switch (_that) {
      case _BoxEvent() when $default != null:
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
    TResult Function(int v, Seq seq, DateTime ts, EventSubject subject, EventOrigin origin, EventData data)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _BoxEvent() when $default != null:
        return $default(_that.v, _that.seq, _that.ts, _that.subject, _that.origin, _that.data);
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
    TResult Function(int v, Seq seq, DateTime ts, EventSubject subject, EventOrigin origin, EventData data) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BoxEvent():
        return $default(_that.v, _that.seq, _that.ts, _that.subject, _that.origin, _that.data);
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
    TResult? Function(int v, Seq seq, DateTime ts, EventSubject subject, EventOrigin origin, EventData data)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BoxEvent() when $default != null:
        return $default(_that.v, _that.seq, _that.ts, _that.subject, _that.origin, _that.data);
      case _:
        return null;
    }
  }
}

/// @nodoc

class _BoxEvent extends BoxEvent {
  const _BoxEvent({
    this.v = 1,
    required this.seq,
    required this.ts,
    required this.subject,
    required this.origin,
    required this.data,
  }) : super._();

  @override
  @JsonKey()
  final int v;
  @override
  final Seq seq;
  @override
  final DateTime ts;
  @override
  final EventSubject subject;
  @override
  final EventOrigin origin;
  @override
  final EventData data;

  /// Create a copy of BoxEvent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$BoxEventCopyWith<_BoxEvent> get copyWith => __$BoxEventCopyWithImpl<_BoxEvent>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _BoxEvent &&
            (identical(other.v, v) || other.v == v) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.ts, ts) || other.ts == ts) &&
            (identical(other.subject, subject) || other.subject == subject) &&
            (identical(other.origin, origin) || other.origin == origin) &&
            (identical(other.data, data) || other.data == data));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, v, seq, ts, subject, origin, data);
  }

  @override
  String toString() {
    return 'BoxEvent(v: $v, seq: $seq, ts: $ts, subject: $subject, origin: $origin, data: $data)';
  }
}

/// @nodoc
abstract mixin class _$BoxEventCopyWith<$Res> implements $BoxEventCopyWith<$Res> {
  factory _$BoxEventCopyWith(_BoxEvent value, $Res Function(_BoxEvent) _then) = __$BoxEventCopyWithImpl;
  @override
  @useResult
  $Res call({int v, Seq seq, DateTime ts, EventSubject subject, EventOrigin origin, EventData data});

  @override
  $EventSubjectCopyWith<$Res> get subject;
  @override
  $EventOriginCopyWith<$Res> get origin;
  @override
  $EventDataCopyWith<$Res> get data;
}

/// @nodoc
class __$BoxEventCopyWithImpl<$Res> implements _$BoxEventCopyWith<$Res> {
  __$BoxEventCopyWithImpl(this._self, this._then);

  final _BoxEvent _self;
  final $Res Function(_BoxEvent) _then;

  /// Create a copy of BoxEvent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? v = null,
    Object? seq = null,
    Object? ts = null,
    Object? subject = null,
    Object? origin = null,
    Object? data = null,
  }) {
    return _then(
      _BoxEvent(
        v: null == v
            ? _self.v
            : v // ignore: cast_nullable_to_non_nullable
                  as int,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        ts: null == ts
            ? _self.ts
            : ts // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        subject: null == subject
            ? _self.subject
            : subject // ignore: cast_nullable_to_non_nullable
                  as EventSubject,
        origin: null == origin
            ? _self.origin
            : origin // ignore: cast_nullable_to_non_nullable
                  as EventOrigin,
        data: null == data
            ? _self.data
            : data // ignore: cast_nullable_to_non_nullable
                  as EventData,
      ),
    );
  }

  /// Create a copy of BoxEvent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $EventSubjectCopyWith<$Res> get subject {
    return $EventSubjectCopyWith<$Res>(_self.subject, (value) {
      return _then(_self.copyWith(subject: value));
    });
  }

  /// Create a copy of BoxEvent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $EventOriginCopyWith<$Res> get origin {
    return $EventOriginCopyWith<$Res>(_self.origin, (value) {
      return _then(_self.copyWith(origin: value));
    });
  }

  /// Create a copy of BoxEvent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $EventDataCopyWith<$Res> get data {
    return $EventDataCopyWith<$Res>(_self.data, (value) {
      return _then(_self.copyWith(data: value));
    });
  }
}

/// @nodoc
mixin _$EventSubject {
  @JsonKey(includeIfNull: false)
  String? get goalId;
  @JsonKey(includeIfNull: false)
  String? get agentId;

  /// Create a copy of EventSubject
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $EventSubjectCopyWith<EventSubject> get copyWith =>
      _$EventSubjectCopyWithImpl<EventSubject>(this as EventSubject, _$identity);

  /// Serializes this EventSubject to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as EventSubject;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is EventSubject &&
            (identical(other.goalId, _this.goalId) || other.goalId == _this.goalId) &&
            (identical(other.agentId, _this.agentId) || other.agentId == _this.agentId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as EventSubject;
    return Object.hash(runtimeType, _this.goalId, _this.agentId);
  }

  @override
  String toString() {
    final _this = this as EventSubject;
    return 'EventSubject(goalId: ${_this.goalId}, agentId: ${_this.agentId})';
  }
}

/// @nodoc
abstract mixin class $EventSubjectCopyWith<$Res> {
  factory $EventSubjectCopyWith(EventSubject value, $Res Function(EventSubject) _then) = _$EventSubjectCopyWithImpl;
  @useResult
  $Res call({@JsonKey(includeIfNull: false) String? goalId, @JsonKey(includeIfNull: false) String? agentId});
}

/// @nodoc
class _$EventSubjectCopyWithImpl<$Res> implements $EventSubjectCopyWith<$Res> {
  _$EventSubjectCopyWithImpl(this._self, this._then);

  final EventSubject _self;
  final $Res Function(EventSubject) _then;

  /// Create a copy of EventSubject
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? goalId = freezed, Object? agentId = freezed}) {
    return _then(
      EventSubject(
        goalId: freezed == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String?,
        agentId: freezed == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [EventSubject].
extension EventSubjectPatterns on EventSubject {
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
    TResult Function(_EventSubject value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _EventSubject() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_EventSubject value) $default) {
    final _that = this;
    switch (_that) {
      case _EventSubject():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_EventSubject value)? $default) {
    final _that = this;
    switch (_that) {
      case _EventSubject() when $default != null:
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
    TResult Function(@JsonKey(includeIfNull: false) String? goalId, @JsonKey(includeIfNull: false) String? agentId)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _EventSubject() when $default != null:
        return $default(_that.goalId, _that.agentId);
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
    TResult Function(@JsonKey(includeIfNull: false) String? goalId, @JsonKey(includeIfNull: false) String? agentId)
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _EventSubject():
        return $default(_that.goalId, _that.agentId);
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
    TResult? Function(@JsonKey(includeIfNull: false) String? goalId, @JsonKey(includeIfNull: false) String? agentId)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _EventSubject() when $default != null:
        return $default(_that.goalId, _that.agentId);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _EventSubject implements EventSubject {
  const _EventSubject({@JsonKey(includeIfNull: false) this.goalId, @JsonKey(includeIfNull: false) this.agentId});
  factory _EventSubject.fromJson(Map<String, dynamic> json) => _$EventSubjectFromJson(json);

  @override
  @JsonKey(includeIfNull: false)
  final String? goalId;
  @override
  @JsonKey(includeIfNull: false)
  final String? agentId;

  /// Create a copy of EventSubject
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$EventSubjectCopyWith<_EventSubject> get copyWith => __$EventSubjectCopyWithImpl<_EventSubject>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$EventSubjectToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _EventSubject &&
            (identical(other.goalId, goalId) || other.goalId == goalId) &&
            (identical(other.agentId, agentId) || other.agentId == agentId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, goalId, agentId);
  }

  @override
  String toString() {
    return 'EventSubject(goalId: $goalId, agentId: $agentId)';
  }
}

/// @nodoc
abstract mixin class _$EventSubjectCopyWith<$Res> implements $EventSubjectCopyWith<$Res> {
  factory _$EventSubjectCopyWith(_EventSubject value, $Res Function(_EventSubject) _then) = __$EventSubjectCopyWithImpl;
  @override
  @useResult
  $Res call({@JsonKey(includeIfNull: false) String? goalId, @JsonKey(includeIfNull: false) String? agentId});
}

/// @nodoc
class __$EventSubjectCopyWithImpl<$Res> implements _$EventSubjectCopyWith<$Res> {
  __$EventSubjectCopyWithImpl(this._self, this._then);

  final _EventSubject _self;
  final $Res Function(_EventSubject) _then;

  /// Create a copy of EventSubject
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? goalId = freezed, Object? agentId = freezed}) {
    return _then(
      _EventSubject(
        goalId: freezed == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String?,
        agentId: freezed == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$EventOrigin {
  @JsonKey(unknownEnumValue: OriginSource.unknown)
  OriginSource get source;
  String? get deviceId;
  String? get clientId;

  /// Create a copy of EventOrigin
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $EventOriginCopyWith<EventOrigin> get copyWith =>
      _$EventOriginCopyWithImpl<EventOrigin>(this as EventOrigin, _$identity);

  /// Serializes this EventOrigin to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as EventOrigin;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is EventOrigin &&
            (identical(other.source, _this.source) || other.source == _this.source) &&
            (identical(other.deviceId, _this.deviceId) || other.deviceId == _this.deviceId) &&
            (identical(other.clientId, _this.clientId) || other.clientId == _this.clientId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as EventOrigin;
    return Object.hash(runtimeType, _this.source, _this.deviceId, _this.clientId);
  }

  @override
  String toString() {
    final _this = this as EventOrigin;
    return 'EventOrigin(source: ${_this.source}, deviceId: ${_this.deviceId}, clientId: ${_this.clientId})';
  }
}

/// @nodoc
abstract mixin class $EventOriginCopyWith<$Res> {
  factory $EventOriginCopyWith(EventOrigin value, $Res Function(EventOrigin) _then) = _$EventOriginCopyWithImpl;
  @useResult
  $Res call({@JsonKey(unknownEnumValue: OriginSource.unknown) OriginSource source, String? deviceId, String? clientId});
}

/// @nodoc
class _$EventOriginCopyWithImpl<$Res> implements $EventOriginCopyWith<$Res> {
  _$EventOriginCopyWithImpl(this._self, this._then);

  final EventOrigin _self;
  final $Res Function(EventOrigin) _then;

  /// Create a copy of EventOrigin
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? source = null, Object? deviceId = freezed, Object? clientId = freezed}) {
    return _then(
      EventOrigin(
        source: null == source
            ? _self.source
            : source // ignore: cast_nullable_to_non_nullable
                  as OriginSource,
        deviceId: freezed == deviceId
            ? _self.deviceId
            : deviceId // ignore: cast_nullable_to_non_nullable
                  as String?,
        clientId: freezed == clientId
            ? _self.clientId
            : clientId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [EventOrigin].
extension EventOriginPatterns on EventOrigin {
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
    TResult Function(_EventOrigin value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _EventOrigin() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_EventOrigin value) $default) {
    final _that = this;
    switch (_that) {
      case _EventOrigin():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_EventOrigin value)? $default) {
    final _that = this;
    switch (_that) {
      case _EventOrigin() when $default != null:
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
      @JsonKey(unknownEnumValue: OriginSource.unknown) OriginSource source,
      String? deviceId,
      String? clientId,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _EventOrigin() when $default != null:
        return $default(_that.source, _that.deviceId, _that.clientId);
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
      @JsonKey(unknownEnumValue: OriginSource.unknown) OriginSource source,
      String? deviceId,
      String? clientId,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _EventOrigin():
        return $default(_that.source, _that.deviceId, _that.clientId);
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
      @JsonKey(unknownEnumValue: OriginSource.unknown) OriginSource source,
      String? deviceId,
      String? clientId,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _EventOrigin() when $default != null:
        return $default(_that.source, _that.deviceId, _that.clientId);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _EventOrigin implements EventOrigin {
  const _EventOrigin({
    @JsonKey(unknownEnumValue: OriginSource.unknown) required this.source,
    this.deviceId,
    this.clientId,
  });
  factory _EventOrigin.fromJson(Map<String, dynamic> json) => _$EventOriginFromJson(json);

  @override
  @JsonKey(unknownEnumValue: OriginSource.unknown)
  final OriginSource source;
  @override
  final String? deviceId;
  @override
  final String? clientId;

  /// Create a copy of EventOrigin
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$EventOriginCopyWith<_EventOrigin> get copyWith => __$EventOriginCopyWithImpl<_EventOrigin>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$EventOriginToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _EventOrigin &&
            (identical(other.source, source) || other.source == source) &&
            (identical(other.deviceId, deviceId) || other.deviceId == deviceId) &&
            (identical(other.clientId, clientId) || other.clientId == clientId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, source, deviceId, clientId);
  }

  @override
  String toString() {
    return 'EventOrigin(source: $source, deviceId: $deviceId, clientId: $clientId)';
  }
}

/// @nodoc
abstract mixin class _$EventOriginCopyWith<$Res> implements $EventOriginCopyWith<$Res> {
  factory _$EventOriginCopyWith(_EventOrigin value, $Res Function(_EventOrigin) _then) = __$EventOriginCopyWithImpl;
  @override
  @useResult
  $Res call({@JsonKey(unknownEnumValue: OriginSource.unknown) OriginSource source, String? deviceId, String? clientId});
}

/// @nodoc
class __$EventOriginCopyWithImpl<$Res> implements _$EventOriginCopyWith<$Res> {
  __$EventOriginCopyWithImpl(this._self, this._then);

  final _EventOrigin _self;
  final $Res Function(_EventOrigin) _then;

  /// Create a copy of EventOrigin
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? source = null, Object? deviceId = freezed, Object? clientId = freezed}) {
    return _then(
      _EventOrigin(
        source: null == source
            ? _self.source
            : source // ignore: cast_nullable_to_non_nullable
                  as OriginSource,
        deviceId: freezed == deviceId
            ? _self.deviceId
            : deviceId // ignore: cast_nullable_to_non_nullable
                  as String?,
        clientId: freezed == clientId
            ? _self.clientId
            : clientId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}
