import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/app_theme.dart';
import '../../core/strings.dart';
import '../../data/members_repository.dart';
import '../../data/contributions_repository.dart';
import '../../services/statement_service.dart';
import 'member_form.dart';

class MemberProfile extends ConsumerStatefulWidget {
  const MemberProfile({super.key, required this.member});
  final Member member;
  @override
  ConsumerState<MemberProfile> createState() => _MemberProfileState();
}

class _MemberProfileState extends ConsumerState<MemberProfile> {
  late Member m = widget.member;
  ({int paid, int pending}) totals = (paid: 0, pending: 0);
  List<Map<String, Object?>> pays = [];
  Account? acct;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = await MemberRepo.totals(m.id!);
    final p = await MemberRepo.payments(m.id!);
    final a = await StatementService.account(m.id!);
    if (mounted) setState(() { totals = t; pays = p; acct = a; });
  }

  Future<bool> _confirm(String msg) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) {
          String t(String k) => tr(ref.read(langProvider), k);
          return AlertDialog(
            title: Text(t('confirm')), content: Text(msg),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))),
              TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('confirm'))),
            ],
          );
        },
      ) ?? false;

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    String t(String k) => tr(lang, k);
    Widget stat(String label, int v, Color c) => Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(children: [
                Text(label, style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 6),
                Text('Rs. $v', style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold, color: c)),
              ]),
            ),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(m.displayName(lang)), actions: [
        IconButton(
          icon: const Icon(Icons.edit),
          onPressed: () async {
            final ok = await Navigator.push<bool>(context,
                MaterialPageRoute(builder: (_) => MemberForm(member: m)));
            if (ok == true) {
              final all = await MemberRepo.all();
              setState(() => m = all.firstWhere((x) => x.id == m.id));
              _load();
            }
          },
        ),
      ]),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(
          child: ListTile(
            leading: CircleAvatar(
                backgroundColor: AppColors.darkGreen,
                child: Text(m.nameEn.isEmpty ? '?' : m.nameEn[0].toUpperCase(),
                    style: const TextStyle(color: Colors.white))),
            title: Text('${m.nameEn}${m.nameUr.isEmpty ? '' : '  •  ${m.nameUr}'}'),
            subtitle: Text('${m.phone}\n${t('join_date')}: '
                '${DateFormat('dd/MM/yyyy').format(DateTime.parse(m.joinDate))}\n'
                '${t('monthly_amount')}: ${m.monthlyAmount}'),
            isThreeLine: true,
            trailing: Chip(label: Text(m.isActive ? t('active') : t('inactive'))),
          ),
        ),
        Row(children: [
          stat(t('total_paid'), totals.paid, AppColors.green),
          stat(t('total_pending'), totals.pending, Colors.red),
        ]),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () async {
                if (await _confirm(m.isActive ? t('deactivate_q') : t('activate_q'))) {
                  await MemberRepo.setActive(m.id!, !m.isActive);
                  if (mounted) Navigator.pop(context, true);
                }
              },
              child: Text(m.isActive ? t('deactivate') : t('activate')),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
              onPressed: () async {
                if (!await _confirm(t('delete_q'))) return;
                final ok = await MemberRepo.deleteIfNoHistory(m.id!);
                if (!mounted) return;
                if (ok) {
                  Navigator.pop(context, true);
                } else {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(t('cannot_delete'))));
                }
              },
              child: Text(t('delete')),
            ),
          ),
        ]),
        if (acct != null)
          Card(
            child: ListTile(
              title: Text('${t('advance')}: Rs. ${acct!.advance}'),
              subtitle: Text('${t('last_payment')}: ${acct!.lastPayment ?? '-'}'),
              trailing: IconButton(
                icon: const Icon(Icons.picture_as_pdf, color: Colors.red),
                tooltip: t('statement_pdf'),
                onPressed: () => StatementService.share(m.id!),
              ),
            ),
          ),
        const SizedBox(height: 16),
        Text(t('history'), style: const TextStyle(fontWeight: FontWeight.bold)),
        if (pays.isEmpty)
          Padding(padding: const EdgeInsets.all(16), child: Text(t('no_payments'))),
        ...pays.map((p) => ListTile(
              leading: const Icon(Icons.payments, color: AppColors.green),
              title: Text('Rs. ${p['amount']}'),
              subtitle: Text('${p['paid_date']}  ${p['method'] ?? ''}'),
              trailing: p['status'] == 'confirmed'
                  ? IconButton(
                      icon: const Icon(Icons.undo),
                      onPressed: () async {
                        if (await _confirm(t('reverse_q'))) {
                          await ContributionRepo.reversePayment(p['id'] as int);
                          _load();
                        }
                      })
                  : Text('${p['status']}'),
            )),
      ]),
    );
  }
}
