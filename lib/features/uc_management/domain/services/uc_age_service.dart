import '../../../../core/services/date_engine.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../settings/domain/entities/app_settings.dart';

enum UcAgeStage {
  notConfigured,
  preRound1,
  round1Active,
  betweenRounds,
  round2Active,
  postRound2,
  reloadRequired,
}

class UcAgeSummary {
  const UcAgeSummary({
    required this.ageDays,
    required this.stage,
    required this.reloadRequired,
    required this.daysUntilCutoff,
    required this.round1Start,
    required this.round1End,
    required this.round2Start,
    required this.round2End,
    required this.cutoffDate,
  });

  final int? ageDays;
  final UcAgeStage stage;
  final bool reloadRequired;
  final int? daysUntilCutoff;
  final AppDate? round1Start;
  final AppDate? round1End;
  final AppDate? round2Start;
  final AppDate? round2End;
  final AppDate? cutoffDate;
}

/// Pure-Dart UC age and spin-round calculator (Section 2.2).
/// Purchase date is age 0. Spin n of a round falls on startAge + (n - 1).
class UcAgeService {
  const UcAgeService([this._dateEngine = const DateEngine()]);

  final DateEngine _dateEngine;

  /// Purchase date is age 0. UC age = today - purchaseDate in whole days.
  int calculateAge(AppDate purchaseDate, AppDate today) {
    return _dateEngine.diffDays(purchaseDate, today);
  }

  int roundStartAge(int round, AppSettings settings) {
    return round == 1
        ? settings.round1FirstSpinAge
        : settings.round2FirstSpinAge;
  }

  /// Last spin age = startAge + (spinsPerRound - 1).
  /// Defaults: Round 1 = 16..25, Round 2 = 41..50.
  int roundEndAge(int round, AppSettings settings) {
    return roundStartAge(round, settings) + (settings.spinsPerRound - 1);
  }

  /// Spin number n (1-based) falls on startAge + (n - 1).
  AppDate spinDateFor({
    required AppDate purchaseDate,
    required int round,
    required int spinNumber,
    required AppSettings settings,
  }) {
    if (spinNumber < 1 || spinNumber > settings.spinsPerRound) {
      throw RangeError.range(
        spinNumber,
        1,
        settings.spinsPerRound,
        'spinNumber',
      );
    }
    final offset = roundStartAge(round, settings) + (spinNumber - 1);
    return _dateEngine.addDays(purchaseDate, offset);
  }

  bool isReloadRequired(int ucAge, AppSettings settings) {
    return ucAge >= settings.ucCutoffAge;
  }

  UcAgeSummary evaluate({
    required AppDate? purchaseDate,
    required AppDate today,
    required AppSettings settings,
  }) {
    if (purchaseDate == null) {
      return const UcAgeSummary(
        ageDays: null,
        stage: UcAgeStage.notConfigured,
        reloadRequired: false,
        daysUntilCutoff: null,
        round1Start: null,
        round1End: null,
        round2Start: null,
        round2End: null,
        cutoffDate: null,
      );
    }

    final age = calculateAge(purchaseDate, today);
    final r1StartAge = roundStartAge(1, settings);
    final r1EndAge = roundEndAge(1, settings);
    final r2StartAge = roundStartAge(2, settings);
    final r2EndAge = roundEndAge(2, settings);
    final cutoffAge = settings.ucCutoffAge;

    final reload = age >= cutoffAge;
    final UcAgeStage stage;
    if (reload) {
      stage = UcAgeStage.reloadRequired;
    } else if (age < r1StartAge) {
      stage = UcAgeStage.preRound1;
    } else if (age <= r1EndAge) {
      stage = UcAgeStage.round1Active;
    } else if (age < r2StartAge) {
      stage = UcAgeStage.betweenRounds;
    } else if (age <= r2EndAge) {
      stage = UcAgeStage.round2Active;
    } else {
      stage = UcAgeStage.postRound2;
    }

    return UcAgeSummary(
      ageDays: age,
      stage: stage,
      reloadRequired: reload,
      daysUntilCutoff: cutoffAge - age,
      round1Start: _dateEngine.addDays(purchaseDate, r1StartAge),
      round1End: _dateEngine.addDays(purchaseDate, r1EndAge),
      round2Start: _dateEngine.addDays(purchaseDate, r2StartAge),
      round2End: _dateEngine.addDays(purchaseDate, r2EndAge),
      cutoffDate: _dateEngine.addDays(purchaseDate, cutoffAge),
    );
  }
}
