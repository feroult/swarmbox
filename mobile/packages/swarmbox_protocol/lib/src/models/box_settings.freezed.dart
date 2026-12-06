// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'box_settings.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$BoxSettings {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;

  /// The language the box writes to agents in; `auto` is the interface's.
  @JsonKey(unknownEnumValue: UiLanguage.unknown)
  UiLanguage get agentLanguage;

  /// The Studio's words; `auto` lets each device show its own.
  @JsonKey(unknownEnumValue: UiLanguage.unknown)
  UiLanguage get uiLanguage;

  /// The agent a new session starts with; null when none is installed.
  String? get defaultAgent;

  /// The installed agents, the choices of [defaultAgent], the default first.
  List<BoxAgent> get agents;
  @JsonKey(unknownEnumValue: WorktreeMode.unknown)
  WorktreeMode get worktreeMode;
  BoxFacts get facts;

  /// Create a copy of BoxSettings
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $BoxSettingsCopyWith<BoxSettings> get copyWith =>
      _$BoxSettingsCopyWithImpl<BoxSettings>(this as BoxSettings, _$identity);

  /// Serializes this BoxSettings to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as BoxSettings;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is BoxSettings &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.agentLanguage, _this.agentLanguage) || other.agentLanguage == _this.agentLanguage) &&
            (identical(other.uiLanguage, _this.uiLanguage) || other.uiLanguage == _this.uiLanguage) &&
            (identical(other.defaultAgent, _this.defaultAgent) || other.defaultAgent == _this.defaultAgent) &&
            const DeepCollectionEquality().equals(other.agents, _this.agents) &&
            (identical(other.worktreeMode, _this.worktreeMode) || other.worktreeMode == _this.worktreeMode) &&
            (identical(other.facts, _this.facts) || other.facts == _this.facts));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as BoxSettings;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.agentLanguage,
      _this.uiLanguage,
      _this.defaultAgent,
      const DeepCollectionEquality().hash(_this.agents),
      _this.worktreeMode,
      _this.facts,
    );
  }

  @override
  String toString() {
    final _this = this as BoxSettings;
    return 'BoxSettings(serverTime: ${_this.serverTime}, seq: ${_this.seq}, agentLanguage: ${_this.agentLanguage}, uiLanguage: ${_this.uiLanguage}, defaultAgent: ${_this.defaultAgent}, agents: ${_this.agents}, worktreeMode: ${_this.worktreeMode}, facts: ${_this.facts})';
  }
}

/// @nodoc
abstract mixin class $BoxSettingsCopyWith<$Res> {
  factory $BoxSettingsCopyWith(BoxSettings value, $Res Function(BoxSettings) _then) = _$BoxSettingsCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    @JsonKey(unknownEnumValue: UiLanguage.unknown) UiLanguage agentLanguage,
    @JsonKey(unknownEnumValue: UiLanguage.unknown) UiLanguage uiLanguage,
    String? defaultAgent,
    List<BoxAgent> agents,
    @JsonKey(unknownEnumValue: WorktreeMode.unknown) WorktreeMode worktreeMode,
    BoxFacts facts,
  });

  $BoxFactsCopyWith<$Res> get facts;
}

/// @nodoc
class _$BoxSettingsCopyWithImpl<$Res> implements $BoxSettingsCopyWith<$Res> {
  _$BoxSettingsCopyWithImpl(this._self, this._then);

  final BoxSettings _self;
  final $Res Function(BoxSettings) _then;

  /// Create a copy of BoxSettings
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? agentLanguage = null,
    Object? uiLanguage = null,
    Object? defaultAgent = freezed,
    Object? agents = null,
    Object? worktreeMode = null,
    Object? facts = null,
  }) {
    return _then(
      BoxSettings(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        agentLanguage: null == agentLanguage
            ? _self.agentLanguage
            : agentLanguage // ignore: cast_nullable_to_non_nullable
                  as UiLanguage,
        uiLanguage: null == uiLanguage
            ? _self.uiLanguage
            : uiLanguage // ignore: cast_nullable_to_non_nullable
                  as UiLanguage,
        defaultAgent: freezed == defaultAgent
            ? _self.defaultAgent
            : defaultAgent // ignore: cast_nullable_to_non_nullable
                  as String?,
        agents: null == agents
            ? _self.agents
            : agents // ignore: cast_nullable_to_non_nullable
                  as List<BoxAgent>,
        worktreeMode: null == worktreeMode
            ? _self.worktreeMode
            : worktreeMode // ignore: cast_nullable_to_non_nullable
                  as WorktreeMode,
        facts: null == facts
            ? _self.facts
            : facts // ignore: cast_nullable_to_non_nullable
                  as BoxFacts,
      ),
    );
  }

  /// Create a copy of BoxSettings
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $BoxFactsCopyWith<$Res> get facts {
    return $BoxFactsCopyWith<$Res>(_self.facts, (value) {
      return _then(_self.copyWith(facts: value));
    });
  }
}

