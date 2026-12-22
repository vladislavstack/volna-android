import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'main.dart';
import 'theme_manager.dart';
import 'account_screen.dart';
import 'chat_settings_screen.dart';
import 'privacy_and_devices.dart';
import 'notifications_settings_screen.dart';
import 'data_storage_screen.dart';
import 'chat_folders_screen.dart';

class QrProfileScreen extends StatefulWidget {
  const QrProfileScreen({super.key});
  @override
  State<QrProfileScreen> createState() => _QrProfileScreenState();
}

class _QrProfileScreenState extends State<QrProfileScreen> {
  final GlobalKey _qrKey = GlobalKey();
  int _secondsLeft = 300;
  Timer? _timer;
  int _mode = 0; // 0: палитра, 1: эмодзи, 2: фон
  int _colorIndex = 0;
  String _selectedEmoji = '❤️';

  static const List<Color> _palette = [
    Color(0xFF18181B),
    Color(0xFF1E3A8A),
    Color(0xFF0F766E),
    Color(0xFF4C1D95),
    Color(0xFF831843),
    Color(0xFF9A3412),
    Color(0xFF14532D),
    Color(0xFF312E81),
    Color(0xFF701A75),
    Color(0xFF064E3B),
    Color(0xFF1E293B),
    Color(0xFF7F1D1D),
    Color(0xFF0369A1),
    Color(0xFF6D28D9),
    Color(0xFF047857),
    Color(0xFFB45309),
  ];

