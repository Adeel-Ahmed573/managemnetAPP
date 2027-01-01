import '../../../settings/domain/entities/app_settings.dart';

/// Pure-Dart expected reward calculator driven solely by [AppSettings] (Section 2.8).
class RewardService {
  const RewardService();

  /// Returns expected rewards for a given [round] (1 or 2) and [spinNumber] (1..10).
  /// Returns [RewardBundle.zero] for spins without configured rewards or cutoff tier.
  RewardBundle expectedForSpin({
    required int round,
    required int spinNumber,
    required AppSettings settings,
    int? ucAge,
  }) {
    if (ucAge != null && ucAge >= settings.ucCutoffAge) {
      return RewardBundle.zero;
    }
    return settings.rewardFor(round, spinNumber);
  }

  /// Expected rewards indexed by UC age tier (16 -> Round 1, 41 -> Round 2, 60 -> none).
  RewardBundle expectedForTierAge({
    required int tierAge,
    required int spinNumber,
    required AppSettings settings,
  }) {
    if (tierAge >= settings.ucCutoffAge) return RewardBundle.zero;
    if (tierAge >= settings.round2FirstSpinAge) {
      return settings.rewardFor(2, spinNumber);
    }
    if (tierAge >= settings.round1FirstSpinAge) {
      return settings.rewardFor(1, spinNumber);
    }
    return RewardBundle.zero;
  }

  RewardBundle expectedRoundTotal({
    required int round,
    required AppSettings settings,
  }) {
    int gems = 0;
    int cards = 0;
    int grenades = 0;
    int molotovs = 0;
    int materials = 0;
    for (int i = 1; i <= settings.spinsPerRound; i++) {
      final r = settings.rewardFor(round, i);
      gems += r.gems;
      cards += r.cards;
      grenades += r.grenades;
      molotovs += r.molotovs;
      materials += r.materials;
    }
    return RewardBundle(
      gems: gems,
      cards: cards,
      grenades: grenades,
      molotovs: molotovs,
      materials: materials,
    );
  }
}
