import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../../core/utilities/popularity_parser.dart';
import '../../../../core/utilities/ui_helpers.dart';
import '../../../events/domain/entities/event_models.dart';
import '../../../events/presentation/providers/events_provider.dart';
import '../../../finance/presentation/providers/finance_providers.dart';
import '../../../mobiles/presentation/providers/mobiles_provider.dart';
import '../../../popularity/domain/services/collection_service.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../uc_management/domain/services/uc_age_service.dart';
import '../../../uc_management/presentation/widgets/uc_purchase_sheet.dart';
import '../../../ultimate_spins/presentation/providers/spins_provider.dart';
import '../../../ultimate_spins/presentation/screens/spins_screen.dart';
import '../../domain/entities/account.dart';
import '../providers/accounts_provider.dart';

final _accountDetailProvider =
    FutureProvider.family<Account?, int>((ref, accountId) async {
  ref.watch(dataRevisionProvider);
  return ref.watch(accountRepositoryProvider).getAccountById(accountId);
});

/// Lazy-loaded Account Detail screen (Section 6).
/// Each tab loads its own SQL data on demand rather than all at once.
class AccountDetailScreen extends ConsumerWidget {
  const AccountDetailScreen({super.key, required this.accountId});

  final int accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accAsync = ref.watch(_accountDetailProvider(accountId));

