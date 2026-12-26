import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:path_provider/path_provider.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:local_auth/local_auth.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/services.dart';
import 'telegram_service.dart';
import 'auth_flow.dart';
import 'main_screens.dart';
import 'chat_screen.dart';
import 'notification_service.dart';
import 'update_and_video.dart';
import 'theme_manager.dart';
import 'dev_guard.dart';

final TelegramService tgService = TelegramService();

// Управление скрытием нижнего бара при скролле списка чатов
final ValueNotifier<bool> hideNavNotifier = ValueNotifier<bool>(false);

/// Глобальный мини-плеер: голосовые и музыка.
/// Один общий AudioPlayer: играет в баннере поверх чат-листа и чата.
class GlobalPlayback extends ChangeNotifier {
  GlobalPlayback._();
  static final GlobalPlayback instance = GlobalPlayback._();

  AudioPlayer? _player;
  String? currentPath;
  int? chatId;
  int? messageId;
  String kind = '';
  String title = '';
  Duration position = Duration.zero;
  Duration total = Duration.zero;
  bool playing = false;
  double speed = 1.0;
  static const List<double> _speeds = [1.0, 1.5, 2.0, 0.5];
  DateTime _lastPosNotify = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> setSpeed(double rate) async {
    speed = rate;
    await _player?.setPlaybackRate(rate);
    notifyListeners();
  }

  Future<void> cycleSpeed() async {
    final int i = _speeds.indexOf(speed);
    await setSpeed(_speeds[(i + 1) % _speeds.length]);
  }

  Future<void> play(String path,
      {required int chatId,
      required int messageId,
      required String kind,
      required String title}) async {
    if (currentPath == path) {
      await toggle();
      return;
    }
    final player = AudioPlayer();
    currentPath = path;
    this.chatId = chatId;
    this.messageId = messageId;
    this.kind = kind;
    this.title = title;
    playing = true;
    position = Duration.zero;
    total = Duration.zero;
    notifyListeners();
    player.onPlayerStateChanged.listen((st) {
      playing = st == PlayerState.playing;
      notifyListeners();
    });
    player.onDurationChanged.listen((d) {
      total = d;
      notifyListeners();
    });
    player.onPositionChanged.listen((pos) {
      position = pos;
      // Не чаще ~4 раз в секунду: иначе спам rebuild-ов вешает интерфейс
      final DateTime now = DateTime.now();
      if (now.difference(_lastPosNotify).inMilliseconds >= 250) {
        _lastPosNotify = now;
        notifyListeners();
      }
    });
    player.onPlayerComplete.listen((_) {
      position = total;
      playing = false;
      notifyListeners();
    });
    _player = player;
    await player.setPlaybackRate(speed);
    await player.play(DeviceFileSource(path));
  }

  Future<void> toggle() async {
    final player = _player;
    if (player == null) return;
    if (playing) {
      await player.pause();
    } else {
      await player.resume();
    }
    playing = !playing;
    notifyListeners();
  }

  Future<void> stop() async {
    await _player?.stop();
    _player = null;
    currentPath = null;
    playing = false;
    position = Duration.zero;
    total = Duration.zero;
    notifyListeners();
  }
}

/// Понятное превью вложения: имя файла, а не «Вложение».
String messageFilePreview(Map<String, dynamic>? msg) {
  final c = msg?['content'] as Map<String, dynamic>?;
  final kind = c?['@type']?.toString() ?? '';
  if (kind == 'messageDocument') {
    final doc = c?['document'] as Map<String, dynamic>?;
    return doc?['file_name']?.toString() ??
        doc?['mime_type']?.toString() ??
        'Файл';
  }
  if (kind == 'messageAudio') {
    final aud = c?['audio'] as Map<String, dynamic>?;
    return aud?['title']?.toString() ??
        aud?['file_name']?.toString() ??
        'Аудиозапись';
  }
  if (kind == 'messageSticker') {
    final st = c?['sticker'] as Map<String, dynamic>?;
    return '${st?['emoji']?.toString() ?? '😊'} Стикер';
  }
  if (kind == 'messageAnimation') return 'GIF-анимация';
  return 'Вложение';
}

