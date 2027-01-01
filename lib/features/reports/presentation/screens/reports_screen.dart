import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../../core/utilities/popularity_parser.dart';
import '../../../finance/presentation/providers/finance_providers.dart';
import '../../../settings/presentation/providers/settings_provider.dart';

enum _ReportPreset { daily, monthly, custom }

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  _ReportPreset _preset = _ReportPreset.monthly;
  late AppDate _from;
  late AppDate _to;

  @override
  void initState() {
    super.initState();
    _applyPreset(_ReportPreset.monthly);
  }

  void _applyPreset(_ReportPreset preset) {
    final today = AppDate.today();
    _preset = preset;
    if (preset == _ReportPreset.daily) {
      _from = today;
      _to = today;
    } else if (preset == _ReportPreset.monthly) {
      _from = AppDate(today.year, today.month, 1);
      _to = AppDate.endOfMonth(today.year, today.month);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reportAsync = ref.watch(periodReportProvider(ReportRange(_from, _to)));
    final currency = ref.watch(settingsProvider).value?.currency ?? 'PKR';

    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<_ReportPreset>(
            segments: const [
              ButtonSegment(value: _ReportPreset.daily, label: Text('Daily')),
              ButtonSegment(
                value: _ReportPreset.monthly,
                label: Text('Monthly'),
              ),
              ButtonSegment(value: _ReportPreset.custom, label: Text('Custom')),
            ],
            selected: {_preset},
            onSelectionChanged: (sel) async {
              final next = sel.first;
              if (next == _ReportPreset.custom) {
                final range = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2035),
                  initialDateRange: DateTimeRange(
                    start: _from.toDateTime(),
                    end: _to.toDateTime(),
                  ),
                );
                if (range != null) {
                  setState(() {
                    _preset = _ReportPreset.custom;
                    _from = AppDate.fromDateTime(range.start);
                    _to = AppDate.fromDateTime(range.end);
                  });
                }
              } else {
                setState(() => _applyPreset(next));
              }
            },
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              '${_from.formatDisplay()} — ${_to.formatDisplay()}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 12),
          reportAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Text('Error: $err'),
            data: (data) {
              final f = data.finance;
              final c = data.collections;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Finance Summary',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        children: [
                          _ReportRow(
                            'Total Investment',
                            '$currency ${f.totalInvestment.toStringAsFixed(0)}',
                          ),
                          _ReportRow(
                            'Total Income',
                            '$currency ${f.totalIncome.toStringAsFixed(0)}',
                          ),
                          _ReportRow(
                            'Selling Balance',
                            '$currency ${f.sellingBalance.toStringAsFixed(0)}',
                          ),
                          const Divider(height: 16),
                          _ReportRow(
                            'Net Profit',
                            '$currency ${f.netProfit.toStringAsFixed(0)}',
                            color: f.netProfit >= 0
                                ? context.statusColors.profitPositive
                                : context.statusColors.profitNegative,
                          ),
                          _ReportRow('ROI %', f.roiDisplay),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Collections Net Change',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        children: [
                          for (final counter in CollectionCounters.all)
                            _ReportRow(
                              CollectionCounters.labelOf(counter),
                              PopularityParser.formatFull(c[counter]),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ReportRow extends StatelessWidget {
  const _ReportRow(this.label, this.value, {this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            value,
            style: TextStyle(fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}
