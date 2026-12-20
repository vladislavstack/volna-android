import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'telegram_service.dart';
import 'auth_flow.dart';
import 'postcard_generator.dart';

final TelegramService tgService = TelegramService();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await tgService.init();
  runApp(const VolnaApp());
}

class VolnaApp extends StatelessWidget {
  const VolnaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Volna',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0A0B10),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF00F5D4),
          secondary: Color(0xFFB5179E),
          surface: Color(0xFF131622),
        ),
      ),
      home: ListenableBuilder(
        listenable: tgService,
        builder: (context, _) {
          return tgService.authState == 'ready'
              ? const MainNavigationScreen()
              : VolnaAuthFlow(tgService: tgService);
        },
      ),
    );
  }
}

class _Snowflake {
  double x;
  double y;
  double radius;
  double speed;
  double drift;
  bool isNeon;

  _Snowflake({
    required this.x,
    required this.y,
    required this.radius,
    required this.speed,
    required this.drift,
    required this.isNeon,
  });
}

class WinterHeaderSnow extends StatefulWidget {
  const WinterHeaderSnow({super.key});

  @override
  State<WinterHeaderSnow> createState() => _WinterHeaderSnowState();
}

class _WinterHeaderSnowState extends State<WinterHeaderSnow> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  final List<_Snowflake> _flakes = [];
  final Random _rnd = Random();

  bool get _isWinterSeason {
    final now = DateTime.now();
    return now.month == 12 || now.month == 1 || now.month == 2;
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(seconds: 10))
      ..addListener(() {
        if (!_isWinterSeason) return;
        for (final f in _flakes) {
          f.y += f.speed;
          f.x += sin(f.y * 0.05) * f.drift;
          if (f.y > 70) {
            f.y = -5;
            f.x = _rnd.nextDouble();
          }
          if (f.x > 1.0) f.x = 0.0;
          if (f.x < 0.0) f.x = 1.0;
        }
        setState(() {});
      });

    if (_isWinterSeason) {
      for (int i = 0; i < 28; i++) {
        _flakes.add(_Snowflake(
          x: _rnd.nextDouble(),
          y: _rnd.nextDouble() * 70,
          radius: 1.2 + _rnd.nextDouble() * 2.0,
          speed: 0.35 + _rnd.nextDouble() * 0.55,
          drift: 0.0015 + _rnd.nextDouble() * 0.002,
          isNeon: _rnd.nextBool(),
        ));
      }
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isWinterSeason) return const SizedBox.shrink();
    return IgnorePointer(
      child: CustomPaint(
        painter: _SnowPainter(_flakes),
        size: Size.infinite,
      ),
    );
  }
}

class _SnowPainter extends CustomPainter {
  final List<_Snowflake> flakes;
  _SnowPainter(this.flakes);

  @override
  void paint(Canvas canvas, Size size) {
    for (final f in flakes) {
      final paint = Paint()
        ..color = f.isNeon
            ? const Color(0xFF00F5D4).withValues(alpha: 0.55)
            : Colors.white.withValues(alpha: 0.65);
      canvas.drawCircle(Offset(f.x * size.width, f.y), f.radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) => true;
}

class AnimatedConnectionTitle extends StatefulWidget {
  const AnimatedConnectionTitle({super.key});

  @override
  State<AnimatedConnectionTitle> createState() => _AnimatedConnectionTitleState();
}

class _AnimatedConnectionTitleState extends State<AnimatedConnectionTitle> {
  int _dots = 1;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 450), (_) {
      if (mounted) {
        setState(() {
          _dots = (_dots % 3) + 1;
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tgService,
      builder: (context, _) {
        final status = tgService.connectionStatus;
        final dotsStr = '.' * _dots;

        String label = 'VOLNA';
        Color textColor = const Color(0xFF00F5D4);
        double spacing = 2.0;

        if (status == 'waiting_network') {
          label = 'Ожидание сети$dotsStr';
          textColor = Colors.orangeAccent;
          spacing = 0.5;
        } else if (status == 'connecting') {
          label = 'Соединение$dotsStr';
          textColor = const Color(0xFFB5179E);
          spacing = 0.5;
        } else if (status == 'updating') {
          label = 'Обновление$dotsStr';
          textColor = const Color(0xFF00F5D4);
          spacing = 0.5;
        }

        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: Text(
            label,
            key: ValueKey<String>(status),
            style: TextStyle(
              color: textColor,
              fontWeight: FontWeight.bold,
              fontSize: status == 'ready' ? 20 : 17,
              letterSpacing: spacing,
            ),
          ),
        );
      },
    );
  }
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});
  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _idx = 0;

