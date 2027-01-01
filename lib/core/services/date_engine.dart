import '../utilities/app_date.dart';

/// Holds a calculated date alongside an optional manual override and reason.
/// The original calculated date is always preserved for reference.
class ResolvedDate {
  const ResolvedDate({
    required this.originalCalculatedDate,
    this.overrideDate,
    this.overrideReason,
  });

  final AppDate? originalCalculatedDate;
  final AppDate? overrideDate;
  final String? overrideReason;

  AppDate? get effectiveDate => overrideDate ?? originalCalculatedDate;

  bool get isOverridden => overrideDate != null;

  bool get isConfigured => effectiveDate != null;

  /// Never invents a date; returns "Not configured" if unknown.
  String get displayText => effectiveDate?.formatDisplay() ?? 'Not configured';
}

/// Pure-Dart whole-day calendar engine (zero millisecond math).
class DateEngine {
  const DateEngine();

  bool isLeapYear(int year) => AppDate.isLeapYear(year);

  int daysInMonth(int year, int month) => AppDate.daysInMonth(year, month);

  AppDate endOfMonth(int year, int month) => AppDate.endOfMonth(year, month);

  AppDate addDays(AppDate date, int days) => date.addDays(days);

  AppDate subtractDays(AppDate date, int days) => date.subtractDays(days);

  /// Signed calendar-day difference: `to - from`.
  int diffDays(AppDate from, AppDate to) => to.differenceInDays(from);

  /// Inclusive day count between [start] and [end] (returns 0 if end < start).
  int inclusiveDays(AppDate start, AppDate end) {
    final diff = end.differenceInDays(start);
    return diff < 0 ? 0 : diff + 1;
  }

  bool isWithinRange(AppDate date, AppDate start, AppDate end) =>
      date.isOnOrAfter(start) && date.isOnOrBefore(end);

  ResolvedDate resolve({
    required AppDate? calculatedDate,
    AppDate? overrideDate,
    String? overrideReason,
  }) {
    return ResolvedDate(
      originalCalculatedDate: calculatedDate,
      overrideDate: overrideDate,
      overrideReason: overrideReason,
    );
  }
}
