import 'dart:io';
import 'package:flutter/material.dart';
import 'telegram_service.dart';
import 'postcard_generator.dart';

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
    bool isMuted = false;

    showMenu<String>(
      context: context,
      color: const Color(0xFF131622),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: const Color(0xFF00F5D4).withValues(alpha: 0.4)),
      ),
      position: const RelativeRect.fromLTRB(100, 88, 14, 0),
      items: [
        PopupMenuItem(
          value: 'mute',
          child: Row(
            children: const [
              Icon(Icons.notifications_none, color: Colors.white, size: 22),
              SizedBox(width: 14),
              Expanded(child: Text('Уведомления', style: TextStyle(fontSize: 15))),
              Icon(Icons.chevron_right, color: Colors.white54, size: 20),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'video',
          child: Row(
            children: const [
              Icon(Icons.videocam_outlined, color: Colors.white, size: 22),
              SizedBox(width: 14),
              Text('Видеозвонок', style: TextStyle(fontSize: 15)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'search',
          child: Row(
            children: const [
              Icon(Icons.search, color: Colors.white, size: 22),
              SizedBox(width: 14),
              Text('Поиск', style: TextStyle(fontSize: 15)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'wallpaper',
          child: Row(
            children: const [
              Icon(Icons.wallpaper_outlined, color: Color(0xFF00F5D4), size: 22),
              SizedBox(width: 14),
              Text('Изменить обои', style: TextStyle(fontSize: 15)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'clear',
          child: Row(
            children: const [
              Icon(Icons.cleaning_services_outlined, color: Colors.white, size: 22),
              SizedBox(width: 14),
              Text('Очистить историю', style: TextStyle(fontSize: 15)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: Row(
            children: const [
              Icon(Icons.delete_outline, color: Colors.redAccent, size: 22),
              SizedBox(width: 14),
              Text('Удалить чат', style: TextStyle(fontSize: 15, color: Colors.redAccent)),
            ],
          ),
        ),
      ],
    ).then((val) {
      if (!context.mounted || val == null) return;
      if (val == 'mute') {
        isMuted = !isMuted;
        tgService.toggleChatMute(chatId, isMuted);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isMuted ? 'Уведомления выключены' : 'Уведомления включены')),
        );
      } else if (val == 'video') {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Видеозвонки Volna скоро откроются')),
        );
      } else if (val == 'search') {
        onSearchTap();
      } else if (val == 'wallpaper') {
        onWallpaperTap();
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

  // НИЖНЯЯ ШТОРКА ВЛОЖЕНИЙ (ГАЛЕРЕЯ, ФАЙЛ, ГЕОПОЗИЦИЯ, КОНТАКТ, МУЗЫКА)
  static void showAttachmentSheet({
    required BuildContext context,
    required VoidCallback onPickGallery,
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131622),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 16),
            GridView.count(
              shrinkWrap: true,
              crossAxisCount: 3,
              mainAxisSpacing: 14,
              crossAxisSpacing: 14,
              childAspectRatio: 1.1,
              children: [
                _attachBtn(Icons.photo_library_outlined, 'Галерея', const Color(0xFF00F5D4), () {
                  Navigator.pop(ctx);
                  onPickGallery();
                }),
                _attachBtn(Icons.insert_drive_file_outlined, 'Файл', const Color(0xFFB5179E), () {
                  Navigator.pop(ctx);
                  onPickGallery();
                }),
                _attachBtn(Icons.location_on_outlined, 'Геопозиция', Colors.greenAccent, () {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Отправка геопозиции скоро появится')));
                }),
                _attachBtn(Icons.person_outline, 'Контакт', Colors.lightBlueAccent, () {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Отправка контакта скоро появится')));
                }),
                _attachBtn(Icons.music_note_outlined, 'Музыка', Colors.orangeAccent, () {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Отправка музыки скоро появится')));
                }),
                _attachBtn(Icons.poll_outlined, 'Опрос', Colors.purpleAccent, () {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Создание опросов скоро появится')));
                }),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static Widget _attachBtn(IconData icon, String label, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF0A0B10),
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
            Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }
}

// ЭКРАН ПРОФИЛЯ СОБЕСЕДНИКА (ОТКРЫВАЕТСЯ ПО НАЖАТИЮ НА ШАПКУ ЧАТА)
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
    final String username = user?['usernames']?['editable_username']?.toString() ?? '';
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
                      border: Border.all(color: const Color(0xFF00F5D4).withValues(alpha: 0.35)),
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
                      border: Border.all(color: const Color(0xFFB5179E).withValues(alpha: 0.45)),
                    ),
                    child: PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert, color: Colors.white),
                      color: const Color(0xFF131622),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(color: const Color(0xFF00F5D4).withValues(alpha: 0.4)),
                      ),
                      onSelected: (val) {
                        if (val == 'autodelete_1d') {
                          tgService.setChatAutoDelete(chatId, 86400);
ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Автоудаление: 1 день')));
} else if (val == 'autodelete_off') {
tgService.setChatAutoDelete(chatId, 0);
ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Автоудаление отключено')));
} else if (val == 'gift') {
Navigator.pop(context);
}
},
itemBuilder: (_) => const [
PopupMenuItem(value: 'autodelete_1d', child: Text('⏱ Автоудаление: 1 день')),
PopupMenuItem(value: 'autodelete_off', child: Text('⏱ Отключить автоудаление')),
PopupMenuItem(value: 'gift', child: Text('🎁 Отправить открытку Volna')),
PopupMenuItem(value: 'block', child: Text('🚫 Заблокировать', style: TextStyle(color: Colors.redAccent))),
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
backgroundImage: avatarPath != null ? FileImage(File(avatarPath!)) : null,
child: avatarPath == null
? Text(chatTitle.isNotEmpty ? chatTitle[0].toUpperCase() : '?',
style: const TextStyle(fontSize: 38, color: Color(0xFF00F5D4), fontWeight: FontWeight.bold))
: null,
),
const SizedBox(height: 12),
Text(chatTitle, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
if (subtitle.isNotEmpty) ...[
const SizedBox(height: 4),
Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 13.5)),
],
const SizedBox(height: 18),

// 4 КНОПКИ КАК НА ВИДЕО: ЧАТ, ЗВУК, ЗВОНОК, ВИДЕО
Padding(
padding: const EdgeInsets.symmetric(horizontal: 16),
child: Row(
children: [
_profileActionBtn(Icons.chat_bubble_outline, 'Чат', () => Navigator.pop(context)),
const SizedBox(width: 8),
_profileActionBtn(Icons.notifications_none, 'Звук', () {
tgService.toggleChatMute(chatId, true);
ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Звук уведомлений переключён')));
}),
const SizedBox(width: 8),
_profileActionBtn(Icons.call_outlined, 'Звонок', () {
ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Звонки Volna скоро появятся')));
}),
const SizedBox(width: 8),
_profileActionBtn(Icons.videocam_outlined, 'Видео', () {
ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Видеозвонки Volna скоро появятся')));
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
Text(phone.isNotEmpty ? '+$phone' : 'Номер скрыт', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
const Text('Телефон', style: TextStyle(color: Colors.white54, fontSize: 12)),
if (username.isNotEmpty) ...[
const Divider(color: Colors.white10, height: 22),
Text('@$username', style: const TextStyle(fontSize: 16, color: Color(0xFF00F5D4), fontWeight: FontWeight.bold)),
const Text('Имя пользователя', style: TextStyle(color: Colors.white54, fontSize: 12)),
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
borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
border: Border.all(color: Colors.white10),
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
const Text('Доступные открытки для отправки', style: TextStyle(color: Color(0xFF00F5D4), fontWeight: FontWeight.bold)),
const SizedBox(height: 12),
Expanded(
child: GridView.builder(
itemCount: volnaPostcards.length,
gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.5,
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
Text(c.emoji, style: const TextStyle(fontSize: 26)),
const SizedBox(height: 4),
Text(c.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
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
child: InkWell(
onTap: onTap,
borderRadius: BorderRadius.circular(16),
child: Container(
padding: const EdgeInsets.symmetric(vertical: 12),
decoration: BoxDecoration(
color: const Color(0xFF131622),
borderRadius: BorderRadius.circular(16),
border: Border.all(color: const Color(0xFF00F5D4).withValues(alpha: 0.25)),
),
child: Column(
children: [
Icon(icon, color: const Color(0xFF00F5D4), size: 22),
const SizedBox(height: 4),
Text(label, style: const TextStyle(fontSize: 12, color: Colors.white)),
],
),
),
),
);
}
}