  @override
  Widget build(BuildContext context) {
    final pages = const [
      ChatsTab(),
      ContactsTab(),
      SettingsTab(),
      ProfileTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0B10),
        flexibleSpace: const WinterHeaderSnow(),
        title: const AnimatedConnectionTitle(),
      ),
      body: pages[_idx],
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        backgroundColor: const Color(0xFF131622),
        currentIndex: _idx,
        selectedItemColor: const Color(0xFF00F5D4),
        unselectedItemColor: Colors.white38,
        selectedFontSize: 12,
        unselectedFontSize: 11,
        onTap: (i) => setState(() => _idx = i),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.chat_bubble_outline), label: 'Чаты'),
          BottomNavigationBarItem(icon: Icon(Icons.contacts_outlined), label: 'Контакты'),
          BottomNavigationBarItem(icon: Icon(Icons.settings_outlined), label: 'Настройки'),
          BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: 'Профиль'),
        ],
      ),
    );
  }
}

class ChatsTab extends StatelessWidget {
  const ChatsTab({super.key});

  String _formatChatTime(int? timestamp) {
    if (timestamp == null || timestamp == 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    }
    return '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}';
  }

  String _extractPreviewText(Map<String, dynamic>? lastMsg) {
    if (lastMsg == null) return 'Нет сообщений';
    final content = lastMsg['content'] as Map<String, dynamic>?;
    if (content == null) return '';

    final type = content['@type']?.toString() ?? '';
    final caption = content['caption']?['text']?.toString() ?? '';
    final capSuffix = caption.isNotEmpty ? ' $caption' : '';

    switch (type) {
      case 'messageText':
        return content['text']?['text']?.toString() ?? '';
      case 'messagePhoto':
        return '🖼${capSuffix.isNotEmpty ? capSuffix : ' Фото / Открытка'}';
      case 'messageVideo':
        return '🎥${capSuffix.isNotEmpty ? capSuffix : ' Видео'}';
      case 'messageVoiceNote':
        return '🎤 Голосовое сообщение';
      case 'messageVideoNote':
        return '⭕ Видеосообщение';
      case 'messageAudio':
        return '🎵${capSuffix.isNotEmpty ? capSuffix : ' Аудиозапись'}';
      case 'messageDocument':
        final fileName = content['document']?['file_name']?.toString() ?? 'Файл';
        return '📎 $fileName';
      case 'messageSticker':
        final emoji = content['sticker']?['emoji']?.toString() ?? '😊';
        return '$emoji Стикер';
      case 'messageAnimation':
        return '👾 GIF';
      default:
        return 'Системное сообщение';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tgService,
      builder: (context, _) {
        if (tgService.chats.isEmpty) {
          return const Center(child: Text('Загрузка чатов...'));
        }
        return ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 4),
          itemCount: tgService.chats.length,
          separatorBuilder: (_, __) => const Divider(color: Colors.white10, height: 1, indent: 78),
          itemBuilder: (context, i) {
            final chat = tgService.chats[i];
            final int chatId = chat['id'] as int;
            final String title = chat['title']?.toString() ?? 'Чат';
            final chatType = chat['type']?['@type']?.toString() ?? '';
            final bool isGroup = chatType == 'chatTypeBasicGroup' ||
                (chatType == 'chatTypeSupergroup' && chat['type']?['is_channel'] != true);
            final positions = chat['positions'] as List<dynamic>? ?? [];
            final bool isPinned = positions.isNotEmpty && positions.first['is_pinned'] == true;

            final lastMsg = chat['last_message'] as Map<String, dynamic>?;
            final int lastMsgId = lastMsg?['id'] ?? 0;
            final bool isOutgoing = lastMsg?['is_outgoing'] == true;
            final int lastReadOutboxId = tgService.lastReadOutboxIds[chatId] ?? 0;
            final bool isRead = isOutgoing && lastMsgId <= lastReadOutboxId && lastMsgId > 0;
            final int unreadCount = chat['unread_count'] ?? 0;

            String senderPrefix = '';
            if (isOutgoing) {
              senderPrefix = 'Вы';
            } else if (isGroup && lastMsg != null) {
              final sender = lastMsg['sender_id'] as Map<String, dynamic>?;
              if (sender != null && sender['@type'] == 'messageSenderUser') {
                senderPrefix = tgService.getUserName(sender['user_id'] as int);
              }
            }

            final String timeStr = _formatChatTime(lastMsg?['date'] as int?);
            final String previewText = _extractPreviewText(lastMsg);

            final photoFile = chat['photo']?['small'] as Map<String, dynamic>?;
            final avatarPath = tgService.getFilePath(photoFile);

            return InkWell(
              onTap: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => ChatScreen(chatId: chatId, chatTitle: title, avatarPath: avatarPath),
              )),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 27,
                      backgroundColor: const Color(0xFFB5179E).withValues(alpha: 0.25),
                      backgroundImage: avatarPath != null ? FileImage(File(avatarPath)) : null,
                      child: avatarPath == null
                          ? Text(title.isNotEmpty ? title[0].toUpperCase() : '?',
                              style: const TextStyle(color: Color(0xFF00F5D4), fontWeight: FontWeight.bold, fontSize: 20))
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
                                ),
                              ),
                              const SizedBox(width: 6),
                              if (isOutgoing) ...[
                                Icon(
                                  isRead ? Icons.done_all : Icons.done,
                                  size: 16,
                                  color: isRead ? const Color(0xFF00F5D4) : Colors.white38,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Text(
                                timeStr,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: unreadCount > 0 ? const Color(0xFF00F5D4) : Colors.white38,
                                ),
                              ),
                            ],
                          ),
                          if (senderPrefix.isNotEmpty && isGroup && !isOutgoing) ...[
                            const SizedBox(height: 2),
                            Text(
                              senderPrefix,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Color(0xFF00F5D4), fontSize: 13.5, fontWeight: FontWeight.w500),
                            ),
                          ],
                          const SizedBox(height: 2),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: RichText(
                                  maxLines: (senderPrefix.isNotEmpty && isGroup && !isOutgoing) ? 1 : 2,
                                  overflow: TextOverflow.ellipsis,
                                  text: TextSpan(
                                    style: const TextStyle(fontSize: 14, color: Colors.white60, height: 1.25),
                                    children: [
                                      if (isOutgoing)
                                        const TextSpan(
                                          text: 'Вы: ',
                                          style: TextStyle(color: Color(0xFF00F5D4), fontWeight: FontWeight.w500),
                                        ),
                                      TextSpan(text: previewText),
                                    ],
                                  ),
                                ),
                              ),
                              if (unreadCount > 0) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF00F5D4),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '$unreadCount',
                                    style: const TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ] else if (isPinned) ...[
                                const SizedBox(width: 8),
                                const Icon(Icons.push_pin_outlined, size: 16, color: Colors.white38),
                              ],
                            ],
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
      },
    );
  }
}