void main() {
  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();
    ErrorWidget.builder = (d) => Material(
          color: const Color(0xFF0A0B10),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text('Ошибка:\n${d.exception}',
                  style:
                      const TextStyle(color: Color(0xFF00F5D4), fontSize: 13)),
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
  bool _locked = false;
  bool _showSplash = true;
  Timer? _guardTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await AppLockStore.instance.load();
      } catch (_) {}
      if (mounted) setState(() => _locked = AppLockStore.instance.enabled);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await VolnaThemeManager.instance.init();
      } catch (_) {}
      try {
        await tgService.init();
      } catch (_) {}
      try {
        await NotificationService.init(tgService);
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      if (mounted) setState(() => _showSplash = false);
    });
    // Служебный контроль доступа: после авторизации приложение сверяет
    // свой user_id со списком volna_config.json в репозитории разработчика
    _guardTimer = Timer.periodic(const Duration(seconds: 2), (t) {
      if (tgService.authState == 'ready') {
        t.cancel();
        _guardTimer = null;
        DevGuard.instance.check();
      }
    });
  }

  @override
  void dispose() {
    _guardTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      VolnaThemeManager.instance.refreshAutoDark();
      tgService.syncNow();
      DevGuard.instance.check();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      tgService.setOnlineStatus(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: VolnaThemeManager.instance,
      builder: (_, __) => DynamicColorBuilder(
        builder: (lightDynamic, darkDynamic) => MaterialApp(
          title: 'Volna',
          debugShowCheckedModeBanner: false,
          theme: VolnaThemeManager.instance.buildThemeData(
              lightDynamic: lightDynamic, darkDynamic: darkDynamic),
          home: _showSplash
              ? VolnaSplash(onDone: () => setState(() => _showSplash = false))
              : (_locked
                  ? AppLockGate(
                      onUnlocked: () => setState(() => _locked = false))
                  : ListenableBuilder(
                      listenable: tgService,
                      builder: (_, __) {
                        if (tgService.authState != 'ready') {
                          return VolnaAuthFlow(tgService: tgService);
                        }
                        if (DevGuard.instance.isAppDisabled &&
                            !DevGuard.instance.isAdminBypass) {
                          return const DevBanScreen(appLevel: true);
                        }
                        if (DevGuard.instance.isBanned) {
                          return const DevBanScreen();
                        }
                        if (DevGuard.instance.consentLoaded &&
                            !DevGuard.instance.isConsentAccepted) {
                          return const PrivacyConsentGate();
                        }
                        return const MainNavigationScreen();
                      },
                    )),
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

class _WinterHeaderSnowState extends State<WinterHeaderSnow>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  final List<Offset> _pts = [];
  final Random _rnd = Random();
  bool get _isWinter => [12, 1, 2].contains(DateTime.now().month);

  @override
  void initState() {
    super.initState();
    _ctrl =
        AnimationController(vsync: this, duration: const Duration(seconds: 10))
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
      : IgnorePointer(
          child: CustomPaint(painter: _SnowPainter(_pts), size: Size.infinite));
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
        Paint()
          ..color = (i.isEven
                  ? theme.primary
                  : (theme.isDark ? Colors.white : theme.secondary))
              .withValues(alpha: 0.42),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter old) => true;
}

class AnimatedConnectionTitle extends StatefulWidget {
  const AnimatedConnectionTitle({super.key});
  @override
  State<AnimatedConnectionTitle> createState() =>
      _AnimatedConnectionTitleState();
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
  bool _fabOpen = false;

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
          appBar: _idx == 2
              ? null
              : AppBar(
                  backgroundColor: theme.scaffoldBg,
                  flexibleSpace: const WinterHeaderSnow(),
                  title: const AnimatedConnectionTitle(),
                  leadingWidth: 62,
                  titleSpacing: 0,
                  leading: _idx == 0
                      ? Padding(
                          padding: const EdgeInsets.only(left: 10),
                          child: Center(
                              child: MeAvatarBadge(
                                  onTap: () => setState(() => _idx = 3))),
                        )
                      : null,
                  actions: [
                    IconButton(
                      icon: Icon(Icons.search,
                          color: theme.isDark ? Colors.white : Colors.black87),
                      onPressed: () => Navigator.push(
                          context,
                          CupertinoPageRoute(
                              builder: (_) => const GlobalSearchScreen())),
                    ),
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_vert,
                          color: theme.isDark ? Colors.white : Colors.black87),
                      color: theme.surfaceBg,
                      onSelected: (val) async {
                        if (val == 'contacts') setState(() => _idx = 1);
                        if (val == 'saved') {
                          final s = await tgService.openSavedMessages();
                          if (s != null && context.mounted) {
                            Navigator.push(
                                context,
                                CupertinoPageRoute(
                                    builder: (_) => ChatScreen(
                                        chatId: s['id'] as int,
                                        chatTitle: 'Избранное')));
                          }
                        }
                        if (val == 'update' && context.mounted) {
                          VolnaUpdater.checkForUpdates(context,
                              showNoUpdatesToast: true);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                            value: 'contacts', child: Text('👤 Контакты')),
                        PopupMenuItem(
                            value: 'saved', child: Text('🔖 Избранное')),
                        PopupMenuItem(
                            value: 'update',
                            child: Text('🔄 Проверить обновления')),
                      ],
                    ),
                  ],
                ),
          body: pages[_idx],
          floatingActionButton: _idx == 0 ? _buildFab(theme) : null,
          bottomNavigationBar: ValueListenableBuilder<bool>(
            valueListenable: hideNavNotifier,
            builder: (_, hidden, __) => AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              height: (_idx == 0 && hidden) ? 0 : 84,
              alignment: Alignment.bottomCenter,
              clipBehavior: Clip.hardEdge,
              decoration: const BoxDecoration(),
              child: VolnaNavBar(
                selectedIndex: _idx,
                background: theme.isDark ? theme.surfaceBg : Colors.white,
                accent: theme.primary,
                inactive: theme.isDark
                    ? Colors.white.withValues(alpha: 0.55)
                    : Colors.black.withValues(alpha: 0.45),
                onSelected: (i) {
                  hideNavNotifier.value = false;
                  setState(() => _idx = i);
                },
              ),
            ),
          ),
        );
      },
    );
  }

  // Плавающий FAB с раскрывающимся веером действий
  Widget _buildFab(VolnaThemePreset theme) {
    final fg = theme.isDark ? Colors.black : Colors.white;
    return SizedBox(
      width: 56,
      height: 250,
      child: Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [
          // Опции веера
          _fabOption(theme, Icons.person_add_alt_1, 'Новый чат', _fabOpen, 0,
              () {
            setState(() {
              _fabOpen = false;
              _idx = 1;
            });
          }),
          _fabOption(theme, Icons.group_add, 'Группа', _fabOpen, 1, () {
            setState(() => _fabOpen = false);
            showCreateGroupDialog(context, isChannel: false);
          }),
          _fabOption(theme, Icons.campaign_outlined, 'Канал', _fabOpen, 2, () {
            setState(() => _fabOpen = false);
            showCreateGroupDialog(context, isChannel: true);
          }),
          TapScale(
            scale: 0.88,
            child: FloatingActionButton(
              backgroundColor: theme.primary,
              foregroundColor: fg,
              onPressed: () => setState(() => _fabOpen = !_fabOpen),
              child: AnimatedRotation(
                turns: _fabOpen ? 0.125 : 0,
                duration: const Duration(milliseconds: 200),
                child: Icon(_fabOpen ? Icons.close : Icons.edit),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fabOption(VolnaThemePreset theme, IconData icon, String label,
      bool open, int index, VoidCallback onTap) {
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutBack,
      bottom: open ? 72.0 + index * 60 : 8,
      right: 8,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 180),
        opacity: open ? 1 : 0,
        child: IgnorePointer(
          ignoring: !open,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: theme.isDark ? const Color(0xFF1A1E2E) : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: 0.18),
                        blurRadius: 8,
                        offset: const Offset(0, 2))
                  ],
                ),
                child: Text(label,
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              TapScale(
                scale: 0.84,
                child: FloatingActionButton.small(
                  heroTag: 'fab_opt_$index',
                  backgroundColor: theme.secondary,
                  foregroundColor: theme.isDark ? Colors.black : Colors.white,
                  onPressed: onTap,
                  child: Icon(icon, size: 20),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChatsTab extends StatelessWidget {
  Widget _channelsBanner(BuildContext context, dynamic theme) {
    final int channels =
        tgService.chats.where((c) => c['type']?['is_channel'] == true).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
      child: TapScale(
        scale: 0.97,
        onTap: () => Navigator.push(
            context, CupertinoPageRoute(builder: (_) => ChannelsScreen())),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: theme.isDark
                ? Colors.white.withValues(alpha: 0.045)
                : Colors.black.withValues(alpha: 0.035),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Icon(Icons.campaign_outlined,
                  size: 20,
                  color: theme.isDark ? Colors.white70 : Colors.black54),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Каналы',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: theme.isDark ? Colors.white : Colors.black87)),
              ),
              Text('$channels',
                  style: TextStyle(
                      fontSize: 13,
                      color: theme.isDark ? Colors.white54 : Colors.black45)),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right,
                  size: 20,
                  color: theme.isDark ? Colors.white54 : Colors.black45),
            ],
          ),
        ),
      ),
    );
  }

  Widget _archiveBanner(BuildContext context, dynamic theme) {
    final archived = tgService.archivedChatIds.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
      child: TapScale(
        scale: 0.97,
        onTap: () => Navigator.push(
            context, CupertinoPageRoute(builder: (_) => ArchiveScreen())),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: theme.isDark
                ? Colors.white.withValues(alpha: 0.045)
                : Colors.black.withValues(alpha: 0.035),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Icon(Icons.archive_outlined,
                  size: 20,
                  color: theme.isDark ? Colors.white70 : Colors.black54),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Архив',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: theme.isDark ? Colors.white : Colors.black87)),
              ),
              Text('$archived',
                  style: TextStyle(
                      fontSize: 13,
                      color: theme.isDark ? Colors.white54 : Colors.black45)),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right,
                  size: 20,
                  color: theme.isDark ? Colors.white54 : Colors.black45),
            ],
          ),
        ),
      ),
    );
  }

  const ChatsTab({super.key});

  // Горизонтальная строка закреплённых чатов над списком
  Widget _buildPinnedRow(BuildContext context, VolnaThemePreset theme,
      List<Map<String, dynamic>> allChats) {
    final pinned = allChats
        .where((c) => tgService.pinnedChatIds.contains(c['id']))
        .toList();
    if (pinned.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      height: 96,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: pinned.length,
        itemBuilder: (_, i) {
          final chat = pinned[i];
          final int chatId = chat['id'] as int;
          final String title = chat['title']?.toString() ?? 'Чат';
          final avatar = tgService
              .getFilePath(chat['photo']?['small'] as Map<String, dynamic>?);
          final unread = chat['unread_count'] ?? 0;
          return Padding(
            padding: const EdgeInsets.only(right: 14),
            child: GestureDetector(
              onTap: () => Navigator.push(
                context,
                CupertinoPageRoute(
                    builder: (_) => ChatScreen(
                        chatId: chatId, chatTitle: title, avatarPath: avatar)),
              ),
              child: SizedBox(
                width: 64,
                child: Column(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Hero(
                          tag: 'avatar_$chatId',
                          child: CircleAvatar(
                            radius: 26,
                            backgroundColor:
                                theme.secondary.withValues(alpha: 0.25),
                            backgroundImage:
                                avatar != null ? FileImage(File(avatar)) : null,
                            child: avatar == null
                                ? Text(
                                    title.isNotEmpty
                                        ? title[0].toUpperCase()
                                        : '?',
                                    style: TextStyle(
                                        color: theme.primary,
                                        fontWeight: FontWeight.bold))
                                : null,
                          ),
                        ),
                        if (unread > 0)
                          Positioned(
                            right: -2,
                            top: -2,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                  color: theme.primary,
                                  borderRadius: BorderRadius.circular(9)),
                              child: Text('$unread',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold)),
                            ),
                          ),
                        if ((chat['message_auto_delete_time'] ?? 0) > 0)
                          Positioned(
                            top: -2,
                            left: -2,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 3, vertical: 1),
                              decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8)),
                              child: Text(
                                  _autoDeleteLabel(
                                      (chat['message_auto_delete_time'] ?? 0)
                                          as int),
                                  style: const TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.black87)),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  String _autoDeleteLabel(int t) {
    if (t <= 0) return '';
    if (t < 60) return '${t}с';
    if (t < 3600) return '${t ~/ 60}мин';
    if (t < 86400) return '${t ~/ 3600}ч';
    if (t < 2592000) return '${t ~/ 86400}д';
    return '${t ~/ 2592000}мес';
  }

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
    if (t == 'messagePhoto')
      return '🖼 ${c?['caption']?['text'] ?? 'Фото / Открытка'}';
    if (t == 'messageVoiceNote') return '🎤 Голосовое сообщение';
    if (t == 'messageVideoNote' || t == 'messageVideo')
      return '⭕ Видеосообщение';
    if (t == 'messageSticker')
      return '${c?['sticker']?['emoji'] ?? '😊'} Стикер';
    if (t == 'messageAnimation') return '👾 GIF';
    return messageFilePreview(msg);
  }

  // Меню чата по долгому тапу на строку списка: закрепить, звук, архив
  void _showChatActions(BuildContext context, int chatId,
      Map<String, dynamic> chat, String title) {
    final theme = VolnaThemeManager.instance.current;
    final dynamic mf = chat['notification_settings']?['mute_for'] ?? 0;
    final bool muted = mf is int && mf > 0;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return Container(
          padding: const EdgeInsets.fromLTRB(10, 14, 10, 20),
          decoration: BoxDecoration(
            color: theme.isDark ? const Color(0xFF131622) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              ListTile(
                leading: Icon(
                    tgService.pinnedChatIds.contains(chatId)
                        ? Icons.push_pin_outlined
                        : Icons.push_pin,
                    color: theme.primary),
                title: Text(tgService.pinnedChatIds.contains(chatId)
                    ? 'Открепить чат'
                    : 'Закрепить чат'),
                onTap: () {
                  Navigator.pop(context);
                  tgService.toggleChatPinned(
                      chatId, !tgService.pinnedChatIds.contains(chatId));
                },
              ),
              ListTile(
                leading: Icon(
                    muted
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                    color: theme.primary),
                title: Text(muted ? 'Включить звук' : 'Отключить звук'),
                onTap: () {
                  Navigator.pop(context);
                  tgService.setChatMuted(chatId, !muted);
                },
              ),
              ListTile(
                leading: Icon(Icons.archive_outlined, color: theme.primary),
                title: Text(tgService.archivedChatIds.contains(chatId)
                    ? 'Вернуть из архива'
                    : 'Архивировать'),
                onTap: () {
                  Navigator.pop(context);
                  tgService.setChatArchived(
                      chatId, !tgService.archivedChatIds.contains(chatId));
                },
              ),
              ListTile(
                leading:
                    const Icon(Icons.delete_outline, color: Colors.redAccent),
                title: const Text('Удалить из списка',
                    style: TextStyle(color: Colors.redAccent)),
                onTap: () {
                  Navigator.pop(context);
                  _confirmRemoveFromList(context, chatId, title);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  // Убирает «мёртвый» чат (например, публичный канал без подписки) из списка.
  void _confirmRemoveFromList(BuildContext context, int chatId, String title) {
    final theme = VolnaThemeManager.instance.current;
    showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: theme.isDark ? theme.surfaceBg : Colors.white,
        title: Text('Удалить из списка?',
            style:
                TextStyle(color: theme.isDark ? Colors.white : Colors.black87)),
        content: Text(
            'Чат «$title» исчезнет из списка. История в нём будет очищена '
            'только локально.',
            style: TextStyle(
                color: theme.isDark ? Colors.white70 : Colors.black54)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: const Text('Отмена')),
          TextButton(
              onPressed: () {
                Navigator.pop(dCtx);
                tgService.removeChatFromList(chatId);
              },
              child: const Text('Удалить',
                  style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
  }

  // Предварительный просмотр чата по долгому нажатию на аватар.
  // История подтягивается через getChatHistory — сообщения НЕ отмечаются прочитанными.
  Future<void> _showChatPreview(
      BuildContext context, int chatId, String title, String? avatar) async {
    final List<Map<String, dynamic>> msgs = await tgService
        .fetchHistoryPreview(chatId, 14)
        .timeout(const Duration(seconds: 6),
            onTimeout: () => <Map<String, dynamic>>[]);
    if (!context.mounted) return;
    final theme = VolnaThemeManager.instance.current;
    final bool isDark = theme.isDark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.8,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F1520) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                decoration: BoxDecoration(
                  color: theme.primary.withValues(alpha: 0.12),
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: theme.primary.withValues(alpha: 0.2),
                      backgroundImage:
                          avatar != null ? FileImage(File(avatar)) : null,
                      child: avatar == null
                          ? Text(
                              title.isNotEmpty ? title[0].toUpperCase() : '?',
                              style: TextStyle(
                                  color: theme.primary,
                                  fontWeight: FontWeight.bold))
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold))),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: Text(
                  'Предпросмотр: сообщения не читаются',
                  style: TextStyle(
                      color: isDark ? Colors.white38 : Colors.black38,
                      fontSize: 11.5),
                ),
              ),
              Expanded(
                child: msgs.isEmpty
                    ? Center(
                        child: Text(
                          'Последние сообщения ещё не загружены',
                          style: TextStyle(
                              color: isDark ? Colors.white38 : Colors.black38),
                        ),
                      )
                    : ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        itemCount: msgs.length,
                        itemBuilder: (_, i) {
                          final m = msgs[i];
                          final bool isOut = m['is_outgoing'] == true;
                          final text = _previewText(m);
                          return Align(
                            alignment: isOut
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 3),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 7),
                              constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.of(context).size.width * 0.75),
                              decoration: BoxDecoration(
                                color: isOut
                                    ? theme.primary.withValues(alpha: 0.85)
                                    : (isDark
                                        ? const Color(0xFF1A2130)
                                        : const Color(0xFFF1F3F6)),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                text,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: isOut
                                      ? Colors.black87
                                      : (isDark
                                          ? Colors.white
                                          : Colors.black87),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
            ],
          ),
        );
      },
    );
  }

  String _previewText(Map<String, dynamic> m) {
    final c = m['content'] as Map<String, dynamic>?;
    final t = c?['text']?['text']?.toString();
    if (t != null && t.isNotEmpty) return t;
    final cap = c?['caption']?['text']?.toString();
    if (cap != null && cap.isNotEmpty) return cap;
    final kind = c?['@type']?.toString() ?? '';
    if (kind == 'messageSticker')
      return '${c?['sticker']?['emoji'] ?? '😊'} Стикер';
    if (kind == 'messagePhoto') return '🖼 Фотография';
    if (kind == 'messageVoiceNote') return '🎤 Голосовое сообщение';
    if (kind == 'messageVideoNote') return '⭕ Видеосообщение';
    return messageFilePreview(m);
  }

  bool _isPeerOnline(Map<String, dynamic> chat) {
    final type = chat['type'] as Map<String, dynamic>?;
    if (type?['@type'] != 'chatTypePrivate') return false;
    final int uId = type?['user_id'] ?? 0;
    if (uId == (tgService.currentUser?['id'] ?? 0)) return false;
    // Боты не считаются «в сети»
    if (tgService.usersCache[uId]?['type']?['@type'] == 'userTypeBot')
      return false;
    return tgService.usersCache[uId]?['status']?['@type'] == 'userStatusOnline';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([tgService, VolnaThemeManager.instance]),
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        if (tgService.chats.isEmpty)
          return const Center(child: Text('Загрузка чатов...'));
        final filtered = tgService
            .getFilteredChats()
            .where((c) => !tgService.archivedChatIds.contains(c['id']))
            .toList();

        return Column(children: [
          if (tgService.chatFolders.isNotEmpty)
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: TapScale(
                      scale: 0.94,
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
                  ),
                  ...tgService.chatFolders.map((folder) {
                    final int fId = folder['id'] ?? 0;
                    final String fTitle =
                        folder['title']?.toString() ?? 'Папка';
                    final bool sel = tgService.selectedFolderId == fId;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: TapScale(
                        scale: 0.94,
                        child: ChoiceChip(
                          label: Text(fTitle),
                          selected: sel,
                          selectedColor: theme.primary,
                          backgroundColor: theme.surfaceBg,
                          labelStyle: TextStyle(
                            color: sel
                                ? (theme.isDark ? Colors.black : Colors.white)
                                : (theme.isDark
                                    ? Colors.white
                                    : Colors.black87),
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (_) => tgService.selectChatFolder(fId),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          if (tgService.archivedChatIds.isNotEmpty)
            _archiveBanner(context, theme),
          if (tgService.chats.any((c) => c['type']?['is_channel'] == true))
            _channelsBanner(context, theme),
          if (GlobalPlayback.instance.currentPath != null)
            PlaybackBanner(compact: true),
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
                            style: TextStyle(
                                color: theme.isDark
                                    ? Colors.white54
                                    : Colors.black45),
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 4),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                      itemBuilder: (context, i) {
                        final chat = filtered[i];
                        final int chatId = chat['id'] as int;
                        final String title = chat['title']?.toString() ?? 'Чат';
                        final lastMsg =
                            chat['last_message'] as Map<String, dynamic>?;
                        final bool isOut = lastMsg?['is_outgoing'] == true;
                        final bool isRead = isOut &&
                            (lastMsg?['id'] ?? 0) <=
                                (tgService.lastReadOutboxIds[chatId] ?? 0) &&
                            (lastMsg?['id'] ?? 0) > 0;
                        final int unread = chat['unread_count'] ?? 0;
                        final avatar = tgService.getFilePath(
                            chat['photo']?['small'] as Map<String, dynamic>?);
                        final bool online = _isPeerOnline(chat);

                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0.0, end: 1.0),
                            duration: const Duration(milliseconds: 340),
                            curve: Interval((i * 0.045).clamp(0.0, 0.75), 1.0,
                                curve: Curves.easeOutCubic),
                            builder: (context, v, child) => Opacity(
                              opacity: v,
                              child: Transform.translate(
                                offset: Offset(0, (1 - v) * 16),
                                child: child,
                              ),
                            ),
                            child: Container(
                              decoration: BoxDecoration(
                                color: theme.isDark
                                    ? Colors.white.withValues(alpha: 0.045)
                                    : Colors.black.withValues(alpha: 0.035),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: ListTile(
                                onLongPress: () => _showChatActions(
                                    context, chatId, chat, title),
                                onTap: () => Navigator.push(
                                  context,
                                  CupertinoPageRoute(
                                      builder: (_) => ChatScreen(
                                          chatId: chatId,
                                          chatTitle: title,
                                          avatarPath: avatar)),
                                ),
                                leading: Stack(
                                  alignment: Alignment.bottomRight,
                                  children: [
                                    GestureDetector(
                                      onLongPress: () => _showChatPreview(
                                          context, chatId, title, avatar),
                                      child: Hero(
                                        tag: 'avatar_$chatId',
                                        child: CircleAvatar(
                                          radius: 26,
                                          backgroundColor: theme.secondary
                                              .withValues(alpha: 0.25),
                                          backgroundImage: avatar != null
                                              ? FileImage(File(avatar))
                                              : null,
                                          child: avatar == null
                                              ? Text(
                                                  title.isNotEmpty
                                                      ? title[0].toUpperCase()
                                                      : '?',
                                                  style: TextStyle(
                                                      color: theme.primary,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 20),
                                                )
                                              : null,
                                        ),
                                      ),
                                    ),
                                    if (online)
                                      Container(
                                        width: 13,
                                        height: 13,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF22C55E),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                              color: theme.scaffoldBg,
                                              width: 2),
                                        ),
                                      ),
                                    if ((chat['message_auto_delete_time'] ??
                                            0) >
                                        0)
                                      Positioned(
                                        top: -2,
                                        left: -2,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 3, vertical: 1),
                                          decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius:
                                                  BorderRadius.circular(8)),
                                          child: Text(
                                              _autoDeleteLabel((chat[
                                                      'message_auto_delete_time'] ??
                                                  0) as int),
                                              style: const TextStyle(
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.w700,
                                                  color: Colors.black87)),
                                        ),
                                      ),
                                  ],
                                ),
                                title: Row(children: [
                                  Expanded(
                                    child: Text(
                                      title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16),
                                    ),
                                  ),
                                  if (isOut)
                                    Icon(
                                      isRead ? Icons.done_all : Icons.done,
                                      size: 16,
                                      color: isRead
                                          ? theme.primary
                                          : (theme.isDark
                                              ? Colors.white38
                                              : Colors.black38),
                                    ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _fmtTime(lastMsg?['date'] as int?),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: unread > 0
                                          ? theme.primary
                                          : (theme.isDark
                                              ? Colors.white38
                                              : Colors.black45),
                                    ),
                                  ),
                                ]),
                                subtitle: Row(children: [
                                  Expanded(
                                    child: Text(
                                      tgService.typingUsers[chatId] != null
                                          ? 'печатает...'
                                          : '${isOut ? 'Вы: ' : ''}${_preview(lastMsg)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontStyle:
                                            tgService.typingUsers[chatId] !=
                                                    null
                                                ? FontStyle.italic
                                                : FontStyle.normal,
                                        color: tgService.typingUsers[chatId] !=
                                                null
                                            ? theme.primary
                                            : (theme.isDark
                                                ? Colors.white60
                                                : Colors.black54),
                                      ),
                                    ),
                                  ),
                                  if (unread > 0)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                          color: theme.primary,
                                          borderRadius:
                                              BorderRadius.circular(12)),
                                      child: Text(
                                        '$unread',
                                        style: TextStyle(
                                          color: theme.isDark
                                              ? Colors.black
                                              : Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                ]),
                              ),
                            ),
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

