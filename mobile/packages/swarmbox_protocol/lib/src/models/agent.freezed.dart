// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'agent.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Agent {
  /// The herdr-core terminal address (`t3`, `t1k`: base 36): stable while the daemon lives, never reused.
  String get agentId;

  /// The tab's position, from 1: what the screens call "tab 1".
  int get index;
  String get title;
  @JsonKey(unknownEnumValue: AgentKind.unknown)
  AgentKind get kind;
  @JsonKey(unknownEnumValue: AgentState.unknown)
  AgentState get state;
  int? get progress;

  /// The status line the program reported (`pytest -q · 118 of 142`).
  String? get message;

  /// While blocked: what it waits for (`permission`).
  String? get blockedKind;

  /// While idle: how many things the turn left running, a dev server (`1 shell still running`); the turn is over (1.7).
  int? get background;

  /// The process in the foreground.
  String? get program;

  /// With the box user's home as `~`.
  String get cwd;
  String get folderId;
  String? get branch;
  AgentWorktree? get worktree;
  @JsonKey(unknownEnumValue: SessionContext.unknown)
  SessionContext? get context;
  bool get isActive;
  @NullableTimestampConverter()
  DateTime? get stateSince;
  String? get pinId;

  /// The sysop's summary of this tab, or null (none yet, or summaries off) (1.3).
  AgentSummary? get summary;

  /// The structured dialog currently open in this tab, or null (1.6).
  DialogDescriptor? get dialog;

  /// Create a copy of Agent
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentCopyWith<Agent> get copyWith => _$AgentCopyWithImpl<Agent>(this as Agent, _$identity);

  /// Serializes this Agent to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as Agent;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is Agent &&
            (identical(other.agentId, _this.agentId) || other.agentId == _this.agentId) &&
            (identical(other.index, _this.index) || other.index == _this.index) &&
            (identical(other.title, _this.title) || other.title == _this.title) &&
            (identical(other.kind, _this.kind) || other.kind == _this.kind) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.progress, _this.progress) || other.progress == _this.progress) &&
            (identical(other.message, _this.message) || other.message == _this.message) &&
            (identical(other.blockedKind, _this.blockedKind) || other.blockedKind == _this.blockedKind) &&
            (identical(other.background, _this.background) || other.background == _this.background) &&
            (identical(other.program, _this.program) || other.program == _this.program) &&
            (identical(other.cwd, _this.cwd) || other.cwd == _this.cwd) &&
            (identical(other.folderId, _this.folderId) || other.folderId == _this.folderId) &&
            (identical(other.branch, _this.branch) || other.branch == _this.branch) &&
            (identical(other.worktree, _this.worktree) || other.worktree == _this.worktree) &&
            (identical(other.context, _this.context) || other.context == _this.context) &&
            (identical(other.isActive, _this.isActive) || other.isActive == _this.isActive) &&
            (identical(other.stateSince, _this.stateSince) || other.stateSince == _this.stateSince) &&
            (identical(other.pinId, _this.pinId) || other.pinId == _this.pinId) &&
            (identical(other.summary, _this.summary) || other.summary == _this.summary) &&
            (identical(other.dialog, _this.dialog) || other.dialog == _this.dialog));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as Agent;
    return Object.hashAll([
      runtimeType,
      _this.agentId,
      _this.index,
      _this.title,
      _this.kind,
      _this.state,
      _this.progress,
      _this.message,
      _this.blockedKind,
      _this.background,
      _this.program,
      _this.cwd,
      _this.folderId,
      _this.branch,
      _this.worktree,
      _this.context,
      _this.isActive,
      _this.stateSince,
      _this.pinId,
      _this.summary,
      _this.dialog,
    ]);
  }

  @override
  String toString() {
    final _this = this as Agent;
    return 'Agent(agentId: ${_this.agentId}, index: ${_this.index}, title: ${_this.title}, kind: ${_this.kind}, state: ${_this.state}, progress: ${_this.progress}, message: ${_this.message}, blockedKind: ${_this.blockedKind}, background: ${_this.background}, program: ${_this.program}, cwd: ${_this.cwd}, folderId: ${_this.folderId}, branch: ${_this.branch}, worktree: ${_this.worktree}, context: ${_this.context}, isActive: ${_this.isActive}, stateSince: ${_this.stateSince}, pinId: ${_this.pinId}, summary: ${_this.summary}, dialog: ${_this.dialog})';
  }
}

