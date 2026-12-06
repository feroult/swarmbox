/// What the app knows of something the box tells it: not yet ([Unknown], still loading), that it is not there
/// ([Absent]: the box said so), or what it is ([Present]). Unknown is never read as absent: a screen shows its skeleton
/// until the box has spoken, and only a known absence says "closed" or "not reported" (mobile plan M70).
sealed class Known<T> {
  const Known();

  /// Not known yet: the box has not answered.
  const factory Known.unknown() = Unknown<T>;

  /// Known not to be there.
  const factory Known.absent() = Absent<T>;

  /// Known, and here it is.
  const factory Known.present(T value) = Present<T>;

  /// [value] when it is not null, else absent.
  factory Known.of(T? value) => value == null ? Absent<T>() : Present<T>(value);

  bool get isUnknown => this is Unknown<T>;
  bool get isAbsent => this is Absent<T>;
  bool get isPresent => this is Present<T>;

  /// The value when present; null when unknown or absent.
  T? get valueOrNull => switch (this) {
    Present<T>(:final value) => value,
    _ => null,
  };

  /// The present value turned by [f]; unknown and absent stay as they are.
  Known<R> map<R>(R Function(T value) f) => switch (this) {
    Unknown<T>() => Unknown<R>(),
    Absent<T>() => Absent<R>(),
    Present<T>(:final value) => Present<R>(f(value)),
  };

  /// What [f] makes of the present value (it may be absent or unknown in turn); unknown and absent stay.
  Known<R> then<R>(Known<R> Function(T value) f) => switch (this) {
    Unknown<T>() => Unknown<R>(),
    Absent<T>() => Absent<R>(),
    Present<T>(:final value) => f(value),
  };
}

final class Unknown<T> extends Known<T> {
  const Unknown();

  @override
  bool operator ==(Object other) => other is Unknown<T>;

  @override
  int get hashCode => (Unknown<T>).hashCode;

  @override
  String toString() => 'Known.unknown';
}

final class Absent<T> extends Known<T> {
  const Absent();

  @override
  bool operator ==(Object other) => other is Absent<T>;

  @override
  int get hashCode => (Absent<T>).hashCode;

  @override
  String toString() => 'Known.absent';
}

final class Present<T> extends Known<T> {
  const Present(this.value);

  final T value;

  @override
  bool operator ==(Object other) => other is Present<T> && other.value == value;

  @override
  int get hashCode => Object.hash(Present<T>, value);

  @override
  String toString() => 'Known.present($value)';
}
