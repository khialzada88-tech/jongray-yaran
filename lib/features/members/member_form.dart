import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/strings.dart';
import '../../data/members_repository.dart';
import '../../data/settings_repository.dart';

class MemberForm extends ConsumerStatefulWidget {
  const MemberForm({super.key, this.member});
  final Member? member;
  @override
  ConsumerState<MemberForm> createState() => _MemberFormState();
}

class _MemberFormState extends ConsumerState<MemberForm> {
  final _key = GlobalKey<FormState>();
  late final _nameEn = TextEditingController(text: widget.member?.nameEn);
  late final _nameUr = TextEditingController(text: widget.member?.nameUr);
  late final _phone = TextEditingController(text: widget.member?.phone);
  late final _amount = TextEditingController(
      text: widget.member?.monthlyAmount.toString() ?? '1000');
  late DateTime _date = widget.member == null
      ? DateTime.now()
      : DateTime.parse(widget.member!.joinDate);
  late bool _active = widget.member?.isActive ?? true;

  @override
  void initState() {
    super.initState();
    if (widget.member == null) {
      SettingsRepo.get('default_contribution').then((v) {
        if (v != null && mounted) _amount.text = v;
      });
    }
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    final m = Member(
      id: widget.member?.id,
      nameEn: _nameEn.text.trim(),
      nameUr: _nameUr.text.trim(),
      phone: _phone.text.trim(),
      joinDate: DateFormat('yyyy-MM-dd').format(_date),
      monthlyAmount: int.parse(_amount.text.trim()),
      isActive: _active,
    );
    widget.member == null ? await MemberRepo.add(m) : await MemberRepo.update(m);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    String t(String k) => tr(lang, k);
    String? req(String? v) => (v == null || v.trim().isEmpty) ? t('required') : null;
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.member == null ? t('add_member') : t('edit_member'))),
      body: Form(
        key: _key,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          TextFormField(
              controller: _nameEn, validator: req,
              decoration: InputDecoration(labelText: t('name_en'))),
          const SizedBox(height: 12),
          TextFormField(
              controller: _nameUr,
              decoration: InputDecoration(labelText: t('name_ur'))),
          const SizedBox(height: 12),
          TextFormField(
              controller: _phone, keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: t('phone'))),
          const SizedBox(height: 12),
          TextFormField(
            controller: _amount, keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: t('monthly_amount')),
            validator: (v) {
              final n = int.tryParse((v ?? '').trim());
              return (n == null || n <= 0) ? t('invalid_amount') : null;
            },
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t('join_date')),
            subtitle: Text(DateFormat('dd/MM/yyyy').format(_date)),
            trailing: const Icon(Icons.calendar_today),
            onTap: () async {
              final d = await showDatePicker(
                  context: context, initialDate: _date,
                  firstDate: DateTime(2000), lastDate: DateTime(2100));
              if (d != null) setState(() => _date = d);
            },
          ),
          SwitchListTile(
              contentPadding: EdgeInsets.zero, title: Text(t('active')),
              value: _active, onChanged: (v) => setState(() => _active = v)),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: _save, child: Text(t('save'))),
        ]),
      ),
    );
  }
}