/// Adds pattern-matching-related methods to [BoxSettings].
extension BoxSettingsPatterns on BoxSettings {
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
    TResult Function(_BoxSettings value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _BoxSettings() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_BoxSettings value) $default) {
    final _that = this;
    switch (_that) {
      case _BoxSettings():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_BoxSettings value)? $default) {
    final _that = this;
    switch (_that) {
      case _BoxSettings() when $default != null:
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
      @JsonKey(unknownEnumValue: UiLanguage.unknown) UiLanguage agentLanguage,
      @JsonKey(unknownEnumValue: UiLanguage.unknown) UiLanguage uiLanguage,
      String? defaultAgent,
      List<BoxAgent> agents,
      @JsonKey(unknownEnumValue: WorktreeMode.unknown) WorktreeMode worktreeMode,
      BoxFacts facts,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _BoxSettings() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.agentLanguage,
          _that.uiLanguage,
          _that.defaultAgent,
          _that.agents,
          _that.worktreeMode,
          _that.facts,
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
      @JsonKey(unknownEnumValue: UiLanguage.unknown) UiLanguage agentLanguage,
      @JsonKey(unknownEnumValue: UiLanguage.unknown) UiLanguage uiLanguage,
      String? defaultAgent,
      List<BoxAgent> agents,
      @JsonKey(unknownEnumValue: WorktreeMode.unknown) WorktreeMode worktreeMode,
      BoxFacts facts,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BoxSettings():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.agentLanguage,
          _that.uiLanguage,
          _that.defaultAgent,
          _that.agents,
          _that.worktreeMode,
          _that.facts,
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
      @JsonKey(unknownEnumValue: UiLanguage.unknown) UiLanguage agentLanguage,
      @JsonKey(unknownEnumValue: UiLanguage.unknown) UiLanguage uiLanguage,
      String? defaultAgent,
      List<BoxAgent> agents,
      @JsonKey(unknownEnumValue: WorktreeMode.unknown) WorktreeMode worktreeMode,
      BoxFacts facts,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BoxSettings() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.agentLanguage,
          _that.uiLanguage,
          _that.defaultAgent,
          _that.agents,
          _that.worktreeMode,
          _that.facts,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _BoxSettings implements BoxSettings {
  const _BoxSettings({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    @JsonKey(unknownEnumValue: UiLanguage.unknown) required this.agentLanguage,
    @JsonKey(unknownEnumValue: UiLanguage.unknown) required this.uiLanguage,
    required this.defaultAgent,
    List<BoxAgent> agents = const <BoxAgent>[],
    @JsonKey(unknownEnumValue: WorktreeMode.unknown) required this.worktreeMode,
    required this.facts,
  }) : _agents = agents;
  factory _BoxSettings.fromJson(Map<String, dynamic> json) => _$BoxSettingsFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;

  /// The language the box writes to agents in; `auto` is the interface's.
  @override
  @JsonKey(unknownEnumValue: UiLanguage.unknown)
  final UiLanguage agentLanguage;

  /// The Studio's words; `auto` lets each device show its own.
  @override
  @JsonKey(unknownEnumValue: UiLanguage.unknown)
  final UiLanguage uiLanguage;

  /// The agent a new session starts with; null when none is installed.
  @override
  final String? defaultAgent;

  /// The installed agents, the choices of [defaultAgent], the default first.
  final List<BoxAgent> _agents;

  /// The installed agents, the choices of [defaultAgent], the default first.
  @override
  @JsonKey()
  List<BoxAgent> get agents {
    if (_agents is EqualUnmodifiableListView) return _agents;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_agents);
  }

  @override
  @JsonKey(unknownEnumValue: WorktreeMode.unknown)
  final WorktreeMode worktreeMode;
  @override
  final BoxFacts facts;

  /// Create a copy of BoxSettings
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$BoxSettingsCopyWith<_BoxSettings> get copyWith => __$BoxSettingsCopyWithImpl<_BoxSettings>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$BoxSettingsToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _BoxSettings &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.agentLanguage, agentLanguage) || other.agentLanguage == agentLanguage) &&
            (identical(other.uiLanguage, uiLanguage) || other.uiLanguage == uiLanguage) &&
            (identical(other.defaultAgent, defaultAgent) || other.defaultAgent == defaultAgent) &&
            const DeepCollectionEquality().equals(other.agents, _agents) &&
            (identical(other.worktreeMode, worktreeMode) || other.worktreeMode == worktreeMode) &&
            (identical(other.facts, facts) || other.facts == facts));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      serverTime,
      seq,
      agentLanguage,
      uiLanguage,
      defaultAgent,
      const DeepCollectionEquality().hash(_agents),
      worktreeMode,
      facts,
    );
  }

  @override
  String toString() {
    return 'BoxSettings(serverTime: $serverTime, seq: $seq, agentLanguage: $agentLanguage, uiLanguage: $uiLanguage, defaultAgent: $defaultAgent, agents: $agents, worktreeMode: $worktreeMode, facts: $facts)';
  }
}

