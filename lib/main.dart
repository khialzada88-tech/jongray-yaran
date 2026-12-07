import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/app_theme.dart';
import 'core/lock.dart';
import 'core/strings.dart';
import 'data/auth_service.dart';
import 'data/database_helper.dart';
import 'features/auth/pin_screen.dart';
import 'features/home/home_shell.dart';
import 'features/splash/splash_screen.dart';

final navKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await DatabaseHelper.instance.db; // creates/migrates the database
  runApp(const ProviderScope(child: JongrayYaranApp()));
}

class JongrayYaranApp extends ConsumerStatefulWidget {
  const JongrayYaranApp({super.key});
  @override
  ConsumerState<JongrayYaranApp> createState() => _AppState();
}

class _AppState extends ConsumerState<JongrayYaranApp> with WidgetsBindingObserver {
  Timer? _timer;
  bool _unlocked = false;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.read(langProvider.notifier).load();
    ref.read(lockMinutesProvider.notifier).load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  Duration get _limit => Duration(minutes: ref.read(lockMinutesProvider));

  // Lock when the app was away longer than the inactivity limit.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (s == AppLifecycleState.resumed) {
      if (_unlocked && _pausedAt != null && DateTime.now().difference(_pausedAt!) > _limit) {
        _lock();
      }
      _pausedAt = null;
    }
  }

  void _reset() {
    if (!_unlocked) return;
    _timer?.cancel();
    _timer = Timer(_limit, _lock);
  }

  void _lock() {
    _timer?.cancel();
    _unlocked = false;
    navKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => _gate()), (r) => false);
  }

  Widget _gate() => FutureBuilder<bool>(
        future: AuthService.hasPin(),
        builder: (c, s) {
          if (!s.hasData) return const Scaffold(body: SizedBox());
          return PinScreen(
            setup: !s.data!,
            onSuccess: () {
              _unlocked = true;
              _reset();
              navKey.currentState!.pushReplacement(
                  MaterialPageRoute(builder: (_) => HomeShell(onLock: _lock)));
            },
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(langProvider);
    return MaterialApp(
      navigatorKey: navKey,
      title: 'JONGRAY YARAN',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: Locale(lang),
      supportedLocales: const [Locale('ur'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (c, child) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _reset(),
        child: child,
      ),
      home: SplashScreen(next: (_) => _gate()),
    );
  }
}
