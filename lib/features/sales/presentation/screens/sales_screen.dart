import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../../core/utilities/ui_helpers.dart';
import '../../../finance/presentation/providers/finance_providers.dart';
import '../../../mobiles/presentation/providers/mobiles_provider.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../data/repositories/sqlite_sales_repository.dart';

class SalesScreen extends ConsumerWidget {
  const SalesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final salesAsync = ref.watch(allSalesProvider);
    final summaryAsync = ref.watch(overallFinanceSummaryProvider);
    final currency = ref.watch(settingsProvider).value?.currency ?? 'PKR';

    return Scaffold(
      appBar: AppBar(title: const Text('Sold Cards')),
      body: Column(
        children: [
          summaryAsync.whenOrNull(
                data: (summary) => Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                  child: Card(
                    child: ListTile(
                      leading: Icon(
                        Icons.sell_outlined,
                        color: context.statusColors.profitPositive,
                      ),
                      title: const Text('Selling Balance'),
                      trailing: Text(
                        '$currency ${summary.sellingBalance.toStringAsFixed(0)}',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: context.statusColors.profitPositive,
                            ),
                      ),
                    ),
                  ),
                ),
              ) ??
              const SizedBox.shrink(),
          Expanded(
            child: salesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
              data: (sales) {
                if (sales.isEmpty) {
                  return const Center(
                    child: Text(
                      'No card sales yet. Sell cards from any account\'s Collections & Cards tab.',
                      textAlign: TextAlign.center,
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: sales.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final sale = sales[index];
                    return _SaleCard(sale: sale, currency: currency);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SaleCard extends ConsumerWidget {
  const _SaleCard({required this.sale, required this.currency});

  final CardSaleRecord sale;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusColors = context.statusColors;
    final canReverse = !sale.isReversed && !sale.isReversalEntry;

    return Card(
      child: ListTile(
        title: Text(
          '${sale.accountNickname} · ${sale.cardsSold > 0 ? '${sale.cardsSold} card(s)' : 'Reversal (${sale.cardsSold})'}',
        ),
        subtitle: Text(
          '${sale.mobileName} · ${sale.date.formatDisplay()}'
          '${sale.customer == null ? '' : ' · Buyer: ${sale.customer}'}'
          '${sale.isReversed ? '\nReversed (history preserved)' : ''}'
          '${sale.note == null ? '' : '\n${sale.note}'}',
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${sale.totalPrice >= 0 ? '+' : ''}$currency ${sale.totalPrice.toStringAsFixed(0)}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: sale.totalPrice >= 0
                    ? statusColors.profitPositive
                    : statusColors.profitNegative,
              ),
            ),
            if (canReverse)
              InkWell(
                onTap: () => _confirmReverse(context, ref),
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Undo',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmReverse(BuildContext context, WidgetRef ref) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Undo Card Sale?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Creates a reversing entry that restores cards and deducts the income. '
              'Original history is never deleted.',
            ),
            const SizedBox(height: 10),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(labelText: 'Reason (Optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reverse Sale'),
          ),
        ],
      ),
    );

    if (ok == true) {
      try {
        await ref.read(salesRepositoryProvider).reverseSale(
              saleId: sale.id,
              reversalDate: AppDate.today(),
              reason: reasonCtrl.text.trim(),
            );
        ref.read(dataRevisionProvider.notifier).bump();
      } on AppException catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.message)),
          );
        }
      }
    }
    disposeControllersLater([reasonCtrl]);
  }
}