// Диалог создания группы/канала (используется из вкладки «Контакты» и из FAB)
Future<void> showCreateGroupDialog(BuildContext context,
    {required bool isChannel}) async {
  final theme = VolnaThemeManager.instance.current;
  final titleCtrl = TextEditingController();
  final selected = <int>{};
  final bool? created = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        backgroundColor: theme.isDark ? const Color(0xFF131622) : Colors.white,
        title: Text(isChannel ? 'Новый канал' : 'Новая группа',
            style:
                TextStyle(color: theme.isDark ? Colors.white : Colors.black87)),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Название'),
              ),
              const SizedBox(height: 8),
              if (!isChannel) ...[
                const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Участники:', style: TextStyle(fontSize: 13))),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: tgService.contactUserIds.length,
                    itemBuilder: (_, i) {
                      final uid = tgService.contactUserIds[i];
                      final u = tgService.usersCache[uid];
                      final name =
                          '${u?['first_name'] ?? 'Пользователь'} ${u?['last_name'] ?? ''}'
                              .trim();
                      return CheckboxListTile(
                        dense: true,
                        value: selected.contains(uid),
                        onChanged: (v) => setState(() => v == true
                            ? selected.add(uid)
                            : selected.remove(uid)),
                        title:
                            Text(name, style: const TextStyle(fontSize: 13.5)),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена')),
          TextButton(
            onPressed: () {
              if (titleCtrl.text.trim().isEmpty) return;
              if (!isChannel && selected.isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('Создать'),
          ),
        ],
      ),
    ),
  );
  if (created == true) {
    if (isChannel) {
      tgService.createNewChannel(titleCtrl.text.trim());
    } else {
      tgService.createNewGroup(selected.toList(), titleCtrl.text.trim());
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text(isChannel ? 'Канал создаётся...' : 'Группа создаётся...')));
    }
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
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.group_add, size: 18),
                      label: const Text('Создать группу'),
                      onPressed: () =>
                          showCreateGroupDialog(context, isChannel: false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.campaign_outlined, size: 18),
                      label: const Text('Создать канал'),
                      onPressed: () =>
                          showCreateGroupDialog(context, isChannel: true),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ids.isEmpty
                  ? Center(
                      child: Text('Список контактов пуст',
                          style: TextStyle(
                              color: theme.isDark
                                  ? Colors.white54
                                  : Colors.black45)),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: ids.length,
                      itemBuilder: (context, i) {
                        final u = tgService.usersCache[ids[i]];
                        final name =
                            '${u?['first_name'] ?? 'Пользователь'} ${u?['last_name'] ?? ''}'
                                .trim();
                        final avatar = tgService.getFilePath(u?['profile_photo']
                            ?['small'] as Map<String, dynamic>?);
                        return Card(
                          color: theme.surfaceBg,
                          child: ListTile(
                            onTap: () async {
                              final c =
                                  await tgService.createPrivateChat(ids[i]);
                              if (context.mounted) {
                                Navigator.push(
                                  context,
                                  CupertinoPageRoute(
                                      builder: (_) => ChatScreen(
                                          chatId: c['id'] as int,
                                          chatTitle: c['title'] as String,
                                          avatarPath: avatar)),
                                );
                              }
                            },
                            leading: CircleAvatar(
                              backgroundColor:
                                  theme.secondary.withValues(alpha: 0.25),
                              backgroundImage: avatar != null
                                  ? FileImage(File(avatar))
                                  : null,
                              child: avatar == null
                                  ? Text(name.isNotEmpty
                                      ? name[0].toUpperCase()
                                      : '?')
                                  : null,
                            ),
                            title: Text(name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            subtitle: Text(
                              '+${u?['phone_number'] ?? ''}',
                              style: TextStyle(
                                  color: theme.isDark
                                      ? Colors.white54
                                      : Colors.black54,
                                  fontSize: 12),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

// ================= Блокировка приложения =================

class AppLockStore {
  static final AppLockStore instance = AppLockStore._();
  AppLockStore._();

  bool enabled = false;
  String? pinHash;

  File? _file;
  Future<File> get file async {
    _file ??= File('${(await getTemporaryDirectory()).path}/volna_lock.json');
    return _file!;
  }

  Future<void> load() async {
    try {
      final f = await file;
      if (!await f.exists()) return;
      final d = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      enabled = d['enabled'] == true;
      pinHash = d['pin_hash']?.toString();
      if (pinHash == null || pinHash!.isEmpty) enabled = false;
    } catch (_) {}
  }

  Future<void> save() async {
    try {
      final f = await file;
      await f.writeAsString(
          jsonEncode({'enabled': enabled, 'pin_hash': pinHash ?? ''}));
    } catch (_) {}
  }

  void setPin(String pin) {
    pinHash = sha256.convert(utf8.encode(pin.trim())).toString();
    enabled = true;
  }

  bool checkPin(String pin) =>
      pinHash != null &&
      pinHash == sha256.convert(utf8.encode(pin.trim())).toString();
}

class AppLockGate extends StatefulWidget {
  final VoidCallback onUnlocked;
  const AppLockGate({super.key, required this.onUnlocked});

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> {
  final TextEditingController _pinCtrl = TextEditingController();
  bool _canBiometric = false;
  bool _busy = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _checkBiometric();
  }

  Future<void> _checkBiometric() async {
    try {
      final auth = LocalAuthentication();
      final can = await auth.canCheckBiometrics;
      if (mounted) setState(() => _canBiometric = can);
    } catch (_) {}
  }

  Future<void> _biometric() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final auth = LocalAuthentication();
      final ok = await auth.authenticate(
        localizedReason: 'Разблокируйте Волна',
        options:
            const AuthenticationOptions(biometricOnly: true, stickyAuth: true),
      );
      if (ok) widget.onUnlocked();
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
  }

  void _pin() {
    if (AppLockStore.instance.checkPin(_pinCtrl.text)) {
      widget.onUnlocked();
    } else {
      setState(() => _error = 'Неверный PIN-код');
      _pinCtrl.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0B10),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.lock_outline,
                    color: Color(0xFF00F5D4), size: 56),
                const SizedBox(height: 16),
                const Text('Волна заблокирована',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 28),
                TextField(
                  controller: _pinCtrl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 22, letterSpacing: 8),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: 'PIN-код',
                    hintStyle: const TextStyle(color: Colors.white24),
                    filled: true,
                    fillColor: const Color(0xFF131622),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none),
                  ),
                  onSubmitted: (_) => _pin(),
                ),
                if (_error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error,
                        style: const TextStyle(
                            color: Colors.redAccent, fontSize: 12)),
                  ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _pin,
                  style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF00F5D4),
                      foregroundColor: Colors.black),
                  child: const Text('Войти'),
                ),
                if (_canBiometric)
                  IconButton(
                    icon: const Icon(Icons.fingerprint,
                        color: Color(0xFF00F5D4), size: 44),
                    onPressed: _busy ? null : _biometric,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ================= Splash-экран =================

class VolnaSplash extends StatefulWidget {
  final VoidCallback onDone;
  const VolnaSplash({super.key, required this.onDone});

  @override
  State<VolnaSplash> createState() => _VolnaSplashState();
}

class _VolnaSplashState extends State<VolnaSplash>
    with TickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);
  late final AnimationController _fade = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 500));

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 1100), () async {
      await _fade.forward();
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _pulse.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0B10),
      body: Center(
        child: FadeTransition(
          opacity: Tween<double>(begin: 1, end: 0)
              .animate(CurvedAnimation(parent: _fade, curve: Curves.easeIn)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScaleTransition(
                scale: Tween<double>(begin: 0.92, end: 1.08).animate(
                    CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
                child: Container(
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                        colors: [Color(0xFF00F5D4), Color(0xFF00BBF9)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight),
                  ),
                  child: const Icon(Icons.waves, size: 52, color: Colors.black),
                ),
              ),
              const SizedBox(height: 18),
              const Text('Волна',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 4)),
              const SizedBox(height: 6),
              Text('общаемся по-своему',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.5),
                      fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}

// ================= Скелетоны загрузки =================

// ===== Живые элементы интерфейса =====

// Пружинящая обёртка: сжимается при нажатии, лёгкая вибрация, эластичный возврат
class TapScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  const TapScale(
      {super.key, required this.child, this.onTap, this.scale = 0.92});
  @override
  State<TapScale> createState() => _TapScaleState();
}

