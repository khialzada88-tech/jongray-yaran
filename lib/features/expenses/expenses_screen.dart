import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/app_theme.dart';
import '../../core/strings.dart';
import '../../data/expenses_repository.dart';
import '../../data/ledger_repository.dart';
import '../ledger/ledger_screen.dart';
import 'expense_form.dart';

class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});
  @override
  ConsumerState<ExpensesScreen> createState() => _State();
}

class _State extends ConsumerState<ExpensesScreen> {
  List<Expense> _list = [];
  int _balance = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await ExpenseRepo.all();
    final b = await LedgerRepo.totals();
    if (mounted) setState(() { _list = l; _balance = b.balance; });
  }

  Color _c(String s) => switch (s) {
        'approved' => AppColors.green,
        'pending' => Colors.orange,
        _ => Colors.grey,
      };

  Future<void> _open([Expense? e]) async {
    final ok = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => ExpenseForm(expense: e)));
    if (ok == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    String t(String k) => tr(lang, k);
    return Scaffold(
      appBar: AppBar(title: Text(t('expenses')), actions: [
        IconButton(
          icon: const Icon(Icons.menu_book),
          tooltip: t('ledger'),
          onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const LedgerScreen()));
            _load();
          },
        ),
      ]),
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppColors.gold,
        onPressed: () => _open(),
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: Column(children: [
        Card(
          margin: const EdgeInsets.all(12),
          child: ListTile(
            leading: const Icon(Icons.account_balance_wallet, color: AppColors.darkGreen),
            title: Text(t('balance')),
            trailing: Text('Rs. $_balance',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
        ),
        Expanded(
          child: _list.isEmpty
              ? Center(child: Text(t('no_expenses')))
              : ListView.builder(
                  itemCount: _list.length,
                  itemBuilder: (_, i) {
                    final e = _list[i];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                      child: ListTile(
                        title: Text(e.title),
                        subtitle: Text('${e.cat(lang)}  •  '
                            '${DateFormat('dd/MM/yyyy').format(DateTime.parse(e.date))}'),
                        trailing: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text('Rs. ${e.amount}',
                                style: const TextStyle(fontWeight: FontWeight.bold)),
                            Text(t(e.status), style: TextStyle(color: _c(e.status), fontSize: 12)),
                          ],
                        ),
                        onTap: () => _open(e),
                      ),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
