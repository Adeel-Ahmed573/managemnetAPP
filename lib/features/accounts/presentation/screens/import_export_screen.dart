import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/database/database_provider.dart';
import '../../../backup/domain/services/csv_service.dart';
import '../../../mobiles/presentation/providers/mobiles_provider.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/services/account_csv_importer.dart';
import '../providers/accounts_provider.dart';

class ImportExportScreen extends ConsumerStatefulWidget {
  const ImportExportScreen({super.key, this.initialMobileId});

  final int? initialMobileId;

  @override
  ConsumerState<ImportExportScreen> createState() => _ImportExportScreenState();
}

class _ImportExportScreenState extends ConsumerState<ImportExportScreen> {
  final _importer = const AccountCsvImporter();
  final _pasteCtrl = TextEditingController();

  int? _defaultMobileId;
  CsvParseResult? _parseResult;
  bool _busy = false;
  String? _fileName;

  @override
  void initState() {
    super.initState();
    _defaultMobileId = widget.initialMobileId;
  }

  @override
  void dispose() {
    _pasteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCsvFile() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['csv', 'txt'],
    );
    if (picked == null) return;
    final path = picked.path;
    if (path == null) return;
    final content = await File(path).readAsString();
    _fileName = picked.name;
    _pasteCtrl.text = content;
    await _validateCsv(content);
  }

  Future<void> _validateCsv(String content) async {
    final firstPass = _importer.parseCsv(content);
    final candidateUids = firstPass.rows
        .map((r) => r.pubgUid)
        .whereType<String>()
        .toList();
    final existing =
        await ref.read(accountRepositoryProvider).findExistingUids(candidateUids);
    if (!mounted) return;
    setState(() {
      _parseResult = _importer.parseCsv(content, existingUids: existing);
    });
  }

  Future<void> _importValidRows() async {
    final parsed = _parseResult;
    final fallbackMobileId = _defaultMobileId;
    if (parsed == null || fallbackMobileId == null) return;
    final valid = parsed.validUniqueRows;
    if (valid.isEmpty) return;

    setState(() => _busy = true);
    try {
      final mobiles = await ref.read(mobileRepositoryProvider).listMobiles();
      final byName = {
        for (final m in mobiles) m.name.toLowerCase().trim(): m.id,
      };

      final drafts = valid.map((row) {
        final targetId = row.mobileName != null
            ? (byName[row.mobileName!.toLowerCase().trim()] ?? fallbackMobileId)
            : fallbackMobileId;
        return row.toDraft(targetId);
      }).toList();

      final settings =
          ref.read(settingsProvider).value ?? AppSettings.defaults();
      final result =
          await ref.read(accountRepositoryProvider).bulkCreateAccounts(
                drafts,
                settings: settings,
              );
      ref.read(dataRevisionProvider.notifier).bump();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Imported ${result.insertedCount} account(s). Existing accounts were untouched.',
          ),
        ),
      );
      setState(() {
        _parseResult = null;
        _pasteCtrl.clear();
        _fileName = null;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mobilesAsync = ref.watch(mobilesListProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Import / Export')),
      body: mobilesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error: $err')),
        data: (mobiles) {
          if (mobiles.isNotEmpty) {
            _defaultMobileId ??= mobiles.first.id;
          }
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
                        'Import Accounts from CSV',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Supported columns: nickname, account_number, pubg_uid, '
                        'level, category, mobile, current_uc, purchase_date, '
                        'mixed_popularity, cards, votes, gems, notes.\n'
                        'Duplicate UIDs are skipped and existing accounts are never deleted.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      if (mobiles.isEmpty)
                        const Text('Add at least one Mobile before importing.')
                      else ...[
                        DropdownButtonFormField<int>(
                          initialValue: _defaultMobileId,
                          decoration: const InputDecoration(
                            labelText: 'Default Mobile (when CSV has no mobile column)',
                          ),
                          items: [
                            for (final m in mobiles)
                              DropdownMenuItem(value: m.id, child: Text(m.name)),
                          ],
                          onChanged: (v) => setState(() => _defaultMobileId = v),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _pickCsvFile,
                          icon: const Icon(Icons.upload_file_outlined),
                          label: Text(
                            _fileName == null
                                ? 'Pick CSV File'
                                : 'File: $_fileName',
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _pasteCtrl,
                          maxLines: 6,
                          decoration: const InputDecoration(
                            labelText: 'Or Paste CSV Content',
                            hintText:
                                'nickname,account_number,pubg_uid,level,mixed_popularity,cards,votes,gems',
                            alignLabelWithHint: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => _validateCsv(_pasteCtrl.text),
                                child: const Text('Validate CSV'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton(
                                onPressed: (_parseResult == null ||
                                        _parseResult!.validUniqueRows.isEmpty ||
                                        _busy)
                                    ? null
                                    : _importValidRows,
                                child: Text(
                                  _parseResult == null
                                      ? 'Import'
                                      : 'Import ${_parseResult!.validUniqueRows.length} Account(s)',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (_parseResult != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Preview: ${_parseResult!.validUniqueRows.length} ready · '
                  '${_parseResult!.duplicateRows.length} duplicate UID(s) · '
                  '${_parseResult!.parseErrors.length} warning(s)',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 6),
                for (final err in _parseResult!.parseErrors)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '• $err',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 12,
                      ),
                    ),
                  ),
                for (final row in _parseResult!.rows.take(50))
                  Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      dense: true,
                      leading: Icon(
                        row.isDuplicate
                            ? Icons.block
                            : Icons.check_circle_outline,
                        color: row.isDuplicate
                            ? Theme.of(context).colorScheme.error
                            : Colors.green,
                      ),
                      title: Text(row.nickname),
                      subtitle: Text(
                        row.isDuplicate
                            ? row.duplicateReason!
                            : 'UID: ${row.pubgUid ?? "—"} · Pop: ${row.openingMixedPop} · Cards: ${row.openingCards}',
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Export CSV Reports',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Generate and share offline CSV files for accounts, '
                        'finance transactions, and collection balances.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: _busy ? null : () => _exportCsv('accounts'),
                            icon: const Icon(Icons.people_outline, size: 18),
                            label: const Text('Export Accounts CSV'),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: _busy ? null : () => _exportCsv('finance'),
                            icon: const Icon(
                              Icons.account_balance_wallet_outlined,
                              size: 18,
                            ),
                            label: const Text('Export Finance CSV'),
                          ),
                          FilledButton.tonalIcon(
                            onPressed:
                                _busy ? null : () => _exportCsv('collections'),
                            icon: const Icon(Icons.bar_chart_outlined, size: 18),
                            label: const Text('Export Collections CSV'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _exportCsv(String kind) async {
    setState(() => _busy = true);
    try {
      const csvService = CsvService();
      final db = ref.read(appDatabaseProvider);
      final settings =
          ref.read(settingsProvider).value ?? AppSettings.defaults();

      final (fileName, content) = switch (kind) {
        'accounts' => (
            'pubg_accounts.csv',
            await csvService.buildAccountsCsv(db, settings),
          ),
        'finance' => (
            'pubg_finance.csv',
            await csvService.buildFinanceCsv(db),
          ),
        _ => (
            'pubg_collections.csv',
            await csvService.buildCollectionsReportCsv(db, settings),
          ),
      };

      final file = await csvService.writeCsvToFile(fileName, content);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], text: 'PUBG Manager $fileName'),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
