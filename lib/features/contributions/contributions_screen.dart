import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/app_theme.dart';
import '../../core/strings.dart';
import '../../data/contributions_repository.dart';
import '../../data/members_repository.dart';
import '../../services/receipt_service.dart';
import 'payment_sheet.dart';

class ContributionsScreen extends ConsumerStatefulWidget {
  const ContributionsScreen({super.key});
  @override
  ConsumerState<ContributionsScreen> createState() => _State();
}

class _State extends ConsumerState<ContributionsScreen> {
  DateTime _m = DateTime(DateTime.now().year, DateTime.now().month);
  List<ContributionRow> _rows = [];

  String get _key => DateFormat('yyyy-MM').format(_m);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await ContributionRepo.rows(_key);
    if (mounted) setState(() => _rows = r);
  }

  void _shift(int n) {
    setState(() => _m = DateTime(_m.year, _m.month + n));
    _load();
  }

  Future<void> _pay(int memberId, String name, int amount) async {
    final id = await showPaymentSheet(context,
        memberId: memberId, memberName: name, defaultAmount: amount);
    if (id == null || !mounted) return;
    await _load();
    String t(String k) => tr(ref.read(langProvider), k);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(t('saved')),
      action: SnackBarAction(label: t('receipt'), onPressed: () => ReceiptService.share(id)),
    ));
  }

  Future<void> _pickMember() async {
    final lang = ref.read(langProvider);
    final ms = (await MemberRepo.all()).where((m) => m.isActive).toList();
    if (!mounted) return;
    final m = await showDialog<Member>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(tr(lang, 'select_member')),
        children: ms.map((m) => SimpleDialogOption(
            onPressed: () => Navigator.pop(c, m), child: Text(m.displayName(lang)))).toList(),
      ),
    );
    if (m != null) await _pay(m.id!, m.displayName(lang), m.monthlyAmount);
  }

  Color _color(String s) =>
      s == 'paid' ? AppColors.green : (s == 'partial' ? Colors.orange : Colors.red);

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    String t(String k) => tr(lang, k);
    final expected = _rows.fold<int>(0, (s, r) => s + r.due);
    final collected = _rows.fold<int>(0, (s, r) => s + r.paid);
    Widget stat(String l, int v, Color c) => Expanded(
          child: Column(children: [
            Text(l, style: const TextStyle(fontSize: 12)),
            Text('Rs. $v', style: TextStyle(fontWeight: FontWeight.bold, color: c)),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: Text(t('contributions'))),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.gold,
        onPressed: _pickMember,
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text(t('record_payment'), style: const TextStyle(color: Colors.white)),
      ),
      body: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => _shift(-1)),
          Text(_key, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          IconButton(icon: const Icon(Icons.chevron_right), onPressed: () => _shift(1)),
        ]),
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              stat(t('expected'), expected, Colors.black87),
              stat(t('collected'), collected, AppColors.green),
              stat(t('pending'), expected - collected, Colors.red),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: OutlinedButton.icon(
            icon: const Icon(Icons.playlist_add),
            label: Text(t('generate')),
            onPressed: () async {
              final n = await ContributionRepo.generateMonth(_key);
              await _load();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('${t('generated')}: $n')));
              }
            },
          ),
        ),
        Expanded(
          child: _rows.isEmpty
              ? Center(child: Text(t('no_records')))
              : ListView.builder(
                  itemCount: _rows.length,
                  itemBuilder: (_, i) {
                    final r = _rows[i];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                      child: ListTile(
                        title: Text(r.name(lang)),
                        subtitle: Text('Rs. ${r.paid} / ${r.due}'),
                        trailing: Chip(
                          label: Text(t(r.status),
                              style: const TextStyle(color: Colors.white, fontSize: 12)),
                          backgroundColor: _color(r.status),
                        ),
                        onTap: r.remaining == 0
                            ? null
                            : () => _pay(r.memberId, r.name(lang), r.remaining),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
