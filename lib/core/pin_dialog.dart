import 'package:flutter/material.dart';
import '../data/auth_service.dart';
import 'strings.dart';

/// Re-asks for the PIN before a sensitive operation. Returns true if correct.
Future<bool> askPin(BuildContext context, String lang) async {
  final c = TextEditingController();
  String? err;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(tr(lang, 'confirm')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr(lang, 'confirm_pin_action')),
          TextField(
            controller: c, obscureText: true, maxLength: 4, autofocus: true,
            keyboardType: TextInputType.number, textAlign: TextAlign.center,
            decoration: InputDecoration(counterText: '', errorText: err),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(lang, 'cancel'))),
          TextButton(
            onPressed: () async {
              if (await AuthService.verify(c.text.trim())) {
                if (ctx.mounted) Navigator.pop(ctx, true);
              } else {
                set(() => err = tr(lang, 'wrong_pin'));
              }
            },
            child: Text(tr(lang, 'confirm')),
          ),
        ],
      ),
    ),
  );
  return ok ?? false;
}
