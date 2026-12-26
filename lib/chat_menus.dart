import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'telegram_service.dart';
import 'main.dart';
import 'postcard_generator.dart';
import 'theme_manager.dart';
import 'call_screen.dart';

class ChatFloatingMenus {
  // ПАРЯЩЕЕ МЕНЮ ПО НАЖАТИЮ НА ТРИ ТОЧКИ (⋮) В ЧАТЕ
  static void showChatOptionsMenu({
    required BuildContext context,
    required TelegramService tgService,
    required int chatId,
    required String chatTitle,
    required VoidCallback onSearchTap,
    required VoidCallback onWallpaperTap,
  }) {
    final theme = VolnaThemeManager.instance.current;
    final Color textColor = theme.isDark ? Colors.white : Colors.black87;
    final Color subColor = theme.isDark ? Colors.white54 : Colors.black45;
    final chat = tgService.chats
        .cast<Map<String, dynamic>?>()
        .firstWhere((c) => c?['id'] == chatId, orElse: () => null);
    final dynamic mf = chat?['notification_settings']?['mute_for'] ?? 0;
    bool muted = mf is int && mf > 0;

    PopupMenuItem<String> item(String value, IconData icon, String label,
            {bool danger = false, bool chevron = false}) =>
        PopupMenuItem<String>(
          value: value,
          child: Row(
            children: [
              Icon(icon,
                  color: danger
                      ? Colors.redAccent
                      : (theme.isDark ? Colors.white70 : Colors.black54),
                  size: 22),
              const SizedBox(width: 14),
              Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 15,
                        color: danger ? Colors.redAccent : textColor)),
              ),
              if (chevron) Icon(Icons.chevron_right, color: subColor, size: 20),
            ],
          ),
        );

    showMenu<String>(
      context: context,
      color: theme.isDark ? theme.surfaceBg : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.primary.withValues(alpha: 0.4)),
      ),
      position: const RelativeRect.fromLTRB(100, 88, 14, 0),
      items: [
        item('mute', muted ? Icons.notifications_off : Icons.notifications_none,
            muted ? 'Уведомления: выключены' : 'Уведомления: включены',
            chevron: true),
        item('video', Icons.videocam_outlined, 'Видеозвонок'),
        item('search', Icons.search, 'Поиск'),
        item('wallpaper', Icons.wallpaper_outlined, 'Изменить обои',
            chevron: true),
        item('timer', Icons.timer_outlined, 'Самоудаляющиеся сообщения',
            chevron: true),
        item('clear', Icons.cleaning_services_outlined, 'Очистить историю'),
        item('delete', Icons.delete_outline, 'Удалить чат', danger: true),
      ],
    ).then((val) async {
      if (!context.mounted || val == null) return;
      if (val == 'mute') {
        muted = !muted;
        tgService.toggleChatMute(chatId, muted);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  muted ? 'Уведомления выключены' : 'Уведомления включены')),
        );
      } else if (val == 'video') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Видеозвонки Volna скоро откроются')),
        );
      } else if (val == 'search') {
        onSearchTap();
      } else if (val == 'wallpaper') {
        onWallpaperTap();
      } else if (val == 'timer') {
        const Map<String, int> opts = {
          'Выключено': 0,
          '24 часа': 86400,
          '7 дней': 604800,
          '1 месяц': 2592000,
        };
        int sel = tgService.autoDeleteTimeOf(chatId);
        final res = await showDialog<String>(
          context: context,
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, setSt) => AlertDialog(
              backgroundColor: const Color(0xFF131622),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24)),
              title: const Text('Самоудаляющиеся сообщения',
                  style: TextStyle(color: Colors.white)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final e in opts.entries)
                    RadioListTile<int>(
                      value: e.value,
                      groupValue: sel,
                      activeColor: const Color(0xFF00F5D4),
                      onChanged: (v) => setSt(() => sel = v ?? 0),
                      title: Text(e.key,
                          style: const TextStyle(color: Colors.white)),
                    ),
                ],
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Отмена',
                        style: TextStyle(color: Colors.white38))),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, 'ok'),
                    child: const Text('Применить',
                        style: TextStyle(color: Color(0xFF00F5D4)))),
              ],
            ),
          ),
        );
        if (res == 'ok') {
          tgService.setAutoDeleteTime(chatId, sel);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(sel == 0
                    ? 'Таймер автоудаления выключен'
                    : 'Сообщения в этом чате будут удаляться автоматически')));
          }
        }
      } else if (val == 'clear') {
        tgService.clearChatHistory(chatId);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('История чата очищена')),
        );
      } else if (val == 'delete') {
        tgService.deleteChat(chatId);
        Navigator.pop(context);
      }
    });
  }

  // НИЖНЯЯ ШТОРКА ВЛОЖЕНИЙ: ГАЛЕРЕЯ, ФАЙЛ, ГЕОПОЗИЦИЯ, КОНТАКТ, МУЗЫКА, ОПРОС, СТАТЬЯ
  static void showAttachmentSheet({
    required BuildContext context,
    required VoidCallback onPickGallery,
    required VoidCallback onPickFile,
    required VoidCallback onPickMusic,
    required VoidCallback onSendLocation,
    required VoidCallback onSendContact,
    required VoidCallback onCreatePoll,
    required VoidCallback onSendLink,
  }) {
    final theme = VolnaThemeManager.instance.current;
    final Color cardColor =
        theme.isDark ? theme.scaffoldBg : const Color(0xFFF5F7FA);
    final Color labelColor = theme.isDark ? Colors.white : Colors.black87;
    showModalBottomSheet(
      context: context,
      backgroundColor: theme.isDark ? theme.surfaceBg : Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: theme.isDark ? Colors.white24 : Colors.black26,
                    borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 16),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: 1.1,
              children: [
                _attachBtn(Icons.photo_library_outlined, 'Галерея',
                    theme.primary, cardColor, labelColor, () {
                  Navigator.pop(ctx);
                  onPickGallery();
                }),
                _attachBtn(Icons.insert_drive_file_outlined, 'Файл',
                    Colors.purpleAccent, cardColor, labelColor, () {
                  Navigator.pop(ctx);
                  onPickFile();
                }),
                _attachBtn(Icons.location_on_outlined, 'Геопозиция',
                    Colors.green, cardColor, labelColor, () {
                  Navigator.pop(ctx);
                  onSendLocation();
                }),
                _attachBtn(Icons.person_outline, 'Контакт',
                    Colors.lightBlueAccent, cardColor, labelColor, () {
                  Navigator.pop(ctx);
                  onSendContact();
                }),
                _attachBtn(Icons.music_note_outlined, 'Музыка',
                    Colors.orangeAccent, cardColor, labelColor, () {
                  Navigator.pop(ctx);
                  onPickMusic();
                }),
                _attachBtn(Icons.poll_outlined, 'Опрос', Colors.pinkAccent,
                    cardColor, labelColor, () {
                  Navigator.pop(ctx);
                  onCreatePoll();
                }),
                _attachBtn(Icons.link_outlined, 'Статья', Colors.cyan,
                    cardColor, labelColor, () {
                  Navigator.pop(ctx);
                  onSendLink();
                }),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static Widget _attachBtn(IconData icon, String label, Color color,
      Color cardColor, Color labelColor, VoidCallback onTap) {
    return TapScale(
      scale: 0.94,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: color.withValues(alpha: 0.4)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: color.withValues(alpha: 0.18),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(height: 8),
              Text(label,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: labelColor)),
            ],
          ),
        ),
      ),
    );
  }
}

