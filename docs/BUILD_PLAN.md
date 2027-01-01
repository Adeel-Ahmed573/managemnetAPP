# PUBG Manager — Master Development Plan

> **Workspace:** `c:\FlutterProjects\pubg_app`  
> **Stack:** Flutter · Dart · Riverpod · GoRouter · SQLite (`sqflite`) · Clean Architecture · Offline-first  

## 1. Ground Rules
- Personal business-management app only. No game automation, no auto-login, no auto-spin, no PUBG credentials stored.
- One app on one phone holds all mobiles and all accounts in one shared SQLite database.
- Offline-first. Internet is used only for Google Drive backup.
- English only. Dark theme by default with a Light theme option. No PIN or app lock.
- No fake data, no hardcoded accounts, no invented event dates or prices.
- Every business rule and numeric threshold lives in Settings, never hardcoded inside screens. All calculations live in pure-Dart domain services, never in widgets.
- A feature is only complete after it is implemented and verified by automated tests.

## 2. Confirmed Defaults
- **Dates**: Whole calendar days only (`AppDate`, stored as ISO-8601 `YYYY-MM-DD`). Calendar arithmetic only; no millisecond math. Unknown dates show `"Not configured"`. Manual overrides retain `original_calculated_date` and `override_reason`.
- **UC Age & Spins**: Purchase date = age 0. Round 1 = age 16–25 (10 daily spins), Round 2 = age 41–50, Cutoff = age 60 ("Reload required"). New UC purchase creates a new active cycle and completes the previous active cycle without overwriting history.
- **Ultimate Event**: Default prefill 25th → 24th next month. Out-of-window calculated spin dates show a warning and allow manual override.
- **Return Event**: 7 inactive days (game rule) + 1-day safety buffer = 8 days working rule; 20-day active duration (activation day = day 1). Always overridable.
- **Purchase Gift**: User enters start/end dates (end-of-month prefill). Once per event per account.
- **UC Purchase**: Defaults 60 UC + 60 Purchase Gift + 60 Return = 180 UC. Cost auto-added to account investment.
- **Prime**: Simple expense entry adding to account investment.
- **Rewards**: Tier 16 spin 1 = 1 gem, 1 card, 1 grenade, 1 Molotov, 1 material; Tier 16 spin 10 = 1 gem, 1 card, 1 material; Tier 41 spin 1 & 10 = 1 gem, 1 card, 1 material; Spins 2–9 default none; all editable in Settings. Expected and actual rewards stored separately; duplicate actual rewards blocked.
- **Collections**: 7 separate ledger-backed counters: Mixed popularity, Popularity cards, Votes, Gems, Materials, Grenades, Molotovs. 1 vote = 1 vote. 1 card = 50,000 popularity (display setting only). Shorthand parser supports `1.25M`, `500K`.
- **Selling Cards**: Atomic transaction deducts cards, logs sale, adds income, updates Selling Balance (cumulative non-reversed card sales income). Reversal uses reversing entries; history is never deleted.
- **Finance**: Investment, Income, Net Profit, ROI % (`"N/A"` when investment = 0) per account, per mobile, and overall. Default currency PKR.
- **Notifications**: 12 local toggleable types, default reminder time `09:00` local time (configurable).

## 3. Build Phases (8 Short Verified Phases)
1. **Phase 1**: Scaffold, Theme, Navigation, SQLite Core (12 tables + migrations + indexes), Utilities (`AppDate`, `PopularityParser`), Settings Store & UI.
2. **Phase 2**: Pure-Dart Calculation Engine & Exhaustive Unit Tests.
3. **Phase 3**: Mobiles & Accounts CRUD (Single, Bulk Add, CSV Import with UID duplicate checks, drag-reorder, move-mobile).
4. **Phase 4**: UC Purchase Flow, Event Definitions & Calendar, Return Tracker & Purchase Priority.
5. **Phase 5**: Spin Task Manager, Expected/Actual Rewards, Out-of-Window Warnings, Advanced Filter & Sort.
6. **Phase 6**: Lazy-Loaded Account Detail, 7 Collection Counters, Atomic Card Sales & Reversals, Finance & Reports.
7. **Phase 7**: Local Notifications (12 types + permissions), Local & Google Drive Backup/Restore, Weekly Auto-Backup, CSV Exports.
8. **Phase 8**: SQL-Aggregated Dashboard, 400-Account Stress Benchmark, Full Verification & Release APK Build.
