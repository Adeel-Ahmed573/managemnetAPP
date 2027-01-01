import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utilities/app_date.dart';
import '../../../events/domain/entities/event_models.dart';
import '../../../events/presentation/providers/events_provider.dart';
import '../../../mobiles/presentation/providers/mobiles_provider.dart';
import '../../../settings/domain/entities/app_settings.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/entities/uc_cycle.dart';

const List<String> _defaultPaymentMethods = [
  'Cash',
  'EasyPaisa',
  'JazzCash',
  'Bank',
  'Card',
  'Other',
];

/// Reusable modal sheet to record a new UC purchase for an account (Section 2.6).
/// Prefills defaults from Settings (60 + 60 + 60 = 180 UC) and writes
/// cycle + expense + spins atomically.
Future<bool> showUcPurchaseSheet(
  BuildContext context, {
  required int accountId,
  required String accountName,
  EventDefinition? activePurchaseGift,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _UcPurchaseSheet(
      accountId: accountId,
      accountName: accountName,
      activePurchaseGift: activePurchaseGift,
    ),
  );
  return result == true;
}

class _UcPurchaseSheet extends ConsumerStatefulWidget {
  const _UcPurchaseSheet({
    required this.accountId,
    required this.accountName,
    this.activePurchaseGift,
  });

  final int accountId;
  final String accountName;
  final EventDefinition? activePurchaseGift;

  @override
  ConsumerState<_UcPurchaseSheet> createState() => _UcPurchaseSheetState();
}

class _UcPurchaseSheetState extends ConsumerState<_UcPurchaseSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _giftCtrl;
  late final TextEditingController _returnCtrl;
  final _costCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  AppDate _purchaseDate = AppDate.today();
  String _paymentMethod = 'EasyPaisa';
  bool _markGiftReceived = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider).value ?? AppSettings.defaults();
    _qtyCtrl = TextEditingController(text: '${settings.ucPurchaseQuantity}');
    _giftCtrl = TextEditingController(text: '${settings.purchaseGiftBonusUc}');
    _returnCtrl = TextEditingController(text: '${settings.returnBonusUc}');
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _giftCtrl.dispose();
    _returnCtrl.dispose();
    _costCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  int get _totalUc =>
      (int.tryParse(_qtyCtrl.text.trim()) ?? 0) +
      (int.tryParse(_giftCtrl.text.trim()) ?? 0) +
      (int.tryParse(_returnCtrl.text.trim()) ?? 0);

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(settingsProvider).value ?? AppSettings.defaults();

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Purchase UC · ${widget.accountName}',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Chip(label: Text('Total: $_totalUc UC')),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Creates a new UC cycle without overwriting past cycles. '
                'If logging after midnight before PUBG\'s 5 AM reset, select yesterday\'s date.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                title: const Text('Purchase Date (Age 0)'),
                subtitle: Text(_purchaseDate.formatDisplay()),
                trailing: const Icon(Icons.calendar_today_outlined),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _purchaseDate.toDateTime(),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(DateTime.now().year + 2),
                  );
                  if (picked != null) {
                    setState(() => _purchaseDate = AppDate.fromDateTime(picked));
                  }
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _qtyCtrl,
                      decoration: const InputDecoration(labelText: 'Bought UC'),
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _giftCtrl,
                      decoration: const InputDecoration(labelText: 'Gift UC'),
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _returnCtrl,
                      decoration: const InputDecoration(labelText: 'Return UC'),
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _costCtrl,
                decoration: InputDecoration(
                  labelText: 'Cost (${settings.currency}) *',
                  hintText: 'Enter actual cost paid',
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                validator: (v) {
                  final parsed = double.tryParse((v ?? '').trim());
                  if (parsed == null || parsed < 0) {
                    return 'Enter a valid cost (0 or greater)';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final method in _defaultPaymentMethods)
                    ChoiceChip(
                      label: Text(method),
                      selected: _paymentMethod == method,
                      onSelected: (_) =>
                          setState(() => _paymentMethod = method),
                    ),
                ],
              ),
              if (widget.activePurchaseGift != null) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Mark active Purchase Gift as received'),
                  value: _markGiftReceived,
                  onChanged: (v) => setState(() => _markGiftReceived = v),
                ),
              ],
              const SizedBox(height: 8),
              TextFormField(
                controller: _notesCtrl,
                decoration: const InputDecoration(labelText: 'Notes (Optional)'),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _submit,
                  icon: const Icon(Icons.check),
                  label: Text('Record $_totalUc UC Purchase'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final settings =
          ref.read(settingsProvider).value ?? AppSettings.defaults();
      await ref.read(ucCycleRepositoryProvider).recordUcPurchase(
            UcPurchaseRequest(
              accountId: widget.accountId,
              purchaseDate: _purchaseDate,
              quantity: int.tryParse(_qtyCtrl.text.trim()) ?? 0,
              giftUc: int.tryParse(_giftCtrl.text.trim()) ?? 0,
              returnUc: int.tryParse(_returnCtrl.text.trim()) ?? 0,
              cost: double.parse(_costCtrl.text.trim()),
              paymentMethod: _paymentMethod,
              notes: _notesCtrl.text.trim(),
              purchaseGiftEventId:
                  _markGiftReceived ? widget.activePurchaseGift?.id : null,
            ),
            settings: settings,
          );
      ref.read(dataRevisionProvider.notifier).bump();
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
