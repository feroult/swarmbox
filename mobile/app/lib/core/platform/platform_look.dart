import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The platform whose idioms the app takes when it is not the one it runs on: `?platform=ios|android` on the web (see
/// main.dart's `debugPlatform`), so a screenshot in a desktop browser shows the iOS or the Android look. It becomes the
/// themes' `platform`, which the adaptive pieces read (dialogs, sheets, page transitions, scroll). Null: the real one.
final platformLookProvider = Provider<TargetPlatform?>((ref) => null);