class ContactsTab extends StatelessWidget {
  const ContactsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tgService,
      builder: (context, _) {
        final ids = tgService.contactUserIds;
        if (ids.isEmpty) {
          return const Center(child: Text('Список контактов загружается или пуст', style: TextStyle(color: Colors.white54)));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: ids.length,
          itemBuilder: (context, i) {
            final userId = ids[i];
            final user = tgService.usersCache[userId];
            final firstName = user?['first_name']?.toString() ?? 'Пользователь';
            final lastName = user?['last_name']?.toString() ?? '';
            final fullName = '$firstName $lastName'.trim();
            final phone = user?['phone_number']?.toString() ?? '';
            final photoFile = user?['profile_photo']?['small'] as Map<String, dynamic>?;
            final avatarPath = tgService.getFilePath(photoFile);

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF131622),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white10),
              ),
              child: ListTile(
                onTap: () async {
                  final chatInfo = await tgService.createPrivateChat(userId);
                  if (context.mounted) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ChatScreen(
                          chatId: chatInfo['id'] as int,
                          chatTitle: chatInfo['title'] as String,
                          avatarPath: avatarPath,
                        ),
                      ),
                    );
                  }
                },
                leading: CircleAvatar(
                  radius: 22,
                  backgroundColor: const Color(0xFF00F5D4).withValues(alpha: 0.2),
                  backgroundImage: avatarPath != null ? FileImage(File(avatarPath)) : null,
                  child: avatarPath == null
                      ? Text(fullName.isNotEmpty ? fullName[0].toUpperCase() : '?',
                          style: const TextStyle(color: Color(0xFF00F5D4), fontWeight: FontWeight.bold))
                      : null,
                ),
                title: Text(fullName, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(phone.isNotEmpty ? '+$phone' : 'Контакт Telegram', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                trailing: const Icon(Icons.chat_outlined, color: Color(0xFFB5179E), size: 20),
              ),
            );
          },
        );
      },
    );
  }
}

