import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../../core/utilities/ui_helpers.dart';
import '../../../accounts/domain/entities/account.dart';
import '../../../accounts/presentation/providers/accounts_provider.dart';
import '../../../mobiles/presentation/providers/mobiles_provider.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../data/repositories/sqlite_finance_repository.dart';
import '../providers/finance_providers.dart';

class FinanceScreen extends ConsumerWidget {
  const FinanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(overallFinanceSummaryProvider);
    final currency = ref.watch(settingsProvider).value?.currency ?? 'PKR';

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.menu),
            onPressed: () => Scaffold.maybeOf(context)?.openDrawer(),
          ),
          title: const Text('Finance'),
          actions: [
            IconButton(
              tooltip: 'Sold List',
              icon: const Icon(Icons.sell_outlined),
              onPressed: () => context.push(AppRoutes.sales),
            ),
            IconButton(
              tooltip: 'Reports',
              icon: const Icon(Icons.bar_chart_outlined),
              onPressed: () => context.push(AppRoutes.reports),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Ledger'),
              Tab(text: 'By Mobile'),
              Tab(text: 'By Account'),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'fab_finance',
          onPressed: () => _showAddTransactionSheet(context, ref, currency),
          icon: const Icon(Icons.add),
          label: const Text('Add Entry'),
        ),
        body: Column(
          children: [
            summaryAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (err, _) => Padding(
                padding: const EdgeInsets.all(12),
                child: Text('Error: $err'),
              ),
              data: (summary) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _Kpi(
                              'Investment',
                              '$currency ${summary.totalInvestment.toStringAsFixed(0)}',
                            ),
                            _Kpi(
                              'Income',
                              '$currency ${summary.totalIncome.toStringAsFixed(0)}',
                            ),
                            _Kpi(
                              'Selling Bal',
                              '$currency ${summary.sellingBalance.toStringAsFixed(0)}',
                            ),
                          ],
                        ),
                        const Divider(height: 18),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _Kpi(
                              'Net Profit',
                              '$currency ${summary.netProfit.toStringAsFixed(0)}',
                              valueColor: summary.netProfit >= 0
                                  ? context.statusColors.profitPositive
                                  : context.statusColors.profitNegative,
                            ),
                            _Kpi('ROI %', summary.roiDisplay),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _LedgerTab(currency: currency),
                  _BreakdownTab(
                    provider: financeByMobileProvider,
                    currency: currency,
                  ),
                  _BreakdownTab(
                    provider: financeByAccountProvider,
                    currency: currency,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAddTransactionSheet(
    BuildContext context,
    WidgetRef ref,
    String currency,
  ) async {
    final settings = ref.read(settingsProvider).value ?? AppSettings.defaults();
    final accounts = await ref.read(accountRepositoryProvider).queryAccounts(
          settings: settings,
          todayIso: AppDate.today().toIso(),
          limit: 500,
        );
    if (!context.mounted) return;

    String direction = 'expense';
    String category = 'prime';
    int? selectedAccountId =
        accounts.isNotEmpty ? accounts.first.account.id : null;
    AppDate date = AppDate.today();
    String paymentMethod = 'EasyPaisa';
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final categories = direction == 'expense'
              ? const [
                  ('prime', 'Prime'),
                  ('account_purchase', 'Account Purchase'),
                  ('other_expense', 'Other Expense'),
                ]
              : const [
                  ('other_income', 'Other Income (Gems / Misc)'),
                ];
          if (!categories.any((c) => c.$1 == category)) {
            category = categories.first.$1;
          }

          return Padding(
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
                    'Add Financial Entry',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'expense', label: Text('Expense')),
                      ButtonSegment(value: 'income', label: Text('Income')),
                    ],
                    selected: {direction},
                    onSelectionChanged: (sel) =>
                        setState(() => direction = sel.first),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: [
                      for (final c in categories)
                        DropdownMenuItem(value: c.$1, child: Text(c.$2)),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => category = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    initialValue: selectedAccountId,
                    decoration: const InputDecoration(
                      labelText: 'Account (Optional for general entries)',
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('General (No specific account)'),
                      ),
                      for (final AccountListItem a in accounts)
                        DropdownMenuItem<int?>(
                          value: a.account.id,
                          child: Text('${a.account.nickname} (${a.mobileName})'),
                        ),
                    ],
                    onChanged: (v) => setState(() => selectedAccountId = v),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amountCtrl,
                    decoration: InputDecoration(
                      labelText: 'Amount ($currency) *',
                    ),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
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
                    title: const Text('Date'),
                    subtitle: Text(date.formatDisplay()),
                    trailing: const Icon(Icons.calendar_today_outlined),
                    onTap: () async {
                      final p = await showDatePicker(
                        context: ctx,
                        initialDate: date.toDateTime(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (p != null) {
                        setState(() => date = AppDate.fromDateTime(p));
                      }
                    },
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
                        'Card',
                        'Other',
                      ])
                        ChoiceChip(
                          label: Text(m),
                          selected: paymentMethod == m,
                          onSelected: (_) =>
                              setState(() => paymentMethod = m),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Notes (Optional)'),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () async {
                        final amount = double.tryParse(amountCtrl.text.trim());
                        if (amount == null || amount < 0) return;
                        await ref
                            .read(financeRepositoryProvider)
                            .recordTransaction(
                              accountId: selectedAccountId,
                              date: date,
                              direction: direction,
                              category: category,
                              amount: amount,
                              paymentMethod: paymentMethod,
                              note: noteCtrl.text.trim(),
                            );
                        ref.read(dataRevisionProvider.notifier).bump();
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: const Text('Save Entry'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    disposeControllersLater([amountCtrl, noteCtrl]);
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value, {this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: valueColor,
              ),
        ),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _LedgerTab extends ConsumerWidget {
  const _LedgerTab({required this.currency});

  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final txsAsync = ref.watch(financeTransactionsProvider(null));
    return txsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (txs) {
        if (txs.isEmpty) {
          return const Center(child: Text('No financial entries recorded yet.'));
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          itemCount: txs.length,
          separatorBuilder: (_, _) => const SizedBox(height: 6),
          itemBuilder: (context, index) {
            final tx = txs[index];
            final isIncome = tx.direction == 'income';
            return Card(
              child: ListTile(
                dense: true,
                title: Text(
                  '${tx.categoryLabel}'
                  '${tx.accountNickname != null ? ' · ${tx.accountNickname}' : ''}',
                ),
                subtitle: Text(
                  '${tx.date.formatDisplay()}'
                  '${tx.paymentMethod != null ? ' · ${tx.paymentMethod}' : ''}'
                  '${tx.note != null ? '\n${tx.note}' : ''}',
                ),
                trailing: Text(
                  '${isIncome ? '+' : '-'}$currency ${tx.amount.toStringAsFixed(0)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: isIncome
                        ? context.statusColors.profitPositive
                        : context.statusColors.profitNegative,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _BreakdownTab extends ConsumerWidget {
  const _BreakdownTab({required this.provider, required this.currency});

  final FutureProvider<List<EntityFinanceBreakdown>> provider;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dataAsync = ref.watch(provider);
    return dataAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (rows) {
        if (rows.isEmpty) return const Center(child: Text('No data yet.'));
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          itemCount: rows.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final row = rows[index];
            final s = row.summary;
            return Card(
              child: ListTile(
                title: Text(row.title),
                subtitle: Text(
                  '${row.subtitle == null ? '' : '${row.subtitle} · '}'
                  'Inv: $currency ${s.totalInvestment.toStringAsFixed(0)} · '
                  'Inc: $currency ${s.totalIncome.toStringAsFixed(0)} · '
                  'ROI: ${s.roiDisplay}',
                ),
                trailing: Text(
                  '$currency ${s.netProfit.toStringAsFixed(0)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: s.netProfit >= 0
                        ? context.statusColors.profitPositive
                        : context.statusColors.profitNegative,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
