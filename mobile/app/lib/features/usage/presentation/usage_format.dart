import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/usage.dart';

/// Usage's numbers in the reader's language: dollars (`$12.40`, `US$ 12,40`), tokens shortened (`12.4M`), shares, and
/// the label of a bar.
class UsageFormat {
  UsageFormat(BuildContext context) : _l10n = context.l10n, _locale = Localizations.localeOf(context).toLanguageTag();

  final AppLocalizations _l10n;

  AppLocalizations get l10n => _l10n;
  final String _locale;

  /// Dollars: cents under $100, whole dollars above.
  String money(double v) => _dollars(v.abs() >= 100 ? 0 : 2).format(v);

  /// US dollars: `$` in English, `US$` elsewhere (a Brazilian `$` reads as reais).
  NumberFormat _dollars(int decimals) => NumberFormat.currency(
    locale: _locale,
    name: 'USD',
    symbol: _locale.startsWith('en') ? r'$' : r'US$',
    decimalDigits: decimals,
  );

  /// A count of tokens, shortened: `12.4M`.
  String tokens(num v) => NumberFormat.compact(locale: _locale).format(v);

  /// [v] in [measure]: `$12.40` or `12.4M tokens`.
  String value(double v, UsageMeasure measure) =>
      measure == UsageMeasure.cost ? money(v) : _l10n.usageTokenCount(tokens(v));

  /// [v] in [measure], without the word (the hero's number).
  String figure(double v, UsageMeasure measure) => measure == UsageMeasure.cost ? money(v) : tokens(v);

  /// A round value of the chart's axis: `$50`, `$2.50`, `20M`.
  String axis(double v, UsageMeasure measure) => measure == UsageMeasure.tokens
      ? tokens(v)
      : NumberFormat.simpleCurrency(
          locale: _locale,
          name: 'USD',
          decimalDigits: v == v.roundToDouble() ? 0 : 2,
        ).format(v);

  /// A share, 0 to 1: `62%`.
  String percent(double v) => NumberFormat.percentPattern(_locale).format(v);

  /// What a bar covers: `3 PM`, `Tue, Nov 24`, `Week of Nov 24`.
  String bar(DateTime start, UsageBarSize size) => switch (size) {
    UsageBarSize.hour => DateFormat('E ', _locale).add_j().format(start),
    UsageBarSize.day => DateFormat.MMMEd(_locale).format(start),
    UsageBarSize.week => _l10n.usageWeekOf(DateFormat.MMMd(_locale).format(start)),
  };

  /// A tick under the chart: `3 PM`, `24`, `Nov 24`.
  String tick(DateTime start, UsageBarSize size) => switch (size) {
    UsageBarSize.hour => DateFormat.j(_locale).format(start),
    _ => DateFormat.MMMd(_locale).format(start),
  };

  /// A day of the calendar: `Nov 15, 2026`, from `2026-11-15`; the text itself when it is no date.
  String date(String isoDay) {
    final d = DateTime.tryParse(isoDay);
    return d == null ? isoDay : DateFormat.yMMMd(_locale).format(d);
  }

  String rangeShort(UsageRange r) => switch (r) {
    UsageRange.day => _l10n.usageRange24h,
    UsageRange.week => _l10n.usageRange7d,
    UsageRange.month => _l10n.usageRange30d,
    UsageRange.all => _l10n.usageRangeAll,
  };

  String rangeLong(UsageRange r) => _l10n.usageRangeLong(r.name);
}