    return accAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Account')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('Account')),
        body: Center(child: Text('Error: $err')),
      ),
      data: (account) {
        if (account == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Account')),
            body: const Center(child: Text('Account not found.')),
          );
        }

        return DefaultTabController(
          length: 5,
          child: Scaffold(
            appBar: AppBar(
              title: Text(account.nickname),
              actions: [
                IconButton(
                  tooltip: 'Edit Account',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () =>
                      context.push('/accounts/${account.id}/edit'),
                ),
              ],
              bottom: const TabBar(
                isScrollable: true,
                tabs: [
                  Tab(text: 'UC & Info'),
                  Tab(text: 'Collections & Cards'),
                  Tab(text: 'Spins'),
                  Tab(text: 'Events'),
                  Tab(text: 'Finance'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                _UcAndInfoTab(account: account),
                _CollectionsAndCardsTab(account: account),
                _AccountSpinsTab(accountId: account.id),
                _AccountEventsTab(account: account),
                _AccountFinanceTab(account: account),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _UcAndInfoTab extends ConsumerWidget {
  const _UcAndInfoTab({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cyclesAsync = ref.watch(accountUcCyclesProvider(account.id));
    final defsAsync = ref.watch(eventDefinitionsProvider);
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults();
    final today = AppDate.today();
    const ucAgeService = UcAgeService();

    final activeGift = defsAsync.value?.cast<EventDefinition?>().firstWhere(
          (d) =>
              d != null &&
              d.type == 'purchase_gift' &&
              today.isOnOrAfter(d.startDate) &&
              today.isOnOrBefore(d.endDate),
          orElse: () => null,
        );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account.nickname,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    if (account.accountNumber != null)
                      'No: ${account.accountNumber}',
                    if (account.pubgUid != null) 'UID: ${account.pubgUid}',
                    if (account.level != null) 'Lv ${account.level}',
                    account.category,
                    account.status,
                  ].join(' · '),
                ),
                if (account.notes != null && account.notes!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Notes: ${account.notes}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => showUcPurchaseSheet(
            context,
            accountId: account.id,
            accountName: account.nickname,
            activePurchaseGift: activeGift,
          ),
          icon: const Icon(Icons.add_shopping_cart),
          label: const Text('Record New UC Purchase'),
        ),
        const SizedBox(height: 16),
        Text('UC Cycles History', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        cyclesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Text('Error: $err'),
          data: (cycles) {
            if (cycles.isEmpty) {
              return const Card(
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text('No UC cycles recorded yet. Purchase date: Not configured.'),
                ),
              );
            }
            return Column(
              children: [
                for (final c in cycles)
                  Builder(
                    builder: (context) {
                      final eval = ucAgeService.evaluate(
                        purchaseDate: c.purchaseDate,
                        today: today,
                        settings: settings,
                      );
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text(
                            '${c.totalUc} UC (${c.quantity}+${c.giftUc}+${c.returnUc})',
                          ),
                          subtitle: Text(
                            'Purchased: ${c.purchaseDate.formatDisplay()} · '
                            'Age ${eval.ageDays}d · Status: ${c.status}'
                            '${c.costAmount != null ? '\nCost: ${settings.currency} ${c.costAmount!.toStringAsFixed(0)} (${c.paymentMethod ?? "—"})' : ''}',
                          ),
                          trailing: eval.reloadRequired && c.status == 'active'
                              ? Chip(
                                  label: const Text('Reload'),
                                  backgroundColor: context.statusColors.danger
                                      .withValues(alpha: 0.16),
                                )
                              : null,
                        ),
                      );
                    },
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _CollectionsAndCardsTab extends ConsumerWidget {
  const _CollectionsAndCardsTab({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final totalsAsync = ref.watch(accountCollectionTotalsProvider(account.id));
    final historyAsync = ref.watch(accountCollectionHistoryProvider(account.id));
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults();
    const colService = CollectionService();

    return totalsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (totals) {
        final cardPopValue = colService.cardPopularityDisplayValue(
          totals.popularityCards,
          settings,
        );

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Dedicated Cards section with Sell button (Section 2.10 & Section 6)
            Card(
              color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.35),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Popularity Cards',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${totals.popularityCards} card${totals.popularityCards == 1 ? '' : 's'}',
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            'Card value display: ${PopularityParser.formatFull(cardPopValue)} pop',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: totals.popularityCards > 0
                          ? () => _showSellCardsSheet(
                                context,
                                ref,
                                availableCards: totals.popularityCards,
                                currency: settings.currency,
                              )
                          : null,
                      icon: const Icon(Icons.sell_outlined, size: 18),
                      label: const Text('Sell Cards'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  'All 7 Separate Counters',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => _showAdjustCounterDialog(context, ref),
                  icon: const Icon(Icons.tune, size: 18),
                  label: const Text('Adjust'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.3,
              children: [
                for (final counter in CollectionCounters.all)
                  Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _showAdjustCounterDialog(
                        context,
                        ref,
                        initialCounter: counter,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              CollectionCounters.labelOf(counter),
                              style: Theme.of(context).textTheme.bodySmall,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              counter == CollectionCounters.mixedPop
                                  ? '${PopularityParser.formatCompact(totals[counter])} (${PopularityParser.formatFull(totals[counter])})'
                                  : PopularityParser.formatFull(totals[counter]),
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Transaction History',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            historyAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Text('Error: $err'),
              data: (txs) {
                if (txs.isEmpty) {
                  return const Text('No collection transactions yet.');
                }
                return Column(
                  children: [
                    for (final tx in txs)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${CollectionCounters.labelOf(tx.counter)} (${tx.type})',
                        ),
                        subtitle: Text(
                          '${tx.date.formatDisplay()}${tx.note == null ? '' : ' · ${tx.note}'}',
                        ),
                        trailing: Text(
                          '${tx.amount >= 0 ? '+' : ''}${PopularityParser.formatFull(tx.amount)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: tx.amount >= 0
                                ? context.statusColors.profitPositive
                                : context.statusColors.profitNegative,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _showAdjustCounterDialog(
    BuildContext context,
    WidgetRef ref, {
    String? initialCounter,
  }) async {
    String counter = initialCounter ?? CollectionCounters.mixedPop;
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    AppDate date = AppDate.today();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Manual Counter Adjustment'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: counter,
                  decoration: const InputDecoration(labelText: 'Counter'),
                  items: [
                    for (final c in CollectionCounters.all)
                      DropdownMenuItem(
                        value: c,
                        child: Text(CollectionCounters.labelOf(c)),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => counter = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  decoration: InputDecoration(
                    labelText: 'Delta (+/-)',
                    hintText: counter == CollectionCounters.mixedPop
                        ? 'e.g. 500K, 1.25M, -200K'
                        : 'e.g. 5 or -1',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Reason / Note'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (PopularityParser.tryParse(amountCtrl.text) == null) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      final delta = PopularityParser.tryParse(amountCtrl.text) ?? 0;
      if (delta != 0) {
        await ref.read(collectionRepositoryProvider).addManualAdjustment(
              accountId: account.id,
              counter: counter,
              delta: delta,
              date: date,
              note: noteCtrl.text.trim(),
            );
        ref.read(dataRevisionProvider.notifier).bump();
      }
    }
    disposeControllersLater([amountCtrl, noteCtrl]);
  }

  Future<void> _showSellCardsSheet(
    BuildContext context,
    WidgetRef ref, {
    required int availableCards,
    required String currency,
  }) async {
    final cardsCtrl = TextEditingController(text: '1');
    final priceCtrl = TextEditingController();
    final customerCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    AppDate saleDate = AppDate.today();
    String paymentMethod = 'Cash';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sell Popularity Cards · ${account.nickname}',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  'Available: $availableCards card(s). One transaction deducts cards, records sale, and adds income.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: cardsCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Cards Sold *'),
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: priceCtrl,
                        decoration: InputDecoration(
                          labelText: 'Total Price ($currency) *',
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: Theme.of(ctx).colorScheme.outlineVariant,
                    ),
                  ),
                  title: const Text('Sale Date'),
                  subtitle: Text(saleDate.formatDisplay()),
                  trailing: const Icon(Icons.calendar_today_outlined),
                  onTap: () async {
                    final p = await showDatePicker(
                      context: ctx,
                      initialDate: saleDate.toDateTime(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (p != null) {
                      setState(() => saleDate = AppDate.fromDateTime(p));
                    }
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: customerCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Customer / Buyer (Optional)',
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final m in const [
                      'Cash',
                      'EasyPaisa',
                      'JazzCash',
                      'Bank',
                      'Other',
                    ])
                      ChoiceChip(
                        label: Text(m),
                        selected: paymentMethod == m,
                        onSelected: (_) => setState(() => paymentMethod = m),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Note (Optional)'),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () async {
                      final qty = int.tryParse(cardsCtrl.text.trim()) ?? 0;
                      final price = double.tryParse(priceCtrl.text.trim());
                      if (qty <= 0 || price == null || price < 0) return;
                      try {
                        await ref.read(salesRepositoryProvider).sellCards(
                              accountId: account.id,
                              cardsSold: qty,
                              totalPrice: price,
                              date: saleDate,
                              customer: customerCtrl.text.trim(),
                              paymentMethod: paymentMethod,
                              note: noteCtrl.text.trim(),
                            );
                        ref.read(dataRevisionProvider.notifier).bump();
                        if (ctx.mounted) Navigator.pop(ctx);
                      } on AppException catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text(e.message)),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.check),
                    label: const Text('Confirm Card Sale'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    disposeControllersLater([cardsCtrl, priceCtrl, customerCtrl, noteCtrl]);
  }
}

class _AccountSpinsTab extends ConsumerWidget {
  const _AccountSpinsTab({required this.accountId});

  final int accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spinsAsync = ref.watch(accountSpinsProvider(accountId));
    return spinsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (spins) {
        if (spins.isEmpty) {
          return const Center(
            child: Text('No spins scheduled yet. Add a UC purchase first.'),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: spins.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (_, idx) => SpinTaskCard(spin: spins[idx]),
        );
      },
    );
  }
}

class _AccountEventsTab extends ConsumerWidget {
  const _AccountEventsTab({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trackersAsync = ref.watch(returnTrackersProvider);
    final defsAsync = ref.watch(eventDefinitionsProvider);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        trackersAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Text('Error: $err'),
          data: (trackers) {
            final item = trackers
                .cast<ReturnTrackerItem?>()
                .firstWhere((t) => t?.accountId == account.id, orElse: () => null);
            final eval = item?.evaluation;
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Return Event Status',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Last active: ${item?.record?.lastActiveDate?.formatDisplay() ?? 'Not configured'}\n'
                      'Working activation: ${eval?.workingActivationDate?.formatDisplay() ?? 'Not configured'}\n'
                      'Expiry: ${eval?.expiryDate.displayText ?? 'Not configured'}'
                      '${eval?.daysRemainingActive != null ? ' (${eval!.daysRemainingActive}d left)' : ''}',
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        Text(
          'Purchase Gift Events',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 6),
        defsAsync.when(
          loading: () => const SizedBox.shrink(),
          error: (err, _) => Text('Error: $err'),
          data: (defs) {
            final gifts = defs.where((d) => d.type == 'purchase_gift').toList();
            if (gifts.isEmpty) {
              return const Text('No Purchase Gift events configured.');
            }
            return FutureBuilder<Set<int>>(
              future: ref
                  .watch(eventRepositoryProvider)
                  .getReceivedPurchaseGiftIds(account.id),
              builder: (context, snap) {
                final received = snap.data ?? const <int>{};
                return Column(
                  children: [
                    for (final g in gifts)
                      SwitchListTile(
                        title: Text(
                          '${g.startDate.formatDisplay()} → ${g.endDate.formatDisplay()}',
                        ),
                        subtitle: Text(
                          received.contains(g.id)
                              ? 'Already received'
                              : 'Not received yet',
                        ),
                        value: received.contains(g.id),
                        onChanged: (val) async {
                          await ref
                              .read(eventRepositoryProvider)
                              .setPurchaseGiftReceived(
                                accountId: account.id,
                                eventDefinitionId: g.id,
                                received: val,
                              );
                          ref.read(dataRevisionProvider.notifier).bump();
                        },
                      ),
                  ],
                );
              },
            );
          },
        ),
      ],
    );
  }
}

class _AccountFinanceTab extends ConsumerWidget {
  const _AccountFinanceTab({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(accountFinanceSummaryProvider(account.id));
    final txsAsync = ref.watch(financeTransactionsProvider(account.id));
    final currency =
        ref.watch(settingsProvider).value?.currency ?? 'PKR';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        summaryAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Text('Error: $err'),
          data: (summary) => Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Wrap(
                spacing: 16,
                runSpacing: 10,
                children: [
                  _FinStat('Investment', '$currency ${summary.totalInvestment.toStringAsFixed(0)}'),
                  _FinStat('Income', '$currency ${summary.totalIncome.toStringAsFixed(0)}'),
                  _FinStat('Selling Bal', '$currency ${summary.sellingBalance.toStringAsFixed(0)}'),
                  _FinStat(
                    'Net Profit',
                    '$currency ${summary.netProfit.toStringAsFixed(0)}',
                    color: summary.netProfit >= 0
                        ? context.statusColors.profitPositive
                        : context.statusColors.profitNegative,
                  ),
                  _FinStat('ROI', summary.roiDisplay),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        txsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => Text('Error: $err'),
          data: (txs) {
            if (txs.isEmpty) return const Text('No financial transactions yet.');
            return Column(
              children: [
                for (final tx in txs)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(tx.categoryLabel),
                    subtitle: Text(
                      '${tx.date.formatDisplay()}${tx.note == null ? '' : ' · ${tx.note}'}',
                    ),
                    trailing: Text(
                      '${tx.direction == 'income' ? '+' : '-'}$currency ${tx.amount.toStringAsFixed(0)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: tx.direction == 'income'
                            ? context.statusColors.profitPositive
                            : context.statusColors.profitNegative,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FinStat extends StatelessWidget {
  const _FinStat(this.label, this.value, {this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Text(
          value,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: color,
              ),
        ),
      ],
    );
  }
}