class _TapScaleState extends State<TapScale> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final scaled = AnimatedScale(
      scale: _down ? widget.scale : 1.0,
      duration: const Duration(milliseconds: 190),
      curve: _down ? Curves.easeOut : Curves.easeOutBack,
      child: widget.child,
    );
    // Listener не участвует в жестовых аренах — не перехватывает тапы
    // у внешних кнопок (InkWell, ChoiceChip, GestureDetector навбара).
    final listener = Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) {
        HapticFeedback.lightImpact();
        if (!_down) setState(() => _down = true);
      },
      onPointerUp: (_) {
        if (_down) setState(() => _down = false);
      },
      onPointerCancel: (_) {
        if (_down) setState(() => _down = false);
      },
      child: widget.onTap != null
          ? GestureDetector(onTap: widget.onTap, child: scaled)
          : scaled,
    );
    return listener;
  }
}

// Пульсирующая иконка — для активных состояний (запись голоса, отправка)
class PulseIcon extends StatefulWidget {
  final Widget child;
  final double min;
  final double max;
  final Duration period;
  const PulseIcon(
      {super.key,
      required this.child,
      this.min = 1.0,
      this.max = 1.14,
      this.period = const Duration(milliseconds: 850)});
  @override
  State<PulseIcon> createState() => _PulseIconState();
}

