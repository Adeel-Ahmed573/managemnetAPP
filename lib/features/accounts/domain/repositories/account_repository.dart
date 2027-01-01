import '../../../settings/domain/entities/app_settings.dart';
import '../entities/account.dart';

abstract class AccountRepository {
  Future<List<AccountListItem>> queryAccounts({
    AccountFilter filter = const AccountFilter(),
    required AppSettings settings,
    required String todayIso,
    int limit = 50,
    int offset = 0,
  });

  Future<int> countAccounts({
    AccountFilter filter = const AccountFilter(),
    required AppSettings settings,
    required String todayIso,
  });

  Future<Account?> getAccountById(int id);

  Future<Account> createAccount(
    AccountDraft draft, {
    required AppSettings settings,
  });

  Future<void> updateAccount(Account account);

  Future<void> deleteAccount(int id);

  /// Moves an account between mobiles by updating ONLY `mobile_id` and `sort_order`.
  /// Cycles, spins, rewards, money, and collections stay untouched.
  Future<void> moveAccountToMobile(int accountId, int targetMobileId);

  /// Persists drag-to-reorder entry order inside a mobile.
  Future<void> reorderAccountsInMobile(
    int mobileId,
    List<int> orderedAccountIds,
  );

  Future<Set<String>> findExistingUids(Iterable<String> uids);

  Future<BulkImportResult> bulkCreateAccounts(
    List<AccountDraft> drafts, {
    required AppSettings settings,
    bool skipDuplicates = true,
  });
}
