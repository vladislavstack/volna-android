import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

class PostcardItem {
  final String id;
  final String title;
  final String emoji;
  final Color accentColor;

  const PostcardItem({
    required this.id,
    required this.title,
    required this.emoji,
    required this.accentColor,
  });
}

const List<PostcardItem> volnaPostcards = [
  PostcardItem(id: 'cyber_cat', title: 'Неоновый Кибер-Кот', emoji: '🐱⚡', accentColor: Color(0xFF00F5D4)),
  PostcardItem(id: 'vip_bday', title: 'С Днём Рождения VIP', emoji: '🎂✨', accentColor: Color(0xFFB5179E)),
  PostcardItem(id: 'space_hi', title: 'Космический Привет', emoji: '🚀🌌', accentColor: Color(0xFF00BBF9)),
  PostcardItem(id: 'gold_heart', title: 'Неоновое Сердце', emoji: '💖🔥', accentColor: Color(0xFFFF007F)),
];

class PostcardGenerator {
  static Future<String> renderToPng(PostcardItem card) async {
    const double width = 600;
    const double height = 400;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, width, height));

    // Темно-неоновый фон
    final bgPaint = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(0, 0),
        const Offset(width, height),
        [const Color(0xFF0A0B10), const Color(0xFF1A102B)],
      );
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, width, height), const Radius.circular(32)), bgPaint);

    // Светящаяся неоновая рамка
    final borderPaint = Paint()
      ..color = card.accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6;
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(16, 16, width - 32, height - 32), const Radius.circular(24)),
      borderPaint,
    );

    // Эмодзи по центру
    final emojiPainter = TextPainter(
      text: TextSpan(text: card.emoji, style: const TextStyle(fontSize: 96)),
      textDirection: TextDirection.ltr,
    )..layout();
    emojiPainter.paint(canvas, Offset((width - emojiPainter.width) / 2, 70));

    // Заголовок открытки
    final titlePainter = TextPainter(
      text: TextSpan(
        text: card.title.toUpperCase(),
        style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold, letterSpacing: 1.5),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    titlePainter.paint(canvas, Offset((width - titlePainter.width) / 2, 220));

    // Водяной знак бренда Volna
    final brandPainter = TextPainter(
      text: TextSpan(
        text: 'ОТПРАВЛЕНО ЧЕРЕЗ VOLNA',
        style: TextStyle(color: card.accentColor, fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 3),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    brandPainter.paint(canvas, Offset((width - brandPainter.width) / 2, 310));

    final picture = recorder.endRecording();
    final img = await picture.toImage(width.toInt(), height.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/volna_card_${card.id}.png');
    await file.writeAsBytes(byteData!.buffer.asUint8List());
    return file.path;
  }
}