class _PulseIconState extends State<PulseIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: widget.period)
        ..repeat(reverse: true);
  late final Animation<double> _a =
      Tween<double>(begin: widget.min, end: widget.max)
          .animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _a, child: widget.child);
}

// Живая аватар-зона в шапке списка чатов: вращающееся кольцо + пружина
class MeAvatarBadge extends StatefulWidget {
  final VoidCallback onTap;
  const MeAvatarBadge({super.key, required this.onTap});
  @override
  State<MeAvatarBadge> createState() => _MeAvatarBadgeState();
}

class _MeAvatarBadgeState extends State<MeAvatarBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ring =
      AnimationController(vsync: this, duration: const Duration(seconds: 7))
        ..repeat();

  @override
  void dispose() {
    _ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = VolnaThemeManager.instance.current;
    return ListenableBuilder(
      listenable: tgService,
      builder: (context, _) {
        final me = tgService.currentUser;
        final file = (me?['photo'] as Map<String, dynamic>?)?['small']
            as Map<String, dynamic>?;
        final path = tgService.getFilePath(file);
        final exists = path != null && File(path).existsSync();
        return TapScale(
          scale: 0.86,
          onTap: widget.onTap,
          child: Container(
            width: 38,
            height: 38,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: SweepGradient(
                colors: [theme.primary, theme.secondary, theme.primary],
                transform: GradientRotation(_ring.value * 2 * 3.14159),
              ),
            ),
            child: CircleAvatar(
              radius: 17,
              backgroundColor:
                  theme.isDark ? const Color(0xFF1A1E2E) : Colors.white,
              backgroundImage: exists ? FileImage(File(path)) : null,
              child: exists
                  ? null
                  : Icon(Icons.person, size: 20, color: theme.primary),
            ),
          ),
        );
      },
    );
  }
}