/// @nodoc
abstract mixin class _$BoxSettingsCopyWith<$Res> implements $BoxSettingsCopyWith<$Res> {
  factory _$BoxSettingsCopyWith(_BoxSettings value, $Res Function(_BoxSettings) _then) = __$BoxSettingsCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    @JsonKey(unknownEnumValue: UiLanguage.unknown) UiLanguage agentLanguage,
    @JsonKey(unknownEnumValue: UiLanguage.unknown) UiLanguage uiLanguage,
    String? defaultAgent,
    List<BoxAgent> agents,
    @JsonKey(unknownEnumValue: WorktreeMode.unknown) WorktreeMode worktreeMode,
    BoxFacts facts,
  });

  @override
  $BoxFactsCopyWith<$Res> get facts;
}

/// @nodoc
class __$BoxSettingsCopyWithImpl<$Res> implements _$BoxSettingsCopyWith<$Res> {
  __$BoxSettingsCopyWithImpl(this._self, this._then);

  final _BoxSettings _self;
  final $Res Function(_BoxSettings) _then;

  /// Create a copy of BoxSettings
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? agentLanguage = null,
    Object? uiLanguage = null,
    Object? defaultAgent = freezed,
    Object? agents = null,
    Object? worktreeMode = null,
    Object? facts = null,
  }) {
    return _then(
      _BoxSettings(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        agentLanguage: null == agentLanguage
            ? _self.agentLanguage
            : agentLanguage // ignore: cast_nullable_to_non_nullable
                  as UiLanguage,
        uiLanguage: null == uiLanguage
            ? _self.uiLanguage
            : uiLanguage // ignore: cast_nullable_to_non_nullable
                  as UiLanguage,
        defaultAgent: freezed == defaultAgent
            ? _self.defaultAgent
            : defaultAgent // ignore: cast_nullable_to_non_nullable
                  as String?,
        agents: null == agents
            ? _self._agents
            : agents // ignore: cast_nullable_to_non_nullable
                  as List<BoxAgent>,
        worktreeMode: null == worktreeMode
            ? _self.worktreeMode
            : worktreeMode // ignore: cast_nullable_to_non_nullable
                  as WorktreeMode,
        facts: null == facts
            ? _self.facts
            : facts // ignore: cast_nullable_to_non_nullable
                  as BoxFacts,
      ),
    );
  }

  /// Create a copy of BoxSettings
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $BoxFactsCopyWith<$Res> get facts {
    return $BoxFactsCopyWith<$Res>(_self.facts, (value) {
      return _then(_self.copyWith(facts: value));
    });
  }
}

/// @nodoc
mixin _$BoxAgent {
  String get id;
  String get name;

  /// Create a copy of BoxAgent
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $BoxAgentCopyWith<BoxAgent> get copyWith => _$BoxAgentCopyWithImpl<BoxAgent>(this as BoxAgent, _$identity);

  /// Serializes this BoxAgent to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as BoxAgent;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is BoxAgent &&
            (identical(other.id, _this.id) || other.id == _this.id) &&
            (identical(other.name, _this.name) || other.name == _this.name));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as BoxAgent;
    return Object.hash(runtimeType, _this.id, _this.name);
  }

  @override
  String toString() {
    final _this = this as BoxAgent;
    return 'BoxAgent(id: ${_this.id}, name: ${_this.name})';
  }
}

