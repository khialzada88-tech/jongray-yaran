import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/lock.dart';
import '../../core/pin_dialog.dart';
import '../../core/strings.dart';
import '../../data/auth_service.dart';
import '../../data/database_helper.dart';
import '../../data/settings_repository.dart';
import '../ledger/ledger_screen.dart';
import '../reports/reports_screen.dart';
import 'backup_screen.dart';

const appVersion = '1.0.0';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key, required this.onLock});
  final VoidCallback onLock;
  @override
  ConsumerState<SettingsScreen> createState() => _State();
}

class _State extends ConsumerState<SettingsScreen> {
  Map<String, String> v = {};
  static const _keys = ['default_contribution', 'group_name', 'admin_name', 'opening_balance', 'currency'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final m = <String, String>{};
    for (final k in _keys) {
      m[k] = await SettingsRepo.get(k) ?? '';
    }
    if (mounted) setState(() => v = m);
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _edit(String key, String label,
      {bool numeric = false, bool needPin = false, bool positive = false}) async {
    final lang = ref.read(langProvider);
    String t(String k) => tr(lang, k);
    if (needPin && !await askPin(context, lang)) return;
    if (!mounted) return;
    final c = TextEditingController(text: v[key]);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: TextField(
            controller: c, autofocus: true,
            keyboardType: numeric ? TextInputType.number : TextInputType.text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(t('save'))),
        ],
      ),
    );
    if (res == null) return;
    if (numeric) {
      final n = int.tryParse(res);
      if (n == null || n < 0 || (positive && n == 0)) {
        _snack(t('invalid_amount'));
        return;
      }
    }
    final old = v[key];
    await SettingsRepo.set(key, res);
    await AuditRepo.log(await DatabaseHelper.instance.db, 'CHANGE_SETTING', 'settings',
        null, oldValue: '$key=$old', newValue: '$key=$res');
    _load();
  }

  Future<void> _changePin() async {
    final lang = ref.read(langProvider);
    String t(String k) => tr(lang, k);
    final o = TextEditingController(), n = TextEditingController(), c = TextEditingController();
    String? err;
    Widget f(TextEditingController x, String l) => TextField(
        controller: x, obscureText: true, maxLength: 4,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: l, counterText: ''));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(t('change_pin')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            f(o, t('old_pin')), f(n, t('new_pin')), f(c, t('confirm_pin')),
            if (err != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(err!, style: const TextStyle(color: Colors.red)),
              ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))),
            TextButton(
              onPressed: () async {
                if (!await AuthService.verify(o.text.trim())) {
                  set(() => err = t('wrong_pin'));
                } else if (!RegExp(r'^\d{4}$').hasMatch(n.text.trim())) {
                  set(() => err = t('pin_len'));
                } else if (n.text.trim() != c.text.trim()) {
                  set(() => err = t('pin_mismatch'));
                } else {
                  await AuthService.setPin(n.text.trim());
                  if (ctx.mounted) Navigator.pop(ctx, true);
                }
              },
              child: Text(t('save')),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await AuditRepo.log(await DatabaseHelper.instance.db, 'CHANGE_PIN', 'settings', null);
      _snack(t('pin_changed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    final lockMin = ref.watch(lockMinutesProvider);
    String t(String k) => tr(lang, k);
    Widget nav(IconData i, String l, Widget Function() page) => ListTile(
        leading: Icon(i), title: Text(l), trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page())));
    return Scaffold(
      appBar: AppBar(title: Text(t('settings'))),
      body: ListView(children: [
        ListTile(
          leading: const Icon(Icons.language),
          title: Text(t('language')),
          trailing: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'ur', label: Text('اردو')),
              ButtonSegment(value: 'en', label: Text('English')),
            ],
            selected: {lang},
            onSelectionChanged: (s) => ref.read(langProvider.notifier).setLang(s.first),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.groups),
          title: Text(t('group_name')), subtitle: Text(v['group_name'] ?? ''),
          onTap: () => _edit('group_name', t('group_name')),
        ),
        ListTile(
          leading: const Icon(Icons.person),
          title: Text(t('admin_name')), subtitle: Text(v['admin_name'] ?? ''),
          onTap: () => _edit('admin_name', t('admin_name')),
        ),
        ListTile(
          leading: const Icon(Icons.payments),
          title: Text(t('default_contribution')), subtitle: Text('Rs. ${v['default_contribution'] ?? ''}'),
          onTap: () => _edit('default_contribution', t('default_contribution'),
              numeric: true, positive: true),
        ),
        ListTile(
          leading: const Icon(Icons.account_balance),
          title: Text(t('opening_balance')), subtitle: Text('Rs. ${v['opening_balance'] ?? '0'}'),
          onTap: () => _edit('opening_balance', t('opening_balance'), numeric: true, needPin: true),
        ),
        ListTile(
          leading: const Icon(Icons.currency_exchange),
          title: Text(t('currency')), subtitle: Text(v['currency'] ?? 'PKR'),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.timer),
          title: Text(t('lock_after')),
          trailing: DropdownButton<int>(
            value: [1, 2, 5, 10].contains(lockMin) ? lockMin : 2,
            items: [1, 2, 5, 10]
                .map((m) => DropdownMenuItem(value: m, child: Text('$m ${t('minutes')}')))
                .toList(),
            onChanged: (m) => ref.read(lockMinutesProvider.notifier).setMinutes(m!),
          ),
        ),
        ListTile(leading: const Icon(Icons.pin), title: Text(t('change_pin')), onTap: _changePin),
        nav(Icons.backup, t('backup_restore'), () => BackupScreen(onRestored: widget.onLock)),
        const Divider(),
        nav(Icons.assessment, t('reports'), () => const ReportsScreen()),
        nav(Icons.menu_book, t('ledger'), () => const LedgerScreen()),
        ListTile(
          leading: const Icon(Icons.info),
          title: Text(t('about')), subtitle: Text('${t('version')} $appVersion'),
          onTap: () => showAboutDialog(
            context: context,
            applicationName: t('app_name'),
            applicationVersion: appVersion,
            applicationIcon: SizedBox(width: 48, height: 48,
                child: Image.asset('assets/images/logo.png')),
            children: [Text(t('about_text'))],
          ),
        ),
        ListTile(leading: const Icon(Icons.lock), title: Text(t('logout')), onTap: widget.onLock),
      ]),
    );
  }
}
