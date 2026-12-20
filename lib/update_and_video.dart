import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

class VolnaUpdater {
  // ВПИШИТЕ ВАШ ЛОГИН GITHUB И ИМЯ РЕПОЗИТОРИЯ:
  static const String githubOwner = 'vladislavstack';
  static const String githubRepo = 'volna-android';
  static const String currentVersion = 'v3.36.0';

  static Future<void> checkForUpdates(BuildContext context, {bool showNoUpdatesToast = false}) async {
    if (githubOwner.contains('вставьте')) return;
    try {
      final client = HttpClient();
      final req = await client.getUrl(Uri.parse('https://github.com'));
      req.headers.set('User-Agent', 'Volna-Android-App');
      final res = await req.close();
      if (res.statusCode != 200) return;

      final body = await res.transform(utf8.decoder).join();
      final data = jsonDecode(body) as Map<String, dynamic>;
      final String latestTag = data['tag_name']?.toString() ?? '';
      final List<dynamic> assets = data['assets'] as List<dynamic>? ?? [];

      String downloadUrl = data['html_url']?.toString() ?? '';
      for (final a in assets) {
        final name = a['name']?.toString() ?? '';
        if (name.endsWith('.apk')) {
          downloadUrl = a['browser_download_url']?.toString() ?? downloadUrl;
          break;
        }
      }

      if (latestTag.isNotEmpty && latestTag != currentVersion && _isNewer(latestTag, currentVersion)) {
        if (!context.mounted) return;
        _showUpdateDialog(context, latestTag, downloadUrl);
      } else if (showNoUpdatesToast && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('У вас установлена актуальная версия ($currentVersion)')),
        );
      }
    } catch (e) {
      debugPrint('Update check error: $e');
    }
  }

  static bool _isNewer(String latest, String current) {
    final l = latest.replaceAll('v', '').split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final c = current.replaceAll('v', '').split('.').map((e) => int.tryParse(e) ?? 0).toList();
    for (int i = 0; i < 3; i++) {
      final lv = i < l.length ? l[i] : 0;
      final cv = i < c.length ? c[i] : 0;
      if (lv > cv) return true;
      if (lv < cv) return false;
    }
    return false;
  }

  static void _showUpdateDialog(BuildContext context, String newVersion, String apkUrl) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF131622),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: Color(0xFF00F5D4), width: 1.5),
        ),
        title: Row(
          children: [
            const Icon(Icons.system_update, color: Color(0xFF00F5D4)),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Обновление $newVersion', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        content: Text(
          'Вышла новая версия мессенджера Volna ($newVersion). Вы можете скачать и установить её прямо поверх текущей без потери чатов.',
          style: const TextStyle(color: Colors.white70, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Позже', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00F5D4),
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: const Icon(Icons.download),
            label: const Text('Скачать APK', style: TextStyle(fontWeight: FontWeight.bold)),
            onPressed: () async {
              Navigator.pop(ctx);
              final uri = Uri.parse(apkUrl);
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
          ),
        ],
      ),
    );
  }
}

// КРУГЛЫЙ ПЛЕЕР ВИДЕОСООБЩЕНИЙ (КРУЖОЧКОВ) КАК В TELEGRAM
class VideoCirclePlayer extends StatefulWidget {
  final String? localPath;
  final int duration;
  const VideoCirclePlayer({super.key, required this.localPath, required this.duration});

  @override
  State<VideoCirclePlayer> createState() => _VideoCirclePlayerState();
}

class _VideoCirclePlayerState extends State<VideoCirclePlayer> {
  VideoPlayerController? _ctrl;
  bool _initialized = false;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  @override
  void didUpdateWidget(covariant VideoCirclePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.localPath != widget.localPath && widget.localPath != null) {
      _initVideo();
    }
  }

  Future<void> _initVideo() async {
    if (widget.localPath == null || !File(widget.localPath!).existsSync()) return;
    _ctrl?.dispose();
    final controller = VideoPlayerController.file(File(widget.localPath!));
    await controller.initialize();
    controller.setLooping(true);
    if (mounted) {
      setState(() {
        _ctrl = controller;
        _initialized = true;
      });
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  void _togglePlay() {
    if (!_initialized || _ctrl == null) return;
    setState(() {
      if (_ctrl!.value.isPlaying) {
        _ctrl!.pause();
        _playing = false;
      } else {
        _ctrl!.play();
        _playing = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final mins = (widget.duration ~/ 60).toString().padLeft(2, '0');
    final secs = (widget.duration % 60).toString().padLeft(2, '0');

    return GestureDetector(
      onTap: _togglePlay,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 210,
            height: 210,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF00F5D4), width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF00F5D4).withValues(alpha: 0.25),
                  blurRadius: 12,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: ClipOval(
              child: _initialized && _ctrl != null
                  ? FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: _ctrl!.value.size.width,
                        height: _ctrl!.value.size.height,
                        child: VideoPlayer(_ctrl!),
                      ),
                    )
                  : Container(
                      color: const Color(0xFF0A0B10),
                      child: const Center(child: CircularProgressIndicator(color: Color(0xFF00F5D4))),
                    ),
            ),
          ),
          if (!_playing)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.play_arrow, color: Color(0xFF00F5D4), size: 36),
            ),
          Positioned(
            bottom: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text('$mins:$secs', style: const TextStyle(fontSize: 11, color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }
}
