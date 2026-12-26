import 'dart:io';
import 'dart:ui' show ImageFilter;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'main.dart';
import 'theme_manager.dart';
import 'call_screen.dart';
import 'chat_menus.dart';
import 'chat_screen.dart';
import 'chat_settings_screen.dart';

/// Профиль чата, канала или группы в стиле Telegram:
/// шапка с действиями, карточка с подписчиками/администраторами,
/// вкладки «Файлы» и «Медиа».
// TDLib возвращает bio/описание объектом formattedText — вытаскиваем чистый текст.
String tdPlainText(dynamic v) {
  if (v is Map<String, dynamic>) return (v['text'] ?? '').toString();
  return (v ?? '').toString();
}

class ChatProfileScreen extends StatefulWidget {
  final int chatId;
  final String chatTitle;
  final String? avatarPath;
  const ChatProfileScreen(
      {super.key,
      required this.chatId,
      required this.chatTitle,
      this.avatarPath});

  @override
  State<ChatProfileScreen> createState() => _ChatProfileScreenState();
}

class _ChatProfileScreenState extends State<ChatProfileScreen> {
  bool _muted = false;
  String _tab = 'files';

  /// Титул аппбара виден только когда шапка уехала вверх (как в Telegram)
  bool _barTitleVisible = false;

  Map<String, dynamic>? get _chat => tgService.chats
      .cast<Map<String, dynamic>?>()
      .firstWhere((c) => c?['id'] == widget.chatId, orElse: () => null);

  String get _typeName => (_chat?['type']?['@type'] ?? '').toString();
  bool get _isPrivate => _typeName == 'chatTypePrivate';
  bool get _isChannel =>
      _typeName == 'chatTypeSupergroup' &&
      (_chat?['type']?['is_channel'] == true);

  /// Галочка верификации в заголовке профиля.
  bool get _verified {
    final t = _chat?['type'] as Map<String, dynamic>?;
    final String tn = t?['@type']?.toString() ?? '';
    if (tn == 'chatTypePrivate') {
      final u = tgService.usersCache[t?['user_id'] ?? 0];
      final v = u?['verification'];
      if (v is Map<String, dynamic>) return v['is_verified'] == true;
      return u?['is_verified'] == true;
    }
    if (tn == 'chatTypeSupergroup') {
      final sg = tgService.supergroupsCache[t?['supergroup_id'] ?? 0];
      if (sg?['is_verified'] == true) return true;
      final v = sg?['verification'];
      if (v is Map<String, dynamic>) return v['is_verified'] == true;
    }
    return false;
  }

  /// Склонение возраста: год/года/лет.
  String _ageWord(int age) {
    if (age % 10 == 1 && age % 100 != 11) return 'год';
    final int d10 = age % 10;
    final int d100 = age % 100;
    if (d10 >= 2 && d10 <= 4 && !(d100 >= 12 && d100 <= 14)) return 'года';
    return 'лет';
  }

  /// Склонение «подписчик / подписчика / подписчиков».
  String _subsWord(int n) {
    final int d10 = n % 10;
    final int d100 = n % 100;
    if (d10 == 1 && d100 != 11) return 'подписчик';
    if (d10 >= 2 && d10 <= 4 && !(d100 >= 12 && d100 <= 14)) {
      return 'подписчика';
    }
    return 'подписчиков';
  }

  String get _subtitle {
    if (_isPrivate) {
      final sub = tgService.getChatSubtitle(_chat);
      return sub.isEmpty ? 'личный чат' : sub;
    }
    if (_isChannel) {
      final int sgId = (_chat?['type']?['supergroup_id'] ?? 0) as int;
      final username =
          tgService.supergroupsCache[sgId]?['username']?.toString() ?? '';
      return username.isEmpty ? 'частный канал' : 'публичный канал';
    }
    return 'группа';
  }

  @override
  void initState() {
    super.initState();
    final mf = _chat?['notification_settings']?['mute_for'];
    _muted = mf is int && mf > 0;
    tgService.requestChatMembers(widget.chatId);
    tgService.requestChatAdmins(widget.chatId);
    tgService.requestChatDocuments(widget.chatId);
    tgService.requestChatMedia(widget.chatId);
    if (_typeName == 'chatTypeSupergroup')
      tgService.requestSupergroupFull(widget.chatId);
    if (_isPrivate) {
      _tab = 'stories';
      tgService.requestChatStories(widget.chatId);
      tgService.requestUserFullInfo(((_chat?['type']?['user_id'] ?? 0) as int));
    }
    if (_isChannel) {
      _tab = 'stories';
      tgService.requestChatStories(widget.chatId);
    }
  }

  void _openCall(bool video) {
    Navigator.push(
      context,
      CupertinoPageRoute(
          builder: (_) => CallScreen(
              chatId: widget.chatId,
              title: widget.chatTitle,
              avatarPath: widget.avatarPath,
              isVideo: video)),
    );
  }

  void _soon(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    tgService.toggleChatMute(widget.chatId, _muted);
    _soon(_muted ? 'Уведомления выключены' : 'Уведомления включены');
  }

  void _openDiscussion() {
    final int? lid = tgService.getLinkedChatId(widget.chatId);
    if (lid == null || lid == 0) {
      tgService.requestSupergroupFull(widget.chatId);
      _soon('Загружаю чат обсуждения — откройте снова через пару секунд');
      return;
    }
    final chat = tgService.chats
        .cast<Map<String, dynamic>?>()
        .firstWhere((c) => c?['id'] == lid, orElse: () => null);
    final avatar = tgService
        .getFilePath(chat?['photo']?['small'] as Map<String, dynamic>?);
    Navigator.push(
      context,
      CupertinoPageRoute(
        builder: (_) => ChatScreen(
            chatId: lid,
            chatTitle: chat?['title']?.toString() ?? 'Обсуждение',
            avatarPath: avatar),
      ),
    );
  }