/// @nodoc
abstract mixin class $AgentCopyWith<$Res> {
  factory $AgentCopyWith(Agent value, $Res Function(Agent) _then) = _$AgentCopyWithImpl;
  @useResult
  $Res call({
    String agentId,
    int index,
    String title,
    @JsonKey(unknownEnumValue: AgentKind.unknown) AgentKind kind,
    @JsonKey(unknownEnumValue: AgentState.unknown) AgentState state,
    int? progress,
    String? message,
    String? blockedKind,
    int? background,
    String? program,
    String cwd,
    String folderId,
    String? branch,
    AgentWorktree? worktree,
    @JsonKey(unknownEnumValue: SessionContext.unknown) SessionContext? context,
    bool isActive,
    @NullableTimestampConverter() DateTime? stateSince,
    String? pinId,
    AgentSummary? summary,
    DialogDescriptor? dialog,
  });

  $AgentWorktreeCopyWith<$Res>? get worktree;
  $AgentSummaryCopyWith<$Res>? get summary;
  $DialogDescriptorCopyWith<$Res>? get dialog;
}

/// @nodoc
class _$AgentCopyWithImpl<$Res> implements $AgentCopyWith<$Res> {
  _$AgentCopyWithImpl(this._self, this._then);

  final Agent _self;
  final $Res Function(Agent) _then;

  /// Create a copy of Agent
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? agentId = null,
    Object? index = null,
    Object? title = null,
    Object? kind = null,
    Object? state = null,
    Object? progress = freezed,
    Object? message = freezed,
    Object? blockedKind = freezed,
    Object? background = freezed,
    Object? program = freezed,
    Object? cwd = null,
    Object? folderId = null,
    Object? branch = freezed,
    Object? worktree = freezed,
    Object? context = freezed,
    Object? isActive = null,
    Object? stateSince = freezed,
    Object? pinId = freezed,
    Object? summary = freezed,
    Object? dialog = freezed,
  }) {
    return _then(
      Agent(
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        index: null == index
            ? _self.index
            : index // ignore: cast_nullable_to_non_nullable
                  as int,
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as AgentKind,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as AgentState,
        progress: freezed == progress
            ? _self.progress
            : progress // ignore: cast_nullable_to_non_nullable
                  as int?,
        message: freezed == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String?,
        blockedKind: freezed == blockedKind
            ? _self.blockedKind
            : blockedKind // ignore: cast_nullable_to_non_nullable
                  as String?,
        background: freezed == background
            ? _self.background
            : background // ignore: cast_nullable_to_non_nullable
                  as int?,
        program: freezed == program
            ? _self.program
            : program // ignore: cast_nullable_to_non_nullable
                  as String?,
        cwd: null == cwd
            ? _self.cwd
            : cwd // ignore: cast_nullable_to_non_nullable
                  as String,
        folderId: null == folderId
            ? _self.folderId
            : folderId // ignore: cast_nullable_to_non_nullable
                  as String,
        branch: freezed == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String?,
        worktree: freezed == worktree
            ? _self.worktree
            : worktree // ignore: cast_nullable_to_non_nullable
                  as AgentWorktree?,
        context: freezed == context
            ? _self.context
            : context // ignore: cast_nullable_to_non_nullable
                  as SessionContext?,
        isActive: null == isActive
            ? _self.isActive
            : isActive // ignore: cast_nullable_to_non_nullable
                  as bool,
        stateSince: freezed == stateSince
            ? _self.stateSince
            : stateSince // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        pinId: freezed == pinId
            ? _self.pinId
            : pinId // ignore: cast_nullable_to_non_nullable
                  as String?,
        summary: freezed == summary
            ? _self.summary
            : summary // ignore: cast_nullable_to_non_nullable
                  as AgentSummary?,
        dialog: freezed == dialog
            ? _self.dialog
            : dialog // ignore: cast_nullable_to_non_nullable
                  as DialogDescriptor?,
      ),
    );
  }

  /// Create a copy of Agent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AgentWorktreeCopyWith<$Res>? get worktree {
    if (_self.worktree == null) {
      return null;
    }

    return $AgentWorktreeCopyWith<$Res>(_self.worktree!, (value) {
      return _then(_self.copyWith(worktree: value));
    });
  }

  /// Create a copy of Agent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AgentSummaryCopyWith<$Res>? get summary {
    if (_self.summary == null) {
      return null;
    }

    return $AgentSummaryCopyWith<$Res>(_self.summary!, (value) {
      return _then(_self.copyWith(summary: value));
    });
  }

  /// Create a copy of Agent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $DialogDescriptorCopyWith<$Res>? get dialog {
    if (_self.dialog == null) {
      return null;
    }

    return $DialogDescriptorCopyWith<$Res>(_self.dialog!, (value) {
      return _then(_self.copyWith(dialog: value));
    });
  }
}

