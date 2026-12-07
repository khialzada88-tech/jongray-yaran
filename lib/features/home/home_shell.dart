import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/strings.dart';
import '../contributions/contributions_screen.dart';
import '../expenses/expenses_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../members/members_screen.dart';
import '../settings/settings_screen.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, required this.onLock});
  final VoidCallback onLock;
  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _i = 0;
  int _tick = 0; // rebuilds the dashboard each time its tab is opened
  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    String t(String k) => tr(lang, k);
    Widget soon(String k) => Scaffold(
        appBar: AppBar(title: Text(t(k))),
        body: Center(child: Text(t('coming_soon'))));
    final pages = [
      DashboardScreen(key: ValueKey(_tick)),
      const MembersScreen(),
      const ContributionsScreen(),
      const ExpensesScreen(),
      SettingsScreen(onLock: widget.onLock),
    ];
    return Scaffold(
      body: IndexedStack(index: _i, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        onDestinationSelected: (v) => setState(() { if (v == 0) _tick++; _i = v; }),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.dashboard), label: t('dashboard')),
          NavigationDestination(icon: const Icon(Icons.people), label: t('members')),
          NavigationDestination(icon: const Icon(Icons.payments), label: t('contributions')),
          NavigationDestination(icon: const Icon(Icons.receipt_long), label: t('expenses')),
          NavigationDestination(icon: const Icon(Icons.settings), label: t('settings')),
        ],
      ),
    );
  }
}
