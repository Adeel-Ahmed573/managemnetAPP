import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/errors/app_exception.dart';
import '../../../../core/utilities/app_date.dart';
import '../../../../core/utilities/popularity_parser.dart';
import '../../../mobiles/presentation/providers/mobiles_provider.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/entities/account.dart';
import '../providers/accounts_provider.dart';

class AddEditAccountScreen extends ConsumerStatefulWidget {
  const AddEditAccountScreen({
    super.key,
    this.accountId,
    this.initialMobileId,
  });

  final int? accountId;
  final int? initialMobileId;

  bool get isEditing => accountId != null;

  @override
  ConsumerState<AddEditAccountScreen> createState() =>
      _AddEditAccountScreenState();
}

class _AddEditAccountScreenState extends ConsumerState<AddEditAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nicknameCtrl = TextEditingController();
  final _numberCtrl = TextEditingController();
  final _uidCtrl = TextEditingController();
  final _levelCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  // Initial UC & opening balances (for new accounts)
  final _ucQtyCtrl = TextEditingController();
  final _ucCostCtrl = TextEditingController();
  final _mixedPopCtrl = TextEditingController();
  final _cardsCtrl = TextEditingController();
  final _votesCtrl = TextEditingController();
  final _gemsCtrl = TextEditingController();

  int? _selectedMobileId;
  String _category = AccountCategories.level30Plus;
  String _status = AccountStatuses.active;
  AppDate? _ucPurchaseDate;
  Account? _existing;
  bool _loadingExisting = false;
  bool _saving = false;
  String? _popPreview;

  @override
  void initState() {
    super.initState();
    _selectedMobileId = widget.initialMobileId;
    if (widget.isEditing) {
      _loadExisting();
    }
    _mixedPopCtrl.addListener(_updatePopPreview);
  }

  void _updatePopPreview() {
    final text = _mixedPopCtrl.text.trim();
    if (text.isEmpty) {
      setState(() => _popPreview = null);
      return;
    }
    final parsed = PopularityParser.tryParse(text);
    setState(() {
      _popPreview = parsed == null
          ? 'Invalid format (use e.g. 1250000, 1.25M, 500K)'
          : 'Stored as: ${PopularityParser.formatFull(parsed)}';
    });
  }

  Future<void> _loadExisting() async {
    setState(() => _loadingExisting = true);
    final acc = await ref
        .read(accountRepositoryProvider)
        .getAccountById(widget.accountId!);
    if (!mounted) return;
    if (acc != null) {
      _existing = acc;
      _selectedMobileId = acc.mobileId;
      _nicknameCtrl.text = acc.nickname;
      _numberCtrl.text = acc.accountNumber ?? '';
      _uidCtrl.text = acc.pubgUid ?? '';
      _levelCtrl.text = acc.level?.toString() ?? '';
      _category = acc.category;
      _status = acc.status;
      _notesCtrl.text = acc.notes ?? '';
    }
    setState(() => _loadingExisting = false);
  }

  @override
  void dispose() {
    _nicknameCtrl.dispose();
    _numberCtrl.dispose();
    _uidCtrl.dispose();
    _levelCtrl.dispose();
    _notesCtrl.dispose();
    _ucQtyCtrl.dispose();
    _ucCostCtrl.dispose();
    _mixedPopCtrl
      ..removeListener(_updatePopPreview)
      ..dispose();
    _cardsCtrl.dispose();
    _votesCtrl.dispose();
    _gemsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mobilesAsync = ref.watch(mobilesListProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit Account' : 'Add Account'),
        actions: [
          if (!widget.isEditing && _selectedMobileId != null)
            TextButton(
              onPressed: () =>
                  context.push('/accounts/bulk?mobileId=$_selectedMobileId'),
              child: const Text('Bulk Add'),
            ),
        ],
      ),
      body: _loadingExisting
          ? const Center(child: CircularProgressIndicator())
          : mobilesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
              data: (mobiles) {
                if (mobiles.isEmpty) {
                  return const Center(
                    child: Text('Please add a Mobile first.'),
                  );
                }
                _selectedMobileId ??= mobiles.first.id;

                return Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
                    children: [
                      DropdownButtonFormField<int>(
                        initialValue: _selectedMobileId,
                        decoration: const InputDecoration(labelText: 'Mobile'),
                        items: [
                          for (final m in mobiles)
                            DropdownMenuItem(value: m.id, child: Text(m.name)),
                        ],
                        onChanged: widget.isEditing
                            ? null
                            : (v) => setState(() => _selectedMobileId = v),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _nicknameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Account Name / Nickname *',
                        ),
                        textCapitalization: TextCapitalization.words,
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Account name is required'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _numberCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Account Number',
                                hintText: 'e.g. 125',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: _uidCtrl,
                              decoration: const InputDecoration(
                                labelText: 'PUBG UID (Unique)',
                                hintText: 'e.g. 5123456789',
                              ),
                              keyboardType: TextInputType.number,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _levelCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Level',
                              ),
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              onChanged: (v) {
                                final lvl = int.tryParse(v);
                                if (lvl != null) {
                                  setState(() {
                                    _category =
                                        AccountCategories.suggestForLevel(lvl);
                                  });
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _category,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Category',
                              ),
                              items: [
                                for (final c in AccountCategories.all)
                                  DropdownMenuItem(value: c, child: Text(c)),
                              ],
                              onChanged: (v) {
                                if (v != null) setState(() => _category = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _status,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Status',
                              ),
                              items: [
                                for (final s in AccountStatuses.all)
                                  DropdownMenuItem(
                                    value: s,
                                    child: Text(
                                      s,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) setState(() => _status = v);
                              },
                            ),
                          ),
                        ],
                      ),
                      if (!widget.isEditing) ...[
                        const SizedBox(height: 20),
                        Text(
                          'Current UC Cycle (Optional)',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _ucQtyCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Current UC',
                                  hintText: 'e.g. 180',
                                ),
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                controller: _ucCostCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Cost (Optional)',
                                ),
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: Theme.of(context)
                                  .colorScheme
                                  .outlineVariant,
                            ),
                          ),
                          title: const Text('UC Purchase Date'),
                          subtitle: Text(
                            _ucPurchaseDate?.formatDisplay() ?? 'Not configured',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_ucPurchaseDate != null)
                                IconButton(
                                  icon: const Icon(Icons.clear),
                                  onPressed: () =>
                                      setState(() => _ucPurchaseDate = null),
                                ),
                              const Icon(Icons.calendar_today_outlined),
                            ],
                          ),
                          onTap: _pickUcPurchaseDate,
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Opening Collection Balances (Optional)',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _mixedPopCtrl,
                          decoration: InputDecoration(
                            labelText: 'Mixed Popularity',
                            hintText: 'e.g. 1250000 or 1.25M or 500K',
                            helperText: _popPreview,
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return null;
                            if (PopularityParser.tryParse(v) == null) {
                              return 'Use number or shorthand (e.g. 1.25M, 500K)';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _cardsCtrl,
                                decoration:
                                    const InputDecoration(labelText: 'Cards'),
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextFormField(
                                controller: _votesCtrl,
                                decoration:
                                    const InputDecoration(labelText: 'Votes'),
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextFormField(
                                controller: _gemsCtrl,
                                decoration:
                                    const InputDecoration(labelText: 'Gems'),
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _notesCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Notes',
                          alignLabelWithHint: true,
                        ),
                        maxLines: 3,
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          if (!widget.isEditing) ...[
                            Expanded(
                              child: OutlinedButton(
                                onPressed: _saving
                                    ? null
                                    : () => _save(addAnother: true),
                                child: const Text('Save & Add Another'),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: FilledButton(
                              onPressed: _saving
                                  ? null
                                  : () => _save(addAnother: false),
                              child: Text(
                                widget.isEditing
                                    ? 'Save Changes'
                                    : 'Save Account',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Future<void> _pickUcPurchaseDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _ucPurchaseDate?.toDateTime() ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null) {
      setState(() => _ucPurchaseDate = AppDate.fromDateTime(picked));
    }
  }

  Future<void> _save({required bool addAnother}) async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedMobileId == null) return;

    setState(() => _saving = true);
    try {
      final repo = ref.read(accountRepositoryProvider);
      if (widget.isEditing && _existing != null) {
        final updated = _existing!.copyWith(
          nickname: _nicknameCtrl.text.trim(),
          accountNumber: _numberCtrl.text.trim(),
          clearAccountNumber: _numberCtrl.text.trim().isEmpty,
          pubgUid: _uidCtrl.text.trim(),
          clearPubgUid: _uidCtrl.text.trim().isEmpty,
          level: int.tryParse(_levelCtrl.text.trim()),
          clearLevel: _levelCtrl.text.trim().isEmpty,
          category: _category,
          status: _status,
          notes: _notesCtrl.text.trim(),
          clearNotes: _notesCtrl.text.trim().isEmpty,
        );
        await repo.updateAccount(updated);
      } else {
        final settings =
            ref.read(settingsProvider).value ?? AppSettings.defaults();
        final draft = AccountDraft(
          mobileId: _selectedMobileId!,
          nickname: _nicknameCtrl.text.trim(),
          accountNumber: _numberCtrl.text.trim(),
          pubgUid: _uidCtrl.text.trim(),
          level: int.tryParse(_levelCtrl.text.trim()),
          category: _category,
          status: _status,
          notes: _notesCtrl.text.trim(),
          initialUcQuantity: int.tryParse(_ucQtyCtrl.text.trim()),
          initialUcPurchaseDate: _ucPurchaseDate,
          initialUcCost: double.tryParse(_ucCostCtrl.text.trim()),
          openingMixedPop: PopularityParser.tryParse(_mixedPopCtrl.text) ?? 0,
          openingCards: int.tryParse(_cardsCtrl.text.trim()) ?? 0,
          openingVotes: int.tryParse(_votesCtrl.text.trim()) ?? 0,
          openingGems: int.tryParse(_gemsCtrl.text.trim()) ?? 0,
        );
        await repo.createAccount(draft, settings: settings);
      }

      ref.read(dataRevisionProvider.notifier).bump();
      if (!mounted) return;

      if (addAnother) {
        _nicknameCtrl.clear();
        _numberCtrl.clear();
        _uidCtrl.clear();
        _levelCtrl.clear();
        _notesCtrl.clear();
        _ucQtyCtrl.clear();
        _ucCostCtrl.clear();
        _mixedPopCtrl.clear();
        _cardsCtrl.clear();
        _votesCtrl.clear();
        _gemsCtrl.clear();
        setState(() {
          _ucPurchaseDate = null;
          _popPreview = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Account saved — ready for next entry')),
        );
      } else {
        context.pop();
      }
    } on AppException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
