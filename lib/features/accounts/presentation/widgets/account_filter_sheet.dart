import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../../core/utilities/popularity_parser.dart';
import '../../domain/entities/account.dart';

/// Full Section 6 filter & sort sheet for Mobile and Global account lists.
Future<AccountFilter?> showAccountFilterSheet(
  BuildContext context, {
  required AccountFilter current,
}) {
  return showModalBottomSheet<AccountFilter>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _AccountFilterSheet(initial: current),
  );
}

class _AccountFilterSheet extends StatefulWidget {
  const _AccountFilterSheet({required this.initial});

  final AccountFilter initial;

  @override
  State<_AccountFilterSheet> createState() => _AccountFilterSheetState();
}

class _AccountFilterSheetState extends State<_AccountFilterSheet> {
  late AccountFilter _draft;
  late final TextEditingController _minAgeCtrl;
  late final TextEditingController _maxAgeCtrl;
  late final TextEditingController _minPopCtrl;
  late final TextEditingController _minCardsCtrl;
  late final TextEditingController _minVotesCtrl;
  late final TextEditingController _minGemsCtrl;

  @override
  void initState() {
    super.initState();
    _draft = widget.initial;
    _minAgeCtrl = TextEditingController(text: _draft.minUcAge?.toString() ?? '');
    _maxAgeCtrl = TextEditingController(text: _draft.maxUcAge?.toString() ?? '');
    _minPopCtrl =
        TextEditingController(text: _draft.minMixedPop?.toString() ?? '');
    _minCardsCtrl =
        TextEditingController(text: _draft.minCards?.toString() ?? '');
    _minVotesCtrl =
        TextEditingController(text: _draft.minVotes?.toString() ?? '');
    _minGemsCtrl =
        TextEditingController(text: _draft.minGems?.toString() ?? '');
  }

  @override
  void dispose() {
    _minAgeCtrl.dispose();
    _maxAgeCtrl.dispose();
    _minPopCtrl.dispose();
    _minCardsCtrl.dispose();
    _minVotesCtrl.dispose();
    _minGemsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Filter & Sort Accounts',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    Navigator.pop(
                      context,
                      AccountFilter(
                        mobileId: _draft.mobileId,
                        searchQuery: _draft.searchQuery,
                      ),
                    );
                  },
                  child: const Text('Reset All'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<AccountSortOption>(
              initialValue: _draft.sortBy,
              decoration: const InputDecoration(labelText: 'Sort By'),
              items: [
                for (final opt in AccountSortOption.values)
                  DropdownMenuItem(value: opt, child: Text(opt.label)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _draft = _draft.copyWith(sortBy: v));
              },
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Reload Needed Only (UC Age >= Cutoff)'),
              value: _draft.reloadNeededOnly,
              onChanged: (v) => setState(
                () => _draft = _draft.copyWith(reloadNeededOnly: v),
              ),
            ),
            const SizedBox(height: 8),
            Text('Level Category', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Any'),
                  selected: _draft.category == null,
                  onSelected: (_) => setState(
                    () => _draft = _draft.copyWith(clearCategory: true),
                  ),
                ),
                for (final c in AccountCategories.all)
                  ChoiceChip(
                    label: Text(c),
                    selected: _draft.category == c,
                    onSelected: (_) => setState(
                      () => _draft = _draft.copyWith(category: c),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Spin Status', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final pair in const [
                  (null, 'Any'),
                  ('ready', 'Ready'),
                  ('missed', 'Missed'),
                  ('upcoming', 'Upcoming'),
                  ('completed', 'Completed'),
                ])
                  ChoiceChip(
                    label: Text(pair.$2),
                    selected: _draft.spinStatus == pair.$1,
                    onSelected: (_) => setState(
                      () => _draft = pair.$1 == null
                          ? _draft.copyWith(clearSpinStatus: true)
                          : _draft.copyWith(spinStatus: pair.$1),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Return Event Status',
                style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final pair in const [
                  (null, 'Any'),
                  ('readyToActivate', 'Ready'),
                  ('active', 'Active'),
                  ('expiringSoon', 'Expiring'),
                ])
                  ChoiceChip(
                    label: Text(pair.$2),
                    selected: _draft.eventStatus == pair.$1,
                    onSelected: (_) => setState(
                      () => _draft = pair.$1 == null
                          ? _draft.copyWith(clearEventStatus: true)
                          : _draft.copyWith(eventStatus: pair.$1),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Exact UC Load Date'),
              subtitle: Text(_draft.ucLoadDateIso ?? 'Any date'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_draft.ucLoadDateIso != null)
                    IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(
                        () => _draft = _draft.copyWith(clearUcLoadDateIso: true),
                      ),
                    ),
                  const Icon(Icons.calendar_today_outlined),
                ],
              ),
              onTap: () async {
                final p = await showDatePicker(
                  context: context,
                  initialDate: AppDate.tryParse(_draft.ucLoadDateIso)?.toDateTime() ??
                      DateTime.now(),
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2035),
                );
                if (p != null) {
                  setState(
                    () => _draft = _draft.copyWith(
                      ucLoadDateIso: AppDate.fromDateTime(p).toIso(),
                    ),
                  );
                }
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _minAgeCtrl,
                    decoration: const InputDecoration(labelText: 'Min UC Age'),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _maxAgeCtrl,
                    decoration: const InputDecoration(labelText: 'Max UC Age'),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _minPopCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Min Pop (e.g. 500K)',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _minCardsCtrl,
                    decoration: const InputDecoration(labelText: 'Min Cards'),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _minVotesCtrl,
                    decoration: const InputDecoration(labelText: 'Min Votes'),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _minGemsCtrl,
                    decoration: const InputDecoration(labelText: 'Min Gems'),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  final minAge = int.tryParse(_minAgeCtrl.text.trim());
                  final maxAge = int.tryParse(_maxAgeCtrl.text.trim());
                  final minPop = PopularityParser.tryParse(_minPopCtrl.text);
                  final minCards = int.tryParse(_minCardsCtrl.text.trim());
                  final minVotes = int.tryParse(_minVotesCtrl.text.trim());
                  final minGems = int.tryParse(_minGemsCtrl.text.trim());
                  Navigator.pop(
                    context,
                    _draft.copyWith(
                      minUcAge: minAge,
                      clearMinUcAge: minAge == null,
                      maxUcAge: maxAge,
                      clearMaxUcAge: maxAge == null,
                      minMixedPop: minPop,
                      clearMinMixedPop: minPop == null,
                      minCards: minCards,
                      clearMinCards: minCards == null,
                      minVotes: minVotes,
                      clearMinVotes: minVotes == null,
                      minGems: minGems,
                      clearMinGems: minGems == null,
                    ),
                  );
                },
                child: const Text('Apply Filters'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
