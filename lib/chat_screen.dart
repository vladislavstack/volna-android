import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'main.dart';
import 'postcard_generator.dart';
import 'message_actions_overlay.dart';
import 'chat_menus.dart';
import 'media_panels.dart';
import 'update_and_video.dart';
import 'theme_manager.dart';
import 'chat_settings_screen.dart';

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

  String _fmtTime(int? ts) {
    if (ts == null) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  String _fmtDate(int? ts) {
    if (ts == null) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
    return '${dt.day} ${_months[dt.month]}';
  }

  bool _sameDay(int? a, int? b) {
    if (a == null || b == null) return true;
    final d1 = DateTime.fromMillisecondsSinceEpoch(a * 1000);
    final d2 = DateTime.fromMillisecondsSinceEpoch(b * 1000);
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
    final cfg = ChatAppearanceManager.instance;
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
          gradient: LinearGradient(
            colors: bgColors[cfg.wallpaperIndex % bgColors.length],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              Column(
                children: [
                  if (_isSearching)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(color: theme.surfaceBg, borderRadius: BorderRadius.circular(28), border: Border.all(color: theme.primary)),
                        child: Row(
                          children: [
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
                            decoration: BoxDecoration(color: theme.surfaceBg, shape: BoxShape.circle, border: Border.all(color: theme.primary.withValues(alpha: 0.35))),
                            child: IconButton(icon: Icon(Icons.arrow_back, color: theme.isDark ? Colors.white : Colors.black87), onPressed: () => Navigator.pop(context)),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PeerProfileScreen(tgService: tgService, chatId: widget.chatId, chatTitle: widget.chatTitle, avatarPath: widget.avatarPath))),
                              child: ListenableBuilder(
                                listenable: tgService,
                                builder: (_, __) {
                                  final chatObj = tgService.chats.cast<Map<String, dynamic>?>().firstWhere((c) => c?['id'] == widget.chatId, orElse: () => null);
                                  final sub = tgService.getChatSubtitle(chatObj);
                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(color: theme.surfaceBg, borderRadius: BorderRadius.circular(28), border: Border.all(color: theme.primary.withValues(alpha: 0.35))),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 19,
                                          backgroundColor: theme.secondary.withValues(alpha: 0.25),
                                          backgroundImage: widget.avatarPath != null ? FileImage(File(widget.avatarPath!)) : null,
                                          child: widget.avatarPath == null ? Text(widget.chatTitle.isNotEmpty ? widget.chatTitle[0].toUpperCase() : '?') : null,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(widget.chatTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
                                              if (sub.isNotEmpty)
                                                Text(
                                                  sub,
                                                  style: TextStyle(fontSize: 12, color: sub == 'в сети' ? theme.primary : (theme.isDark ? Colors.white54 : Colors.black54)),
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
                            decoration: BoxDecoration(color: theme.surfaceBg, borderRadius: BorderRadius.circular(28), border: Border.all(color: theme.secondary.withValues(alpha: 0.45))),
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
                                    onWallpaperTap: () => cfg.update(() => cfg.wallpaperIndex = (cfg.wallpaperIndex + 1) % 3),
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
                        decoration: BoxDecoration(color: theme.surfaceBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: theme.primary.withValues(alpha: 0.45))),
                        child: Row(
                          children: [
                            Icon(Icons.push_pin, color: theme.primary, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Закреплённое сообщение', style: TextStyle(color: theme.primary, fontSize: 11.5, fontWeight: FontWeight.bold)),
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
                              final sizes = content?['photo']?['sizes'] as List<dynamic>? ?? [];
                              final path = sizes.isNotEmpty ? tgService.getFilePath((sizes.last as Map<String, dynamic>)['photo'] as Map<String, dynamic>?) : null;
                              final cap = content?['caption']?['text']?.toString() ?? '';
                              body = Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (path != null)
                                    GestureDetector(
                                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FullScreenImageViewer(imagePath: path))),
                                      child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(File(path), width: 230, fit: BoxFit.cover)),
                                    )
                                  else
                                    const Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()),
                                  if (cap.isNotEmpty) ...[const SizedBox(height: 6), Text(cap, style: TextStyle(fontSize: cfg.messageFontSize))],
                                ],
                              );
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
                              body = path != null ? Image.file(File(path), width: 140, height: 140) : Text(content?['sticker']?['emoji']?.toString() ?? '😊', style: const TextStyle(fontSize: 64));
                            } else {
                              body = Text(content?['text']?['text']?.toString() ?? '[Вложение]', style: TextStyle(fontSize: cfg.messageFontSize));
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
                                                topLeft: Radius.circular(cfg.bubbleRadius),
                                                topRight: Radius.circular(cfg.bubbleRadius),
                                                bottomLeft: Radius.circular(isMe ? cfg.bubbleRadius : 5),
                                                bottomRight: Radius.circular(isMe ? 5 : cfg.bubbleRadius),
                                              ),
                                              border: Border.all(color: isMe ? theme.primary.withValues(alpha: 0.55) : theme.secondary.withValues(alpha: 0.45)),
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
                                                        color: ch ? theme.primary.withValues(alpha: 0.25) : (theme.isDark ? Colors.white10 : Colors.black12),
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
                                                  Text('изм. ', style: TextStyle(fontSize: 10.5, color: theme.isDark ? Colors.white38 : Colors.black38)),
                                                Text(_fmtTime(date), style: TextStyle(fontSize: 10.5, color: theme.isDark ? Colors.white54 : Colors.black54)),
                                                if (isMe) ...[
                                                  const SizedBox(width: 4),
                                                  Icon(
                                                    m['is_offline_pending'] == true ? Icons.access_time : (isRead ? Icons.done_all : Icons.done),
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
                        decoration: BoxDecoration(color: theme.surfaceBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: theme.primary.withValues(alpha: 0.5))),
                        child: Text(_modeHintText!, style: const TextStyle(fontSize: 12.5)),
                      ),
                    ),
                  if (_isRecordingVoice && !_isVoiceLocked)
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        margin: const EdgeInsets.only(right: 16, bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: theme.surfaceBg, borderRadius: BorderRadius.circular(24), border: Border.all(color: theme.primary)),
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
                      decoration: BoxDecoration(color: theme.surfaceBg, borderRadius: const BorderRadius.vertical(top: Radius.circular(16)), border: Border.all(color: theme.primary.withValues(alpha: 0.4))),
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
                            decoration: BoxDecoration(color: theme.surfaceBg, borderRadius: BorderRadius.circular(28), border: Border.all(color: theme.primary.withValues(alpha: 0.35))),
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
                                        icon: Icon(_showMediaPanel ? Icons.keyboard : Icons.emoji_emotions_outlined, color: theme.primary, size: 23),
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
                ],
              ),
              if (_isRecordingVideoCircle)
                LiveVideoCircleRecorder(
                  onCancel: () => setState(() => _isRecordingVideoCircle = false),
                  onFinished: (videoPath, durationSec) {
                    setState(() => _isRecordingVideoCircle = false);
                    tgService.sendVideoNoteMessage(widget.chatId, videoPath, durationSec);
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
