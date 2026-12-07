import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_theme.dart';
import '../../core/strings.dart';
import '../../data/dashboard_repository.dart';
import '../reports/reports_screen.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});
  @override
  ConsumerState<DashboardScreen> createState() => _State();
}

class _State extends ConsumerState<DashboardScreen> {
  DashboardData? _d;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final d = await DashboardRepo.load();
    if (mounted) setState(() => _d = d);
  }

  Widget _stat(String label, String value, IconData icon, Color c) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: c),
            const SizedBox(height: 4),
            Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: c)),
            Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
          ]),
        ),
      );

  Widget _chart(String title, List<String> labels, List<List<int>> series, List<Color> colors) {
    final maxV = series.expand((e) => e).fold<int>(0, (a, b) => b > a ? b : a);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          SizedBox(
            height: 150,
            child: BarChart(BarChartData(
              maxY: maxV == 0 ? 100 : maxV * 1.2,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              barTouchData: BarTouchData(enabled: true),
              titlesData: FlTitlesData(
                leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (v, meta) => SideTitleWidget(
                      axisSide: meta.axisSide,
                      child: Text(labels[v.toInt()].substring(5),
                          style: const TextStyle(fontSize: 10)),
                    ),
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < labels.length; i++)
                  BarChartGroupData(x: i, barRods: [
                    for (var s = 0; s < series.length; s++)
                      BarChartRodData(
                          toY: series[s][i].toDouble(), color: colors[s],
                          width: series.length > 1 ? 8 : 14,
                          borderRadius: BorderRadius.circular(3)),
                  ]),
              ],
            )),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    String t(String k) => tr(lang, k);
    final d = _d;
    return Scaffold(
      appBar: AppBar(title: Text(t('dashboard')), actions: [
        IconButton(
          icon: const Icon(Icons.assessment),
          tooltip: t('reports'),
          onPressed: () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => const ReportsScreen())),
        ),
      ]),
      body: d == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.all(12), children: [
                GridView.count(
                  crossAxisCount: 2, shrinkWrap: true, childAspectRatio: 1.5,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 4, crossAxisSpacing: 4,
                  children: [
                    _stat(t('total_members'), '${d.totalMembers}', Icons.groups, AppColors.darkGreen),
                    _stat(t('active_members'), '${d.activeMembers}', Icons.person, AppColors.green),
                    _stat(t('expected_monthly'), 'Rs. ${d.expected}', Icons.event_note, Colors.blueGrey),
                    _stat(t('total_collected'), 'Rs. ${d.collected}', Icons.savings, AppColors.green),
                    _stat(t('pending_contrib'), 'Rs. ${d.pending}', Icons.hourglass_bottom, Colors.red),
                    _stat(t('total_expenses'), 'Rs. ${d.expenses}', Icons.shopping_cart, Colors.deepOrange),
                    _stat(t('available_balance'), 'Rs. ${d.balance}', Icons.account_balance_wallet, AppColors.darkGreen),
                    _stat(t('prev_balance'), 'Rs. ${d.prevBalance}', Icons.history, AppColors.gold),
                  ],
                ),
                _chart(t('monthly_collection'), d.months, [d.income], [AppColors.green]),
                _chart(t('monthly_expense'), d.months, [d.spend], [Colors.deepOrange]),
                _chart(t('income_vs_expense'), d.months, [d.income, d.spend],
                    [AppColors.green, Colors.deepOrange]),
                Card(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(t('recent_txn'), style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    if (d.recent.isEmpty)
                      Padding(padding: const EdgeInsets.all(12), child: Text(t('no_txn'))),
                    ...d.recent.map((e) => ListTile(
                          dense: true, title: Text(e.description),
                          subtitle: Text(e.datetime.substring(0, 10)),
                          trailing: Text('Rs. ${e.amount}', style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: e.type == 'income' ? AppColors.green : Colors.red)),
                        )),
                  ]),
                ),
                Card(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(t('outstanding'), style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    if (d.outstanding.isEmpty)
                      Padding(padding: const EdgeInsets.all(12), child: Text(t('none'))),
                    ...d.outstanding.map((o) => ListTile(
                          dense: true, title: Text(o.name(lang)),
                          trailing: Text('Rs. ${o.pending}',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
                        )),
                  ]),
                ),
                const SizedBox(height: 24),
              ]),
            ),
    );
  }
}
