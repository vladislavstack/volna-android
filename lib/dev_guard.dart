import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'package:flutter/material.dart';
import 'main.dart';

/// Служебный контроль доступа Volna (инструмент разработчика).
///
/// Приложение после авторизации читает файл volna_config.json из ветки master
/// репозитория и сверяет свой user_id со списком заблокированных. Проверка
/// выполняется локально: наружу не отправляется ничего, кроме обычного GET
/// запроса статического файла. Без интернета приложение НЕ блокируется.
///
/// Формат volna_config.json (положи его в корень репозитория):
/// {
///   "app_disabled": false,
///   "app_disabled_message": "",
///   "banned": [123456789, 987654321]
/// }
/// app_disabled: true — приложение закрывается для ВСЕХ (техработы).
/// banned: список user_id Telegram.
class DevGuard {
  DevGuard._();
  static final DevGuard instance = DevGuard._();

  static const String configUrl =
      'https://raw.githubusercontent.com/vladislavstack/volna-android/master/volna_config.json';

  bool _appDisabled = false;
  bool _banned = false;
  bool _checking = false;

  bool get isAppDisabled => _appDisabled;
  bool get isBanned => _banned;
  String message = '';

  int _currentUserId() {
    final me = tgService.currentUser;
    final v = me?['id'];
    if (v is int) return v;
    return int.tryParse('$v') ?? 0;
  }

  Future<void> check() async {
    if (_checking) return;
    _checking = true;
    Map<String, dynamic>? cfg;
    try {
      final client = io.HttpClient();
      client.connectionTimeout = const Duration(seconds: 10);
      final req = await client.getUrl(Uri.parse(configUrl));
      req.headers.set('User-Agent', 'Volna-Android-App');
      final res = await req.close();
      if (res.statusCode == 200) {
        final body = await res.transform(utf8.decoder).join();
        cfg = jsonDecode(body) as Map<String, dynamic>;
      }
      client.close();
    } catch (_) {
      // Нет сети или файл недоступен — не блокируем никого.
    }
    // Ждём, пока TDLib отдаст наш id (до ~12 секунд после запуска)
    int myId = _currentUserId();
    for (int i = 0; myId == 0 && i < 12; i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
      myId = _currentUserId();
    }
    if (cfg != null) {
      _appDisabled = cfg['app_disabled'] == true;
      final List<dynamic> banned = cfg['banned'] as List<dynamic>? ?? [];
      _banned = myId > 0 && banned.any((e) => '$e' == '$myId');
      message = (cfg['app_disabled_message'] ?? cfg['banned_message'] ?? '')
          .toString();
      // Обновляем интерфейс
      tgService.notifyListeners();
    }
    _checking = false;
  }
}

class DevBanScreen extends StatelessWidget {
  final bool appLevel;
  const DevBanScreen({super.key, this.appLevel = false});

  @override
  Widget build(BuildContext context) {
    final msg = DevGuard.instance.message;
    return Scaffold(
      backgroundColor: const Color(0xFF0B0E1A),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [Color(0xFFEF4444), Color(0xFFB91C1C)]),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Icon(Icons.block_rounded,
                    color: Colors.white, size: 44),
              ),
              const SizedBox(height: 22),
              Text(
                appLevel ? 'Волна временно недоступна' : 'Доступ ограничен',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Text(
                msg.isEmpty
                    ? (appLevel
                        ? 'Разработчик временно приостановил работу приложения. Загляните позже.'
                        : 'Ваш аккаунт заблокирован разработчиком Volna. Если вы считаете это ошибкой, свяжитесь с разработчиком.')
                    : msg,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white54, fontSize: 14, height: 1.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}