/// @nodoc
abstract mixin class $BoxAgentCopyWith<$Res> {
  factory $BoxAgentCopyWith(BoxAgent value, $Res Function(BoxAgent) _then) = _$BoxAgentCopyWithImpl;
  @useResult
  $Res call({String id, String name});
}

/// @nodoc
class _$BoxAgentCopyWithImpl<$Res> implements $BoxAgentCopyWith<$Res> {
  _$BoxAgentCopyWithImpl(this._self, this._then);

  final BoxAgent _self;
  final $Res Function(BoxAgent) _then;

  /// Create a copy of BoxAgent
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? id = null, Object? name = null}) {
    return _then(
      BoxAgent(
        id: null == id
            ? _self.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [BoxAgent].
extension BoxAgentPatterns on BoxAgent {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_BoxAgent value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _BoxAgent() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_BoxAgent value) $default) {
    final _that = this;
    switch (_that) {
      case _BoxAgent():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_BoxAgent value)? $default) {
    final _that = this;
    switch (_that) {
      case _BoxAgent() when $default != null:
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
    TResult Function(String id, String name)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _BoxAgent() when $default != null:
        return $default(_that.id, _that.name);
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
  TResult when<TResult extends Object?>(TResult Function(String id, String name) $default) {
    final _that = this;
    switch (_that) {
      case _BoxAgent():
        return $default(_that.id, _that.name);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(String id, String name)? $default) {
    final _that = this;
    switch (_that) {
      case _BoxAgent() when $default != null:
        return $default(_that.id, _that.name);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _BoxAgent implements BoxAgent {
  const _BoxAgent({required this.id, required this.name});
  factory _BoxAgent.fromJson(Map<String, dynamic> json) => _$BoxAgentFromJson(json);

  @override
  final String id;
  @override
  final String name;

  /// Create a copy of BoxAgent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$BoxAgentCopyWith<_BoxAgent> get copyWith => __$BoxAgentCopyWithImpl<_BoxAgent>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$BoxAgentToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _BoxAgent &&
            (identical(other.id, id) || other.id == id) &&
            (identical(other.name, name) || other.name == name));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, id, name);
  }

  @override
  String toString() {
    return 'BoxAgent(id: $id, name: $name)';
  }
}

/// @nodoc
abstract mixin class _$BoxAgentCopyWith<$Res> implements $BoxAgentCopyWith<$Res> {
  factory _$BoxAgentCopyWith(_BoxAgent value, $Res Function(_BoxAgent) _then) = __$BoxAgentCopyWithImpl;
  @override
  @useResult
  $Res call({String id, String name});
}

/// @nodoc
class __$BoxAgentCopyWithImpl<$Res> implements _$BoxAgentCopyWith<$Res> {
  __$BoxAgentCopyWithImpl(this._self, this._then);

  final _BoxAgent _self;
  final $Res Function(_BoxAgent) _then;

  /// Create a copy of BoxAgent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? id = null, Object? name = null}) {
    return _then(
      _BoxAgent(
        id: null == id
            ? _self.id
            : id // ignore: cast_nullable_to_non_nullable
                  as String,
        name: null == name
            ? _self.name
            : name // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
mixin _$BoxFacts {
  String get version;
  String? get commit;
  String? get image;
  String? get voiceModel;
  int? get packages;
  int? get localModels;
  int? get addons;

  /// Create a copy of BoxFacts
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $BoxFactsCopyWith<BoxFacts> get copyWith => _$BoxFactsCopyWithImpl<BoxFacts>(this as BoxFacts, _$identity);

  /// Serializes this BoxFacts to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as BoxFacts;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is BoxFacts &&
            (identical(other.version, _this.version) || other.version == _this.version) &&
            (identical(other.commit, _this.commit) || other.commit == _this.commit) &&
            (identical(other.image, _this.image) || other.image == _this.image) &&
            (identical(other.voiceModel, _this.voiceModel) || other.voiceModel == _this.voiceModel) &&
            (identical(other.packages, _this.packages) || other.packages == _this.packages) &&
            (identical(other.localModels, _this.localModels) || other.localModels == _this.localModels) &&
            (identical(other.addons, _this.addons) || other.addons == _this.addons));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as BoxFacts;
    return Object.hash(
      runtimeType,
      _this.version,
      _this.commit,
      _this.image,
      _this.voiceModel,
      _this.packages,
      _this.localModels,
      _this.addons,
    );
  }

  @override
  String toString() {
    final _this = this as BoxFacts;
    return 'BoxFacts(version: ${_this.version}, commit: ${_this.commit}, image: ${_this.image}, voiceModel: ${_this.voiceModel}, packages: ${_this.packages}, localModels: ${_this.localModels}, addons: ${_this.addons})';
  }
}

/// @nodoc
abstract mixin class $BoxFactsCopyWith<$Res> {
  factory $BoxFactsCopyWith(BoxFacts value, $Res Function(BoxFacts) _then) = _$BoxFactsCopyWithImpl;
  @useResult
  $Res call({
    String version,
    String? commit,
    String? image,
    String? voiceModel,
    int? packages,
    int? localModels,
    int? addons,
  });
}

/// @nodoc
class _$BoxFactsCopyWithImpl<$Res> implements $BoxFactsCopyWith<$Res> {
  _$BoxFactsCopyWithImpl(this._self, this._then);

  final BoxFacts _self;
  final $Res Function(BoxFacts) _then;

  /// Create a copy of BoxFacts
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? version = null,
    Object? commit = freezed,
    Object? image = freezed,
    Object? voiceModel = freezed,
    Object? packages = freezed,
    Object? localModels = freezed,
    Object? addons = freezed,
  }) {
    return _then(
      BoxFacts(
        version: null == version
            ? _self.version
            : version // ignore: cast_nullable_to_non_nullable
                  as String,
        commit: freezed == commit
            ? _self.commit
            : commit // ignore: cast_nullable_to_non_nullable
                  as String?,
        image: freezed == image
            ? _self.image
            : image // ignore: cast_nullable_to_non_nullable
                  as String?,
        voiceModel: freezed == voiceModel
            ? _self.voiceModel
            : voiceModel // ignore: cast_nullable_to_non_nullable
                  as String?,
        packages: freezed == packages
            ? _self.packages
            : packages // ignore: cast_nullable_to_non_nullable
                  as int?,
        localModels: freezed == localModels
            ? _self.localModels
            : localModels // ignore: cast_nullable_to_non_nullable
                  as int?,
        addons: freezed == addons
            ? _self.addons
            : addons // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [BoxFacts].
extension BoxFactsPatterns on BoxFacts {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_BoxFacts value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _BoxFacts() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_BoxFacts value) $default) {
    final _that = this;
    switch (_that) {
      case _BoxFacts():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_BoxFacts value)? $default) {
    final _that = this;
    switch (_that) {
      case _BoxFacts() when $default != null:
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
      String version,
      String? commit,
      String? image,
      String? voiceModel,
      int? packages,
      int? localModels,
      int? addons,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _BoxFacts() when $default != null:
        return $default(
          _that.version,
          _that.commit,
          _that.image,
          _that.voiceModel,
          _that.packages,
          _that.localModels,
          _that.addons,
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
      String version,
      String? commit,
      String? image,
      String? voiceModel,
      int? packages,
      int? localModels,
      int? addons,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BoxFacts():
        return $default(
          _that.version,
          _that.commit,
          _that.image,
          _that.voiceModel,
          _that.packages,
          _that.localModels,
          _that.addons,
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
      String version,
      String? commit,
      String? image,
      String? voiceModel,
      int? packages,
      int? localModels,
      int? addons,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _BoxFacts() when $default != null:
        return $default(
          _that.version,
          _that.commit,
          _that.image,
          _that.voiceModel,
          _that.packages,
          _that.localModels,
          _that.addons,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _BoxFacts implements BoxFacts {
  const _BoxFacts({
    required this.version,
    required this.commit,
    required this.image,
    required this.voiceModel,
    required this.packages,
    required this.localModels,
    required this.addons,
  });
  factory _BoxFacts.fromJson(Map<String, dynamic> json) => _$BoxFactsFromJson(json);

  @override
  final String version;
  @override
  final String? commit;
  @override
  final String? image;
  @override
  final String? voiceModel;
  @override
  final int? packages;
  @override
  final int? localModels;
  @override
  final int? addons;

  /// Create a copy of BoxFacts
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$BoxFactsCopyWith<_BoxFacts> get copyWith => __$BoxFactsCopyWithImpl<_BoxFacts>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$BoxFactsToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _BoxFacts &&
            (identical(other.version, version) || other.version == version) &&
            (identical(other.commit, commit) || other.commit == commit) &&
            (identical(other.image, image) || other.image == image) &&
            (identical(other.voiceModel, voiceModel) || other.voiceModel == voiceModel) &&
            (identical(other.packages, packages) || other.packages == packages) &&
            (identical(other.localModels, localModels) || other.localModels == localModels) &&
            (identical(other.addons, addons) || other.addons == addons));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, version, commit, image, voiceModel, packages, localModels, addons);
  }

  @override
  String toString() {
    return 'BoxFacts(version: $version, commit: $commit, image: $image, voiceModel: $voiceModel, packages: $packages, localModels: $localModels, addons: $addons)';
  }
}

/// @nodoc
abstract mixin class _$BoxFactsCopyWith<$Res> implements $BoxFactsCopyWith<$Res> {
  factory _$BoxFactsCopyWith(_BoxFacts value, $Res Function(_BoxFacts) _then) = __$BoxFactsCopyWithImpl;
  @override
  @useResult
  $Res call({
    String version,
    String? commit,
    String? image,
    String? voiceModel,
    int? packages,
    int? localModels,
    int? addons,
  });
}

/// @nodoc
class __$BoxFactsCopyWithImpl<$Res> implements _$BoxFactsCopyWith<$Res> {
  __$BoxFactsCopyWithImpl(this._self, this._then);

  final _BoxFacts _self;
  final $Res Function(_BoxFacts) _then;

  /// Create a copy of BoxFacts
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? version = null,
    Object? commit = freezed,
    Object? image = freezed,
    Object? voiceModel = freezed,
    Object? packages = freezed,
    Object? localModels = freezed,
    Object? addons = freezed,
  }) {
    return _then(
      _BoxFacts(
        version: null == version
            ? _self.version
            : version // ignore: cast_nullable_to_non_nullable
                  as String,
        commit: freezed == commit
            ? _self.commit
            : commit // ignore: cast_nullable_to_non_nullable
                  as String?,
        image: freezed == image
            ? _self.image
            : image // ignore: cast_nullable_to_non_nullable
                  as String?,
        voiceModel: freezed == voiceModel
            ? _self.voiceModel
            : voiceModel // ignore: cast_nullable_to_non_nullable
                  as String?,
        packages: freezed == packages
            ? _self.packages
            : packages // ignore: cast_nullable_to_non_nullable
                  as int?,
        localModels: freezed == localModels
            ? _self.localModels
            : localModels // ignore: cast_nullable_to_non_nullable
                  as int?,
        addons: freezed == addons
            ? _self.addons
            : addons // ignore: cast_nullable_to_non_nullable
                  as int?,
      ),
    );
  }
}

/// @nodoc
mixin _$UpdateBoxSettingsRequest {
  @JsonKey(includeIfNull: false)
  UiLanguage? get agentLanguage;
  @JsonKey(includeIfNull: false)
  UiLanguage? get uiLanguage;
  @JsonKey(includeIfNull: false)
  String? get defaultAgent;
  @JsonKey(includeIfNull: false)
  WorktreeMode? get worktreeMode;

  /// Create a copy of UpdateBoxSettingsRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $UpdateBoxSettingsRequestCopyWith<UpdateBoxSettingsRequest> get copyWith =>
      _$UpdateBoxSettingsRequestCopyWithImpl<UpdateBoxSettingsRequest>(this as UpdateBoxSettingsRequest, _$identity);

  /// Serializes this UpdateBoxSettingsRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as UpdateBoxSettingsRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is UpdateBoxSettingsRequest &&
            (identical(other.agentLanguage, _this.agentLanguage) || other.agentLanguage == _this.agentLanguage) &&
            (identical(other.uiLanguage, _this.uiLanguage) || other.uiLanguage == _this.uiLanguage) &&
            (identical(other.defaultAgent, _this.defaultAgent) || other.defaultAgent == _this.defaultAgent) &&
            (identical(other.worktreeMode, _this.worktreeMode) || other.worktreeMode == _this.worktreeMode));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as UpdateBoxSettingsRequest;
    return Object.hash(runtimeType, _this.agentLanguage, _this.uiLanguage, _this.defaultAgent, _this.worktreeMode);
  }

  @override
  String toString() {
    final _this = this as UpdateBoxSettingsRequest;
    return 'UpdateBoxSettingsRequest(agentLanguage: ${_this.agentLanguage}, uiLanguage: ${_this.uiLanguage}, defaultAgent: ${_this.defaultAgent}, worktreeMode: ${_this.worktreeMode})';
  }
}

/// @nodoc
abstract mixin class $UpdateBoxSettingsRequestCopyWith<$Res> {
  factory $UpdateBoxSettingsRequestCopyWith(
    UpdateBoxSettingsRequest value,
    $Res Function(UpdateBoxSettingsRequest) _then,
  ) = _$UpdateBoxSettingsRequestCopyWithImpl;
  @useResult
  $Res call({
    @JsonKey(includeIfNull: false) UiLanguage? agentLanguage,
    @JsonKey(includeIfNull: false) UiLanguage? uiLanguage,
    @JsonKey(includeIfNull: false) String? defaultAgent,
    @JsonKey(includeIfNull: false) WorktreeMode? worktreeMode,
  });
}

/// @nodoc
class _$UpdateBoxSettingsRequestCopyWithImpl<$Res> implements $UpdateBoxSettingsRequestCopyWith<$Res> {
  _$UpdateBoxSettingsRequestCopyWithImpl(this._self, this._then);

  final UpdateBoxSettingsRequest _self;
  final $Res Function(UpdateBoxSettingsRequest) _then;

  /// Create a copy of UpdateBoxSettingsRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? agentLanguage = freezed,
    Object? uiLanguage = freezed,
    Object? defaultAgent = freezed,
    Object? worktreeMode = freezed,
  }) {
    return _then(
      UpdateBoxSettingsRequest(
        agentLanguage: freezed == agentLanguage
            ? _self.agentLanguage
            : agentLanguage // ignore: cast_nullable_to_non_nullable
                  as UiLanguage?,
        uiLanguage: freezed == uiLanguage
            ? _self.uiLanguage
            : uiLanguage // ignore: cast_nullable_to_non_nullable
                  as UiLanguage?,
        defaultAgent: freezed == defaultAgent
            ? _self.defaultAgent
            : defaultAgent // ignore: cast_nullable_to_non_nullable
                  as String?,
        worktreeMode: freezed == worktreeMode
            ? _self.worktreeMode
            : worktreeMode // ignore: cast_nullable_to_non_nullable
                  as WorktreeMode?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [UpdateBoxSettingsRequest].
extension UpdateBoxSettingsRequestPatterns on UpdateBoxSettingsRequest {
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
    TResult Function(_UpdateBoxSettingsRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UpdateBoxSettingsRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_UpdateBoxSettingsRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _UpdateBoxSettingsRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_UpdateBoxSettingsRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _UpdateBoxSettingsRequest() when $default != null:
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
      @JsonKey(includeIfNull: false) UiLanguage? agentLanguage,
      @JsonKey(includeIfNull: false) UiLanguage? uiLanguage,
      @JsonKey(includeIfNull: false) String? defaultAgent,
      @JsonKey(includeIfNull: false) WorktreeMode? worktreeMode,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UpdateBoxSettingsRequest() when $default != null:
        return $default(_that.agentLanguage, _that.uiLanguage, _that.defaultAgent, _that.worktreeMode);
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
      @JsonKey(includeIfNull: false) UiLanguage? agentLanguage,
      @JsonKey(includeIfNull: false) UiLanguage? uiLanguage,
      @JsonKey(includeIfNull: false) String? defaultAgent,
      @JsonKey(includeIfNull: false) WorktreeMode? worktreeMode,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UpdateBoxSettingsRequest():
        return $default(_that.agentLanguage, _that.uiLanguage, _that.defaultAgent, _that.worktreeMode);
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
      @JsonKey(includeIfNull: false) UiLanguage? agentLanguage,
      @JsonKey(includeIfNull: false) UiLanguage? uiLanguage,
      @JsonKey(includeIfNull: false) String? defaultAgent,
      @JsonKey(includeIfNull: false) WorktreeMode? worktreeMode,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UpdateBoxSettingsRequest() when $default != null:
        return $default(_that.agentLanguage, _that.uiLanguage, _that.defaultAgent, _that.worktreeMode);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _UpdateBoxSettingsRequest implements UpdateBoxSettingsRequest {
  const _UpdateBoxSettingsRequest({
    @JsonKey(includeIfNull: false) this.agentLanguage,
    @JsonKey(includeIfNull: false) this.uiLanguage,
    @JsonKey(includeIfNull: false) this.defaultAgent,
    @JsonKey(includeIfNull: false) this.worktreeMode,
  });
  factory _UpdateBoxSettingsRequest.fromJson(Map<String, dynamic> json) => _$UpdateBoxSettingsRequestFromJson(json);

  @override
  @JsonKey(includeIfNull: false)
  final UiLanguage? agentLanguage;
  @override
  @JsonKey(includeIfNull: false)
  final UiLanguage? uiLanguage;
  @override
  @JsonKey(includeIfNull: false)
  final String? defaultAgent;
  @override
  @JsonKey(includeIfNull: false)
  final WorktreeMode? worktreeMode;

  /// Create a copy of UpdateBoxSettingsRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$UpdateBoxSettingsRequestCopyWith<_UpdateBoxSettingsRequest> get copyWith =>
      __$UpdateBoxSettingsRequestCopyWithImpl<_UpdateBoxSettingsRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$UpdateBoxSettingsRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _UpdateBoxSettingsRequest &&
            (identical(other.agentLanguage, agentLanguage) || other.agentLanguage == agentLanguage) &&
            (identical(other.uiLanguage, uiLanguage) || other.uiLanguage == uiLanguage) &&
            (identical(other.defaultAgent, defaultAgent) || other.defaultAgent == defaultAgent) &&
            (identical(other.worktreeMode, worktreeMode) || other.worktreeMode == worktreeMode));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, agentLanguage, uiLanguage, defaultAgent, worktreeMode);
  }

  @override
  String toString() {
    return 'UpdateBoxSettingsRequest(agentLanguage: $agentLanguage, uiLanguage: $uiLanguage, defaultAgent: $defaultAgent, worktreeMode: $worktreeMode)';
  }
}

/// @nodoc
abstract mixin class _$UpdateBoxSettingsRequestCopyWith<$Res> implements $UpdateBoxSettingsRequestCopyWith<$Res> {
  factory _$UpdateBoxSettingsRequestCopyWith(
    _UpdateBoxSettingsRequest value,
    $Res Function(_UpdateBoxSettingsRequest) _then,
  ) = __$UpdateBoxSettingsRequestCopyWithImpl;
  @override
  @useResult
  $Res call({
    @JsonKey(includeIfNull: false) UiLanguage? agentLanguage,
    @JsonKey(includeIfNull: false) UiLanguage? uiLanguage,
    @JsonKey(includeIfNull: false) String? defaultAgent,
    @JsonKey(includeIfNull: false) WorktreeMode? worktreeMode,
  });
}

/// @nodoc
class __$UpdateBoxSettingsRequestCopyWithImpl<$Res> implements _$UpdateBoxSettingsRequestCopyWith<$Res> {
  __$UpdateBoxSettingsRequestCopyWithImpl(this._self, this._then);

  final _UpdateBoxSettingsRequest _self;
  final $Res Function(_UpdateBoxSettingsRequest) _then;

  /// Create a copy of UpdateBoxSettingsRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? agentLanguage = freezed,
    Object? uiLanguage = freezed,
    Object? defaultAgent = freezed,
    Object? worktreeMode = freezed,
  }) {
    return _then(
      _UpdateBoxSettingsRequest(
        agentLanguage: freezed == agentLanguage
            ? _self.agentLanguage
            : agentLanguage // ignore: cast_nullable_to_non_nullable
                  as UiLanguage?,
        uiLanguage: freezed == uiLanguage
            ? _self.uiLanguage
            : uiLanguage // ignore: cast_nullable_to_non_nullable
                  as UiLanguage?,
        defaultAgent: freezed == defaultAgent
            ? _self.defaultAgent
            : defaultAgent // ignore: cast_nullable_to_non_nullable
                  as String?,
        worktreeMode: freezed == worktreeMode
            ? _self.worktreeMode
            : worktreeMode // ignore: cast_nullable_to_non_nullable
                  as WorktreeMode?,
      ),
    );
  }
}
