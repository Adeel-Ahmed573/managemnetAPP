import 'package:flutter_test/flutter_test.dart';
import 'package:pubg_app/core/constants/app_constants.dart';
import 'package:pubg_app/core/services/date_engine.dart';
import 'package:pubg_app/core/utilities/app_date.dart';
import 'package:pubg_app/features/events/domain/services/purchase_gift_service.dart';
import 'package:pubg_app/features/events/domain/services/return_event_service.dart';
import 'package:pubg_app/features/events/domain/services/ultimate_event_service.dart';
import 'package:pubg_app/features/finance/domain/services/finance_service.dart';
import 'package:pubg_app/features/popularity/domain/services/collection_service.dart';
import 'package:pubg_app/features/rewards/domain/services/reward_service.dart';
import 'package:pubg_app/features/settings/domain/entities/app_settings.dart';
import 'package:pubg_app/features/uc_management/domain/services/purchase_priority_service.dart';
import 'package:pubg_app/features/uc_management/domain/services/uc_age_service.dart';
import 'package:pubg_app/features/ultimate_spins/domain/services/priority_service.dart';

void main() {
  final settings = AppSettings.defaults();
  const dateEngine = DateEngine();
  const ucAgeService = UcAgeService(dateEngine);
  const returnService = ReturnEventService(dateEngine);
  const purchaseGiftService = PurchaseGiftService(dateEngine);
  const ultimateService = UltimateEventService(dateEngine, ucAgeService);
  const rewardService = RewardService();
  const priorityService = PriorityService();
  const purchasePriorityService = PurchasePriorityService();
  const collectionService = CollectionService();
  const financeService = FinanceService();

  group('DateEngine edge cases', () {
    test('handles month/year rollovers, leap years, and override preservation', () {
      expect(dateEngine.endOfMonth(2024, 2), AppDate(2024, 2, 29));
      expect(dateEngine.endOfMonth(2025, 2), AppDate(2025, 2, 28));
      expect(dateEngine.addDays(AppDate(2024, 2, 28), 1), AppDate(2024, 2, 29));
      expect(dateEngine.addDays(AppDate(2025, 2, 28), 1), AppDate(2025, 3, 1));
      expect(dateEngine.addDays(AppDate(2026, 12, 31), 16), AppDate(2027, 1, 16));

      final unconfigured = dateEngine.resolve(calculatedDate: null);
      expect(unconfigured.isConfigured, isFalse);
      expect(unconfigured.displayText, 'Not configured');

      final overridden = dateEngine.resolve(
        calculatedDate: AppDate(2026, 5, 10),
        overrideDate: AppDate(2026, 5, 12),
        overrideReason: 'Event delayed by 2 days',
      );
      expect(overridden.isOverridden, isTrue);
      expect(overridden.originalCalculatedDate, AppDate(2026, 5, 10));
      expect(overridden.effectiveDate, AppDate(2026, 5, 12));
      expect(overridden.overrideReason, 'Event delayed by 2 days');
    });
  });

  group('UcAgeService (16-day, 41-day, 60-day cutoff, 10-spin rounds)', () {
    test('purchase date is age 0; Round 1 = days 16..25, Round 2 = days 41..50, cutoff = 60', () {
      final purchase = AppDate(2026, 1, 1);

      expect(ucAgeService.calculateAge(purchase, purchase), 0);
      expect(ucAgeService.roundStartAge(1, settings), 16);
      expect(ucAgeService.roundEndAge(1, settings), 25);
      expect(ucAgeService.roundStartAge(2, settings), 41);
      expect(ucAgeService.roundEndAge(2, settings), 50);

      // Spin 1 and Spin 10 of Round 1
      expect(
        ucAgeService.spinDateFor(
          purchaseDate: purchase,
          round: 1,
          spinNumber: 1,
          settings: settings,
        ),
        AppDate(2026, 1, 17), // Jan 1 + 16
      );
      expect(
        ucAgeService.spinDateFor(
          purchaseDate: purchase,
          round: 1,
          spinNumber: 10,
          settings: settings,
        ),
        AppDate(2026, 1, 26), // Jan 1 + 25 (last day of 10-day round)
      );

      // Spin 1 and Spin 10 of Round 2
      expect(
        ucAgeService.spinDateFor(
          purchaseDate: purchase,
          round: 2,
          spinNumber: 1,
          settings: settings,
        ),
        AppDate(2026, 2, 11), // Jan 1 + 41
      );
      expect(
        ucAgeService.spinDateFor(
          purchaseDate: purchase,
          round: 2,
          spinNumber: 10,
          settings: settings,
        ),
        AppDate(2026, 2, 20), // Jan 1 + 50
      );

      // Stage transitions including 60-day cutoff
      expect(
        ucAgeService
            .evaluate(
              purchaseDate: purchase,
              today: purchase.addDays(15),
              settings: settings,
            )
            .stage,
        UcAgeStage.preRound1,
      );
      expect(
        ucAgeService
            .evaluate(
              purchaseDate: purchase,
              today: purchase.addDays(16),
              settings: settings,
            )
            .stage,
        UcAgeStage.round1Active,
      );
      expect(
        ucAgeService
            .evaluate(
              purchaseDate: purchase,
              today: purchase.addDays(41),
              settings: settings,
            )
            .stage,
        UcAgeStage.round2Active,
      );
      final cutoffEval = ucAgeService.evaluate(
        purchaseDate: purchase,
        today: purchase.addDays(60),
        settings: settings,
      );
      expect(cutoffEval.stage, UcAgeStage.reloadRequired);
      expect(cutoffEval.reloadRequired, isTrue);
    });

    test('handles purchase on last day of month across leap and non-leap February', () {
      // Leap year: Jan 31, 2024 + 41 days = Mar 12, 2024 (Feb has 29 days)
      final leapPurchase = AppDate(2024, 1, 31);
      expect(
        ucAgeService.spinDateFor(
          purchaseDate: leapPurchase,
          round: 2,
          spinNumber: 1,
          settings: settings,
        ),
        AppDate(2024, 3, 12),
      );

      // Non-leap year: Jan 31, 2025 + 41 days = Mar 13, 2025 (Feb has 28 days)
      final nonLeapPurchase = AppDate(2025, 1, 31);
      expect(
        ucAgeService.spinDateFor(
          purchaseDate: nonLeapPurchase,
          round: 2,
          spinNumber: 1,
          settings: settings,
        ),
        AppDate(2025, 3, 13),
      );
    });
  });

  group('ReturnEventService', () {
    test('never assumes inactivity when lastActiveDate is null', () {
      final result = returnService.evaluate(
        today: AppDate(2026, 3, 10),
        settings: settings,
      );
      expect(result.status, ReturnEventStatus.notConfigured);
      expect(result.activationDate.displayText, 'Not configured');
    });

    test('calculates 7-day in-game rule, +1 buffer working date, and 20-day duration', () {
      final lastActive = AppDate(2026, 1, 1); // day 0

      // Day 7 inactive (Jan 8) -> still waiting
      final onDay7 = returnService.evaluate(
        today: AppDate(2026, 1, 8),
        settings: settings,
        lastActiveDate: lastActive,
      );
      expect(onDay7.inGameActivationDate, AppDate(2026, 1, 9));
      expect(onDay7.workingActivationDate, AppDate(2026, 1, 10));
      expect(onDay7.status, ReturnEventStatus.waitingInactive);

      // Jan 9 -> eligible in-game, inside 1-day safety buffer
      final onInGameDay = returnService.evaluate(
        today: AppDate(2026, 1, 9),
        settings: settings,
        lastActiveDate: lastActive,
      );
      expect(onInGameDay.status, ReturnEventStatus.eligibleInGame);

      // Jan 10 -> ready to activate on working date
      final onWorkingDay = returnService.evaluate(
        today: AppDate(2026, 1, 10),
        settings: settings,
        lastActiveDate: lastActive,
      );
      expect(onWorkingDay.status, ReturnEventStatus.readyToActivate);

      // Confirmed activation on Jan 10: day 1 = Jan 10, day 20 = Jan 29
      final activeDay1 = returnService.evaluate(
        today: AppDate(2026, 1, 10),
        settings: settings,
        lastActiveDate: lastActive,
        actualActivationDate: AppDate(2026, 1, 10),
      );
      expect(activeDay1.status, ReturnEventStatus.active);
      expect(activeDay1.expiryDate.effectiveDate, AppDate(2026, 1, 29));
      expect(activeDay1.daysRemainingActive, 20);

      // Expiring soon on Jan 27 (3 days left: 27, 28, 29)
      final expiringSoon = returnService.evaluate(
        today: AppDate(2026, 1, 27),
        settings: settings,
        lastActiveDate: lastActive,
        actualActivationDate: AppDate(2026, 1, 10),
      );
      expect(expiringSoon.status, ReturnEventStatus.expiringSoon);
      expect(expiringSoon.daysRemainingActive, 3);

      // Expired on Jan 30
      final expired = returnService.evaluate(
        today: AppDate(2026, 1, 30),
        settings: settings,
        lastActiveDate: lastActive,
        actualActivationDate: AppDate(2026, 1, 10),
      );
      expect(expired.status, ReturnEventStatus.expired);
      expect(expired.daysRemainingActive, 0);
    });

    test('manual override keeps originalCalculatedDate', () {
      final eval = returnService.evaluate(
        today: AppDate(2026, 1, 12),
        settings: settings,
        lastActiveDate: AppDate(2026, 1, 1),
        actualActivationDate: AppDate(2026, 1, 11),
        actualExpiryDate: AppDate(2026, 2, 1),
        overrideReason: 'In-game timer showed Feb 1',
      );
      expect(eval.activationDate.originalCalculatedDate, AppDate(2026, 1, 10));
      expect(eval.activationDate.effectiveDate, AppDate(2026, 1, 11));
      expect(eval.expiryDate.originalCalculatedDate, AppDate(2026, 1, 30));
      expect(eval.expiryDate.effectiveDate, AppDate(2026, 2, 1));
    });
  });

  group('PurchaseGiftService & PurchasePriorityService', () {
    test('suggests end-of-month prefill and handles missing dates & received state', () {
      final prefillFebLeap = purchaseGiftService.suggestEndOfMonthPrefill(
        AppDate(2024, 2, 10),
      );
      expect(prefillFebLeap.endDate, AppDate(2024, 2, 29));
      expect(prefillFebLeap.startDate, AppDate(2024, 2, 25));

      final noneConfigured = purchaseGiftService.evaluate(
        today: AppDate(2026, 3, 28),
        configuredEvents: const [],
        receivedEventIds: const {},
      );
      expect(noneConfigured.status, PurchaseGiftStatus.notConfigured);

      final window = EventWindow(
        id: 7,
        startDate: AppDate(2026, 3, 26),
        endDate: AppDate(2026, 3, 31),
      );

      final active = purchaseGiftService.evaluate(
        today: AppDate(2026, 3, 27),
        configuredEvents: [window],
        receivedEventIds: const {},
      );
      expect(active.status, PurchaseGiftStatus.active);

      final endingSoon = purchaseGiftService.evaluate(
        today: AppDate(2026, 3, 30),
        configuredEvents: [window],
        receivedEventIds: const {},
      );
      expect(endingSoon.status, PurchaseGiftStatus.endingSoon);

      final received = purchaseGiftService.evaluate(
        today: AppDate(2026, 3, 28),
        configuredEvents: [window],
        receivedEventIds: const {7},
      );
      expect(received.status, PurchaseGiftStatus.alreadyReceived);
    });

    test('prioritizes "Purchase UC now" when both Purchase Gift and Return are active', () {
      final gift = purchaseGiftService.evaluate(
        today: AppDate(2026, 1, 20),
        configuredEvents: [
          EventWindow(
            id: 1,
            startDate: AppDate(2026, 1, 18),
            endDate: AppDate(2026, 1, 25),
          ),
        ],
        receivedEventIds: const {},
      );
      final ret = returnService.evaluate(
        today: AppDate(2026, 1, 20),
        settings: settings,
        actualActivationDate: AppDate(2026, 1, 10),
      );

      final result = purchasePriorityService.evaluate(
        purchaseGift: gift,
        returnEvent: ret,
      );
      expect(result.status, PurchasePriorityStatus.purchaseUcNow);
      expect(result.status.label, 'Purchase UC now');
    });
  });

  group('UltimateEventService', () {
    test('defaults 25th to 24th next month including year rollover and warns when out of window', () {
      final decWindow = ultimateService.suggestDefaultWindow(2026, 12, settings);
      expect(decWindow.startDate, AppDate(2026, 12, 25));
      expect(decWindow.endDate, AppDate(2027, 1, 24));

      // Purchase on Jan 1, 2026 -> Round 1 spins Jan 17..26, Round 2 Feb 11..20.
      // Enter an Ultimate window only covering Jan 20..Feb 15.
      final schedule = ultimateService.generateCycleSchedule(
        purchaseDate: AppDate(2026, 1, 1),
        settings: settings,
        ultimateWindows: [
          EventWindow(
            id: 1,
            startDate: AppDate(2026, 1, 20),
            endDate: AppDate(2026, 2, 15),
          ),
        ],
      );
      expect(schedule.length, 20);
      // Spin 1 (Jan 17) is outside window -> flagged with warning, NOT shifted!
      expect(schedule.first.calculatedDate, AppDate(2026, 1, 17));
      expect(schedule.first.outsideUltimateWindow, isTrue);
      expect(schedule.first.warningMessage, isNotNull);

      // Spin 4 (Jan 20) is inside window
      expect(schedule[3].calculatedDate, AppDate(2026, 1, 20));
      expect(schedule[3].outsideUltimateWindow, isFalse);
    });
  });

  group('RewardService & PriorityService', () {
    test('returns configured rewards for tiers 16, 41, 60 and spins 2..9', () {
      expect(
        rewardService.expectedForTierAge(
          tierAge: 16,
          spinNumber: 1,
          settings: settings,
        ),
        const RewardBundle(
          gems: 1,
          cards: 1,
          grenades: 1,
          molotovs: 1,
          materials: 1,
        ),
      );
      expect(
        rewardService.expectedForTierAge(
          tierAge: 16,
          spinNumber: 10,
          settings: settings,
        ),
        const RewardBundle(gems: 1, cards: 1, materials: 1),
      );
      for (int s = 2; s <= 9; s++) {
        expect(
          rewardService.expectedForTierAge(
            tierAge: 16,
            spinNumber: s,
            settings: settings,
          ),
          RewardBundle.zero,
        );
      }
      expect(
        rewardService.expectedForTierAge(
          tierAge: 41,
          spinNumber: 1,
          settings: settings,
        ),
        const RewardBundle(gems: 1, cards: 1, materials: 1),
      );
      expect(
        rewardService.expectedForTierAge(
          tierAge: 60,
          spinNumber: 1,
          settings: settings,
        ),
        RewardBundle.zero,
      );
    });

    test('prioritizes 41-day tier highest and excludes completed or cutoff spins', () {
      final tier41 = priorityService.score(
        const SpinPriorityInput(
          ucAge: 45,
          spinStatus: SpinTaskStatus.ready,
          hasExpectedReward: true,
          ultimateAvailable: true,
          daysUntilUltimateEnd: 2,
        ),
        settings,
      );
      final tier16 = priorityService.score(
        const SpinPriorityInput(
          ucAge: 16,
          spinStatus: SpinTaskStatus.ready,
          hasExpectedReward: true,
          ultimateAvailable: true,
          daysUntilUltimateEnd: 2,
        ),
        settings,
      );
      final completed = priorityService.score(
        const SpinPriorityInput(
          ucAge: 45,
          spinStatus: SpinTaskStatus.completed,
          hasExpectedReward: true,
          ultimateAvailable: true,
        ),
        settings,
      );
      final cutoff = priorityService.score(
        const SpinPriorityInput(
          ucAge: 60,
          spinStatus: SpinTaskStatus.ready,
          hasExpectedReward: false,
          ultimateAvailable: true,
        ),
        settings,
      );

      expect(tier41.eligibleForPriorityList, isTrue);
      expect(tier41.score, greaterThan(tier16.score));
      expect(completed.eligibleForPriorityList, isFalse);
      expect(completed.score, 0);
      expect(cutoff.eligibleForPriorityList, isFalse);
      expect(cutoff.score, 0);
    });
  });

  group('CollectionService & FinanceService', () {
    test('keeps all 7 counters separate, 1 vote = 1 vote, computes card value display', () {
      final totals = collectionService.sumTransactions(const [
        CollectionLedgerEntry(counter: CollectionCounters.mixedPop, amount: 1250000),
        CollectionLedgerEntry(counter: CollectionCounters.cards, amount: 5),
        CollectionLedgerEntry(counter: CollectionCounters.cards, amount: -2),
        CollectionLedgerEntry(counter: CollectionCounters.votes, amount: 12),
        CollectionLedgerEntry(counter: CollectionCounters.gems, amount: 4),
        CollectionLedgerEntry(counter: CollectionCounters.materials, amount: 3),
        CollectionLedgerEntry(counter: CollectionCounters.grenades, amount: 2),
        CollectionLedgerEntry(counter: CollectionCounters.molotovs, amount: 1),
      ]);

      expect(totals.mixedPopularity, 1250000);
      expect(totals.popularityCards, 3);
      expect(totals.votes, 12);
      expect(totals.gems, 4);
      expect(totals.materials, 3);
      expect(totals.grenades, 2);
      expect(totals.molotovs, 1);
      expect(
        collectionService.cardPopularityDisplayValue(
          totals.popularityCards,
          settings,
        ),
        150000,
      );
    });

    test('computes investment, income, profit, ROI %, zero investment N/A, and negative profit', () {
      // Zero investment -> ROI = "N/A" (no divide by zero)
      final zeroInv = financeService.summarize(const [
        FinancialEntry(direction: 'income', category: 'card_sale', amount: 500),
      ]);
      expect(zeroInv.totalInvestment, 0);
      expect(zeroInv.totalIncome, 500);
      expect(zeroInv.sellingBalance, 500);
      expect(zeroInv.netProfit, 500);
      expect(zeroInv.roiPercent, isNull);
      expect(zeroInv.roiDisplay, 'N/A');

      // Positive profit
      final positive = financeService.summarize(const [
        FinancialEntry(direction: 'expense', category: 'uc_purchase', amount: 1000),
        FinancialEntry(direction: 'expense', category: 'prime', amount: 500),
        FinancialEntry(direction: 'income', category: 'card_sale', amount: 2250),
      ]);
      expect(positive.totalInvestment, 1500);
      expect(positive.totalIncome, 2250);
      expect(positive.sellingBalance, 2250);
      expect(positive.netProfit, 750);
      expect(positive.roiPercent, closeTo(50.0, 0.001));
      expect(positive.roiDisplay, '+50.0%');

      // Negative profit with a sale reversal
      final negative = financeService.summarize(const [
        FinancialEntry(direction: 'expense', category: 'uc_purchase', amount: 2000),
        FinancialEntry(direction: 'income', category: 'card_sale', amount: 1500),
        FinancialEntry(
          direction: 'income',
          category: 'card_sale_reversal',
          amount: -500,
        ),
      ]);
      expect(negative.totalInvestment, 2000);
      expect(negative.totalIncome, 1000);
      expect(negative.sellingBalance, 1000);
      expect(negative.netProfit, -1000);
      expect(negative.roiPercent, closeTo(-50.0, 0.001));
      expect(negative.roiDisplay, '-50.0%');
    });
  });
}
