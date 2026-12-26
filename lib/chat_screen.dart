import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:video_player/video_player.dart';
import 'package:file_picker/file_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'main.dart';
import 'postcard_generator.dart';
import 'message_actions_overlay.dart';
import 'chat_menus.dart';
import 'media_panels.dart';
import 'update_and_video.dart';
import 'photo_editor.dart';
import 'animated_sticker.dart';
import 'theme_manager.dart';
import 'chat_settings_screen.dart';
import 'chat_profile_screen.dart';

class ChatScreen extends StatefulWidget {
  final int chatId;
  final String chatTitle;
  final String? avatarPath;
  const ChatScreen(
      {super.key,
      required this.chatId,
      required this.chatTitle,
      this.avatarPath});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _msgCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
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
  int? _highlightedMsgId;
  Timer? _recordTimer;
  Timer? _hintTimer;
  String? _modeHintText;
  Map<String, dynamic>? _replyingMessage;
  Map<String, dynamic>? _editingMessage;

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
    'декабря'
  ];
  Color _accent = const Color(0xFF00F5D4);

  @override
  void initState() {
    super.initState();
    tgService.openChat(widget.chatId);
    tgService.requestSupergroupFull(widget.chatId);
    _msgCtrl.addListener(() => setState(() {}));
    _searchCtrl.addListener(() => setState(() {}));
    _searchCtrl.addListener(_onSearchChanged);
    _loadAccent();
    _msgCtrl.addListener(_onDraftChanged);
    Future.delayed(const Duration(milliseconds: 400), _loadDraftIntoField);
  }

  Future<void> _loadAccent() async {
    try {
      final chat = tgService.chats
          .cast<Map<String, dynamic>?>()
          .firstWhere((c) => c?['id'] == widget.chatId, orElse: () => null);
      final path = widget.avatarPath ??
          tgService
              .getFilePath(chat?['photo']?['small'] as Map<String, dynamic>?);
      final c = await tgService.chatAccentColor(widget.chatId, path,
          fallback: VolnaThemeManager.instance.current.primary);
      if (mounted) setState(() => _accent = c);
    } catch (_) {}
  }

  Timer? _srchTimer;
  void _onSearchChanged() {
    final String q = _searchCtrl.text.trim();
    if (q.length < 2) return;
    _srchTimer?.cancel();
    _srchTimer = Timer(const Duration(milliseconds: 600), () {
      if (mounted) tgService.searchChatMessages(widget.chatId, q);
    });
  }

  // ===== Черновики сообщений =====
  String _lastDraft = '';
  Timer? _draftTimer;

  void _loadDraftIntoField() {
    if (!mounted || _msgCtrl.text.isNotEmpty) return;
    final d = tgService.draftText(widget.chatId);
    if (d.isNotEmpty) {
      _lastDraft = d;
      _msgCtrl.text = d;
    }
  }

  void _onDraftChanged() {
    if (_editingMessage != null) return;
    final t = _msgCtrl.text;
    if (t == _lastDraft) return;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      _lastDraft = t;
      tgService.saveDraft(widget.chatId, t);
    });
  }

  // Двойной тап по сообщению = реакция «👍» (как в Telegram)
  void _quickLike(Map<String, dynamic> m) {
    final int id = m['id'] is int ? m['id'] as int : 0;
    if (id == 0) return;
    final info = m['interaction_info'] as Map<String, dynamic>?;
    bool chosen = false;
    for (final r in (info?['reactions'] as List<dynamic>? ?? [])) {
      if (r['type']?['emoji'] == '👍' && r['is_chosen'] == true) chosen = true;
    }
    tgService.toggleReaction(widget.chatId, id, '👍', chosen);
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _hintTimer?.cancel();
    _audioRecorder.dispose();
    tgService.closeChat();
    _draftTimer?.cancel();
    if (_editingMessage == null && _msgCtrl.text != _lastDraft) {
      tgService.saveDraft(widget.chatId, _msgCtrl.text);
    }
    _msgCtrl.dispose();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _jumpToReply(int targetId, List<Map<String, dynamic>> list) {
    final pos = list.indexWhere((x) => x['id'] == targetId);
    if (pos < 0 || !_scrollCtrl.hasClients) return;
    _scrollCtrl.animateTo(pos * 74.0,
        duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
    setState(() => _highlightedMsgId = targetId);
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted && _highlightedMsgId == targetId)
        setState(() => _highlightedMsgId = null);
    });
  }

  int _searchIdx = 0;

  void _searchJump(int dir, List<Map<String, dynamic>> visible) {
    if (visible.isEmpty || !_scrollCtrl.hasClients) return;
    _searchIdx =
        ((_searchIdx + dir) % visible.length + visible.length) % visible.length;
    _jumpToReply(visible[_searchIdx]['id'] as int, visible);
  }

  String _fmtClock(int? epochSec) {
    if (epochSec == null) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(epochSec * 1000);
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  String _fmtDay(int? epochSec) {
    if (epochSec == null) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(epochSec * 1000);
    return '${d.day} ${_months[d.month]}';
  }

  bool _isSameDay(int? first, int? second) {
    if (first == null || second == null) return true;
    final a = DateTime.fromMillisecondsSinceEpoch(first * 1000);
    final b = DateTime.fromMillisecondsSinceEpoch(second * 1000);
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _extractCaptionOrText(Map<String, dynamic> item) {
    final c = item['content'] as Map<String, dynamic>?;
    final kind = c?['@type']?.toString() ?? '';
    if (kind == 'messageText') return c?['text']?['text']?.toString() ?? '';
    if (kind == 'messagePhoto')
      return c?['caption']?['text']?.toString() ?? 'Фотография';
    if (kind == 'messageVideo' || kind == 'messageVideoNote')
      return 'Видеосообщение';
    if (kind == 'messageVoiceNote') return 'Голосовое сообщение';
    if (kind == 'messageSticker')
      return '${c?['sticker']?['emoji'] ?? '😊'} Стикер';
    if (kind == 'messageDocument')
      return c?['document']?['file_name']?.toString() ?? 'Документ';
    if (kind == 'messageAudio')
      return c?['audio']?['title']?.toString() ?? 'Аудиозапись';
    if (kind == 'messageAnimation') return 'GIF-анимация';
    return 'Сообщение';
  }

  /// Настоящая подпись (caption) медиа-сообщения — без наших фолбэков.
  String _realCaption(Map<String, dynamic> item) {
    final c = item['content'] as Map<String, dynamic>?;
    return (c?['caption']?['text']?.toString() ?? '').trim();
  }

  /// Проверка «строка только из эмодзи» — для крупных джамбо, как в Telegram.
  bool _isJumboEmoji(String text) {
    if (text.isEmpty || text.length > 32) return false;
    bool hasEmoji = false;
    for (final int r in text.runes) {
      if (r == 0x20) continue;
      if (r >= 0x1F000 ||
          (r >= 0x2600 && r <= 0x27BF) ||
          (r >= 0x1F1E6 && r <= 0x1F1FF) ||
          (r >= 0x1F3FB && r <= 0x1F3FF) ||
          r == 0x200D ||
          r == 0xFE0F ||
          r == 0x20E3) {
        hasEmoji = true;
      } else if (r >= 0x100) {
        return false;
      }
    }
    return hasEmoji;
  }

  /// Галочка верификации собеседника, как в Telegram.
  bool _peerVerified() {
    final chat = tgService.chats
        .cast<Map<String, dynamic>?>()
        .firstWhere((c) => c?['id'] == widget.chatId, orElse: () => null);
    final type = chat?['type'] as Map<String, dynamic>?;
    final String tn = type?['@type']?.toString() ?? '';
    if (tn == 'chatTypePrivate') {
      final u = tgService.usersCache[type?['user_id'] ?? 0];
      final v = u?['verification'];
      if (v is Map<String, dynamic>) return v['is_verified'] == true;
      return u?['is_verified'] == true;
    }
    if (tn == 'chatTypeSupergroup') {
      final sg = tgService.supergroupsCache[type?['supergroup_id'] ?? 0];
      if (sg?['is_verified'] == true) return true;
      final v = sg?['verification'];
      if (v is Map<String, dynamic>) return v['is_verified'] == true;
    }
    return false;
  }

  void _showHintBanner(String label) {
    _hintTimer?.cancel();
    setState(() => _modeHintText = label);
    _hintTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _modeHintText = null);
    });
  }

  Future<void> _sendFromGallery() async {
    // Мультивыбор: 1 фото — редактор, несколько — альбом в одном сообщении
    final picked = await _picker.pickMultiImage(limit: 10);
    if (picked.isEmpty) return;
    if (picked.length > 1) {
      final cap = await _askCaption() ?? '';
      if (!mounted) return;
      setState(() => _sendingMedia = true);
      final paths = <String>[];
      for (final x in picked) {
        paths.add(await tgService.preparePhotoForSend(x.path));
      }
      tgService.sendPhotoAlbum(widget.chatId, paths, cap);
      if (mounted) setState(() => _sendingMedia = false);
      return;
    }
    // Редактор фото: поворот, зеркало, коррекция, рисование, текст, эмодзи.
    // Подпись вводится прямо в редакторе, отправка — кнопкой-самолётиком.
    // ОТМЕНА в редакторе откладывает отправку.
    final edited = await Navigator.push<Map<String, dynamic>>(
      context,
      CupertinoPageRoute(
          builder: (_) => PhotoEditorScreen(imagePath: picked.first.path)),
    );
    if (!mounted || edited == null) return;
    final rawPath = (edited['path'] as String?) ?? picked.first.path;
    final path = await tgService.preparePhotoForSend(rawPath);
    final cap = (edited['caption'] as String?) ?? '';
    setState(() => _sendingMedia = true);
    tgService.sendPhotoMessage(widget.chatId, path, cap);
    if (mounted) setState(() => _sendingMedia = false);
  }

  Future<String?> _askCaption() async {
    final ctrl = TextEditingController();
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF131622),
        title:
            const Text('Подпись к фото', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
              hintText: 'Подпись (необязательно)',
              hintStyle: TextStyle(color: Colors.white24)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена',
                  style: TextStyle(color: Colors.white38))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('Отправить',
                  style: TextStyle(color: Color(0xFF00F5D4)))),
        ],
      ),
    );
    return res ?? '';
  }

  String _fmtRecordTime() {
    final secs = _recordTenths ~/ 10;
    return '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}';
  }

  Future<void> _recordVideoCircle() async {
    final res = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      useSafeArea: false,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            LiveVideoCircleRecorder(
              onFinished: (p, d) =>
                  Navigator.of(ctx).pop({'path': p, 'dur': d}),
              onCancel: () => Navigator.of(ctx).pop(null),
            ),
          ],
        ),
      ),
    );
    if (res != null && res['path'] != null) {
      final int? replyId = _replyingMessage?['id'] as int?;
      tgService.sendVideoNoteMessage(
          widget.chatId, res['path'] as String, (res['dur'] as int?) ?? 0,
          replyToId: replyId);
      if (mounted) setState(() => _replyingMessage = null);
    }
  }

  Future<void> _beginVoiceCapture() async {
    if (await _audioRecorder.hasPermission()) {
      final folder = await getTemporaryDirectory();
      final outPath =
          '${folder.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _audioRecorder.start(
          const RecordConfig(encoder: AudioEncoder.aacLc),
          path: outPath);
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

  Future<void> _finishVoiceCapture({bool discard = false}) async {
    _recordTimer?.cancel();
    String? outPath;
    try {
      outPath = await _audioRecorder.stop();
    } catch (_) {}
    final durationSec = (_recordTenths / 10).ceil();
    setState(() {
      _isRecordingVoice = false;
      _isVoiceLocked = false;
    });
    if (!discard && outPath != null && durationSec > 0) {
      tgService.sendVoiceMessage(widget.chatId, outPath, durationSec,
          replyToId: _replyingMessage?['id'] as int?);
      if (mounted) setState(() => _replyingMessage = null);
    }
  }

  Widget _renderMessageBody(Map<String, dynamic> msg, bool isOutgoing) {
    final c = msg['content'] as Map<String, dynamic>?;
    final kind = c?['@type']?.toString() ?? '';
    final cfg = ChatAppearanceManager.instance;
    final theme = VolnaThemeManager.instance.current;

    if (kind == 'messageText') {
      final String txt = c?['text']?['text']?.toString() ?? '';
      if (_isJumboEmoji(txt)) {
        // Строка только из эмодзи — крупные «джамбо», как в Telegram
        return Text(txt, style: const TextStyle(fontSize: 44, height: 1.15));
      }
      return Text(txt, style: TextStyle(fontSize: cfg.messageFontSize));
    }
    if (kind == 'messagePhoto') {
      final sizes = c?['photo']?['sizes'] as List<dynamic>? ?? [];
      final localPath = sizes.isNotEmpty
          ? tgService.getFilePath(sizes.last['photo'] as Map<String, dynamic>?)
          : null;
      final cap = c?['caption']?['text']?.toString() ?? '';
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (localPath != null)
          GestureDetector(
            onTap: () => Navigator.push(
                context,
                CupertinoPageRoute(
                    builder: (_) =>
                        FullScreenImageViewer(imagePath: localPath))),
            child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child:
                    Image.file(File(localPath), width: 220, fit: BoxFit.cover)),
          )
        else
          const SizedBox(
              width: 180,
              height: 120,
              child: Center(child: CircularProgressIndicator())),
        if (cap.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 5),
              child:
                  Text(cap, style: TextStyle(fontSize: cfg.messageFontSize))),
      ]);
    }
    if (kind == 'messageSticker') {
      final st = c?['sticker'] as Map<String, dynamic>?;
      final emojiFallback = Text(st?['emoji']?.toString() ?? '😊',
          style: const TextStyle(fontSize: 52));
      final bool animated =
          st?['is_animated'] == true || st?['is_video'] == true;
      if (animated) {
        final stickerPath =
            tgService.getFilePath(st?['sticker'] as Map<String, dynamic>?);
        if (st?['is_video'] == true) {
          // Видео-стикеры приходят как .webm — их умеет video_player.
          return stickerPath != null
              ? _GifPlayer(path: stickerPath, width: 150, isSticker: true)
              : emojiFallback;
        }
        return AnimatedStickerWidget(
            path: stickerPath,
            emoji: st?['emoji']?.toString() ?? '😊',
            size: 150);
      }
      final localPath =
          tgService.getFilePath(st?['sticker'] as Map<String, dynamic>?);
      return localPath != null
          ? Image.file(File(localPath),
              width: 150,
              height: 150,
              errorBuilder: (_, __, ___) => emojiFallback)
          : emojiFallback;
    }
    if (kind == 'messageAnimation') {
      final localPath = tgService
          .getFilePath(c?['animation']?['animation'] as Map<String, dynamic>?);
      return localPath != null
          ? _GifPlayer(path: localPath, width: 210)
          : const Text('👾 GIF-анимация');
    }
    if (kind == 'messageVoiceNote') {
      final localPath = tgService
          .getFilePath(c?['voice_note']?['voice'] as Map<String, dynamic>?);
      return _PlaybackTile(
        localPath: localPath,
        durationSec: (c?['voice_note']?['duration'] ?? 1) is int
            ? (c?['voice_note']?['duration'] ?? 1) as int
            : 1,
        chatId: widget.chatId,
        messageId: (msg['id'] is int)
            ? msg['id'] as int
            : int.tryParse('${msg['id'] ?? ''}') ?? 0,
        kind: 'voice',
        title: 'Голосовое сообщение',
        waveformB64: c?['voice_note']?['waveform']?.toString(),
      );
    }
    if (kind == 'messageVideoNote' || kind == 'messageVideo') {
      final fileObj = kind == 'messageVideoNote'
          ? c?['video_note']?['video']
          : c?['video']?['video'];
      final dur = kind == 'messageVideoNote'
          ? (c?['video_note']?['duration'] ?? 3)
          : (c?['video']?['duration'] ?? 3);
      return VideoCirclePlayer(
          localPath: tgService.getFilePath(fileObj as Map<String, dynamic>?),
          duration: dur);
    }
    if (kind == 'messageDocument') {
      final doc = c?['document'] as Map<String, dynamic>?;
      final fName = doc?['file_name']?.toString() ?? 'Документ';
      tgService.getFilePath(doc?['document'] as Map<String, dynamic>?);
      return GestureDetector(
        onTap: () => _openDocument(doc, fName),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.insert_drive_file_rounded, color: theme.primary, size: 28),
          const SizedBox(width: 8),
          ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Text(fName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600))),
          const SizedBox(width: 6),
          Icon(Icons.open_in_new, size: 16, color: theme.primary),
        ]),
      );
    }
    if (kind == 'messageAudio') {
      final aud = c?['audio'] as Map<String, dynamic>?;
      final title = aud?['title']?.toString() ??
          aud?['file_name']?.toString() ??
          'Аудиозапись';
      final localPath =
          tgService.getFilePath(aud?['audio'] as Map<String, dynamic>?);
      final String artist = aud?['performer']?.toString() ?? '';
      final String? coverPath = tgService.getFilePath(
          aud?['album_cover_thumbnail']?['thumbnail'] as Map<String, dynamic>?);
      return _PlaybackTile(
        localPath: localPath,
        durationSec:
            (aud?['duration'] ?? 1) is int ? (aud?['duration'] ?? 1) as int : 1,
        chatId: widget.chatId,
        messageId: (msg['id'] is int)
            ? msg['id'] as int
            : int.tryParse('${msg['id'] ?? ''}') ?? 0,
        kind: 'audio',
        title: title,
        artist: artist,
        coverPath: coverPath,
      );
    }
    return Text(_extractCaptionOrText(msg),
        style: TextStyle(fontSize: cfg.messageFontSize));
  }

  /// Скачивает документ и открывает его системным просмотрщиком.
  Future<void> _openDocument(Map<String, dynamic>? doc, String fName) async {
    if (doc == null) return;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 2),
        content: Text('Скачиваю $fName...')));
    final String? path = await tgService.ensureFileDownloaded(doc['document']);
    if (!mounted) return;
    if (path == null || path.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Не удалось скачать $fName — попробуй ещё раз')));
      return;
    }
    try {
      await OpenFilex.open(path);
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Нет приложения, которое открывает $fName')));
    }
  }

  PreferredSizeWidget _buildTopBar(dynamic theme, String statusSub) {
    return AppBar(
      backgroundColor: theme.surfaceBg,
      titleSpacing: 0,
      title: _isSearching
          ? TextField(
              controller: _searchCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                  hintText: 'Поиск в чате...', border: InputBorder.none),
            )
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.push(
                context,
                CupertinoPageRoute(
                  builder: (_) => ChatProfileScreen(
                      chatId: widget.chatId,
                      chatTitle: widget.chatTitle,
                      avatarPath: widget.avatarPath),
                ),
              ),
              child: Row(
                children: [
                  _autoDeleteBadge(
                    child: CircleAvatar(
                      radius: 19,
                      backgroundColor: theme.secondary.withValues(alpha: 0.25),
                      backgroundImage:
                          tgService.blockedByPeerChatIds.contains(widget.chatId)
                              ? null
                              : (widget.avatarPath != null
                                  ? FileImage(File(widget.avatarPath!))
                                  : null),
                      child: (tgService.blockedByPeerChatIds
                                  .contains(widget.chatId) ||
                              widget.avatarPath == null)
                          ? Icon(Icons.person, color: theme.primary, size: 20)
                          : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Flexible(
                            child: Text(widget.chatTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.bold)),
                          ),
                          if (_peerVerified()) ...[
                            const SizedBox(width: 4),
                            const Icon(Icons.verified,
                                size: 16, color: Color(0xFF4FC3F7)),
                          ],
                        ]),
                        if (statusSub.isNotEmpty)
                          Text(statusSub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 12,
                                  color: statusSub == 'в сети'
                                      ? theme.primary
                                      : Colors.grey)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
      actions: [
        IconButton(
          icon: Icon(_isSearching ? Icons.close : Icons.search),
          onPressed: () => setState(() {
            _isSearching = !_isSearching;
            if (!_isSearching) {
              _searchCtrl.clear();
              _srchTimer?.cancel();
              tgService.clearSearchResults();
            }
          }),
        ),
        IconButton(
          icon: const Icon(Icons.more_vert),
          onPressed: () => ChatFloatingMenus.showChatOptionsMenu(
            context: context,
            tgService: tgService,
            chatId: widget.chatId,
            chatTitle: widget.chatTitle,
            onSearchTap: () => setState(() => _isSearching = true),
            onWallpaperTap: () => Navigator.push(context,
                CupertinoPageRoute(builder: (_) => ChatSettingsScreen())),
          ),
        ),
      ],
    );
  }

  void _openLinkedChat() {
    final int? lid = tgService.getLinkedChatId(widget.chatId);
    if (lid == null || lid <= 0) {
      tgService.requestSupergroupFull(widget.chatId);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(
                'Загружаю чат обсуждения — нажмите ещё раз через пару секунд')),
      );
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

  static const Set<String> _serviceKinds = <String>{
    'messageChatSetMessageAutoDeleteTime',
    'messageChatAddMembers',
    'messageChatDeleteMember',
    'messageChatJoinByLink',
    'messageChatJoinByRequest',
    'messageBasicGroupChatCreate',
    'messageSupergroupChatCreate',
    'messageChatChangeTitle',
    'messageChatChangePhoto',
    'messageChatDeletePhoto',
    'messagePinMessage',
    'messageScreenshotTaken',
    'messageCustomServiceAction',
    'messageContactRegistered',
    'messageCall',
  };

  bool _isServiceKind(String k) => _serviceKinds.contains(k);

  String _autoDeleteLabel(int t) {
    if (t <= 0) return '';
    if (t < 60) return '${t}с';
    if (t < 3600) return '${t ~/ 60}мин';
    if (t < 86400) return '${t ~/ 3600}ч';
    if (t < 2592000) return '${t ~/ 86400}д';
    return '${t ~/ 2592000}мес';
  }

  String _autoDeleteLongLabel(int t) {
    if (t < 60) return '${t} сек';
    if (t < 3600) return '${t ~/ 60} мин';
    if (t < 86400) return '${t ~/ 3600} ч';
    if (t < 2592000) return _plural(t ~/ 86400, 'день', 'дня', 'дней');
    return _plural(t ~/ 2592000, 'месяц', 'месяца', 'месяцев');
  }

  String _plural(int n, String one, String few, String many) {
    final int m10 = n % 10, m100 = n % 100;
    if (m10 == 1 && m100 != 11) return '$n $one';
    if (m10 >= 2 && m10 <= 4 && (m100 < 10 || m100 > 20)) return '$n $few';
    return '$n $many';
  }

  String _serviceText(Map<String, dynamic> msg, String kind) {
    final c = msg['content'] as Map<String, dynamic>?;
    final sender = msg['sender_id'] as Map<String, dynamic>?;
    String actor = '';
    if (sender?['@type'] == 'messageSenderUser') {
      actor = tgService.getUserName(sender?['user_id'] as int? ?? 0);
    } else if (sender?['@type'] == 'messageSenderChat') {
      final sChat = tgService.chats.cast<Map<String, dynamic>?>().firstWhere(
          (ch) => ch?['id'] == sender?['chat_id'],
          orElse: () => null);
      actor = sChat?['title']?.toString() ?? '';
    }
    if (actor.isEmpty) actor = 'Участник';
    switch (kind) {
      case 'messageChatSetMessageAutoDeleteTime':
        final int now = c?['new_auto_delete_time'] as int? ?? 0;
        return now == 0
            ? '$actor выключил(а) автоудаление сообщений'
            : '$actor включил(а) автоудаление сообщений через ${_autoDeleteLongLabel(now)}';
      case 'messageChatAddMembers':
        final members = c?['member_user_ids'] as List<dynamic>? ?? [];
        final names = members
            .map((e) => tgService.getUserName(e as int? ?? 0))
            .where((n) => n.isNotEmpty)
            .toList();
        if (names.isEmpty) return '$actor добавил(а) участников';
        if (names.length == 1 && names.first == actor)
          return '$actor присоединился(ась) к группе';
        return '$actor добавил(а) ${names.join(', ')}';
      case 'messageChatDeleteMember':
        final int uid = c?['user_id'] as int? ?? 0;
        final String name = uid > 0 ? tgService.getUserName(uid) : '';
        if (name.isEmpty) return '$actor удалил(а) участника';
        if (name == actor) return '$actor покинул(а) группу';
        return '$actor удалил(а) $name';
      case 'messageChatJoinByLink':
        return '$actor присоединился(ась) к группе по ссылке';
      case 'messageChatJoinByRequest':
        return '$actor принял(а) заявку на вступление';
      case 'messageBasicGroupChatCreate':
      case 'messageSupergroupChatCreate':
        return '$actor создал(а) группу';
      case 'messageChatChangeTitle':
        final String newT = c?['title']?.toString() ?? '';
        return newT.isEmpty
            ? '$actor изменил(а) название чата'
            : '$actor изменил(а) название на «$newT»';
      case 'messageChatChangePhoto':
        return '$actor обновил(а) фотографию чата';
      case 'messageChatDeletePhoto':
        return '$actor удалил фотографию чата';
      case 'messagePinMessage':
        return '$actor закрепил(а) сообщение';
      case 'messageScreenshotTaken':
        return '$actor сделал(а) скриншот';
      case 'messageCustomServiceAction':
        return c?['text']?.toString() ?? 'Служебное сообщение';
      case 'messageContactRegistered':
        return '$actor теперь в Telegram';
      case 'messageCall':
        final int dur = c?['duration'] as int? ?? 0;
        final String reason = c?['discard_reason']?.toString() ?? '';
        if (reason == 'missed') return 'Пропущенный звонок';
        final String kindS = c?['is_video'] == true ? 'Видеозвонок' : 'Звонок';
        if (dur > 0) {
          final String mmss =
              '${(dur ~/ 60).toString().padLeft(2, '0')}:${(dur % 60).toString().padLeft(2, '0')}';
          return '$kindS · $mmss';
        }
        return kindS;
    }
    return 'Служебное сообщение';
  }

  Widget _buildServiceChip(
      Map<String, dynamic> msg, String kind, VolnaThemePreset theme) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: theme.isDark ? Colors.white12 : Colors.black26,
          borderRadius: BorderRadius.circular(16),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Text(
            _serviceText(msg, kind),
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }

  /// Бейдж автоудаления на аватарке (как в Telegram), если таймер включён.
  Widget _autoDeleteBadge({required Widget child}) {
    final chat = tgService.chats
        .cast<Map<String, dynamic>?>()
        .firstWhere((c) => c?['id'] == widget.chatId, orElse: () => null);
    final int t = chat?['message_auto_delete_time'] as int? ?? 0;
    if (t <= 0) return child;
    return Stack(clipBehavior: Clip.none, children: [
      child,
      Positioned(
        top: -2,
        left: -2,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.schedule, size: 9, color: Colors.black87),
            Text(_autoDeleteLabel(t),
                style: const TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.black87)),
          ]),
        ),
      ),
    ]);
  }

  Widget _dayChip(String label, VolnaThemePreset theme) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: theme.isDark ? Colors.white12 : Colors.black26,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(label,
          style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w600)),
    );
  }

  Widget _buildDaySeparatedRow(List<Map<String, dynamic>> items, int i) {
    final theme = VolnaThemeManager.instance.current;
    final int? cur = items[i]['date'] as int?;
    final bool newDay =
        i == items.length - 1 || !_isSameDay(cur, items[i + 1]['date'] as int?);
    final row = _buildFeedRow(items, i);
    if (!newDay) return row;
    return Column(
        children: [Center(child: _dayChip(_fmtDay(cur), theme)), row]);
  }

  Future<void> _sendDocument() async {
    final res = await FilePicker.platform.pickFiles();
    final f = res?.files.single;
    if (f != null && f.path != null)
      tgService.sendDocumentMessage(widget.chatId, f.path!, f.name);
  }

  Future<void> _sendMusic() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.audio);
    final f = res?.files.single;
    if (f != null && f.path != null)
      tgService.sendAudioMessage(widget.chatId, f.path!, f.name);
  }

  Future<void> _sendLocation() async {
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied)
        perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text(
                    'Дайте приложению доступ к местоположению в настройках')),
          );
        }
        return;
      }
      final pos = await Geolocator.getCurrentPosition();
      tgService.sendLocationMessage(widget.chatId, pos.latitude, pos.longitude);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Не удалось определить геопозицию — включите GPS')),
        );
      }
    }
  }

  void _sendContactDialog() {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final theme = VolnaThemeManager.instance.current;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: theme.surfaceBg,
        title: const Text('Отправить контакт'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(hintText: 'Имя')),
            TextField(
              controller: phoneCtrl,
              decoration: const InputDecoration(hintText: 'Телефон: +7999...'),
              keyboardType: TextInputType.phone,
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          TextButton(
            onPressed: () {
              if (phoneCtrl.text.trim().isEmpty || nameCtrl.text.trim().isEmpty)
                return;
              final parts = nameCtrl.text.trim().split(' ');
              Navigator.pop(ctx);
              tgService.sendContactMessage(widget.chatId, phoneCtrl.text.trim(),
                  parts.first, parts.length > 1 ? parts.skip(1).join(' ') : '');
            },
            child: const Text('Отправить'),
          ),
        ],
      ),
    );
  }

  void _createPollDialog() {
    final qCtrl = TextEditingController();
    final oCtrl = TextEditingController();
    final theme = VolnaThemeManager.instance.current;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: theme.surfaceBg,
        title: const Text('Новый опрос'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: qCtrl,
                decoration: const InputDecoration(hintText: 'Вопрос')),
            const SizedBox(height: 10),
            TextField(
                controller: oCtrl,
                decoration:
                    const InputDecoration(hintText: 'Варианты через запятую')),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          TextButton(
            onPressed: () {
              final opts = oCtrl.text
                  .split(',')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty)
                  .toList();
              if (qCtrl.text.trim().isEmpty || opts.length < 2) return;
              Navigator.pop(ctx);
              tgService.sendPollMessage(widget.chatId, qCtrl.text, opts);
            },
            child: const Text('Отправить'),
          ),
        ],
      ),
    );
  }

  void _sendLinkDialog() {
    final ctrl = TextEditingController();
    final theme = VolnaThemeManager.instance.current;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: theme.surfaceBg,
        title: const Text('Отправить статью или ссылку'),
        content: TextField(
            controller: ctrl,
            decoration: const InputDecoration(hintText: 'https://...')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          TextButton(
            onPressed: () {
              if (ctrl.text.trim().isEmpty) return;
              Navigator.pop(ctx);
              tgService.sendTextMessage(widget.chatId, ctrl.text.trim());
            },
            child: const Text('Отправить'),
          ),
        ],
      ),
    );
  }

  // TDLib отдаёт media_album_id (int53) в JSON иногда строкой:
  // не использовать "as int", иначе ErrorWidget 'String is not a subtype of int'.
  int _albumIdOf(Map<String, dynamic> m) {
    final v = m['media_album_id'];
    if (v is int) return v;
    return int.tryParse('${v ?? ''}') ?? 0;
  }

  Widget _buildAlbum(List<Map<String, dynamic>> group) {
    final theme = VolnaThemeManager.instance.current;
    final bool me = group.first['is_outgoing'] == true;
    final double maxW = MediaQuery.of(context).size.width * 0.7;
    final cols = <List<Map<String, dynamic>>>[];
    for (int i = 0; i < group.length; i += 2) {
      cols.add(group.sublist(i, (i + 2 > group.length) ? group.length : i + 2));
    }
    final cap = _extractCaptionOrText(group.first).trim();
    return Align(
      alignment: me ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () => MessageActionsOverlay.show(
          context: context,
          tgService: tgService,
          chatId: widget.chatId,
          chatTitle: widget.chatTitle,
          message: group.last,
          isRead: false,
          onReply: () => setState(() => _replyingMessage = group.last),
          onEdit: () {},
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3, horizontal: 8),
          width: maxW,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            gradient:
                me ? LinearGradient(colors: theme.myBubbleGradient) : null,
            color: me ? null : theme.peerBubbleGradient.first,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              for (final row in cols)
                Row(
                  children: [
                    for (int j = 0; j < row.length; j++)
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: GestureDetector(
                            onTap: () {
                              final sizes = (row[j]['content']?['photo']
                                      ?['sizes'] as List<dynamic>? ??
                                  []);
                              final path = sizes.isNotEmpty
                                  ? tgService.getFilePath(sizes.last['photo']
                                      as Map<String, dynamic>?)
                                  : null;
                              if (path != null) {
                                Navigator.push(
                                    context,
                                    CupertinoPageRoute(
                                        builder: (_) => FullScreenImageViewer(
                                            imagePath: path)));
                              }
                            },
                            child: AspectRatio(
                              aspectRatio: 1,
                              child: Builder(builder: (_) {
                                final sizes = (row[j]['content']?['photo']
                                        ?['sizes'] as List<dynamic>? ??
                                    []);
                                final path = sizes.isNotEmpty
                                    ? tgService.getFilePath(sizes.last['photo']
                                        as Map<String, dynamic>?)
                                    : null;
                                return path != null
                                    ? Image.file(File(path), fit: BoxFit.cover)
                                    : const ColoredBox(
                                        color: Colors.black26,
                                        child: Center(
                                            child: CircularProgressIndicator(
                                                strokeWidth: 2)));
                              }),
                            ),
                          ),
                        ),
                      ),
                    // одиночное фото в последней строке — на всю ширину
                    if (row.length == 1) const Spacer(),
                  ],
                ),
              if (cap.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(
                      left: 6, right: 6, bottom: 4, top: 3),
                  child: Text(cap,
                      style: TextStyle(
                          fontSize:
                              ChatAppearanceManager.instance.messageFontSize,
                          color: me
                              ? Colors.white
                              : theme.isDark
                                  ? Colors.white
                                  : Colors.black87)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeedRow(List<Map<String, dynamic>> items, int idx) {
    final m = items[idx];
    final cfg = ChatAppearanceManager.instance;
    final int id = m['id'] ?? 0;
    final bool me = m['is_outgoing'] == true;
    final theme = VolnaThemeManager.instance.current;

    // Служебные события Telegram — центральная пилюля вместо пузыря
    final String svcKind = (m['content']?['@type'] ?? '').toString();
    if (_isServiceKind(svcKind)) {
      return _buildServiceChip(m, svcKind, theme);
    }
    // Группировка фото-альбомов TDLib (media_album_id): рисуем одной сеткой
    final int albumId = _albumIdOf(m);
    if (albumId != 0 && (m['content']?['@type'] == 'messagePhoto')) {
      if (idx > 0 &&
          _albumIdOf(items[idx - 1]) == albumId &&
          ((items[idx - 1]['is_outgoing'] ?? false) == me)) {
        // Уже нарисовано более новым сообщением этой группы
        return const SizedBox.shrink();
      }
      final List<Map<String, dynamic>> group = [m];
      int k = idx;
      while (k + 1 < items.length && group.length < 10) {
        final n = items[k + 1];
        final int nAlbum = _albumIdOf(n);
        final String nKind = (n['content']?['@type'] ?? '').toString();
        if (nAlbum != albumId ||
            nKind != 'messagePhoto' ||
            (n['is_outgoing'] ?? false) != me) break;
        group.add(n);
        k++;
      }
      if (group.length > 1) return _buildAlbum(group);
    }
    final target = tgService.getReplyTarget(m);
    final reactions = tgService.getReactionsForMessage(m);
    final chat = tgService.chats
        .cast<Map<String, dynamic>?>()
        .firstWhere((c) => c?['id'] == widget.chatId, orElse: () => null);
    final String chatType = chat?['type']?['@type']?.toString() ?? '';
    final bool isChannel = chatType == 'chatTypeSupergroup' &&
        (chat?['type']?['is_channel'] == true);
    final bool isGroupLike =
        chatType == 'chatTypeSupergroup' || chatType == 'chatTypeBasicGroup';
    final int views = (m['interaction_info']?['view_count'] ?? 0) as int;
    final int? msgDate = m['date'] as int?;
    final bool isRead =
        me && id > 0 && id <= (tgService.lastReadOutboxIds[widget.chatId] ?? 0);

    // «Голые» сообщения без пузыря — как в Telegram: стикеры, GIF,
    // видеосообщения-кружки, видео без подписи и эмодзи-строки
    final String rowKind = (m['content']?['@type'] ?? '').toString();
    final String rowText = _extractCaptionOrText(m).trim();
    final bool naked =
        (rowKind == 'messageSticker' && _realCaption(m).isEmpty) ||
            (rowKind == 'messageAnimation' && _realCaption(m).isEmpty) ||
            (rowKind == 'messageVideoNote') ||
            (rowKind == 'messageVideo' && _realCaption(m).isEmpty) ||
            (rowKind == 'messageText' && _isJumboEmoji(rowText));
    final Color timeColor = naked
        ? (theme.isDark ? Colors.white60 : Colors.black54)
        : (theme.isDark ? Colors.white54 : Colors.black45);

    // Автор: пользователь (группы) или канал (посты каналов)
    String authorName = '';
    final sender = m['sender_id'] as Map<String, dynamic>?;
    if (!me) {
      if (sender?['@type'] == 'messageSenderUser') {
        authorName = tgService.getUserName((sender?['user_id'] ?? 0) as int);
      } else if (sender?['@type'] == 'messageSenderChat') {
        final sChat = tgService.chats.cast<Map<String, dynamic>?>().firstWhere(
            (c) => c?['id'] == sender?['chat_id'],
            orElse: () => null);
        authorName = sChat?['title']?.toString() ?? '';
      }
    }

    return Dismissible(
      key: ValueKey('row_$id'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        margin: const EdgeInsets.symmetric(vertical: 3, horizontal: 8),
        padding: const EdgeInsets.only(right: 18),
        decoration: BoxDecoration(
          color: theme.primary.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(cfg.bubbleRadius),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.reply, color: theme.primary),
            const SizedBox(width: 6),
            Text('Ответить',
                style: TextStyle(
                    color: theme.primary, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
      confirmDismiss: (_) async {
        setState(() {
          _editingMessage = null;
          _replyingMessage = m;
        });
        return false;
      },
      child: Align(
        alignment: me ? Alignment.centerRight : Alignment.centerLeft,
        child: GestureDetector(
          onLongPress: () => MessageActionsOverlay.show(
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
            onEdit: () {
              _editingMessage = m;
              _msgCtrl.text = _extractCaptionOrText(m);
            },
          ),
          onDoubleTap: () => _quickLike(m),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 3, horizontal: 8),
            constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.78),
            padding: naked
                ? const EdgeInsets.symmetric(horizontal: 2, vertical: 2)
                : const EdgeInsets.all(10),
            decoration: naked
                ? null
                : BoxDecoration(
                    gradient: _highlightedMsgId == id
                        ? LinearGradient(colors: [theme.primary, theme.primary])
                        : LinearGradient(
                            colors: me
                                ? theme.myBubbleGradient
                                : theme.peerBubbleGradient),
                    // «Хвост» пузыря: у исходящих срезан нижний правый угол,
                    // у входящих — нижний левый
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(cfg.bubbleRadius),
                      topRight: Radius.circular(cfg.bubbleRadius),
                      bottomLeft: Radius.circular(
                          me ? cfg.bubbleRadius : cfg.bubbleRadius * 0.35),
                      bottomRight: Radius.circular(
                          me ? cfg.bubbleRadius * 0.35 : cfg.bubbleRadius),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: theme.isDark
                            ? Colors.black.withValues(alpha: 0.3)
                            : theme.primary.withValues(alpha: 0.12),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (target != null)
                  GestureDetector(
                    onTap: () => _jumpToReply(target['id'] as int, items),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                          vertical: 4, horizontal: 8),
                      decoration: BoxDecoration(
                        color: theme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(_extractCaptionOrText(target),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style:
                              TextStyle(color: theme.primary, fontSize: 12.5)),
                    ),
                  ),
                if (authorName.isNotEmpty && (isChannel || isGroupLike)) ...[
                  Text(authorName,
                      style: TextStyle(
                          color: _accent,
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 2),
                ],
                _renderMessageBody(m, me),
                if (reactions.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final r in reactions)
                        TweenAnimationBuilder<double>(
                          key: ValueKey('react_${id}_${r['type']?['emoji']}'),
                          tween: Tween(begin: 0.0, end: 1.0),
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.elasticOut,
                          builder: (_, v, ch) => Transform.scale(
                              scale: 0.4 + 0.6 * v,
                              child: ch ?? const SizedBox.shrink()),
                          child: GestureDetector(
                            onTap: () => tgService.toggleReaction(
                                widget.chatId,
                                id,
                                (r['type']?['emoji'] ?? '👍').toString(),
                                r['is_chosen'] == true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: (r['is_chosen'] == true)
                                    ? theme.primary.withValues(alpha: 0.28)
                                    : theme.primary.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${(r['type']?['emoji'] ?? '👍')} ${r['total_count'] ?? 0}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: (r['is_chosen'] == true)
                                      ? theme.primary
                                      : (theme.isDark
                                          ? Colors.white70
                                          : Colors.black54),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (isChannel) ...[
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: _openLinkedChat,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.chat_bubble_outline,
                            size: 18, color: theme.primary),
                        const SizedBox(width: 8),
                        Text('Прокомментировать',
                            style: TextStyle(
                                color: theme.primary,
                                fontWeight: FontWeight.w600,
                                fontSize: 14)),
                        const SizedBox(width: 6),
                        const Icon(Icons.chevron_right,
                            color: Colors.grey, size: 20),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isChannel && views > 0) ...[
                      Text('👁 $views',
                          style: TextStyle(
                              fontSize: 11.5,
                              color: theme.isDark
                                  ? Colors.white54
                                  : Colors.black45)),
                      const SizedBox(width: 8),
                    ],
                    Text(_fmtClock(msgDate),
                        style: TextStyle(
                            fontSize: 11.5,
                            color: timeColor,
                            shadows: naked
                                ? const [
                                    Shadow(color: Colors.black38, blurRadius: 4)
                                  ]
                                : null)),
                    if (me) ...[
                      const SizedBox(width: 4),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 260),
                        transitionBuilder: (child, anim) => ScaleTransition(
                          scale:
                              anim.drive(Tween<double>(begin: 0.5, end: 1.0)),
                          child: child,
                        ),
                        child: Icon(
                          isRead ? Icons.done_all : Icons.done,
                          key: ValueKey('chk_${m['id']}_$isRead'),
                          size: 14,
                          color: isRead
                              ? theme.primary
                              : (theme.isDark
                                  ? Colors.white38
                                  : Colors.black38),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Плавное появление сообщения при первом построении
  Widget _animateIn(String key, Widget child) {
    return TweenAnimationBuilder<double>(
      key: ValueKey('anim_$key'),
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      builder: (_, v, ch) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(
            offset: Offset(0, 14 * (1 - v)),
            child: ch ?? const SizedBox.shrink()),
      ),
      child: child,
    );
  }

  BoxDecoration _chatWallpaper(
      VolnaThemePreset theme, ChatAppearanceManager cfg) {
    final colors = [
      [theme.scaffoldBg, theme.scaffoldBg],
      [theme.scaffoldBg, theme.primary.withValues(alpha: 0.14)],
      [theme.scaffoldBg, theme.secondary.withValues(alpha: 0.16)],
    ];
    final idx = cfg.wallpaperIndex % 4;
    if (idx == 3)
      return BoxDecoration(
          color: theme.scaffoldBg); // амбиент: рисует AmbientWallpaper
    return BoxDecoration(
      gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors[idx]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        tgService,
        VolnaThemeManager.instance,
        ChatAppearanceManager.instance
      ]),
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        final chat = tgService.chats
            .cast<Map<String, dynamic>?>()
            .firstWhere((c) => c?['id'] == widget.chatId, orElse: () => null);
        final msgs = tgService.activeChatMessages;
        List<Map<String, dynamic>> visible = msgs;
        if (_isSearching) {
          final q = _searchCtrl.text.trim().toLowerCase();
          if (q.isNotEmpty) {
            visible = msgs
                .where(
                    (m) => _extractCaptionOrText(m).toLowerCase().contains(q))
                .toList();
          }
        }
        final List<Map<String, dynamic>> serverRes = (_isSearching &&
                _searchCtrl.text.trim().length >= 2 &&
                visible.isEmpty)
            ? tgService.searchResults
            : <Map<String, dynamic>>[];
        final Map<String, dynamic>? pin =
            tgService.pinnedMessages[widget.chatId];
        final cfg = ChatAppearanceManager.instance;
        final BoxDecoration chatBg = _chatWallpaper(theme, cfg);
        final bool pbActive = GlobalPlayback.instance.currentPath != null;
        return Scaffold(
          appBar: _buildTopBar(
              theme,
              tgService.blockedByPeerChatIds.contains(widget.chatId)
                  ? 'был(а) давно'
                  : tgService.getChatSubtitle(chat)),
          body: Container(
            decoration: chatBg,
            child: Stack(
              children: [
                if (cfg.wallpaperIndex % 4 == 3) AmbientWallpaper(theme: theme),
                Column(
                  children: [
                    if (pbActive) PlaybackBanner(compact: false),
                    if (_isSearching && _searchCtrl.text.trim().isNotEmpty)
                      Container(
                        width: double.infinity,
                        color: theme.primary.withValues(alpha: 0.12),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                visible.isEmpty
                                    ? 'Ничего не найдено'
                                    : 'Найдено сообщений: ${visible.length}',
                                style: TextStyle(
                                    color: theme.primary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (visible.isNotEmpty) ...[
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.keyboard_arrow_up,
                                    size: 20),
                                color: theme.primary,
                                onPressed: () => _searchJump(-1, visible),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.keyboard_arrow_down,
                                    size: 20),
                                color: theme.primary,
                                onPressed: () => _searchJump(1, visible),
                              ),
                            ],
                          ],
                        ),
                      ),
                    if (pin != null)
                      Container(
                        margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                        decoration: BoxDecoration(
                          color: theme.isDark ? theme.surfaceBg : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: theme.primary.withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.push_pin,
                                size: 16, color: theme.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: GestureDetector(
                                onTap: () =>
                                    _jumpToReply((pin['id'] ?? 0) as int, msgs),
                                child: Text(
                                  _extractCaptionOrText(pin),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: theme.isDark
                                          ? Colors.white70
                                          : Colors.black87),
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.close, size: 16),
                              onPressed: () => tgService.unpinMessage(
                                  widget.chatId, (pin['id'] ?? 0) as int),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: serverRes.isNotEmpty
                          ? ListView.builder(
                              itemCount: serverRes.length,
                              padding: const EdgeInsets.all(8),
                              itemBuilder: (_, i) {
                                final msg = serverRes[i];
                                final bool isOut = msg['is_outgoing'] == true;
                                final dt = DateTime.fromMillisecondsSinceEpoch(
                                    (msg['date'] ?? 0) * 1000);
                                final String when =
                                    '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
                                return ListTile(
                                  leading: Icon(
                                      isOut
                                          ? Icons.arrow_outward
                                          : Icons.call_received_outlined,
                                      color: theme.primary,
                                      size: 18),
                                  title: Text(_extractCaptionOrText(msg),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 13.5)),
                                  subtitle: Text(when,
                                      style: const TextStyle(fontSize: 11)),
                                  onTap: () {
                                    final int targetId = msg['id'] as int;
                                    final int pos = visible
                                        .indexWhere((x) => x['id'] == targetId);
                                    if (pos >= 0) {
                                      setState(() => _isSearching = false);
                                      _jumpToReply(targetId, visible);
                                    } else {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(const SnackBar(
                                              content: Text(
                                                  'Сообщение далеко в истории — прокрутите к нему вручную')));
                                    }
                                  },
                                );
                              },
                            )
                          : NotificationListener<ScrollEndNotification>(
                              onNotification: (n) {
                                if (n.metrics.extentAfter < 300)
                                  tgService.loadOlderMessages();
                                return false;
                              },
                              child: ListView.builder(
                                reverse: true,
                                controller: _scrollCtrl,
                                itemCount: visible.length,
                                itemBuilder: (_, i) {
                                  Widget row = _animateIn(
                                    '${visible[i]['id']}_${visible[i]['is_outgoing'] == true}',
                                    _buildDaySeparatedRow(visible, i),
                                  );
                                  // Отметка «прочитано»: аватар собеседника под последним исходящим сообщением
                                  if (i == 0 && visible.isNotEmpty) {
                                    final first = visible[0];
                                    final bool isOut =
                                        first['is_outgoing'] == true;
                                    final int lastRead = tgService
                                            .lastReadOutboxIds[widget.chatId] ??
                                        0;
                                    if (isOut &&
                                        (first['id'] as int) <= lastRead) {
                                      final chat = tgService.chats
                                          .cast<Map<String, dynamic>?>()
                                          .firstWhere(
                                              (c) => c?['id'] == widget.chatId,
                                              orElse: () => null);
                                      final String? peerAvatar = tgService
                                          .getFilePath(chat?['photo']?['small']
                                              as Map<String, dynamic>?);
                                      row = Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          row,
                                          Padding(
                                            padding: const EdgeInsets.only(
                                                right: 12, top: 1, bottom: 3),
                                            child: CircleAvatar(
                                              radius: 8,
                                              backgroundColor: theme.secondary
                                                  .withValues(alpha: 0.25),
                                              backgroundImage: peerAvatar !=
                                                      null
                                                  ? FileImage(File(peerAvatar))
                                                  : null,
                                              child: peerAvatar == null
                                                  ? null
                                                  : null,
                                            ),
                                          ),
                                        ],
                                      );
                                    }
                                  }
                                  return row;
                                },
                              ),
                            ),
                    ),
                    if (_replyingMessage != null)
                      ListTile(
                        dense: true,
                        title: Text(_extractCaptionOrText(_replyingMessage!),
                            maxLines: 1),
                        trailing: IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () =>
                                setState(() => _replyingMessage = null)),
                      ),
                    if (tgService.blockedByPeerChatIds.contains(widget.chatId))
                      // Меня заблокировали: поле ввода заменяет баннер
                      Container(
                        margin: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 15),
                        decoration: BoxDecoration(
                          color: theme.isDark ? theme.surfaceBg : Colors.white,
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(
                              color: theme.isDark
                                  ? Colors.white10
                                  : Colors.black12),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.block,
                                color: Colors.redAccent, size: 22),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                  'Данный пользователь заблокировал Вас',
                                  style: TextStyle(
                                      fontSize: 14,
                                      color: theme.isDark
                                          ? Colors.white70
                                          : Colors.black54)),
                            ),
                          ],
                        ),
                      )
                    else if (tgService.blockedChatIds.contains(widget.chatId))
                      // Я заблокировал юзера: кнопка «Разблокировать»
                      Container(
                        margin: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: TapScale(
                                scale: 0.96,
                                onTap: () {
                                  final chat = tgService.chats
                                      .cast<Map<String, dynamic>?>()
                                      .firstWhere(
                                          (c) => c?['id'] == widget.chatId,
                                          orElse: () => null);
                                  final int uid =
                                      ((chat?['type']?['user_id'] ?? 0) as int);
                                  if (uid > 0) {
                                    tgService.setMessageSenderBlocked(
                                        uid, false);
                                  }
                                },
                                child: Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 14),
                                  decoration: BoxDecoration(
                                    color: theme.isDark
                                        ? theme.surfaceBg
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(26),
                                    border: Border.all(
                                        color: theme.primary
                                            .withValues(alpha: 0.5)),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.block,
                                          color: Colors.redAccent, size: 20),
                                      const SizedBox(width: 8),
                                      Text('Разблокировать и написать',
                                          style: TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w600,
                                              color: theme.primary)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        margin: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: theme.isDark ? theme.surfaceBg : Colors.white,
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(
                              color: theme.isDark
                                  ? Colors.white10
                                  : Colors.black12),
                        ),
                        child: Row(
                          children: [
                            TapScale(
                              scale: 0.82,
                              child: IconButton(
                                  icon:
                                      const Icon(Icons.emoji_emotions_outlined),
                                  onPressed: () => setState(() =>
                                      _showMediaPanel = !_showMediaPanel)),
                            ),
                            TapScale(
                              scale: 0.82,
                              child: IconButton(
                                icon: const Icon(Icons.attach_file),
                                onPressed: () =>
                                    ChatFloatingMenus.showAttachmentSheet(
                                  context: context,
                                  onPickGallery: _sendFromGallery,
                                  onPickFile: _sendDocument,
                                  onPickMusic: _sendMusic,
                                  onSendLocation: _sendLocation,
                                  onSendContact: _sendContactDialog,
                                  onCreatePoll: _createPollDialog,
                                  onSendLink: _sendLinkDialog,
                                ),
                              ),
                            ),
                            Expanded(
                                child: TextField(
                                    controller: _msgCtrl,
                                    decoration: const InputDecoration(
                                        hintText: 'Сообщение'))),
                            if (_isRecordingVoice) ...[
                              Text(_fmtRecordTime(),
                                  style: const TextStyle(
                                      color: Colors.redAccent,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12)),
                              TapScale(
                                scale: 0.82,
                                child: IconButton(
                                  tooltip: 'Отменить запись',
                                  icon: const Icon(Icons.delete_outline,
                                      color: Colors.redAccent),
                                  onPressed: () =>
                                      _finishVoiceCapture(discard: true),
                                ),
                              ),
                              PulseIcon(
                                max: 1.22,
                                period: const Duration(milliseconds: 700),
                                child: IconButton(
                                  tooltip: 'Отправить голосовое',
                                  icon: const Icon(Icons.send,
                                      color: Color(0xFF00F5D4)),
                                  onPressed: () => _finishVoiceCapture(),
                                ),
                              ),
                            ] else ...[
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 220),
                                transitionBuilder: (child, anim) =>
                                    ScaleTransition(
                                  scale: anim.drive(
                                      Tween<double>(begin: 0.55, end: 1.0)),
                                  child: FadeTransition(
                                      opacity: anim, child: child),
                                ),
                                child: TapScale(
                                  key: _msgCtrl.text.trim().isEmpty
                                      ? const ValueKey('ic_mic')
                                      : const ValueKey('ic_send'),
                                  scale: 0.8,
                                  child: _msgCtrl.text.trim().isEmpty
                                      ? IconButton(
                                          tooltip: 'Голосовое сообщение',
                                          icon: const Icon(
                                              Icons.mic_none_rounded),
                                          onPressed: _beginVoiceCapture,
                                        )
                                      : IconButton(
                                          icon:
                                              Icon(Icons.send, color: _accent),
                                          onPressed: () {
                                            if (_editingMessage != null) {
                                              final editKind =
                                                  (_editingMessage!['content']
                                                      as Map<String,
                                                          dynamic>?)?['@type'];
                                              if (editKind == 'messagePhoto') {
                                                tgService.editMessageCaption(
                                                    widget.chatId,
                                                    _editingMessage!['id']
                                                        as int,
                                                    _msgCtrl.text);
                                              } else {
                                                tgService.editTextMessage(
                                                    widget.chatId,
                                                    _editingMessage!['id']
                                                        as int,
                                                    _msgCtrl.text);
                                              }
                                              setState(
                                                  () => _editingMessage = null);
                                            } else if (_replyingMessage !=
                                                null) {
                                              tgService.sendReplyMessage(
                                                  widget.chatId,
                                                  _msgCtrl.text,
                                                  _replyingMessage!['id']
                                                      as int);
                                              setState(() =>
                                                  _replyingMessage = null);
                                            } else {
                                              tgService.sendTextMessage(
                                                  widget.chatId, _msgCtrl.text);
                                            }
                                            _msgCtrl.clear();
                                          },
                                        ),
                                ),
                              ),
                              TapScale(
                                scale: 0.82,
                                child: IconButton(
                                  tooltip: 'Видеосообщение (кружок)',
                                  icon: const Icon(
                                      Icons.video_camera_back_outlined),
                                  onPressed: _recordVideoCircle,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    if (_showMediaPanel)
                      SizedBox(
                        height: 220,
                        child: MediaPickerPanel(
                          tgService: tgService,
                          chatId: widget.chatId,
                          onEmojiSelected: (e) => _msgCtrl.text += e,
                          onPostcardSelected: (card) {
                            Future<String> future =
                                PostcardGenerator.renderToPng(card);
                            future.then((path) {
                              tgService.sendPhotoMessage(widget.chatId, path,
                                  'Открытка: ${card.title}');
                            });
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Плеер GIF/видео-стикеров: зацикленное автоматическое видео.
class _GifPlayer extends StatefulWidget {
  final String path;
  final double width;
  final bool isSticker;
  const _GifPlayer(
      {required this.path, required this.width, this.isSticker = false});

  @override
  State<_GifPlayer> createState() => _GifPlayerState();
}

class _GifPlayerState extends State<_GifPlayer> {
  VideoPlayerController? _ctrl;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _GifPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _load();
  }

  Future<void> _load() async {
    final c = VideoPlayerController.file(File(widget.path));
    _ctrl = c;
    try {
      await c.initialize();
      c.setLooping(true);
      await c.setVolume(0.0);
      await c.play();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _ready = false);
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _ctrl;
    if (!_ready || c == null || !c.value.isInitialized) {
      return SizedBox(
        width: widget.width,
        height: widget.width,
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    final double h = c.value.size.height > 0
        ? c.value.size.width > 0
            ? widget.width * c.value.size.height / c.value.size.width
            : widget.width
        : widget.width;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.isSticker ? 12 : 14),
      child: SizedBox(
        width: widget.width,
        height: h,
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: c.value.size.width,
            height: c.value.size.height,
            child: VideoPlayer(c),
          ),
        ),
      ),
    );
  }
}

/// Плитка плеера для голосовых и музыки: воспроизводит через
/// GlobalPlayback — баннер появляется поверх чат-листа и в чате.
/// Плеер аудио и голосовых в стиле Telegram:
/// аудио — обложка, название, исполнитель, прогресс;
/// голосовое — волна (waveform из TDLib) и время справа.
class _PlaybackTile extends StatelessWidget {
  final String? localPath;
  final int durationSec;
  final int chatId;
  final int messageId;
  final String kind;
  final String title;
  final String artist;
  final String? coverPath;
  final String? waveformB64;

  const _PlaybackTile(
      {required this.localPath,
      required this.durationSec,
      required this.chatId,
      required this.messageId,
      required this.kind,
      required this.title,
      this.artist = '',
      this.coverPath,
      this.waveformB64});

  /// Волна голосового приходит из TDLib: base64 байтов, где каждый байт
  /// содержит два 5-битных значения (0..31) — старшие биты первые.
  static List<int> _decodeWaveform(String? b64) {
    if (b64 == null || b64.isEmpty) return const [];
    try {
      final List<int> bytes = base64Decode(b64);
      final List<int> out = <int>[];
      for (final int b in bytes) {
        out.add((b >> 3) & 0x1F);
        out.add(b & 0x1F);
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  String _fmt(int secs) {
    final m = secs ~/ 60;
    final r = secs % 60;
    return '$m:${r.toString().padLeft(2, '0')}';
  }

  Widget _waveformBars(
      List<int> wave, double frac, bool dark, VolnaThemePreset theme) {
    if (wave.isEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: LinearProgressIndicator(
          value: frac > 0 ? frac : null,
          minHeight: 4,
          backgroundColor: dark ? Colors.white12 : Colors.black12,
          valueColor: AlwaysStoppedAnimation<Color>(theme.primary),
        ),
      );
    }
    const int bars = 42;
    final List<int> vals =
        List<int>.generate(bars, (i) => wave[(i * wave.length) ~/ bars]);
    int maxV = 1;
    for (final int v in vals) {
      if (v > maxV) maxV = v;
    }
    final Color rest = dark ? Colors.white24 : Colors.black26;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (int i = 0; i < bars; i++)
        Container(
          width: 2.6,
          margin: const EdgeInsets.symmetric(horizontal: 0.7),
          height: 6 + 22 * (vals[i] / maxV),
          decoration: BoxDecoration(
            color: (i / bars) <= frac ? theme.primary : rest,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
    ]);
  }

  Widget _playButton(GlobalPlayback gp, bool isThis, VolnaThemePreset theme,
      {required IconData icon}) {
    return GestureDetector(
      onTap: localPath == null
          ? null
          : () => GlobalPlayback.instance.play(localPath!,
              chatId: chatId, messageId: messageId, kind: kind, title: title),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: theme.primary.withValues(alpha: 0.16),
          shape: BoxShape.circle,
        ),
        child: localPath == null
            ? SizedBox(
                width: 14,
                height: 14,
                child: Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: theme.primary)))
            : Icon(icon, color: theme.primary, size: 20),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final VolnaThemePreset theme = VolnaThemeManager.instance.current;
    final bool dark = theme.isDark;
    return ListenableBuilder(
      listenable: GlobalPlayback.instance,
      builder: (context, _) {
        final gp = GlobalPlayback.instance;
        final bool isThis =
            gp.currentPath != null && gp.currentPath == localPath;
        final int shown =
            isThis && gp.total.inSeconds > 0 ? gp.total.inSeconds : durationSec;
        final double frac = isThis && gp.total.inMilliseconds > 0
            ? (gp.position.inMilliseconds / gp.total.inMilliseconds)
                .clamp(0.0, 1.0)
            : 0.0;
        final Color subColor = dark ? Colors.white60 : Colors.black45;

        if (kind == 'voice') {
          final wave = _decodeWaveform(waveformB64);
          return Container(
            width: 250,
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(children: [
              Row(children: [
                _playButton(gp, isThis, theme,
                    icon:
                        isThis && gp.playing ? Icons.pause : Icons.graphic_eq),
                const SizedBox(width: 8),
                Expanded(child: _waveformBars(wave, frac, dark, theme)),
                const SizedBox(width: 8),
                Text(_fmt(shown),
                    style: TextStyle(fontSize: 11.5, color: subColor)),
              ]),
            ]),
          );
        }

        // Аудио: карточка как в Telegram — обложка, название, исполнитель
        return Container(
          width: 260,
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(children: [
            Row(children: [
              Stack(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: theme.primary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(9),
                    image: (coverPath != null && coverPath!.isNotEmpty)
                        ? DecorationImage(
                            image: FileImage(File(coverPath!)),
                            fit: BoxFit.cover)
                        : null,
                  ),
                  child: (coverPath == null || coverPath!.isEmpty)
                      ? Icon(Icons.music_note_rounded,
                          size: 22, color: theme.primary)
                      : null,
                ),
                Positioned.fill(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(9),
                      onTap: localPath == null
                          ? null
                          : () => GlobalPlayback.instance.play(localPath!,
                              chatId: chatId,
                              messageId: messageId,
                              kind: kind,
                              title: title),
                      child: Center(
                        child: Icon(
                          isThis && gp.playing ? Icons.pause : Icons.play_arrow,
                          size: 24,
                          color: Colors.white,
                          shadows: const [
                            Shadow(color: Colors.black45, blurRadius: 6)
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: theme.primary)),
                    if (artist.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: subColor)),
                    ],
                  ],
                ),
              ),
              Text(_fmt(shown),
                  style: TextStyle(fontSize: 12, color: subColor)),
            ]),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: frac > 0 ? frac : null,
                minHeight: 4,
                backgroundColor: dark ? Colors.white12 : Colors.black12,
                valueColor: AlwaysStoppedAnimation<Color>(theme.primary),
              ),
            ),
          ]),
        );
      },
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
      appBar: AppBar(backgroundColor: Colors.black),
      body:
          Center(child: InteractiveViewer(child: Image.file(File(imagePath)))),
    );
  }
}

// ================= Амбиентные (живые) обои чата =================

class AmbientWallpaper extends StatefulWidget {
  final VolnaThemePreset theme;
  const AmbientWallpaper({super.key, required this.theme});

  @override
  State<AmbientWallpaper> createState() => _AmbientWallpaperState();
}

class _AmbientWallpaperState extends State<AmbientWallpaper>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 14))
        ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  t.scaffoldBg,
                  t.primary.withValues(alpha: 0.14),
                  t.secondary.withValues(alpha: 0.12),
                  t.scaffoldBg,
                ],
                stops: const [0, 0.35, 0.7, 1],
                transform: GradientRotation(6.283 * _c.value),
              ),
            ),
          ),
        ),
      ),
    );
  }
}