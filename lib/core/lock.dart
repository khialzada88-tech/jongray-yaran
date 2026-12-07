import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/settings_repository.dart';

/// Minutes of inactivity before the app locks and asks for the PIN again.
class LockMinutes extends Notifier<int> {
  @override
  int build() => 2;
  Future<void> load() async =>
      state = int.tryParse(await SettingsRepo.get('lock_minutes') ?? '') ?? 2;
  Future<void> setMinutes(int m) async {
    await SettingsRepo.set('lock_minutes', '$m');
    state = m;
  }
}

final lockMinutesProvider = NotifierProvider<LockMinutes, int>(LockMinutes.new);
