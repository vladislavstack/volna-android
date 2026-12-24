import 'dart:io';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'telegram_service.dart';
import 'postcard_generator.dart';

// НИЖНЯЯ ПАНЕЛЬ: ЭМОДЗИ, СТИКЕРЫ, GIF И ОТКРЫТКИ VOLNA (КАК НА ВИДЕО)
class MediaPickerPanel extends StatefulWidget {
  final TelegramService tgService;
  final int chatId;
  final ValueChanged<String> onEmojiSelected;
  final ValueChanged<PostcardItem> onPostcardSelected;

  const MediaPickerPanel({
    super.key,
    required this.tgService,
    required this.chatId,
    required this.onEmojiSelected,
    required this.onPostcardSelected,
  });

  @override
  State<MediaPickerPanel> createState() => _MediaPickerPanelState();
}

class _MediaPickerPanelState extends State<MediaPickerPanel> {
  int _tab = 0; // 0 = Эмодзи, 1 = Стикеры, 2 = GIF, 3 = Открытки

  static const List<String> _emojis = [
    '😀','😂','🥰','😍','😎','🥳','🤩','🥺','😭','😡',
    '👍','👎','❤️','🔥','⚡','🎉','🎁','🙏','👏','🤝',
    '💀','🤡','👻','👾','🚀','💎','🌙','❄️','🎧','💬',
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 290,
      decoration: const BoxDecoration(
        color: Color(0xFF131622),
        border: Border(top: BorderSide(color: Colors.white12)),
      ),
      child: Column(
        children: [
          Expanded(
            child: _buildTabContent(),
          ),
          // НИЖНИЙ ПЕРЕКЛЮЧАТЕЛЬ ВКЛАДОК КАК НА ВИДЕО
          Container(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
            color: const Color(0xFF0A0B10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _tabChip(0, 'Эмодзи'),
                _tabChip(1, 'Стикеры'),
                _tabChip(2, 'GIF'),
                _tabChip(3, 'Открытки'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabChip(int index, String label) {
    final active = _tab == index;
    return GestureDetector(
      onTap: () => setState(() => _tab = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF00F5D4).withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: active ? const Color(0xFF00F5D4) : Colors.transparent),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? const Color(0xFF00F5D4) : Colors.white60,
            fontWeight: active ? FontWeight.bold : FontWeight.normal,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Widget _buildTabContent() {
    if (_tab == 0) {
      return GridView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _emojis.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisSpacing: 8, crossAxisSpacing: 8),
        itemBuilder: (_, i) => GestureDetector(
          onTap: () => widget.onEmojiSelected(_emojis[i]),
          child: Center(child: Text(_emojis[i], style: const TextStyle(fontSize: 26))),
        ),
      );
    }

    if (_tab == 1) {
      return ListenableBuilder(
        listenable: widget.tgService,
        builder: (_, __) {
          final allStickers = <Map<String, dynamic>>[];
          for (final set in widget.tgService.stickerSets) {
            final list = set['stickers'] as List<dynamic>? ?? [];
            for (final st in list) {
              allStickers.add(Map<String, dynamic>.from(st as Map));
            }
          }
          if (allStickers.isEmpty) {
            return const Center(child: Text('Загрузка ваших стикеров из Telegram...', style: TextStyle(color: Colors.white54)));
          }
          return GridView.builder(
            padding: const EdgeInsets.all(10),
            itemCount: allStickers.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 5, mainAxisSpacing: 8, crossAxisSpacing: 8),
            itemBuilder: (_, i) {
              final st = allStickers[i];
              final thumb = st['thumbnail']?['file'] as Map<String, dynamic>?;
              final path = widget.tgService.getFilePath(thumb);
              final remoteId = st['sticker']?['remote']?['id']?.toString() ?? '';
              final emoji = st['emoji']?.toString() ?? '😊';

              return GestureDetector(
                onTap: () {
                  if (remoteId.isNotEmpty) {
                    widget.tgService.sendStickerMessage(widget.chatId, remoteId);
                  }
                },
                child: path != null
                    ? Image.file(File(path), fit: BoxFit.contain)
                    : Center(child: Text(emoji, style: const TextStyle(fontSize: 30))),
              );
            },
          );
        },
      );
    }

    if (_tab == 2) {
      return ListenableBuilder(
        listenable: widget.tgService,
        builder: (_, __) {
          final anims = widget.tgService.savedAnimations;
          if (anims.isEmpty) {
            return const Center(child: Text('Сохранённые GIF появятся здесь', style: TextStyle(color: Colors.white54)));
          }
          return GridView.builder(
            padding: const EdgeInsets.all(8),
            itemCount: anims.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 6, crossAxisSpacing: 6),
            itemBuilder: (_, i) {
              final anim = anims[i];
              final thumb = anim['thumbnail']?['file'] as Map<String, dynamic>?;
              final path = widget.tgService.getFilePath(thumb);
              final remoteId = anim['animation']?['remote']?['id']?.toString() ?? '';

              return GestureDetector(
                onTap: () {
                  if (remoteId.isNotEmpty) {
                    widget.tgService.sendAnimationMessage(widget.chatId, remoteId);
                  }
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: path != null
                      ? Image.file(File(path), fit: BoxFit.cover)
                      : Container(color: Colors.white10, child: const Center(child: Text('GIF', style: TextStyle(color: Color(0xFF00F5D4))))),
                ),
              );
            },
          );
        },
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: volnaPostcards.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.6),
      itemBuilder: (_, i) {
        final card = volnaPostcards[i];
        return InkWell(
          onTap: () => widget.onPostcardSelected(card),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0A0B10),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: card.accentColor),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(card.emoji, style: const TextStyle(fontSize: 26)),
                const SizedBox(height: 4),
                Text(card.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ПЛЕЕР ГОЛОСОВЫХ СООБЩЕНИЙ ВНУТРИ ПУЗЫРЬКА
class VoiceMessagePlayer extends StatefulWidget {
  final String? localPath;
  final int duration;
  final List<int>? waveform;
  const VoiceMessagePlayer({super.key, required this.localPath, required this.duration, this.waveform});

  @override
  State<VoiceMessagePlayer> createState() => _VoiceMessagePlayerState();
}

class _VoiceMessagePlayerState extends State<VoiceMessagePlayer> {
  final AudioPlayer _player = AudioPlayer();
  bool _playing = false;

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _togglePlay() async {
    if (widget.localPath == null) return;
    if (_playing) {
      await _player.pause();
      setState(() => _playing = false);
    } else {
      await _player.play(DeviceFileSource(widget.localPath!));
      setState(() => _playing = true);
      _player.onPlayerComplete.listen((_) {
        if (mounted) setState(() => _playing = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mins = (widget.duration ~/ 60).toString().padLeft(2, '0');
    final secs = (widget.duration % 60).toString().padLeft(2, '0');

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: _togglePlay,
          child: CircleAvatar(
            radius: 18,
            backgroundColor: const Color(0xFF00F5D4),
            child: Icon(_playing ? Icons.pause : Icons.play_arrow, color: Colors.black, size: 22),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if ((widget.waveform ?? []).isNotEmpty)
                SizedBox(
                  height: 26,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (int i = 0; i < widget.waveform!.length && i < 40; i++)
                        Container(
                          width: 3,
                          height: ((widget.waveform![i] / 32.0) * 22).clamp(4, 22).toDouble(),
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            color: const Color(0xFF00F5D4),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                    ],
                  ),
                ),
              Text('Голосовое сообщение', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
              Text('$mins:$secs', style: const TextStyle(fontSize: 11.5, color: Color(0xFF00F5D4))),
            ],
          ),
        ),
      ],
    );
  }
}