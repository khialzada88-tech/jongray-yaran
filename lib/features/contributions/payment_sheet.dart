import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/strings.dart';
import '../../data/contributions_repository.dart';

/// Returns the new payment id, or null if cancelled.
Future<int?> showPaymentSheet(BuildContext context,
        {required int memberId, required String memberName, required int defaultAmount}) =>
    showModalBottomSheet<int>(
      context: context, isScrollControlled: true,
      builder: (_) => _PaymentSheet(
          memberId: memberId, memberName: memberName, defaultAmount: defaultAmount),
    );

class _PaymentSheet extends ConsumerStatefulWidget {
  const _PaymentSheet({required this.memberId, required this.memberName, required this.defaultAmount});
  final int memberId, defaultAmount;
  final String memberName;
  @override
  ConsumerState<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends ConsumerState<_PaymentSheet> {
  final _key = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: '${widget.defaultAmount}');
  final _notes = TextEditingController();
  DateTime _date = DateTime.now();
  String _method = 'Cash';
  bool _busy = false;

  Future<void> _save() async {
    if (!_key.currentState!.validate() || _busy) return;
    String t(String k) => tr(ref.read(langProvider), k);
    final amount = int.parse(_amount.text.trim());
    final date = DateFormat('yyyy-MM-dd').format(_date);
    if (await ContributionRepo.findDuplicate(widget.memberId, amount, date)) {
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(t('confirm')), content: Text(t('duplicate_q')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('confirm'))),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _busy = true);
    final r = await ContributionRepo.recordPayment(
        memberId: widget.memberId, amount: amount, paidDate: date,
        method: _method, notes: _notes.text.trim());
    if (mounted) Navigator.pop(context, r.id);
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    String t(String k) => tr(lang, k);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Form(
        key: _key,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.memberName,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            TextFormField(
              controller: _amount, keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: t('amount')),
              validator: (v) {
                final n = int.tryParse((v ?? '').trim());
                return (n == null || n <= 0) ? t('invalid_amount') : null;
              },
            ),
            DropdownButtonFormField<String>(
              value: _method,
              decoration: InputDecoration(labelText: t('method')),
              items: const ['Cash', 'EasyPaisa', 'JazzCash', 'Bank']
                  .map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
              onChanged: (v) => setState(() => _method = v!),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('payment_date')),
              subtitle: Text(DateFormat('dd/MM/yyyy').format(_date)),
              trailing: const Icon(Icons.calendar_today),
              onTap: () async {
                final d = await showDatePicker(
                    context: context, initialDate: _date,
                    firstDate: DateTime(2000), lastDate: DateTime.now());
                if (d != null) setState(() => _date = d);
              },
            ),
            TextFormField(
                controller: _notes, decoration: InputDecoration(labelText: t('notes'))),
            const SizedBox(height: 16),
            SizedBox(
                width: double.infinity,
                child: ElevatedButton(onPressed: _save, child: Text(t('save')))),
          ]),
        ),
      ),
    );
  }
}