/// Adds pattern-matching-related methods to [Agent].
extension AgentPatterns on Agent {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_Agent value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _Agent() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_Agent value) $default) {
    final _that = this;
    switch (_that) {
      case _Agent():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_Agent value)? $default) {
    final _that = this;
    switch (_that) {
      case _Agent() when $default != null:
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
      String agentId,
      int index,
      String title,
      @JsonKey(unknownEnumValue: AgentKind.unknown) AgentKind kind,
      @JsonKey(unknownEnumValue: AgentState.unknown) AgentState state,
      int? progress,
      String? message,
      String? blockedKind,
      int? background,
      String? program,
      String cwd,
      String folderId,
      String? branch,
      AgentWorktree? worktree,
      @JsonKey(unknownEnumValue: SessionContext.unknown) SessionContext? context,
      bool isActive,
      @NullableTimestampConverter() DateTime? stateSince,
      String? pinId,
      AgentSummary? summary,
      DialogDescriptor? dialog,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _Agent() when $default != null:
        return $default(
          _that.agentId,
          _that.index,
          _that.title,
          _that.kind,
          _that.state,
          _that.progress,
          _that.message,
          _that.blockedKind,
          _that.background,
          _that.program,
          _that.cwd,
          _that.folderId,
          _that.branch,
          _that.worktree,
          _that.context,
          _that.isActive,
          _that.stateSince,
          _that.pinId,
          _that.summary,
          _that.dialog,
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
      String agentId,
      int index,
      String title,
      @JsonKey(unknownEnumValue: AgentKind.unknown) AgentKind kind,
      @JsonKey(unknownEnumValue: AgentState.unknown) AgentState state,
      int? progress,
      String? message,
      String? blockedKind,
      int? background,
      String? program,
      String cwd,
      String folderId,
      String? branch,
      AgentWorktree? worktree,
      @JsonKey(unknownEnumValue: SessionContext.unknown) SessionContext? context,
      bool isActive,
      @NullableTimestampConverter() DateTime? stateSince,
      String? pinId,
      AgentSummary? summary,
      DialogDescriptor? dialog,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Agent():
        return $default(
          _that.agentId,
          _that.index,
          _that.title,
          _that.kind,
          _that.state,
          _that.progress,
          _that.message,
          _that.blockedKind,
          _that.background,
          _that.program,
          _that.cwd,
          _that.folderId,
          _that.branch,
          _that.worktree,
          _that.context,
          _that.isActive,
          _that.stateSince,
          _that.pinId,
          _that.summary,
          _that.dialog,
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
      String agentId,
      int index,
      String title,
      @JsonKey(unknownEnumValue: AgentKind.unknown) AgentKind kind,
      @JsonKey(unknownEnumValue: AgentState.unknown) AgentState state,
      int? progress,
      String? message,
      String? blockedKind,
      int? background,
      String? program,
      String cwd,
      String folderId,
      String? branch,
      AgentWorktree? worktree,
      @JsonKey(unknownEnumValue: SessionContext.unknown) SessionContext? context,
      bool isActive,
      @NullableTimestampConverter() DateTime? stateSince,
      String? pinId,
      AgentSummary? summary,
      DialogDescriptor? dialog,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _Agent() when $default != null:
        return $default(
          _that.agentId,
          _that.index,
          _that.title,
          _that.kind,
          _that.state,
          _that.progress,
          _that.message,
          _that.blockedKind,
          _that.background,
          _that.program,
          _that.cwd,
          _that.folderId,
          _that.branch,
          _that.worktree,
          _that.context,
          _that.isActive,
          _that.stateSince,
          _that.pinId,
          _that.summary,
          _that.dialog,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _Agent implements Agent {
  const _Agent({
    required this.agentId,
    required this.index,
    required this.title,
    @JsonKey(unknownEnumValue: AgentKind.unknown) required this.kind,
    @JsonKey(unknownEnumValue: AgentState.unknown) required this.state,
    this.progress,
    this.message,
    this.blockedKind,
    this.background,
    this.program,
    required this.cwd,
    required this.folderId,
    this.branch,
    this.worktree,
    @JsonKey(unknownEnumValue: SessionContext.unknown) this.context,
    required this.isActive,
    @NullableTimestampConverter() this.stateSince,
    this.pinId,
    this.summary,
    this.dialog,
  });
  factory _Agent.fromJson(Map<String, dynamic> json) => _$AgentFromJson(json);

  /// The herdr-core terminal address (`t3`, `t1k`: base 36): stable while the daemon lives, never reused.
  @override
  final String agentId;

  /// The tab's position, from 1: what the screens call "tab 1".
  @override
  final int index;
  @override
  final String title;
  @override
  @JsonKey(unknownEnumValue: AgentKind.unknown)
  final AgentKind kind;
  @override
  @JsonKey(unknownEnumValue: AgentState.unknown)
  final AgentState state;
  @override
  final int? progress;

  /// The status line the program reported (`pytest -q · 118 of 142`).
  @override
  final String? message;

  /// While blocked: what it waits for (`permission`).
  @override
  final String? blockedKind;

  /// While idle: how many things the turn left running, a dev server (`1 shell still running`); the turn is over (1.7).
  @override
  final int? background;

  /// The process in the foreground.
  @override
  final String? program;

  /// With the box user's home as `~`.
  @override
  final String cwd;
  @override
  final String folderId;
  @override
  final String? branch;
  @override
  final AgentWorktree? worktree;
  @override
  @JsonKey(unknownEnumValue: SessionContext.unknown)
  final SessionContext? context;
  @override
  final bool isActive;
  @override
  @NullableTimestampConverter()
  final DateTime? stateSince;
  @override
  final String? pinId;

  /// The sysop's summary of this tab, or null (none yet, or summaries off) (1.3).
  @override
  final AgentSummary? summary;

  /// The structured dialog currently open in this tab, or null (1.6).
  @override
  final DialogDescriptor? dialog;

  /// Create a copy of Agent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AgentCopyWith<_Agent> get copyWith => __$AgentCopyWithImpl<_Agent>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AgentToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _Agent &&
            (identical(other.agentId, agentId) || other.agentId == agentId) &&
            (identical(other.index, index) || other.index == index) &&
            (identical(other.title, title) || other.title == title) &&
            (identical(other.kind, kind) || other.kind == kind) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.progress, progress) || other.progress == progress) &&
            (identical(other.message, message) || other.message == message) &&
            (identical(other.blockedKind, blockedKind) || other.blockedKind == blockedKind) &&
            (identical(other.background, background) || other.background == background) &&
            (identical(other.program, program) || other.program == program) &&
            (identical(other.cwd, cwd) || other.cwd == cwd) &&
            (identical(other.folderId, folderId) || other.folderId == folderId) &&
            (identical(other.branch, branch) || other.branch == branch) &&
            (identical(other.worktree, worktree) || other.worktree == worktree) &&
            (identical(other.context, context) || other.context == context) &&
            (identical(other.isActive, isActive) || other.isActive == isActive) &&
            (identical(other.stateSince, stateSince) || other.stateSince == stateSince) &&
            (identical(other.pinId, pinId) || other.pinId == pinId) &&
            (identical(other.summary, summary) || other.summary == summary) &&
            (identical(other.dialog, dialog) || other.dialog == dialog));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hashAll([
      runtimeType,
      agentId,
      index,
      title,
      kind,
      state,
      progress,
      message,
      blockedKind,
      background,
      program,
      cwd,
      folderId,
      branch,
      worktree,
      context,
      isActive,
      stateSince,
      pinId,
      summary,
      dialog,
    ]);
  }

  @override
  String toString() {
    return 'Agent(agentId: $agentId, index: $index, title: $title, kind: $kind, state: $state, progress: $progress, message: $message, blockedKind: $blockedKind, background: $background, program: $program, cwd: $cwd, folderId: $folderId, branch: $branch, worktree: $worktree, context: $context, isActive: $isActive, stateSince: $stateSince, pinId: $pinId, summary: $summary, dialog: $dialog)';
  }
}

/// @nodoc
abstract mixin class _$AgentCopyWith<$Res> implements $AgentCopyWith<$Res> {
  factory _$AgentCopyWith(_Agent value, $Res Function(_Agent) _then) = __$AgentCopyWithImpl;
  @override
  @useResult
  $Res call({
    String agentId,
    int index,
    String title,
    @JsonKey(unknownEnumValue: AgentKind.unknown) AgentKind kind,
    @JsonKey(unknownEnumValue: AgentState.unknown) AgentState state,
    int? progress,
    String? message,
    String? blockedKind,
    int? background,
    String? program,
    String cwd,
    String folderId,
    String? branch,
    AgentWorktree? worktree,
    @JsonKey(unknownEnumValue: SessionContext.unknown) SessionContext? context,
    bool isActive,
    @NullableTimestampConverter() DateTime? stateSince,
    String? pinId,
    AgentSummary? summary,
    DialogDescriptor? dialog,
  });

  @override
  $AgentWorktreeCopyWith<$Res>? get worktree;
  @override
  $AgentSummaryCopyWith<$Res>? get summary;
  @override
  $DialogDescriptorCopyWith<$Res>? get dialog;
}

/// @nodoc
class __$AgentCopyWithImpl<$Res> implements _$AgentCopyWith<$Res> {
  __$AgentCopyWithImpl(this._self, this._then);

  final _Agent _self;
  final $Res Function(_Agent) _then;

  /// Create a copy of Agent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? agentId = null,
    Object? index = null,
    Object? title = null,
    Object? kind = null,
    Object? state = null,
    Object? progress = freezed,
    Object? message = freezed,
    Object? blockedKind = freezed,
    Object? background = freezed,
    Object? program = freezed,
    Object? cwd = null,
    Object? folderId = null,
    Object? branch = freezed,
    Object? worktree = freezed,
    Object? context = freezed,
    Object? isActive = null,
    Object? stateSince = freezed,
    Object? pinId = freezed,
    Object? summary = freezed,
    Object? dialog = freezed,
  }) {
    return _then(
      _Agent(
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        index: null == index
            ? _self.index
            : index // ignore: cast_nullable_to_non_nullable
                  as int,
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as AgentKind,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as AgentState,
        progress: freezed == progress
            ? _self.progress
            : progress // ignore: cast_nullable_to_non_nullable
                  as int?,
        message: freezed == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String?,
        blockedKind: freezed == blockedKind
            ? _self.blockedKind
            : blockedKind // ignore: cast_nullable_to_non_nullable
                  as String?,
        background: freezed == background
            ? _self.background
            : background // ignore: cast_nullable_to_non_nullable
                  as int?,
        program: freezed == program
            ? _self.program
            : program // ignore: cast_nullable_to_non_nullable
                  as String?,
        cwd: null == cwd
            ? _self.cwd
            : cwd // ignore: cast_nullable_to_non_nullable
                  as String,
        folderId: null == folderId
            ? _self.folderId
            : folderId // ignore: cast_nullable_to_non_nullable
                  as String,
        branch: freezed == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String?,
        worktree: freezed == worktree
            ? _self.worktree
            : worktree // ignore: cast_nullable_to_non_nullable
                  as AgentWorktree?,
        context: freezed == context
            ? _self.context
            : context // ignore: cast_nullable_to_non_nullable
                  as SessionContext?,
        isActive: null == isActive
            ? _self.isActive
            : isActive // ignore: cast_nullable_to_non_nullable
                  as bool,
        stateSince: freezed == stateSince
            ? _self.stateSince
            : stateSince // ignore: cast_nullable_to_non_nullable
                  as DateTime?,
        pinId: freezed == pinId
            ? _self.pinId
            : pinId // ignore: cast_nullable_to_non_nullable
                  as String?,
        summary: freezed == summary
            ? _self.summary
            : summary // ignore: cast_nullable_to_non_nullable
                  as AgentSummary?,
        dialog: freezed == dialog
            ? _self.dialog
            : dialog // ignore: cast_nullable_to_non_nullable
                  as DialogDescriptor?,
      ),
    );
  }

  /// Create a copy of Agent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AgentWorktreeCopyWith<$Res>? get worktree {
    if (_self.worktree == null) {
      return null;
    }

    return $AgentWorktreeCopyWith<$Res>(_self.worktree!, (value) {
      return _then(_self.copyWith(worktree: value));
    });
  }

  /// Create a copy of Agent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AgentSummaryCopyWith<$Res>? get summary {
    if (_self.summary == null) {
      return null;
    }

    return $AgentSummaryCopyWith<$Res>(_self.summary!, (value) {
      return _then(_self.copyWith(summary: value));
    });
  }

  /// Create a copy of Agent
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $DialogDescriptorCopyWith<$Res>? get dialog {
    if (_self.dialog == null) {
      return null;
    }

    return $DialogDescriptorCopyWith<$Res>(_self.dialog!, (value) {
      return _then(_self.copyWith(dialog: value));
    });
  }
}

