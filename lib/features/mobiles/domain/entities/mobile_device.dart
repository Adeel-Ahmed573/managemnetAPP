class MobileDevice {
  const MobileDevice({
    required this.id,
    required this.name,
    required this.mobileIndex,
    required this.sortOrder,
    required this.createdAt,
  });

  final int id;
  final String name;
  final int mobileIndex;
  final int sortOrder;
  final String createdAt;

  MobileDevice copyWith({
    int? id,
    String? name,
    int? mobileIndex,
    int? sortOrder,
    String? createdAt,
  }) {
    return MobileDevice(
      id: id ?? this.id,
      name: name ?? this.name,
      mobileIndex: mobileIndex ?? this.mobileIndex,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory MobileDevice.fromMap(Map<String, Object?> map) {
    return MobileDevice(
      id: map['id'] as int,
      name: map['name'] as String,
      mobileIndex: map['mobile_index'] as int,
      sortOrder: map['sort_order'] as int,
      createdAt: map['created_at'] as String,
    );
  }
}

class MobileSummary {
  const MobileSummary({
    required this.mobile,
    required this.accountCount,
    required this.level30Count,
    required this.level40Count,
    required this.level50Count,
    required this.totalMixedPop,
    required this.totalCards,
    required this.totalVotes,
    required this.totalGems,
    required this.totalInvestment,
    required this.totalIncome,
    required this.readySpinsCount,
  });

  final MobileDevice mobile;
  final int accountCount;
  final int level30Count;
  final int level40Count;
  final int level50Count;
  final int totalMixedPop;
  final int totalCards;
  final int totalVotes;
  final int totalGems;
  final double totalInvestment;
  final double totalIncome;
  final int readySpinsCount;

  double get netProfit => totalIncome - totalInvestment;
}
