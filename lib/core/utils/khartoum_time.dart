// ignore_for_file: non_constant_identifier_names (mirrors intl's DateFormat constructor names)
import 'package:intl/intl.dart';

/// The platform's default time zone. Sudan (Africa/Khartoum) is UTC+2 all
/// year with no daylight saving, so every date and time on screen is shown in
/// Khartoum time whatever the phone's own time zone is.
const String kAppTimeZone = 'Africa/Khartoum';
const Duration kKhartoumOffset = Duration(hours: 2);

/// [date] as a wall-clock Khartoum time (a UTC-flagged [DateTime] whose
/// fields read as Khartoum time) — for display only, not for arithmetic
/// against real instants.
DateTime toKhartoum(DateTime date) => date.toUtc().add(kKhartoumOffset);

/// "Now" as a Khartoum wall-clock time (see [toKhartoum]).
DateTime nowInKhartoum() => toKhartoum(DateTime.now());

/// `package:intl`'s [DateFormat], but rendering in Khartoum time.
///
/// The API returns instants (UTC); a plain [DateFormat] would print them in
/// UTC, or the phone's zone after `toLocal()`. Use this everywhere a date or
/// time is shown to a user.
class KhartoumDateFormat extends DateFormat {
  KhartoumDateFormat([super.newPattern, super.locale]);

  KhartoumDateFormat.yMMMd([super.locale]) : super.yMMMd();
  KhartoumDateFormat.yMMMMd([super.locale]) : super.yMMMMd();
  KhartoumDateFormat.MMMd([super.locale]) : super.MMMd();
  KhartoumDateFormat.Hm([super.locale]) : super.Hm();

  @override
  String format(DateTime date) => super.format(toKhartoum(date));
}