class PeerProfileScreen extends StatelessWidget {
  final TelegramService tgService;
  final int chatId;
  final String chatTitle;
  final String? avatarPath;

  const PeerProfileScreen({
    super.key,
    required this.tgService,
    required this.chatId,
    required this.chatTitle,
    this.avatarPath,
  });

  @override
  Widget build(BuildContext context) {
    final chatObj = tgService.chats.cast<Map<String, dynamic>?>().firstWhere(
          (c) => c?['id'] == chatId,
          orElse: () => null,
        );
    final int userId = chatObj?['type']?['user_id'] ?? 0;
    final user = tgService.usersCache[userId];
    final String phone = user?['phone_number']?.toString() ?? '';
    final String username =
        user?['usernames']?['editable_username']?.toString() ?? '';
    final String subtitle = tgService.getChatSubtitle(chatObj);

    return Scaffold(
      backgroundColor: const Color(0xFF0A0B10),
      body: SafeArea(
        child: Column(
          children: [
            // ПЛАВАЮЩИЕ КНОПКИ НАЗАД И ТРИ ТОЧКИ ВВЕРХУ
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF131622),
                      shape: BoxShape.circle,
                      border: Border.all(
                          color:
                              const Color(0xFF00F5D4).withValues(alpha: 0.35)),
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF131622),
                      shape: BoxShape.circle,
                      border: Border.all(
                          color:
                              const Color(0xFFB5179E).withValues(alpha: 0.45)),
                    ),
                    child: PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert, color: Colors.white),
                      color: const Color(0xFF131622),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                            color:
                                const Color(0xFF00F5D4).withValues(alpha: 0.4)),
                      ),
                      onSelected: (val) {
                        if (val == 'autodelete_1d') {
                          tgService.setChatAutoDelete(chatId, 86400);
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Автоудаление: 1 день')));
                        } else if (val == 'autodelete_off') {
                          tgService.setChatAutoDelete(chatId, 0);
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Автоудаление отключено')));
                        } else if (val == 'gift') {
                          Navigator.pop(context);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                            value: 'autodelete_1d',
                            child: Text('⏱ Автоудаление: 1 день')),
                        PopupMenuItem(
                            value: 'autodelete_off',
                            child: Text('⏱ Отключить автоудаление')),
                        PopupMenuItem(
                            value: 'gift',
                            child: Text('🎁 Отправить открытку Volna')),
                        PopupMenuItem(
                            value: 'block',
                            child: Text('🚫 Заблокировать',
                                style: TextStyle(color: Colors.redAccent))),
                      ],
                    ),
                  ),
                ],
              ),
            ),

