import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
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
  int _secLeft = 300;
  Timer? _tick;
  int _tab = 0;
  int _bgIdx = 0;
  String _emoji = '❤️';

  static const _bgColors = [
    Color(0xFF18181B), Color(0xFF1E3A8A), Color(0xFF0F766E), Color(0xFF4C1D95),
    Color(0xFF831843), Color(0xFF9A3412), Color(0xFF14532D), Color(0xFF312E81),
  ];
  static const _icons = ['❤️', '🔥', '😎', '❄️', '🌸', '🎉', '🚀', '💎'];

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _secLeft = _secLeft > 0 ? _secLeft - 1 : 300);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<File?> _savePng() async {
    try {
      final b = _qrKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (b == null) return null;
      final img = await b.toImage(pixelRatio: 3.0);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return null;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/qr_${DateTime.now().millisecondsSinceEpoch}.png');
      await file.writeAsBytes(bytes.buffer.asUint8List());
      return file;
    } catch (_) {
      return null;
    }
  }
  @override
  Widget build(BuildContext context) {
    final user = tgService.currentUser;
    final uname = user?['usernames']?['editable_username']?.toString() ?? '';
    final tel = user?['phone_number']?.toString() ?? '';
    final link = uname.isNotEmpty ? 'https://t.me' : 'https://t.me';
    final bg = _bgColors[_bgIdx % _bgColors.length];
    final m = (_secLeft ~/ 60).toString();
    final s = (_secLeft % 60).toString().padLeft(2, '0');
    final label = uname.isNotEmpty ? '@$uname' : '+$tel';

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(context)),
                const Spacer(),
                TextButton.icon(
                  icon: const Icon(Icons.qr_code_scanner, color: Colors.white),
                  label: const Text('Сканировать', style: TextStyle(color: Colors.white)),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const QrScannerPlaceholderScreen())),
                ),
              ],
            ),
            const Spacer(),
            RepaintBoundary(
              key: _qrKey,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    QrImageView(data: link, size: 210, backgroundColor: Colors.white),
                    const SizedBox(height: 6),
                    Text(label, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text('Истекает через $m:$s', style: const TextStyle(color: Colors.white70)),
            const Spacer(),
            Wrap(
              spacing: 10,
              children: List.generate(_bgColors.length, (i) => GestureDetector(
                onTap: () => setState(() => _bgIdx = i),
                child: CircleAvatar(radius: 16, backgroundColor: _bgColors[i], child: i == _bgIdx ? const Icon(Icons.check, size: 16, color: Colors.white) : null),
              )),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  icon: const Icon(Icons.share, color: Colors.white),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: link));
                    final f = await _savePng();
                    final uid = tgService.currentUser?['id'];
                    if (f != null && uid != null) tgService.sendPhotoMessage(uid, f.path, link);
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ссылка скопирована')));
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.download, color: Colors.white),
                  onPressed: () async {
                    await _savePng();
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('QR-код сохранён')));
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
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
      appBar: AppBar(backgroundColor: Colors.black, iconTheme: const IconThemeData(color: Colors.white)),
      body: const Center(child: Icon(Icons.qr_code_scanner, color: Colors.white54, size: 120)),
    );
  }
}
class SettingsSearchScreen extends StatelessWidget {
  const SettingsSearchScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final items = [
      ('Аккаунт', const AccountScreen()),
      ('Настройки чатов', const ChatSettingsScreen()),
      ('Конфиденциальность', const PrivacySettingsScreen()),
      ('Уведомления и звуки', const NotificationsSettingsScreen()),
      ('Данные и память', const DataAndStorageScreen()),
      ('Папки с чатами', const ChatFoldersScreen()),
      ('Устройства', const DevicesScreen()),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Поиск по настройкам')),
      body: ListView(
        children: items.map((e) => ListTile(
          title: Text(e.$1),
          onTap: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => e.$2)),
        )).toList(),
      ),
    );
  }
}
