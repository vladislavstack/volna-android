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
import 'notification_service.dart';
import 'update_and_video.dart';
import 'theme_manager.dart';

final TelegramService tgService = TelegramService();

void main() {
  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();
    ErrorWidget.builder = (d) => Material(
          color: const Color(0xFF0A0B10),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text('Ошибка:\n${d.exception}', style: const TextStyle(color: Color(0xFF00F5D4), fontSize: 13)),
            ),
          ),
        );
    runApp(const VolnaApp());
  }, (e, _) => debugPrint('Zone: $e'));
}

class VolnaApp extends StatefulWidget {
  const VolnaApp({super.key});
  @override
  State<VolnaApp> createState() => _VolnaAppState();
}

class _VolnaAppState extends State<VolnaApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try { await VolnaThemeManager.instance.init(); } catch (_) {}
      try { await tgService.init(); } catch (_) {}
      try { await NotificationService.init(tgService); } catch (_) {}
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      tgService.syncNow();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      tgService.setOnlineStatus(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: VolnaThemeManager.instance,
      builder: (_, __) => MaterialApp(
        title: 'Volna',
        debugShowCheckedModeBanner: false,
        theme: VolnaThemeManager.instance.buildThemeData(),
        home: ListenableBuilder(
          listenable: tgService,
          builder: (_, __) => tgService.authState == 'ready'
              ? const MainNavigationScreen()
              : VolnaAuthFlow(tgService: tgService),
        ),
      ),
    );
  }
}

class WinterHeaderSnow extends StatefulWidget {
  const WinterHeaderSnow({super.key});
  @override
  State<WinterHeaderSnow> createState() => _WinterHeaderSnowState();
}

class _WinterHeaderSnowState extends State<WinterHeaderSnow> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  final List<Offset> _pts = [];
  final Random _rnd = Random();
  bool get _isWinter => [12, 1, 2].contains(DateTime.now().month);

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(seconds: 10))
      ..addListener(() {
        if (!_isWinter) return;
        for (int i = 0; i < _pts.length; i++) {
          final ny = _pts[i].dy + 0.5;
          _pts[i] = Offset(_pts[i].dx, ny > 70 ? -5 : ny);
        }
        setState(() {});
      });
    if (_isWinter) {
      for (int i = 0; i < 24; i++) {
        _pts.add(Offset(_rnd.nextDouble(), _rnd.nextDouble() * 70));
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
      : IgnorePointer(child: CustomPaint(painter: _SnowPainter(_pts), size: Size.infinite));
}

class _SnowPainter extends CustomPainter {
  final List<Offset> pts;
  _SnowPainter(this.pts);
  @override
  void paint(Canvas canvas, Size size) {
    final theme = VolnaThemeManager.instance.current;
    for (int i = 0; i < pts.length; i++) {
      canvas.drawCircle(
        Offset(pts[i].dx * size.width, pts[i].dy),
        1.8,
        Paint()..color = (i.isEven ? theme.primary : (theme.isDark ? Colors.white : theme.secondary)).withValues(alpha: 0.6),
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
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 450), (_) {
      if (mounted) setState(() => _dots = (_dots % 3) + 1);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([tgService, VolnaThemeManager.instance]),
      builder: (_, __) {
        final theme = VolnaThemeManager.instance.current;
        final st = tgService.connectionStatus;
        final d = '.' * _dots;
        final label = st == 'waiting_network'
            ? 'Ожидание сети$d'
            : st == 'connecting'
                ? 'Соединение$d'
                : st == 'updating'
                    ? 'Обновление$d'
                    : 'VOLNA';
        final col = st == 'waiting_network'
            ? Colors.orangeAccent
            : st == 'connecting'
                ? theme.secondary
                : theme.primary;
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
  void initState() {
    super.initState();
    tgService.setOnlineStatus(true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) VolnaUpdater.checkForUpdates(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: VolnaThemeManager.instance,
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        final pages = [
          const ChatsTab(),
          const ContactsTab(),
          const SettingsTab(),
          ProfileTab(onOpenSettings: () => setState(() => _idx = 2)),
        ];
        return Scaffold(
          appBar: AppBar(
            backgroundColor: theme.scaffoldBg,
            flexibleSpace: const WinterHeaderSnow(),
            title: const AnimatedConnectionTitle(),
            actions: [
              IconButton(
                icon: Icon(Icons.search, color: theme.isDark ? Colors.white : Colors.black87),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GlobalSearchScreen())),
              ),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert, color: theme.isDark ? Colors.white : Colors.black87),
                color: theme.surfaceBg,
                onSelected: (val) async {
                  if (val == 'contacts') setState(() => _idx = 1);
                  if (val == 'saved') {
                    final s = await tgService.openSavedMessages();
                    if (s != null && context.mounted) {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(chatId: s['id'] as int, chatTitle: 'Избранное')));
                    }
                  }
                  if (val == 'update' && context.mounted) {
                    VolnaUpdater.checkForUpdates(context, showNoUpdatesToast: true);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'contacts', child: Text('👤 Контакты')),
                  PopupMenuItem(value: 'saved', child: Text('🔖 Избранное')),
                  PopupMenuItem(value: 'update', child: Text('🔄 Проверить обновления')),
                ],
              ),
            ],
          ),
          body: pages[_idx],
          floatingActionButton: _idx == 0
              ? FloatingActionButton(
                  backgroundColor: theme.primary,
                  foregroundColor: theme.isDark ? Colors.black : Colors.white,
                  onPressed: () => setState(() => _idx = 1),
                  child: const Icon(Icons.edit),
                )
              : null,
          bottomNavigationBar: BottomNavigationBar(
            type: BottomNavigationBarType.fixed,
            backgroundColor: theme.surfaceBg,
            currentIndex: _idx,
            selectedItemColor: theme.primary,
            unselectedItemColor: theme.isDark ? Colors.white38 : Colors.black38,
            onTap: (i) => setState(() => _idx = i),
            items: const [
              BottomNavigationBarItem(icon: Icon(Icons.chat_bubble_outline), label: 'Чаты'),
              BottomNavigationBarItem(icon: Icon(Icons.contacts_outlined), label: 'Контакты'),
              BottomNavigationBarItem(icon: Icon(Icons.settings_outlined), label: 'Настройки'),
              BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: 'Профиль'),
            ],
          ),
        );
      },
    );
  }
}

