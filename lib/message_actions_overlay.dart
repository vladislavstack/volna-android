import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';

import 'telegram_service.dart';
import 'theme_manager.dart';

/// Telegram-style message actions: reactions row on top,
/// compact action list below, theme-aware colors.
class MessageActionsOverlay {
  static const List<String> _quickEmojis = [
    '\u{1F44D}',
    '\u2764\uFE0F',
    '\u{1F525}',
    '\u{1F602}',
    '\u{1F62E}',
    '\u{1F622}',
    '\u{1F64F}'
  ];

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
    final content = message['content'] as Map<String, dynamic>?;
    final bool isText = content?['@type'] == 'messageText';
    final String textContent =
        isText ? (content?['text']?['text']?.toString() ?? '') : '';
    final reactions = tgService.getReactionsForMessage(message);
    final bool isPinned =
        tgService.pinnedMessages[chatId]?['id'] == msgId && msgId > 0;

    final theme = VolnaThemeManager.instance.current;
    final bool dark = theme.isDark;
    final Color panel = dark ? const Color(0xFF1E2230) : Colors.white;
    final Color border = dark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.08);
    final Color iconColor = dark ? Colors.white70 : Colors.black54;
    final Color textColor = dark ? Colors.white : Colors.black87;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        Widget action(IconData icon, String label, VoidCallback onTap,
            {Color? color}) {
          return InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 46,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Icon(icon, size: 22, color: color ?? iconColor),
                    const SizedBox(width: 16),
                    Text(label,
                        style:
                            TextStyle(fontSize: 15, color: color ?? textColor)),
                  ],
                ),
              ),
            ),
          );
        }

        Widget reaction(String emoji) {
          final existing = reactions.cast<Map<String, dynamic>?>().firstWhere(
                (r) => r?['type']?['emoji'] == emoji,
                orElse: () => null,
              );
          final bool isChosen = existing?['is_chosen'] == true;
          return GestureDetector(
            onTap: () {
              Navigator.pop(ctx);
              tgService.toggleReaction(chatId, msgId, emoji, isChosen);
            },
            child: Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isChosen
                    ? theme.primary.withValues(alpha: 0.18)
                    : Colors.transparent,
                shape: BoxShape.circle,
              ),
              child:
                  Text(emoji, style: TextStyle(fontSize: isChosen ? 26 : 23)),
            ),
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Container(
              decoration: BoxDecoration(
                color: panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: _quickEmojis.map(reaction).toList(),
                    ),
                  ),
                  Divider(height: 1, color: border),
                  action(Icons.reply_outlined, '袨褌胁械褌懈褌褜', () {
                    Navigator.pop(ctx);
                    onReply();
                  }),
                  if (isText && textContent.isNotEmpty)
                    action(Icons.copy_outlined, '袣芯锌懈褉芯胁邪褌褜', () {
                      Clipboard.setData(ClipboardData(text: textContent));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('孝械泻褋褌 褋泻芯锌懈褉芯胁邪薪')),
                      );
                    }),
                  if (msgId > 0)
                    action(Icons.bookmark_add_outlined, '袙 懈蟹斜褉邪薪薪芯械', () {
                      Navigator.pop(ctx);
                      tgService.saveToSavedMessages(chatId, msgId);
                    }),
                  action(Icons.shortcut, '袩械褉械褋谢邪褌褜', () {
                    Navigator.pop(ctx);
                    showForwardSheet(
                      context: context,
                      tgService: tgService,
                      fromChatId: chatId,
                      messageId: msgId,
                    );
                  }),
                  if (content?['@type'] == 'messagePhoto' ||
                      content?['@type'] == 'messageVideo' ||
                      content?['@type'] == 'messageVideoNote')
                    action(Icons.download_outlined, '小芯褏褉邪薪懈褌褜', () {
                      Navigator.pop(ctx);
                      _saveToGallery(context, tgService, message);
                    }),
                  if (msgId > 0)
                    action(
                      isPinned ? Icons.push_pin_outlined : Icons.push_pin,
                      isPinned ? '袨褌泻褉械锌懈褌褜' : '袟邪泻褉械锌懈褌褜',
                      () {
                        Navigator.pop(ctx);
                        if (isPinned) {
                          tgService.unpinMessage(chatId, msgId);
                        } else {
                          tgService.pinMessage(chatId, msgId);
                        }
                      },
                    ),
                  if (isMe &&
                      msgId > 0 &&
                      (isText || content?['@type'] == 'messagePhoto'))
                    action(Icons.edit_outlined, '袠蟹屑械薪懈褌褜', () {
                      Navigator.pop(ctx);
                      onEdit();
                    }),
                  if (msgId > 0)
                    action(Icons.delete_outline, '校写邪谢懈褌褜', () {
                      Navigator.pop(ctx);
                      tgService.deleteMessages(chatId, [msgId], revoke: true);
                    }, color: Colors.redAccent),
                  const SizedBox(height: 4),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static Future<void> _saveToGallery(BuildContext context,
      TelegramService tgService, Map<String, dynamic> msg) async {
    final c = msg['content'] as Map<String, dynamic>?;
    final kind = c?['@type']?.toString() ?? '';
    String? path;
    if (kind == 'messagePhoto') {
      final sizes =
          (c?['photo']?['sizes'] as List?)?.cast<Map<String, dynamic>>() ??
              const <Map<String, dynamic>>[];
      if (sizes.isNotEmpty) {
        path =
            tgService.getFilePath(sizes.last['photo'] as Map<String, dynamic>?);
      }
    } else if (kind == 'messageVideo') {
      path = tgService.getFilePath(c?['video'] as Map<String, dynamic>?);
    } else if (kind == 'messageVideoNote') {
      path = tgService.getFilePath(c?['video_note'] as Map<String, dynamic>?);
    }
    if (path == null || path.isEmpty || !File(path).existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('肖邪泄谢 械褖褢 薪械 蟹邪谐褉褍卸械薪 - 锌芯写芯卸写懈褌械 锌邪褉褍 褋械泻褍薪写')));
      return;
    }
    try {
      if (kind == 'messagePhoto') {
        await Gal.putImage(path);
      } else {
        await Gal.putVideo(path);
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('小芯褏褉邪薪械薪芯 胁 谐邪谢械褉械褞')));
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('袧械 褍写邪谢芯褋褜 褋芯褏褉邪薪懈褌褜: $e')));
    }
  }

  static void showForwardSheet({
    required BuildContext context,
    required TelegramService tgService,
    required int fromChatId,
    required int messageId,
  }) {
    final theme = VolnaThemeManager.instance.current;
    final bool dark = theme.isDark;
    final Color border = dark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.08);
    final Color sub = dark ? Colors.white24 : Colors.black26;

    showModalBottomSheet(
      context: context,
      backgroundColor: theme.surfaceBg,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (_, scrollCtrl) {
            return Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: sub, borderRadius: BorderRadius.circular(2)),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    '袩械褉械褋谢邪褌褜 褋芯芯斜褖械薪懈械 胁...',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: theme.primary),
                  ),
                ),
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: theme.primary,
                    child: Icon(Icons.bookmark,
                        color: dark ? Colors.black : Colors.white),
                  ),
                  title: const Text('袠蟹斜褉邪薪薪芯械',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final saved = await tgService.openSavedMessages();
                    if (saved != null) {
                      tgService.forwardMessages(
                          saved['id'] as int, fromChatId, [messageId]);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('袩械褉械褋谢邪薪芯 胁 袠蟹斜褉邪薪薪芯械')),
                        );
                      }
                    }
                  },
                ),
                Divider(height: 1, color: border),
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    itemCount: tgService.chats.length,
                    itemBuilder: (_, i) {
                      final chat = tgService.chats[i];
                      final int targetId = chat['id'] as int;
                      final String title = chat['title']?.toString() ?? '效邪褌';
                      final avatar = tgService.getFilePath(
                          chat['photo']?['small'] as Map<String, dynamic>?);
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor:
                              theme.secondary.withValues(alpha: 0.3),
                          backgroundImage:
                              avatar != null ? FileImage(File(avatar)) : null,
                          child: avatar == null
                              ? Text(title.isNotEmpty
                                  ? title[0].toUpperCase()
                                  : '?')
                              : null,
                        ),
                        title: Text(title,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        onTap: () {
                          Navigator.pop(ctx);
                          tgService.forwardMessages(
                              targetId, fromChatId, [messageId]);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('袩械褉械褋谢邪薪芯 胁 芦$title禄')),
                            );
                          }
                        },
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}