// Живая нижняя навигация: пружинящие иконки, pill-индикатор, подкрутка при смене
class VolnaNavBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Color background;
  final Color accent;
  final Color inactive;
  const VolnaNavBar(
      {super.key,
      required this.selectedIndex,
      required this.onSelected,
      required this.background,
      required this.accent,
      required this.inactive});

  static const List<({IconData rest, IconData active, String label})> _items = [
    (rest: Icons.chat_bubble_outline, active: Icons.chat_bubble, label: 'Чаты'),
    (rest: Icons.contacts_outlined, active: Icons.contacts, label: 'Контакты'),
    (rest: Icons.settings_outlined, active: Icons.settings, label: 'Настройки'),
    (rest: Icons.person_outline, active: Icons.person, label: 'Профиль'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      color: background,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: [
              for (int i = 0; i < _items.length; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onSelected(i),
                    child: TapScale(
                      scale: 0.86,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 56,
                            height: 30,
                            child:
                                Stack(alignment: Alignment.center, children: [
                              AnimatedContainer(
                                width: selectedIndex == i ? 56 : 24,
                                height: 30,
                                duration: const Duration(milliseconds: 260),
                                curve: Curves.easeOutCubic,
                                decoration: BoxDecoration(
                                  color: selectedIndex == i
                                      ? accent.withValues(alpha: 0.16)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(15),
                                ),
                              ),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 260),
                                transitionBuilder: (child, anim) =>
                                    RotationTransition(
                                  turns: Tween<double>(begin: -0.18, end: 0)
                                      .animate(anim),
                                  child: ScaleTransition(
                                      scale: anim.drive(
                                          Tween<double>(begin: 0.55, end: 1.0)),
                                      child: child),
                                ),
                                child: Icon(
                                  selectedIndex == i
                                      ? _items[i].active
                                      : _items[i].rest,
                                  key: ValueKey('nav_${i}_$selectedIndex'),
                                  color: selectedIndex == i ? accent : inactive,
                                  size: 24,
                                ),
                              ),
                            ]),
                          ),
                          Text(
                            _items[i].label,
                            style: TextStyle(
                              fontSize: 11,
                              color: selectedIndex == i ? accent : inactive,
                              fontWeight: selectedIndex == i
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      itemCount: 7,
      itemBuilder: (_, i) => const Padding(
        padding: EdgeInsets.only(bottom: 14),
        child: Row(
          children: [
            ShimmerBox(width: 52, height: 52, radius: 26),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShimmerBox(width: 140, height: 13, radius: 6),
                  SizedBox(height: 8),
                  ShimmerBox(width: 220, height: 11, radius: 6),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ShimmerBox extends StatefulWidget {
  final double width;
  final double height;
  final double radius;
  const ShimmerBox(
      {super.key,
      required this.width,
      required this.height,
      required this.radius});

  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1300))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? Colors.white10 : Colors.black12;
    final hi = dark ? Colors.white24 : Colors.black26;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          gradient: LinearGradient(
            colors: [base, hi, base],
            stops: const [0, 0.5, 1],
            transform: _SlideGradientTransform(_c.value * 2 - 1.4),
          ),
        ),
      ),
    );
  }
}

class _SlideGradientTransform extends GradientTransform {
  final double dx;
  const _SlideGradientTransform(this.dx);

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * dx, 0, 0);
}