/// @nodoc
mixin _$AgentSummary {
  String get text;
  @JsonKey(unknownEnumValue: SummaryAttention.unknown)
  SummaryAttention get attention;
  @TimestampConverter()
  DateTime get at;
  @JsonKey(unknownEnumValue: SummaryTrigger.unknown)
  SummaryTrigger get trigger;
  @JsonKey(unknownEnumValue: AgentState.unknown)
  AgentState get state;
  int get prompt;

  /// Create a copy of AgentSummary
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentSummaryCopyWith<AgentSummary> get copyWith =>
      _$AgentSummaryCopyWithImpl<AgentSummary>(this as AgentSummary, _$identity);

  /// Serializes this AgentSummary to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AgentSummary;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AgentSummary &&
            (identical(other.text, _this.text) || other.text == _this.text) &&
            (identical(other.attention, _this.attention) || other.attention == _this.attention) &&
            (identical(other.at, _this.at) || other.at == _this.at) &&
            (identical(other.trigger, _this.trigger) || other.trigger == _this.trigger) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.prompt, _this.prompt) || other.prompt == _this.prompt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AgentSummary;
    return Object.hash(runtimeType, _this.text, _this.attention, _this.at, _this.trigger, _this.state, _this.prompt);
  }

  @override
  String toString() {
    final _this = this as AgentSummary;
    return 'AgentSummary(text: ${_this.text}, attention: ${_this.attention}, at: ${_this.at}, trigger: ${_this.trigger}, state: ${_this.state}, prompt: ${_this.prompt})';
  }
}

