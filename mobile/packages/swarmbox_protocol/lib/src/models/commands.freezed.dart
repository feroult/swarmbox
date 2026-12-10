// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'commands.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$AgentScreen {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  String get agentId;
  List<String> get lines;
  String get sig;
  bool get altScreen;

  /// The lines' colours (1.5), one list of runs per line, when the box has them; null: plain text with marks.
  @JsonKey(includeIfNull: false)
  List<List<ScreenRun>>? get styles;

  /// Create a copy of AgentScreen
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentScreenCopyWith<AgentScreen> get copyWith =>
      _$AgentScreenCopyWithImpl<AgentScreen>(this as AgentScreen, _$identity);

  /// Serializes this AgentScreen to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AgentScreen;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AgentScreen &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.agentId, _this.agentId) || other.agentId == _this.agentId) &&
            const DeepCollectionEquality().equals(other.lines, _this.lines) &&
            (identical(other.sig, _this.sig) || other.sig == _this.sig) &&
            (identical(other.altScreen, _this.altScreen) || other.altScreen == _this.altScreen) &&
            const DeepCollectionEquality().equals(other.styles, _this.styles));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AgentScreen;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.agentId,
      const DeepCollectionEquality().hash(_this.lines),
      _this.sig,
      _this.altScreen,
      const DeepCollectionEquality().hash(_this.styles),
    );
  }

  @override
  String toString() {
    final _this = this as AgentScreen;
    return 'AgentScreen(serverTime: ${_this.serverTime}, seq: ${_this.seq}, agentId: ${_this.agentId}, lines: ${_this.lines}, sig: ${_this.sig}, altScreen: ${_this.altScreen}, styles: ${_this.styles})';
  }
}

/// @nodoc
abstract mixin class $AgentScreenCopyWith<$Res> {
  factory $AgentScreenCopyWith(AgentScreen value, $Res Function(AgentScreen) _then) = _$AgentScreenCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String agentId,
    List<String> lines,
    String sig,
    bool altScreen,
    @JsonKey(includeIfNull: false) List<List<ScreenRun>>? styles,
  });
}

/// @nodoc
class _$AgentScreenCopyWithImpl<$Res> implements $AgentScreenCopyWith<$Res> {
  _$AgentScreenCopyWithImpl(this._self, this._then);

  final AgentScreen _self;
  final $Res Function(AgentScreen) _then;

  /// Create a copy of AgentScreen
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? agentId = null,
    Object? lines = null,
    Object? sig = null,
    Object? altScreen = null,
    Object? styles = freezed,
  }) {
    return _then(
      AgentScreen(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        lines: null == lines
            ? _self.lines
            : lines // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        sig: null == sig
            ? _self.sig
            : sig // ignore: cast_nullable_to_non_nullable
                  as String,
        altScreen: null == altScreen
            ? _self.altScreen
            : altScreen // ignore: cast_nullable_to_non_nullable
                  as bool,
        styles: freezed == styles
            ? _self.styles
            : styles // ignore: cast_nullable_to_non_nullable
                  as List<List<ScreenRun>>?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AgentScreen].
extension AgentScreenPatterns on AgentScreen {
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
    TResult Function(_AgentScreen value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AgentScreen() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AgentScreen value) $default) {
    final _that = this;
    switch (_that) {
      case _AgentScreen():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AgentScreen value)? $default) {
    final _that = this;
    switch (_that) {
      case _AgentScreen() when $default != null:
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
      String agentId,
      List<String> lines,
      String sig,
      bool altScreen,
      @JsonKey(includeIfNull: false) List<List<ScreenRun>>? styles,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AgentScreen() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.agentId,
          _that.lines,
          _that.sig,
          _that.altScreen,
          _that.styles,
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
      String agentId,
      List<String> lines,
      String sig,
      bool altScreen,
      @JsonKey(includeIfNull: false) List<List<ScreenRun>>? styles,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AgentScreen():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.agentId,
          _that.lines,
          _that.sig,
          _that.altScreen,
          _that.styles,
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
      String agentId,
      List<String> lines,
      String sig,
      bool altScreen,
      @JsonKey(includeIfNull: false) List<List<ScreenRun>>? styles,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _AgentScreen() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.agentId,
          _that.lines,
          _that.sig,
          _that.altScreen,
          _that.styles,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AgentScreen implements AgentScreen {
  const _AgentScreen({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.agentId,
    List<String> lines = const <String>[],
    required this.sig,
    required this.altScreen,
    @JsonKey(includeIfNull: false) List<List<ScreenRun>>? styles,
  }) : _lines = lines,
       _styles = styles;
  factory _AgentScreen.fromJson(Map<String, dynamic> json) => _$AgentScreenFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final String agentId;
  final List<String> _lines;
  @override
  @JsonKey()
  List<String> get lines {
    if (_lines is EqualUnmodifiableListView) return _lines;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_lines);
  }

  @override
  final String sig;
  @override
  final bool altScreen;

  /// The lines' colours (1.5), one list of runs per line, when the box has them; null: plain text with marks.
  final List<List<ScreenRun>>? _styles;

  /// The lines' colours (1.5), one list of runs per line, when the box has them; null: plain text with marks.
  @override
  @JsonKey(includeIfNull: false)
  List<List<ScreenRun>>? get styles {
    final value = _styles;
    if (value == null) return null;
    if (_styles is EqualUnmodifiableListView) return _styles;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(value);
  }

  /// Create a copy of AgentScreen
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AgentScreenCopyWith<_AgentScreen> get copyWith => __$AgentScreenCopyWithImpl<_AgentScreen>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AgentScreenToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AgentScreen &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.agentId, agentId) || other.agentId == agentId) &&
            const DeepCollectionEquality().equals(other.lines, _lines) &&
            (identical(other.sig, sig) || other.sig == sig) &&
            (identical(other.altScreen, altScreen) || other.altScreen == altScreen) &&
            const DeepCollectionEquality().equals(other.styles, _styles));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      serverTime,
      seq,
      agentId,
      const DeepCollectionEquality().hash(_lines),
      sig,
      altScreen,
      const DeepCollectionEquality().hash(_styles),
    );
  }

  @override
  String toString() {
    return 'AgentScreen(serverTime: $serverTime, seq: $seq, agentId: $agentId, lines: $lines, sig: $sig, altScreen: $altScreen, styles: $styles)';
  }
}

/// @nodoc
abstract mixin class _$AgentScreenCopyWith<$Res> implements $AgentScreenCopyWith<$Res> {
  factory _$AgentScreenCopyWith(_AgentScreen value, $Res Function(_AgentScreen) _then) = __$AgentScreenCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    String agentId,
    List<String> lines,
    String sig,
    bool altScreen,
    @JsonKey(includeIfNull: false) List<List<ScreenRun>>? styles,
  });
}

/// @nodoc
class __$AgentScreenCopyWithImpl<$Res> implements _$AgentScreenCopyWith<$Res> {
  __$AgentScreenCopyWithImpl(this._self, this._then);

  final _AgentScreen _self;
  final $Res Function(_AgentScreen) _then;

  /// Create a copy of AgentScreen
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? agentId = null,
    Object? lines = null,
    Object? sig = null,
    Object? altScreen = null,
    Object? styles = freezed,
  }) {
    return _then(
      _AgentScreen(
        serverTime: null == serverTime
            ? _self.serverTime
            : serverTime // ignore: cast_nullable_to_non_nullable
                  as DateTime,
        seq: null == seq
            ? _self.seq
            : seq // ignore: cast_nullable_to_non_nullable
                  as Seq,
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        lines: null == lines
            ? _self._lines
            : lines // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        sig: null == sig
            ? _self.sig
            : sig // ignore: cast_nullable_to_non_nullable
                  as String,
        altScreen: null == altScreen
            ? _self.altScreen
            : altScreen // ignore: cast_nullable_to_non_nullable
                  as bool,
        styles: freezed == styles
            ? _self._styles
            : styles // ignore: cast_nullable_to_non_nullable
                  as List<List<ScreenRun>>?,
      ),
    );
  }
}

/// @nodoc
mixin _$ScreenRun {
  int get at;
  int get len;
  @JsonKey(includeIfNull: false)
  Object? get fg;
  @JsonKey(includeIfNull: false)
  Object? get bg;
  @JsonKey(includeIfNull: false)
  bool? get bold;
  @JsonKey(includeIfNull: false)
  bool? get dim;
  @JsonKey(includeIfNull: false)
  bool? get italic;
  @JsonKey(includeIfNull: false)
  bool? get underline;
  @JsonKey(includeIfNull: false)
  bool? get inverse;

  /// Create a copy of ScreenRun
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ScreenRunCopyWith<ScreenRun> get copyWith => _$ScreenRunCopyWithImpl<ScreenRun>(this as ScreenRun, _$identity);

  /// Serializes this ScreenRun to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as ScreenRun;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ScreenRun &&
            (identical(other.at, _this.at) || other.at == _this.at) &&
            (identical(other.len, _this.len) || other.len == _this.len) &&
            const DeepCollectionEquality().equals(other.fg, _this.fg) &&
            const DeepCollectionEquality().equals(other.bg, _this.bg) &&
            (identical(other.bold, _this.bold) || other.bold == _this.bold) &&
            (identical(other.dim, _this.dim) || other.dim == _this.dim) &&
            (identical(other.italic, _this.italic) || other.italic == _this.italic) &&
            (identical(other.underline, _this.underline) || other.underline == _this.underline) &&
            (identical(other.inverse, _this.inverse) || other.inverse == _this.inverse));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as ScreenRun;
    return Object.hash(
      runtimeType,
      _this.at,
      _this.len,
      const DeepCollectionEquality().hash(_this.fg),
      const DeepCollectionEquality().hash(_this.bg),
      _this.bold,
      _this.dim,
      _this.italic,
      _this.underline,
      _this.inverse,
    );
  }

  @override
  String toString() {
    final _this = this as ScreenRun;
    return 'ScreenRun(at: ${_this.at}, len: ${_this.len}, fg: ${_this.fg}, bg: ${_this.bg}, bold: ${_this.bold}, dim: ${_this.dim}, italic: ${_this.italic}, underline: ${_this.underline}, inverse: ${_this.inverse})';
  }
}

/// @nodoc
abstract mixin class $ScreenRunCopyWith<$Res> {
  factory $ScreenRunCopyWith(ScreenRun value, $Res Function(ScreenRun) _then) = _$ScreenRunCopyWithImpl;
  @useResult
  $Res call({
    int at,
    int len,
    @JsonKey(includeIfNull: false) Object? fg,
    @JsonKey(includeIfNull: false) Object? bg,
    @JsonKey(includeIfNull: false) bool? bold,
    @JsonKey(includeIfNull: false) bool? dim,
    @JsonKey(includeIfNull: false) bool? italic,
    @JsonKey(includeIfNull: false) bool? underline,
    @JsonKey(includeIfNull: false) bool? inverse,
  });
}

/// @nodoc
class _$ScreenRunCopyWithImpl<$Res> implements $ScreenRunCopyWith<$Res> {
  _$ScreenRunCopyWithImpl(this._self, this._then);

  final ScreenRun _self;
  final $Res Function(ScreenRun) _then;

