import 'package:json_annotation/json_annotation.dart';

import 'seq.dart';

/// RFC 3339 in UTC with a `Z` (04 §4.1): read into a UTC [DateTime], written back without the milliseconds when they
/// are zero, so an example of the contract reads and writes back to the same text.
class TimestampConverter implements JsonConverter<DateTime, String> {
  const TimestampConverter();

  @override
  DateTime fromJson(String json) {
    if (!json.endsWith('Z')) throw FormatException('a time of the contract is UTC with a Z', json);
    return DateTime.parse(json).toUtc();
  }

  @override
  String toJson(DateTime time) {
    final t = time.toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    final base =
        '${t.year.toString().padLeft(4, '0')}-${two(t.month)}-${two(t.day)}T${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
    if (t.millisecond == 0 && t.microsecond == 0) return '${base}Z';
    return '$base.${t.millisecond.toString().padLeft(3, '0')}Z';
  }
}

/// [TimestampConverter] for a field that may be null.
class NullableTimestampConverter implements JsonConverter<DateTime?, String?> {
  const NullableTimestampConverter();

  @override
  DateTime? fromJson(String? json) => json == null ? null : const TimestampConverter().fromJson(json);

  @override
  String? toJson(DateTime? time) => time == null ? null : const TimestampConverter().toJson(time);
}

/// `<epoch>:<n>` as a [Seq].
class SeqConverter implements JsonConverter<Seq, String> {
  const SeqConverter();

  @override
  Seq fromJson(String json) => Seq.parse(json);

  @override
  String toJson(Seq seq) => seq.toString();
}

/// [SeqConverter] for a field that may be null.
class NullableSeqConverter implements JsonConverter<Seq?, String?> {
  const NullableSeqConverter();

  @override
  Seq? fromJson(String? json) => json == null ? null : Seq.parse(json);

  @override
  String? toJson(Seq? seq) => seq?.toString();
}

/// Map of `id -> RFC 3339 Z timestamp` as `Map<String, DateTime>`.
class TimestampMapConverter implements JsonConverter<Map<String, DateTime>, Map<String, dynamic>> {
  const TimestampMapConverter();

  @override
  Map<String, DateTime> fromJson(Map<String, dynamic> json) => {
    for (final entry in json.entries) entry.key: const TimestampConverter().fromJson(entry.value as String),
  };

  @override
  Map<String, dynamic> toJson(Map<String, DateTime> map) => {
    for (final entry in map.entries) entry.key: const TimestampConverter().toJson(entry.value),
  };
}

/// [TimestampMapConverter] for an optional map field.
class NullableTimestampMapConverter implements JsonConverter<Map<String, DateTime>?, Map<String, dynamic>?> {
  const NullableTimestampMapConverter();

  @override
  Map<String, DateTime>? fromJson(Map<String, dynamic>? json) =>
      json == null ? null : const TimestampMapConverter().fromJson(json);

  @override
  Map<String, dynamic>? toJson(Map<String, DateTime>? map) =>
      map == null ? null : const TimestampMapConverter().toJson(map);
}