/// @nodoc
abstract mixin class $AgentSummaryCopyWith<$Res> {
  factory $AgentSummaryCopyWith(AgentSummary value, $Res Function(AgentSummary) _then) = _$AgentSummaryCopyWithImpl;
  @useResult
  $Res call({
    String text,
    @JsonKey(unknownEnumValue: SummaryAttention.unknown) SummaryAttention attention,
    @TimestampConverter() DateTime at,
    @JsonKey(unknownEnumValue: SummaryTrigger.unknown) SummaryTrigger trigger,
    @JsonKey(unknownEnumValue: AgentState.unknown) AgentState state,
    int prompt,
  });
}

/// @nodoc
class _$AgentSummaryCopyWithImpl<$Res> implements $AgentSummaryCopyWith<$Res> {
  _$AgentSummaryCopyWithImpl(this._self, this._then);

  final AgentSummary _self;
  final $Res Function(AgentSummary) _then;

  /// Create a copy of AgentSummary
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? text = null,
    Object? attention = null,
    Object? at = null,
    Object? trigger = null,
    Object? state = null,
    Object? prompt = null,
  }) {
    return _then(
      AgentSummary(
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        attention: null == attention
            ? _self.attention
            : attention // ignore: cast_nullable_to_non_nullable
                  as SummaryAttention,
        at: null == at
            ? _self.at
            : at // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        trigger: null == trigger
            ? _self.trigger
            : trigger // ignore: cast_nullable_to_non_nullable
                  as SummaryTrigger,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as AgentState,
        prompt: null == prompt
            ? _self.prompt
            : prompt // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AgentSummary].
extension AgentSummaryPatterns on AgentSummary {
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
    TResult Function(_AgentSummary value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AgentSummary() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AgentSummary value) $default) {
    final _that = this;
    switch (_that) {
      case _AgentSummary():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AgentSummary value)? $default) {
    final _that = this;
    switch (_that) {
      case _AgentSummary() when $default != null:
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
      String text,
      @JsonKey(unknownEnumValue: SummaryAttention.unknown) SummaryAttention attention,
      @TimestampConverter() DateTime at,
      @JsonKey(unknownEnumValue: SummaryTrigger.unknown) SummaryTrigger trigger,
      @JsonKey(unknownEnumValue: AgentState.unknown) AgentState state,
      int prompt,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AgentSummary() when $default != null:
        return $default(_that.text, _that.attention, _that.at, _that.trigger, _that.state, _that.prompt);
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
      String text,
      @JsonKey(unknownEnumValue: SummaryAttention.unknown) SummaryAttention attention,
      @TimestampConverter() DateTime at,
      @JsonKey(unknownEnumValue: SummaryTrigger.unknown) SummaryTrigger trigger,
      @JsonKey(unknownEnumValue: AgentState.unknown) AgentState state,
      int prompt,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AgentSummary():
        return $default(_that.text, _that.attention, _that.at, _that.trigger, _that.state, _that.prompt);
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
      String text,
      @JsonKey(unknownEnumValue: SummaryAttention.unknown) SummaryAttention attention,
      @TimestampConverter() DateTime at,
      @JsonKey(unknownEnumValue: SummaryTrigger.unknown) SummaryTrigger trigger,
      @JsonKey(unknownEnumValue: AgentState.unknown) AgentState state,
      int prompt,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AgentSummary() when $default != null:
        return $default(_that.text, _that.attention, _that.at, _that.trigger, _that.state, _that.prompt);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AgentSummary implements AgentSummary {
  const _AgentSummary({
    required this.text,
    @JsonKey(unknownEnumValue: SummaryAttention.unknown) required this.attention,
    @TimestampConverter() required this.at,
    @JsonKey(unknownEnumValue: SummaryTrigger.unknown) required this.trigger,
    @JsonKey(unknownEnumValue: AgentState.unknown) required this.state,
    required this.prompt,
  });
  factory _AgentSummary.fromJson(Map<String, dynamic> json) => _$AgentSummaryFromJson(json);

  @override
  final String text;
  @override
  @JsonKey(unknownEnumValue: SummaryAttention.unknown)
  final SummaryAttention attention;
  @override
  @TimestampConverter()
  final DateTime at;
  @override
  @JsonKey(unknownEnumValue: SummaryTrigger.unknown)
  final SummaryTrigger trigger;
  @override
  @JsonKey(unknownEnumValue: AgentState.unknown)
  final AgentState state;
  @override
  final int prompt;

  /// Create a copy of AgentSummary
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AgentSummaryCopyWith<_AgentSummary> get copyWith => __$AgentSummaryCopyWithImpl<_AgentSummary>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AgentSummaryToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AgentSummary &&
            (identical(other.text, text) || other.text == text) &&
            (identical(other.attention, attention) || other.attention == attention) &&
            (identical(other.at, at) || other.at == at) &&
            (identical(other.trigger, trigger) || other.trigger == trigger) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.prompt, prompt) || other.prompt == prompt));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, text, attention, at, trigger, state, prompt);
  }

  @override
  String toString() {
    return 'AgentSummary(text: $text, attention: $attention, at: $at, trigger: $trigger, state: $state, prompt: $prompt)';
  }
}