  /// Create a copy of ScreenRun
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? at = null,
    Object? len = null,
    Object? fg = freezed,
    Object? bg = freezed,
    Object? bold = freezed,
    Object? dim = freezed,
    Object? italic = freezed,
    Object? underline = freezed,
    Object? inverse = freezed,
  }) {
    return _then(
      ScreenRun(
        at: null == at
            ? _self.at
            : at // ignore: cast_nullable_to_non_nullable
                  as int,
        len: null == len
            ? _self.len
            : len // ignore: cast_nullable_to_non_nullable
                  as int,
        fg: freezed == fg ? _self.fg : fg,
        bg: freezed == bg ? _self.bg : bg,
        bold: freezed == bold
            ? _self.bold
            : bold // ignore: cast_nullable_to_non_nullable
                  as bool?,
        dim: freezed == dim
            ? _self.dim
            : dim // ignore: cast_nullable_to_non_nullable
                  as bool?,
        italic: freezed == italic
            ? _self.italic
            : italic // ignore: cast_nullable_to_non_nullable
                  as bool?,
        underline: freezed == underline
            ? _self.underline
            : underline // ignore: cast_nullable_to_non_nullable
                  as bool?,
        inverse: freezed == inverse
            ? _self.inverse
            : inverse // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [ScreenRun].
extension ScreenRunPatterns on ScreenRun {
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
  TResult maybeMap<TResult extends Object?>(TResult Function(_ScreenRun value)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _ScreenRun() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_ScreenRun value) $default) {
    final _that = this;
    switch (_that) {
      case _ScreenRun():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_ScreenRun value)? $default) {
    final _that = this;
    switch (_that) {
      case _ScreenRun() when $default != null:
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
      int at,
      int len,
      @JsonKey(includeIfNull: false) Object? fg,
      @JsonKey(includeIfNull: false) Object? bg,
      @JsonKey(includeIfNull: false) bool? bold,
      @JsonKey(includeIfNull: false) bool? dim,
      @JsonKey(includeIfNull: false) bool? italic,
      @JsonKey(includeIfNull: false) bool? underline,
      @JsonKey(includeIfNull: false) bool? inverse,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _ScreenRun() when $default != null:
        return $default(
          _that.at,
          _that.len,
          _that.fg,
          _that.bg,
          _that.bold,
          _that.dim,
          _that.italic,
          _that.underline,
          _that.inverse,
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
      int at,
      int len,
      @JsonKey(includeIfNull: false) Object? fg,
      @JsonKey(includeIfNull: false) Object? bg,
      @JsonKey(includeIfNull: false) bool? bold,
      @JsonKey(includeIfNull: false) bool? dim,
      @JsonKey(includeIfNull: false) bool? italic,
      @JsonKey(includeIfNull: false) bool? underline,
      @JsonKey(includeIfNull: false) bool? inverse,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ScreenRun():
        return $default(
          _that.at,
          _that.len,
          _that.fg,
          _that.bg,
          _that.bold,
          _that.dim,
          _that.italic,
          _that.underline,
          _that.inverse,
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
      int at,
      int len,
      @JsonKey(includeIfNull: false) Object? fg,
      @JsonKey(includeIfNull: false) Object? bg,
      @JsonKey(includeIfNull: false) bool? bold,
      @JsonKey(includeIfNull: false) bool? dim,
      @JsonKey(includeIfNull: false) bool? italic,
      @JsonKey(includeIfNull: false) bool? underline,
      @JsonKey(includeIfNull: false) bool? inverse,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _ScreenRun() when $default != null:
        return $default(
          _that.at,
          _that.len,
          _that.fg,
          _that.bg,
          _that.bold,
          _that.dim,
          _that.italic,
          _that.underline,
          _that.inverse,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _ScreenRun implements ScreenRun {
  const _ScreenRun({
    required this.at,
    required this.len,
    @JsonKey(includeIfNull: false) this.fg,
    @JsonKey(includeIfNull: false) this.bg,
    @JsonKey(includeIfNull: false) this.bold,
    @JsonKey(includeIfNull: false) this.dim,
    @JsonKey(includeIfNull: false) this.italic,
    @JsonKey(includeIfNull: false) this.underline,
    @JsonKey(includeIfNull: false) this.inverse,
  });
  factory _ScreenRun.fromJson(Map<String, dynamic> json) => _$ScreenRunFromJson(json);

  @override
  final int at;
  @override
  final int len;
  @override
  @JsonKey(includeIfNull: false)
  final Object? fg;
  @override
  @JsonKey(includeIfNull: false)
  final Object? bg;
  @override
  @JsonKey(includeIfNull: false)
  final bool? bold;
  @override
  @JsonKey(includeIfNull: false)
  final bool? dim;
  @override
  @JsonKey(includeIfNull: false)
  final bool? italic;
  @override
  @JsonKey(includeIfNull: false)
  final bool? underline;
  @override
  @JsonKey(includeIfNull: false)
  final bool? inverse;

  /// Create a copy of ScreenRun
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$ScreenRunCopyWith<_ScreenRun> get copyWith => __$ScreenRunCopyWithImpl<_ScreenRun>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$ScreenRunToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _ScreenRun &&
            (identical(other.at, at) || other.at == at) &&
            (identical(other.len, len) || other.len == len) &&
            const DeepCollectionEquality().equals(other.fg, fg) &&
            const DeepCollectionEquality().equals(other.bg, bg) &&
            (identical(other.bold, bold) || other.bold == bold) &&
            (identical(other.dim, dim) || other.dim == dim) &&
            (identical(other.italic, italic) || other.italic == italic) &&
            (identical(other.underline, underline) || other.underline == underline) &&
            (identical(other.inverse, inverse) || other.inverse == inverse));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(
      runtimeType,
      at,
      len,
      const DeepCollectionEquality().hash(fg),
      const DeepCollectionEquality().hash(bg),
      bold,
      dim,
      italic,
      underline,
      inverse,
    );
  }

  @override
  String toString() {
    return 'ScreenRun(at: $at, len: $len, fg: $fg, bg: $bg, bold: $bold, dim: $dim, italic: $italic, underline: $underline, inverse: $inverse)';
  }
}

/// @nodoc
abstract mixin class _$ScreenRunCopyWith<$Res> implements $ScreenRunCopyWith<$Res> {
  factory _$ScreenRunCopyWith(_ScreenRun value, $Res Function(_ScreenRun) _then) = __$ScreenRunCopyWithImpl;
  @override
  @useResult
  $Res call({
    int at,
    int len,
    @JsonKey(includeIfNull: false) Object? fg,
    @JsonKey(includeIfNull: false) Object? bg,
    @JsonKey(includeIfNull: false) bool? bold,
    @JsonKey(includeIfNull: false) bool? dim,
    @JsonKey(includeIfNull: false) bool? italic,
    @JsonKey(includeIfNull: false) bool? underline,
    @JsonKey(includeIfNull: false) bool? inverse,
  });
}

/// @nodoc
class __$ScreenRunCopyWithImpl<$Res> implements _$ScreenRunCopyWith<$Res> {
  __$ScreenRunCopyWithImpl(this._self, this._then);

  final _ScreenRun _self;
  final $Res Function(_ScreenRun) _then;

  /// Create a copy of ScreenRun
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? at = null,
    Object? len = null,
    Object? fg = freezed,
    Object? bg = freezed,
    Object? bold = freezed,
    Object? dim = freezed,
    Object? italic = freezed,
    Object? underline = freezed,
    Object? inverse = freezed,
  }) {
    return _then(
      _ScreenRun(
        at: null == at
            ? _self.at
            : at // ignore: cast_nullable_to_non_nullable
                  as int,
        len: null == len
            ? _self.len
            : len // ignore: cast_nullable_to_non_nullable
                  as int,
        fg: freezed == fg ? _self.fg : fg,
        bg: freezed == bg ? _self.bg : bg,
        bold: freezed == bold
            ? _self.bold
            : bold // ignore: cast_nullable_to_non_nullable
                  as bool?,
        dim: freezed == dim
            ? _self.dim
            : dim // ignore: cast_nullable_to_non_nullable
                  as bool?,
        italic: freezed == italic
            ? _self.italic
            : italic // ignore: cast_nullable_to_non_nullable
                  as bool?,
        underline: freezed == underline
            ? _self.underline
            : underline // ignore: cast_nullable_to_non_nullable
                  as bool?,
        inverse: freezed == inverse
            ? _self.inverse
            : inverse // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// @nodoc
mixin _$GoalRequest {
  String get text;
  String? get agentHint;
  @JsonKey(includeIfNull: false)
  String? get clientId;

  /// Create a copy of GoalRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $GoalRequestCopyWith<GoalRequest> get copyWith =>
      _$GoalRequestCopyWithImpl<GoalRequest>(this as GoalRequest, _$identity);

  /// Serializes this GoalRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as GoalRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is GoalRequest &&
            (identical(other.text, _this.text) || other.text == _this.text) &&
            (identical(other.agentHint, _this.agentHint) || other.agentHint == _this.agentHint) &&
            (identical(other.clientId, _this.clientId) || other.clientId == _this.clientId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as GoalRequest;
    return Object.hash(runtimeType, _this.text, _this.agentHint, _this.clientId);
  }

  @override
  String toString() {
    final _this = this as GoalRequest;
    return 'GoalRequest(text: ${_this.text}, agentHint: ${_this.agentHint}, clientId: ${_this.clientId})';
  }
}

/// @nodoc
abstract mixin class $GoalRequestCopyWith<$Res> {
  factory $GoalRequestCopyWith(GoalRequest value, $Res Function(GoalRequest) _then) = _$GoalRequestCopyWithImpl;
  @useResult
  $Res call({String text, String? agentHint, @JsonKey(includeIfNull: false) String? clientId});
}

/// @nodoc
class _$GoalRequestCopyWithImpl<$Res> implements $GoalRequestCopyWith<$Res> {
  _$GoalRequestCopyWithImpl(this._self, this._then);

  final GoalRequest _self;
  final $Res Function(GoalRequest) _then;

  /// Create a copy of GoalRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? text = null, Object? agentHint = freezed, Object? clientId = freezed}) {
    return _then(
      GoalRequest(
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        agentHint: freezed == agentHint
            ? _self.agentHint
            : agentHint // ignore: cast_nullable_to_non_nullable
                  as String?,
        clientId: freezed == clientId
            ? _self.clientId
            : clientId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [GoalRequest].
extension GoalRequestPatterns on GoalRequest {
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
    TResult Function(_GoalRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _GoalRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_GoalRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _GoalRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_GoalRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _GoalRequest() when $default != null:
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
    TResult Function(String text, String? agentHint, @JsonKey(includeIfNull: false) String? clientId)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _GoalRequest() when $default != null:
        return $default(_that.text, _that.agentHint, _that.clientId);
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
    TResult Function(String text, String? agentHint, @JsonKey(includeIfNull: false) String? clientId) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _GoalRequest():
        return $default(_that.text, _that.agentHint, _that.clientId);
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
    TResult? Function(String text, String? agentHint, @JsonKey(includeIfNull: false) String? clientId)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _GoalRequest() when $default != null:
        return $default(_that.text, _that.agentHint, _that.clientId);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _GoalRequest implements GoalRequest {
  const _GoalRequest({required this.text, required this.agentHint, @JsonKey(includeIfNull: false) this.clientId});
  factory _GoalRequest.fromJson(Map<String, dynamic> json) => _$GoalRequestFromJson(json);

  @override
  final String text;
  @override
  final String? agentHint;
  @override
  @JsonKey(includeIfNull: false)
  final String? clientId;

  /// Create a copy of GoalRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$GoalRequestCopyWith<_GoalRequest> get copyWith => __$GoalRequestCopyWithImpl<_GoalRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$GoalRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _GoalRequest &&
            (identical(other.text, text) || other.text == text) &&
            (identical(other.agentHint, agentHint) || other.agentHint == agentHint) &&
            (identical(other.clientId, clientId) || other.clientId == clientId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, text, agentHint, clientId);
  }

  @override
  String toString() {
    return 'GoalRequest(text: $text, agentHint: $agentHint, clientId: $clientId)';
  }
}

/// @nodoc
abstract mixin class _$GoalRequestCopyWith<$Res> implements $GoalRequestCopyWith<$Res> {
  factory _$GoalRequestCopyWith(_GoalRequest value, $Res Function(_GoalRequest) _then) = __$GoalRequestCopyWithImpl;
  @override
  @useResult
  $Res call({String text, String? agentHint, @JsonKey(includeIfNull: false) String? clientId});
}

/// @nodoc
class __$GoalRequestCopyWithImpl<$Res> implements _$GoalRequestCopyWith<$Res> {
  __$GoalRequestCopyWithImpl(this._self, this._then);

  final _GoalRequest _self;
  final $Res Function(_GoalRequest) _then;

  /// Create a copy of GoalRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? text = null, Object? agentHint = freezed, Object? clientId = freezed}) {
    return _then(
      _GoalRequest(
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        agentHint: freezed == agentHint
            ? _self.agentHint
            : agentHint // ignore: cast_nullable_to_non_nullable
                  as String?,
        clientId: freezed == clientId
            ? _self.clientId
            : clientId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$DecisionRequest {
  String get decision;

  /// Create a copy of DecisionRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $DecisionRequestCopyWith<DecisionRequest> get copyWith =>
      _$DecisionRequestCopyWithImpl<DecisionRequest>(this as DecisionRequest, _$identity);

  /// Serializes this DecisionRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as DecisionRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is DecisionRequest &&
            (identical(other.decision, _this.decision) || other.decision == _this.decision));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as DecisionRequest;
    return Object.hash(runtimeType, _this.decision);
  }

  @override
  String toString() {
    final _this = this as DecisionRequest;
    return 'DecisionRequest(decision: ${_this.decision})';
  }
}

/// @nodoc
abstract mixin class $DecisionRequestCopyWith<$Res> {
  factory $DecisionRequestCopyWith(DecisionRequest value, $Res Function(DecisionRequest) _then) =
      _$DecisionRequestCopyWithImpl;
  @useResult
  $Res call({String decision});
}

/// @nodoc
class _$DecisionRequestCopyWithImpl<$Res> implements $DecisionRequestCopyWith<$Res> {
  _$DecisionRequestCopyWithImpl(this._self, this._then);

  final DecisionRequest _self;
  final $Res Function(DecisionRequest) _then;

  /// Create a copy of DecisionRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? decision = null}) {
    return _then(
      DecisionRequest(
        decision: null == decision
            ? _self.decision
            : decision // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [DecisionRequest].
extension DecisionRequestPatterns on DecisionRequest {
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
    TResult Function(_DecisionRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _DecisionRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_DecisionRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _DecisionRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_DecisionRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _DecisionRequest() when $default != null:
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
  TResult maybeWhen<TResult extends Object?>(TResult Function(String decision)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _DecisionRequest() when $default != null:
        return $default(_that.decision);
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
  TResult when<TResult extends Object?>(TResult Function(String decision) $default) {
    final _that = this;
    switch (_that) {
      case _DecisionRequest():
        return $default(_that.decision);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(String decision)? $default) {
    final _that = this;
    switch (_that) {
      case _DecisionRequest() when $default != null:
        return $default(_that.decision);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _DecisionRequest implements DecisionRequest {
  const _DecisionRequest({required this.decision});
  factory _DecisionRequest.fromJson(Map<String, dynamic> json) => _$DecisionRequestFromJson(json);

  @override
  final String decision;

  /// Create a copy of DecisionRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$DecisionRequestCopyWith<_DecisionRequest> get copyWith =>
      __$DecisionRequestCopyWithImpl<_DecisionRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$DecisionRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _DecisionRequest &&
            (identical(other.decision, decision) || other.decision == decision));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, decision);
  }

  @override
  String toString() {
    return 'DecisionRequest(decision: $decision)';
  }
}

/// @nodoc
abstract mixin class _$DecisionRequestCopyWith<$Res> implements $DecisionRequestCopyWith<$Res> {
  factory _$DecisionRequestCopyWith(_DecisionRequest value, $Res Function(_DecisionRequest) _then) =
      __$DecisionRequestCopyWithImpl;
  @override
  @useResult
  $Res call({String decision});
}

/// @nodoc
class __$DecisionRequestCopyWithImpl<$Res> implements _$DecisionRequestCopyWith<$Res> {
  __$DecisionRequestCopyWithImpl(this._self, this._then);

  final _DecisionRequest _self;
  final $Res Function(_DecisionRequest) _then;

  /// Create a copy of DecisionRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? decision = null}) {
    return _then(
      _DecisionRequest(
        decision: null == decision
            ? _self.decision
            : decision // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
mixin _$AnswerRequest {
  String get answer;

  /// Create a copy of AnswerRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AnswerRequestCopyWith<AnswerRequest> get copyWith =>
      _$AnswerRequestCopyWithImpl<AnswerRequest>(this as AnswerRequest, _$identity);

  /// Serializes this AnswerRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as AnswerRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AnswerRequest &&
            (identical(other.answer, _this.answer) || other.answer == _this.answer));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as AnswerRequest;
    return Object.hash(runtimeType, _this.answer);
  }

  @override
  String toString() {
    final _this = this as AnswerRequest;
    return 'AnswerRequest(answer: ${_this.answer})';
  }
}

/// @nodoc
abstract mixin class $AnswerRequestCopyWith<$Res> {
  factory $AnswerRequestCopyWith(AnswerRequest value, $Res Function(AnswerRequest) _then) = _$AnswerRequestCopyWithImpl;
  @useResult
  $Res call({String answer});
}

/// @nodoc
class _$AnswerRequestCopyWithImpl<$Res> implements $AnswerRequestCopyWith<$Res> {
  _$AnswerRequestCopyWithImpl(this._self, this._then);

  final AnswerRequest _self;
  final $Res Function(AnswerRequest) _then;

  /// Create a copy of AnswerRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? answer = null}) {
    return _then(
      AnswerRequest(
        answer: null == answer
            ? _self.answer
            : answer // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [AnswerRequest].
extension AnswerRequestPatterns on AnswerRequest {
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
    TResult Function(_AnswerRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _AnswerRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_AnswerRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _AnswerRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_AnswerRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _AnswerRequest() when $default != null:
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
  TResult maybeWhen<TResult extends Object?>(TResult Function(String answer)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _AnswerRequest() when $default != null:
        return $default(_that.answer);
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
  TResult when<TResult extends Object?>(TResult Function(String answer) $default) {
    final _that = this;
    switch (_that) {
      case _AnswerRequest():
        return $default(_that.answer);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(String answer)? $default) {
    final _that = this;
    switch (_that) {
      case _AnswerRequest() when $default != null:
        return $default(_that.answer);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _AnswerRequest implements AnswerRequest {
  const _AnswerRequest({required this.answer});
  factory _AnswerRequest.fromJson(Map<String, dynamic> json) => _$AnswerRequestFromJson(json);

  @override
  final String answer;

  /// Create a copy of AnswerRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$AnswerRequestCopyWith<_AnswerRequest> get copyWith =>
      __$AnswerRequestCopyWithImpl<_AnswerRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$AnswerRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _AnswerRequest &&
            (identical(other.answer, answer) || other.answer == answer));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, answer);
  }

  @override
  String toString() {
    return 'AnswerRequest(answer: $answer)';
  }
}

/// @nodoc
abstract mixin class _$AnswerRequestCopyWith<$Res> implements $AnswerRequestCopyWith<$Res> {
  factory _$AnswerRequestCopyWith(_AnswerRequest value, $Res Function(_AnswerRequest) _then) =
      __$AnswerRequestCopyWithImpl;
  @override
  @useResult
  $Res call({String answer});
}

/// @nodoc
class __$AnswerRequestCopyWithImpl<$Res> implements _$AnswerRequestCopyWith<$Res> {
  __$AnswerRequestCopyWithImpl(this._self, this._then);

  final _AnswerRequest _self;
  final $Res Function(_AnswerRequest) _then;

  /// Create a copy of AnswerRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? answer = null}) {
    return _then(
      _AnswerRequest(
        answer: null == answer
            ? _self.answer
            : answer // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
mixin _$SendRequest {
  String get mode;
  String get text;
  @JsonKey(includeIfNull: false)
  List<String>? get attachments;

  /// Create a copy of SendRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $SendRequestCopyWith<SendRequest> get copyWith =>
      _$SendRequestCopyWithImpl<SendRequest>(this as SendRequest, _$identity);

  /// Serializes this SendRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as SendRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is SendRequest &&
            (identical(other.mode, _this.mode) || other.mode == _this.mode) &&
            (identical(other.text, _this.text) || other.text == _this.text) &&
            const DeepCollectionEquality().equals(other.attachments, _this.attachments));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as SendRequest;
    return Object.hash(runtimeType, _this.mode, _this.text, const DeepCollectionEquality().hash(_this.attachments));
  }

  @override
  String toString() {
    final _this = this as SendRequest;
    return 'SendRequest(mode: ${_this.mode}, text: ${_this.text}, attachments: ${_this.attachments})';
  }
}

/// @nodoc
abstract mixin class $SendRequestCopyWith<$Res> {
  factory $SendRequestCopyWith(SendRequest value, $Res Function(SendRequest) _then) = _$SendRequestCopyWithImpl;
  @useResult
  $Res call({String mode, String text, @JsonKey(includeIfNull: false) List<String>? attachments});
}

/// @nodoc
class _$SendRequestCopyWithImpl<$Res> implements $SendRequestCopyWith<$Res> {
  _$SendRequestCopyWithImpl(this._self, this._then);

  final SendRequest _self;
  final $Res Function(SendRequest) _then;

  /// Create a copy of SendRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? mode = null, Object? text = null, Object? attachments = freezed}) {
    return _then(
      SendRequest(
        mode: null == mode
            ? _self.mode
            : mode // ignore: cast_nullable_to_non_nullable
                  as String,
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        attachments: freezed == attachments
            ? _self.attachments
            : attachments // ignore: cast_nullable_to_non_nullable
                  as List<String>?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [SendRequest].
extension SendRequestPatterns on SendRequest {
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
    TResult Function(_SendRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SendRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_SendRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _SendRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_SendRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _SendRequest() when $default != null:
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
    TResult Function(String mode, String text, @JsonKey(includeIfNull: false) List<String>? attachments)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SendRequest() when $default != null:
        return $default(_that.mode, _that.text, _that.attachments);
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
    TResult Function(String mode, String text, @JsonKey(includeIfNull: false) List<String>? attachments) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SendRequest():
        return $default(_that.mode, _that.text, _that.attachments);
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
    TResult? Function(String mode, String text, @JsonKey(includeIfNull: false) List<String>? attachments)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _SendRequest() when $default != null:
        return $default(_that.mode, _that.text, _that.attachments);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _SendRequest implements SendRequest {
  const _SendRequest({required this.mode, required this.text, @JsonKey(includeIfNull: false) List<String>? attachments})
    : _attachments = attachments;
  factory _SendRequest.fromJson(Map<String, dynamic> json) => _$SendRequestFromJson(json);

  @override
  final String mode;
  @override
  final String text;
  final List<String>? _attachments;
  @override
  @JsonKey(includeIfNull: false)
  List<String>? get attachments {
    final value = _attachments;
    if (value == null) return null;
    if (_attachments is EqualUnmodifiableListView) return _attachments;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(value);
  }

  /// Create a copy of SendRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$SendRequestCopyWith<_SendRequest> get copyWith => __$SendRequestCopyWithImpl<_SendRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$SendRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _SendRequest &&
            (identical(other.mode, mode) || other.mode == mode) &&
            (identical(other.text, text) || other.text == text) &&
            const DeepCollectionEquality().equals(other.attachments, _attachments));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, mode, text, const DeepCollectionEquality().hash(_attachments));
  }

  @override
  String toString() {
    return 'SendRequest(mode: $mode, text: $text, attachments: $attachments)';
  }
}

/// @nodoc
abstract mixin class _$SendRequestCopyWith<$Res> implements $SendRequestCopyWith<$Res> {
  factory _$SendRequestCopyWith(_SendRequest value, $Res Function(_SendRequest) _then) = __$SendRequestCopyWithImpl;
  @override
  @useResult
  $Res call({String mode, String text, @JsonKey(includeIfNull: false) List<String>? attachments});
}

/// @nodoc
class __$SendRequestCopyWithImpl<$Res> implements _$SendRequestCopyWith<$Res> {
  __$SendRequestCopyWithImpl(this._self, this._then);

  final _SendRequest _self;
  final $Res Function(_SendRequest) _then;

  /// Create a copy of SendRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? mode = null, Object? text = null, Object? attachments = freezed}) {
    return _then(
      _SendRequest(
        mode: null == mode
            ? _self.mode
            : mode // ignore: cast_nullable_to_non_nullable
                  as String,
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        attachments: freezed == attachments
            ? _self._attachments
            : attachments // ignore: cast_nullable_to_non_nullable
                  as List<String>?,
      ),
    );
  }
}

/// @nodoc
mixin _$SizeRequest {
  int get cols;
  int get rows;

  /// Create a copy of SizeRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $SizeRequestCopyWith<SizeRequest> get copyWith =>
      _$SizeRequestCopyWithImpl<SizeRequest>(this as SizeRequest, _$identity);

  /// Serializes this SizeRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as SizeRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is SizeRequest &&
            (identical(other.cols, _this.cols) || other.cols == _this.cols) &&
            (identical(other.rows, _this.rows) || other.rows == _this.rows));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as SizeRequest;
    return Object.hash(runtimeType, _this.cols, _this.rows);
  }

  @override
  String toString() {
    final _this = this as SizeRequest;
    return 'SizeRequest(cols: ${_this.cols}, rows: ${_this.rows})';
  }
}

/// @nodoc
abstract mixin class $SizeRequestCopyWith<$Res> {
  factory $SizeRequestCopyWith(SizeRequest value, $Res Function(SizeRequest) _then) = _$SizeRequestCopyWithImpl;
  @useResult
  $Res call({int cols, int rows});
}

/// @nodoc
class _$SizeRequestCopyWithImpl<$Res> implements $SizeRequestCopyWith<$Res> {
  _$SizeRequestCopyWithImpl(this._self, this._then);

  final SizeRequest _self;
  final $Res Function(SizeRequest) _then;

  /// Create a copy of SizeRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? cols = null, Object? rows = null}) {
    return _then(
      SizeRequest(
        cols: null == cols
            ? _self.cols
            : cols // ignore: cast_nullable_to_non_nullable
                  as int,
        rows: null == rows
            ? _self.rows
            : rows // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [SizeRequest].
extension SizeRequestPatterns on SizeRequest {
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
    TResult Function(_SizeRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SizeRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_SizeRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _SizeRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_SizeRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _SizeRequest() when $default != null:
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
    TResult Function(int cols, int rows)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SizeRequest() when $default != null:
        return $default(_that.cols, _that.rows);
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
  TResult when<TResult extends Object?>(TResult Function(int cols, int rows) $default) {
    final _that = this;
    switch (_that) {
      case _SizeRequest():
        return $default(_that.cols, _that.rows);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(int cols, int rows)? $default) {
    final _that = this;
    switch (_that) {
      case _SizeRequest() when $default != null:
        return $default(_that.cols, _that.rows);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _SizeRequest implements SizeRequest {
  const _SizeRequest({required this.cols, required this.rows});
  factory _SizeRequest.fromJson(Map<String, dynamic> json) => _$SizeRequestFromJson(json);

  @override
  final int cols;
  @override
  final int rows;

  /// Create a copy of SizeRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$SizeRequestCopyWith<_SizeRequest> get copyWith => __$SizeRequestCopyWithImpl<_SizeRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$SizeRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _SizeRequest &&
            (identical(other.cols, cols) || other.cols == cols) &&
            (identical(other.rows, rows) || other.rows == rows));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, cols, rows);
  }

  @override
  String toString() {
    return 'SizeRequest(cols: $cols, rows: $rows)';
  }
}

/// @nodoc
abstract mixin class _$SizeRequestCopyWith<$Res> implements $SizeRequestCopyWith<$Res> {
  factory _$SizeRequestCopyWith(_SizeRequest value, $Res Function(_SizeRequest) _then) = __$SizeRequestCopyWithImpl;
  @override
  @useResult
  $Res call({int cols, int rows});
}

/// @nodoc
class __$SizeRequestCopyWithImpl<$Res> implements _$SizeRequestCopyWith<$Res> {
  __$SizeRequestCopyWithImpl(this._self, this._then);

  final _SizeRequest _self;
  final $Res Function(_SizeRequest) _then;

  /// Create a copy of SizeRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? cols = null, Object? rows = null}) {
    return _then(
      _SizeRequest(
        cols: null == cols
            ? _self.cols
            : cols // ignore: cast_nullable_to_non_nullable
                  as int,
        rows: null == rows
            ? _self.rows
            : rows // ignore: cast_nullable_to_non_nullable
                  as int,
      ),
    );
  }
}

/// @nodoc
mixin _$CommandAck {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get ok;
  String? get goalId;

  /// Create a copy of CommandAck
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $CommandAckCopyWith<CommandAck> get copyWith => _$CommandAckCopyWithImpl<CommandAck>(this as CommandAck, _$identity);

  /// Serializes this CommandAck to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as CommandAck;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is CommandAck &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.ok, _this.ok) || other.ok == _this.ok) &&
            (identical(other.goalId, _this.goalId) || other.goalId == _this.goalId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as CommandAck;
    return Object.hash(runtimeType, _this.serverTime, _this.seq, _this.ok, _this.goalId);
  }

  @override
  String toString() {
    final _this = this as CommandAck;
    return 'CommandAck(serverTime: ${_this.serverTime}, seq: ${_this.seq}, ok: ${_this.ok}, goalId: ${_this.goalId})';
  }
}

/// @nodoc
abstract mixin class $CommandAckCopyWith<$Res> {
  factory $CommandAckCopyWith(CommandAck value, $Res Function(CommandAck) _then) = _$CommandAckCopyWithImpl;
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, String? goalId});
}

/// @nodoc
class _$CommandAckCopyWithImpl<$Res> implements $CommandAckCopyWith<$Res> {
  _$CommandAckCopyWithImpl(this._self, this._then);

  final CommandAck _self;
  final $Res Function(CommandAck) _then;

  /// Create a copy of CommandAck
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? serverTime = null, Object? seq = null, Object? ok = null, Object? goalId = freezed}) {
    return _then(
      CommandAck(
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
        goalId: freezed == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [CommandAck].
extension CommandAckPatterns on CommandAck {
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
    TResult Function(_CommandAck value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CommandAck() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_CommandAck value) $default) {
    final _that = this;
    switch (_that) {
      case _CommandAck():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_CommandAck value)? $default) {
    final _that = this;
    switch (_that) {
      case _CommandAck() when $default != null:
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
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, String? goalId)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CommandAck() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.goalId);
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
    TResult Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, String? goalId)
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CommandAck():
        return $default(_that.serverTime, _that.seq, _that.ok, _that.goalId);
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
    TResult? Function(@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, String? goalId)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CommandAck() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.goalId);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _CommandAck implements CommandAck {
  const _CommandAck({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.ok,
    this.goalId,
  });
  factory _CommandAck.fromJson(Map<String, dynamic> json) => _$CommandAckFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool ok;
  @override
  final String? goalId;

  /// Create a copy of CommandAck
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$CommandAckCopyWith<_CommandAck> get copyWith => __$CommandAckCopyWithImpl<_CommandAck>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$CommandAckToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _CommandAck &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.ok, ok) || other.ok == ok) &&
            (identical(other.goalId, goalId) || other.goalId == goalId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, ok, goalId);
  }

  @override
  String toString() {
    return 'CommandAck(serverTime: $serverTime, seq: $seq, ok: $ok, goalId: $goalId)';
  }
}

/// @nodoc
abstract mixin class _$CommandAckCopyWith<$Res> implements $CommandAckCopyWith<$Res> {
  factory _$CommandAckCopyWith(_CommandAck value, $Res Function(_CommandAck) _then) = __$CommandAckCopyWithImpl;
  @override
  @useResult
  $Res call({@TimestampConverter() DateTime serverTime, @SeqConverter() Seq seq, bool ok, String? goalId});
}

/// @nodoc
class __$CommandAckCopyWithImpl<$Res> implements _$CommandAckCopyWith<$Res> {
  __$CommandAckCopyWithImpl(this._self, this._then);

  final _CommandAck _self;
  final $Res Function(_CommandAck) _then;

  /// Create a copy of CommandAck
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? serverTime = null, Object? seq = null, Object? ok = null, Object? goalId = freezed}) {
    return _then(
      _CommandAck(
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
        goalId: freezed == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$VoiceResult {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get ok;
  @JsonKey(unknownEnumValue: VoiceState.unknown)
  VoiceState get state;
  String? get message;

  /// Create a copy of VoiceResult
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $VoiceResultCopyWith<VoiceResult> get copyWith =>
      _$VoiceResultCopyWithImpl<VoiceResult>(this as VoiceResult, _$identity);

  /// Serializes this VoiceResult to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as VoiceResult;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is VoiceResult &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.ok, _this.ok) || other.ok == _this.ok) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.message, _this.message) || other.message == _this.message));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as VoiceResult;
    return Object.hash(runtimeType, _this.serverTime, _this.seq, _this.ok, _this.state, _this.message);
  }

  @override
  String toString() {
    final _this = this as VoiceResult;
    return 'VoiceResult(serverTime: ${_this.serverTime}, seq: ${_this.seq}, ok: ${_this.ok}, state: ${_this.state}, message: ${_this.message})';
  }
}

/// @nodoc
abstract mixin class $VoiceResultCopyWith<$Res> {
  factory $VoiceResultCopyWith(VoiceResult value, $Res Function(VoiceResult) _then) = _$VoiceResultCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    @JsonKey(unknownEnumValue: VoiceState.unknown) VoiceState state,
    String? message,
  });
}

/// @nodoc
class _$VoiceResultCopyWithImpl<$Res> implements $VoiceResultCopyWith<$Res> {
  _$VoiceResultCopyWithImpl(this._self, this._then);

  final VoiceResult _self;
  final $Res Function(VoiceResult) _then;

  /// Create a copy of VoiceResult
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? state = null,
    Object? message = freezed,
  }) {
    return _then(
      VoiceResult(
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
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as VoiceState,
        message: freezed == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [VoiceResult].
extension VoiceResultPatterns on VoiceResult {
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
    TResult Function(_VoiceResult value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _VoiceResult() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_VoiceResult value) $default) {
    final _that = this;
    switch (_that) {
      case _VoiceResult():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_VoiceResult value)? $default) {
    final _that = this;
    switch (_that) {
      case _VoiceResult() when $default != null:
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
      @JsonKey(unknownEnumValue: VoiceState.unknown) VoiceState state,
      String? message,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _VoiceResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.state, _that.message);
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
      @JsonKey(unknownEnumValue: VoiceState.unknown) VoiceState state,
      String? message,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _VoiceResult():
        return $default(_that.serverTime, _that.seq, _that.ok, _that.state, _that.message);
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
      @JsonKey(unknownEnumValue: VoiceState.unknown) VoiceState state,
      String? message,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _VoiceResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.state, _that.message);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _VoiceResult implements VoiceResult {
  const _VoiceResult({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.ok,
    @JsonKey(unknownEnumValue: VoiceState.unknown) required this.state,
    this.message,
  });
  factory _VoiceResult.fromJson(Map<String, dynamic> json) => _$VoiceResultFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool ok;
  @override
  @JsonKey(unknownEnumValue: VoiceState.unknown)
  final VoiceState state;
  @override
  final String? message;

  /// Create a copy of VoiceResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$VoiceResultCopyWith<_VoiceResult> get copyWith => __$VoiceResultCopyWithImpl<_VoiceResult>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$VoiceResultToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _VoiceResult &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.ok, ok) || other.ok == ok) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.message, message) || other.message == message));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, ok, state, message);
  }

  @override
  String toString() {
    return 'VoiceResult(serverTime: $serverTime, seq: $seq, ok: $ok, state: $state, message: $message)';
  }
}

/// @nodoc
abstract mixin class _$VoiceResultCopyWith<$Res> implements $VoiceResultCopyWith<$Res> {
  factory _$VoiceResultCopyWith(_VoiceResult value, $Res Function(_VoiceResult) _then) = __$VoiceResultCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    @JsonKey(unknownEnumValue: VoiceState.unknown) VoiceState state,
    String? message,
  });
}

/// @nodoc
class __$VoiceResultCopyWithImpl<$Res> implements _$VoiceResultCopyWith<$Res> {
  __$VoiceResultCopyWithImpl(this._self, this._then);

  final _VoiceResult _self;
  final $Res Function(_VoiceResult) _then;

  /// Create a copy of VoiceResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? state = null,
    Object? message = freezed,
  }) {
    return _then(
      _VoiceResult(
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
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as VoiceState,
        message: freezed == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$CreateAgentRequest {
  String get kind;
  @JsonKey(includeIfNull: false)
  String? get cwd;
  @JsonKey(includeIfNull: false)
  String? get title;
  @JsonKey(includeIfNull: false)
  String? get worktreeChoice;
  @JsonKey(includeIfNull: false)
  String? get resume;
  @JsonKey(includeIfNull: false)
  NewFolderRequest? get newFolder;

  /// Create a copy of CreateAgentRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $CreateAgentRequestCopyWith<CreateAgentRequest> get copyWith =>
      _$CreateAgentRequestCopyWithImpl<CreateAgentRequest>(this as CreateAgentRequest, _$identity);

  /// Serializes this CreateAgentRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as CreateAgentRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is CreateAgentRequest &&
            (identical(other.kind, _this.kind) || other.kind == _this.kind) &&
            (identical(other.cwd, _this.cwd) || other.cwd == _this.cwd) &&
            (identical(other.title, _this.title) || other.title == _this.title) &&
            (identical(other.worktreeChoice, _this.worktreeChoice) || other.worktreeChoice == _this.worktreeChoice) &&
            (identical(other.resume, _this.resume) || other.resume == _this.resume) &&
            (identical(other.newFolder, _this.newFolder) || other.newFolder == _this.newFolder));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as CreateAgentRequest;
    return Object.hash(
      runtimeType,
      _this.kind,
      _this.cwd,
      _this.title,
      _this.worktreeChoice,
      _this.resume,
      _this.newFolder,
    );
  }

  @override
  String toString() {
    final _this = this as CreateAgentRequest;
    return 'CreateAgentRequest(kind: ${_this.kind}, cwd: ${_this.cwd}, title: ${_this.title}, worktreeChoice: ${_this.worktreeChoice}, resume: ${_this.resume}, newFolder: ${_this.newFolder})';
  }
}

/// @nodoc
abstract mixin class $CreateAgentRequestCopyWith<$Res> {
  factory $CreateAgentRequestCopyWith(CreateAgentRequest value, $Res Function(CreateAgentRequest) _then) =
      _$CreateAgentRequestCopyWithImpl;
  @useResult
  $Res call({
    String kind,
    @JsonKey(includeIfNull: false) String? cwd,
    @JsonKey(includeIfNull: false) String? title,
    @JsonKey(includeIfNull: false) String? worktreeChoice,
    @JsonKey(includeIfNull: false) String? resume,
    @JsonKey(includeIfNull: false) NewFolderRequest? newFolder,
  });

  $NewFolderRequestCopyWith<$Res>? get newFolder;
}

/// @nodoc
class _$CreateAgentRequestCopyWithImpl<$Res> implements $CreateAgentRequestCopyWith<$Res> {
  _$CreateAgentRequestCopyWithImpl(this._self, this._then);

  final CreateAgentRequest _self;
  final $Res Function(CreateAgentRequest) _then;

  /// Create a copy of CreateAgentRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? kind = null,
    Object? cwd = freezed,
    Object? title = freezed,
    Object? worktreeChoice = freezed,
    Object? resume = freezed,
    Object? newFolder = freezed,
  }) {
    return _then(
      CreateAgentRequest(
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as String,
        cwd: freezed == cwd
            ? _self.cwd
            : cwd // ignore: cast_nullable_to_non_nullable
                  as String?,
        title: freezed == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String?,
        worktreeChoice: freezed == worktreeChoice
            ? _self.worktreeChoice
            : worktreeChoice // ignore: cast_nullable_to_non_nullable
                  as String?,
        resume: freezed == resume
            ? _self.resume
            : resume // ignore: cast_nullable_to_non_nullable
                  as String?,
        newFolder: freezed == newFolder
            ? _self.newFolder
            : newFolder // ignore: cast_nullable_to_non_nullable
                  as NewFolderRequest?,
      ),
    );
  }

  /// Create a copy of CreateAgentRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $NewFolderRequestCopyWith<$Res>? get newFolder {
    if (_self.newFolder == null) {
      return null;
    }

    return $NewFolderRequestCopyWith<$Res>(_self.newFolder!, (value) {
      return _then(_self.copyWith(newFolder: value));
    });
  }
}

/// Adds pattern-matching-related methods to [CreateAgentRequest].
extension CreateAgentRequestPatterns on CreateAgentRequest {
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
    TResult Function(_CreateAgentRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CreateAgentRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_CreateAgentRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _CreateAgentRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_CreateAgentRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _CreateAgentRequest() when $default != null:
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
      String kind,
      @JsonKey(includeIfNull: false) String? cwd,
      @JsonKey(includeIfNull: false) String? title,
      @JsonKey(includeIfNull: false) String? worktreeChoice,
      @JsonKey(includeIfNull: false) String? resume,
      @JsonKey(includeIfNull: false) NewFolderRequest? newFolder,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CreateAgentRequest() when $default != null:
        return $default(_that.kind, _that.cwd, _that.title, _that.worktreeChoice, _that.resume, _that.newFolder);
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
      String kind,
      @JsonKey(includeIfNull: false) String? cwd,
      @JsonKey(includeIfNull: false) String? title,
      @JsonKey(includeIfNull: false) String? worktreeChoice,
      @JsonKey(includeIfNull: false) String? resume,
      @JsonKey(includeIfNull: false) NewFolderRequest? newFolder,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CreateAgentRequest():
        return $default(_that.kind, _that.cwd, _that.title, _that.worktreeChoice, _that.resume, _that.newFolder);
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
      String kind,
      @JsonKey(includeIfNull: false) String? cwd,
      @JsonKey(includeIfNull: false) String? title,
      @JsonKey(includeIfNull: false) String? worktreeChoice,
      @JsonKey(includeIfNull: false) String? resume,
      @JsonKey(includeIfNull: false) NewFolderRequest? newFolder,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CreateAgentRequest() when $default != null:
        return $default(_that.kind, _that.cwd, _that.title, _that.worktreeChoice, _that.resume, _that.newFolder);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _CreateAgentRequest implements CreateAgentRequest {
  const _CreateAgentRequest({
    required this.kind,
    @JsonKey(includeIfNull: false) this.cwd,
    @JsonKey(includeIfNull: false) this.title,
    @JsonKey(includeIfNull: false) this.worktreeChoice,
    @JsonKey(includeIfNull: false) this.resume,
    @JsonKey(includeIfNull: false) this.newFolder,
  }) : assert(newFolder == null || (cwd != null && worktreeChoice == null), 'a new folder needs cwd and no worktree');
  factory _CreateAgentRequest.fromJson(Map<String, dynamic> json) => _$CreateAgentRequestFromJson(json);

  @override
  final String kind;
  @override
  @JsonKey(includeIfNull: false)
  final String? cwd;
  @override
  @JsonKey(includeIfNull: false)
  final String? title;
  @override
  @JsonKey(includeIfNull: false)
  final String? worktreeChoice;
  @override
  @JsonKey(includeIfNull: false)
  final String? resume;
  @override
  @JsonKey(includeIfNull: false)
  final NewFolderRequest? newFolder;

  /// Create a copy of CreateAgentRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$CreateAgentRequestCopyWith<_CreateAgentRequest> get copyWith =>
      __$CreateAgentRequestCopyWithImpl<_CreateAgentRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$CreateAgentRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _CreateAgentRequest &&
            (identical(other.kind, kind) || other.kind == kind) &&
            (identical(other.cwd, cwd) || other.cwd == cwd) &&
            (identical(other.title, title) || other.title == title) &&
            (identical(other.worktreeChoice, worktreeChoice) || other.worktreeChoice == worktreeChoice) &&
            (identical(other.resume, resume) || other.resume == resume) &&
            (identical(other.newFolder, newFolder) || other.newFolder == newFolder));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, kind, cwd, title, worktreeChoice, resume, newFolder);
  }

  @override
  String toString() {
    return 'CreateAgentRequest(kind: $kind, cwd: $cwd, title: $title, worktreeChoice: $worktreeChoice, resume: $resume, newFolder: $newFolder)';
  }
}

/// @nodoc
abstract mixin class _$CreateAgentRequestCopyWith<$Res> implements $CreateAgentRequestCopyWith<$Res> {
  factory _$CreateAgentRequestCopyWith(_CreateAgentRequest value, $Res Function(_CreateAgentRequest) _then) =
      __$CreateAgentRequestCopyWithImpl;
  @override
  @useResult
  $Res call({
    String kind,
    @JsonKey(includeIfNull: false) String? cwd,
    @JsonKey(includeIfNull: false) String? title,
    @JsonKey(includeIfNull: false) String? worktreeChoice,
    @JsonKey(includeIfNull: false) String? resume,
    @JsonKey(includeIfNull: false) NewFolderRequest? newFolder,
  });

  @override
  $NewFolderRequestCopyWith<$Res>? get newFolder;
}

/// @nodoc
class __$CreateAgentRequestCopyWithImpl<$Res> implements _$CreateAgentRequestCopyWith<$Res> {
  __$CreateAgentRequestCopyWithImpl(this._self, this._then);

  final _CreateAgentRequest _self;
  final $Res Function(_CreateAgentRequest) _then;

  /// Create a copy of CreateAgentRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? kind = null,
    Object? cwd = freezed,
    Object? title = freezed,
    Object? worktreeChoice = freezed,
    Object? resume = freezed,
    Object? newFolder = freezed,
  }) {
    return _then(
      _CreateAgentRequest(
        kind: null == kind
            ? _self.kind
            : kind // ignore: cast_nullable_to_non_nullable
                  as String,
        cwd: freezed == cwd
            ? _self.cwd
            : cwd // ignore: cast_nullable_to_non_nullable
                  as String?,
        title: freezed == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String?,
        worktreeChoice: freezed == worktreeChoice
            ? _self.worktreeChoice
            : worktreeChoice // ignore: cast_nullable_to_non_nullable
                  as String?,
        resume: freezed == resume
            ? _self.resume
            : resume // ignore: cast_nullable_to_non_nullable
                  as String?,
        newFolder: freezed == newFolder
            ? _self.newFolder
            : newFolder // ignore: cast_nullable_to_non_nullable
                  as NewFolderRequest?,
      ),
    );
  }

  /// Create a copy of CreateAgentRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $NewFolderRequestCopyWith<$Res>? get newFolder {
    if (_self.newFolder == null) {
      return null;
    }

    return $NewFolderRequestCopyWith<$Res>(_self.newFolder!, (value) {
      return _then(_self.copyWith(newFolder: value));
    });
  }
}

/// @nodoc
mixin _$NewFolderRequest {
  bool get gitInit;

  /// Create a copy of NewFolderRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $NewFolderRequestCopyWith<NewFolderRequest> get copyWith =>
      _$NewFolderRequestCopyWithImpl<NewFolderRequest>(this as NewFolderRequest, _$identity);

  /// Serializes this NewFolderRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as NewFolderRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is NewFolderRequest &&
            (identical(other.gitInit, _this.gitInit) || other.gitInit == _this.gitInit));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as NewFolderRequest;
    return Object.hash(runtimeType, _this.gitInit);
  }

  @override
  String toString() {
    final _this = this as NewFolderRequest;
    return 'NewFolderRequest(gitInit: ${_this.gitInit})';
  }
}

/// @nodoc
abstract mixin class $NewFolderRequestCopyWith<$Res> {
  factory $NewFolderRequestCopyWith(NewFolderRequest value, $Res Function(NewFolderRequest) _then) =
      _$NewFolderRequestCopyWithImpl;
  @useResult
  $Res call({bool gitInit});
}

/// @nodoc
class _$NewFolderRequestCopyWithImpl<$Res> implements $NewFolderRequestCopyWith<$Res> {
  _$NewFolderRequestCopyWithImpl(this._self, this._then);

  final NewFolderRequest _self;
  final $Res Function(NewFolderRequest) _then;

  /// Create a copy of NewFolderRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? gitInit = null}) {
    return _then(
      NewFolderRequest(
        gitInit: null == gitInit
            ? _self.gitInit
            : gitInit // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [NewFolderRequest].
extension NewFolderRequestPatterns on NewFolderRequest {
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
    TResult Function(_NewFolderRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _NewFolderRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_NewFolderRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _NewFolderRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_NewFolderRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _NewFolderRequest() when $default != null:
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
  TResult maybeWhen<TResult extends Object?>(TResult Function(bool gitInit)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _NewFolderRequest() when $default != null:
        return $default(_that.gitInit);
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
  TResult when<TResult extends Object?>(TResult Function(bool gitInit) $default) {
    final _that = this;
    switch (_that) {
      case _NewFolderRequest():
        return $default(_that.gitInit);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(bool gitInit)? $default) {
    final _that = this;
    switch (_that) {
      case _NewFolderRequest() when $default != null:
        return $default(_that.gitInit);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _NewFolderRequest implements NewFolderRequest {
  const _NewFolderRequest({required this.gitInit});
  factory _NewFolderRequest.fromJson(Map<String, dynamic> json) => _$NewFolderRequestFromJson(json);

  @override
  final bool gitInit;

  /// Create a copy of NewFolderRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$NewFolderRequestCopyWith<_NewFolderRequest> get copyWith =>
      __$NewFolderRequestCopyWithImpl<_NewFolderRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$NewFolderRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _NewFolderRequest &&
            (identical(other.gitInit, gitInit) || other.gitInit == gitInit));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, gitInit);
  }

  @override
  String toString() {
    return 'NewFolderRequest(gitInit: $gitInit)';
  }
}

/// @nodoc
abstract mixin class _$NewFolderRequestCopyWith<$Res> implements $NewFolderRequestCopyWith<$Res> {
  factory _$NewFolderRequestCopyWith(_NewFolderRequest value, $Res Function(_NewFolderRequest) _then) =
      __$NewFolderRequestCopyWithImpl;
  @override
  @useResult
  $Res call({bool gitInit});
}

/// @nodoc
class __$NewFolderRequestCopyWithImpl<$Res> implements _$NewFolderRequestCopyWith<$Res> {
  __$NewFolderRequestCopyWithImpl(this._self, this._then);

  final _NewFolderRequest _self;
  final $Res Function(_NewFolderRequest) _then;

  /// Create a copy of NewFolderRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? gitInit = null}) {
    return _then(
      _NewFolderRequest(
        gitInit: null == gitInit
            ? _self.gitInit
            : gitInit // ignore: cast_nullable_to_non_nullable
                  as bool,
      ),
    );
  }
}

/// @nodoc
mixin _$CreateAgentResult {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get ok;
  String get agentId;
  String? get goalId;

  /// Create a copy of CreateAgentResult
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $CreateAgentResultCopyWith<CreateAgentResult> get copyWith =>
      _$CreateAgentResultCopyWithImpl<CreateAgentResult>(this as CreateAgentResult, _$identity);

  /// Serializes this CreateAgentResult to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as CreateAgentResult;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is CreateAgentResult &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.ok, _this.ok) || other.ok == _this.ok) &&
            (identical(other.agentId, _this.agentId) || other.agentId == _this.agentId) &&
            (identical(other.goalId, _this.goalId) || other.goalId == _this.goalId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as CreateAgentResult;
    return Object.hash(runtimeType, _this.serverTime, _this.seq, _this.ok, _this.agentId, _this.goalId);
  }

  @override
  String toString() {
    final _this = this as CreateAgentResult;
    return 'CreateAgentResult(serverTime: ${_this.serverTime}, seq: ${_this.seq}, ok: ${_this.ok}, agentId: ${_this.agentId}, goalId: ${_this.goalId})';
  }
}

/// @nodoc
abstract mixin class $CreateAgentResultCopyWith<$Res> {
  factory $CreateAgentResultCopyWith(CreateAgentResult value, $Res Function(CreateAgentResult) _then) =
      _$CreateAgentResultCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    String agentId,
    String? goalId,
  });
}

/// @nodoc
class _$CreateAgentResultCopyWithImpl<$Res> implements $CreateAgentResultCopyWith<$Res> {
  _$CreateAgentResultCopyWithImpl(this._self, this._then);

  final CreateAgentResult _self;
  final $Res Function(CreateAgentResult) _then;

  /// Create a copy of CreateAgentResult
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? agentId = null,
    Object? goalId = freezed,
  }) {
    return _then(
      CreateAgentResult(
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
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        goalId: freezed == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [CreateAgentResult].
extension CreateAgentResultPatterns on CreateAgentResult {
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
    TResult Function(_CreateAgentResult value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CreateAgentResult() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_CreateAgentResult value) $default) {
    final _that = this;
    switch (_that) {
      case _CreateAgentResult():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_CreateAgentResult value)? $default) {
    final _that = this;
    switch (_that) {
      case _CreateAgentResult() when $default != null:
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
      String agentId,
      String? goalId,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CreateAgentResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.agentId, _that.goalId);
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
      String agentId,
      String? goalId,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CreateAgentResult():
        return $default(_that.serverTime, _that.seq, _that.ok, _that.agentId, _that.goalId);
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
      String agentId,
      String? goalId,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CreateAgentResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.agentId, _that.goalId);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _CreateAgentResult implements CreateAgentResult {
  const _CreateAgentResult({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.ok,
    required this.agentId,
    this.goalId,
  });
  factory _CreateAgentResult.fromJson(Map<String, dynamic> json) => _$CreateAgentResultFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool ok;
  @override
  final String agentId;
  @override
  final String? goalId;

  /// Create a copy of CreateAgentResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$CreateAgentResultCopyWith<_CreateAgentResult> get copyWith =>
      __$CreateAgentResultCopyWithImpl<_CreateAgentResult>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$CreateAgentResultToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _CreateAgentResult &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.ok, ok) || other.ok == ok) &&
            (identical(other.agentId, agentId) || other.agentId == agentId) &&
            (identical(other.goalId, goalId) || other.goalId == goalId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, ok, agentId, goalId);
  }

  @override
  String toString() {
    return 'CreateAgentResult(serverTime: $serverTime, seq: $seq, ok: $ok, agentId: $agentId, goalId: $goalId)';
  }
}

/// @nodoc
abstract mixin class _$CreateAgentResultCopyWith<$Res> implements $CreateAgentResultCopyWith<$Res> {
  factory _$CreateAgentResultCopyWith(_CreateAgentResult value, $Res Function(_CreateAgentResult) _then) =
      __$CreateAgentResultCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    String agentId,
    String? goalId,
  });
}

/// @nodoc
class __$CreateAgentResultCopyWithImpl<$Res> implements _$CreateAgentResultCopyWith<$Res> {
  __$CreateAgentResultCopyWithImpl(this._self, this._then);

  final _CreateAgentResult _self;
  final $Res Function(_CreateAgentResult) _then;

  /// Create a copy of CreateAgentResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? agentId = null,
    Object? goalId = freezed,
  }) {
    return _then(
      _CreateAgentResult(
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
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        goalId: freezed == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$CloseAgentRequest {
  @JsonKey(includeIfNull: false)
  bool? get dropPin;
  @JsonKey(includeIfNull: false)
  bool? get park;

  /// Create a copy of CloseAgentRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $CloseAgentRequestCopyWith<CloseAgentRequest> get copyWith =>
      _$CloseAgentRequestCopyWithImpl<CloseAgentRequest>(this as CloseAgentRequest, _$identity);

  /// Serializes this CloseAgentRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as CloseAgentRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is CloseAgentRequest &&
            (identical(other.dropPin, _this.dropPin) || other.dropPin == _this.dropPin) &&
            (identical(other.park, _this.park) || other.park == _this.park));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as CloseAgentRequest;
    return Object.hash(runtimeType, _this.dropPin, _this.park);
  }

  @override
  String toString() {
    final _this = this as CloseAgentRequest;
    return 'CloseAgentRequest(dropPin: ${_this.dropPin}, park: ${_this.park})';
  }
}

/// @nodoc
abstract mixin class $CloseAgentRequestCopyWith<$Res> {
  factory $CloseAgentRequestCopyWith(CloseAgentRequest value, $Res Function(CloseAgentRequest) _then) =
      _$CloseAgentRequestCopyWithImpl;
  @useResult
  $Res call({@JsonKey(includeIfNull: false) bool? dropPin, @JsonKey(includeIfNull: false) bool? park});
}

/// @nodoc
class _$CloseAgentRequestCopyWithImpl<$Res> implements $CloseAgentRequestCopyWith<$Res> {
  _$CloseAgentRequestCopyWithImpl(this._self, this._then);

  final CloseAgentRequest _self;
  final $Res Function(CloseAgentRequest) _then;

  /// Create a copy of CloseAgentRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? dropPin = freezed, Object? park = freezed}) {
    return _then(
      CloseAgentRequest(
        dropPin: freezed == dropPin
            ? _self.dropPin
            : dropPin // ignore: cast_nullable_to_non_nullable
                  as bool?,
        park: freezed == park
            ? _self.park
            : park // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [CloseAgentRequest].
extension CloseAgentRequestPatterns on CloseAgentRequest {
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
    TResult Function(_CloseAgentRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CloseAgentRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_CloseAgentRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _CloseAgentRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_CloseAgentRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _CloseAgentRequest() when $default != null:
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
    TResult Function(@JsonKey(includeIfNull: false) bool? dropPin, @JsonKey(includeIfNull: false) bool? park)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _CloseAgentRequest() when $default != null:
        return $default(_that.dropPin, _that.park);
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
    TResult Function(@JsonKey(includeIfNull: false) bool? dropPin, @JsonKey(includeIfNull: false) bool? park) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CloseAgentRequest():
        return $default(_that.dropPin, _that.park);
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
    TResult? Function(@JsonKey(includeIfNull: false) bool? dropPin, @JsonKey(includeIfNull: false) bool? park)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _CloseAgentRequest() when $default != null:
        return $default(_that.dropPin, _that.park);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _CloseAgentRequest implements CloseAgentRequest {
  const _CloseAgentRequest({@JsonKey(includeIfNull: false) this.dropPin, @JsonKey(includeIfNull: false) this.park})
    : assert(dropPin == null || park == null, 'park and drop_pin say opposite things');
  factory _CloseAgentRequest.fromJson(Map<String, dynamic> json) => _$CloseAgentRequestFromJson(json);

  @override
  @JsonKey(includeIfNull: false)
  final bool? dropPin;
  @override
  @JsonKey(includeIfNull: false)
  final bool? park;

  /// Create a copy of CloseAgentRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$CloseAgentRequestCopyWith<_CloseAgentRequest> get copyWith =>
      __$CloseAgentRequestCopyWithImpl<_CloseAgentRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$CloseAgentRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _CloseAgentRequest &&
            (identical(other.dropPin, dropPin) || other.dropPin == dropPin) &&
            (identical(other.park, park) || other.park == park));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, dropPin, park);
  }

  @override
  String toString() {
    return 'CloseAgentRequest(dropPin: $dropPin, park: $park)';
  }
}

/// @nodoc
abstract mixin class _$CloseAgentRequestCopyWith<$Res> implements $CloseAgentRequestCopyWith<$Res> {
  factory _$CloseAgentRequestCopyWith(_CloseAgentRequest value, $Res Function(_CloseAgentRequest) _then) =
      __$CloseAgentRequestCopyWithImpl;
  @override
  @useResult
  $Res call({@JsonKey(includeIfNull: false) bool? dropPin, @JsonKey(includeIfNull: false) bool? park});
}

/// @nodoc
class __$CloseAgentRequestCopyWithImpl<$Res> implements _$CloseAgentRequestCopyWith<$Res> {
  __$CloseAgentRequestCopyWithImpl(this._self, this._then);

  final _CloseAgentRequest _self;
  final $Res Function(_CloseAgentRequest) _then;

  /// Create a copy of CloseAgentRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? dropPin = freezed, Object? park = freezed}) {
    return _then(
      _CloseAgentRequest(
        dropPin: freezed == dropPin
            ? _self.dropPin
            : dropPin // ignore: cast_nullable_to_non_nullable
                  as bool?,
        park: freezed == park
            ? _self.park
            : park // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// @nodoc
mixin _$RenameAgentRequest {
  String get title;

  /// Create a copy of RenameAgentRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $RenameAgentRequestCopyWith<RenameAgentRequest> get copyWith =>
      _$RenameAgentRequestCopyWithImpl<RenameAgentRequest>(this as RenameAgentRequest, _$identity);

  /// Serializes this RenameAgentRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as RenameAgentRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is RenameAgentRequest &&
            (identical(other.title, _this.title) || other.title == _this.title));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as RenameAgentRequest;
    return Object.hash(runtimeType, _this.title);
  }

  @override
  String toString() {
    final _this = this as RenameAgentRequest;
    return 'RenameAgentRequest(title: ${_this.title})';
  }
}

/// @nodoc
abstract mixin class $RenameAgentRequestCopyWith<$Res> {
  factory $RenameAgentRequestCopyWith(RenameAgentRequest value, $Res Function(RenameAgentRequest) _then) =
      _$RenameAgentRequestCopyWithImpl;
  @useResult
  $Res call({String title});
}

/// @nodoc
class _$RenameAgentRequestCopyWithImpl<$Res> implements $RenameAgentRequestCopyWith<$Res> {
  _$RenameAgentRequestCopyWithImpl(this._self, this._then);

  final RenameAgentRequest _self;
  final $Res Function(RenameAgentRequest) _then;

  /// Create a copy of RenameAgentRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? title = null}) {
    return _then(
      RenameAgentRequest(
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [RenameAgentRequest].
extension RenameAgentRequestPatterns on RenameAgentRequest {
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
    TResult Function(_RenameAgentRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _RenameAgentRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_RenameAgentRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _RenameAgentRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_RenameAgentRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _RenameAgentRequest() when $default != null:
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
  TResult maybeWhen<TResult extends Object?>(TResult Function(String title)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _RenameAgentRequest() when $default != null:
        return $default(_that.title);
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
  TResult when<TResult extends Object?>(TResult Function(String title) $default) {
    final _that = this;
    switch (_that) {
      case _RenameAgentRequest():
        return $default(_that.title);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(String title)? $default) {
    final _that = this;
    switch (_that) {
      case _RenameAgentRequest() when $default != null:
        return $default(_that.title);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _RenameAgentRequest implements RenameAgentRequest {
  const _RenameAgentRequest({required this.title});
  factory _RenameAgentRequest.fromJson(Map<String, dynamic> json) => _$RenameAgentRequestFromJson(json);

  @override
  final String title;

  /// Create a copy of RenameAgentRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$RenameAgentRequestCopyWith<_RenameAgentRequest> get copyWith =>
      __$RenameAgentRequestCopyWithImpl<_RenameAgentRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$RenameAgentRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _RenameAgentRequest &&
            (identical(other.title, title) || other.title == title));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, title);
  }

  @override
  String toString() {
    return 'RenameAgentRequest(title: $title)';
  }
}

/// @nodoc
abstract mixin class _$RenameAgentRequestCopyWith<$Res> implements $RenameAgentRequestCopyWith<$Res> {
  factory _$RenameAgentRequestCopyWith(_RenameAgentRequest value, $Res Function(_RenameAgentRequest) _then) =
      __$RenameAgentRequestCopyWithImpl;
  @override
  @useResult
  $Res call({String title});
}

/// @nodoc
class __$RenameAgentRequestCopyWithImpl<$Res> implements _$RenameAgentRequestCopyWith<$Res> {
  __$RenameAgentRequestCopyWithImpl(this._self, this._then);

  final _RenameAgentRequest _self;
  final $Res Function(_RenameAgentRequest) _then;

  /// Create a copy of RenameAgentRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? title = null}) {
    return _then(
      _RenameAgentRequest(
        title: null == title
            ? _self.title
            : title // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
mixin _$RespondDialogRequest {
  String get dialogId;

  /// Create a copy of RespondDialogRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $RespondDialogRequestCopyWith<RespondDialogRequest> get copyWith =>
      _$RespondDialogRequestCopyWithImpl<RespondDialogRequest>(this as RespondDialogRequest, _$identity);

  /// Serializes this RespondDialogRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as RespondDialogRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is RespondDialogRequest &&
            (identical(other.dialogId, _this.dialogId) || other.dialogId == _this.dialogId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as RespondDialogRequest;
    return Object.hash(runtimeType, _this.dialogId);
  }

  @override
  String toString() {
    final _this = this as RespondDialogRequest;
    return 'RespondDialogRequest(dialogId: ${_this.dialogId})';
  }
}

/// @nodoc
abstract mixin class $RespondDialogRequestCopyWith<$Res> {
  factory $RespondDialogRequestCopyWith(RespondDialogRequest value, $Res Function(RespondDialogRequest) _then) =
      _$RespondDialogRequestCopyWithImpl;
  @useResult
  $Res call({String dialogId});
}

/// @nodoc
class _$RespondDialogRequestCopyWithImpl<$Res> implements $RespondDialogRequestCopyWith<$Res> {
  _$RespondDialogRequestCopyWithImpl(this._self, this._then);

  final RespondDialogRequest _self;
  final $Res Function(RespondDialogRequest) _then;

  /// Create a copy of RespondDialogRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? dialogId = null}) {
    return _then(
      RespondDialogRequest(
        dialogId: null == dialogId
            ? _self.dialogId
            : dialogId // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [RespondDialogRequest].
extension RespondDialogRequestPatterns on RespondDialogRequest {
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
    TResult Function(_RespondDialogRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _RespondDialogRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_RespondDialogRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _RespondDialogRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_RespondDialogRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _RespondDialogRequest() when $default != null:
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
  TResult maybeWhen<TResult extends Object?>(TResult Function(String dialogId)? $default, {required TResult orElse()}) {
    final _that = this;
    switch (_that) {
      case _RespondDialogRequest() when $default != null:
        return $default(_that.dialogId);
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
  TResult when<TResult extends Object?>(TResult Function(String dialogId) $default) {
    final _that = this;
    switch (_that) {
      case _RespondDialogRequest():
        return $default(_that.dialogId);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(String dialogId)? $default) {
    final _that = this;
    switch (_that) {
      case _RespondDialogRequest() when $default != null:
        return $default(_that.dialogId);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _RespondDialogRequest implements RespondDialogRequest {
  const _RespondDialogRequest({required this.dialogId});
  factory _RespondDialogRequest.fromJson(Map<String, dynamic> json) => _$RespondDialogRequestFromJson(json);

  @override
  final String dialogId;

  /// Create a copy of RespondDialogRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$RespondDialogRequestCopyWith<_RespondDialogRequest> get copyWith =>
      __$RespondDialogRequestCopyWithImpl<_RespondDialogRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$RespondDialogRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _RespondDialogRequest &&
            (identical(other.dialogId, dialogId) || other.dialogId == dialogId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, dialogId);
  }

  @override
  String toString() {
    return 'RespondDialogRequest(dialogId: $dialogId)';
  }
}

/// @nodoc
abstract mixin class _$RespondDialogRequestCopyWith<$Res> implements $RespondDialogRequestCopyWith<$Res> {
  factory _$RespondDialogRequestCopyWith(_RespondDialogRequest value, $Res Function(_RespondDialogRequest) _then) =
      __$RespondDialogRequestCopyWithImpl;
  @override
  @useResult
  $Res call({String dialogId});
}

/// @nodoc
class __$RespondDialogRequestCopyWithImpl<$Res> implements _$RespondDialogRequestCopyWith<$Res> {
  __$RespondDialogRequestCopyWithImpl(this._self, this._then);

  final _RespondDialogRequest _self;
  final $Res Function(_RespondDialogRequest) _then;

  /// Create a copy of RespondDialogRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? dialogId = null}) {
    return _then(
      _RespondDialogRequest(
        dialogId: null == dialogId
            ? _self.dialogId
            : dialogId // ignore: cast_nullable_to_non_nullable
                  as String,
      ),
    );
  }
}

/// @nodoc
mixin _$WakeParkedRequest {
  @JsonKey(includeIfNull: false)
  String? get worktreeChoice;

  /// Create a copy of WakeParkedRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $WakeParkedRequestCopyWith<WakeParkedRequest> get copyWith =>
      _$WakeParkedRequestCopyWithImpl<WakeParkedRequest>(this as WakeParkedRequest, _$identity);

  /// Serializes this WakeParkedRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as WakeParkedRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is WakeParkedRequest &&
            (identical(other.worktreeChoice, _this.worktreeChoice) || other.worktreeChoice == _this.worktreeChoice));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as WakeParkedRequest;
    return Object.hash(runtimeType, _this.worktreeChoice);
  }

  @override
  String toString() {
    final _this = this as WakeParkedRequest;
    return 'WakeParkedRequest(worktreeChoice: ${_this.worktreeChoice})';
  }
}

/// @nodoc
abstract mixin class $WakeParkedRequestCopyWith<$Res> {
  factory $WakeParkedRequestCopyWith(WakeParkedRequest value, $Res Function(WakeParkedRequest) _then) =
      _$WakeParkedRequestCopyWithImpl;
  @useResult
  $Res call({@JsonKey(includeIfNull: false) String? worktreeChoice});
}

/// @nodoc
class _$WakeParkedRequestCopyWithImpl<$Res> implements $WakeParkedRequestCopyWith<$Res> {
  _$WakeParkedRequestCopyWithImpl(this._self, this._then);

  final WakeParkedRequest _self;
  final $Res Function(WakeParkedRequest) _then;

  /// Create a copy of WakeParkedRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? worktreeChoice = freezed}) {
    return _then(
      WakeParkedRequest(
        worktreeChoice: freezed == worktreeChoice
            ? _self.worktreeChoice
            : worktreeChoice // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [WakeParkedRequest].
extension WakeParkedRequestPatterns on WakeParkedRequest {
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
    TResult Function(_WakeParkedRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _WakeParkedRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_WakeParkedRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _WakeParkedRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_WakeParkedRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _WakeParkedRequest() when $default != null:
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
    TResult Function(@JsonKey(includeIfNull: false) String? worktreeChoice)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _WakeParkedRequest() when $default != null:
        return $default(_that.worktreeChoice);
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
    TResult Function(@JsonKey(includeIfNull: false) String? worktreeChoice) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _WakeParkedRequest():
        return $default(_that.worktreeChoice);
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
    TResult? Function(@JsonKey(includeIfNull: false) String? worktreeChoice)? $default,
  ) {
    final _that = this;
    switch (_that) {
      case _WakeParkedRequest() when $default != null:
        return $default(_that.worktreeChoice);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _WakeParkedRequest implements WakeParkedRequest {
  const _WakeParkedRequest({@JsonKey(includeIfNull: false) this.worktreeChoice});
  factory _WakeParkedRequest.fromJson(Map<String, dynamic> json) => _$WakeParkedRequestFromJson(json);

  @override
  @JsonKey(includeIfNull: false)
  final String? worktreeChoice;

  /// Create a copy of WakeParkedRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$WakeParkedRequestCopyWith<_WakeParkedRequest> get copyWith =>
      __$WakeParkedRequestCopyWithImpl<_WakeParkedRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$WakeParkedRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _WakeParkedRequest &&
            (identical(other.worktreeChoice, worktreeChoice) || other.worktreeChoice == worktreeChoice));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, worktreeChoice);
  }

  @override
  String toString() {
    return 'WakeParkedRequest(worktreeChoice: $worktreeChoice)';
  }
}

/// @nodoc
abstract mixin class _$WakeParkedRequestCopyWith<$Res> implements $WakeParkedRequestCopyWith<$Res> {
  factory _$WakeParkedRequestCopyWith(_WakeParkedRequest value, $Res Function(_WakeParkedRequest) _then) =
      __$WakeParkedRequestCopyWithImpl;
  @override
  @useResult
  $Res call({@JsonKey(includeIfNull: false) String? worktreeChoice});
}

/// @nodoc
class __$WakeParkedRequestCopyWithImpl<$Res> implements _$WakeParkedRequestCopyWith<$Res> {
  __$WakeParkedRequestCopyWithImpl(this._self, this._then);

  final _WakeParkedRequest _self;
  final $Res Function(_WakeParkedRequest) _then;

  /// Create a copy of WakeParkedRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? worktreeChoice = freezed}) {
    return _then(
      _WakeParkedRequest(
        worktreeChoice: freezed == worktreeChoice
            ? _self.worktreeChoice
            : worktreeChoice // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$WakeParkedResult {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get ok;
  String get agentId;
  bool get alreadyLive;
  String? get goalId;

  /// Create a copy of WakeParkedResult
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $WakeParkedResultCopyWith<WakeParkedResult> get copyWith =>
      _$WakeParkedResultCopyWithImpl<WakeParkedResult>(this as WakeParkedResult, _$identity);

  /// Serializes this WakeParkedResult to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as WakeParkedResult;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is WakeParkedResult &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.ok, _this.ok) || other.ok == _this.ok) &&
            (identical(other.agentId, _this.agentId) || other.agentId == _this.agentId) &&
            (identical(other.alreadyLive, _this.alreadyLive) || other.alreadyLive == _this.alreadyLive) &&
            (identical(other.goalId, _this.goalId) || other.goalId == _this.goalId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as WakeParkedResult;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.ok,
      _this.agentId,
      _this.alreadyLive,
      _this.goalId,
    );
  }

  @override
  String toString() {
    final _this = this as WakeParkedResult;
    return 'WakeParkedResult(serverTime: ${_this.serverTime}, seq: ${_this.seq}, ok: ${_this.ok}, agentId: ${_this.agentId}, alreadyLive: ${_this.alreadyLive}, goalId: ${_this.goalId})';
  }
}

/// @nodoc
abstract mixin class $WakeParkedResultCopyWith<$Res> {
  factory $WakeParkedResultCopyWith(WakeParkedResult value, $Res Function(WakeParkedResult) _then) =
      _$WakeParkedResultCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    String agentId,
    bool alreadyLive,
    String? goalId,
  });
}

/// @nodoc
class _$WakeParkedResultCopyWithImpl<$Res> implements $WakeParkedResultCopyWith<$Res> {
  _$WakeParkedResultCopyWithImpl(this._self, this._then);

  final WakeParkedResult _self;
  final $Res Function(WakeParkedResult) _then;

  /// Create a copy of WakeParkedResult
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? agentId = null,
    Object? alreadyLive = null,
    Object? goalId = freezed,
  }) {
    return _then(
      WakeParkedResult(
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
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        alreadyLive: null == alreadyLive
            ? _self.alreadyLive
            : alreadyLive // ignore: cast_nullable_to_non_nullable
                  as bool,
        goalId: freezed == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [WakeParkedResult].
extension WakeParkedResultPatterns on WakeParkedResult {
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
    TResult Function(_WakeParkedResult value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _WakeParkedResult() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_WakeParkedResult value) $default) {
    final _that = this;
    switch (_that) {
      case _WakeParkedResult():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_WakeParkedResult value)? $default) {
    final _that = this;
    switch (_that) {
      case _WakeParkedResult() when $default != null:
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
      String agentId,
      bool alreadyLive,
      String? goalId,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _WakeParkedResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.agentId, _that.alreadyLive, _that.goalId);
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
      String agentId,
      bool alreadyLive,
      String? goalId,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _WakeParkedResult():
        return $default(_that.serverTime, _that.seq, _that.ok, _that.agentId, _that.alreadyLive, _that.goalId);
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
      String agentId,
      bool alreadyLive,
      String? goalId,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _WakeParkedResult() when $default != null:
        return $default(_that.serverTime, _that.seq, _that.ok, _that.agentId, _that.alreadyLive, _that.goalId);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _WakeParkedResult implements WakeParkedResult {
  const _WakeParkedResult({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.ok,
    required this.agentId,
    required this.alreadyLive,
    this.goalId,
  });
  factory _WakeParkedResult.fromJson(Map<String, dynamic> json) => _$WakeParkedResultFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool ok;
  @override
  final String agentId;
  @override
  final bool alreadyLive;
  @override
  final String? goalId;

  /// Create a copy of WakeParkedResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$WakeParkedResultCopyWith<_WakeParkedResult> get copyWith =>
      __$WakeParkedResultCopyWithImpl<_WakeParkedResult>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$WakeParkedResultToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _WakeParkedResult &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.ok, ok) || other.ok == ok) &&
            (identical(other.agentId, agentId) || other.agentId == agentId) &&
            (identical(other.alreadyLive, alreadyLive) || other.alreadyLive == alreadyLive) &&
            (identical(other.goalId, goalId) || other.goalId == goalId));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, ok, agentId, alreadyLive, goalId);
  }

  @override
  String toString() {
    return 'WakeParkedResult(serverTime: $serverTime, seq: $seq, ok: $ok, agentId: $agentId, alreadyLive: $alreadyLive, goalId: $goalId)';
  }
}

/// @nodoc
abstract mixin class _$WakeParkedResultCopyWith<$Res> implements $WakeParkedResultCopyWith<$Res> {
  factory _$WakeParkedResultCopyWith(_WakeParkedResult value, $Res Function(_WakeParkedResult) _then) =
      __$WakeParkedResultCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    String agentId,
    bool alreadyLive,
    String? goalId,
  });
}

/// @nodoc
class __$WakeParkedResultCopyWithImpl<$Res> implements _$WakeParkedResultCopyWith<$Res> {
  __$WakeParkedResultCopyWithImpl(this._self, this._then);

  final _WakeParkedResult _self;
  final $Res Function(_WakeParkedResult) _then;

  /// Create a copy of WakeParkedResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? agentId = null,
    Object? alreadyLive = null,
    Object? goalId = freezed,
  }) {
    return _then(
      _WakeParkedResult(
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
        agentId: null == agentId
            ? _self.agentId
            : agentId // ignore: cast_nullable_to_non_nullable
                  as String,
        alreadyLive: null == alreadyLive
            ? _self.alreadyLive
            : alreadyLive // ignore: cast_nullable_to_non_nullable
                  as bool,
        goalId: freezed == goalId
            ? _self.goalId
            : goalId // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$MergeWorktreeRequest {
  @JsonKey(includeIfNull: false)
  bool? get squash;
  @JsonKey(includeIfNull: false)
  bool? get clean;

  /// Create a copy of MergeWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $MergeWorktreeRequestCopyWith<MergeWorktreeRequest> get copyWith =>
      _$MergeWorktreeRequestCopyWithImpl<MergeWorktreeRequest>(this as MergeWorktreeRequest, _$identity);

  /// Serializes this MergeWorktreeRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as MergeWorktreeRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is MergeWorktreeRequest &&
            (identical(other.squash, _this.squash) || other.squash == _this.squash) &&
            (identical(other.clean, _this.clean) || other.clean == _this.clean));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as MergeWorktreeRequest;
    return Object.hash(runtimeType, _this.squash, _this.clean);
  }

  @override
  String toString() {
    final _this = this as MergeWorktreeRequest;
    return 'MergeWorktreeRequest(squash: ${_this.squash}, clean: ${_this.clean})';
  }
}

/// @nodoc
abstract mixin class $MergeWorktreeRequestCopyWith<$Res> {
  factory $MergeWorktreeRequestCopyWith(MergeWorktreeRequest value, $Res Function(MergeWorktreeRequest) _then) =
      _$MergeWorktreeRequestCopyWithImpl;
  @useResult
  $Res call({@JsonKey(includeIfNull: false) bool? squash, @JsonKey(includeIfNull: false) bool? clean});
}

/// @nodoc
class _$MergeWorktreeRequestCopyWithImpl<$Res> implements $MergeWorktreeRequestCopyWith<$Res> {
  _$MergeWorktreeRequestCopyWithImpl(this._self, this._then);

  final MergeWorktreeRequest _self;
  final $Res Function(MergeWorktreeRequest) _then;

  /// Create a copy of MergeWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({Object? squash = freezed, Object? clean = freezed}) {
    return _then(
      MergeWorktreeRequest(
        squash: freezed == squash
            ? _self.squash
            : squash // ignore: cast_nullable_to_non_nullable
                  as bool?,
        clean: freezed == clean
            ? _self.clean
            : clean // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [MergeWorktreeRequest].
extension MergeWorktreeRequestPatterns on MergeWorktreeRequest {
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
    TResult Function(_MergeWorktreeRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _MergeWorktreeRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_MergeWorktreeRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _MergeWorktreeRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_MergeWorktreeRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _MergeWorktreeRequest() when $default != null:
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
    TResult Function(@JsonKey(includeIfNull: false) bool? squash, @JsonKey(includeIfNull: false) bool? clean)?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _MergeWorktreeRequest() when $default != null:
        return $default(_that.squash, _that.clean);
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
    TResult Function(@JsonKey(includeIfNull: false) bool? squash, @JsonKey(includeIfNull: false) bool? clean) $default,
  ) {
    final _that = this;
    switch (_that) {
      case _MergeWorktreeRequest():
        return $default(_that.squash, _that.clean);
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
    TResult? Function(@JsonKey(includeIfNull: false) bool? squash, @JsonKey(includeIfNull: false) bool? clean)?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _MergeWorktreeRequest() when $default != null:
        return $default(_that.squash, _that.clean);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _MergeWorktreeRequest implements MergeWorktreeRequest {
  const _MergeWorktreeRequest({@JsonKey(includeIfNull: false) this.squash, @JsonKey(includeIfNull: false) this.clean});
  factory _MergeWorktreeRequest.fromJson(Map<String, dynamic> json) => _$MergeWorktreeRequestFromJson(json);

  @override
  @JsonKey(includeIfNull: false)
  final bool? squash;
  @override
  @JsonKey(includeIfNull: false)
  final bool? clean;

  /// Create a copy of MergeWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$MergeWorktreeRequestCopyWith<_MergeWorktreeRequest> get copyWith =>
      __$MergeWorktreeRequestCopyWithImpl<_MergeWorktreeRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$MergeWorktreeRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _MergeWorktreeRequest &&
            (identical(other.squash, squash) || other.squash == squash) &&
            (identical(other.clean, clean) || other.clean == clean));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, squash, clean);
  }

  @override
  String toString() {
    return 'MergeWorktreeRequest(squash: $squash, clean: $clean)';
  }
}

/// @nodoc
abstract mixin class _$MergeWorktreeRequestCopyWith<$Res> implements $MergeWorktreeRequestCopyWith<$Res> {
  factory _$MergeWorktreeRequestCopyWith(_MergeWorktreeRequest value, $Res Function(_MergeWorktreeRequest) _then) =
      __$MergeWorktreeRequestCopyWithImpl;
  @override
  @useResult
  $Res call({@JsonKey(includeIfNull: false) bool? squash, @JsonKey(includeIfNull: false) bool? clean});
}

/// @nodoc
class __$MergeWorktreeRequestCopyWithImpl<$Res> implements _$MergeWorktreeRequestCopyWith<$Res> {
  __$MergeWorktreeRequestCopyWithImpl(this._self, this._then);

  final _MergeWorktreeRequest _self;
  final $Res Function(_MergeWorktreeRequest) _then;

  /// Create a copy of MergeWorktreeRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({Object? squash = freezed, Object? clean = freezed}) {
    return _then(
      _MergeWorktreeRequest(
        squash: freezed == squash
            ? _self.squash
            : squash // ignore: cast_nullable_to_non_nullable
                  as bool?,
        clean: freezed == clean
            ? _self.clean
            : clean // ignore: cast_nullable_to_non_nullable
                  as bool?,
      ),
    );
  }
}

/// @nodoc
mixin _$MergeWorktreeResult {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get ok;
  bool get merged;
  bool get conflict;
  List<String> get files;
  String? get message;

  /// Create a copy of MergeWorktreeResult
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $MergeWorktreeResultCopyWith<MergeWorktreeResult> get copyWith =>
      _$MergeWorktreeResultCopyWithImpl<MergeWorktreeResult>(this as MergeWorktreeResult, _$identity);

  /// Serializes this MergeWorktreeResult to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as MergeWorktreeResult;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is MergeWorktreeResult &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.ok, _this.ok) || other.ok == _this.ok) &&
            (identical(other.merged, _this.merged) || other.merged == _this.merged) &&
            (identical(other.conflict, _this.conflict) || other.conflict == _this.conflict) &&
            const DeepCollectionEquality().equals(other.files, _this.files) &&
            (identical(other.message, _this.message) || other.message == _this.message));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as MergeWorktreeResult;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.ok,
      _this.merged,
      _this.conflict,
      const DeepCollectionEquality().hash(_this.files),
      _this.message,
    );
  }

  @override
  String toString() {
    final _this = this as MergeWorktreeResult;
    return 'MergeWorktreeResult(serverTime: ${_this.serverTime}, seq: ${_this.seq}, ok: ${_this.ok}, merged: ${_this.merged}, conflict: ${_this.conflict}, files: ${_this.files}, message: ${_this.message})';
  }
}

/// @nodoc
abstract mixin class $MergeWorktreeResultCopyWith<$Res> {
  factory $MergeWorktreeResultCopyWith(MergeWorktreeResult value, $Res Function(MergeWorktreeResult) _then) =
      _$MergeWorktreeResultCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    bool merged,
    bool conflict,
    List<String> files,
    String? message,
  });
}

/// @nodoc
class _$MergeWorktreeResultCopyWithImpl<$Res> implements $MergeWorktreeResultCopyWith<$Res> {
  _$MergeWorktreeResultCopyWithImpl(this._self, this._then);

  final MergeWorktreeResult _self;
  final $Res Function(MergeWorktreeResult) _then;

  /// Create a copy of MergeWorktreeResult
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? merged = null,
    Object? conflict = null,
    Object? files = null,
    Object? message = freezed,
  }) {
    return _then(
      MergeWorktreeResult(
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
        merged: null == merged
            ? _self.merged
            : merged // ignore: cast_nullable_to_non_nullable
                  as bool,
        conflict: null == conflict
            ? _self.conflict
            : conflict // ignore: cast_nullable_to_non_nullable
                  as bool,
        files: null == files
            ? _self.files
            : files // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        message: freezed == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [MergeWorktreeResult].
extension MergeWorktreeResultPatterns on MergeWorktreeResult {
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
    TResult Function(_MergeWorktreeResult value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _MergeWorktreeResult() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_MergeWorktreeResult value) $default) {
    final _that = this;
    switch (_that) {
      case _MergeWorktreeResult():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_MergeWorktreeResult value)? $default) {
    final _that = this;
    switch (_that) {
      case _MergeWorktreeResult() when $default != null:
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
      bool merged,
      bool conflict,
      List<String> files,
      String? message,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _MergeWorktreeResult() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.ok,
          _that.merged,
          _that.conflict,
          _that.files,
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
      bool merged,
      bool conflict,
      List<String> files,
      String? message,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _MergeWorktreeResult():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.ok,
          _that.merged,
          _that.conflict,
          _that.files,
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
      bool merged,
      bool conflict,
      List<String> files,
      String? message,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _MergeWorktreeResult() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.ok,
          _that.merged,
          _that.conflict,
          _that.files,
          _that.message,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _MergeWorktreeResult implements MergeWorktreeResult {
  const _MergeWorktreeResult({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.ok,
    required this.merged,
    required this.conflict,
    List<String> files = const <String>[],
    this.message,
  }) : _files = files;
  factory _MergeWorktreeResult.fromJson(Map<String, dynamic> json) => _$MergeWorktreeResultFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool ok;
  @override
  final bool merged;
  @override
  final bool conflict;
  final List<String> _files;
  @override
  @JsonKey()
  List<String> get files {
    if (_files is EqualUnmodifiableListView) return _files;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableListView(_files);
  }

  @override
  final String? message;

  /// Create a copy of MergeWorktreeResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$MergeWorktreeResultCopyWith<_MergeWorktreeResult> get copyWith =>
      __$MergeWorktreeResultCopyWithImpl<_MergeWorktreeResult>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$MergeWorktreeResultToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _MergeWorktreeResult &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.ok, ok) || other.ok == ok) &&
            (identical(other.merged, merged) || other.merged == merged) &&
            (identical(other.conflict, conflict) || other.conflict == conflict) &&
            const DeepCollectionEquality().equals(other.files, _files) &&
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
      merged,
      conflict,
      const DeepCollectionEquality().hash(_files),
      message,
    );
  }

  @override
  String toString() {
    return 'MergeWorktreeResult(serverTime: $serverTime, seq: $seq, ok: $ok, merged: $merged, conflict: $conflict, files: $files, message: $message)';
  }
}

/// @nodoc
abstract mixin class _$MergeWorktreeResultCopyWith<$Res> implements $MergeWorktreeResultCopyWith<$Res> {
  factory _$MergeWorktreeResultCopyWith(_MergeWorktreeResult value, $Res Function(_MergeWorktreeResult) _then) =
      __$MergeWorktreeResultCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    bool merged,
    bool conflict,
    List<String> files,
    String? message,
  });
}

/// @nodoc
class __$MergeWorktreeResultCopyWithImpl<$Res> implements _$MergeWorktreeResultCopyWith<$Res> {
  __$MergeWorktreeResultCopyWithImpl(this._self, this._then);

  final _MergeWorktreeResult _self;
  final $Res Function(_MergeWorktreeResult) _then;

  /// Create a copy of MergeWorktreeResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? merged = null,
    Object? conflict = null,
    Object? files = null,
    Object? message = freezed,
  }) {
    return _then(
      _MergeWorktreeResult(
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
        merged: null == merged
            ? _self.merged
            : merged // ignore: cast_nullable_to_non_nullable
                  as bool,
        conflict: null == conflict
            ? _self.conflict
            : conflict // ignore: cast_nullable_to_non_nullable
                  as bool,
        files: null == files
            ? _self._files
            : files // ignore: cast_nullable_to_non_nullable
                  as List<String>,
        message: freezed == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// @nodoc
mixin _$UpdateSysopConfigRequest {
  @JsonKey(includeIfNull: false, unknownEnumValue: Autonomy.unknown)
  Autonomy? get autonomy;
  @JsonKey(includeIfNull: false)
  String? get brain;
  @JsonKey(includeIfNull: false)
  String? get model;
  @JsonKey(includeIfNull: false)
  int? get countdown;
  @JsonKey(includeIfNull: false)
  bool? get autoname;
  @JsonKey(includeIfNull: false)
  bool? get autocontext;
  @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown)
  SummariesMode? get summaries;

  /// Create a copy of UpdateSysopConfigRequest
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $UpdateSysopConfigRequestCopyWith<UpdateSysopConfigRequest> get copyWith =>
      _$UpdateSysopConfigRequestCopyWithImpl<UpdateSysopConfigRequest>(this as UpdateSysopConfigRequest, _$identity);

  /// Serializes this UpdateSysopConfigRequest to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as UpdateSysopConfigRequest;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is UpdateSysopConfigRequest &&
            (identical(other.autonomy, _this.autonomy) || other.autonomy == _this.autonomy) &&
            (identical(other.brain, _this.brain) || other.brain == _this.brain) &&
            (identical(other.model, _this.model) || other.model == _this.model) &&
            (identical(other.countdown, _this.countdown) || other.countdown == _this.countdown) &&
            (identical(other.autoname, _this.autoname) || other.autoname == _this.autoname) &&
            (identical(other.autocontext, _this.autocontext) || other.autocontext == _this.autocontext) &&
            (identical(other.summaries, _this.summaries) || other.summaries == _this.summaries));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as UpdateSysopConfigRequest;
    return Object.hash(
      runtimeType,
      _this.autonomy,
      _this.brain,
      _this.model,
      _this.countdown,
      _this.autoname,
      _this.autocontext,
      _this.summaries,
    );
  }

  @override
  String toString() {
    final _this = this as UpdateSysopConfigRequest;
    return 'UpdateSysopConfigRequest(autonomy: ${_this.autonomy}, brain: ${_this.brain}, model: ${_this.model}, countdown: ${_this.countdown}, autoname: ${_this.autoname}, autocontext: ${_this.autocontext}, summaries: ${_this.summaries})';
  }
}

/// @nodoc
abstract mixin class $UpdateSysopConfigRequestCopyWith<$Res> {
  factory $UpdateSysopConfigRequestCopyWith(
    UpdateSysopConfigRequest value,
    $Res Function(UpdateSysopConfigRequest) _then,
  ) = _$UpdateSysopConfigRequestCopyWithImpl;
  @useResult
  $Res call({
    @JsonKey(includeIfNull: false, unknownEnumValue: Autonomy.unknown) Autonomy? autonomy,
    @JsonKey(includeIfNull: false) String? brain,
    @JsonKey(includeIfNull: false) String? model,
    @JsonKey(includeIfNull: false) int? countdown,
    @JsonKey(includeIfNull: false) bool? autoname,
    @JsonKey(includeIfNull: false) bool? autocontext,
    @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown) SummariesMode? summaries,
  });
}

/// @nodoc
class _$UpdateSysopConfigRequestCopyWithImpl<$Res> implements $UpdateSysopConfigRequestCopyWith<$Res> {
  _$UpdateSysopConfigRequestCopyWithImpl(this._self, this._then);

  final UpdateSysopConfigRequest _self;
  final $Res Function(UpdateSysopConfigRequest) _then;

  /// Create a copy of UpdateSysopConfigRequest
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? autonomy = freezed,
    Object? brain = freezed,
    Object? model = freezed,
    Object? countdown = freezed,
    Object? autoname = freezed,
    Object? autocontext = freezed,
    Object? summaries = freezed,
  }) {
    return _then(
      UpdateSysopConfigRequest(
        autonomy: freezed == autonomy
            ? _self.autonomy
            : autonomy // ignore: cast_nullable_to_non_nullable
                  as Autonomy?,
        brain: freezed == brain
            ? _self.brain
            : brain // ignore: cast_nullable_to_non_nullable
                  as String?,
        model: freezed == model
            ? _self.model
            : model // ignore: cast_nullable_to_non_nullable
                  as String?,
        countdown: freezed == countdown
            ? _self.countdown
            : countdown // ignore: cast_nullable_to_non_nullable
                  as int?,
        autoname: freezed == autoname
            ? _self.autoname
            : autoname // ignore: cast_nullable_to_non_nullable
                  as bool?,
        autocontext: freezed == autocontext
            ? _self.autocontext
            : autocontext // ignore: cast_nullable_to_non_nullable
                  as bool?,
        summaries: freezed == summaries
            ? _self.summaries
            : summaries // ignore: cast_nullable_to_non_nullable
                  as SummariesMode?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [UpdateSysopConfigRequest].
extension UpdateSysopConfigRequestPatterns on UpdateSysopConfigRequest {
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
    TResult Function(_UpdateSysopConfigRequest value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UpdateSysopConfigRequest() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_UpdateSysopConfigRequest value) $default) {
    final _that = this;
    switch (_that) {
      case _UpdateSysopConfigRequest():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_UpdateSysopConfigRequest value)? $default) {
    final _that = this;
    switch (_that) {
      case _UpdateSysopConfigRequest() when $default != null:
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
      @JsonKey(includeIfNull: false, unknownEnumValue: Autonomy.unknown) Autonomy? autonomy,
      @JsonKey(includeIfNull: false) String? brain,
      @JsonKey(includeIfNull: false) String? model,
      @JsonKey(includeIfNull: false) int? countdown,
      @JsonKey(includeIfNull: false) bool? autoname,
      @JsonKey(includeIfNull: false) bool? autocontext,
      @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown) SummariesMode? summaries,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _UpdateSysopConfigRequest() when $default != null:
        return $default(
          _that.autonomy,
          _that.brain,
          _that.model,
          _that.countdown,
          _that.autoname,
          _that.autocontext,
          _that.summaries,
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
      @JsonKey(includeIfNull: false, unknownEnumValue: Autonomy.unknown) Autonomy? autonomy,
      @JsonKey(includeIfNull: false) String? brain,
      @JsonKey(includeIfNull: false) String? model,
      @JsonKey(includeIfNull: false) int? countdown,
      @JsonKey(includeIfNull: false) bool? autoname,
      @JsonKey(includeIfNull: false) bool? autocontext,
      @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown) SummariesMode? summaries,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UpdateSysopConfigRequest():
        return $default(
          _that.autonomy,
          _that.brain,
          _that.model,
          _that.countdown,
          _that.autoname,
          _that.autocontext,
          _that.summaries,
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
      @JsonKey(includeIfNull: false, unknownEnumValue: Autonomy.unknown) Autonomy? autonomy,
      @JsonKey(includeIfNull: false) String? brain,
      @JsonKey(includeIfNull: false) String? model,
      @JsonKey(includeIfNull: false) int? countdown,
      @JsonKey(includeIfNull: false) bool? autoname,
      @JsonKey(includeIfNull: false) bool? autocontext,
      @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown) SummariesMode? summaries,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _UpdateSysopConfigRequest() when $default != null:
        return $default(
          _that.autonomy,
          _that.brain,
          _that.model,
          _that.countdown,
          _that.autoname,
          _that.autocontext,
          _that.summaries,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _UpdateSysopConfigRequest implements UpdateSysopConfigRequest {
  const _UpdateSysopConfigRequest({
    @JsonKey(includeIfNull: false, unknownEnumValue: Autonomy.unknown) this.autonomy,
    @JsonKey(includeIfNull: false) this.brain,
    @JsonKey(includeIfNull: false) this.model,
    @JsonKey(includeIfNull: false) this.countdown,
    @JsonKey(includeIfNull: false) this.autoname,
    @JsonKey(includeIfNull: false) this.autocontext,
    @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown) this.summaries,
  });
  factory _UpdateSysopConfigRequest.fromJson(Map<String, dynamic> json) => _$UpdateSysopConfigRequestFromJson(json);

  @override
  @JsonKey(includeIfNull: false, unknownEnumValue: Autonomy.unknown)
  final Autonomy? autonomy;
  @override
  @JsonKey(includeIfNull: false)
  final String? brain;
  @override
  @JsonKey(includeIfNull: false)
  final String? model;
  @override
  @JsonKey(includeIfNull: false)
  final int? countdown;
  @override
  @JsonKey(includeIfNull: false)
  final bool? autoname;
  @override
  @JsonKey(includeIfNull: false)
  final bool? autocontext;
  @override
  @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown)
  final SummariesMode? summaries;

  /// Create a copy of UpdateSysopConfigRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$UpdateSysopConfigRequestCopyWith<_UpdateSysopConfigRequest> get copyWith =>
      __$UpdateSysopConfigRequestCopyWithImpl<_UpdateSysopConfigRequest>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$UpdateSysopConfigRequestToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _UpdateSysopConfigRequest &&
            (identical(other.autonomy, autonomy) || other.autonomy == autonomy) &&
            (identical(other.brain, brain) || other.brain == brain) &&
            (identical(other.model, model) || other.model == model) &&
            (identical(other.countdown, countdown) || other.countdown == countdown) &&
            (identical(other.autoname, autoname) || other.autoname == autoname) &&
            (identical(other.autocontext, autocontext) || other.autocontext == autocontext) &&
            (identical(other.summaries, summaries) || other.summaries == summaries));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, autonomy, brain, model, countdown, autoname, autocontext, summaries);
  }

  @override
  String toString() {
    return 'UpdateSysopConfigRequest(autonomy: $autonomy, brain: $brain, model: $model, countdown: $countdown, autoname: $autoname, autocontext: $autocontext, summaries: $summaries)';
  }
}

/// @nodoc
abstract mixin class _$UpdateSysopConfigRequestCopyWith<$Res> implements $UpdateSysopConfigRequestCopyWith<$Res> {
  factory _$UpdateSysopConfigRequestCopyWith(
    _UpdateSysopConfigRequest value,
    $Res Function(_UpdateSysopConfigRequest) _then,
  ) = __$UpdateSysopConfigRequestCopyWithImpl;
  @override
  @useResult
  $Res call({
    @JsonKey(includeIfNull: false, unknownEnumValue: Autonomy.unknown) Autonomy? autonomy,
    @JsonKey(includeIfNull: false) String? brain,
    @JsonKey(includeIfNull: false) String? model,
    @JsonKey(includeIfNull: false) int? countdown,
    @JsonKey(includeIfNull: false) bool? autoname,
    @JsonKey(includeIfNull: false) bool? autocontext,
    @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown) SummariesMode? summaries,
  });
}

/// @nodoc
class __$UpdateSysopConfigRequestCopyWithImpl<$Res> implements _$UpdateSysopConfigRequestCopyWith<$Res> {
  __$UpdateSysopConfigRequestCopyWithImpl(this._self, this._then);

  final _UpdateSysopConfigRequest _self;
  final $Res Function(_UpdateSysopConfigRequest) _then;

  /// Create a copy of UpdateSysopConfigRequest
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? autonomy = freezed,
    Object? brain = freezed,
    Object? model = freezed,
    Object? countdown = freezed,
    Object? autoname = freezed,
    Object? autocontext = freezed,
    Object? summaries = freezed,
  }) {
    return _then(
      _UpdateSysopConfigRequest(
        autonomy: freezed == autonomy
            ? _self.autonomy
            : autonomy // ignore: cast_nullable_to_non_nullable
                  as Autonomy?,
        brain: freezed == brain
            ? _self.brain
            : brain // ignore: cast_nullable_to_non_nullable
                  as String?,
        model: freezed == model
            ? _self.model
            : model // ignore: cast_nullable_to_non_nullable
                  as String?,
        countdown: freezed == countdown
            ? _self.countdown
            : countdown // ignore: cast_nullable_to_non_nullable
                  as int?,
        autoname: freezed == autoname
            ? _self.autoname
            : autoname // ignore: cast_nullable_to_non_nullable
                  as bool?,
        autocontext: freezed == autocontext
            ? _self.autocontext
            : autocontext // ignore: cast_nullable_to_non_nullable
                  as bool?,
        summaries: freezed == summaries
            ? _self.summaries
            : summaries // ignore: cast_nullable_to_non_nullable
                  as SummariesMode?,
      ),
    );
  }
}

/// @nodoc
mixin _$VoiceTranscriptResult {
  @TimestampConverter()
  DateTime get serverTime;
  @SeqConverter()
  Seq get seq;
  bool get ok;
  String get text;
  double get confidence;
  bool get riskyHint;
  @JsonKey(unknownEnumValue: VoiceTranscribeState.unknown)
  VoiceTranscribeState get state;
  String? get message;

  /// Create a copy of VoiceTranscriptResult
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $VoiceTranscriptResultCopyWith<VoiceTranscriptResult> get copyWith =>
      _$VoiceTranscriptResultCopyWithImpl<VoiceTranscriptResult>(this as VoiceTranscriptResult, _$identity);

  /// Serializes this VoiceTranscriptResult to a JSON map.
  Map<String, dynamic> toJson();

  @override
  bool operator ==(Object other) {
    final _this = this as VoiceTranscriptResult;
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is VoiceTranscriptResult &&
            (identical(other.serverTime, _this.serverTime) || other.serverTime == _this.serverTime) &&
            (identical(other.seq, _this.seq) || other.seq == _this.seq) &&
            (identical(other.ok, _this.ok) || other.ok == _this.ok) &&
            (identical(other.text, _this.text) || other.text == _this.text) &&
            (identical(other.confidence, _this.confidence) || other.confidence == _this.confidence) &&
            (identical(other.riskyHint, _this.riskyHint) || other.riskyHint == _this.riskyHint) &&
            (identical(other.state, _this.state) || other.state == _this.state) &&
            (identical(other.message, _this.message) || other.message == _this.message));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as VoiceTranscriptResult;
    return Object.hash(
      runtimeType,
      _this.serverTime,
      _this.seq,
      _this.ok,
      _this.text,
      _this.confidence,
      _this.riskyHint,
      _this.state,
      _this.message,
    );
  }

  @override
  String toString() {
    final _this = this as VoiceTranscriptResult;
    return 'VoiceTranscriptResult(serverTime: ${_this.serverTime}, seq: ${_this.seq}, ok: ${_this.ok}, text: ${_this.text}, confidence: ${_this.confidence}, riskyHint: ${_this.riskyHint}, state: ${_this.state}, message: ${_this.message})';
  }
}

/// @nodoc
abstract mixin class $VoiceTranscriptResultCopyWith<$Res> {
  factory $VoiceTranscriptResultCopyWith(VoiceTranscriptResult value, $Res Function(VoiceTranscriptResult) _then) =
      _$VoiceTranscriptResultCopyWithImpl;
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    String text,
    double confidence,
    bool riskyHint,
    @JsonKey(unknownEnumValue: VoiceTranscribeState.unknown) VoiceTranscribeState state,
    String? message,
  });
}

/// @nodoc
class _$VoiceTranscriptResultCopyWithImpl<$Res> implements $VoiceTranscriptResultCopyWith<$Res> {
  _$VoiceTranscriptResultCopyWithImpl(this._self, this._then);

  final VoiceTranscriptResult _self;
  final $Res Function(VoiceTranscriptResult) _then;

  /// Create a copy of VoiceTranscriptResult
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  @override
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? text = null,
    Object? confidence = null,
    Object? riskyHint = null,
    Object? state = null,
    Object? message = freezed,
  }) {
    return _then(
      VoiceTranscriptResult(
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
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        confidence: null == confidence
            ? _self.confidence
            : confidence // ignore: cast_nullable_to_non_nullable
                  as double,
        riskyHint: null == riskyHint
            ? _self.riskyHint
            : riskyHint // ignore: cast_nullable_to_non_nullable
                  as bool,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as VoiceTranscribeState,
        message: freezed == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}

/// Adds pattern-matching-related methods to [VoiceTranscriptResult].
extension VoiceTranscriptResultPatterns on VoiceTranscriptResult {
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
    TResult Function(_VoiceTranscriptResult value)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _VoiceTranscriptResult() when $default != null:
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
  TResult map<TResult extends Object?>(TResult Function(_VoiceTranscriptResult value) $default) {
    final _that = this;
    switch (_that) {
      case _VoiceTranscriptResult():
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
  TResult? mapOrNull<TResult extends Object?>(TResult? Function(_VoiceTranscriptResult value)? $default) {
    final _that = this;
    switch (_that) {
      case _VoiceTranscriptResult() when $default != null:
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
      String text,
      double confidence,
      bool riskyHint,
      @JsonKey(unknownEnumValue: VoiceTranscribeState.unknown) VoiceTranscribeState state,
      String? message,
    )?
    $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _VoiceTranscriptResult() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.ok,
          _that.text,
          _that.confidence,
          _that.riskyHint,
          _that.state,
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
      String text,
      double confidence,
      bool riskyHint,
      @JsonKey(unknownEnumValue: VoiceTranscribeState.unknown) VoiceTranscribeState state,
      String? message,
    )
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _VoiceTranscriptResult():
        return $default(
          _that.serverTime,
          _that.seq,
          _that.ok,
          _that.text,
          _that.confidence,
          _that.riskyHint,
          _that.state,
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
      String text,
      double confidence,
      bool riskyHint,
      @JsonKey(unknownEnumValue: VoiceTranscribeState.unknown) VoiceTranscribeState state,
      String? message,
    )?
    $default,
  ) {
    final _that = this;
    switch (_that) {
      case _VoiceTranscriptResult() when $default != null:
        return $default(
          _that.serverTime,
          _that.seq,
          _that.ok,
          _that.text,
          _that.confidence,
          _that.riskyHint,
          _that.state,
          _that.message,
        );
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _VoiceTranscriptResult implements VoiceTranscriptResult {
  const _VoiceTranscriptResult({
    @TimestampConverter() required this.serverTime,
    @SeqConverter() required this.seq,
    required this.ok,
    required this.text,
    required this.confidence,
    this.riskyHint = false,
    @JsonKey(unknownEnumValue: VoiceTranscribeState.unknown) this.state = VoiceTranscribeState.transcribed,
    this.message,
  });
  factory _VoiceTranscriptResult.fromJson(Map<String, dynamic> json) => _$VoiceTranscriptResultFromJson(json);

  @override
  @TimestampConverter()
  final DateTime serverTime;
  @override
  @SeqConverter()
  final Seq seq;
  @override
  final bool ok;
  @override
  final String text;
  @override
  final double confidence;
  @override
  @JsonKey()
  final bool riskyHint;
  @override
  @JsonKey(unknownEnumValue: VoiceTranscribeState.unknown)
  final VoiceTranscribeState state;
  @override
  final String? message;

  /// Create a copy of VoiceTranscriptResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  _$VoiceTranscriptResultCopyWith<_VoiceTranscriptResult> get copyWith =>
      __$VoiceTranscriptResultCopyWithImpl<_VoiceTranscriptResult>(this, _$identity);

  @override
  Map<String, dynamic> toJson() {
    return _$VoiceTranscriptResultToJson(this);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is _VoiceTranscriptResult &&
            (identical(other.serverTime, serverTime) || other.serverTime == serverTime) &&
            (identical(other.seq, seq) || other.seq == seq) &&
            (identical(other.ok, ok) || other.ok == ok) &&
            (identical(other.text, text) || other.text == text) &&
            (identical(other.confidence, confidence) || other.confidence == confidence) &&
            (identical(other.riskyHint, riskyHint) || other.riskyHint == riskyHint) &&
            (identical(other.state, state) || other.state == state) &&
            (identical(other.message, message) || other.message == message));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, serverTime, seq, ok, text, confidence, riskyHint, state, message);
  }

  @override
  String toString() {
    return 'VoiceTranscriptResult(serverTime: $serverTime, seq: $seq, ok: $ok, text: $text, confidence: $confidence, riskyHint: $riskyHint, state: $state, message: $message)';
  }
}

/// @nodoc
abstract mixin class _$VoiceTranscriptResultCopyWith<$Res> implements $VoiceTranscriptResultCopyWith<$Res> {
  factory _$VoiceTranscriptResultCopyWith(_VoiceTranscriptResult value, $Res Function(_VoiceTranscriptResult) _then) =
      __$VoiceTranscriptResultCopyWithImpl;
  @override
  @useResult
  $Res call({
    @TimestampConverter() DateTime serverTime,
    @SeqConverter() Seq seq,
    bool ok,
    String text,
    double confidence,
    bool riskyHint,
    @JsonKey(unknownEnumValue: VoiceTranscribeState.unknown) VoiceTranscribeState state,
    String? message,
  });
}

/// @nodoc
class __$VoiceTranscriptResultCopyWithImpl<$Res> implements _$VoiceTranscriptResultCopyWith<$Res> {
  __$VoiceTranscriptResultCopyWithImpl(this._self, this._then);

  final _VoiceTranscriptResult _self;
  final $Res Function(_VoiceTranscriptResult) _then;

  /// Create a copy of VoiceTranscriptResult
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $Res call({
    Object? serverTime = null,
    Object? seq = null,
    Object? ok = null,
    Object? text = null,
    Object? confidence = null,
    Object? riskyHint = null,
    Object? state = null,
    Object? message = freezed,
  }) {
    return _then(
      _VoiceTranscriptResult(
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
        text: null == text
            ? _self.text
            : text // ignore: cast_nullable_to_non_nullable
                  as String,
        confidence: null == confidence
            ? _self.confidence
            : confidence // ignore: cast_nullable_to_non_nullable
                  as double,
        riskyHint: null == riskyHint
            ? _self.riskyHint
            : riskyHint // ignore: cast_nullable_to_non_nullable
                  as bool,
        state: null == state
            ? _self.state
            : state // ignore: cast_nullable_to_non_nullable
                  as VoiceTranscribeState,
        message: freezed == message
            ? _self.message
            : message // ignore: cast_nullable_to_non_nullable
                  as String?,
      ),
    );
  }
}
