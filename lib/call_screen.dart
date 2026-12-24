import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'main.dart';
import 'theme_manager.dart';

// Экран звонка Volna. Стадии: вызов -> соединение -> таймер разговора.
// Аудиопоток пока не подключён (требуется нативный голосовой модуль) — звонок помечен как демо.
class CallScreen extends StatefulWidget {
  final int chatId;
  final String title;
  final String? avatarPath;
  final bool isVideo;
  const CallScreen({super.key, required this.chatId, required this.title, this.avatarPath, this.isVideo = false});

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  int _seconds = 0;
  bool _connected = false;
  bool _muted = false;
  bool _speaker = false;
  bool _front = false;
  CameraController? _camCtrl;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    if (widget.isVideo) _initCamera();
    // Стадия вызова: через 3 секунды считаем соединение установленным.
    Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() => _connected = true);
        _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() => _seconds++);
        });
      }
    });
  }

  Future<void> _initCamera() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) return;
      CameraDescription pick;
      if (_front) {
        pick = cams.firstWhere((x) => x.lensDirection == CameraLensDirection.front, orElse: () => cams.first);
      } else {
        pick = cams.firstWhere((x) => x.lensDirection == CameraLensDirection.back, orElse: () => cams.first);
      }
      final c = CameraController(pick, ResolutionPreset.medium, enableAudio: false);
      await c.initialize();
      if (!mounted) {
        c.dispose();
        return;
      }
      setState(() => _camCtrl = c);
    } catch (_) {}
  }

  Future<void> _flip() async {
    final old = _camCtrl;
    setState(() {
      _front = !_front;
      _camCtrl = null;
    });
    await old?.dispose();
    _initCamera();
  }

  String get _fmt {
    final s = _seconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  void _end() {
    _ticker?.cancel();
    Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _camCtrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const Color dark = Color(0xFF0B1020);
    const Color dark2 = Color(0xFF161E38);
    String? avatarPath = widget.avatarPath;
    if (avatarPath == null || avatarPath.isEmpty) {
      avatarPath = tgService.getFilePath(tgService.chats.cast<Map<String, dynamic>?>().firstWhere(
            (c) => c?['id'] == widget.chatId,
            orElse: () => null,
          )?['photo']?['small'] as Map<String, dynamic>?);
    }

    Widget avatar(double r) {
      final exists = avatarPath != null && File(avatarPath).existsSync();
      return CircleAvatar(
        radius: r,
        backgroundColor: const Color(0xFF00F5D4).withValues(alpha: 0.18),
        backgroundImage: exists ? FileImage(File(avatarPath!)) : null,
        child: exists
            ? null
            : Text(
                widget.title.isNotEmpty ? widget.title[0].toUpperCase() : 'V',
                style: TextStyle(color: const Color(0xFF00F5D4), fontSize: r * 0.8, fontWeight: FontWeight.bold),
              ),
      );
    }

    return Scaffold(
      backgroundColor: dark,
      body: Stack(
        children: [
          if (widget.isVideo && _camCtrl != null)
            Positioned.fill(child: CameraPreview(_camCtrl!)),
          if (widget.isVideo)
            Positioned.fill(
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, dark],
                    stops: [0.45, 1.0],
                  ),
                ),
              ),
            )
          else
            Positioned.fill(
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [dark, dark2]),
                ),
              ),
            ),
          SafeArea(
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: _end,
                      icon: const Icon(Icons.expand_more, color: Colors.white70),
                    ),
                    const Spacer(),
                    Text(
                      widget.isVideo ? 'Volna видеозвонок' : 'Volna звонок',
                      style: const TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                    const Spacer(),
                    const SizedBox(width: 48),
                  ],
                ),
                const Spacer(flex: 3),
                Center(child: avatar(widget.isVideo ? 44 : 64)),
                const SizedBox(height: 16),
                Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  _connected ? _fmt : 'Вызов...',
                  style: TextStyle(
                    color: _connected ? const Color(0xFF00F5D4) : Colors.white70,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (_connected)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Демо-звонок: аудиопоток будет подключён в следующем обновлении',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white38, fontSize: 11.5),
                    ),
                  ),
                const Spacer(flex: 4),
                // Нижние кнопки
                Padding(
                  padding: const EdgeInsets.only(bottom: 26),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _bigBtn(_muted ? Icons.mic_off : Icons.mic, _muted, () {
                        setState(() => _muted = !_muted);
                      }),
                      const SizedBox(width: 16),
                      _bigBtn(_speaker ? Icons.volume_up : Icons.volume_off, _speaker, () {
                        setState(() => _speaker = !_speaker);
                      }),
                      const SizedBox(width: 16),
                      if (widget.isVideo)
                        _bigBtn(Icons.cameraswitch_rounded, false, _flip)
                      else
                        _bigBtn(Icons.videocam_outlined, false, () {}),
                      const SizedBox(width: 16),
                      GestureDetector(
                        onTap: _end,
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: const BoxDecoration(color: Color(0xFFE53935), shape: BoxShape.circle),
                          child: const Icon(Icons.call_end, color: Colors.white, size: 30),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bigBtn(IconData icon, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          color: active ? const Color(0xFF00F5D4) : Colors.white12,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: active ? Colors.black : Colors.white, size: 26),
      ),
    );
  }
}