class ChatsTab extends StatelessWidget {
  const ChatsTab({super.key});
  String _fmtTime(int? ts) {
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
    if (t == 'messageVideoNote' || t == 'messageVideo') return '⭕ Видеосообщение';
    if (t == 'messageSticker') return '${c?['sticker']?['emoji'] ?? '😊'} Стикер';
    if (t == 'messageAnimation') return '👾 GIF';
    return '📎 Вложение';
  }

  bool _isPeerOnline(Map<String, dynamic> chat) {
    final type = chat['type'] as Map<String, dynamic>?;
    if (type?['@type'] != 'chatTypePrivate') return false;
    final int uId = type?['user_id'] ?? 0;
    if (uId == (tgService.currentUser?['id'] ?? 0)) return false;
    return tgService.usersCache[uId]?['status']?['@type'] == 'userStatusOnline';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([tgService, VolnaThemeManager.instance]),
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        if (tgService.chats.isEmpty) return const Center(child: Text('Загрузка чатов...'));
        final filtered = tgService.getFilteredChats();

        return Column(
          children: [
            if (tgService.chatFolders.isNotEmpty)
              SizedBox(
                height: 46,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: const Text('Все'),
                        selected: tgService.selectedFolderId == 0,
                        selectedColor: theme.primary,
                        backgroundColor: theme.surfaceBg,
                        labelStyle: TextStyle(
                          color: tgService.selectedFolderId == 0
                              ? (theme.isDark ? Colors.black : Colors.white)
                              : (theme.isDark ? Colors.white : Colors.black87),
                          fontWeight: FontWeight.bold,
                        ),
                        onSelected: (_) => tgService.selectChatFolder(0),
                      ),
                    ),
                    ...tgService.chatFolders.map((folder) {
                      final int fId = folder['id'] ?? 0;
                      final String fTitle = folder['title']?.toString() ?? 'Папка';
                      final bool sel = tgService.selectedFolderId == fId;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(fTitle),
                          selected: sel,
                          selectedColor: theme.primary,
                          backgroundColor: theme.surfaceBg,
                          labelStyle: TextStyle(
                            color: sel
                                ? (theme.isDark ? Colors.black : Colors.white)
                                : (theme.isDark ? Colors.white : Colors.black87),
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (_) => tgService.selectChatFolder(fId),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            Expanded(
              child: RefreshIndicator(
                color: theme.primary,
                onRefresh: () async {
                  tgService.syncNow();
                  await Future.delayed(const Duration(milliseconds: 500));
                },
                child: filtered.isEmpty
                    ? ListView(
                        children: [
                          const SizedBox(height: 120),
                          Center(
                            child: Text(
                              'В этой папке пока нет чатов',
                              style: TextStyle(color: theme.isDark ? Colors.white54 : Colors.black45),
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => Divider(
                          color: theme.isDark ? Colors.white10 : Colors.black12,
                          height: 1,
                          indent: 78,
                        ),
                        itemBuilder: (context, i) {
                          final chat = filtered[i];
                          final int chatId = chat['id'] as int;
                          final String title = chat['title']?.toString() ?? 'Чат';
                          final lastMsg = chat['last_message'] as Map<String, dynamic>?;
                          final bool isOut = lastMsg?['is_outgoing'] == true;
                          final bool isRead = isOut &&
                              (lastMsg?['id'] ?? 0) <= (tgService.lastReadOutboxIds[chatId] ?? 0) &&
                              (lastMsg?['id'] ?? 0) > 0;
                          final int unread = chat['unread_count'] ?? 0;
                          final avatar = tgService.getFilePath(chat['photo']?['small'] as Map<String, dynamic>?);
                          final bool online = _isPeerOnline(chat);

                          return ListTile(
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ChatScreen(chatId: chatId, chatTitle: title, avatarPath: avatar),
                              ),
                            ),
                            leading: Stack(
                              alignment: Alignment.bottomRight,
                              children: [
                                CircleAvatar(
                                  radius: 26,
                                  backgroundColor: theme.secondary.withValues(alpha: 0.25),
                                  backgroundImage: avatar != null ? FileImage(File(avatar)) : null,
                                  child: avatar == null
                                      ? Text(
                                          title.isNotEmpty ? title[0].toUpperCase() : '?',
                                          style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 20),
                                        )
                                      : null,
                                ),
                                if (online)
                                  Container(
                                    width: 13,
                                    height: 13,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF22C55E),
                                      shape: BoxShape.circle,
                                      border: Border.all(color: theme.scaffoldBg, width: 2),
                                    ),
                                  ),
                              ],
                            ),
                            title: Row(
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
                                    color: isRead ? theme.primary : (theme.isDark ? Colors.white38 : Colors.black38),
                                  ),
                                const SizedBox(width: 4),
                                Text(
                                  _fmtTime(lastMsg?['date'] as int?),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: unread > 0 ? theme.primary : (theme.isDark ? Colors.white38 : Colors.black45),
                                  ),
                                ),
                              ],
                            ),
                            subtitle: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${isOut ? 'Вы: ' : ''}${_preview(lastMsg)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 14, color: theme.isDark ? Colors.white60 : Colors.black54),
                                ),
                              ),
                              if (unread > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(color: theme.primary, borderRadius: BorderRadius.circular(12)),
                                  child: Text(
                                    '$unread',
                                    style: TextStyle(
                                      color: theme.isDark ? Colors.black : Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ]);
      },
    );
  }
}

class ContactsTab extends StatelessWidget {
  const ContactsTab({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([tgService, VolnaThemeManager.instance]),
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        final ids = tgService.contactUserIds;
        if (ids.isEmpty) {
          return Center(
            child: Text('Список контактов пуст', style: TextStyle(color: theme.isDark ? Colors.white54 : Colors.black45)),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: ids.length,
          itemBuilder: (context, i) {
            final u = tgService.usersCache[ids[i]];
            final name = '${u?['first_name'] ?? 'Пользователь'} ${u?['last_name'] ?? ''}'.trim();
            final avatar = tgService.getFilePath(u?['profile_photo']?['small'] as Map<String, dynamic>?);
            return Card(
              color: theme.surfaceBg,
              child: ListTile(
                onTap: () async {
                  final c = await tgService.createPrivateChat(ids[i]);
                  if (context.mounted) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => ChatScreen(chatId: c['id'] as int, chatTitle: c['title'] as String, avatarPath: avatar)),
                    );
                  }
                },
                leading: CircleAvatar(
                  backgroundColor: theme.secondary.withValues(alpha: 0.25),
                  backgroundImage: avatar != null ? FileImage(File(avatar)) : null,
                  child: avatar == null ? Text(name.isNotEmpty ? name[0].toUpperCase() : '?') : null,
                ),
                title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                  '+${u?['phone_number'] ?? ''}',
                  style: TextStyle(color: theme.isDark ? Colors.white54 : Colors.black54, fontSize: 12),
                ),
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
  bool _isRecordingVideoCircle = false;
  bool _isSearching = false;
  bool _showMediaPanel = false;
  bool _isRecordingVoice = false;
  bool _isVoiceLocked = false;
  int _recordTenths = 0;
  Timer? _recordTimer;
  Offset? _dragStartPos;
  String? _modeHintText;
  Timer? _hintTimer;
  int _wallpaperIdx = 0;
  Map<String, dynamic>? _replyingMessage;
  Map<String, dynamic>? _editingMessage;

  static const _months = ['', 'января', 'февраля', 'марта', 'апреля', 'мая', 'июня', 'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря'];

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
    _hintTimer?.cancel();
    _audioRecorder.dispose();
    tgService.closeChat();
    _msgCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _showModeHint(String text) {
    _hintTimer?.cancel();
    setState(() => _modeHintText = text);
    _hintTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _modeHintText = null);
    });
  }