class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key});

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  bool _neonGlow = true;
  bool _notifications = true;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF131622), Color(0xFF231136)]),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFF00F5D4)),
          ),
          child: const Row(
            children: [
              Icon(Icons.bolt, size: 42, color: Color(0xFF00F5D4)),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Подписка Volna+', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    SizedBox(height: 4),
                    Text('Оплата подписки скоро откроется', style: TextStyle(color: Colors.white60, fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        SwitchListTile(
          title: const Text('Неоновая подсветка рамок'),
          subtitle: const Text('Свечение элементов интерфейса Volna', style: TextStyle(color: Colors.white54, fontSize: 12)),
          activeThumbColor: const Color(0xFF00F5D4),
          value: _neonGlow,
          onChanged: (v) => setState(() => _neonGlow = v),
        ),
        SwitchListTile(
          title: const Text('Уведомления о сообщениях'),
          subtitle: const Text('Звук и вибрация при новых входящих', style: TextStyle(color: Colors.white54, fontSize: 12)),
          activeThumbColor: const Color(0xFF00F5D4),
          value: _notifications,
          onChanged: (v) => setState(() => _notifications = v),
        ),
        const Divider(color: Colors.white12, height: 32),
        ListTile(
          leading: const Icon(Icons.card_giftcard, color: Color(0xFFB5179E)),
          title: const Text('Каталог открыток Volna'),
          subtitle: const Text('Доступно 4 эксклюзивные открытки', style: TextStyle(color: Colors.white54, fontSize: 12)),
          trailing: const Icon(Icons.chevron_right, color: Colors.white38),
          onTap: () {
            showModalBottomSheet(
              context: context,
              backgroundColor: const Color(0xFF131622),
              builder: (_) => Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('ОТКРЫТКИ VOLNA (ОТПРАВКА ВНУТРИ ЧАТОВ)',
                        style: TextStyle(color: Color(0xFF00F5D4), fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    ...volnaPostcards.map((c) => ListTile(
                          leading: Text(c.emoji, style: const TextStyle(fontSize: 26)),
                          title: Text(c.title),
                        )),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tgService,
      builder: (context, _) {
        final user = tgService.currentUser;
        final firstName = user?['first_name']?.toString() ?? 'Пользователь';
        final lastName = user?['last_name']?.toString() ?? '';
        final fullName = '$firstName $lastName'.trim();
        final phone = user?['phone_number']?.toString() ?? '';
        final username = user?['usernames']?['editable_username']?.toString() ?? '';
        final photoFile = user?['profile_photo']?['small'] as Map<String, dynamic>?;
        final avatarPath = tgService.getFilePath(photoFile);

        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF00F5D4), width: 2),
                  boxShadow: [BoxShadow(color: const Color(0xFF00F5D4).withValues(alpha: 0.3), blurRadius: 20)],
                ),
                child: CircleAvatar(
                  radius: 52,
                  backgroundColor: const Color(0xFF131622),
                  backgroundImage: avatarPath != null ? FileImage(File(avatarPath)) : null,
                  child: avatarPath == null
                      ? Text(fullName.isNotEmpty ? fullName[0].toUpperCase() : 'V',
                          style: const TextStyle(fontSize: 38, color: Color(0xFF00F5D4), fontWeight: FontWeight.bold))
                      : null,
                ),
              ),
              const SizedBox(height: 16),
              Text(fullName, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              if (username.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text('@$username', style: const TextStyle(color: Color(0xFF00F5D4), fontSize: 15)),
              ],
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF131622),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white10),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Телефон', style: TextStyle(color: Colors.white54)),
                        Text(phone.isNotEmpty ? '+$phone' : 'Скрыт', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const Divider(color: Colors.white10, height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('ID аккаунта', style: TextStyle(color: Colors.white54)),
                        Text('${user?['id'] ?? '-'}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ],
                ),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        backgroundColor: const Color(0xFF131622),
                        title: const Text('Выход из аккаунта'),
                        content: const Text('Вы действительно хотите выйти из аккаунта Telegram в Volna?'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
                          TextButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              tgService.logOut();
                            },
                            child: const Text('Выйти', style: TextStyle(color: Colors.redAccent)),
                          ),
                        ],
                      ),
                    );
                  },
                  icon: const Icon(Icons.logout, color: Colors.redAccent),
                  label: const Text('ВЫЙТИ ИЗ АККАУНТА', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.redAccent),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class ChatScreen extends StatefulWidget {
  final int chatId;
  final String chatTitle;
  final String? avatarPath;
  const ChatScreen({super.key, required this.chatId, required this.chatTitle, this.avatarPath});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _msgCtrl = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  bool _sendingMedia = false;

  Map<String, dynamic>? _replyingMessage;
  Map<String, dynamic>? _editingMessage;

  static const List<String> _monthsRu = [
    '', 'января', 'февраля', 'марта', 'апреля', 'мая', 'июня',
    'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря'
  ];

  @override
  void initState() {
    super.initState();
    tgService.openChat(widget.chatId);
    _msgCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    tgService.closeChat();
    _msgCtrl.dispose();
    super.dispose();
  }

  String _formatTime(int? timestamp) {
    if (timestamp == null) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  String _formatDateChip(int? timestamp) {
    if (timestamp == null) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
    return '${dt.day} ${_monthsRu[dt.month]}';
  }

  bool _isSameDay(int? ts1, int? ts2) {
    if (ts1 == null || ts2 == null) return true;
    final d1 = DateTime.fromMillisecondsSinceEpoch(ts1 * 1000);
    final d2 = DateTime.fromMillisecondsSinceEpoch(ts2 * 1000);
    return d1.year == d2.year && d1.month == d2.month && d1.day == d2.day;
  }

  String _getMessagePreview(Map<String, dynamic> msg) {
    final content = msg['content'] as Map<String, dynamic>?;
    if (content?['@type'] == 'messageText') {
      return content?['text']?['text']?.toString() ?? '';
    }
    return '[Медиафайл]';
  }

  Future<void> _pickGalleryImage() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (image != null) {
      setState(() => _sendingMedia = true);
      tgService.sendPhotoMessage(widget.chatId, image.path, '');
      if (mounted) setState(() => _sendingMedia = false);
    }
  }

  void _openPostcardPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131622),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('ОТПРАВИТЬ КАРТИНКУ-ОТКРЫТКУ', style: TextStyle(color: Color(0xFF00F5D4), fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            GridView.builder(
              shrinkWrap: true,
              itemCount: volnaPostcards.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.5,
              ),
              itemBuilder: (_, i) {
                final card = volnaPostcards[i];
                return InkWell(
                  onTap: () async {
                    Navigator.pop(ctx);
                    setState(() => _sendingMedia = true);
                    final pngPath = await PostcardGenerator.renderToPng(card);
                    tgService.sendPhotoMessage(widget.chatId, pngPath, '🎁 ${card.title}');
                    if (mounted) setState(() => _sendingMedia = false);
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0B10),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: card.accentColor),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(card.emoji, style: const TextStyle(fontSize: 28)),
                        const SizedBox(height: 4),
                        Text(card.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool hasText = _msgCtrl.text.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFF0A0B10),
      body: SafeArea(
        child: Column(
          children: [
            // ПЛАВАЮЩАЯ ШАПКА ЧАТА
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
              child: Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF131622),
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFF00F5D4).withValues(alpha: 0.35)),
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white, size: 22),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ListenableBuilder(
                      listenable: tgService,
                      builder: (context, _) {
                        final chatObj = tgService.chats.cast<Map<String, dynamic>?>().firstWhere(
                              (c) => c?['id'] == widget.chatId,
                              orElse: () => null,
                            );
                        final subtitle = tgService.getChatSubtitle(chatObj);
                        final isOnline = subtitle == 'в сети';

                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF131622),
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(color: const Color(0xFF00F5D4).withValues(alpha: 0.35)),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 19,
                                backgroundColor: const Color(0xFFB5179E).withValues(alpha: 0.3),
                                backgroundImage: widget.avatarPath != null ? FileImage(File(widget.avatarPath!)) : null,
                                child: widget.avatarPath == null
                                    ? Text(widget.chatTitle.isNotEmpty ? widget.chatTitle[0].toUpperCase() : '?')
                                    : null,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      widget.chatTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5, color: Colors.white),
                                    ),
                                    if (subtitle.isNotEmpty)
                                      Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: isOnline ? const Color(0xFF00F5D4) : Colors.white54,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF131622),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: const Color(0xFFB5179E).withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.call_outlined, color: Colors.white, size: 20),
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Голосовые звонки Volna скоро появятся')),
                            );
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.more_vert, color: Colors.white, size: 20),
                          onPressed: () {},
                        ),
                      ],
                     ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (_sendingMedia) const LinearProgressIndicator(color: Color(0xFF00F5D4)),
            // СПИСОК СООБЩЕНИЙ С ПАРЯЩИМ МЕНЮ И ЖИВЫМИ РЕАКЦИЯМИ
            Expanded(
              child: ListenableBuilder(
                listenable: tgService,
                builder: (context, _) {
                  final msgs = tgService.activeChatMessages;
                  if (msgs.isEmpty) {
                    return const Center(
                      child: CircularProgressIndicator(color: Color(0xFF00F5D4), strokeWidth: 3),
                    );
                  }

                  final lastReadId = tgService.lastReadOutboxIds[widget.chatId] ?? 0;

                  return ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    itemCount: msgs.length,
                    itemBuilder: (context, i) {
                      final m = msgs[i];
                      final int msgId = m['id'] ?? 0;
                      final bool isMe = m['is_outgoing'] == true;
                      final bool isRead = isMe && msgId <= lastReadId && msgId > 0;
                      final bool isEdited = (m['edit_date'] ?? 0) > 0;
                      final int? msgDate = m['date'] as int?;
                      final String timeStr = _formatTime(msgDate);

                      final int? olderDate = (i + 1 < msgs.length) ? (msgs[i + 1]['date'] as int?) : null;
                      final bool showDateChip = (i == msgs.length - 1) || !_isSameDay(msgDate, olderDate);

                      final content = m['content'] as Map<String, dynamic>?;
                      final type = content?['@type'];

                      final List<dynamic> reactions = m['interaction_info']?['reactions']?['reactions'] as List<dynamic>? ?? [];

                      Widget bodyWidget;
                      if (type == 'messagePhoto') {
                        final sizes = content?['photo']?['sizes'] as List<dynamic>? ?? [];
                        final bestSize = sizes.isNotEmpty ? sizes.last as Map<String, dynamic> : null;
                        final photoPath = tgService.getFilePath(bestSize?['photo'] as Map<String, dynamic>?);
                        final caption = content?['caption']?['text']?.toString() ?? '';

                        bodyWidget = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (photoPath != null)
                              GestureDetector(
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => FullScreenImageViewer(imagePath: photoPath)),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.file(File(photoPath), width: 240, fit: BoxFit.cover),
                                ),
                              )
                            else
                              const Padding(
                                padding: EdgeInsets.all(24),
                                child: CircularProgressIndicator(color: Color(0xFF00F5D4)),
                              ),
                            if (caption.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(caption, style: const TextStyle(fontSize: 14.5, color: Colors.white)),
                            ],
                          ],
                        );
                      } else {
                        final text = content?['text']?['text']?.toString() ?? '[Вложение]';
                        bodyWidget = Text(text, style: const TextStyle(fontSize: 15, color: Colors.white));
                      }

                      return Column(
                        children: [
                          if (showDateChip)
                            Container(
                              margin: const EdgeInsets.symmetric(vertical: 10),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xFF131622).withValues(alpha: 0.9),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: Colors.white12),
                              ),
                              child: Text(
                                _formatDateChip(msgDate),
                                style: const TextStyle(fontSize: 12.5, color: Colors.white70, fontWeight: FontWeight.w500),
                              ),
                            ),
                          Align(
                            alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                            child: GestureDetector(
                              onTap: () {
                                MessageActionsOverlay.show(
                                  context: context,
                                  tgService: tgService,
                                  chatId: widget.chatId,
                                  chatTitle: widget.chatTitle,
                                  message: m,
                                  isRead: isRead,
                                  onReply: () {
                                    setState(() {
                                      _editingMessage = null;
                                      _replyingMessage = m;
                                    });
                                  },
                                  onEdit: () {
                                    setState(() {
                                      _replyingMessage = null;
                                      _editingMessage = m;
                                      _msgCtrl.text = _getMessagePreview(m);
                                    });
                                  },
                                );
                              },
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 3),
                                padding: const EdgeInsets.fromLTRB(12, 9, 12, 6),
                                constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
                                decoration: BoxDecoration(
                                  color: isMe ? const Color(0xFF122629) : const Color(0xFF131622),
                                  borderRadius: BorderRadius.only(
                                    topLeft: const Radius.circular(18),
                                    topRight: const Radius.circular(18),
                                    bottomLeft: Radius.circular(isMe ? 18 : 4),
                                    bottomRight: Radius.circular(isMe ? 4 : 18),
                                  ),
                                  border: Border.all(
                                    color: isMe
                                        ? const Color(0xFF00F5D4).withValues(alpha: 0.65)
                                        : const Color(0xFFB5179E).withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Align(alignment: Alignment.centerLeft, child: bodyWidget),
                                    if (reactions.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: reactions.map((r) {
                                            final String emoji = r['type']?['emoji']?.toString() ?? '❤️';
                                            final int count = r['total_count'] ?? 1;
                                            final bool chosen = r['is_chosen'] == true;
                                            return GestureDetector(
                                              onTap: () => tgService.toggleReaction(widget.chatId, msgId, emoji, chosen),
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: chosen
                                                      ? const Color(0xFF00F5D4).withValues(alpha: 0.25)
                                                      : Colors.white10,
                                                  borderRadius: BorderRadius.circular(12),
                                                  border: Border.all(
                                                    color: chosen ? const Color(0xFF00F5D4) : Colors.transparent,
                                                  ),
                                                ),
                                                child: Text(
                                                  '$emoji $count',
                                                  style: const TextStyle(fontSize: 12.5, color: Colors.white),
                                                ),
                                                ),
                                              ),
                                            );
                                          }).toList(),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 3),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (isEdited) ...[
                                          const Text('изменено ', style: TextStyle(fontSize: 10.5, color: Colors.white38)),
                                        ],
                                        Text(timeStr, style: const TextStyle(fontSize: 11, color: Colors.white54)),
                                        if (isMe) ...[
                                          const SizedBox(width: 4),
                                          Icon(
                                            isRead ? Icons.done_all : Icons.done,
                                            size: 15,
                                            color: isRead ? const Color(0xFF00F5D4) : Colors.white54,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),

            // ПЛАШКА ОТВЕТА ИЛИ РЕДАКТИРОВАНИЯ НАД СТРОКОЙ ВВОДА
            if (_replyingMessage != null || _editingMessage != null)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 14),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF131622),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                  border: Border.all(color: const Color(0xFF00F5D4).withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    Icon(
                      _editingMessage != null ? Icons.edit : Icons.reply,
                      color: const Color(0xFF00F5D4),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _editingMessage != null ? 'Редактирование сообщения' : 'Ответ на сообщение',
                            style: const TextStyle(color: Color(0xFF00F5D4), fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            _getMessagePreview((_editingMessage ?? _replyingMessage)!),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white54, size: 18),
                      onPressed: () {
                        setState(() {
                          _replyingMessage = null;
                          _editingMessage = null;
                          _msgCtrl.clear();
                        });
                      },
                    ),
                  ],
                ),
              ),

            // НИЖНЯЯ ПЛАВАЮЩАЯ СТРОКА ВВОДА
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF131622),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: const Color(0xFF00F5D4).withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.card_giftcard, color: Color(0xFFB5179E), size: 23),
                            onPressed: _openPostcardPicker,
                          ),
                          Expanded(
                            child: TextField(
                              controller: _msgCtrl,
                              style: const TextStyle(color: Colors.white, fontSize: 15.5),
                              decoration: const InputDecoration(
                                hintText: 'Сообщение',
                                hintStyle: TextStyle(color: Colors.white38),
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.attach_file, color: Colors.white60, size: 22),
                            onPressed: _pickGalleryImage,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF00F5D4),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(color: const Color(0xFF00F5D4).withValues(alpha: 0.35), blurRadius: 12),
                      ],
                    ),
                    child: IconButton(
                      icon: Icon(
                        _editingMessage != null ? Icons.check : (hasText ? Icons.send : Icons.mic_none),
                        color: Colors.black,
                        size: 23,
                      ),
                      onPressed: () {
                        if (hasText) {
                          if (_editingMessage != null) {
                            tgService.editTextMessage(widget.chatId, _editingMessage!['id'] as int, _msgCtrl.text);
                            setState(() => _editingMessage = null);
                          } else if (_replyingMessage != null) {
                            tgService.sendReplyMessage(widget.chatId, _msgCtrl.text, _replyingMessage!['id'] as int);
                            setState(() => _replyingMessage = null);
                          } else {
                            tgService.sendTextMessage(widget.chatId, _msgCtrl.text);
                          }
                          _msgCtrl.clear();
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Голосовые сообщения скоро появятся')),
                          );
                        }
                      },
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

