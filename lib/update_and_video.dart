import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:camera/camera.dart';

class VolnaUpdater {
  // ВПИШИТЕ ВАШ ЛОГИН GITHUB И ИМЯ РЕПОЗИТОРИЯ:
  static const String githubOwner = 'vladislavstack';
  static const String githubRepo = 'volna-android';
  static const String currentVersion = 'v3.105.0';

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

class LiveVideoCircleRecorder extends StatefulWidget {
  final void Function(String videoPath, int durationSeconds) onFinished;
  final VoidCallback onCancel;

  const LiveVideoCircleRecorder({
    super.key,
    required this.onFinished,
    required this.onCancel,
  });

  @override
  State<LiveVideoCircleRecorder> createState() => LiveVideoCircleRecorderState();
}

class LiveVideoCircleRecorderState extends State<LiveVideoCircleRecorder> {
  List<CameraDescription> _cameras = [];
  CameraController? _camCtrl;
  int _camIdx = 0;
  bool _flashOn = false;
  bool _isRecording = false;
  int _tenths = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _initCamera(front: true);
  }

  Future<void> _initCamera({bool front = true}) async {
    try {
      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
      }
      if (_cameras.isEmpty) {
        widget.onCancel();
        return;
      }
      if (front) {
        final fIdx = _cameras.indexWhere((c) => (c.lensDirection ?? CameraLensDirection.back) == CameraLensDirection.front);
        _camIdx = fIdx >= 0 ? fIdx : 0;
      }
      await _camCtrl?.dispose();
      final ctrl = CameraController(_cameras[_camIdx], ResolutionPreset.medium, enableAudio: true);
      await ctrl.initialize();
      if (!mounted) return;
      setState(() => _camCtrl = ctrl);

      if (!_isRecording) {
        await ctrl.startVideoRecording();
        _isRecording = true;
        _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
          if (!mounted) return;
          setState(() => _tenths++);
          if (_tenths >= 600) stopAndSend();
        });
      }
    } catch (e) {
      debugPrint('Camera circle error: $e');
      widget.onCancel();
    }
  }

    Future<void> switchCamera() async {
    if (_cameras.length < 2 || _camCtrl == null) return;
    _timer?.cancel();
    if (_isRecording) {
      try {
        await _camCtrl!.stopVideoRecording();
      } catch (_) {}
      _isRecording = false;
    }
    _camIdx = (_camIdx + 1) % _cameras.length;
    await _initCamera(front: false);
  }

  Future<void> toggleFlash() async {
    if (_camCtrl == null) return;
    _flashOn = !_flashOn;
    try {
      await _camCtrl!.setFlashMode(_flashOn ? FlashMode.torch : FlashMode.off);
      setState(() {});
    } catch (_) {}
  }

  Future<void> stopAndSend() async {
    _timer?.cancel();
    if (_camCtrl == null || !_isRecording) {
      widget.onCancel();
      return;
    }
    try {
      _isRecording = false;
      final file = await _camCtrl!.stopVideoRecording();
      final sec = (_tenths / 10).ceil();
      widget.onFinished(file.path, sec > 0 ? sec : 1);
    } catch (_) {
      widget.onCancel();
    }
  }

  Future<void> cancelRecording() async {
    _timer?.cancel();
    if (_camCtrl != null && _isRecording) {
      try {
        await _camCtrl!.stopVideoRecording();
      } catch (_) {}
    }
    widget.onCancel();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _camCtrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final secs = (_tenths ~/ 10).toString().padLeft(2, '0');
    final ms = (_tenths % 10).toString();
    final progress = (_tenths / 600).clamp(0.0, 1.0);

    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.55),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Spacer(),
            Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 286,
                  height: 286,
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 4,
                    backgroundColor: Colors.white24,
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF00F5D4)),
                  ),
                ),
                Container(
                  width: 274,
                  height: 274,
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.black),
                  child: ClipOval(
                    child: (_camCtrl != null && _camCtrl!.value.isInitialized)
                        ? FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              width: _camCtrl!.value.previewSize?.height ?? 274,
                              height: _camCtrl!.value.previewSize?.width ?? 274,
                              child: CameraPreview(_camCtrl!),
                            ),
                          )
                        : const Center(child: CircularProgressIndicator(color: Color(0xFF00F5D4))),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: const Color(0xFF131622),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.cameraswitch_outlined, color: Color(0xFF00F5D4)),
                    onPressed: switchCamera,
                  ),
                  IconButton(
                    icon: Icon(_flashOn ? Icons.flash_on : Icons.flash_off, color: _flashOn ? Colors.amber : Colors.white60),
                    onPressed: toggleFlash,
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.fiber_manual_record, color: Colors.redAccent, size: 14),
                  const SizedBox(width: 4),
                  Text('0:$secs,$ms', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const Spacer(),
                  TextButton(
                    onPressed: cancelRecording,
                    child: const Text('Отмена', style: TextStyle(color: Color(0xFF00F5D4), fontSize: 15, fontWeight: FontWeight.bold)),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: stopAndSend,
                    child: const CircleAvatar(
                      radius: 22,
                      backgroundColor: Color(0xFF00F5D4),
                      child: Icon(Icons.send, color: Colors.black, size: 22),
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