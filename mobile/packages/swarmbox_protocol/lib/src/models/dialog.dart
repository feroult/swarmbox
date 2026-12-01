import 'package:freezed_annotation/freezed_annotation.dart';

import 'enums.dart';

part 'dialog.freezed.dart';
part 'dialog.g.dart';

/// A structured interactive dialog open in a blocked agent tab (dialog.schema.json, 1.6).
@freezed
abstract class DialogDescriptor with _$DialogDescriptor {
  const factory DialogDescriptor({
    required String dialogId,
    @JsonKey(unknownEnumValue: DialogKind.unknown) required DialogKind kind,
    required String title,
    String? detail,
    @JsonKey(unknownEnumValue: Risk.unknown) required Risk risk,
    required List<DialogOption> options,
    @JsonKey(unknownEnumValue: DialogFallback.unknown) DialogFallback? fallback,
  }) = _DialogDescriptor;

  factory DialogDescriptor.fromJson(Map<String, Object?> json) => _$DialogDescriptorFromJson(json);
}

/// One selectable action of a [DialogDescriptor] (dialog.schema.json, 1.6).
@freezed
abstract class DialogOption with _$DialogOption {
  const factory DialogOption({
    required String id,
    required String label,
    @JsonKey(unknownEnumValue: DialogOptionStyle.unknown) required DialogOptionStyle style,
  }) = _DialogOption;

  factory DialogOption.fromJson(Map<String, Object?> json) => _$DialogOptionFromJson(json);
}
