import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/pin_dialog.dart';
import '../../core/strings.dart';
import '../../services/backup_service.dart';

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key, required this.onRestored});
  final VoidCallback onRestored;
  @override
  ConsumerState<BackupScreen> createState() => _State();
}

class _State extends ConsumerState<BackupScreen> {
  String? _last;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final l = await BackupService.lastBackup();
    if (mounted) setState(() => _last = l);
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _do(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
    } catch (e) {
      _snack('$e');
    }
    if (mounted) setState(() => _busy = false);
    _refresh();
  }

  Future<void> _restore() async {
    final lang = ref.read(langProvider);
    String t(String k) => tr(lang, k);
    ValidBackup? v;
    try {
      v = await BackupService.pickAndValidate();
    } on FormatException {
      _snack(t('backup_invalid'));
      return;
    }
    if (v == null || !mounted) return;
    final i = v.info;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('restore_backup')),
        content: Text('${t('backup_valid')}\n\n${i.created.substring(0, 16).replaceFirst('T', ' ')}\n'
            '${t('members')}: ${i.members}  •  ${t('payments')}: ${i.payments}  •  ${t('expenses')}: ${i.expenses}\n\n'
            '${t('restore_q')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('restore_backup'))),
        ],
      ),
    );
    if (ok != true || !mounted || !await askPin(context, lang)) return;
    await _do(() => BackupService.restore(v!));
    if (mounted) {
      _snack(t('restore_done'));
      widget.onRestored();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    String t(String k) => tr(lang, k);
    Widget btn(IconData i, String l, VoidCallback f) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
                icon: Icon(i), label: Text(l), onPressed: _busy ? null : f),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(t('backup_restore'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.history),
            title: Text(t('last_backup')),
            subtitle: Text(_last == null
                ? t('never')
                : _last!.substring(0, 16).replaceFirst('T', ' ')),
          ),
        ),
        Text(t('backup_note')),
        const SizedBox(height: 12),
        if (_busy) const LinearProgressIndicator(),
        btn(Icons.save_alt, t('create_backup'), () => _do(() async {
              final ok = await BackupService.saveToPhone();
              _snack(ok ? t('backup_saved') : t('backup_kept_in_app'));
            })),
        btn(Icons.share, t('share_backup'), () => _do(BackupService.share)),
        btn(Icons.storage, t('export_db'), () => _do(BackupService.exportDatabase)),
        btn(Icons.restore, t('restore_backup'), _restore),
      ]),
    );
  }
}
