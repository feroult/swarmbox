import 'package:freezed_annotation/freezed_annotation.dart';

import '../models/enums.dart';
import '../wire/converters.dart';
import '../wire/seq.dart';
import 'event_data.dart';

part 'box_event.freezed.dart';
part 'box_event.g.dart';

/// A journalled event of `WS /m/v1/events/ws` (event.schema.json): its place in the journal, what it is about, who
/// caused it, and what it says.
@Freezed(fromJson: false, toJson: false)
abstract class BoxEvent with _$BoxEvent {
  const factory BoxEvent({
    @Default(1) int v,
    required Seq seq,
    required DateTime ts,
    required EventSubject subject,
    required EventOrigin origin,
    required EventData data,
  }) = _BoxEvent;

  const BoxEvent._();

  /// Reads one event. Throws a [FormatException] (or a `CheckedFromJsonException` naming the field) when a known type
  /// breaks its schema: the box broke the contract, and the client drops the frame.
  factory BoxEvent.fromJson(Map<String, Object?> json) {
    final type = json['type'];
    final data = json['data'];
    if (type is! String || data is! Map<String, Object?>) {
      throw FormatException('an event has a string type and an object data', json);
    }
    return BoxEvent(
      v: (json['v'] as int?) ?? 1,
      seq: const SeqConverter().fromJson(json['seq']! as String),
      ts: const TimestampConverter().fromJson(json['ts']! as String),
      subject: EventSubject.fromJson((json['subject'] as Map<String, Object?>?) ?? const {}),
      origin: EventOrigin.fromJson(json['origin']! as Map<String, Object?>),
      data: EventData.fromWire(type, data),
    );
  }

  /// The event's type on the wire.
  String get type => data.type;

  Map<String, Object?> toJson() => {
    'v': v,
    'seq': seq.toString(),
    'ts': const TimestampConverter().toJson(ts),
    'type': type,
    'subject': subject.toJson(),
    'data': data.toWire(),
    'origin': origin.toJson(),
  };
}

/// What an event is about, for routing and push collapse.
@freezed
abstract class EventSubject with _$EventSubject {
  const factory EventSubject({
    @JsonKey(includeIfNull: false) String? goalId,
    @JsonKey(includeIfNull: false) String? agentId,
  }) = _EventSubject;

  factory EventSubject.fromJson(Map<String, Object?> json) => _$EventSubjectFromJson(json);
}

/// Who caused an event; [clientId] lets the app match its own optimistic record.
@freezed
abstract class EventOrigin with _$EventOrigin {
  const factory EventOrigin({
    @JsonKey(unknownEnumValue: OriginSource.unknown) required OriginSource source,
    String? deviceId,
    String? clientId,
  }) = _EventOrigin;

  factory EventOrigin.fromJson(Map<String, Object?> json) => _$EventOriginFromJson(json);
}