// АВАТАРКА И ИМЯ
            CircleAvatar(
              radius: 50,
              backgroundColor: const Color(0xFFB5179E).withValues(alpha: 0.3),
              backgroundImage:
                  avatarPath != null ? FileImage(File(avatarPath!)) : null,
              child: avatarPath == null
                  ? Text(
                      chatTitle.isNotEmpty ? chatTitle[0].toUpperCase() : '?',
                      style: const TextStyle(
                          fontSize: 38,
                          color: Color(0xFF00F5D4),
                          fontWeight: FontWeight.bold))
                  : null,
            ),
            const SizedBox(height: 12),
            Text(chatTitle,
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(subtitle,
                  style:
                      const TextStyle(color: Colors.white54, fontSize: 13.5)),
            ],
            const SizedBox(height: 18),

// 4 КНОПКИ КАК НА ВИДЕО: ЧАТ, ЗВУК, ЗВОНОК, ВИДЕО
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _profileActionBtn(Icons.chat_bubble_outline, 'Чат',
                      () => Navigator.pop(context)),
                  const SizedBox(width: 8),
                  _profileActionBtn(Icons.notifications_none, 'Звук', () {
                    tgService.toggleChatMute(chatId, true);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Звук уведомлений переключён')));
                  }),
                  const SizedBox(width: 8),
                  _profileActionBtn(Icons.call_outlined, 'Звонок', () {
                    Navigator.pop(context);
                    Navigator.push(
                        context,
                        CupertinoPageRoute(
                            builder: (_) =>
                                CallScreen(chatId: chatId, title: chatTitle)));
                  }),
                  const SizedBox(width: 8),
                  _profileActionBtn(Icons.videocam_outlined, 'Видео', () {
                    Navigator.pop(context);
                    Navigator.push(
                        context,
                        CupertinoPageRoute(
                            builder: (_) => CallScreen(
                                chatId: chatId,
                                title: chatTitle,
                                isVideo: true)));
                  }),
                ],
              ),
            ),
            const SizedBox(height: 16),

// КАРТОЧКА ТЕЛЕФОНА И USERNAME
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF131622),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(phone.isNotEmpty ? '+$phone' : 'Номер скрыт',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                  const Text('Телефон',
                      style: TextStyle(color: Colors.white54, fontSize: 12)),
                  if (username.isNotEmpty) ...[
                    const Divider(color: Colors.white10, height: 22),
                    Text('@$username',
                        style: const TextStyle(
                            fontSize: 16,
                            color: Color(0xFF00F5D4),
                            fontWeight: FontWeight.bold)),
                    const Text('Имя пользователя',
                        style: TextStyle(color: Colors.white54, fontSize: 12)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

// СЕКЦИЯ ОТПРАВЛЕННЫХ ОТКРЫТОК / МЕДИА
            Expanded(
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF131622),
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(20)),
                  border: Border.all(color: Colors.white10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Доступные открытки для отправки',
                        style: TextStyle(
                            color: Color(0xFF00F5D4),
                            fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),
                    Expanded(
                      child: GridView.builder(
                        itemCount: volnaPostcards.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          childAspectRatio: 1.5,
                        ),
                        itemBuilder: (_, i) {
                          final c = volnaPostcards[i];
                          return Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF0A0B10),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: c.accentColor),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(c.emoji,
                                    style: const TextStyle(fontSize: 26)),
                                const SizedBox(height: 4),
                                Text(c.title,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold)),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _profileActionBtn(IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: TapScale(
        scale: 0.92,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF131622),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: const Color(0xFF00F5D4).withValues(alpha: 0.25)),
            ),
            child: Column(
              children: [
                Icon(icon, color: const Color(0xFF00F5D4), size: 22),
                const SizedBox(height: 4),
                Text(label,
                    style: const TextStyle(fontSize: 12, color: Colors.white)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}