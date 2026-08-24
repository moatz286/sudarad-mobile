import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

String _localeFor(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'ar' ? 'ar_SD' : 'en_US';

String formatDate(BuildContext context, DateTime date) =>
    DateFormat.yMMMd(_localeFor(context)).format(date);

String formatDateTime(BuildContext context, DateTime date) =>
    DateFormat.yMMMd(_localeFor(context)).add_Hm().format(date);

String formatDateLong(BuildContext context, DateTime date) =>
    DateFormat.yMMMMd(_localeFor(context)).format(date);

/// SDG has no reliable Intl currency symbol, so the "SDG " prefix is
/// literal — only the numeric part is locale-aware.
String formatCurrency(BuildContext context, num amount) {
  final number = NumberFormat.currency(locale: _localeFor(context), symbol: '', decimalDigits: 2)
      .format(amount)
      .trim();
  return 'SDG $number';
}

String formatNumber(BuildContext context, num value) =>
    NumberFormat.decimalPattern(_localeFor(context)).format(value);
