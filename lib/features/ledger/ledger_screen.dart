import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/app_theme.dart';
import '../../core/strings.dart';
import '../../data/ledger_repository.dart';
import '../../data/members_repository.dart';

class LedgerScreen extends ConsumerStatefulWidget {
  const LedgerScreen({super.key});
  @override
  ConsumerState<LedgerScreen> createState() => _State();
}

class _State extends ConsumerState<LedgerScreen> {
  List<LedgerEntry> _rows = [];
  List<Member> _members = [];
  DateTimeRange? _range;
  int? _memberId;
  String? _type;
  bool _asc = false;
  ({int opening, int income, int expense, int balance})? _tot;

  @override
  void initState() {
    super.initState();
    MemberRepo.all().then((m) { if (mounted) setState(() => _members = m); });
    _load();
  }

  Future<void> _load() async {
    final r = await LedgerRepo.query(
        range: _range, memberId: _memberId, type: _type, asc: _asc);
    final t = await LedgerRepo.totals();
    if (mounted) setState(() { _rows = r; _tot = t; });
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    String t(String k) => tr(lang, k);
    final f = DateFormat('dd/MM/yyyy HH:mm');
    return Scaffold(
      appBar: AppBar(title: Text(t('ledger')), actions: [
        IconButton(
          icon: Icon(_asc ? Icons.arrow_upward : Icons.arrow_downward),
          onPressed: () { setState(() => _asc = !_asc); _load(); },
        ),
      ]),
      body: Column(children: [
        if (_tot != null)
          Card(
            margin: const EdgeInsets.all(12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                for (final e in [
                  (t('income'), _tot!.income, AppColors.green),
                  (t('expense'), _tot!.expense, Colors.red),
                  (t('balance'), _tot!.balance, Colors.black87),
                ])
                  Expanded(child: Column(children: [
                    Text(e.$1, style: const TextStyle(fontSize: 12)),
                    Text('Rs. ${e.$2}',
                        style: TextStyle(fontWeight: FontWeight.bold, color: e.$3)),
                  ])),
              ]),
            ),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            DropdownButton<String?>(
              value: _type, hint: Text(t('type')),
              items: [
                DropdownMenuItem(value: null, child: Text(t('all'))),
                DropdownMenuItem(value: 'income', child: Text(t('income'))),
                DropdownMenuItem(value: 'expense', child: Text(t('expense'))),
              ],
              onChanged: (v) { setState(() => _type = v); _load(); },
            ),
            const SizedBox(width: 12),
            DropdownButton<int?>(
              value: _memberId, hint: Text(t('member')),
              items: [
                DropdownMenuItem(value: null, child: Text(t('all'))),
                ..._members.map((m) =>
                    DropdownMenuItem(value: m.id, child: Text(m.displayName(lang)))),
              ],
              onChanged: (v) { setState(() => _memberId = v); _load(); },
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.date_range),
              label: Text(_range == null
                  ? t('date_range')
                  : '${DateFormat('dd/MM/yy').format(_range!.start)} - '
                    '${DateFormat('dd/MM/yy').format(_range!.end)}'),
              onPressed: () async {
                final r = await showDateRangePicker(context: context,
                    firstDate: DateTime(2000), lastDate: DateTime(2100));
                if (r != null) { setState(() => _range = r); _load(); }
              },
            ),
            if (_range != null)
              IconButton(icon: const Icon(Icons.clear),
                  onPressed: () { setState(() => _range = null); _load(); }),
          ]),
        ),
        Expanded(
          child: _rows.isEmpty
              ? Center(child: Text(t('no_txn')))
              : ListView.builder(
                  itemCount: _rows.length,
                  itemBuilder: (_, i) {
                    final r = _rows[i];
                    final inc = r.type == 'income';
                    final dim = r.status != 'confirmed';
                    return ListTile(
                      dense: true,
                      leading: Icon(inc ? Icons.south_west : Icons.north_east,
                          color: dim ? Colors.grey : (inc ? AppColors.green : Colors.red)),
                      title: Text(r.description,
                          style: TextStyle(color: dim ? Colors.grey : null)),
                      subtitle: Text('${r.code}\n${f.format(DateTime.parse(r.datetime))}'
                          '${r.memberName == null ? '' : '  •  ${r.memberName}'}  •  ${r.recordedBy}'),
                      isThreeLine: true,
                      trailing: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('Rs. ${r.amount}', style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: dim ? Colors.grey : (inc ? AppColors.green : Colors.red),
                              decoration: r.status == 'reversed' ? TextDecoration.lineThrough : null)),
                          Text(t(r.status), style: const TextStyle(fontSize: 11)),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
