import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

// Анимированный стикер (.tgs = gzip + Lottie JSON, либо обычный json).
// Если анимация недоступна — показываем эмодзи-фолбэк.
class AnimatedStickerWidget extends StatefulWidget {
  final String? path;
  final String emoji;
  final double size;
  const AnimatedStickerWidget({super.key, required this.path, this.emoji = '😊', this.size = 135});

  @override
  State<AnimatedStickerWidget> createState() => _AnimatedStickerWidgetState();
}

class _AnimatedStickerWidgetState extends State<AnimatedStickerWidget> {
  Uint8List? _bytes;
  bool _failed = false;
  String? _loadedPath;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant AnimatedStickerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _load();
  }

  Future<void> _load() async {
    final p = widget.path;
    if (p == null || _loadedPath == p) return;
    try {
      final f = File(p);
      if (!await f.exists()) return;
      final List<int> raw = await f.readAsBytes();
      List<int> data = raw;
      try {
        data = GZipCodec().decode(raw);
      } catch (_) {
        data = raw;
      }
      _loadedPath = p;
      if (mounted) setState(() => _bytes = Uint8List.fromList(data));
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Text(widget.emoji, style: const TextStyle(fontSize: 52));
    }
    final b = _bytes;
    if (b == null) {
      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: Center(child: Text(widget.emoji, style: TextStyle(fontSize: widget.size * 0.38))),
      );
    }
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: LottieBuilder.memory(
        b,
        repeat: true,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Text(widget.emoji, style: const TextStyle(fontSize: 52)),
      ),
    );
  }
}