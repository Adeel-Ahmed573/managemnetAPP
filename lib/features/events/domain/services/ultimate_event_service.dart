import '../../../../core/services/date_engine.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../uc_management/domain/services/uc_age_service.dart';
import 'purchase_gift_service.dart';

class PlannedSpin {
  const PlannedSpin({
    required this.round,
    required this.spinNumber,
    required this.calculatedDate,
    required this.outsideUltimateWindow,
    this.warningMessage,
  });

  final int round;
  final int spinNumber;
  final AppDate calculatedDate;
  final bool outsideUltimateWindow;
  final String? warningMessage;
}

/// Pure-Dart Ultimate event helper and spin-date schedule generator (Section 2.3).
/// Never silently changes a calculated spin date; surfaces a warning if outside
/// the user-entered Ultimate event window.
class UltimateEventService {
  const UltimateEventService([
    this._dateEngine = const DateEngine(),
    this._ucAgeService = const UcAgeService(),
  ]);

  final DateEngine _dateEngine;
  final UcAgeService _ucAgeService;

  /// Default prefill: 25th of [year]/[month] to 24th of the next month.
  EventWindow suggestDefaultWindow(
    int year,
    int month,
    AppSettings settings,
  ) {
    final startDay = settings.ultimateStartDay.clamp(
      1,
      _dateEngine.daysInMonth(year, month),
    );
    final start = AppDate(year, month, startDay);
    if (startDay == 1) {
      return EventWindow(
        startDate: start,
        endDate: _dateEngine.endOfMonth(year, month),
      );
    }
    final nextMonthStart = start.addMonthsClamped(1);
    final end = _dateEngine.subtractDays(nextMonthStart, 1);
    return EventWindow(startDate: start, endDate: end);
  }

  /// Checks whether [date] falls inside any configured Ultimate event window.
  bool isInsideAnyWindow(AppDate date, List<EventWindow> windows) {
    for (final w in windows) {
      if (_dateEngine.isWithinRange(date, w.startDate, w.endDate)) {
        return true;
      }
    }
    return false;
  }

  /// Generates all planned spins for Round 1 and Round 2 of a UC cycle.
  /// When [ultimateWindows] is non-empty, any spin date falling outside all
  /// entered windows is flagged with [outsideUltimateWindow] = true.
  List<PlannedSpin> generateCycleSchedule({
    required AppDate purchaseDate,
    required AppSettings settings,
    List<EventWindow> ultimateWindows = const [],
  }) {
    final spins = <PlannedSpin>[];
    for (final round in [1, 2]) {
      for (int spinNumber = 1;
          spinNumber <= settings.spinsPerRound;
          spinNumber++) {
        final date = _ucAgeService.spinDateFor(
          purchaseDate: purchaseDate,
          round: round,
          spinNumber: spinNumber,
          settings: settings,
        );

        final bool outside;
        final String? warning;
        if (ultimateWindows.isEmpty) {
          outside = false;
          warning = null;
        } else {
          outside = !isInsideAnyWindow(date, ultimateWindows);
          warning = outside
              ? 'Calculated spin date (${date.formatDisplay()}) falls outside '
                  'the entered Ultimate event window. Confirm or set an actual date.'
              : null;
        }

        spins.add(
          PlannedSpin(
            round: round,
            spinNumber: spinNumber,
            calculatedDate: date,
            outsideUltimateWindow: outside,
            warningMessage: warning,
          ),
        );
      }
    }
    return spins;
  }
}
