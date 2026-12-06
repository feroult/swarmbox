import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/admin.dart';

/// How the administration screens say things: a job's title, a size.
extension AdminWords on BuildContext {
  String jobTitle(AdminJob job) => l10n.adminJobTitle(job.kind.name, job.target ?? '');

  String jobState(AdminJob job) => l10n.adminJobState(job.state.name);

  /// [bytes] as a person reads them: `1.0 GB`, `512 MB`, in the language's digits.
  String bytes(int bytes) {
    final tag = Localizations.localeOf(this).toLanguageTag();
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1000 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    final digits = unit >= 3 || value < 10 ? 1 : 0;
    return '${NumberFormat.decimalPatternDigits(locale: tag, decimalDigits: digits).format(value)} ${units[unit]}';
  }

  /// [mb] megabytes as [bytes] says them.
  String megabytes(int mb) => bytes(mb * 1024 * 1024);
}
