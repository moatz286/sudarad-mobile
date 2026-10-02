import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'khartoum_time.dart';

/// Maps the app's current UI locale to an `intl` locale identifier for
/// formatting — Arabic uses Sudan's own locale variant rather than a
/// generic `ar`.
String _localeFor(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'ar' ? 'ar_SD' : 'en_US';

/// Formats a date as e.g. "Jan 5, 2026", localized to the current UI language.
String formatDate(BuildContext context, DateTime date) =>
    KhartoumDateFormat.yMMMd(_localeFor(context)).format(date);

/// Formats a date and time, e.g. "Jan 5, 2026 14:30".
String formatDateTime(BuildContext context, DateTime date) =>
    KhartoumDateFormat.yMMMd(_localeFor(context)).add_Hm().format(date);

/// Formats a date with the full month name, e.g. "January 5, 2026".
String formatDateLong(BuildContext context, DateTime date) =>
    KhartoumDateFormat.yMMMMd(_localeFor(context)).format(date);

/// SDG has no reliable Intl currency symbol, so the "SDG " prefix is
/// literal — only the numeric part is locale-aware.
String formatCurrency(BuildContext context, num amount) {
  final number = NumberFormat.currency(locale: _localeFor(context), symbol: '', decimalDigits: 2)
      .format(amount)
      .trim();
  return 'SDG $number';
}

/// Formats a plain number with locale-appropriate grouping/decimal separators.
String formatNumber(BuildContext context, num value) =>
    NumberFormat.decimalPattern(_localeFor(context)).format(value);
