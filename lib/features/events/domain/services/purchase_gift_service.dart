import '../../../../core/services/date_engine.dart';
import '../../../../core/utilities/app_date.dart';

class EventWindow {
  const EventWindow({
    this.id,
    required this.startDate,
    required this.endDate,
    this.note,
  });

  final int? id;
  final AppDate startDate;
  final AppDate endDate;
  final String? note;
}

enum PurchaseGiftStatus {
  notConfigured,
  approaching,
  active,
  endingSoon,
  alreadyReceived,
  ended,
}

class PurchaseGiftEvaluation {
  const PurchaseGiftEvaluation({
    required this.status,
    required this.activeWindow,
    required this.daysUntilStart,
    required this.daysRemaining,
  });

  final PurchaseGiftStatus status;
  final EventWindow? activeWindow;
  final int? daysUntilStart;
  final int? daysRemaining;

  bool get isAvailable =>
      status == PurchaseGiftStatus.active ||
      status == PurchaseGiftStatus.endingSoon;
}

/// Pure-Dart Purchase Gift event evaluator (Section 2.5).
class PurchaseGiftService {
  const PurchaseGiftService([this._dateEngine = const DateEngine()]);

  final DateEngine _dateEngine;

  static const int approachingThresholdDays = 3;
  static const int endingSoonThresholdDays = 2;

  /// Suggests an "end of month" prefill window (never assumed without user entry).
  EventWindow suggestEndOfMonthPrefill(AppDate referenceDate) {
    final end = _dateEngine.endOfMonth(referenceDate.year, referenceDate.month);
    final start = _dateEngine.subtractDays(end, 4);
    return EventWindow(startDate: start, endDate: end);
  }

  PurchaseGiftEvaluation evaluate({
    required AppDate today,
    required List<EventWindow> configuredEvents,
    required Set<int> receivedEventIds,
  }) {
    if (configuredEvents.isEmpty) {
      return const PurchaseGiftEvaluation(
        status: PurchaseGiftStatus.notConfigured,
        activeWindow: null,
        daysUntilStart: null,
        daysRemaining: null,
      );
    }

    // 1. Check active window covering today.
    for (final window in configuredEvents) {
      if (_dateEngine.isWithinRange(today, window.startDate, window.endDate)) {
        final daysLeft = _dateEngine.inclusiveDays(today, window.endDate);
        if (window.id != null && receivedEventIds.contains(window.id)) {
          return PurchaseGiftEvaluation(
            status: PurchaseGiftStatus.alreadyReceived,
            activeWindow: window,
            daysUntilStart: 0,
            daysRemaining: daysLeft,
          );
        }
        return PurchaseGiftEvaluation(
          status: daysLeft <= endingSoonThresholdDays
              ? PurchaseGiftStatus.endingSoon
              : PurchaseGiftStatus.active,
          activeWindow: window,
          daysUntilStart: 0,
          daysRemaining: daysLeft,
        );
      }
    }

    // 2. Check nearest upcoming window.
    final upcoming = configuredEvents
        .where((w) => w.startDate.isAfter(today))
        .toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));

    if (upcoming.isNotEmpty) {
      final next = upcoming.first;
      final daysUntil = _dateEngine.diffDays(today, next.startDate);
      return PurchaseGiftEvaluation(
        status: daysUntil <= approachingThresholdDays
            ? PurchaseGiftStatus.approaching
            : PurchaseGiftStatus.notConfigured,
        activeWindow: next,
        daysUntilStart: daysUntil,
        daysRemaining: null,
      );
    }

    // 3. All configured events have ended.
    final past = List<EventWindow>.from(configuredEvents)
      ..sort((a, b) => b.endDate.compareTo(a.endDate));
    return PurchaseGiftEvaluation(
      status: PurchaseGiftStatus.ended,
      activeWindow: past.first,
      daysUntilStart: null,
      daysRemaining: 0,
    );
  }
}
