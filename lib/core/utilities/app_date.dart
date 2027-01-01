/// Immutable whole-day calendar date (YYYY-MM-DD).
///
/// Uses pure integer proleptic Gregorian / Julian Day Number arithmetic so
/// hours, minutes, time zones, and daylight saving time can never shift a date.
class AppDate implements Comparable<AppDate> {
  const AppDate._(this.year, this.month, this.day);

  factory AppDate(int year, int month, int day) {
    if (month < 1 || month > 12) {
      throw RangeError.range(month, 1, 12, 'month');
    }
    final maxDay = daysInMonth(year, month);
    if (day < 1 || day > maxDay) {
      throw RangeError.range(day, 1, maxDay, 'day');
    }
    return AppDate._(year, month, day);
  }

  /// Device local calendar date (year, month, day only).
  factory AppDate.today() {
    final now = DateTime.now();
    return AppDate._(now.year, now.month, now.day);
  }

  factory AppDate.fromDateTime(DateTime dt) =>
      AppDate._(dt.year, dt.month, dt.day);

  factory AppDate.parse(String iso) {
    final parsed = tryParse(iso);
    if (parsed == null) {
      throw FormatException('Invalid ISO date string (expected YYYY-MM-DD): "$iso"');
    }
    return parsed;
  }

  static AppDate? tryParse(String? iso) {
    if (iso == null) return null;
    final trimmed = iso.trim();
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(trimmed);
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (month < 1 || month > 12) return null;
    if (day < 1 || day > daysInMonth(year, month)) return null;
    return AppDate._(year, month, day);
  }

  final int year;
  final int month;
  final int day;

  static bool isLeapYear(int year) =>
      (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0);

  static int daysInMonth(int year, int month) {
    switch (month) {
      case 1:
      case 3:
      case 5:
      case 7:
      case 8:
      case 10:
      case 12:
        return 31;
      case 4:
      case 6:
      case 9:
      case 11:
        return 30;
      case 2:
        return isLeapYear(year) ? 29 : 28;
      default:
        throw RangeError.range(month, 1, 12, 'month');
    }
  }

  static AppDate endOfMonth(int year, int month) =>
      AppDate._(year, month, daysInMonth(year, month));

  /// Converts this calendar date to a Julian Day Number (pure integer math).
  int toJulianDayNumber() {
    final a = (14 - month) ~/ 12;
    final y = year + 4800 - a;
    final m = month + 12 * a - 3;
    return day +
        (153 * m + 2) ~/ 5 +
        365 * y +
        y ~/ 4 -
        y ~/ 100 +
        y ~/ 400 -
        32045;
  }

  /// Reconstructs a calendar date from a Julian Day Number (pure integer math).
  factory AppDate.fromJulianDayNumber(int jdn) {
    final a = jdn + 32044;
    final b = (4 * a + 3) ~/ 146097;
    final c = a - (146097 * b) ~/ 4;
    final d = (4 * c + 3) ~/ 1461;
    final e = c - (1461 * d) ~/ 4;
    final m = (5 * e + 2) ~/ 153;
    final day = e - (153 * m + 2) ~/ 5 + 1;
    final month = m + 3 - 12 * (m ~/ 10);
    final year = 100 * b + d - 4800 + (m ~/ 10);
    return AppDate._(year, month, day);
  }

  /// Adds [days] calendar days (can be negative).
  AppDate addDays(int days) =>
      AppDate.fromJulianDayNumber(toJulianDayNumber() + days);

  /// Subtracts [days] calendar days.
  AppDate subtractDays(int days) => addDays(-days);

  /// Calendar-day difference: `this - other` (positive when `this` is after `other`).
  int differenceInDays(AppDate other) =>
      toJulianDayNumber() - other.toJulianDayNumber();

  /// Adds [months] calendar months, clamping the day to the target month's end.
  AppDate addMonthsClamped(int months) {
    final totalMonths = (year * 12 + (month - 1)) + months;
    final targetYear = totalMonths ~/ 12;
    final targetMonth = (totalMonths % 12) + 1;
    final maxDay = daysInMonth(targetYear, targetMonth);
    final clampedDay = day > maxDay ? maxDay : day;
    return AppDate._(targetYear, targetMonth, clampedDay);
  }

  bool isBefore(AppDate other) => compareTo(other) < 0;
  bool isAfter(AppDate other) => compareTo(other) > 0;
  bool isOnOrBefore(AppDate other) => compareTo(other) <= 0;
  bool isOnOrAfter(AppDate other) => compareTo(other) >= 0;

  /// Converts to a local-midnight DateTime solely for Flutter DatePicker UI interop.
  DateTime toDateTime() => DateTime(year, month, day);

  String toIso() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';

  static const List<String> _monthShort = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String formatDisplay() =>
      '${day.toString().padLeft(2, '0')} ${_monthShort[month - 1]} $year';

  @override
  int compareTo(AppDate other) =>
      toJulianDayNumber().compareTo(other.toJulianDayNumber());

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppDate &&
          year == other.year &&
          month == other.month &&
          day == other.day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => toIso();
}
