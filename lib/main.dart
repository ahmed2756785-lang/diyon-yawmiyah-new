import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'data/database.dart';
import 'screens/home_screen.dart';
import 'utils/app_lock_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppDatabase.instance.getCurrency();
  runApp(const DiyonApp());
}

class DiyonApp extends StatelessWidget {
  const DiyonApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF176B5B);
    return MaterialApp(
      title: 'ديون يومية',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        scaffoldBackgroundColor: const Color(0xFFF5F7F6),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Color(0xFF18332D),
          centerTitle: false,
          elevation: 0,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E9E6))),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E9E6))),
        ),
        cardTheme: CardThemeData(
          color: Colors.white, elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Color(0xFFE8EEEB))),
        ),
      ),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl, child: child ?? const SizedBox.shrink()),
      home: const AppLockGate(),
    );
  }
}

class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key});
  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> {
  bool _checking = true;
  bool _locked = false;
  bool _busy = false;
  final _pin = TextEditingController();
  final _auth = LocalAuthentication();

  @override
  void initState() {
    super.initState();
    _checkLock();
  }

  Future<void> _checkLock() async {
    final enabled = await AppLockService.isEnabled();
    if (!mounted) return;
    setState(() { _locked = enabled; _checking = false; });
    if (enabled && await AppLockService.biometricEnabled()) {
      await _unlockBiometric();
    }
  }

  Future<void> _unlockBiometric() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final supported = await _auth.isDeviceSupported();
      final canBio = await _auth.canCheckBiometrics;
      if (supported && canBio) {
        final ok = await _auth.authenticate(
          localizedReason: 'تحقق من هويتك لفتح تطبيق ديون يومية',
          options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
        );
        if (ok && mounted) setState(() => _locked = false);
      }
    } catch (_) {
      // PIN remains available if biometrics are unavailable.
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlockPin() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await AppLockService.verifyPin(_pin.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) { _locked = false; _pin.clear(); }
    });
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('رمز الدخول غير صحيح')),
      );
    }
  }

  @override
  void dispose() { _pin.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    if (_checking) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (!_locked) return const HomeScreen();
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 92, height: 92,
                decoration: BoxDecoration(color: const Color(0xFF176B5B), borderRadius: BorderRadius.circular(26)),
                child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 52)),
              const SizedBox(height: 20),
              const Text('ديون يومية', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text('أدخل رمز PIN لفتح التطبيق', style: TextStyle(color: Colors.black54)),
              const SizedBox(height: 20),
              TextField(controller: _pin, obscureText: true, keyboardType: TextInputType.number,
                maxLength: 8, textAlign: TextAlign.center,
                decoration: const InputDecoration(labelText: 'رمز الدخول', prefixIcon: Icon(Icons.lock_outline))),
              const SizedBox(height: 10),
              SizedBox(width: double.infinity, child: FilledButton(
                onPressed: _busy ? null : _unlockPin,
                child: Text(_busy ? 'جارٍ التحقق...' : 'فتح التطبيق'))),
              const SizedBox(height: 8),
              FutureBuilder<bool>(
                future: AppLockService.biometricEnabled(),
                builder: (context, snap) => snap.data == true
                  ? TextButton.icon(onPressed: _busy ? null : _unlockBiometric,
                      icon: const Icon(Icons.fingerprint), label: const Text('فتح بالبصمة'))
                  : const SizedBox.shrink(),
              ),
              const SizedBox(height: 28),
              const Text('AHMED ALI AL- AHRAQ', style: TextStyle(color: Colors.grey, fontSize: 11)),
            ]),
          ),
        ),
      ),
    );
  }
}
