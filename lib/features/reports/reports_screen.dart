import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/strings.dart';
import '../../data/report_repository.dart';
import '../../services/report_exporter.dart';

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  Future<int?> _pickYear(BuildContext c) {
    final y = DateTime.now().year;
    return showDialog<int>(
      context: c,
      builder: (_) => SimpleDialog(children: [
        for (var i = y; i >= y - 5; i--)
          SimpleDialogOption(onPressed: () => Navigator.pop(c, i), child: Text('$i')),
      ]),
    );
  }

  Future<DateTime?> _pickDate(BuildContext c) => showDatePicker(
      context: c, initialDate: DateTime.now(),
      firstDate: DateTime(2000), lastDate: DateTime(2100));

  Future<void> _run(BuildContext context, String lang, String kind) async {
    ReportData? r;
    switch (kind) {
      case 'daily':
        final d = await _pickDate(context);
        if (d != null) r = await ReportRepo.daily(d, lang);
      case 'monthly':
        final d = await _pickDate(context);
        if (d != null) {
          r = await ReportRepo.monthly(
              '${d.year}-${d.month.toString().padLeft(2, '0')}', lang);
        }
      case 'yearly':
        final y = await _pickYear(context);
        if (y != null) r = await ReportRepo.yearly(y, lang);
      case 'members':
        r = await ReportRepo.members(lang);
      case 'outstanding':
        r = await ReportRepo.outstanding(lang);
      case 'expcat':
        final y = await _pickYear(context);
        if (y != null) r = await ReportRepo.expenseCategories(y, lang);
      case 'ledger':
        r = await ReportRepo.ledger(lang);
    }
    if (r == null || !context.mounted) return;
    final data = r;
    String t(String k) => tr(lang, k);
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text(data.title, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(data.subtitle)),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf, color: Colors.red),
            title: Text(t('export_pdf')),
            onTap: () { Navigator.pop(c); ReportExporter.sharePdf(data, lang); },
          ),
          ListTile(
            leading: const Icon(Icons.table_chart, color: Colors.green),
            title: Text(t('export_excel')),
            onTap: () { Navigator.pop(c); ReportExporter.shareExcel(data, lang); },
          ),
          ListTile(
            leading: const Icon(Icons.print),
            title: Text(t('print')),
            onTap: () { Navigator.pop(c); ReportExporter.printPdf(data, lang); },
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(langProvider);
    String t(String k) => tr(lang, k);
    final items = [
      ('daily', 'report_daily', Icons.today),
      ('monthly', 'report_monthly', Icons.calendar_month),
      ('yearly', 'report_yearly', Icons.calendar_today),
      ('members', 'report_members', Icons.groups),
      ('outstanding', 'report_outstanding', Icons.hourglass_bottom),
      ('expcat', 'report_expense_cat', Icons.pie_chart),
      ('ledger', 'report_ledger', Icons.menu_book),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(t('reports'))),
      body: ListView(children: [
        for (final i in items)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: ListTile(
              leading: Icon(i.$3), title: Text(t(i.$2)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _run(context, lang, i.$1),
            ),
          ),
      ]),
    );
  }
}
