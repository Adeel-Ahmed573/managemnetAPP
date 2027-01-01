import '../../../../core/constants/app_constants.dart';
import '../../../../core/utilities/app_date.dart';

class Account {
  const Account({
    required this.id,
    required this.mobileId,
    required this.sortOrder,
    required this.nickname,
    this.accountNumber,
    this.pubgUid,
    this.level,
    required this.category,
    required this.status,
    this.notes,
    required this.createdAt,
  });

  final int id;
  final int mobileId;
  final int sortOrder;
  final String nickname;
  final String? accountNumber;
  final String? pubgUid;
  final int? level;
  final String category;
  final String status;
  final String? notes;
  final String createdAt;

  Account copyWith({
    int? id,
    int? mobileId,
    int? sortOrder,
    String? nickname,
    String? accountNumber,
    bool clearAccountNumber = false,
    String? pubgUid,
    bool clearPubgUid = false,
    int? level,
    bool clearLevel = false,
    String? category,
    String? status,
    String? notes,
    bool clearNotes = false,
    String? createdAt,
  }) {
    return Account(
      id: id ?? this.id,
      mobileId: mobileId ?? this.mobileId,
      sortOrder: sortOrder ?? this.sortOrder,
      nickname: nickname ?? this.nickname,
      accountNumber: clearAccountNumber
          ? null
          : (accountNumber ?? this.accountNumber),
      pubgUid: clearPubgUid ? null : (pubgUid ?? this.pubgUid),
      level: clearLevel ? null : (level ?? this.level),
      category: category ?? this.category,
      status: status ?? this.status,
      notes: clearNotes ? null : (notes ?? this.notes),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory Account.fromMap(Map<String, Object?> map) {
    return Account(
      id: map['id'] as int,
      mobileId: map['mobile_id'] as int,
      sortOrder: map['sort_order'] as int,
      nickname: map['nickname'] as String,
      accountNumber: map['account_number'] as String?,
      pubgUid: map['pubg_uid'] as String?,
      level: map['level'] as int?,
      category: (map['category'] as String?) ?? AccountCategories.level30Plus,
      status: (map['status'] as String?) ?? AccountStatuses.active,
      notes: map['notes'] as String?,
      createdAt: map['created_at'] as String,
    );
  }
}

/// Lightweight list item fetched via paged SQL queries for fast 370+ account lists.
class AccountListItem {
  const AccountListItem({
    required this.account,
    required this.mobileName,
    this.activePurchaseDate,
    this.activeUcTotal,
    this.nextSpinDate,
    required this.mixedPop,
    required this.cards,
    required this.votes,
    required this.gems,
    required this.materials,
    required this.grenades,
    required this.molotovs,
    this.returnStatus,
    this.pendingSpinsCount = 0,
  });

  final Account account;
  final String mobileName;
  final AppDate? activePurchaseDate;
  final int? activeUcTotal;
  final AppDate? nextSpinDate;
  final int mixedPop;
  final int cards;
  final int votes;
  final int gems;
  final int materials;
  final int grenades;
  final int molotovs;
  final String? returnStatus;
  final int pendingSpinsCount;
}

/// Draft model used for Single Add, Bulk Add, and CSV Import.
class AccountDraft {
  const AccountDraft({
    required this.mobileId,
    required this.nickname,
    this.accountNumber,
    this.pubgUid,
    this.level,
    this.category,
    this.status = AccountStatuses.active,
    this.notes,
    this.initialUcQuantity,
    this.initialUcPurchaseDate,
    this.initialUcCost,
    this.openingMixedPop = 0,
    this.openingCards = 0,
    this.openingVotes = 0,
    this.openingGems = 0,
  });

  final int mobileId;
  final String nickname;
  final String? accountNumber;
  final String? pubgUid;
  final int? level;
  final String? category;
  final String status;
  final String? notes;
  final int? initialUcQuantity;
  final AppDate? initialUcPurchaseDate;
  final double? initialUcCost;
  final int openingMixedPop;
  final int openingCards;
  final int openingVotes;
  final int openingGems;
}

class BulkImportResult {
  const BulkImportResult({
    required this.insertedCount,
    required this.skippedDuplicateUids,
    required this.errors,
  });

  final int insertedCount;
  final List<String> skippedDuplicateUids;
  final List<String> errors;
}

enum AccountSortOption {
  entryOrder('Entry Order'),
  ucAgeDesc('UC Age (Oldest)'),
  nextSpinAsc('Next Spin Date'),
  ucExpiryAsc('UC Expiry Date'),
  levelDesc('Level (High → Low)'),
  priorityDesc('Priority');

  const AccountSortOption(this.label);
  final String label;
}

class AccountFilter {
  const AccountFilter({
    this.mobileId,
    this.searchQuery,
    this.category,
    this.status,
    this.minUcAge,
    this.maxUcAge,
    this.ucLoadDateIso,
    this.minMixedPop,
    this.minCards,
    this.minVotes,
    this.minGems,
    this.spinStatus,
    this.eventStatus,
    this.reloadNeededOnly = false,
    this.sortBy = AccountSortOption.entryOrder,
  });

  final int? mobileId;
  final String? searchQuery;
  final String? category;
  final String? status;
  final int? minUcAge;
  final int? maxUcAge;
  final String? ucLoadDateIso;
  final int? minMixedPop;
  final int? minCards;
  final int? minVotes;
  final int? minGems;
  final String? spinStatus;
  final String? eventStatus;
  final bool reloadNeededOnly;
  final AccountSortOption sortBy;

  bool get hasActiveFilters =>
      category != null ||
      status != null ||
      minUcAge != null ||
      maxUcAge != null ||
      ucLoadDateIso != null ||
      minMixedPop != null ||
      minCards != null ||
      minVotes != null ||
      minGems != null ||
      spinStatus != null ||
      eventStatus != null ||
      reloadNeededOnly;

  AccountFilter copyWith({
    int? mobileId,
    bool clearMobileId = false,
    String? searchQuery,
    bool clearSearchQuery = false,
    String? category,
    bool clearCategory = false,
    String? status,
    bool clearStatus = false,
    int? minUcAge,
    bool clearMinUcAge = false,
    int? maxUcAge,
    bool clearMaxUcAge = false,
    String? ucLoadDateIso,
    bool clearUcLoadDateIso = false,
    int? minMixedPop,
    bool clearMinMixedPop = false,
    int? minCards,
    bool clearMinCards = false,
    int? minVotes,
    bool clearMinVotes = false,
    int? minGems,
    bool clearMinGems = false,
    String? spinStatus,
    bool clearSpinStatus = false,
    String? eventStatus,
    bool clearEventStatus = false,
    bool? reloadNeededOnly,
    AccountSortOption? sortBy,
  }) {
    return AccountFilter(
      mobileId: clearMobileId ? null : (mobileId ?? this.mobileId),
      searchQuery: clearSearchQuery ? null : (searchQuery ?? this.searchQuery),
      category: clearCategory ? null : (category ?? this.category),
      status: clearStatus ? null : (status ?? this.status),
      minUcAge: clearMinUcAge ? null : (minUcAge ?? this.minUcAge),
      maxUcAge: clearMaxUcAge ? null : (maxUcAge ?? this.maxUcAge),
      ucLoadDateIso:
          clearUcLoadDateIso ? null : (ucLoadDateIso ?? this.ucLoadDateIso),
      minMixedPop: clearMinMixedPop ? null : (minMixedPop ?? this.minMixedPop),
      minCards: clearMinCards ? null : (minCards ?? this.minCards),
      minVotes: clearMinVotes ? null : (minVotes ?? this.minVotes),
      minGems: clearMinGems ? null : (minGems ?? this.minGems),
      spinStatus: clearSpinStatus ? null : (spinStatus ?? this.spinStatus),
      eventStatus: clearEventStatus ? null : (eventStatus ?? this.eventStatus),
      reloadNeededOnly: reloadNeededOnly ?? this.reloadNeededOnly,
      sortBy: sortBy ?? this.sortBy,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AccountFilter &&
          mobileId == other.mobileId &&
          searchQuery == other.searchQuery &&
          category == other.category &&
          status == other.status &&
          minUcAge == other.minUcAge &&
          maxUcAge == other.maxUcAge &&
          ucLoadDateIso == other.ucLoadDateIso &&
          minMixedPop == other.minMixedPop &&
          minCards == other.minCards &&
          minVotes == other.minVotes &&
          minGems == other.minGems &&
          spinStatus == other.spinStatus &&
          eventStatus == other.eventStatus &&
          reloadNeededOnly == other.reloadNeededOnly &&
          sortBy == other.sortBy;

  @override
  int get hashCode => Object.hash(
        mobileId,
        searchQuery,
        category,
        status,
        minUcAge,
        maxUcAge,
        ucLoadDateIso,
        minMixedPop,
        minCards,
        minVotes,
        minGems,
        spinStatus,
        eventStatus,
        reloadNeededOnly,
        sortBy,
      );
}
