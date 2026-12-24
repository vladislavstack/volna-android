import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:crypto/crypto.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path_provider/path_provider.dart';

// Блокировка приложения: PIN-код (sha256) и/или биометрия (отпечаток/лицо).
class AppLockStore {
  static final AppLockStore instance = AppLockStore._();
  AppLockStore._();

  bool enabled = false;
  String? pinHash;

  File? _file;
  Future<File> get file async {
    _file ??= File('${(await getTemporaryDirectory()).path}/volna_lock.json');
    return _file!;
  }

  Future<void> load() async {
    try {
      final f = await file;
      if (!await f.exists()) return;
      final d = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      enabled = d['enabled'] == true;
      pinHash = d['pin_hash']?.toString();
      if (pinHash == null || pinHash!.isEmpty) enabled = false;
    } catch (_) {}
  }

  Future<void> save() async {
    try {
      final f = await file;
      await f.writeAsString(jsonEncode({'enabled': enabled, 'pin_hash': pinHash ?? ''}));
    } catch (_) {}
  }

  void setPin(String pin) {
    pinHash = sha256.convert(utf8.encode(pin.trim())).toString();
    enabled = true;
  }

  bool checkPin(String pin) => pinHash != null && pinHash == sha256.convert(utf8.encode(pin.trim())).toString();
}

class AppLockGate extends StatefulWidget {
  final VoidCallback onUnlocked;
  const AppLockGate({super.key, required this.onUnlocked});

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> {
  final TextEditingController _pinCtrl = TextEditingController();
  bool _canBiometric = false;
  bool _busy = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _checkBiometric();
  }

  Future<void> _checkBiometric() async {
    try {
      final auth = LocalAuthentication();
      final can = await auth.canCheckBiometrics;
      if (mounted) setState(() => _canBiometric = can);
    } catch (_) {}
  }

  Future<void> _biometric() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final auth = LocalAuthentication();
      final ok = await auth.authenticate(
        localizedReason: 'Разблокируйте Волна',
        options: const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
      );
      if (ok) widget.onUnlocked();
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
  }

  void _pin() {
    if (AppLockStore.instance.checkPin(_pinCtrl.text)) {
      widget.onUnlocked();
    } else {
      setState(() => _error = 'Неверный PIN-код');
      _pinCtrl.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0B10),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.lock_outline, color: Color(0xFF00F5D4), size: 56),
                const SizedBox(height: 16),
                const Text('Волна заблокирована', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 28),
                TextField(
                  controller: _pinCtrl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 22, letterSpacing: 8),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: 'PIN-код',
                    hintStyle: const TextStyle(color: Colors.white24),
                    filled: true,
                    fillColor: const Color(0xFF131622),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                  onSubmitted: (_) => _pin(),
                ),
                if (_error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                  ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _pin,
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF00F5D4), foregroundColor: Colors.black),
                  child: const Text('Войти'),
                ),
                if (_canBiometric)
                  IconButton(
                    icon: const Icon(Icons.fingerprint, color: Color(0xFF00F5D4), size: 44),
                    onPressed: _busy ? null : _biometric,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
} 