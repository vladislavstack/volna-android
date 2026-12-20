import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'telegram_service.dart';
import 'auth_flow.dart';
import 'postcard_generator.dart';
import 'message_actions_overlay.dart';
import 'chat_menus.dart';
import 'main_screens.dart';
import 'media_panels.dart';

final TelegramService tgService = TelegramService();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (d) => debugPrint('Volna error: ${d.exception}');
  try {
    await tgService.init();
  } catch (e) {
    debugPrint('TDLib init error: $e');
  }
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
        builder: (_, __) => tgService.authState == 'ready'
            ? const MainNavigationScreen()
            : VolnaAuthFlow(tgService: tgService),
      ),
    );
  }
}

class _Snowflake {
  double x, y, radius, speed, drift;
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
  late AnimationController _ctrl;
  final List<_Snowflake> _flakes = [];
  final Random _rnd = Random();
  bool get _isWinter => DateTime.now().month == 12 || DateTime.now().month == 1 || DateTime.now().month == 2;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(seconds: 10))
      ..addListener(() {
        if (!_isWinter) return;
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
    if (_isWinter) {
      for (int i = 0; i < 26; i++) {
        _flakes.add(_Snowflake(
          x: _rnd.nextDouble(),
          y: _rnd.nextDouble() * 70,
          radius: 1.2 + _rnd.nextDouble() * 2.0,
          speed: 0.35 + _rnd.nextDouble() * 0.55,
          drift: 0.0015 + _rnd.nextDouble() * 0.002,
          isNeon: _rnd.nextBool(),
        ));
      }
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !_isWinter
      ? const SizedBox.shrink()
      : IgnorePointer(child: CustomPaint(painter: _SnowPainter(_flakes), size: Size.infinite));
}

class _SnowPainter extends CustomPainter {
  final List<_Snowflake> flakes;
  _SnowPainter(this.flakes);
  @override
  void paint(Canvas canvas, Size size) {
    for (final f in flakes) {
      canvas.drawCircle(
        Offset(f.x * size.width, f.y),
        f.radius,
        Paint()
          ..color = f.isNeon
              ? const Color(0xFF00F5D4).withValues(alpha: 0.55)
              : Colors.white.withValues(alpha: 0.65),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter old) => true;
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
      if (mounted) setState(() => _dots = (_dots % 3) + 1);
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
      builder: (_, __) {
        final st = tgService.connectionStatus;
        final d = '.' * _dots;
        String label = 'VOLNA';
        Color col = const Color(0xFF00F5D4);
        if (st == 'waiting_network') {
          label = 'Ожидание сети$d';
          col = Colors.orangeAccent;
        } else if (st == 'connecting') {
          label = 'Соединение$d';
          col = const Color(0xFFB5179E);
        } else if (st == 'updating') {
          label = 'Обновление$d';
        }
        return Text(
          label,
          style: TextStyle(
            color: col,
            fontWeight: FontWeight.bold,
            fontSize: st == 'ready' ? 20 : 17,
            letterSpacing: st == 'ready' ? 2.0 : 0.5,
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
    final pages = [
      const ChatsTab(),
      const ContactsTab(),
      const SettingsTab(),
      ProfileTab(onOpenSettings: () => setState(() => _idx = 2)),
    ];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0B10),
        flexibleSpace: const WinterHeaderSnow(),
        title: const AnimatedConnectionTitle(),
        actions: [
          IconButton(
            icon: const Icon(Icons.search, color: Colors.white),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GlobalSearchScreen())),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            color: const Color(0xFF131622),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: const Color(0xFF00F5D4).withValues(alpha: 0.4)),
            ),
            onSelected: (val) async {
              if (val == 'contacts') setState(() => _idx = 1);
              if (val == 'saved') {
                final saved = await tgService.openSavedMessages();
                if (saved != null && context.mounted) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ChatScreen(chatId: saved['id'] as int, chatTitle: 'Избранное')),
                  );
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'contacts', child: Text('👤 Контакты')),
              PopupMenuItem(value: 'saved', child: Text('🔖 Избранное')),
            ],
          ),
        ],
      ),
      body: pages[_idx],
      floatingActionButton: _idx == 0
          ? FloatingActionButton(
              backgroundColor: const Color(0xFF00F5D4),
              foregroundColor: Colors.black,
              onPressed: () => setState(() => _idx = 1),
              child: const Icon(Icons.edit),
            )
          : null,
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        backgroundColor: const Color(0xFF131622),
        currentIndex: _idx,
        selectedItemColor: const Color(0xFF00F5D4),
        unselectedItemColor: Colors.white38,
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
  String _fmtTime(int? ts) {
    if (ts == null || ts == 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
    final now = DateTime.now();
    return (dt.year == now.year && dt.month == now.month && dt.day == now.day)
        ? '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}'
        : '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}';
  }

  String _preview(Map<String, dynamic>? msg) {
    if (msg == null) return 'Нет сообщений';
    final c = msg['content'] as Map<String, dynamic>?;
    final t = c?['@type']?.toString() ?? '';
    if (t == 'messageText') return c?['text']?['text']?.toString() ?? '';
    if (t == 'messagePhoto') return '🖼 ${c?['caption']?['text'] ?? 'Фото / Открытка'}';
    if (t == 'messageVoiceNote') return '🎤 Голосовое сообщение';
    if (t == 'messageVideoNote') return '⭕ Видеосообщение';
    if (t == 'messageSticker') return '${c?['sticker']?['emoji'] ?? '😊'} Стикер';
    if (t == 'messageAnimation') return '👾 GIF';
    return '📎 Вложение';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tgService,
      builder: (context, _) {
        if (tgService.chats.isEmpty) return const Center(child: Text('Загрузка чатов...'));
        return ListView.separated(
          itemCount: tgService.chats.length,
          separatorBuilder: (_, __) => const Divider(color: Colors.white10, height: 1, indent: 78),
          itemBuilder: (context, i) {
            final chat = tgService.chats[i];
            final int chatId = chat['id'] as int;
            final String title = chat['title']?.toString() ?? 'Чат';
            final lastMsg = chat['last_message'] as Map<String, dynamic>?;
            final bool isOut = lastMsg?['is_outgoing'] == true;
            final bool isRead = isOut &&
                (lastMsg?['id'] ?? 0) <= (tgService.lastReadOutboxIds[chatId] ?? 0) &&
                (lastMsg?['id'] ?? 0) > 0;
            final int unread = chat['unread_count'] ?? 0;
            final avatar = tgService.getFilePath(chat['photo']?['small'] as Map<String, dynamic>?);

            return InkWell(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ChatScreen(chatId: chatId, chatTitle: title, avatarPath: avatar)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 27,
                      backgroundColor: const Color(0xFFB5179E).withValues(alpha: 0.25),
                      backgroundImage: avatar != null ? FileImage(File(avatar)) : null,
                      child: avatar == null
                          ? Text(
                              title.isNotEmpty ? title[0].toUpperCase() : '?',
                              style: const TextStyle(color: Color(0xFF00F5D4), fontWeight: FontWeight.bold, fontSize: 20),
                            )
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
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                ),
                              ),
                              if (isOut)
                                Icon(
                                  isRead ? Icons.done_all : Icons.done,
                                  size: 16,
                                  color: isRead ? const Color(0xFF00F5D4) : Colors.white38,
                                ),
                              const SizedBox(width: 4),
                              Text(
                                _fmtTime(lastMsg?['date'] as int?),
                                style: TextStyle(fontSize: 12, color: unread > 0 ? const Color(0xFF00F5D4) : Colors.white38),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${isOut ? 'Вы: ' : ''}${_preview(lastMsg)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 14, color: Colors.white60),
                                ),
                              ),
                              if (unread > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(color: const Color(0xFF00F5D4), borderRadius: BorderRadius.circular(12)),
                                  child: Text(
                                    '$unread',
                                    style: const TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                ),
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
          return const Center(child: Text('Список контактов пуст', style: TextStyle(color: Colors.white54)));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: ids.length,
          itemBuilder: (context, i) {
            final u = tgService.usersCache[ids[i]];
            final name = '${u?['first_name'] ?? 'Пользователь'} ${u?['last_name'] ?? ''}'.trim();
            final avatar = tgService.getFilePath(u?['profile_photo']?['small'] as Map<String, dynamic>?);
            return Card(
              color: const Color(0xFF131622),
              child: ListTile(
                onTap: () async {
                  final c = await tgService.createPrivateChat(ids[i]);
                  if (context.mounted) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ChatScreen(chatId: c['id'] as int, chatTitle: c['title'] as String, avatarPath: avatar),
                      ),
                    );
                  }
                },
                leading: CircleAvatar(
                  backgroundImage: avatar != null ? FileImage(File(avatar)) : null,
                  child: avatar == null ? Text(name.isNotEmpty ? name[0].toUpperCase() : '?') : null,
                ),
                title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('+${u?['phone_number'] ?? ''}', style: const TextStyle(color: Colors.white54, fontSize: 12)),
              ),
            );
          },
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
  final _searchCtrl = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  final AudioRecorder _audioRecorder = AudioRecorder();

  bool _sendingMedia = false;
  bool _videoNoteMode = false;
  bool _isSearching = false;
  bool _showMediaPanel = false;
  bool _isRecordingVoice = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  int _wallpaperIdx = 0;
  Map<String, dynamic>? _replyingMessage;
  Map<String, dynamic>? _editingMessage;

  static const _walls = [
    [Color(0xFF0A0B10), Color(0xFF0A0B10)],
    [Color(0xFF0A0B10), Color(0xFF141028)],
    [Color(0xFF081418), Color(0xFF0D0F1A)],
  ];
  static const _months = [
    '',
    'января',
    'февраля',
    'марта',
    'апреля',
    'мая',
    'июня',
    'июля',
    'августа',
    'сентября',
    'октября',
    'ноября',
    'декабря',
  ];

  @override
  void initState() {
    super.initState();
    tgService.openChat(widget.chatId);
    _msgCtrl.addListener(() => setState(() {}));
    _searchCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _audioRecorder.dispose();
    tgService.closeChat();
    _msgCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  String _fmtTime(int? ts) => ts == null
      ? ''
      : '${DateTime.fromMillisecondsSinceEpoch(ts * 1000).hour.toString().padLeft(2, '0')}:${DateTime.fromMillisecondsSinceEpoch(ts * 1000).minute.toString().padLeft(2, '0')}';

  String _fmtDate(int? ts) => ts == null
      ? ''
      : '${DateTime.fromMillisecondsSinceEpoch(ts * 1000).day} ${_months[DateTime.fromMillisecondsSinceEpoch(ts * 1000).month]}';

  bool _sameDay(int? a, int? b) {
    if (a == null || b == null) return true;
    final d1 = DateTime.fromMillisecondsSinceEpoch(a * 1000), d2 = DateTime.fromMillisecondsSinceEpoch(b * 1000);
    return d1.year == d2.year && d1.month == d2.month && d1.day == d2.day;
  }

  String _msgText(Map<String, dynamic> m) =>
      m['content']?['@type'] == 'messageText' ? (m['content']?['text']?['text']?.toString() ?? '') : '[Медиафайл]';

  Future<void> _pickGallery() async {
    final img = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (img != null) {
      setState(() => _sendingMedia = true);
      tgService.sendPhotoMessage(widget.chatId, img.path, '');
      if (mounted) setState(() => _sendingMedia = false);
    }
  }

  Future<void> _recordVideoCircle() async {
    final video = await _picker.pickVideo(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.front,
      maxDuration: const Duration(seconds: 60),
    );
    if (video != null) {
      setState(() => _sendingMedia = true);
      tgService.sendVideoNoteMessage(widget.chatId, video.path, 5);
      if (mounted) setState(() => _sendingMedia = false);
    }
  }

  Future<void> _startVoiceRecord() async {
    if (await _audioRecorder.hasPermission()) {
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/volna_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _audioRecorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
      setState(() {
        _isRecordingVoice = true;
        _recordSeconds = 0;
      });
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _recordSeconds++);
      });
    }
  }

  Future<void> _stopVoiceRecord() async {
    _recordTimer?.cancel();
    final path = await _audioRecorder.stop();
    final sec = _recordSeconds;
    setState(() => _isRecordingVoice = false);
    if (path != null && sec > 0) {
      tgService.sendVoiceMessage(widget.chatId, path, sec);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasText = _msgCtrl.text.trim().isNotEmpty;
    final q = _searchCtrl.text.trim().toLowerCase();

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: _walls[_wallpaperIdx % _walls.length],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              if (_isSearching)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF131622),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: const Color(0xFF00F5D4)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.search, color: Color(0xFF00F5D4)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            autofocus: true,
                            decoration: const InputDecoration(hintText: 'Поиск...', border: InputBorder.none),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() {
                            _isSearching = false;
                            _searchCtrl.clear();
                          }),
                        ),
                      ],
                    ),
                  ),
                )
              else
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
                          icon: const Icon(Icons.arrow_back, color: Colors.white),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PeerProfileScreen(
                                tgService: tgService,
                                chatId: widget.chatId,
                                chatTitle: widget.chatTitle,
                                avatarPath: widget.avatarPath,
                              ),
                            ),
                          ),
                          child: ListenableBuilder(
                            listenable: tgService,
                            builder: (_, __) {
                              final chatObj = tgService.chats.cast<Map<String, dynamic>?>().firstWhere(
                                    (c) => c?['id'] == widget.chatId,
                                    orElse: () => null,
                                  );
                              final sub = tgService.getChatSubtitle(chatObj);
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
                                      backgroundImage: widget.avatarPath != null ? FileImage(File(widget.avatarPath!)) : null,
                                      child: widget.avatarPath == null
                                          ? Text(widget.chatTitle.isNotEmpty ? widget.chatTitle[0].toUpperCase() : '?')
                                          : null,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            widget.chatTitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
                                          ),
                                          if (sub.isNotEmpty)
                                            Text(
                                              sub,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: sub == 'в сети' ? const Color(0xFF00F5D4) : Colors.white54,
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
                      ),
                      const SizedBox(width: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF131622),
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(color: const Color(0xFFB5179E).withValues(alpha: 0.45)),
                        ),
                        child: Row(
                          children: [
                            IconButton(icon: const Icon(Icons.call_outlined, size: 20), onPressed: () {}),
                            IconButton(
                              icon: const Icon(Icons.more_vert, size: 20),
                              onPressed: () => ChatFloatingMenus.showChatOptionsMenu(
                                context: context,
                                tgService: tgService,
                                chatId: widget.chatId,
                                chatTitle: widget.chatTitle,
                                onSearchTap: () => setState(() => _isSearching = true),
                                onWallpaperTap: () => setState(() => _wallpaperIdx++),
                              ),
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
                    final all = tgService.activeChatMessages;
                    final msgs = q.isEmpty ? all : all.where((m) => _msgText(m).toLowerCase().contains(q)).toList();
                    if (all.isEmpty) return const Center(child: CircularProgressIndicator(color: Color(0xFF00F5D4)));
                    final lastRead = tgService.lastReadOutboxIds[widget.chatId] ?? 0;

                    return ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      itemCount: msgs.length,
                      itemBuilder: (context, i) {
                        final m = msgs[i];
                        final int msgId = m['id'] ?? 0;
                        final bool isMe = m['is_outgoing'] == true;
                        final bool isRead = isMe && msgId <= lastRead && msgId > 0;
                        final int? date = m['date'] as int?;
                        final int? prevDate = (i + 1 < msgs.length) ? (msgs[i + 1]['date'] as int?) : null;
                        final bool showDate = (i == msgs.length - 1) || !_sameDay(date, prevDate);
                        final content = m['content'] as Map<String, dynamic>?;
                        final cType = content?['@type']?.toString() ?? '';
                        final reactions = tgService.getReactionsForMessage(m);

                        Widget body;
                        if (cType == 'messagePhoto') {
                          final sizes = content?['photo']?['sizes'] as List<dynamic>? ?? [];
                          final path = sizes.isNotEmpty
                              ? tgService.getFilePath((sizes.last as Map<String, dynamic>)['photo'] as Map<String, dynamic>?)
                              : null;
                          final cap = content?['caption']?['text']?.toString() ?? '';
                          body = Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (path != null)
                                GestureDetector(
                                  onTap: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(builder: (_) => FullScreenImageViewer(imagePath: path)),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Image.file(File(path), width: 230, fit: BoxFit.cover),
                                  ),
                                )
                              else
                                const Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()),
                              if (cap.isNotEmpty) ...[const SizedBox(height: 6), Text(cap)],
                            ],
                          );
                        } else if (cType == 'messageVoiceNote') {
                          final voiceFile = content?['voice_note']?['voice'] as Map<String, dynamic>?;
                          final path = tgService.getFilePath(voiceFile);
                          final dur = content?['voice_note']?['duration'] as int? ?? 1;
                          body = VoiceMessagePlayer(localPath: path, duration: dur);
                        } else if (cType == 'messageVideoNote') {
                          body = const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.play_circle_fill, color: Color(0xFF00F5D4), size: 36),
                              SizedBox(width: 8),
                              Text('Видеосообщение', style: TextStyle(fontWeight: FontWeight.w500)),
                            ],
                          );
                        } else if (cType == 'messageSticker') {
                          final stFile = content?['sticker']?['sticker'] as Map<String, dynamic>?;
                          final path = tgService.getFilePath(stFile);
                          final em = content?['sticker']?['emoji']?.toString() ?? '😊';
                          body = path != null
                              ? Image.file(File(path), width: 140, height: 140)
                              : Text(em, style: const TextStyle(fontSize: 64));
                        } else {
                          body = Text(content?['text']?['text']?.toString() ?? '[Вложение]', style: const TextStyle(fontSize: 15));
                        }

                        return Column(
                          children: [
                            if (showDate)
                              Container(
                                margin: const EdgeInsets.symmetric(vertical: 10),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                                decoration: BoxDecoration(color: const Color(0xFF131622), borderRadius: BorderRadius.circular(16)),
                                child: Text(_fmtDate(date), style: const TextStyle(fontSize: 12.5, color: Colors.white70)),
                              ),
                            Align(
                              alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                              child: GestureDetector(
                                onTap: () => MessageActionsOverlay.show(
                                  context: context,
                                  tgService: tgService,
                                  chatId: widget.chatId,
                                  chatTitle: widget.chatTitle,
                                  message: m,
                                  isRead: isRead,
                                  onReply: () => setState(() {
                                    _editingMessage = null;
                                    _replyingMessage = m;
                                  }),
                                  onEdit: () => setState(() {
                                    _replyingMessage = null;
                                    _editingMessage = m;
                                    _msgCtrl.text = _msgText(m);
                                  }),
                                ),
                                child: Container(
                                  margin: const EdgeInsets.symmetric(vertical: 3),
                                  padding: const EdgeInsets.fromLTRB(13, 8, 11, 6),
                                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78, minWidth: 68),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: isMe
                                          ? [const Color(0xFF102A2E), const Color(0xFF161D2E)]
                                          : [const Color(0xFF161926), const Color(0xFF1D152B)],
                                    ),
                                    borderRadius: BorderRadius.only(
                                      topLeft: const Radius.circular(18),
                                      topRight: const Radius.circular(18),
                                      bottomLeft: Radius.circular(isMe ? 18 : 5),
                                      bottomRight: Radius.circular(isMe ? 5 : 18),
                                    ),
                                    border: Border.all(
                                      color: isMe
                                          ? const Color(0xFF00F5D4).withValues(alpha: 0.55)
                                          : const Color(0xFFB5179E).withValues(alpha: 0.45),
                                    ),
                                  ),
                                  child: IntrinsicWidth(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        body,
                                        if (reactions.isNotEmpty) ...[
                                          const SizedBox(height: 6),
                                          Wrap(
                                            spacing: 5,
                                            children: reactions.map((r) {
                                              final em = r['type']?['emoji']?.toString() ?? '❤️';
                                              final cnt = r['total_count'] ?? 1;
                                              final ch = r['is_chosen'] == true;
                                              return GestureDetector(
                                                onTap: () => tgService.toggleReaction(widget.chatId, msgId, em, ch),
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: ch ? const Color(0xFF00F5D4).withValues(alpha: 0.25) : Colors.white10,
                                                    borderRadius: BorderRadius.circular(12),
                                                  ),
                                                  child: Text('$em $cnt', style: const TextStyle(fontSize: 12.5)),
                                                ),
                                              );
                                            }).toList(),
                                          ),
                                        ],
                                        const SizedBox(height: 3),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          mainAxisAlignment: MainAxisAlignment.end,
                                          children: [
                                            if ((m['edit_date'] ?? 0) > 0)
                                              const Text('изм. ', style: TextStyle(fontSize: 10.5, color: Colors.white38)),
                                            Text(_fmtTime(date), style: const TextStyle(fontSize: 10.5, color: Colors.white54)),
                                            if (isMe) ...[
                                              const SizedBox(width: 4),
                                              Icon(
                                                isRead ? Icons.done_all : Icons.done,
                                                size: 14,
                                                color: isRead ? const Color(0xFF00F5D4) : Colors.white54,
                                              ),
                                        ],
                                      ),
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
                if (_replyingMessage != null || _editingMessage != null)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 14),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF131622),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                      border: Border.all(color: const Color(0xFF00F5D4).withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      children: [
                        Icon(_editingMessage != null ? Icons.edit : Icons.reply, color: const Color(0xFF00F5D4), size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _msgText((_editingMessage ?? _replyingMessage)!),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setState(() {
                            _replyingMessage = null;
                            _editingMessage = null;
                            _msgCtrl.clear();
                          }),
                        ),
                      ],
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
                          child: _isRecordingVoice
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.fiber_manual_record, color: Colors.redAccent, size: 18),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Запись голосового: ${_recordSeconds}с (отпустите для отправки)',
                                        style: const TextStyle(color: Color(0xFF00F5D4), fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                )
                              : Row(
                                  children: [
                                    IconButton(
                                      icon: Icon(
                                        _showMediaPanel ? Icons.keyboard : Icons.emoji_emotions_outlined,
                                        color: const Color(0xFF00F5D4),
                                        size: 23,
                                      ),
                                      onPressed: () => setState(() => _showMediaPanel = !_showMediaPanel),
                                    ),
                                    Expanded(
                                      child: TextField(
                                        controller: _msgCtrl,
                                        onTap: () => setState(() => _showMediaPanel = false),
                                        decoration: const InputDecoration(
                                          hintText: 'Сообщение',
                                          hintStyle: TextStyle(color: Colors.white38),
                                          border: InputBorder.none,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.attach_file, color: Colors.white60, size: 22),
                                      onPressed: () => ChatFloatingMenus.showAttachmentSheet(context: context, onPickGallery: _pickGallery),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onLongPressStart: (_) {
                          if (!hasText && !_videoNoteMode) _startVoiceRecord();
                        },
                        onLongPressEnd: (_) {
                          if (_isRecordingVoice) _stopVoiceRecord();
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: _isRecordingVoice ? Colors.redAccent : const Color(0xFF00F5D4),
                            shape: BoxShape.circle,
                          ),
                          child: IconButton(
                            icon: Icon(
                              _editingMessage != null
                                  ? Icons.check
                                  : (hasText ? Icons.send : (_videoNoteMode ? Icons.videocam_outlined : Icons.mic_none)),
                              color: Colors.black,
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
                              } else if (_videoNoteMode) {
                                _recordVideoCircle();
                              } else {
                                setState(() => _videoNoteMode = !_videoNoteMode);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Режим видеокружочка: нажмите на камеру для записи или удерживайте микрофон для голоса'),
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_showMediaPanel)
                  MediaPickerPanel(
                    tgService: tgService,
                    chatId: widget.chatId,
                    onEmojiSelected: (em) => _msgCtrl.text += em,
                    onPostcardSelected: (card) async {
                      setState(() {
                        _showMediaPanel = false;
                        _sendingMedia = true;
                      });
                      final path = await PostcardGenerator.renderToPng(card);
                      tgService.sendPhotoMessage(widget.chatId, path, '🎁 ${card.title}');
                      if (mounted) setState(() => _sendingMedia = false);
                    },
                  ),
              ],
            ),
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
      appBar: AppBar(backgroundColor: Colors.black, iconTheme: const IconThemeData(color: Color(0xFF00F5D4))),
      body: Center(child: InteractiveViewer(minScale: 0.8, maxScale: 4.0, child: Image.file(File(imagePath)))),
    );
  }
}
