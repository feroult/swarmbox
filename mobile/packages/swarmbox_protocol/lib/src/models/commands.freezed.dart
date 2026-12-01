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
            (identical(other.text, _this.text) || other.text == _this.text));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    final _this = this as SendRequest;
    return Object.hash(runtimeType, _this.mode, _this.text);
  }

  @override
  String toString() {
    final _this = this as SendRequest;
    return 'SendRequest(mode: ${_this.mode}, text: ${_this.text})';
  }
}

/// @nodoc
abstract mixin class $SendRequestCopyWith<$Res> {
  factory $SendRequestCopyWith(SendRequest value, $Res Function(SendRequest) _then) = _$SendRequestCopyWithImpl;
  @useResult
  $Res call({String mode, String text});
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
  $Res call({Object? mode = null, Object? text = null}) {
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
    TResult Function(String mode, String text)? $default, {
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case _SendRequest() when $default != null:
        return $default(_that.mode, _that.text);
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
  TResult when<TResult extends Object?>(TResult Function(String mode, String text) $default) {
    final _that = this;
    switch (_that) {
      case _SendRequest():
        return $default(_that.mode, _that.text);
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
  TResult? whenOrNull<TResult extends Object?>(TResult? Function(String mode, String text)? $default) {
    final _that = this;
    switch (_that) {
      case _SendRequest() when $default != null:
        return $default(_that.mode, _that.text);
      case _:
        return null;
    }
  }
}

/// @nodoc
@JsonSerializable()
class _SendRequest implements SendRequest {
  const _SendRequest({required this.mode, required this.text});
  factory _SendRequest.fromJson(Map<String, dynamic> json) => _$SendRequestFromJson(json);

  @override
  final String mode;
  @override
  final String text;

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
            (identical(other.text, text) || other.text == text));
  }

  @JsonKey(includeFromJson: false, includeToJson: false)
  @override
  int get hashCode {
    return Object.hash(runtimeType, mode, text);
  }

  @override
  String toString() {
    return 'SendRequest(mode: $mode, text: $text)';
  }
}

/// @nodoc
abstract mixin class _$SendRequestCopyWith<$Res> implements $SendRequestCopyWith<$Res> {
  factory _$SendRequestCopyWith(_SendRequest value, $Res Function(_SendRequest) _then) = __$SendRequestCopyWithImpl;
  @override
  @useResult
  $Res call({String mode, String text});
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
  $Res call({Object? mode = null, Object? text = null}) {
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