  String _fmtTime(int? ts) => ts == null ? '' : '${DateTime.fromMillisecondsSinceEpoch(ts * 1000).hour.toString().padLeft(2, '0')}:${DateTime.fromMillisecondsSinceEpoch(ts * 1000).minute.toString().padLeft(2, '0')}';
  String _fmtDate(int? ts) => ts == null ? '' : '${DateTime.fromMillisecondsSinceEpoch(ts * 1000).day} ${_months[DateTime.fromMillisecondsSinceEpoch(ts * 1000).month]}';
  bool _sameDay(int? a, int? b) {
    if (a == null || b == null) return true;
    final d1 = DateTime.fromMillisecondsSinceEpoch(a * 1000), d2 = DateTime.fromMillisecondsSinceEpoch(b * 1000);
    return d1.year == d2.year && d1.month == d2.month && d1.day == d2.day;
  }

  String _msgText(Map<String, dynamic> m) => m['content']?['@type'] == 'messageText' ? (m['content']?['text']?['text']?.toString() ?? '') : '[Медиафайл]';

  Future<void> _pickGallery() async {
    final img = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (img != null) {
      setState(() => _sendingMedia = true);
      tgService.sendPhotoMessage(widget.chatId, img.path, '');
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
        _isVoiceLocked = false;
        _recordTenths = 0;
        _modeHintText = null;
      });
      _recordTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (mounted) setState(() => _recordTenths++);
      });
    }
  }

  Future<void> _stopAndSendVoiceRecord() async {
    _recordTimer?.cancel();
    final path = await _audioRecorder.stop();
    final sec = (_recordTenths / 10).ceil();
    setState(() {
      _isRecordingVoice = false;
      _isVoiceLocked = false;
    });
    if (path != null && sec > 0) tgService.sendVoiceMessage(widget.chatId, path, sec);
  }

  Future<void> _cancelVoiceRecord() async {
    _recordTimer?.cancel();
    try { await _audioRecorder.stop(); } catch (_) {}
    setState(() {
      _isRecordingVoice = false;
      _isVoiceLocked = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = VolnaThemeManager.instance.current;
    final hasText = _msgCtrl.text.trim().isNotEmpty;
    final q = _searchCtrl.text.trim().toLowerCase();
    final vSecs = (_recordTenths ~/ 10).toString().padLeft(2, '0');
    final vMs = (_recordTenths % 10).toString();
    final bgColors = [
      [theme.scaffoldBg, theme.scaffoldBg],
      [theme.scaffoldBg, theme.surfaceBg],
      [theme.scaffoldBg, theme.primary.withValues(alpha: theme.isDark ? 0.14 : 0.18)],
    ];

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: bgColors[_wallpaperIdx % bgColors.length], begin: Alignment.topCenter, end: Alignment.bottomCenter),
        ),
        child: SafeArea(
          child: Stack(children: [
            Column(children: [
              if (_isSearching)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(color: theme.surfaceBg, borderRadius: BorderRadius.circular(28), border: Border.all(color: theme.primary)),
                    child: Row(children: [
                      Icon(Icons.search, color: theme.primary),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: _searchCtrl, autofocus: true, decoration: const InputDecoration(hintText: 'Поиск...', border: InputBorder.none))),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() {
                          _isSearching = false;
                          _searchCtrl.clear();
                        }),
                      ),
                    ]),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                  child: Row(children: [
                    Container(
                      decoration: BoxDecoration(color: theme.surfaceBg, shape: BoxShape.circle, border: Border.all(color: theme.primary.withValues(alpha: 0.35))),
                      child: IconButton(icon: Icon(Icons.arrow_back, color: theme.isDark ? Colors.white : Colors.black87), onPressed: () => Navigator.pop(context)),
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
                            final chatObj = tgService.chats
                                .cast<Map<String, dynamic>?>()
                                .firstWhere((c) => c?['id'] == widget.chatId, orElse: () => null);
                            final sub = tgService.getChatSubtitle(chatObj);
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: theme.surfaceBg,
                                borderRadius: BorderRadius.circular(28),
                                border: Border.all(color: theme.primary.withValues(alpha: 0.35)),
                              ),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 19,
                                    backgroundColor: theme.secondary.withValues(alpha: 0.25),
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
                                              color: sub == 'в сети'
                                                  ? theme.primary
                                                  : (theme.isDark ? Colors.white54 : Colors.black54),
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
                        color: theme.surfaceBg,
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: theme.secondary.withValues(alpha: 0.45)),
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
            ListenableBuilder(
              listenable: tgService,
              builder: (_, __) {
                final pinned = tgService.pinnedMessages[widget.chatId];
                if (pinned == null) return const SizedBox.shrink();
                return Container(
                  margin: const EdgeInsets.fromLTRB(12, 2, 12, 4),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: theme.surfaceBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: theme.primary.withValues(alpha: 0.45)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.push_pin, color: theme.primary, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Закреплённое сообщение',
                              style: TextStyle(color: theme.primary, fontSize: 11.5, fontWeight: FontWeight.bold),
                            ),
                            Text(_msgText(pinned), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close, size: 18, color: theme.isDark ? Colors.white54 : Colors.black54),
                        onPressed: () => tgService.unpinMessage(widget.chatId, pinned['id'] as int),
                      ),
                    ],
                  ),
                );
              },
            ),
            if (_sendingMedia) LinearProgressIndicator(color: theme.primary),
            Expanded(
              child: ListenableBuilder(
                listenable: tgService,
                builder: (context, _) {
                  final all = tgService.activeChatMessages;
                  final msgs = q.isEmpty ? all : all.where((m) => _msgText(m).toLowerCase().contains(q)).toList();
                  if (all.isEmpty) return Center(child: CircularProgressIndicator(color: theme.primary));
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
                      final bool isCircle = cType == 'messageVideoNote' || cType == 'messageVideo';

                      Widget body;
                      if (cType == 'messagePhoto') {
                        final sizes = content?['photo']?['sizes'] as List? ?? const [];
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
                                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FullScreenImageViewer(imagePath: path))),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.file(File(path), width: 230, fit: BoxFit.cover),
                                ),
                              )
                            else
                              const Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()),
                            if (cap.isNotEmpty) ...[const SizedBox(height: 6), Text(cap)],
                          ]);
                        } else if (cType == 'messageVoiceNote') {
                          final path = tgService.getFilePath(content?['voice_note']?['voice'] as Map<String, dynamic>?);
                          body = VoiceMessagePlayer(localPath: path, duration: content?['voice_note']?['duration'] as int? ?? 1);
                        } else if (isCircle) {
                          final vObj = (cType == 'messageVideoNote') ? (content?['video_note']) : (content?['video']);
                          final vFile = vObj?['video'] as Map<String, dynamic>?;
                          final path = tgService.getFilePath(vFile);
                          final dur = vObj?['duration'] as int? ?? 1;
                          body = VideoCirclePlayer(localPath: path, duration: dur);
                        } else if (cType == 'messageSticker') {
                          final path = tgService.getFilePath(content?['sticker']?['sticker'] as Map<String, dynamic>?);
                          body = path != null
                              ? Image.file(File(path), width: 140, height: 140)
                              : Text(content?['sticker']?['emoji']?.toString() ?? '😊', style: const TextStyle(fontSize: 64));
                        } else {
                          body = Text(content?['text']?['text']?.toString() ?? '[Вложение]', style: const TextStyle(fontSize: 15));
                        }

                        return Column(
                          children: [
                            if (showDate)
                              Container(
                                margin: const EdgeInsets.symmetric(vertical: 10),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                                decoration: BoxDecoration(color: theme.surfaceBg, borderRadius: BorderRadius.circular(16)),
                                child: Text(_fmtDate(date), style: TextStyle(fontSize: 12.5, color: theme.isDark ? Colors.white70 : Colors.black54)),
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
                                  padding: isCircle ? const EdgeInsets.all(6) : const EdgeInsets.fromLTRB(13, 8, 11, 6),
                                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78, minWidth: 68),
                                  decoration: isCircle
                                      ? null
                                      : BoxDecoration(
                                          gradient: LinearGradient(colors: isMe ? theme.myBubbleGradient : theme.peerBubbleGradient),
                                          borderRadius: BorderRadius.only(
                                            topLeft: const Radius.circular(18),
                                            topRight: const Radius.circular(18),
                                            bottomLeft: Radius.circular(isMe ? 18 : 5),
                                            bottomRight: Radius.circular(isMe ? 5 : 18),
                                          ),
                                          border: Border.all(
                                            color: isMe
                                                ? theme.primary.withValues(alpha: 0.55)
                                                : theme.secondary.withValues(alpha: 0.45),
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
                                                    color: ch
                                                        ? theme.primary.withValues(alpha: 0.25)
                                                        : (theme.isDark ? Colors.white10 : Colors.black12),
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
                                              Text(
                                                'изм. ',
                                                style: TextStyle(fontSize: 10.5, color: theme.isDark ? Colors.white38 : Colors.black38),
                                              ),
                                            Text(
                                              _fmtTime(date),
                                              style: TextStyle(fontSize: 10.5, color: theme.isDark ? Colors.white54 : Colors.black54),
                                            ),
                                            if (isMe) ...[
                                              const SizedBox(width: 4),
                                              Icon(
                                                m['is_offline_pending'] == true
                                                    ? Icons.access_time
                                                    : (isRead ? Icons.done_all : Icons.done),
                                                size: 14,
                                                color: m['is_offline_pending'] == true
                                                    ? Colors.orangeAccent
                                                    : (isRead ? theme.primary : (theme.isDark ? Colors.white54 : Colors.black45)),
                                              ),
                                            ],
                                          ],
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
              if (_modeHintText != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(24, 0, 14, 6),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: theme.surfaceBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: theme.primary.withValues(alpha: 0.5)),
                    ),
                    child: Text(_modeHintText!, style: const TextStyle(fontSize: 12.5)),
                  ),
                  ),
                ),
              if (_isRecordingVoice && !_isVoiceLocked)
                Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    margin: const EdgeInsets.only(right: 16, bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: theme.surfaceBg,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: theme.primary),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.lock_open, color: theme.primary, size: 20),
                        const SizedBox(height: 4),
                        Icon(Icons.keyboard_arrow_up, color: theme.isDark ? Colors.white54 : Colors.black54, size: 16),
                      ],
                    ),
                  ),
                ),
              if (_replyingMessage != null || _editingMessage != null)
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 14),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: theme.surfaceBg,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                    border: Border.all(color: theme.primary.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      Icon(_editingMessage != null ? Icons.edit : Icons.reply, color: theme.primary, size: 18),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_msgText((_editingMessage ?? _replyingMessage)!), maxLines: 1, overflow: TextOverflow.ellipsis)),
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
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: theme.surfaceBg,
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(color: theme.primary.withValues(alpha: 0.35)),
                        ),
                        child: _isRecordingVoice
                            ? Padding(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                child: Row(
                                  children: [
                                    const Icon(Icons.fiber_manual_record, color: Colors.redAccent, size: 16),
                                    const SizedBox(width: 6),
                                    Text('0:$vSecs,$vMs', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                    const Spacer(),
                                    if (_isVoiceLocked)
                                      GestureDetector(
                                        onTap: _cancelVoiceRecord,
                                        child: Text('Отмена', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 15)),
                                      )
                                    else
                                      Text('< Влево — отмена', style: TextStyle(color: theme.isDark ? Colors.white54 : Colors.black54, fontSize: 13.5)),
                                    const Spacer(),
                                  ],
                                ),
                              )
                            : Row(
                                children: [
                                  IconButton(
                                    icon: Icon(
                                      _showMediaPanel ? Icons.keyboard : Icons.emoji_emotions_outlined,
                                      color: theme.primary,
                                      size: 23,
                                    ),
                                    onPressed: () => setState(() => _showMediaPanel = !_showMediaPanel),
                                  ),
                                  Expanded(
                                    child: TextField(
                                      controller: _msgCtrl,
                                      onTap: () => setState(() => _showMediaPanel = false),
                                      decoration: InputDecoration(
                                        hintText: 'Сообщение',
                                        hintStyle: TextStyle(color: theme.isDark ? Colors.white38 : Colors.black38),
                                        border: InputBorder.none,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: Icon(Icons.attach_file, color: theme.isDark ? Colors.white60 : Colors.black54, size: 22),
                                    onPressed: () => ChatFloatingMenus.showAttachmentSheet(context: context, onPickGallery: _pickGallery),
                                  ),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onLongPressStart: (details) {
                        if (hasText) return;
                        _dragStartPos = details.globalPosition;
                        if (_videoNoteMode) {
                          setState(() {
                            _isRecordingVideoCircle = true;
                            _modeHintText = null;
                          });
                        } else {
                          _startVoiceRecord();
                        }
                      },
                      onLongPressMoveUpdate: (details) {
                        if (!_isRecordingVoice || _isVoiceLocked || _dragStartPos == null) return;
                        final dx = details.globalPosition.dx - _dragStartPos!.dx;
                        final dy = details.globalPosition.dy - _dragStartPos!.dy;
                        if (dx < -85) {
                          _cancelVoiceRecord();
                        } else if (dy < -65) {
                          setState(() => _isVoiceLocked = true);
                        }
                      },
                      onLongPressEnd: (_) {
                        if (_isRecordingVoice && !_isVoiceLocked) _stopAndSendVoiceRecord();
                      },
                      child: Container(
                        decoration: BoxDecoration(color: theme.primary, shape: BoxShape.circle),
                        child: IconButton(
                          icon: Icon(
                            _isVoiceLocked
                                ? Icons.send
                                : (_editingMessage != null
                                    ? Icons.check
                                    : (hasText ? Icons.send : (_videoNoteMode ? Icons.videocam_outlined : Icons.mic_none))),
                            color: theme.isDark ? Colors.black : Colors.white,
                          ),
                          onPressed: () {
                            if (_isVoiceLocked) {
                              _stopAndSendVoiceRecord();
                              return;
                            }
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
                              setState(() => _videoNoteMode = !_videoNoteMode);
                              _showModeHint(_videoNoteMode
                                  ? 'Удерживайте для записи видео. Нажмите для переключения на голосовой режим.'
                                  : 'Удерживайте для записи звука. Нажмите для переключения на видео.');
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
            ]),
            if (_isRecordingVideoCircle)
              LiveVideoCircleRecorder(
                onCancel: () => setState(() => _isRecordingVideoCircle = false),
                onFinished: (videoPath, durationSec) {
                  setState(() => _isRecordingVideoCircle = false);
                  tgService.sendVideoNoteMessage(widget.chatId, videoPath, durationSec);
                },
              ),
          ]),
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
