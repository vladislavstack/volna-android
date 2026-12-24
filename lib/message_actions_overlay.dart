import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'telegram_service.dart';
import 'package:gal/gal.dart';

class MessageActionsOverlay {
  static const List<String> _quickEmojis = ['鉂わ笍', '馃憤', '馃敟', '馃槀', '馃槷', '馃槩', '馃憦'];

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
    final String textContent = isText ? (content?['text']?['text']?.toString() ?? '') : '';
    final reactions = tgService.getReactionsForMessage(message);
    final bool isPinned = tgService.pinnedMessages[chatId]?['id'] == msgId && msgId > 0;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 袩邪薪械谢褜 斜褘褋褌褉褘褏 褉械邪泻褑懈泄
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF131622),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: const Color(0xFF00F5D4).withValues(alpha: 0.45)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: _quickEmojis.map((emoji) {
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
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: isChosen ? const Color(0xFF00F5D4).withValues(alpha: 0.25) : Colors.transparent,
                            shape: BoxShape.circle,
                          ),
                          child: Text(emoji, style: const TextStyle(fontSize: 24)),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 10),
                // 袦械薪褞 写械泄褋褌胁懈泄
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF131622),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: const Color(0xFFB5179E).withValues(alpha: 0.4)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(
                        leading: const Icon(Icons.reply, color: Color(0xFF00F5D4)),
                        title: const Text('袨褌胁械褌懈褌褜'),
                        onTap: () {
                          Navigator.pop(ctx);
                          onReply();
                        },
                      ),
                      if (isText && textContent.isNotEmpty)
                        ListTile(
                          leading: const Icon(Icons.copy, color: Colors.white70),
                          title: const Text('小泻芯锌懈褉芯胁邪褌褜 褌械泻褋褌'),
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: textContent));
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('孝械泻褋褌 褋泻芯锌懈褉芯胁邪薪')),
                            );
                          },
                        ),
                      if (msgId > 0)
                        ListTile(
                          leading: const Icon(Icons.bookmark_add_outlined, color: Color(0xFF00F5D4)),
                          title: const Text('小芯褏褉邪薪懈褌褜 胁 袠蟹斜褉邪薪薪芯械'),
                          onTap: () {
                            Navigator.pop(ctx);
                            tgService.saveToSavedMessages(chatId, msgId);
                          },
                        ),
                      ListTile(
                        leading: const Icon(Icons.forward, color: Color(0xFF00F5D4)),
                        title: const Text('袩械褉械褋谢邪褌褜'),
                        onTap: () {
                          Navigator.pop(ctx);
                          showForwardSheet(
                            context: context,
                            tgService: tgService,
                            fromChatId: chatId,
                            messageId: msgId,
                          );
                        },
                      ),
                      if (content?['@type'] == 'messagePhoto' || content?['@type'] == 'messageVideo' || content?['@type'] == 'messageVideoNote')
                        ListTile(
                          leading: const Icon(Icons.download_outlined, color: Color(0xFF00F5D4)),
                          title: const Text('小芯褏褉邪薪懈褌褜 胁 谐邪谢械褉械褞'),
                          onTap: () {
                            Navigator.pop(ctx);
                            _saveToGallery(context, tgService, message);
                          },
                        ),
                      if (msgId > 0)
                        ListTile(
                          leading: Icon(
                            isPinned ? Icons.push_pin_outlined : Icons.push_pin,
                            color: const Color(0xFF00F5D4),
                          ),
                          title: Text(isPinned ? '袨褌泻褉械锌懈褌褜 褋芯芯斜褖械薪懈械' : '袟邪泻褉械锌懈褌褜 褋芯芯斜褖械薪懈械'),
                          onTap: () {
                            Navigator.pop(ctx);
                            if (isPinned) {
                              tgService.unpinMessage(chatId, msgId);
                            } else {
                              tgService.pinMessage(chatId, msgId);
                            }
                          },
                        ),
                      if (isMe && msgId > 0 && (isText || content?['@type'] == 'messagePhoto'))
                        ListTile(
                          leading: const Icon(Icons.edit, color: Colors.white70),
                          title: const Text('袠蟹屑械薪懈褌褜'),
                          onTap: () {
                            Navigator.pop(ctx);
                            onEdit();
                          },
                        ),
                      if (msgId > 0)
                        ListTile(
                          leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
                          title: const Text('校写邪谢懈褌褜', style: TextStyle(color: Colors.redAccent)),
                          onTap: () {
                            Navigator.pop(ctx);
                            tgService.deleteMessages(chatId, [msgId], revoke: true);
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Future<void> _saveToGallery(BuildContext context, TelegramService tgService, Map<String, dynamic> msg) async {
    final c = msg['content'] as Map<String, dynamic>?;
    final kind = c?['@type']?.toString() ?? '';
    String? path;
    if (kind == 'messagePhoto') {
      final sizes = (c?['photo']?['sizes'] as List?)?.cast<Map<String, dynamic>>() ?? const <Map<String, dynamic>>[];
      if (sizes.isNotEmpty) path = tgService.getFilePath(sizes.last['photo'] as Map<String, dynamic>?);
    } else if (kind == 'messageVideo') {
      path = tgService.getFilePath(c?['video'] as Map<String, dynamic>?);
    } else if (kind == 'messageVideoNote') {
      path = tgService.getFilePath(c?['video_note'] as Map<String, dynamic>?);
    }
    if (path == null || path.isEmpty || !File(path).existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('肖邪泄谢 械褖褢 薪械 蟹邪谐褉褍卸械薪 鈥� 锌芯写芯卸写懈褌械 锌邪褉褍 褋械泻褍薪写')));
      return;
    }
    try {
      if (kind == 'messagePhoto') {
        await Gal.putImage(path);
      } else {
        await Gal.putVideo(path);
      }
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('小芯褏褉邪薪械薪芯 胁 谐邪谢械褉械褞')));
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('袧械 褍写邪谢芯褋褜 褋芯褏褉邪薪懈褌褜: $e')));
    }
  }

  static void showForwardSheet({
    required BuildContext context,
    required TelegramService tgService,
    required int fromChatId,
    required int messageId,
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131622),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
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
                  decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
                ),
                const Padding(
                  padding: EdgeInsets.all(14),
                  child: Text(
                    '袩械褉械褋谢邪褌褜 褋芯芯斜褖械薪懈械 胁...',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF00F5D4)),
                  ),
                ),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF00F5D4),
                    child: Icon(Icons.bookmark, color: Colors.black),
                  ),
                  title: const Text('袠蟹斜褉邪薪薪芯械', style: TextStyle(fontWeight: FontWeight.bold)),
                  onTap: () async {
                    Navigator.pop(ctx);
                    final saved = await tgService.openSavedMessages();
                    if (saved != null) {
                      tgService.forwardMessages(saved['id'] as int, fromChatId, [messageId]);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('袩械褉械褋谢邪薪芯 胁 袠蟹斜褉邪薪薪芯械')),
                        );
                      }
                    }
                  },
                ),
                const Divider(color: Colors.white12, height: 1),
                Expanded(
                  child: ListView.builder(
                    controller: scrollCtrl,
                    itemCount: tgService.chats.length,
                    itemBuilder: (_, i) {
                      final chat = tgService.chats[i];
                      final int targetId = chat['id'] as int;
                      final String title = chat['title']?.toString() ?? '效邪褌';
                      final avatar = tgService.getFilePath(chat['photo']?['small'] as Map<String, dynamic>?);
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xFFB5179E).withValues(alpha: 0.3),
                          backgroundImage: avatar != null ? FileImage(File(avatar)) : null,
                        child: avatar == null
                            ? Text(title.isNotEmpty ? title[0].toUpperCase() : '?')
                            : null,
                      ),
                      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      onTap: () {
                        Navigator.pop(ctx);
                        tgService.forwardMessages(targetId, fromChatId, [messageId]);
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