  void _leaveChannel() {
    final theme = VolnaThemeManager.instance.current;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: theme.isDark ? theme.surfaceBg : Colors.white,
        title: Text('Покинуть канал?',
            style:
                TextStyle(color: theme.isDark ? Colors.white : Colors.black87)),
        content: Text('Вы перестанете получать новые публикации канала.',
            style: TextStyle(
                color: theme.isDark ? Colors.white70 : Colors.black54)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена')),
          TextButton(
              onPressed: () {
                tgService.leaveChat(widget.chatId);
                Navigator.pop(context);
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Вы покинули канал')));
              },
              child: const Text('Покинуть',
                  style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
  }

  void _openMembers(bool adminOnly) {
    Navigator.push(
      context,
      CupertinoPageRoute(
        builder: (_) => MemberListScreen(
          chatId: widget.chatId,
          adminOnly: adminOnly,
          title: adminOnly
              ? 'Администраторы'
              : (_isChannel ? 'Подписчики' : 'Участники'),
        ),
      ),
    );
  }

  void _openSettings() {
    if (_isPrivate) {
      _soon('Редактирование личного чата недоступно');
      return;
    }
    Navigator.push(
      context,
      CupertinoPageRoute(
          builder: (_) => ChannelSettingsScreen(chatId: widget.chatId)),
    );
  }

  void _openMenu() {
    if (_isChannel) {
      _openChannelMenu();
      return;
    }
    ChatFloatingMenus.showChatOptionsMenu(
      context: context,
      tgService: tgService,
      chatId: widget.chatId,
      chatTitle: widget.chatTitle,
      onSearchTap: () =>
          _soon('Поиск доступен в самом чате: откройте его и нажмите лупу'),
      onWallpaperTap: () => Navigator.push(
          context, CupertinoPageRoute(builder: (_) => ChatSettingsScreen())),
    );
  }

  /// Меню канала как в Telegram: подарок, обсуждение, ярлык, выход.
  void _openChannelMenu() {
    final theme = VolnaThemeManager.instance.current;
    final Color textColor = theme.isDark ? Colors.white : Colors.black87;
    PopupMenuItem<String> item(String value, IconData icon, String label,
        {bool danger = false}) {
      return PopupMenuItem<String>(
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
          ],
        ),
      );
    }

    showMenu<String>(
      context: context,
      color: theme.isDark ? theme.surfaceBg : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.primary.withValues(alpha: 0.4)),
      ),
      position: const RelativeRect.fromLTRB(100, 88, 14, 0),
      items: [
        item('gift', Icons.card_giftcard, 'Отправить подарок'),
        item('disc', Icons.chat_bubble_outline, 'Просмотреть обсуждение'),
        item('pin', Icons.push_pin_outlined, 'Создать ярлык'),
        item('leave', Icons.logout, 'Покинуть канал', danger: true),
      ],
    ).then((val) {
      if (!mounted || val == null) return;
      if (val == 'gift') {
        _soon('Подарки Volna появятся в ближайших обновлениях');
      } else if (val == 'disc') {
        _openDiscussion();
      } else if (val == 'pin') {
        _soon('Ярлыки Volna появятся в ближайших обновлениях');
      } else if (val == 'leave') {
        _leaveChannel();
      }
    });
  }

  int _memberCount() {
    final t = _chat?['type'] as Map<String, dynamic>?;
    if (t?['@type'] == 'chatTypeSupergroup') {
      final int sgId = (t?['supergroup_id'] ?? 0) as int;
      final dynamic mc = tgService.supergroupFullCache[sgId]?['member_count'];
      if (mc is int && mc > 0) return mc;
    }
    if (tgService.membersCache.containsKey(widget.chatId)) {
      return tgService.membersCache[widget.chatId]!.length;
    }
    if (t?['@type'] == 'chatTypeBasicGroup') {
      return tgService.basicGroupsCache[(t?['basic_group_id'] ?? 0) as int]
              ?['member_count'] ??
          0;
    }
    return 0;
  }

  int _adminCount() => tgService.adminsCache[widget.chatId]?.length ?? 0;

  // ---------- UI ----------

  Widget _circleAction(
      VolnaThemePreset theme, IconData icon, VoidCallback onTap) {
    return TapScale(
      scale: 0.84,
      onTap: onTap,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.22),
            shape: BoxShape.circle),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }

  Widget _headerButton(
      VolnaThemePreset theme, IconData icon, String label, VoidCallback onTap) {
    return TapScale(
      scale: 0.9,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(icon, color: Colors.white, size: 26),
          ),
          const SizedBox(height: 6),
          Text(label,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }

  List<Widget> _headerButtons() {
    if (_isPrivate) {
      return [
        _headerButton(VolnaThemeManager.instance.current,
            Icons.chat_bubble_outline, 'Чат', () => Navigator.pop(context)),
        _headerButton(
            VolnaThemeManager.instance.current,
            _muted ? Icons.notifications_off : Icons.notifications_active,
            'Звук',
            _toggleMute),
        _headerButton(VolnaThemeManager.instance.current, Icons.call, 'Звонок',
            () => _openCall(false)),
        _headerButton(
            VolnaThemeManager.instance.current,
            Icons.card_giftcard,
            'Подарок',
            () => _soon('Подарки Volna появятся в ближайших обновлениях')),
      ];
    }
    return [
      _headerButton(VolnaThemeManager.instance.current, Icons.call, 'Звонок',
          () => _openCall(false)),
      _headerButton(
          VolnaThemeManager.instance.current,
          _muted ? Icons.notifications_off : Icons.notifications_active,
          'Звук',
          _toggleMute),
      _headerButton(
          VolnaThemeManager.instance.current,
          Icons.search,
          'Поиск',
          () => _soon(
              'Поиск доступен в самом чате: откройте его и нажмите лупу')),
      _headerButton(VolnaThemeManager.instance.current, Icons.more_horiz,
          'Меню', _openMenu),
    ];
  }

  /// Широкая кнопка-пилюля шапки канала в стиле Telegram.
  Widget _channelPill(
      VolnaThemePreset theme, IconData icon, String label, VoidCallback onTap) {
    return TapScale(
      scale: 0.94,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 24),
            const SizedBox(height: 4),
            Text(label,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  /// Шапка канала в стиле Telegram: размытый фон аватара,
  /// аватар, название, «N подписчиков» и три кнопки.
  Widget _buildChannelHeader(VolnaThemePreset theme) {
    final path = widget.avatarPath ??
        tgService
            .getFilePath(_chat?['photo']?['small'] as Map<String, dynamic>?);
    final int count = _memberCount();
    final String subtitle =
        count > 0 ? '$count ${_subsWord(count)}' : _subtitle;
    Widget bg;
    if (path != null) {
      bg = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Image.file(
          File(path),
          fit: BoxFit.cover,
          color: Colors.black.withValues(alpha: 0.25),
          colorBlendMode: BlendMode.darken,
          errorBuilder: (_, __, ___) => _channelGradient(theme),
        ),
      );
    } else {
      bg = _channelGradient(theme);
    }
    return Stack(
      children: [
        Positioned.fill(child: bg),
        Positioned.fill(
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.transparent,
                  theme.scaffoldBg.withValues(alpha: 0.85),
                ],
                stops: const [0.0, 0.62, 1.0],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                10, MediaQuery.of(context).padding.top + 6, 10, 12),
            child: Column(
              children: [
                Row(children: [
                  _circleAction(
                      theme, Icons.arrow_back, () => Navigator.pop(context)),
                  const Spacer(),
                  _circleAction(theme, Icons.more_vert, _openMenu),
                ]),
                const Spacer(),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _openAvatarTap,
                  child: _buildAvatar(theme),
                ),
                const SizedBox(height: 10),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                    child: Text(
                      widget.chatTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (_verified) ...[
                    const SizedBox(width: 6),
                    const Icon(Icons.verified,
                        size: 20, color: Color(0xFF4FC3F7)),
                  ],
                ]),
                const SizedBox(height: 3),
                Text(subtitle,
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 14)),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _channelPill(
                        theme,
                        _muted
                            ? Icons.notifications_off
                            : Icons.notifications_active,
                        'Звук',
                        _toggleMute),
                    _channelPill(theme, Icons.chat_bubble_outline, 'Обсуждение',
                        _openDiscussion),
                    _channelPill(
                        theme, Icons.logout, 'Покинуть', _leaveChannel),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _channelGradient(VolnaThemePreset theme) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [theme.primary, theme.primary.withValues(alpha: 0.55)],
        ),
      ),
    );
  }

  Widget _buildAvatar(VolnaThemePreset theme) {
    final path = widget.avatarPath ??
        tgService
            .getFilePath(_chat?['photo']?['small'] as Map<String, dynamic>?);
    return Hero(
      tag: 'avatar_${widget.chatId}',
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.9), shape: BoxShape.circle),
        child: path != null
            ? ClipOval(
                child: Image.file(
                  File(path),
                  width: 116,
                  height: 116,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => CircleAvatar(
                    radius: 58,
                    backgroundColor: theme.primary.withValues(alpha: 0.4),
                    child: Text(
                      widget.chatTitle.isNotEmpty
                          ? widget.chatTitle[0].toUpperCase()
                          : '?',
                      style: const TextStyle(fontSize: 40, color: Colors.white),
                    ),
                  ),
                ),
              )
            : CircleAvatar(
                radius: 58,
                backgroundColor: theme.primary.withValues(alpha: 0.4),
                child: Text(
                  widget.chatTitle.isNotEmpty
                      ? widget.chatTitle[0].toUpperCase()
                      : '?',
                  style: const TextStyle(fontSize: 40, color: Colors.white),
                ),
              ),
      ),
    );
  }

  Widget _buildHeader(VolnaThemePreset theme) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            theme.primary.withValues(alpha: 0.55),
            theme.primary.withValues(alpha: 0.25),
            theme.scaffoldBg,
          ],
        ),
      ),
      padding: EdgeInsets.fromLTRB(
          10, MediaQuery.of(context).padding.top + 6, 10, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _circleAction(
                  theme, Icons.arrow_back, () => Navigator.pop(context)),
              const Spacer(),
              _circleAction(theme, Icons.edit_outlined, _openSettings),
              const SizedBox(width: 8),
              _circleAction(theme, Icons.more_vert, _openMenu),
            ],
          ),
          const SizedBox(height: 10),
          if (tgService.blockedByPeerChatIds.contains(widget.chatId))
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.person, color: Colors.white, size: 44),
            )
          else
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _openAvatarTap,
              child: _buildAvatar(theme),
            ),
          const SizedBox(height: 10),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  widget.chatTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold),
                ),
              ),
              if (_verified) ...[
                const SizedBox(width: 6),
                const Icon(Icons.verified, size: 20, color: Color(0xFF4FC3F7)),
              ],
            ],
          ),
          const SizedBox(height: 3),
          Text(
              tgService.blockedByPeerChatIds.contains(widget.chatId)
                  ? 'был(а) давно'
                  : _subtitle,
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8), fontSize: 14)),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: _headerButtons(),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(VolnaThemePreset theme, IconData icon, String title,
      {Widget? trailing,
      VoidCallback? onTap,
      Color? iconColorOverride,
      Color? textColorOverride}) {
    final textColor =
        textColorOverride ?? (theme.isDark ? Colors.white : Colors.black87);
    final iconColor =
        iconColorOverride ?? (theme.isDark ? Colors.white70 : Colors.black54);
    return ListTile(
      leading: Icon(icon, color: iconColor),
      title: Text(title, style: TextStyle(color: textColor, fontSize: 15.5)),
      trailing: trailing ??
          (onTap != null ? const Icon(Icons.chevron_right, size: 22) : null),
      onTap: onTap,
    );
  }

  /// Строка карточки в стиле Telegram: значение + серая подпись снизу.
  Widget _infoValueRow(
      VolnaThemePreset theme, IconData icon, String value, String label,
      {VoidCallback? onTap, int maxLines = 6}) {
    final textColor = theme.isDark ? Colors.white : Colors.black87;
    final labelColor = theme.isDark ? Colors.white54 : Colors.black45;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: theme.primary, size: 24),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value,
                      maxLines: maxLines,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: textColor, fontSize: 15.5)),
                  const SizedBox(height: 2),
                  Text(label,
                      style: TextStyle(color: labelColor, fontSize: 13)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cardDivider(Color color) =>
      Divider(height: 1, color: color, indent: 60);

  /// Миниатюра: наименьший доступный размер фото.
  Map<String, dynamic>? _smallestSize(List<dynamic> sizes) {
    Map<String, dynamic>? best;
    int bestArea = 1 << 60;
    for (final raw in sizes) {
      final m = raw as Map<String, dynamic>?;
      if (m == null) continue;
      final int w = (m['width'] ?? 0) as int;
      final int h = (m['height'] ?? 0) as int;
      if (w <= 0 || h <= 0) continue;
      final int area = w * h;
      if (area < bestArea) {
        bestArea = area;
        best = m;
      }
    }
    return best;
  }

  /// Самый крупный размер фото (для просмотра по тапу).
  Map<String, dynamic>? _largestSize(List<dynamic> sizes) {
    Map<String, dynamic>? best;
    int bestArea = 0;
    for (final raw in sizes) {
      final m = raw as Map<String, dynamic>?;
      if (m == null) continue;
      final int w = (m['width'] ?? 0) as int;
      final int h = (m['height'] ?? 0) as int;
      final int area = w * h;
      if (area > bestArea) {
        bestArea = area;
        best = m;
      }
    }
    return best;
  }

  /// Все ссылки из сообщения: entities, превью и запасной regex.
  List<String> _urlsOf(Map<String, dynamic> msg) {
    final c = msg['content'] as Map<String, dynamic>?;
    final String bodyText = (c?['text']?['text']?.toString() ?? '').trim();
    String capText = '';
    if (c?['caption'] is Map<String, dynamic>) {
      capText = (c?['caption']['text']?.toString() ?? '').trim();
    }
    final String text =
        [bodyText, capText].where((x) => x.isNotEmpty).join('\n');
    final out = <String>[];
    final List<dynamic> entities = c?['text']?['entities'] as List<dynamic>? ??
        c?['caption']?['entities'] as List<dynamic>? ??
        const [];
    for (final e in entities) {
      final em = e as Map<String, dynamic>?;
      final String tn = (em?['type']?['@type'] ?? '').toString();
      if (tn == 'textEntityTypeUrl' && bodyText.isNotEmpty) {
        final int off = (em?['offset'] ?? 0) as int;
        final int len = (em?['length'] ?? 0) as int;
        if (off >= 0 && off + len <= bodyText.length) {
          out.add(bodyText.substring(off, off + len).trim());
        }
      } else if (tn == 'textEntityTypeTextUrl') {
        final String u = em?['type']?['url']?.toString() ?? '';
        if (u.startsWith('http')) out.add(u);
      }
    }
    final String wp = c?['web_page']?['url']?.toString() ?? '';
    if (wp.startsWith('http')) out.add(wp);
    out.addAll(RegExp(r'https?://[^\s<>"\)]+')
        .allMatches(text)
        .map((m) => m.group(0)!));
    final List<String> seen = [];
    for (final u in out) {
      if (u.startsWith('http') && !seen.contains(u)) seen.add(u);
    }
    return seen;
  }

  /// Время в формате m:ss.
  String _fmtSec(int secs) {
    final m = secs ~/ 60;
    final r = secs % 60;
    return '$m:${r.toString().padLeft(2, '0')}';
  }

  void _openProfileLink(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ссылка: $url')));
    }
  }

  // Тап по аватару: у человека — все фото профиля, у групп/каналов — медиа
  void _openAvatarTap() {
    final int uid = ((_chat?['type']?['user_id'] ?? 0) as int);
    if (uid > 0) {
      _openProfilePhotos();
      return;
    }
    setState(() => _tab = 'media');
  }

  void _openProfilePhotos() {
    final int uid = ((_chat?['type']?['user_id'] ?? 0) as int);
    if (uid <= 0) return;
    Navigator.push(
        context,
        CupertinoPageRoute(
            builder: (_) =>
                ProfilePhotosScreen(userId: uid, title: widget.chatTitle)));
  }

  void _editContact() {
    final int uid = ((_chat?['type']?['user_id'] ?? 0) as int);
    if (uid <= 0) return;
    final user = tgService.usersCache[uid];
    final nameCtrl =
        TextEditingController(text: (user?['first_name'] ?? '').toString());
    final lastCtrl =
        TextEditingController(text: (user?['last_name'] ?? '').toString());
    final phoneCtrl =
        TextEditingController(text: (user?['phone_number'] ?? '').toString());
    final theme = VolnaThemeManager.instance.current;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: theme.isDark ? theme.surfaceBg : Colors.white,
        title: Text('Редактировать контакт',
            style:
                TextStyle(color: theme.isDark ? Colors.white : Colors.black87)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Имя')),
            const SizedBox(height: 8),
            TextField(
                controller: lastCtrl,
                decoration: const InputDecoration(labelText: 'Фамилия')),
            const SizedBox(height: 8),
            TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Телефон')),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена')),
          TextButton(
              onPressed: () {
                final String first = nameCtrl.text.trim();
                if (first.isEmpty) return;
                tgService.editContact(
                    first, lastCtrl.text.trim(), phoneCtrl.text.trim(), uid);
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Контакт обновлён')));
              },
              child: const Text('Сохранить')),
        ],
      ),
    );
  }

  void _removeContact() {
    final int uid = ((_chat?['type']?['user_id'] ?? 0) as int);
    if (uid <= 0) return;
    final theme = VolnaThemeManager.instance.current;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: theme.isDark ? theme.surfaceBg : Colors.white,
        title: Text('Удалить контакт?',
            style:
                TextStyle(color: theme.isDark ? Colors.white : Colors.black87)),
        content: Text('Контакт будет удалён из списка контактов Telegram.',
            style: TextStyle(
                color: theme.isDark ? Colors.white70 : Colors.black54)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Отмена')),
          TextButton(
              onPressed: () {
                tgService.removeContact(uid);
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Контакт удалён')));
              },
              child:
                  Text('Удалить', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );
  }

  Widget _buildInfoCard(VolnaThemePreset theme) {
    final cardColor = theme.isDark ? theme.surfaceBg : Colors.white;
    if (_isPrivate) {
      final int uid = ((_chat?['type']?['user_id'] ?? 0) as int);
      final user = tgService.usersCache[uid];
      final full = tgService.userFullCache[uid];
      final String phone = (user?['phone_number']?.toString() ?? '');
      final String bio = tdPlainText(full?['bio']);
      final dynamic bd = full?['birthdate'];
      String? bdText;
      if (bd is Map<String, dynamic>) {
        final int day = (bd['day'] ?? 0) as int;
        final int mon = (bd['month'] ?? 0) as int;
        final int year = (bd['year'] ?? 0) as int;
        if (day > 0 && mon > 0 && year > 0) {
          const months = [
            '',
            'янв.',
            'февр.',
            'марта',
            'апр.',
            'мая',
            'июня',
            'июля',
            'авг.',
            'сент.',
            'окт.',
            'нояб.',
            'дек.'
          ];
          final DateTime now = DateTime.now();
          int age = now.year - year;
          if (now.month < mon || (now.month == mon && now.day < day)) age--;
          if (age < 0) age = 0;
          bdText = '$day ${months[mon]} $year (${_ageWord(age)})';
        }
      }
      final Color dividerColor = theme.isDark ? Colors.white12 : Colors.black12;
      // Если юзер заблокировал НАС: фото и телефон скрыты
      final bool blockedMe =
          tgService.blockedByPeerChatIds.contains(widget.chatId);
      final bool iBlocked = tgService.blockedChatIds.contains(widget.chatId);
      // Ссылка на профиль: usernames -> active_usernames
      final List<dynamic> activeNames =
          (user?['usernames']?['active_usernames'] as List<dynamic>? ?? []);
      final String username =
          activeNames.isNotEmpty ? activeNames.first.toString() : '';
      return Column(
        children: [
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06), blurRadius: 10)
              ],
            ),
            child: Column(children: [
              if (phone.isNotEmpty && !blockedMe) ...[
                _infoValueRow(theme, Icons.phone_outlined,
                    phone.startsWith('+') ? phone : '+$phone', 'Телефон'),
                _cardDivider(dividerColor),
              ],
              if (bio.isNotEmpty) ...[
                _infoValueRow(theme, Icons.chat_bubble_outline, bio, 'О себе'),
                _cardDivider(dividerColor),
              ],
              if (bdText != null) ...[
                _infoValueRow(
                    theme, Icons.cake_outlined, bdText, 'День рождения'),
                _cardDivider(dividerColor),
              ],
              if (username.isNotEmpty) ...[
                _infoValueRow(theme, Icons.alternate_email, '@$username',
                    'Имя пользователя',
                    onTap: () => _openProfileLink('https://t.me/$username')),
                _cardDivider(dividerColor),
              ],
              if (uid > 0 && tgService.firstSeenDate(uid).isNotEmpty)
                _infoValueRow(theme, Icons.waves_outlined,
                    tgService.firstSeenDate(uid), 'В Волне с'),
            ]),
          ),
          if (uid > 0)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 10)
                ],
              ),
              child: Column(children: [
                _infoRow(theme, Icons.person_add_alt_1_outlined,
                    'Редактировать контакт',
                    onTap: _editContact),
                _cardDivider(dividerColor),
                _infoRow(theme, Icons.person_remove_outlined, 'Удалить контакт',
                    onTap: _removeContact),
                _cardDivider(dividerColor),
                _infoRow(
                  theme,
                  iBlocked ? Icons.lock_open_outlined : Icons.block_outlined,
                  iBlocked ? 'Разблокировать' : 'Заблокировать',
                  onTap: () {
                    tgService.setMessageSenderBlocked(uid, !iBlocked);
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(iBlocked
                            ? 'Пользователь разблокирован'
                            : 'Пользователь добавлен в чёрный список')));
                  },
                  trailing: null,
                  iconColorOverride:
                      iBlocked ? theme.primary : Colors.redAccent,
                  textColorOverride:
                      iBlocked ? theme.primary : Colors.redAccent,
                ),
              ]),
            ),
        ],
      );
    }
    final int count = _memberCount();
    final int admins = _adminCount();
    final String peopleLabel = _isChannel ? 'Подписчики' : 'Участники';
    final String settingsLabel =
        _isChannel ? 'Настройки канала' : 'Настройки группы';
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 10)
        ],
      ),
      child: Column(
        children: [
          _infoRow(theme, Icons.people_outline, peopleLabel,
              trailing: count > 0
                  ? Text('$count',
                      style: TextStyle(
                          color: theme.primary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600))
                  : null,
              onTap: () => _openMembers(false)),
          Divider(
              height: 1,
              color: theme.isDark ? Colors.white12 : Colors.black12,
              indent: 60),
          _infoRow(theme, Icons.shield_outlined, 'Администраторы',
              trailing: admins > 0
                  ? Text('$admins',
                      style: TextStyle(
                          color: theme.primary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600))
                  : null,
              onTap: () => _openMembers(true)),
          Divider(
              height: 1,
              color: theme.isDark ? Colors.white12 : Colors.black12,
              indent: 60),
          _infoRow(theme, Icons.tune, settingsLabel, onTap: _openSettings),
        ],
      ),
    );
  }

  Widget _tabBtn(VolnaThemePreset theme, String label, String value) {
    final bool active = _tab == value;
    return GestureDetector(
      onTap: () {
        setState(() => _tab = value);
        if (value == 'files') tgService.requestChatDocuments(widget.chatId);
        if (value == 'media') tgService.requestChatMedia(widget.chatId);
        if (value == 'links') tgService.requestChatLinks(widget.chatId);
        if (value == 'audio') tgService.requestChatAudio(widget.chatId);
        if (value == 'stories') tgService.requestChatStories(widget.chatId);
        if (value == 'polls') tgService.requestChatPolls(widget.chatId);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? theme.primary.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active
                ? theme.primary
                : (theme.isDark ? Colors.white54 : Colors.black54),
            fontWeight: active ? FontWeight.bold : FontWeight.normal,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  Widget _buildTabBar(VolnaThemePreset theme) {
    final List<(String, String)> tabs = _isPrivate
        ? const [
            ('Публикации', 'stories'),
            ('Медиа', 'media'),
            ('Ссылки', 'links'),
            ('Музыка', 'audio'),
            ('Файлы', 'files'),
          ]
        : (_isChannel
            ? const [
                ('Публикации', 'stories'),
                ('Медиа', 'media'),
                ('Файлы', 'files'),
                ('Ссылки', 'links'),
                ('Опросы', 'polls'),
              ]
            : const [
                ('Файлы', 'files'),
                ('Медиа', 'media'),
              ]);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: theme.isDark ? theme.surfaceBg : Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06), blurRadius: 8)
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (label, value) in tabs) _tabBtn(theme, label, value),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _fmtSize(int bytes) {
    if (bytes <= 0) return '';
    final double mb = bytes / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1).replaceAll('.', ',')} MB';
    return '${(bytes / 1024).round()} KB';
  }

  String _fmtDate(int? epochSec) {
    if (epochSec == null) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(epochSec * 1000);
    return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${(d.year % 100).toString().padLeft(2, '0')} в ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  Widget _buildFilesList(VolnaThemePreset theme) {
    final files = tgService.chatDocFiles[widget.chatId] ?? [];
    if (files.isEmpty) {
      return Center(
        child: Text(
            tgService.searchErrors['docs_${widget.chatId}'] ??
                'Пока нет файлов',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: tgService.searchErrors['docs_${widget.chatId}'] != null
                    ? (theme.isDark ? Colors.redAccent : Colors.red)
                    : (theme.isDark ? Colors.white54 : Colors.black45),
                fontSize: 13.5)),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      itemCount: files.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (_, i) {
        final msg = files[i];
        final doc = msg['content']?['document'] as Map<String, dynamic>?;
        final String name = doc?['file_name']?.toString() ?? 'Файл';
        final int size = (doc?['file']?['size'] ?? 0) as int;
        final path =
            tgService.getFilePath(doc?['file'] as Map<String, dynamic>?);
        return Container(
          decoration: BoxDecoration(
            color: theme.isDark ? theme.surfaceBg : Colors.white,
            borderRadius: BorderRadius.circular(18),
          ),
          child: ListTile(
            leading: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                  color: const Color(0xFF34C759).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.insert_drive_file_rounded,
                  color: Color(0xFF34C759)),
            ),
            title: Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: theme.isDark ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.w600)),
            subtitle: Text(
                '${_fmtSize(size)}, ${_fmtDate(msg['date'] as int?)}',
                style: TextStyle(
                    color: theme.isDark ? Colors.white54 : Colors.black45,
                    fontSize: 12.5)),
            trailing: Icon(path != null ? Icons.download_done : Icons.download,
                color: theme.primary),
            onTap: () {
              if (path != null) {
                _soon('Файл уже скачан: $name');
              } else {
                tgService.getFilePath(doc?['file'] as Map<String, dynamic>?);
                _soon('Скачивание началось — файл появится здесь');
              }
            },
          ),
        );
      },
    );
  }

  Widget _buildMediaGrid(VolnaThemePreset theme) {
    final media = tgService.chatMediaFiles[widget.chatId] ?? [];
    if (media.isEmpty) {
      return Center(
        child: Text(
            tgService.searchErrors['media_${widget.chatId}'] ??
                'Пока нет медиа',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: tgService.searchErrors['media_${widget.chatId}'] != null
                    ? (theme.isDark ? Colors.redAccent : Colors.red)
                    : (theme.isDark ? Colors.white54 : Colors.black45),
                fontSize: 13.5)),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(4),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 2,
        crossAxisSpacing: 2,
      ),
      itemCount: media.length,
      itemBuilder: (_, i) {
        final c = media[i]['content'] as Map<String, dynamic>?;
        final kind = c?['@type']?.toString() ?? '';
        if (kind == 'messagePhoto') {
          final sizes = c?['photo']?['sizes'] as List<dynamic>? ?? [];
          final path = sizes.isNotEmpty
              ? tgService
                  .getFilePath(sizes.last['photo'] as Map<String, dynamic>?)
              : null;
          return GestureDetector(
            onTap: path != null
                ? () => Navigator.push(
                    context,
                    CupertinoPageRoute(
                        builder: (_) => ProfileImageViewer(imagePath: path)))
                : null,
            child: path != null
                ? Image.file(File(path), fit: BoxFit.cover)
                : Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: theme.primary)),
          );
        }
        final Map<String, dynamic>? vid = kind == 'messageVideo'
            ? (c?['video'] as Map<String, dynamic>?)
            : (c?['video_note'] as Map<String, dynamic>?);
        final int dur = (vid?['duration'] ?? 0) as int;
        final String? thumb = tgService.getFilePath(
            vid?['thumbnail']?['thumbnail'] as Map<String, dynamic>?);
        return Stack(
          fit: StackFit.expand,
          children: [
            thumb != null
                ? Image.file(File(thumb), fit: BoxFit.cover)
                : Container(
                    color: theme.isDark ? theme.surfaceBg : Colors.black12),
            const Center(
                child: Icon(Icons.play_circle_fill,
                    color: Colors.white70, size: 30)),
            Positioned(
              left: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(_fmtSec(dur),
                    style: const TextStyle(color: Colors.white, fontSize: 11)),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Сетка публикаций (историй) — как вкладка «Публикации» в Telegram.
  Widget _buildStoriesGrid(VolnaThemePreset theme) {
    final stories = tgService.chatStoriesCache[widget.chatId] ?? const [];
    if (stories.isEmpty) {
      final String? err = tgService.chatStoriesError[widget.chatId];
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(err ?? 'Публикаций пока нет',
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: err != null
                      ? (theme.isDark ? Colors.redAccent : Colors.red)
                      : (theme.isDark ? Colors.white54 : Colors.black45),
                  fontSize: 13.5)),
          if (err != null)
            TextButton(
                onPressed: () => tgService.retryChatStories(widget.chatId),
                child: const Text('Повторить попытку')),
        ]),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.all(4),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 3,
        crossAxisSpacing: 3,
      ),
      itemCount: stories.length,
      itemBuilder: (_, i) {
        final st = stories[i] as Map<String, dynamic>;
        final content = st['content'] as Map<String, dynamic>?;
        final String kind = content?['@type']?.toString() ?? '';
        if (kind == 'storyContentPhoto') {
          final sizes = content?['photo']?['sizes'] as List<dynamic>? ?? [];
          final small = _smallestSize(sizes);
          final String? thumb = small != null
              ? tgService.getFilePath(small['photo'] as Map<String, dynamic>?)
              : null;
          return GestureDetector(
            onTap: () {
              final big = _largestSize(sizes);
              final String? full = big != null
                  ? tgService.getFilePath(big['photo'] as Map<String, dynamic>?)
                  : null;
              if (full != null) {
                Navigator.push(
                    context,
                    CupertinoPageRoute(
                        builder: (_) => ProfileImageViewer(imagePath: full)));
              } else {
                _soon('Загружаю публикацию…');
              }
            },
            child: thumb != null
                ? Image.file(File(thumb), fit: BoxFit.cover)
                : Container(
                    color: theme.isDark ? theme.surfaceBg : Colors.black12,
                    child: Center(
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: theme.primary))),
          );
        }
        // Видео-история: превью + значок проигрывания
        final String? thumb = tgService.getFilePath(content?['video']
            ?['thumbnail']?['thumbnail'] as Map<String, dynamic>?);
        return GestureDetector(
          onTap: () {
            final String? path = tgService
                .getFilePath(content?['video'] as Map<String, dynamic>?);
            if (path != null) {
              Navigator.push(
                  context,
                  CupertinoPageRoute(
                      builder: (_) => StoryVideoScreen(
                          path: path, title: widget.chatTitle)));
            } else {
              _soon('Загружаю публикацию…');
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              thumb != null
                  ? Image.file(File(thumb), fit: BoxFit.cover)
                  : Container(
                      color: theme.isDark ? theme.surfaceBg : Colors.black12),
              const Center(
                  child: Icon(Icons.play_circle_fill,
                      color: Colors.white70, size: 30)),
            ],
          ),
        );
      },
    );
  }

  /// Вкладка «Ссылки»: все ссылки из сообщений чата.
  Widget _buildLinksList(VolnaThemePreset theme) {
    final msgs = tgService.chatLinkFiles[widget.chatId] ?? const [];
    final List<Map<String, String>> links = [];
    for (final m in msgs) {
      final Map<String, dynamic> msg = m as Map<String, dynamic>;
      for (final u in _urlsOf(msg)) {
        if (links.any((x) => x['url'] == u)) continue;
        links.add({'url': u, 'date': _fmtDate(msg['date'] as int?)});
      }
    }
    if (links.isEmpty) {
      return Center(
        child: Text(
            tgService.searchErrors['links_${widget.chatId}'] ??
                'Ссылок пока нет',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: tgService.searchErrors['links_${widget.chatId}'] != null
                    ? (theme.isDark ? Colors.redAccent : Colors.red)
                    : (theme.isDark ? Colors.white54 : Colors.black45),
                fontSize: 13.5)),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      itemCount: links.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (_, i) {
        final l = links[i];
        return Container(
          decoration: BoxDecoration(
            color: theme.isDark ? theme.surfaceBg : Colors.white,
            borderRadius: BorderRadius.circular(18),
          ),
          child: ListTile(
            leading: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                  color: theme.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12)),
              child: Icon(Icons.link_rounded, color: theme.primary),
            ),
            title: Text(l['url']!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: theme.primary, fontWeight: FontWeight.w600)),
            subtitle: Text(l['date']!,
                style: TextStyle(
                    color: theme.isDark ? Colors.white54 : Colors.black45,
                    fontSize: 12.5)),
            onTap: () => _openProfileLink(l['url']!),
          ),
        );
      },
    );
  }

  /// Вкладка «Музыка»: аудио, отправленные в чат (как в Telegram).
  Widget _buildAudioList(VolnaThemePreset theme) {
    final msgs = tgService.chatAudioFiles[widget.chatId] ?? const [];
    if (msgs.isEmpty) {
      return Center(
        child: Text(
            tgService.searchErrors['audio_${widget.chatId}'] ??
                'Музыки пока нет',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: tgService.searchErrors['audio_${widget.chatId}'] != null
                    ? (theme.isDark ? Colors.redAccent : Colors.red)
                    : (theme.isDark ? Colors.white54 : Colors.black45),
                fontSize: 13.5)),
      );
    }
    return ListenableBuilder(
      listenable: GlobalPlayback.instance,
      builder: (context, _) {
        final gp = GlobalPlayback.instance;
        return ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          itemCount: msgs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 6),
          itemBuilder: (_, i) {
            final Map<String, dynamic> msg = msgs[i] as Map<String, dynamic>;
            final aud = msg['content']?['audio'] as Map<String, dynamic>?;
            final String rawTitle = aud?['title']?.toString() ?? '';
            final String title = rawTitle.isNotEmpty
                ? rawTitle
                : (aud?['file_name']?.toString() ?? 'Аудиозапись');
            final String artist = aud?['performer']?.toString() ?? '';
            final String? path =
                tgService.getFilePath(aud?['file'] as Map<String, dynamic>?);
            final String? cover = tgService.getFilePath(
                aud?['album_cover_thumbnail']?['thumbnail']
                    as Map<String, dynamic>?);
            final int dur = (aud?['duration'] ?? 0) as int;
            final int mId = (msg['id'] is int)
                ? msg['id'] as int
                : int.tryParse('${msg['id'] ?? ''}') ?? 0;
            final bool isThis =
                gp.currentPath != null && gp.currentPath == path;
            return Container(
              decoration: BoxDecoration(
                color: theme.isDark ? theme.surfaceBg : Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: ListTile(
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: theme.primary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(9),
                    image: (cover != null && cover.isNotEmpty)
                        ? DecorationImage(
                            image: FileImage(File(cover)), fit: BoxFit.cover)
                        : null,
                  ),
                  child: (cover == null || cover.isEmpty)
                      ? Icon(Icons.music_note_rounded,
                          size: 20, color: theme.primary)
                      : null,
                ),
                title: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: theme.isDark ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.w600)),
                subtitle: Text(artist.isNotEmpty ? artist : _fmtSec(dur),
                    style: TextStyle(
                        color: theme.isDark ? Colors.white54 : Colors.black45,
                        fontSize: 12.5)),
                trailing: path == null
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: theme.primary))
                    : Icon(
                        isThis && gp.playing
                            ? Icons.pause_circle_outline
                            : Icons.play_circle_outline,
                        color: theme.primary,
                        size: 28),
                onTap: () {
                  if (path == null) {
                    tgService
                        .getFilePath(aud?['file'] as Map<String, dynamic>?);
                    _soon('Скачиваю трек — он скоро появится');
                    return;
                  }
                  GlobalPlayback.instance.play(path,
                      chatId: widget.chatId,
                      messageId: mId,
                      kind: 'audio',
                      title: title);
                },
              ),
            );
          },
        );
      },
    );
  }

  /// Склонение «голос / голоса / голосов».
  String _votesWord(int n) {
    final int d10 = n % 10;
    final int d100 = n % 100;
    if (d10 == 1 && d100 != 11) return 'голос';
    if (d10 >= 2 && d10 <= 4 && !(d100 >= 12 && d100 <= 14)) return 'голоса';
    return 'голосов';
  }

  /// Один вариант опроса с процентами и полосой.
  Widget _pollOption(
      VolnaThemePreset theme, Map<String, dynamic>? opt, int total) {
    final String text = tdPlainText(opt?['text']);
    final dynamic vc = opt?['voter_count'] ?? 0;
    final int votes = vc is int ? vc : (int.tryParse('$vc') ?? 0);
    double frac = total > 0 ? votes / total : 0;
    final dynamic vp = opt?['vote_percentage'];
    if (vp is int && vp > 0) frac = vp / 100;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
            child: Text(text,
                style: TextStyle(
                    color: theme.isDark ? Colors.white : Colors.black87,
                    fontSize: 14.5)),
          ),
          const SizedBox(width: 8),
          Text('${(frac * 100).round()}%',
              style: TextStyle(
                  color: theme.primary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: frac.clamp(0.0, 1.0),
            minHeight: 5,
            backgroundColor: theme.isDark ? Colors.white12 : Colors.black12,
            valueColor: AlwaysStoppedAnimation(theme.primary),
          ),
        ),
      ],
    );
  }

  /// Список опросов канала (вкладка «Опросы»).
  Widget _buildPollsList(VolnaThemePreset theme) {
    final polls = tgService.chatPollFiles[widget.chatId] ?? const [];
    if (polls.isEmpty) {
      return Center(
        child: Text(
            tgService.searchErrors['polls_${widget.chatId}'] ??
                'Опросов пока нет',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: tgService.searchErrors['polls_${widget.chatId}'] != null
                    ? (theme.isDark ? Colors.redAccent : Colors.red)
                    : (theme.isDark ? Colors.white54 : Colors.black45),
                fontSize: 13.5)),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      itemCount: polls.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final msg = polls[i];
        final poll = msg['content']?['poll'] as Map<String, dynamic>?;
        if (poll == null) return const SizedBox.shrink();
        final String question = tdPlainText(poll['question']);
        final int total = (poll['total_voter_count'] ?? 0) as int;
        final options = (poll['options'] as List<dynamic>? ?? []);
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            color: theme.isDark ? theme.surfaceBg : Colors.white,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.poll_outlined, size: 18, color: theme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(question,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: theme.isDark ? Colors.white : Colors.black87,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600)),
                ),
              ]),
              const SizedBox(height: 10),
              for (final raw in options) ...[
                _pollOption(theme, raw as Map<String, dynamic>?, total),
                const SizedBox(height: 8),
              ],
              Text('$total ${_votesWord(total)}',
                  style: TextStyle(
                      color: theme.isDark ? Colors.white54 : Colors.black45,
                      fontSize: 12.5)),
            ],
          ),
        );
      },
    );
  }

  Widget _tabContent(VolnaThemePreset theme) {
    switch (_tab) {
      case 'media':
        return _buildMediaGrid(theme);
      case 'links':
        return _buildLinksList(theme);
      case 'audio':
        return _buildAudioList(theme);
      case 'stories':
        return _buildStoriesGrid(theme);
      case 'polls':
        return _buildPollsList(theme);
      default:
        return _buildFilesList(theme);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tgService,
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        return Scaffold(
          backgroundColor: theme.scaffoldBg,
          body: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              final double th = (_isChannel ? 410 : 330) - 120;
              final bool collapsed = n.metrics.pixels >= th;
              if (collapsed != _barTitleVisible) {
                setState(() => _barTitleVisible = collapsed);
              }
              return false;
            },
            child: NestedScrollView(
              headerSliverBuilder: (_, __) => [
                SliverAppBar(
                  pinned: true,
                  expandedHeight: _isChannel ? 410 : 330,
                  // Стеклянный бар: полупрозрачный фон, без тени и подсветки
                  backgroundColor: theme.scaffoldBg.withValues(alpha: 0.88),
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  scrolledUnderElevation: 0,
                  automaticallyImplyLeading: false,
                  titleSpacing: 8,
                  leading: _barTitleVisible
                      ? IconButton(
                          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                          onPressed: () => Navigator.pop(context))
                      : null,
                  actions: [
                    if (_barTitleVisible)
                      IconButton(
                          icon: const Icon(Icons.more_vert),
                          onPressed: _openMenu),
                  ],
                  title: _barTitleVisible
                      ? Text(
                          widget.chatTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16.5),
                        )
                      : const SizedBox.shrink(),
                  flexibleSpace: FlexibleSpaceBar(
                      background: _isChannel
                          ? _buildChannelHeader(theme)
                          : _buildHeader(theme)),
                ),
              ],
              body: Column(
                children: [
                  if (!_isChannel) _buildInfoCard(theme),
                  _buildTabBar(theme),
                  Expanded(child: _tabContent(theme)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Полноэкранный просмотр видео-истории из профиля.
class StoryVideoScreen extends StatefulWidget {
  final String path;
  final String title;
  const StoryVideoScreen({super.key, required this.path, required this.title});

  @override
  State<StoryVideoScreen> createState() => _StoryVideoScreenState();
}

class _StoryVideoScreenState extends State<StoryVideoScreen> {
  VideoPlayerController? _ctrl;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _play();
  }

  Future<void> _play() async {
    final c = VideoPlayerController.file(File(widget.path));
    try {
      await c.initialize();
    } catch (_) {
      c.dispose();
      if (mounted) setState(() => _failed = true);
      return;
    }
    if (!mounted) {
      c.dispose();
      return;
    }
    setState(() => _ctrl = c);
    c.play();
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(widget.title, style: const TextStyle(color: Colors.white)),
      ),
      body: Center(
        child: _failed
            ? const Text('Не удалось открыть публикацию',
                style: TextStyle(color: Colors.white60, fontSize: 15))
            : _ctrl == null || !_ctrl!.value.isInitialized
                ? const CircularProgressIndicator(color: Colors.white70)
                : AspectRatio(
                    aspectRatio: _ctrl!.value.aspectRatio,
                    child: Stack(
                      children: [
                        VideoPlayer(_ctrl!),
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              if (_ctrl!.value.isPlaying) {
                                _ctrl!.pause();
                              } else {
                                _ctrl!.play();
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }
}

/// Список участников или администраторов чата.
class MemberListScreen extends StatefulWidget {
  final int chatId;
  final bool adminOnly;
  final String title;
  const MemberListScreen(
      {super.key,
      required this.chatId,
      required this.title,
      this.adminOnly = false});

  @override
  State<MemberListScreen> createState() => _MemberListScreenState();
}

class _MemberListScreenState extends State<MemberListScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.adminOnly) {
      tgService.requestChatAdmins(widget.chatId);
    } else {
      tgService.requestChatMembers(widget.chatId);
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _memberName(Map<String, dynamic> m) {
    final sender = m['member_id'] as Map<String, dynamic>?;
    if (sender?['@type'] == 'messageSenderUser') {
      return tgService.getUserName((sender?['user_id'] ?? 0) as int);
    }
    if (sender?['@type'] == 'messageSenderChat') {
      final sChat = tgService.chats.cast<Map<String, dynamic>?>().firstWhere(
          (c) => c?['id'] == sender?['chat_id'],
          orElse: () => null);
      return sChat?['title']?.toString() ?? 'Чат';
    }
    return 'Неизвестно';
  }

  String _memberAvatarPath(Map<String, dynamic> m) {
    final sender = m['member_id'] as Map<String, dynamic>?;
    if (sender?['@type'] != 'messageSenderUser') return '';
    final u = tgService.usersCache[(sender?['user_id'] ?? 0) as int];
    return tgService.getFilePath(
            u?['profile_photo']?['small'] as Map<String, dynamic>?) ??
        '';
  }

  String _memberRole(Map<String, dynamic> m) {
    final status = m['status'] as Map<String, dynamic>?;
    final kind = status?['@type']?.toString() ?? '';
    if (kind == 'chatMemberStatusCreator') return 'создатель';
    if (kind == 'chatMemberStatusAdministrator') {
      final custom = status?['custom_title']?.toString() ?? '';
      return custom.isEmpty ? 'администратор' : custom;
    }
    if (kind == 'chatMemberStatusRestricted') return 'ограничен';
    return 'участник';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tgService,
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        final all = (widget.adminOnly
                ? tgService.adminsCache[widget.chatId]
                : tgService.membersCache[widget.chatId]) ??
            [];
        final query = _searchCtrl.text.trim().toLowerCase();
        final list = query.isEmpty
            ? all
            : all
                .where((m) => _memberName(m).toLowerCase().contains(query))
                .toList();
        return Scaffold(
          backgroundColor: theme.scaffoldBg,
          appBar: AppBar(title: Text(widget.title)),
          body: Column(
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                      hintText: 'Поиск', prefixIcon: Icon(Icons.search)),
                ),
              ),
              Expanded(
                child: all.isEmpty
                    ? Center(
                        child: CircularProgressIndicator(color: theme.primary),
                      )
                    : ListView.builder(
                        itemCount: list.length,
                        itemBuilder: (_, i) {
                          final m = list[i];
                          final avatarPath = _memberAvatarPath(m);
                          return ListTile(
                            leading: avatarPath.isNotEmpty
                                ? CircleAvatar(
                                    backgroundImage:
                                        FileImage(File(avatarPath)),
                                    onBackgroundImageError: (_, __) {},
                                  )
                                : CircleAvatar(
                                    backgroundColor:
                                        theme.primary.withValues(alpha: 0.25),
                                    child: Text(
                                      _memberName(m).isNotEmpty
                                          ? _memberName(m)[0].toUpperCase()
                                          : '?',
                                      style: TextStyle(
                                          color: theme.primary,
                                          fontWeight: FontWeight.bold),
                                    ),
                                  ),
                            title: Text(_memberName(m),
                                style: TextStyle(
                                    color: theme.isDark
                                        ? Colors.white
                                        : Colors.black87)),
                            subtitle: Text(_memberRole(m),
                                style: TextStyle(
                                    color: theme.isDark
                                        ? Colors.white54
                                        : Colors.black45,
                                    fontSize: 12.5)),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Настройки канала или группы: реальные действия через TDLib.
class ChannelSettingsScreen extends StatefulWidget {
  final int chatId;
  const ChannelSettingsScreen({super.key, required this.chatId});

  @override
  State<ChannelSettingsScreen> createState() => _ChannelSettingsScreenState();
}

class _ChannelSettingsScreenState extends State<ChannelSettingsScreen> {
  bool _muted = false;

  Map<String, dynamic>? get _chat => tgService.chats
      .cast<Map<String, dynamic>?>()
      .firstWhere((c) => c?['id'] == widget.chatId, orElse: () => null);

  bool get _isChannel {
    final t = _chat?['type'] as Map<String, dynamic>?;
    return t?['@type'] == 'chatTypeSupergroup' && t?['is_channel'] == true;
  }

  @override
  void initState() {
    super.initState();
    final mf = _chat?['notification_settings']?['mute_for'];
    _muted = mf is int && mf > 0;
  }

  void _editField(String title, String initial, void Function(String) onSave) {
    final ctrl = TextEditingController(text: initial);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
            controller: ctrl,
            maxLines: title == 'Описание' ? 4 : 1,
            autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              onSave(ctrl.text);
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Сохранено')));
              setState(() {});
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tgService,
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        final textColor = theme.isDark ? Colors.white : Colors.black87;
        return Scaffold(
          backgroundColor: theme.scaffoldBg,
          appBar: AppBar(
              title:
                  Text(_isChannel ? 'Настройки канала' : 'Настройки группы')),
          body: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Container(
                decoration: BoxDecoration(
                  color: theme.isDark ? theme.surfaceBg : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    ListTile(
                      title:
                          Text('Название', style: TextStyle(color: textColor)),
                      trailing: Text(_chat?['title']?.toString() ?? '',
                          style: TextStyle(color: theme.primary),
                          overflow: TextOverflow.ellipsis),
                      onTap: () => _editField(
                          'Название',
                          _chat?['title']?.toString() ?? '',
                          (v) => tgService.setChatTitle(widget.chatId, v)),
                    ),
                    Divider(
                        height: 1,
                        color: theme.isDark ? Colors.white12 : Colors.black12,
                        indent: 60),
                    ListTile(
                      title:
                          Text('Описание', style: TextStyle(color: textColor)),
                      subtitle: Text(
                        (tdPlainText(_chat?['description'])).isEmpty
                            ? 'Добавить описание'
                            : (tdPlainText(_chat?['description'])),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: theme.primary, fontSize: 12.5),
                      ),
                      onTap: () => _editField(
                          'Описание',
                          tdPlainText(_chat?['description']),
                          (v) =>
                              tgService.setChatDescription(widget.chatId, v)),
                    ),
                    Divider(
                        height: 1,
                        color: theme.isDark ? Colors.white12 : Colors.black12,
                        indent: 60),
                    SwitchListTile(
                      title: Text('Уведомления',
                          style: TextStyle(color: textColor)),
                      value: !_muted,
                      activeColor: theme.primary,
                      onChanged: (v) {
                        setState(() => _muted = !v);
                        tgService.toggleChatMute(widget.chatId, !v);
                      },
                    ),
                    Divider(
                        height: 1,
                        color: theme.isDark ? Colors.white12 : Colors.black12,
                        indent: 60),
                    ListTile(
                      title: Text('Тип', style: TextStyle(color: textColor)),
                      trailing: Text(_isChannel ? 'Канал' : 'Группа',
                          style: TextStyle(color: theme.primary)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'Изменения сохраняются на сервере сразу после подтверждения.',
                  style: TextStyle(
                      color: theme.isDark ? Colors.white38 : Colors.black38,
                      fontSize: 12.5),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Просмотр изображения на весь экран внутри профиля.
class ProfileImageViewer extends StatelessWidget {
  final String imagePath;
  const ProfileImageViewer({super.key, required this.imagePath});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
          backgroundColor: Colors.black,
          iconTheme: const IconThemeData(color: Colors.white)),
      body:
          Center(child: InteractiveViewer(child: Image.file(File(imagePath)))),
    );
  }
}

/// Экран всех фото профиля пользователя (getUserProfilePhotos).
class ProfilePhotosScreen extends StatefulWidget {
  final int userId;
  final String title;
  const ProfilePhotosScreen(
      {super.key, required this.userId, required this.title});
  @override
  State<ProfilePhotosScreen> createState() => _ProfilePhotosScreenState();
}

class _ProfilePhotosScreenState extends State<ProfilePhotosScreen> {
  @override
  void initState() {
    super.initState();
    tgService.requestUserProfilePhotos(widget.userId);
  }

  String? _pathFor(Map<String, dynamic>? photo) {
    final sizes = photo?['sizes'] as List<dynamic>? ?? [];
    if (sizes.isEmpty) return null;
    return tgService.getFilePath(sizes.last['photo'] as Map<String, dynamic>?);
  }

  void _openBig(String path) {
    final theme = VolnaThemeManager.instance.current;
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(child: Image.file(File(path))),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: CircleAvatar(
                radius: 18,
                backgroundColor: Colors.white24,
                child: IconButton(
                    padding: EdgeInsets.zero,
                    icon: Icon(Icons.close,
                        color: theme.isDark ? Colors.white : Colors.black),
                    onPressed: () => Navigator.pop(context)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = VolnaThemeManager.instance.current;
    final photos = tgService.profilePhotosCache[widget.userId] ?? const [];
    final textColor = theme.isDark ? Colors.white : Colors.black87;
    return Scaffold(
      backgroundColor: theme.scaffoldBg,
      appBar: AppBar(
        backgroundColor: theme.isDark
            ? theme.surfaceBg.withValues(alpha: 0.92)
            : Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text('Фото профиля',
            style: TextStyle(color: textColor, fontWeight: FontWeight.w600)),
        iconTheme: IconThemeData(color: textColor),
      ),
      body: photos.isEmpty
          ? Center(
              child: Text('Фото пока не загрузились...',
                  style: TextStyle(color: textColor)))
          : GridView.builder(
              padding: const EdgeInsets.all(8),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3, mainAxisSpacing: 4, crossAxisSpacing: 4),
              itemCount: photos.length,
              itemBuilder: (_, i) {
                final path = _pathFor(photos[i]);
                return GestureDetector(
                  onTap: path == null ? null : () => _openBig(path),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: path != null
                        ? Image.file(File(path), fit: BoxFit.cover)
                        : Container(
                            color: theme.surfaceBg,
                            child: const Center(
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))),
                  ),
                );
              },
            ),
    );
  }
}