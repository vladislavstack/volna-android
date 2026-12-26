import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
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

  Map<String, dynamic>? get _chat => tgService.chats
      .cast<Map<String, dynamic>?>()
      .firstWhere((c) => c?['id'] == widget.chatId, orElse: () => null);

  String get _typeName => (_chat?['type']?['@type'] ?? '').toString();
  bool get _isPrivate => _typeName == 'chatTypePrivate';
  bool get _isChannel =>
      _typeName == 'chatTypeSupergroup' &&
      (_chat?['type']?['is_channel'] == true);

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
    if (_isPrivate)
      tgService.requestUserFullInfo(((_chat?['type']?['user_id'] ?? 0) as int));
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

  int _memberCount() {
    if (tgService.membersCache.containsKey(widget.chatId)) {
      return tgService.membersCache[widget.chatId]!.length;
    }
    final t = _chat?['type'] as Map<String, dynamic>?;
    if (t?['@type'] == 'chatTypeSupergroup') {
      return tgService.supergroupsCache[(t?['supergroup_id'] ?? 0) as int]
              ?['member_count'] ??
          0;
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
    if (_isChannel) {
      return [
        _headerButton(
            VolnaThemeManager.instance.current,
            Icons.wifi_tethering,
            'Трансляция',
            () => _soon('Трансляции Volna появятся в ближайших обновлениях')),
        _headerButton(
            VolnaThemeManager.instance.current,
            _muted ? Icons.notifications_off : Icons.notifications_active,
            'Звук',
            _toggleMute),
        _headerButton(VolnaThemeManager.instance.current,
            Icons.chat_bubble_outline, 'Обсуждение', _openDiscussion),
        _headerButton(
            VolnaThemeManager.instance.current,
            Icons.add_circle_outline,
            'Новая история',
            () => _soon('Истории Volna появятся в ближайших обновлениях')),
      ];
    }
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
        _headerButton(VolnaThemeManager.instance.current,
            Icons.videocam_outlined, 'Видео', () => _openCall(true)),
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
          Text(
            widget.chatTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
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
          bdText = '$day ${months[mon]} $year';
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
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.06), blurRadius: 10)
          ],
        ),
        child: Column(
          children: [
            if (phone.isNotEmpty && !blockedMe) ...[
              _infoRow(theme, Icons.phone_outlined,
                  phone.startsWith('+') ? phone : '+$phone'),
              Divider(height: 1, color: dividerColor, indent: 60),
            ],
            if (bio.isNotEmpty) ...[
              _infoRow(theme, Icons.info_outline, bio),
              Divider(height: 1, color: dividerColor, indent: 60),
            ],
            if (bdText != null) ...[
              _infoRow(theme, Icons.cake_outlined, bdText),
              Divider(height: 1, color: dividerColor, indent: 60),
            ],
            if (username.isNotEmpty) ...[
              _infoRow(theme, Icons.link_outlined, '@$username',
                  onTap: () => _openProfileLink('https://t.me/$username')),
              Divider(height: 1, color: dividerColor, indent: 60),
            ],
            if (uid > 0 && tgService.firstSeenDate(uid).isNotEmpty) ...[
              _infoRow(theme, Icons.waves_outlined,
                  'В Волне с ${tgService.firstSeenDate(uid)}'),
              Divider(height: 1, color: dividerColor, indent: 60),
            ],
            _infoRow(theme, Icons.photo_library_outlined, 'Медиа',
                onTap: () => setState(() => _tab = 'media')),
            Divider(height: 1, color: dividerColor, indent: 60),
            _infoRow(theme, Icons.folder_outlined, 'Файлы',
                onTap: () => setState(() => _tab = 'files')),
            Divider(height: 1, color: dividerColor, indent: 60),
            _infoRow(
              theme,
              Icons.person_add_alt_1_outlined,
              'Редактировать контакт',
              onTap: _editContact,
            ),
            Divider(height: 1, color: dividerColor, indent: 60),
            _infoRow(
              theme,
              Icons.person_remove_outlined,
              'Удалить контакт',
              onTap: _removeContact,
            ),
            Divider(height: 1, color: dividerColor, indent: 60),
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
              iconColorOverride: iBlocked ? theme.primary : Colors.redAccent,
              textColorOverride: iBlocked ? theme.primary : Colors.redAccent,
            ),
          ],
        ),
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
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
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
              _tabBtn(theme, 'Файлы', 'files'),
              _tabBtn(theme, 'Медиа', 'media'),
            ],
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
        child: Text('Пока нет файлов',
            style: TextStyle(
                color: theme.isDark ? Colors.white54 : Colors.black45,
                fontSize: 15)),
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
        child: Text('Пока нет медиа',
            style: TextStyle(
                color: theme.isDark ? Colors.white54 : Colors.black45,
                fontSize: 15)),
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
        return Container(
          color: theme.isDark ? theme.surfaceBg : Colors.black12,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.play_circle_fill,
                  color: Colors.white70, size: 30),
              Text('$dur с',
                  style: const TextStyle(color: Colors.white70, fontSize: 11)),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tgService,
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        return Scaffold(
          backgroundColor: theme.scaffoldBg,
          body: NestedScrollView(
            headerSliverBuilder: (_, __) => [
              SliverAppBar(
                pinned: true,
                expandedHeight: 330,
                // Стеклянный бар: полупрозрачный фон, без тени и подсветки
                backgroundColor: theme.scaffoldBg.withValues(alpha: 0.88),
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                automaticallyImplyLeading: false,
                titleSpacing: 8,
                title: Text(
                  widget.chatTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 16.5),
                ),
                flexibleSpace:
                    FlexibleSpaceBar(background: _buildHeader(theme)),
              ),
            ],
            body: Column(
              children: [
                _buildTabBar(theme),
                _buildInfoCard(theme),
                Expanded(
                    child: _tab == 'files'
                        ? _buildFilesList(theme)
                        : _buildMediaGrid(theme)),
              ],
            ),
          ),
        );
      },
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