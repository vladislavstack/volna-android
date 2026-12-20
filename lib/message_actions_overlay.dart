import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'telegram_service.dart';

class MessageActionsOverlay {
  static const List<String> quickReactions = ['❤️', '👍', '🔥', '😂', '😮', '😢', '⚡'];

  static String _formatFullDateTime(int? ts) {
    if (ts == null || ts == 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
    final now = DateTime.now();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return 'сегодня в $hh:$mm';
    }
    return '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')} в $hh:$mm';
  }

  static void show({
    required BuildContext context,
    required TelegramService tgService,
    required int chatId,
    required String chatTitle,
    required Map<String, dynamic> message,
    required bool isRead,
    required VoidCallback onReply,
    required VoidCallback onEdit,
  }) {
    final int msgId = message['id'] ?? 0;
    final bool isMe = message['is_outgoing'] == true;
    final int? date = message['date'] as int?;
    final int? editDate = message['edit_date'] as int?;
    final content = message['content'] as Map<String, dynamic>?;
    final String contentType = content?['@type']?.toString() ?? '';
    final String rawText = contentType == 'messageText'
        ? (content?['text']?['text']?.toString() ?? '')
        : (content?['caption']?['text']?.toString() ?? '');

    final bool isAudioOrVideo = contentType == 'messageVoiceNote' || contentType == 'messageVideoNote';

    // Проверяем уже выбранные пользователем реакции на это сообщение
    final List<dynamic> reactionsList = message['interaction_info']?['reactions']?['reactions'] as List<dynamic>? ?? [];
    final Set<String> chosenEmojis = {};
    for (final r in reactionsList) {
      if (r['is_chosen'] == true) {
        final em = r['type']?['emoji']?.toString();
        if (em != null) chosenEmojis.add(em);
      }
    }

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      barrierColor: Colors.black.withValues(alpha: 0.65),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (ctx, _, __) {
        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: Center(
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: MediaQuery.of(context).size.width * 0.86,
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 1. ПАНЕЛЬ ЖИВЫХ РЕАКЦИЙ
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF131622),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(color: const Color(0xFF00F5D4).withValues(alpha: 0.5)),
                        boxShadow: [
                          BoxShadow(color: const Color(0xFF00F5D4).withValues(alpha: 0.2), blurRadius: 16),
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: quickReactions.map((emoji) {
                          final bool active = chosenEmojis.contains(emoji);
                          return GestureDetector(
                            onTap: () {
                              Navigator.pop(ctx);
                              tgService.toggleReaction(chatId, msgId, emoji, active);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: active ? const Color(0xFF00F5D4).withValues(alpha: 0.25) : Colors.transparent,
                              ),
                              child: Text(emoji, style: const TextStyle(fontSize: 24)),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 2. ПРЕДПРОСМОТР СООБЩЕНИЯ + ГРАФА СТАТУСОВ + КНОПКИ
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF131622),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: const Color(0xFFB5179E).withValues(alpha: 0.6)),
                        boxShadow: [
                          BoxShadow(color: const Color(0xFFB5179E).withValues(alpha: 0.22), blurRadius: 20),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // ГРАФА НАД КНОПКАМИ: КОГДА ПРОСМОТРЕНО / ПРОСЛУШАНО / ИЗМЕНЕНО
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0A0B10).withValues(alpha: 0.6),
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(21)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.access_time, size: 15, color: Colors.white54),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Отправлено: ${_formatFullDateTime(date)}',
                                      style: const TextStyle(fontSize: 12.5, color: Colors.white70),
                                    ),
                                  ],
                                ),
                                if (isMe) ...[
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Icon(
                                        isRead ? Icons.done_all : Icons.done,
                                        size: 16,
                                        color: isRead ? const Color(0xFF00F5D4) : Colors.white54,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        isRead
                                            ? (isAudioOrVideo ? 'Прослушано собеседником' : 'Просмотрено собеседником')
                                            : 'Доставлено (ожидает просмотра)',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: isRead ? const Color(0xFF00F5D4) : Colors.white54,
                                          fontWeight: isRead ? FontWeight.w500 : FontWeight.normal,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                if (editDate != null && editDate > 0) ...[
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      const Icon(Icons.edit_note, size: 16, color: Color(0xFFB5179E)),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Изменено: ${_formatFullDateTime(editDate)}',
                                        style: const TextStyle(fontSize: 12.5, color: Color(0xFFB5179E)),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const Divider(color: Colors.white12, height: 1),

                          // СПИСОК КНОПОК С ИКОНКАМИ
                          _buildActionTile(
                            icon: Icons.reply,
                            label: 'Ответить',
                            color: const Color(0xFF00F5D4),
                            onTap: () {
                              Navigator.pop(ctx);
                              onReply();
                            },
                          ),
                          _buildActionTile(
                            icon: Icons.forward,
                            label: 'Переслать',
                            color: Colors.white,
                            onTap: () {
                              Navigator.pop(ctx);
                              _showForwardDialog(context, tgService, chatId, msgId);
                            },
                          ),
                          if (rawText.isNotEmpty)
                            _buildActionTile(
                              icon: Icons.copy,
                              label: 'Копировать',
                              color: Colors.white,
                              onTap: () {
                                Clipboard.setData(ClipboardData(text: rawText));
                                Navigator.pop(ctx);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Текст скопирован в буфер обмена')),
                                );
                              },
                            ),
                          _buildActionTile(
                            icon: Icons.push_pin_outlined,
                            label: 'Закрепить',
                            color: Colors.white,
                            onTap: () {
                              Navigator.pop(ctx);
                              tgService.pinMessage(chatId, msgId);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Сообщение закреплено')),
                              );
                            },
                          ),
                          if (isMe && contentType == 'messageText')
                            _buildActionTile(
                              icon: Icons.edit_outlined,
                              label: 'Изменить',
                              color: const Color(0xFF00F5D4),
                              onTap: () {
                                Navigator.pop(ctx);
                                onEdit();
                              },
                            ),
                          const Divider(color: Colors.white12, height: 1),
                          _buildActionTile(
                            icon: Icons.delete_outline,
                            label: 'Удалить',
                            color: Colors.redAccent,
                            onTap: () {
                              Navigator.pop(ctx);
                              _showDeleteConfirmDialog(
                                context: context,
                                tgService: tgService,
                                chatId: chatId,
                                chatTitle: chatTitle,
                                msgId: msgId,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  static Widget _buildActionTile({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 14),
            Text(
              label,
              style: TextStyle(fontSize: 15.5, color: color, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }

  static void _showDeleteConfirmDialog({
    required BuildContext context,
    required TelegramService tgService,
    required int chatId,
    required String chatTitle,
    required int msgId,
  }) {
    bool alsoDeleteForOther = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF131622),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: Colors.redAccent, width: 1),
            ),
            title: const Text('Удалить сообщение?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Вы действительно хотите удалить это сообщение?', style: TextStyle(color: Colors.white70)),
                const SizedBox(height: 14),
                InkWell(
                  onTap: () => setState(() => alsoDeleteForOther = !alsoDeleteForOther),
                  borderRadius: BorderRadius.circular(10),
                  child: Row(
                    children: [
                      Checkbox(
                        value: alsoDeleteForOther,
                        activeColor: const Color(0xFF00F5D4),
                        checkColor: Colors.black,
                        onChanged: (v) => setState(() => alsoDeleteForOther = v ?? true),
                      ),
                      Expanded(
                        child: Text(
                          'Также удалить у $chatTitle',
                          style: const TextStyle(fontSize: 14, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Отмена', style: TextStyle(color: Colors.white60)),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  tgService.deleteMessages(chatId, [msgId], revoke: alsoDeleteForOther);
                },
                child: const Text('Удалить', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  static void _showForwardDialog(BuildContext context, TelegramService tgService, int fromChatId, int msgId) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131622),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('ПЕРЕСЛАТЬ В ЧАТ', style: TextStyle(color: Color(0xFF00F5D4), fontWeight: FontWeight.bold)),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: tgService.chats.length,
              itemBuilder: (_, i) {
                final chat = tgService.chats[i];
                final int targetId = chat['id'] as int;
                final String title = chat['title']?.toString() ?? 'Чат';
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: const Color(0xFFB5179E).withValues(alpha: 0.3),
                    child: Text(title.isNotEmpty ? title[0].toUpperCase() : '?'),
                  ),
                  title: Text(title),
                  onTap: () {
                    Navigator.pop(ctx);
                    tgService.forwardMessages(targetId, fromChatId, [msgId]);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Переслано в «$title»')),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