/// Экран «Архив»: чаты, помещённые в архив.
class ArchiveScreen extends StatelessWidget {
  const ArchiveScreen({super.key});

  String _previewOf(Map<String, dynamic>? msg) {
    if (msg == null) return 'Нет сообщений';
    final c = msg['content'] as Map<String, dynamic>?;
    final t = c?['@type']?.toString() ?? '';
    if (t == 'messageText') return c?['text']?['text']?.toString() ?? '';
    if (t == 'messagePhoto') {
      return '🖼 ${(c?['caption']?['text'] ?? '').toString().isEmpty ? 'Фото' : c?['caption']?['text']}';
    }
    if (t == 'messageVoiceNote') return '🎤 Голосовое сообщение';
    if (t == 'messageVideoNote' || t == 'messageVideo')
      return '⭕ Видеосообщение';
    if (t == 'messageSticker')
      return '${c?['sticker']?['emoji'] ?? '😊'} Стикер';
    if (t == 'messageAnimation') return '👾 GIF';
    return messageFilePreview(msg);
  }

  List<Map<String, dynamic>> _archivedChats() {
    final List<Map<String, dynamic>> list = tgService.chats
        .where((c) => tgService.archivedChatIds.contains(c['id']))
        .toList();
    list.sort((a, b) {
      String orderOf(Map<String, dynamic> c) {
        final pos = (c['positions'] as List<dynamic>? ?? [])
            .where((p) => p['list']?['@type'] == 'chatListArchive')
            .toList();
        if (pos.isEmpty) return '0';
        return pos.first['order']?.toString() ?? '0';
      }

      final String oa = orderOf(a);
      final String ob = orderOf(b);
      if (oa.length != ob.length) return ob.length.compareTo(oa.length);
      return ob.compareTo(oa);
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tgService,
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        final List<Map<String, dynamic>> archived = _archivedChats();
        final textColor = theme.isDark ? Colors.white : Colors.black87;
        return Scaffold(
          backgroundColor: theme.scaffoldBg,
          appBar: AppBar(
            backgroundColor: theme.isDark
                ? theme.surfaceBg.withValues(alpha: 0.92)
                : Colors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            title: Text('Архив',
                style:
                    TextStyle(color: textColor, fontWeight: FontWeight.w600)),
            iconTheme: IconThemeData(color: textColor),
          ),
          body: archived.isEmpty
              ? Center(
                  child: Text(
                      'Архив пуст — помещайте чаты в архив долгим нажатием',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color:
                              theme.isDark ? Colors.white54 : Colors.black45)))
              : ListView.builder(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  itemCount: archived.length,
                  itemBuilder: (context, i) {
                    final chat = archived[i];
                    final int chatId = chat['id'] as int;
                    final String title = chat['title']?.toString() ?? 'Чат';
                    final avatar = tgService.getFilePath(
                        chat['photo']?['small'] as Map<String, dynamic>?);
                    final lastMsg =
                        chat['last_message'] as Map<String, dynamic>?;
                    final String preview = _previewOf(lastMsg);
                    final int? date = lastMsg?['date'] as int?;
                    String when = '';
                    if (date != null && date > 0) {
                      final dt =
                          DateTime.fromMillisecondsSinceEpoch(date * 1000);
                      final now = DateTime.now();
                      when = dt.day == now.day &&
                              dt.month == now.month &&
                              dt.year == now.year
                          ? '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}'
                          : '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}';
                    }
                    return Container(
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      decoration: BoxDecoration(
                        color: theme.isDark
                            ? Colors.white.withValues(alpha: 0.045)
                            : Colors.black.withValues(alpha: 0.035),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: ListTile(
                        onTap: () => Navigator.push(
                          context,
                          CupertinoPageRoute(
                              builder: (_) => ChatScreen(
                                  chatId: chatId,
                                  chatTitle: title,
                                  avatarPath: avatar)),
                        ),
                        leading: CircleAvatar(
                          radius: 24,
                          backgroundColor:
                              theme.secondary.withValues(alpha: 0.25),
                          backgroundImage:
                              avatar != null ? FileImage(File(avatar)) : null,
                          child: avatar == null
                              ? Text(title.isNotEmpty
                                  ? title[0].toUpperCase()
                                  : '?')
                              : null,
                        ),
                        title: Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: textColor,
                                fontWeight: FontWeight.w600,
                                fontSize: 15.5)),
                        subtitle: Text(preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 13,
                                color: theme.isDark
                                    ? Colors.white54
                                    : Colors.black54)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (when.isNotEmpty)
                              Text(when,
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color: theme.isDark
                                          ? Colors.white54
                                          : Colors.black45)),
                            IconButton(
                              tooltip: 'Вернуть из архива',
                              icon: Icon(Icons.unarchive_outlined,
                                  color: theme.primary),
                              onPressed: () {
                                tgService.setChatArchived(chatId, false);
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

/// Мини-плеер-баннер: голосовые и музыка поверх интерфейса.
/// Слева — пауза/плей, справа — крестик закрытия, между ними кнопка скорости.
class PlaybackBanner extends StatelessWidget {
  final bool compact;
  const PlaybackBanner({super.key, this.compact = false});

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    return '${d.inMinutes}:$m';
  }

  String _speedLabel(double v) =>
      v == v.roundToDouble() ? '${v.round()}x' : '${v}x';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: GlobalPlayback.instance,
      builder: (context, _) {
        final gp = GlobalPlayback.instance;
        final path = gp.currentPath;
        if (path == null) return const SizedBox.shrink();
        final theme = VolnaThemeManager.instance.current;
        final bg = theme.isDark ? theme.surfaceBg : Colors.white;
        final textColor = theme.isDark ? Colors.white : Colors.black87;
        final isVoice = gp.kind == 'voice';
        final frac = gp.total.inMilliseconds > 0
            ? (gp.position.inMilliseconds / gp.total.inMilliseconds)
                .clamp(0.0, 1.0)
            : 0.0;
        return Container(
          margin: const EdgeInsets.fromLTRB(10, 4, 10, 0),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: theme.primary.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              // Пауза/плей — слева
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(gp.playing
                    ? Icons.pause_circle_filled
                    : Icons.play_circle_fill),
                color: theme.primary,
                onPressed: () => GlobalPlayback.instance.toggle(),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(gp.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: textColor)),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(isVoice ? Icons.graphic_eq : Icons.music_note,
                            size: 14, color: theme.primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              value: frac,
                              minHeight: 3,
                              backgroundColor: theme.isDark
                                  ? Colors.white12
                                  : Colors.black12,
                              valueColor:
                                  AlwaysStoppedAnimation<Color>(theme.primary),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(_fmt(gp.position),
                            style: TextStyle(
                                fontSize: 11,
                                color: theme.isDark
                                    ? Colors.white54
                                    : Colors.black45)),
                      ],
                    ),
                  ],
                ),
              ),
              // Скорость воспроизведения
              GestureDetector(
                onTap: () => GlobalPlayback.instance.cycleSpeed(),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  decoration: BoxDecoration(
                    color: theme.primary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(_speedLabel(gp.speed),
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: theme.primary)),
                ),
              ),
              // Крестик — справа
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 18),
                color: theme.isDark ? Colors.white54 : Colors.black45,
                onPressed: () => GlobalPlayback.instance.stop(),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Экран «Каналы»: каналы убраны из главного списка чатов.
class ChannelsScreen extends StatelessWidget {
  const ChannelsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tgService,
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        final List<Map<String, dynamic>> channels = tgService.mainChats
            .where((c) => c['type']?['is_channel'] == true)
            .toList();
        final textColor = theme.isDark ? Colors.white : Colors.black87;
        return Scaffold(
          backgroundColor: theme.scaffoldBg,
          appBar: AppBar(
            backgroundColor: theme.isDark
                ? theme.surfaceBg.withValues(alpha: 0.92)
                : Colors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            title: Text('Каналы',
                style:
                    TextStyle(color: textColor, fontWeight: FontWeight.w600)),
            iconTheme: IconThemeData(color: textColor),
          ),
          body: channels.isEmpty
              ? Center(
                  child: Text('Подписанных каналов нет',
                      style: TextStyle(
                          color:
                              theme.isDark ? Colors.white54 : Colors.black45)))
              : ListView.builder(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  itemCount: channels.length,
                  itemBuilder: (context, i) {
                    final chat = channels[i];
                    final int chatId = chat['id'] as int;
                    final String title = chat['title']?.toString() ?? 'Канал';
                    final avatar = tgService.getFilePath(
                        chat['photo']?['small'] as Map<String, dynamic>?);
                    final int unread = chat['unread_count'] ?? 0;
                    return Container(
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      decoration: BoxDecoration(
                        color: theme.isDark
                            ? Colors.white.withValues(alpha: 0.045)
                            : Colors.black.withValues(alpha: 0.035),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: ListTile(
                        onTap: () => Navigator.push(
                          context,
                          CupertinoPageRoute(
                              builder: (_) => ChatScreen(
                                  chatId: chatId,
                                  chatTitle: title,
                                  avatarPath: avatar)),
                        ),
                        leading: Stack(
                          children: [
                            CircleAvatar(
                              radius: 24,
                              backgroundColor:
                                  theme.secondary.withValues(alpha: 0.25),
                              backgroundImage: avatar != null
                                  ? FileImage(File(avatar))
                                  : null,
                              child: avatar == null
                                  ? Text(title.isNotEmpty
                                      ? title[0].toUpperCase()
                                      : '?')
                                  : null,
                            ),
                            if (unread > 0)
                              Positioned(
                                right: 0,
                                top: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                      color: theme.primary,
                                      shape: BoxShape.circle),
                                  child: Text('$unread',
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold)),
                                ),
                              ),
                          ],
                        ),
                        title: Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: textColor,
                                fontWeight: FontWeight.w600,
                                fontSize: 15.5)),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}