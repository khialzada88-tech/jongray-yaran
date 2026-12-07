import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The PIN is never stored. Only a salted SHA-256 hash lives in secure storage.
class AuthService {
  static const _store = FlutterSecureStorage();

  static String _hash(String salt, String pin) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  static Future<bool> hasPin() async => (await _store.read(key: 'pin_hash')) != null;

  static Future<void> setPin(String pin) async {
    final salt = base64Url.encode(List<int>.generate(16, (_) => Random.secure().nextInt(256)));
    await _store.write(key: 'pin_salt', value: salt);
    await _store.write(key: 'pin_hash', value: _hash(salt, pin));
  }

  static Future<bool> verify(String pin) async {
    final salt = await _store.read(key: 'pin_salt');
    final h = await _store.read(key: 'pin_hash');
    if (salt == null || h == null) return false;
    return _hash(salt, pin) == h;
  }
}