class FullScreenImageViewer extends StatelessWidget {
  final String imagePath;
  const FullScreenImageViewer({super.key, required this.imagePath});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Color(0xFF00F5D4)),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.8,
          maxScale: 4.0,
          child: Image.file(File(imagePath)),
        ),
      ),
    );
  }
}

  @override
  Widget build(BuildContext context) {
    final bool hasText = _msgCtrl.text.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFF0A0B10),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
              child: Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF131622),
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFF00F5D4).withValues(alpha: 0.35)),
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white, size: 22),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ListenableBuilder(
                      listenable: tgService,
                      builder: (context, _) {
                        final chatObj = tgService.chats.cast<Map<String, dynamic>?>().firstWhere(
                              (c) => c?['id'] == widget.chatId,
                              orElse: () => null,
                            );
                        final subtitle = tgService.getChatSubtitle(chatObj);
                        final isOnline = subtitle == 'в сети';

                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF131622),
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(color: const Color(0xFF00F5D4).withValues(alpha: 0.35)),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 19,
                                backgroundColor: const Color(0xFFB5179E).withValues(alpha: 0.3),
                                backgroundImage: widget.avatarPath != null ? FileImage(File(widget.avatarPath!)) : null,
                                child: widget.avatarPath == null
                                    ? Text(widget.chatTitle.isNotEmpty ? widget.chatTitle[0].toUpperCase() : '?')
                                    : null,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      widget.chatTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5, color: Colors.white),
                                    ),
                                    if (subtitle.isNotEmpty)
                                      Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: isOnline ? const Color(0xFF00F5D4) : Colors.white54,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF131622),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: const Color(0xFFB5179E).withValues(alpha: 0.45)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.call_outlined, color: Colors.white, size: 20),
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Голосовые звонки Volna скоро появятся')),
                            );
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.more_vert, color: Colors.white, size: 20),
                          onPressed: () {},
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (_sendingMedia) const LinearProgressIndicator(color: Color(0xFF00F5D4)),
            Expanded(
              child: ListenableBuilder(
                listenable: tgService,
                builder: (context, _) {
                  final msgs = tgService.activeChatMessages;
                  if (msgs.isEmpty) {
                    return const Center(
                      child: CircularProgressIndicator(color: Color(0xFF00F5D4), strokeWidth: 3),
                    );
                  }

                  final lastReadId = tgService.lastReadOutboxIds[widget.chatId] ?? 0;

                  return ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    itemCount: msgs.length,
                    itemBuilder: (context, i) {
                      final m = msgs[i];
                      final int msgId = m['id'] ?? 0;
                      final bool isMe = m['is_outgoing'] == true;
                      final bool isRead = isMe && msgId <= lastReadId && msgId > 0;
                      final int? msgDate = m['date'] as int?;
                      final String timeStr = _formatTime(msgDate);

                      final int? olderDate = (i + 1 < msgs.length) ? (msgs[i + 1]['date'] as int?) : null;
                      final bool showDateChip = (i == msgs.length - 1) || !_isSameDay(msgDate, olderDate);

                      final content = m['content'] as Map<String, dynamic>?;
                      final type = content?['@type'];

                      Widget bodyWidget;
                      if (type == 'messagePhoto') {
                      final sizes = content?['photo']?['sizes'] as List<dynamic>? ?? [];
                      final bestSize = sizes.isNotEmpty ? sizes.last as Map<String, dynamic> : null;
                      final photoPath = tgService.getFilePath(bestSize?['photo'] as Map<String, dynamic>?);
                      final caption = content?['caption']?['text']?.toString() ?? '';

                      bodyWidget = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (photoPath != null)
                            GestureDetector(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => FullScreenImageViewer(imagePath: photoPath)),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.file(File(photoPath), width: 240, fit: BoxFit.cover),
                              ),
                            )
                          else
                            const Padding(
                              padding: EdgeInsets.all(24),
                              child: CircularProgressIndicator(color: Color(0xFF00F5D4)),
                            ),
                          if (caption.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(caption, style: const TextStyle(fontSize: 14.5, color: Colors.white)),
                          ],
                        ],
                      );
                    } else {
                      final text = content?['text']?['text']?.toString() ?? '[Вложение]';
                      bodyWidget = Text(text, style: const TextStyle(fontSize: 15, color: Colors.white));
                    }

                    return Column(
                      children: [
                        if (showDateChip)
                          Container(
                            margin: const EdgeInsets.symmetric(vertical: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFF131622).withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.white12),
                            ),
                            child: Text(
                              _formatDateChip(msgDate),
                              style: const TextStyle(fontSize: 12.5, color: Colors.white70, fontWeight: FontWeight.w500),
                            ),
                          ),
                        Align(
                          alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 3),
                            padding: const EdgeInsets.fromLTRB(12, 9, 12, 6),
                            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
                            decoration: BoxDecoration(
                              color: isMe ? const Color(0xFF122629) : const Color(0xFF131622),
                              borderRadius: BorderRadius.only(
                                topLeft: const Radius.circular(18),
                                topRight: const Radius.circular(18),
                                bottomLeft: Radius.circular(isMe ? 18 : 4),
                                bottomRight: Radius.circular(isMe ? 4 : 18),
                              ),
                              border: Border.all(
                                color: isMe
                                    ? const Color(0xFF00F5D4).withValues(alpha: 0.65)
                                    : const Color(0xFFB5179E).withValues(alpha: 0.45),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Align(alignment: Alignment.centerLeft, child: bodyWidget),
                                const SizedBox(height: 3),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(timeStr, style: const TextStyle(fontSize: 11, color: Colors.white54)),
                                    if (isMe) ...[
                                      const SizedBox(width: 4),
                                      Icon(
                                        isRead ? Icons.done_all : Icons.done,
                                        size: 15,
                                        color: isRead ? const Color(0xFF00F5D4) : Colors.white54,
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF131622),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: const Color(0xFF00F5D4).withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.card_giftcard, color: Color(0xFFB5179E), size: 23),
                          onPressed: _openPostcardPicker,
                        ),
                        Expanded(
                          child: TextField(
                            controller: _msgCtrl,
                            style: const TextStyle(color: Colors.white, fontSize: 15.5),
                            decoration: const InputDecoration(
                              hintText: 'Сообщение',
                              hintStyle: TextStyle(color: Colors.white38),
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.attach_file, color: Colors.white60, size: 22),
                          onPressed: _pickGalleryImage,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF00F5D4),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: const Color(0xFF00F5D4).withValues(alpha: 0.35), blurRadius: 12),
                    ],
                  ),
                  child: IconButton(
                    icon: Icon(hasText ? Icons.send : Icons.mic_none, color: Colors.black, size: 23),
                    onPressed: () {
                      if (hasText) {
                        tgService.sendTextMessage(widget.chatId, _msgCtrl.text);
                        _msgCtrl.clear();
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Голосовые сообщения скоро появятся')),
                        );
                      }
                    },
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

class FullScreenImageViewer extends StatelessWidget {
  final String imagePath;
  const FullScreenImageViewer({super.key, required this.imagePath});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Color(0xFF00F5D4)),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.8,
          maxScale: 4.0,
          child: Image.file(File(imagePath)),
        ),
      ),
    );
  }
}
