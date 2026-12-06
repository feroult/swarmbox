import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/connection/box_clock.dart';

/// The phone's time, local: when a list was read (the refresh slot's "Updated 05:49"). Tests pin it to the design's
/// moment through [phoneClockProvider].
final localNowProvider = Provider<DateTime Function()>((ref) {
  final clock = ref.watch(phoneClockProvider);
  return () => clock().toLocal();
});