/// @nodoc
abstract mixin class _$AgentSummaryCopyWith<$Res> implements $AgentSummaryCopyWith<$Res> {
  factory _$AgentSummaryCopyWith(_AgentSummary value, $Res Function(_AgentSummary) _then) = __$AgentSummaryCopyWithImpl;
  @override
  @useResult
  $Res call({
    String text,
    @JsonKey(unknownEnumValue: SummaryAttention.unknown) SummaryAttention attention,
    @TimestampConverter() DateTime at,
    @JsonKey(unknownEnumValue: SummaryTrigger.unknown) SummaryTrigger trigger,
    @JsonKey(unknownEnumValue: AgentState.unknown) AgentState state,
    int prompt,
  });
}

/// @nodoc
class __$AgentSummaryCopyWithImpl<$Res> implements _$AgentSummaryCopyWith<$Res> {
  __$AgentSummaryCopyWithImpl(this._self, this._then);

  final _AgentSummary _self;
  final $Res Function(_AgentSummary) _then;

  /// Create a copy of AgentSummary
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? text = null,
    Object? attention = null,
    Object? at = null,
    Object? trigger = null,
    Object? state = null,
    Object? prompt = null,
  }) {
    return _then(
      _AgentSummary(
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        attention: null == attention
            ? _self.attention
            : attention // ignore: cast_nullable_to_non_nullable
                  as SummaryAttention,
        at: null == at
            ? _self.at
            : at // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        trigger: null == trigger
            ? _self.trigger
            : trigger // ignore: cast_nullable_to_non_nullable
                  as SummaryTrigger,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as AgentState,
        prompt: null == prompt
            ? _self.prompt
            : prompt // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// @nodoc
mixin _$AgentWorktree {
  String get branch;
  String get base;

  /// Create a copy of AgentWorktree
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentWorktreeCopyWith<AgentWorktree> get copyWith =>
      _$AgentWorktreeCopyWithImpl<AgentWorktree>(this as AgentWorktree, _$identity);

  /// Serializes this AgentWorktree to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AgentWorktree;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AgentWorktree &&
            (identical(other.branch, _this.branch) || other.branch == _this.branch) &&
            (identical(other.base, _this.base) || other.base == _this.base));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AgentWorktree;
    return Object.hash(runtimeType, _this.branch, _this.base);
  }

  @override
  String toString() {
    final _this = this as AgentWorktree;
    return 'AgentWorktree(branch: ${_this.branch}, base: ${_this.base})';
  }
}

/// @nodoc
abstract mixin class $AgentWorktreeCopyWith<$Res> {
  factory $AgentWorktreeCopyWith(AgentWorktree value, $Res Function(AgentWorktree) _then) = _$AgentWorktreeCopyWithImpl;
  @useResult
  $Res call({String branch, String base});
}

/// @nodoc
class _$AgentWorktreeCopyWithImpl<$Res> implements $AgentWorktreeCopyWith<$Res> {
  _$AgentWorktreeCopyWithImpl(this._self, this._then);

  final AgentWorktree _self;
  final $Res Function(AgentWorktree) _then;

  /// Create a copy of AgentWorktree
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? branch = null, Object? base = null}) {
    return _then(
      AgentWorktree(
        branch: null == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String,
        base: null == base
            ? _self.base
            : base // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AgentWorktree].
extension AgentWorktreePatterns on AgentWorktree {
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
    TResult Function(_AgentWorktree value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AgentWorktree() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AgentWorktree value) $default) {
    final _that = this;
    switch (_that) {
      case _AgentWorktree():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AgentWorktree value)? $default) {
    final _that = this;
    switch (_that) {
      case _AgentWorktree() when $default != null:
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
    TResult Function(String branch, String base)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AgentWorktree() when $default != null:
        return $default(_that.branch, _that.base);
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
  TResult when<TResult extends Object?>(TResult Function(String branch, String base) $default) {
    final _that = this;
    switch (_that) {
      case _AgentWorktree():
        return $default(_that.branch, _that.base);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(String branch, String base)? $default) {
    final _that = this;
    switch (_that) {
      case _AgentWorktree() when $default != null:
        return $default(_that.branch, _that.base);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AgentWorktree implements AgentWorktree {
  const _AgentWorktree({required this.branch, required this.base});
  factory _AgentWorktree.fromJson(Map<String, dynamic> json) => _$AgentWorktreeFromJson(json);

  @override
  final String branch;
  @override
  final String base;

  /// Create a copy of AgentWorktree
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AgentWorktreeCopyWith<_AgentWorktree> get copyWith =>
      __$AgentWorktreeCopyWithImpl<_AgentWorktree>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AgentWorktreeToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AgentWorktree &&
            (identical(other.branch, branch) || other.branch == branch) &&
            (identical(other.base, base) || other.base == base));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, branch, base);
  }

  @override
  String toString() {
    return 'AgentWorktree(branch: $branch, base: $base)';
  }
}

/// @nodoc
abstract mixin class _$AgentWorktreeCopyWith<$Res> implements $AgentWorktreeCopyWith<$Res> {
  factory _$AgentWorktreeCopyWith(_AgentWorktree value, $Res Function(_AgentWorktree) _then) =
      __$AgentWorktreeCopyWithImpl;
  @override
  @useResult
  $Res call({String branch, String base});
}

/// @nodoc
class __$AgentWorktreeCopyWithImpl<$Res> implements _$AgentWorktreeCopyWith<$Res> {
  __$AgentWorktreeCopyWithImpl(this._self, this._then);

  final _AgentWorktree _self;
  final $Res Function(_AgentWorktree) _then;

  /// Create a copy of AgentWorktree
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? branch = null, Object? base = null}) {
    return _then(
      _AgentWorktree(
        branch: null == branch
            ? _self.branch
            : branch // ignore: cast_nullable_to_non_nullable
                  as String,
        base: null == base
            ? _self.base
            : base // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}
