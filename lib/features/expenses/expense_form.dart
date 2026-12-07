import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../core/strings.dart';
import '../../data/expenses_repository.dart';

class ExpenseForm extends ConsumerStatefulWidget {
  const ExpenseForm({super.key, this.expense});
  final Expense? expense;
  @override
  ConsumerState<ExpenseForm> createState() => _State();
}

class _State extends ConsumerState<ExpenseForm> {
  final _key = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.expense?.title);
  late final _amount = TextEditingController(text: widget.expense?.amount.toString());
  late final _desc = TextEditingController(text: widget.expense?.description);
  late final _paidBy = TextEditingController(text: widget.expense?.paidBy);
  late final _notes = TextEditingController(text: widget.expense?.notes);
  late DateTime _date = widget.expense == null ? DateTime.now() : DateTime.parse(widget.expense!.date);
  List<Map<String, Object?>> _cats = [];
  int? _catId;
  String? _receipt;

  @override
  void initState() {
    super.initState();
    _catId = widget.expense?.categoryId;
    _receipt = widget.expense?.receiptPath;
    ExpenseRepo.categories().then((c) { if (mounted) setState(() => _cats = c); });
  }

  Expense _build() => Expense(
        id: widget.expense?.id, title: _title.text.trim(), categoryId: _catId!,
        amount: int.parse(_amount.text.trim()),
        date: DateFormat('yyyy-MM-dd').format(_date),
        description: _desc.text.trim(), paidBy: _paidBy.text.trim(),
        notes: _notes.text.trim(), receiptPath: _receipt,
      );

  Future<void> _pick(ImageSource s) async {
    final x = await ImagePicker().pickImage(source: s, imageQuality: 70, maxWidth: 1600);
    if (x == null) return;
    final dir = await getApplicationDocumentsDirectory();
    final rd = Directory(p.join(dir.path, 'receipts'));
    await rd.create(recursive: true);
    final dest = p.join(rd.path, 'r_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await File(x.path).copy(dest);
    setState(() => _receipt = dest);
  }

  Future<void> _save({bool approve = false}) async {
    if (!_key.currentState!.validate()) return;
    final e = _build();
    widget.expense == null
        ? await ExpenseRepo.add(e, approve: approve)
        : await ExpenseRepo.update(e);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _status(String s, String q) async {
    final t = (String k) => tr(ref.read(langProvider), k);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('confirm')), content: Text(q),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('confirm'))),
        ],
      ),
    );
    if (ok != true) return;
    await ExpenseRepo.setStatus(widget.expense!.id!, s);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    String t(String k) => tr(lang, k);
    String? req(String? v) => (v == null || v.trim().isEmpty) ? t('required') : null;
    final ex = widget.expense;
    final locked = ex?.status == 'cancelled';
    return Scaffold(
      appBar: AppBar(title: Text(ex == null ? t('add_expense') : t('expense_details'))),
      body: Form(
        key: _key,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (ex?.status == 'approved')
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(t('edit_note'), style: const TextStyle(color: Colors.orange)),
            ),
          TextFormField(controller: _title, validator: req,
              decoration: InputDecoration(labelText: t('expense_title'))),
          DropdownButtonFormField<int>(
            value: _catId,
            decoration: InputDecoration(labelText: t('category')),
            validator: (v) => v == null ? t('required') : null,
            items: _cats.map((c) => DropdownMenuItem(
                value: c['id'] as int,
                child: Text((lang == 'ur' ? c['name_ur'] : c['name_en']) as String))).toList(),
            onChanged: (v) => setState(() => _catId = v),
          ),
          TextFormField(
            controller: _amount, keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: t('amount')),
            validator: (v) {
              final n = int.tryParse((v ?? '').trim());
              return (n == null || n <= 0) ? t('invalid_amount') : null;
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero, title: Text(t('date')),
            subtitle: Text(DateFormat('dd/MM/yyyy').format(_date)),
            trailing: const Icon(Icons.calendar_today),
            onTap: () async {
              final d = await showDatePicker(context: context, initialDate: _date,
                  firstDate: DateTime(2000), lastDate: DateTime(2100));
              if (d != null) setState(() => _date = d);
            },
          ),
          TextFormField(controller: _paidBy,
              decoration: InputDecoration(labelText: t('paid_by'))),
          TextFormField(controller: _desc,
              decoration: InputDecoration(labelText: t('description'))),
          TextFormField(controller: _notes,
              decoration: InputDecoration(labelText: t('notes'))),
          const SizedBox(height: 12),
          Text(t('receipt_photo'), style: const TextStyle(fontWeight: FontWeight.bold)),
          if (_receipt != null && File(_receipt!).existsSync())
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Image.file(File(_receipt!), height: 180),
            ),
          Row(children: [
            OutlinedButton.icon(
                icon: const Icon(Icons.photo_camera), label: Text(t('camera')),
                onPressed: () => _pick(ImageSource.camera)),
            const SizedBox(width: 8),
            OutlinedButton.icon(
                icon: const Icon(Icons.photo), label: Text(t('gallery')),
                onPressed: () => _pick(ImageSource.gallery)),
          ]),
          const SizedBox(height: 20),
          if (!locked) ElevatedButton(onPressed: () => _save(), child: Text(t('save'))),
          if (ex == null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ElevatedButton(
                  onPressed: () => _save(approve: true), child: Text(t('save_approve'))),
            ),
          if (ex != null && (ex.status == 'pending' || ex.status == 'rejected'))
            TextButton(onPressed: () => _status('approved', t('approve_q')),
                child: Text(t('approve'))),
          if (ex != null && ex.status == 'pending')
            TextButton(onPressed: () => _status('rejected', t('reject_q')),
                child: Text(t('reject'))),
          if (ex != null && !locked)
            TextButton(
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                onPressed: () => _status('cancelled', t('void_q')),
                child: Text(t('void_expense'))),
        ]),
      ),
    );
  }
}
