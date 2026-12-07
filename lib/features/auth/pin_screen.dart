import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_theme.dart';
import '../../core/strings.dart';
import '../../data/auth_service.dart';

class PinScreen extends ConsumerStatefulWidget {
  const PinScreen({super.key, required this.setup, required this.onSuccess});
  final bool setup;
  final VoidCallback onSuccess;
  @override
  ConsumerState<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends ConsumerState<PinScreen> {
  final _pin = TextEditingController();
  final _pin2 = TextEditingController();
  String? _error;

  Future<void> _submit() async {
    final t = (String k) => tr(ref.read(langProvider), k);
    final pin = _pin.text.trim();
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      setState(() => _error = t('pin_len'));
      return;
    }
    if (widget.setup) {
      if (pin != _pin2.text.trim()) {
        setState(() => _error = t('pin_mismatch'));
        return;
      }
      await AuthService.setPin(pin);
      widget.onSuccess();
    } else if (await AuthService.verify(pin)) {
      widget.onSuccess();
    } else {
      setState(() => _error = t('wrong_pin'));
      _pin.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    String t(String k) => tr(lang, k);
    InputDecoration deco(String label) => InputDecoration(
        labelText: label, counterText: '', border: const OutlineInputBorder());
    return Scaffold(
      backgroundColor: AppColors.darkGreen,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.lock, size: 48, color: AppColors.gold),
                  const SizedBox(height: 8),
                  Text(t('app_name'),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _pin, obscureText: true, maxLength: 4,
                    keyboardType: TextInputType.number, textAlign: TextAlign.center,
                    decoration: deco(widget.setup ? t('create_pin') : t('enter_pin')),
                    onSubmitted: (_) => widget.setup ? null : _submit(),
                  ),
                  if (widget.setup) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _pin2, obscureText: true, maxLength: 4,
                      keyboardType: TextInputType.number, textAlign: TextAlign.center,
                      decoration: deco(t('confirm_pin')),
                    ),
                  ],
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(_error!, style: const TextStyle(color: Colors.red)),
                    ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(onPressed: _submit, child: Text(t('confirm'))),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
