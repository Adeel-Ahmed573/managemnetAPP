import '../../../../core/constants/app_constants.dart';
import '../../../settings/domain/entities/app_settings.dart';

class CollectionLedgerEntry {
  const CollectionLedgerEntry({
    required this.counter,
    required this.amount,
  });

  final String counter;
  final int amount;
}

/// Separate balances for all 7 collection counters (Section 2.9).
/// Counters are never merged into one number; 1 vote = 1 vote.
class CollectionTotals {
  const CollectionTotals({
    this.mixedPopularity = 0,
    this.popularityCards = 0,
    this.votes = 0,
    this.gems = 0,
    this.materials = 0,
    this.grenades = 0,
    this.molotovs = 0,
  });

  static const CollectionTotals zero = CollectionTotals();

  final int mixedPopularity;
  final int popularityCards;
  final int votes;
  final int gems;
  final int materials;
  final int grenades;
  final int molotovs;

  int operator [](String counter) => switch (counter) {
        CollectionCounters.mixedPop => mixedPopularity,
        CollectionCounters.cards => popularityCards,
        CollectionCounters.votes => votes,
        CollectionCounters.gems => gems,
        CollectionCounters.materials => materials,
        CollectionCounters.grenades => grenades,
        CollectionCounters.molotovs => molotovs,
        _ => 0,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CollectionTotals &&
          mixedPopularity == other.mixedPopularity &&
          popularityCards == other.popularityCards &&
          votes == other.votes &&
          gems == other.gems &&
          materials == other.materials &&
          grenades == other.grenades &&
          molotovs == other.molotovs;

  @override
  int get hashCode => Object.hash(
        mixedPopularity,
        popularityCards,
        votes,
        gems,
        materials,
        grenades,
        molotovs,
      );
}

/// Pure-Dart collection balance calculator (Section 2.9).
class CollectionService {
  const CollectionService();

  CollectionTotals sumTransactions(Iterable<CollectionLedgerEntry> entries) {
    int mixedPop = 0;
    int cards = 0;
    int votes = 0;
    int gems = 0;
    int materials = 0;
    int grenades = 0;
    int molotovs = 0;

    for (final entry in entries) {
      switch (entry.counter) {
        case CollectionCounters.mixedPop:
          mixedPop += entry.amount;
        case CollectionCounters.cards:
          cards += entry.amount;
        case CollectionCounters.votes:
          votes += entry.amount;
        case CollectionCounters.gems:
          gems += entry.amount;
        case CollectionCounters.materials:
          materials += entry.amount;
        case CollectionCounters.grenades:
          grenades += entry.amount;
        case CollectionCounters.molotovs:
          molotovs += entry.amount;
      }
    }

    return CollectionTotals(
      mixedPopularity: mixedPop,
      popularityCards: cards,
      votes: votes,
      gems: gems,
      materials: materials,
      grenades: grenades,
      molotovs: molotovs,
    );
  }

  /// Optional display-only conversion: cards * cardPopularityValue (default 50,000).
  int cardPopularityDisplayValue(int cards, AppSettings settings) {
    return cards * settings.cardPopularityValue;
  }
}
