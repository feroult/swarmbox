import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import '../wire/seq.dart';
import 'enums.dart';

part 'meta.freezed.dart';
part 'meta.g.dart';

/// `GET /m/v1/meta`: what the box is and can do (meta.schema.json). The app reads it first, to decide whether it can
/// talk to this box.
@freezed
abstract class BoxMeta with _$BoxMeta {
  const factory BoxMeta({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,

    /// `major.minor` of the API the box serves; the major is the path's.
    required String apiVersion,
    required String boxVersion,
    required String boxId,

    /// SWARMBOX_NAME: what the screens call the box.
    required String name,
    required String epoch,
    @SeqConverter() required Seq headSeq,

    /// Kept as text: a capability of a newer box is still a capability.
    @Default(<String>{}) Set<String> capabilities,
    required String minAppVersion,

    /// Absent when the box has no sysop.
    @JsonKey(includeIfNull: false) MetaSysop? sysop,

    /// The Studio's language (1.9), the default of the app's System choice; absent from an older box.
    @JsonKey(includeIfNull: false, unknownEnumValue: UiLanguage.unknown) UiLanguage? uiLanguage,

    /// The Studio's and the cockpit's theme family (1.12), what "Same as the box" shows; absent from an older box.
    @JsonKey(includeIfNull: false, unknownEnumValue: BoxTheme.unknown) BoxTheme? theme,

    /// Absent when nothing is deprecated.
    @JsonKey(includeIfNull: false) List<Deprecation>? deprecations,
  }) = _BoxMeta;

  const BoxMeta._();

  factory BoxMeta.fromJson(Map<String, Object?> json) => _$BoxMetaFromJson(json);

  bool has(String capability) => capabilities.contains(capability);
}

/// The sysop in `meta`. Its `countdown` is what the box holds (0-60 s, maybe a fraction); the app sets whole seconds
/// 0-30.
@freezed
abstract class MetaSysop with _$MetaSysop {
  const factory MetaSysop({
    @JsonKey(unknownEnumValue: Autonomy.unknown) required Autonomy autonomy,
    @JsonKey(includeIfNull: false) String? brain,
    @JsonKey(includeIfNull: false) String? model,
    @JsonKey(includeIfNull: false) num? countdown,
    @JsonKey(includeIfNull: false) bool? autoname,
    @JsonKey(includeIfNull: false) bool? autocontext,
    @JsonKey(includeIfNull: false, unknownEnumValue: SummariesMode.unknown) SummariesMode? summaries,
    @JsonKey(includeIfNull: false) List<String>? brains,
    @JsonKey(includeIfNull: false) List<String>? models,
  }) = _MetaSysop;

  factory MetaSysop.fromJson(Map<String, Object?> json) => _$MetaSysopFromJson(json);
}

/// A field on its way out (04 §4.5).
@freezed
abstract class Deprecation with _$Deprecation {
  const factory Deprecation({
    required String field,
    required String since,
    @JsonKey(includeIfNull: false) String? note,
  }) = _Deprecation;

  factory Deprecation.fromJson(Map<String, Object?> json) => _$DeprecationFromJson(json);
}
