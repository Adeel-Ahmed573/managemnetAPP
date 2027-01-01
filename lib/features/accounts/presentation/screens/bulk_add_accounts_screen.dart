import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../mobiles/presentation/providers/mobiles_provider.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/services/account_csv_importer.dart';
import '../providers/accounts_provider.dart';

class BulkAddAccountsScreen extends ConsumerStatefulWidget {
  const BulkAddAccountsScreen({super.key, this.initialMobileId});

  final int? initialMobileId;

  @override
  ConsumerState<BulkAddAccountsScreen> createState() =>
      _BulkAddAccountsScreenState();
}

class _BulkAddAccountsScreenState extends ConsumerState<BulkAddAccountsScreen> {
  final _textCtrl = TextEditingController();
  final _importer = const AccountCsvImporter();

  int? _selectedMobileId;
  CsvParseResult? _preview;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _selectedMobileId = widget.initialMobileId;
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _parsePreview() async {
    final raw = _textCtrl.text;
    final initialParse = _importer.parseBulkLines(raw);
    final candidateUids = initialParse.rows
        .map((r) => r.pubgUid)
        .whereType<String>()
        .toList();
    final existing =
        await ref.read(accountRepositoryProvider).findExistingUids(candidateUids);
    if (!mounted) return;
    setState(() {
      _preview = _importer.parseBulkLines(raw, existingUids: existing);
    });
  }

  Future<void> _commitImport() async {
    final preview = _preview;
    final mobileId = _selectedMobileId;
    if (preview == null || mobileId == null) return;
    final valid = preview.validUniqueRows;
    if (valid.isEmpty) return;

    setState(() => _importing = true);
    final settings =
        ref.read(settingsProvider).value ?? AppSettings.defaults();
    final result = await ref.read(accountRepositoryProvider).bulkCreateAccounts(
          valid.map((r) => r.toDraft(mobileId)).toList(),
          settings: settings,
        );
    ref.read(dataRevisionProvider.notifier).bump();
    if (!mounted) return;
    setState(() => _importing = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Added ${result.insertedCount} account(s)'
          '${result.skippedDuplicateUids.isEmpty ? '' : ' · Skipped ${result.skippedDuplicateUids.length} duplicate UID(s)'}',
        ),
      ),
    );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final mobilesAsync = ref.watch(mobilesListProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Bulk Add Accounts')),
      body: mobilesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error: $err')),
        data: (mobiles) {
          if (mobiles.isEmpty) {
            return const Center(child: Text('Please add a Mobile first.'));
          }
          _selectedMobileId ??= mobiles.first.id;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              DropdownButtonFormField<int>(
                initialValue: _selectedMobileId,
                decoration:
                    const InputDecoration(labelText: 'Destination Mobile'),
                items: [
                  for (final m in mobiles)
                    DropdownMenuItem(value: m.id, child: Text(m.name)),
                ],
                onChanged: (v) => setState(() => _selectedMobileId = v),
              ),
              const SizedBox(height: 12),
              Text(
                'Enter one account per line (comma, tab, or | separated):\n'
                'Name, Number, UID, Level, MixedPop, Cards, Votes, Gems',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _textCtrl,
                maxLines: 8,
                decoration: const InputDecoration(
                  hintText: 'Account 1, 101, 5123456789, 45, 1.2M, 4, 10, 2\n'
                      'Account 2, 102, 5123456790, 52, 500K, 2, 0, 1',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _parsePreview,
                      icon: const Icon(Icons.preview_outlined),
                      label: const Text('Validate & Preview'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: (_preview == null ||
                              _preview!.validUniqueRows.isEmpty ||
                              _importing)
                          ? null
                          : _commitImport,
                      icon: const Icon(Icons.check),
                      label: Text(
                        _preview == null
                            ? 'Add Accounts'
                            : 'Add ${_preview!.validUniqueRows.length}',
                      ),
                    ),
                  ),
                ],
              ),
              if (_preview != null) ...[
                const SizedBox(height: 16),
                Text(
                  'Valid: ${_preview!.validUniqueRows.length} · '
                  'Duplicate UIDs: ${_preview!.duplicateRows.length} · '
                  'Errors: ${_preview!.parseErrors.length}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                for (final row in _preview!.rows)
                  Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      dense: true,
                      leading: Icon(
                        row.isDuplicate
                            ? Icons.warning_amber_rounded
                            : Icons.check_circle_outline,
                        color: row.isDuplicate
                            ? Theme.of(context).colorScheme.error
                            : Colors.green,
                      ),
                      title: Text(row.nickname),
                      subtitle: Text(
                        row.isDuplicate
                            ? row.duplicateReason!
                            : [
                                if (row.accountNumber != null)
                                  '#${row.accountNumber}',
                                if (row.pubgUid != null) 'UID ${row.pubgUid}',
                                if (row.level != null) 'Lv ${row.level}',
                                'Pop ${row.openingMixedPop}',
                              ].join(' · '),
                      ),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}