  static const List<String> _emojis = [
    '❤️', '🔥', '😎', '❄️', '🌸', '🎉', '🚀', '🏆',
    '👻', '🦋', '💎', '🦄', '🧸', '🦊', '🐱', '🐥',
  ];

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (_secondsLeft > 0) {
          _secondsLeft--;
        } else {
          _secondsLeft = 300;
        }
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<File?> _captureQrPng() async {
    try {
      final boundary = _qrKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final img = await boundary.toImage(pixelRatio: 3.0);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return null;
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/volna_qr_${DateTime.now().millisecondsSinceEpoch}.png');
      await f.writeAsBytes(data.buffer.asUint8List());
      return f;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = tgService.currentUser;
    final username = u?['usernames']?['editable_username']?.toString() ?? '';
    final phone = u?['phone_number']?.toString() ?? '';
    final qrData = username.isNotEmpty ? 'https://t.me' : 'https://t.me';
    final bgColor = _palette[_colorIndex % _palette.length];
    final mins = (_secondsLeft ~/ 60).toString();
    final secs = (_secondsLeft % 60).toString().padLeft(2, '0');

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: Column(
          children: [
            // Верхние кнопки: закрыть и Сканировать QR-код
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: Colors.black38,
                    child: IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  const Spacer(),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black38,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                    ),
                    icon: const Icon(Icons.qr_code_scanner, size: 19),
                    label: const Text('Сканировать QR-код', style: TextStyle(fontWeight: FontWeight.w600)),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const QrScannerPlaceholderScreen())),
                  ),
                ],
              ),
            ),
            const Spacer(),

            // Белая карточка с QR-кодом
            RepaintBoundary(
              key: _qrKey,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 24, offset: Offset(0, 10))],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    QrImageView(
                      data: qrData,
                      version: QrVersions.auto,
                      size: 215,
                      backgroundColor: Colors.white,
                      eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: Colors.black),
                      dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: Colors.black),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      username.isNotEmpty ? '@$username' : '+$phone',
                      style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Таймер действия QR-кода
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(16)),
              child: Text('Истекает через $mins:$secs', style: const TextStyle(color: Colors.white, fontSize: 13)),
            ),
            const Spacer(),

            // Палитра цветов или эмодзи
            if (_mode == 0)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(22)),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: List.generate(_palette.length, (i) {
                    final sel = i == _colorIndex;
                    return GestureDetector(
                      onTap: () => setState(() => _colorIndex = i),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: _palette[i],
                          shape: BoxShape.circle,
                          border: Border.all(color: sel ? Colors.white : Colors.white24, width: sel ? 2.5 : 1),
                        ),
                      ),
                    );
                  }),
                ),
              )
            else if (_mode == 1)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(22)),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: _emojis.map((em) {
                    final sel = em == _selectedEmoji;
                    return GestureDetector(
                      onTap: () => setState(() => _selectedEmoji = em),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: sel ? Colors.white24 : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(em, style: const TextStyle(fontSize: 24)),
                      ),
                    );
                  }).toList(),
                ),
              ),
            const SizedBox(height: 12),

            // Нижняя панель кнопок: Поделиться, Палитра/Эмодзи, Скачать
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: Colors.black38,
                    child: IconButton(
                      icon: const Icon(Icons.share_outlined, color: Colors.white),
                      onPressed: () async {
                        final f = await _captureQrPng();
                        if (f != null) {
                          await Share.shareXFiles([XFile(f.path)], text: qrData);
                        } else {
                          await Clipboard.setData(ClipboardData(text: qrData));
                          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ссылка скопирована')));
                        }
                      },
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(24)),
                    child: Row(
                      children: [
                        IconButton(
                          icon: Icon(Icons.palette_outlined, color: _mode == 0 ? Colors.white : Colors.white54),
                          onPressed: () => setState(() => _mode = 0),
                        ),
                        IconButton(
                          icon: Icon(Icons.emoji_emotions_outlined, color: _mode == 1 ? Colors.white : Colors.white54),
                          onPressed: () => setState(() => _mode = 1),
                        ),
                      ],
                    ),
                  ),
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: Colors.black38,
                    child: IconButton(
                      icon: const Icon(Icons.download_outlined, color: Colors.white),
                      onPressed: () async {
                        await _captureQrPng();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('QR-код сохранён')),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class QrScannerPlaceholderScreen extends StatelessWidget {
  const QrScannerPlaceholderScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: CircleAvatar(
                  backgroundColor: Colors.white12,
                  child: IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
              ),
            ),
            const Spacer(),
            const Text('Сканировать QR-код', style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold)),
            const SizedBox(height: 24),
            Container(
              width: 230,
              height: 230,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Center(child: Icon(Icons.qr_code_scanner, color: Colors.white38, size: 80)),
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

class SettingsSearchScreen extends StatefulWidget {
  const SettingsSearchScreen({super.key});
  @override
  State<SettingsSearchScreen> createState() => _SettingsSearchScreenState();
}

class _SettingsSearchScreenState extends State<SettingsSearchScreen> {
  final _ctrl = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = VolnaThemeManager.instance.current;
    final subColor = theme.isDark ? Colors.white54 : Colors.black54;

    final items = [
      {'title': 'Аккаунт', 'sub': 'Номер, имя пользователя, «О себе»', 'screen': const AccountScreen()},
      {'title': 'Настройки чатов', 'sub': 'Обои, размер текста, тема', 'screen': const ChatSettingsScreen()},
      {'title': 'Конфиденциальность', 'sub': 'Время захода, устройства, ключи доступа', 'screen': const PrivacySettingsScreen()},
      {'title': 'Уведомления и звуки', 'sub': 'Звуки, звонки, счётчик сообщений', 'screen': const NotificationsSettingsScreen()},
      {'title': 'Данные и память', 'sub': 'Использование памяти, автозагрузка медиа', 'screen': const DataAndStorageScreen()},
      {'title': 'Использование памяти', 'sub': 'Очистка кэша, максимальный размер кэша', 'screen': const StorageUsageScreen()},
      {'title': 'Папки с чатами', 'sub': 'Создание и сортировка папок', 'screen': const ChatFoldersScreen()},
      {'title': 'Устройства', 'sub': 'Активные сеансы и QR-вход', 'screen': const DevicesScreen()},
    ];

    final filtered = items.where((it) {
      if (_q.isEmpty) return true;
      return (it['title'] as String).toLowerCase().contains(_q) || (it['sub'] as String).toLowerCase().contains(_q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Поиск по настройкам...', border: InputBorder.none),
          onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
        ),
        actions: [
          if (_q.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () {
                _ctrl.clear();
                setState(() => _q = '');
              },
            ),
        ],
      ),
      body: ListView.builder(
        itemCount: filtered.length,
        itemBuilder: (ctx, i) {
          final item = filtered[i];
          return ListTile(
            leading: Icon(Icons.settings_outlined, color: theme.primary),
            title: Text(item['title'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(item['sub'] as String, style: TextStyle(color: subColor, fontSize: 12.5)),
            onTap: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => item['screen'] as Widget)),
          );
        },
      ),
    );
  }
}
