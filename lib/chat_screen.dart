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
import 'chat_profile_screen.dart';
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
    '', 'января', 'февраля', 'марта', 'апреля', 'мая', 'июня',
    'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря'
  ];
  @override
  void initState() {
    super.initState();
    tgService.openChat(widget.chatId);
    tgService.requestSupergroupFull(widget.chatId);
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
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _jumpToReply(int targetId, List<Map<String, dynamic>> list) {
    final pos = list.indexWhere((x) => x['id'] == targetId);
    if (pos < 0 || !_scrollCtrl.hasClients) return;
    _scrollCtrl.animateTo(pos * 74.0, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
    setState(() => _highlightedMsgId = targetId);
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted && _highlightedMsgId == targetId) setState(() => _highlightedMsgId = null);
    });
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
    if (kind == 'messagePhoto') return c?['caption']?['text']?.toString() ?? 'Фотография';
    if (kind == 'messageVideo' || kind == 'messageVideoNote') return 'Видеосообщение';
    if (kind == 'messageVoiceNote') return 'Голосовое сообщение';
    if (kind == 'messageSticker') return '${c?['sticker']?['emoji'] ?? '😊'} Стикер';
    if (kind == 'messageDocument') return c?['document']?['file_name']?.toString() ?? 'Документ';
    if (kind == 'messageAudio') return c?['audio']?['title']?.toString() ?? 'Аудиозапись';
    if (kind == 'messageAnimation') return 'GIF-анимация';
    return 'Сообщение';
  }
  void _showHintBanner(String label) {
    _hintTimer?.cancel();
    setState(() => _modeHintText = label);
    _hintTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _modeHintText = null);
    });
  }

  Future<void> _sendFromGallery() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked != null) {
      setState(() => _sendingMedia = true);
      tgService.sendPhotoMessage(widget.chatId, picked.path, '');
      if (mounted) setState(() => _sendingMedia = false);
    }
  }

  Future<void> _beginVoiceCapture() async {
    if (await _audioRecorder.hasPermission()) {
      final folder = await getTemporaryDirectory();
      final outPath = '${folder.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _audioRecorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: outPath);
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
      tgService.sendVoiceMessage(widget.chatId, outPath, durationSec);
    }
  }

  Widget _renderMessageBody(Map<String, dynamic> msg, bool isOutgoing) {
    final c = msg['content'] as Map<String, dynamic>?;
    final kind = c?['@type']?.toString() ?? '';
    final cfg = ChatSettingsManager.instance;
    final theme = VolnaThemeManager.instance.current;

    if (kind == 'messageText') {
      return Text(c?['text']?['text']?.toString() ?? '', style: TextStyle(fontSize: cfg.messageFontSize));
    }
    if (kind == 'messagePhoto') {
      final sizes = c?['photo']?['sizes'] as List<dynamic>? ?? [];
      final localPath = sizes.isNotEmpty ? tgService.getFilePath(sizes.last['photo'] as Map<String, dynamic>?) : null;
      final cap = c?['caption']?['text']?.toString() ?? '';
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (localPath != null)
          GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => FullScreenImageViewer(imagePath: localPath))),
            child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(File(localPath), width: 220, fit: BoxFit.cover)),
          )
        else
          const SizedBox(width: 180, height: 120, child: Center(child: CircularProgressIndicator())),
        if (cap.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 5), child: Text(cap, style: TextStyle(fontSize: cfg.messageFontSize))),
      ]);
    }
    if (kind == 'messageSticker') {
      final localPath = tgService.getFilePath(c?['sticker']?['sticker'] as Map<String, dynamic>?);
      return localPath != null ? Image.file(File(localPath), width: 135, height: 135) : Text(c?['sticker']?['emoji'] ?? '😊', style: const TextStyle(fontSize: 52));
    }
    if (kind == 'messageAnimation') {
      final localPath = tgService.getFilePath(c?['animation']?['animation'] as Map<String, dynamic>?);
      return localPath != null ? Image.file(File(localPath), width: 210, fit: BoxFit.cover) : const Text('👾 GIF-анимация');
    }
    if (kind == 'messageVoiceNote') {
      final localPath = tgService.getFilePath(c?['voice_note']?['voice'] as Map<String, dynamic>?);
      return VoiceMessagePlayer(filePath: localPath, durationSec: c?['voice_note']?['duration'] ?? 1, isOutgoing: isOutgoing);
    }
    if (kind == 'messageVideoNote' || kind == 'messageVideo') {
      final fileObj = kind == 'messageVideoNote' ? c?['video_note']?['video'] : c?['video']?['video'];
      final dur = kind == 'messageVideoNote' ? (c?['video_note']?['duration'] ?? 3) : (c?['video']?['duration'] ?? 3);
      return VideoCirclePlayer(filePath: tgService.getFilePath(fileObj as Map<String, dynamic>?), durationSec: dur);
    }
    if (kind == 'messageDocument') {
      final doc = c?['document'] as Map<String, dynamic>?;
      final fName = doc?['file_name']?.toString() ?? 'Документ';
      tgService.getFilePath(doc?['document'] as Map<String, dynamic>?);
      return Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.insert_drive_file_rounded, color: theme.primary, size: 28),
        const SizedBox(width: 8),
        Flexible(child: Text(fName, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
      ]);
    }
    if (kind == 'messageAudio') {
      final aud = c?['audio'] as Map<String, dynamic>?;
      final title = aud?['title']?.toString() ?? aud?['file_name']?.toString() ?? 'Аудиозапись';
      final localPath = tgService.getFilePath(aud?['audio'] as Map<String, dynamic>?);
      return VoiceMessagePlayer(filePath: localPath, durationSec: aud?['duration'] ?? 1, isOutgoing: isOutgoing);
    }
    return Text(_extractCaptionOrText(msg), style: TextStyle(fontSize: cfg.messageFontSize));
  }

  PreferredSizeWidget _buildTopBar(dynamic theme, String statusSub) {
    return AppBar(
      backgroundColor: theme.surfaceBg,
      titleSpacing: 0,
      title: _isSearching
          ? TextField(
              controller: _searchCtrl,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Поиск в чате...', border: InputBorder.none),
            )
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ChatProfileScreen(chatId: widget.chatId, chatTitle: widget.chatTitle, avatarPath: widget.avatarPath),
                ),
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
                      Text(widget.chatTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      if (statusSub.isNotEmpty)
                        Text(statusSub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: statusSub == 'в сети' ? theme.primary : Colors.grey)),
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
            if (!_isSearching) _searchCtrl.clear();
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
            onWallpaperTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChatSettingsScreen())),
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
        const SnackBar(content: Text('Загружаю чат обсуждения — нажмите ещё раз через пару секунд')),
      );
      return;
    }
    final chat = tgService.chats
        .cast<Map<String, dynamic>?>()
        .firstWhere((c) => c?['id'] == lid, orElse: () => null);
    final avatar = tgService.getFilePath(chat?['photo']?['small'] as Map<String, dynamic>?);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(chatId: lid, chatTitle: chat?['title']?.toString() ?? 'Обсуждение', avatarPath: avatar),
      ),
    );
  }

  Widget _buildFeedRow(List<Map<String, dynamic>> items, int idx) {
    final m = items[idx];
    final int id = m['id'] ?? 0;
    final bool me = m['is_outgoing'] == true;
    final theme = VolnaThemeManager.instance.current;
    final target = tgService.getReplyTarget(m);
    final reactions = tgService.getReactionsForMessage(m);
    final chat = tgService.chats
        .cast<Map<String, dynamic>?>()
        .firstWhere((c) => c?['id'] == widget.chatId, orElse: () => null);
    final String chatType = chat?['type']?['@type']?.toString() ?? '';
    final bool isChannel = chatType == 'chatTypeSupergroup' && (chat?['type']?['is_channel'] == true);
    final bool isGroupLike = chatType == 'chatTypeSupergroup' || chatType == 'chatTypeBasicGroup';
    final int views = (m['interaction_info']?['view_count'] ?? 0) as int;
    final int? msgDate = m['date'] as int?;

    // Автор: пользователь (группы) или канал (посты каналов)
    String authorName = '';
    final sender = m['sender_id'] as Map<String, dynamic>?;
    if (!me) {
      if (sender?['@type'] == 'messageSenderUser') {
        authorName = tgService.getUserName((sender?['user_id'] ?? 0) as int);
      } else if (sender?['@type'] == 'messageSenderChat') {
        final sChat = tgService.chats
            .cast<Map<String, dynamic>?>()
            .firstWhere((c) => c?['id'] == sender?['chat_id'], orElse: () => null);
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
          borderRadius: BorderRadius.circular(ChatSettingsManager.instance.bubbleRadius),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.reply, color: theme.primary),
            const SizedBox(width: 6),
            Text('Ответить', style: TextStyle(color: theme.primary, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
      confirmDismiss: (_) async {
        setState(() { _editingMessage = null; _replyingMessage = m; });
        return false;
      },
      child: Align(
        alignment: me ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3, horizontal: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _highlightedMsgId == id ? theme.primary.withValues(alpha: 0.25) : theme.surfaceBg,
            borderRadius: BorderRadius.circular(ChatSettingsManager.instance.bubbleRadius),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (target != null)
                GestureDetector(
                  onTap: () => _jumpToReply(target['id'] as int, items),
                  child: Text(_extractCaptionOrText(target), style: TextStyle(color: theme.primary, fontSize: 12)),
                ),
              if (authorName.isNotEmpty && (isChannel || isGroupLike)) ...[
                Text(authorName, style: TextStyle(color: theme.primary, fontSize: 12.5, fontWeight: FontWeight.bold)),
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
                      GestureDetector(
                        onTap: () => tgService.toggleReaction(
                            widget.chatId, id, (r['type']?['emoji'] ?? '👍').toString(), r['is_chosen'] == true),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
                                  : (theme.isDark ? Colors.white70 : Colors.black54),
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
                    children: [
                      Icon(Icons.chat_bubble_outline, size: 18, color: theme.primary),
                      const SizedBox(width: 8),
                      Text('Прокомментировать',
                          style: TextStyle(color: theme.primary, fontWeight: FontWeight.w600, fontSize: 14)),
                      const Spacer(),
                      const Icon(Icons.chevron_right, color: Colors.grey, size: 20),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 2),
              Row(
                children: [
                  const Spacer(),
                  if (isChannel && views > 0) ...[
                    Text('👁 $views', style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
                    const SizedBox(width: 8),
                  ],
                  Text(_fmtClock(msgDate), style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([tgService, VolnaThemeManager.instance, ChatSettingsManager.instance]),
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        final chat = tgService.chats.cast<Map<String, dynamic>?>().firstWhere((c) => c?['id'] == widget.chatId, orElse: () => null);
        final msgs = tgService.activeChatMessages;
        return Scaffold(
          appBar: _buildTopBar(theme, tgService.getChatSubtitle(chat)),
          body: Column(
            children: [
              Expanded(
                child: ListView.builder(
                  reverse: true,
                  controller: _scrollCtrl,
                  itemCount: msgs.length,
                  itemBuilder: (_, i) => _buildFeedRow(msgs, i),
                ),
              ),
              if (_replyingMessage != null)
                ListTile(
                  dense: true,
                  title: Text(_extractCaptionOrText(_replyingMessage!), maxLines: 1),
                  trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _replyingMessage = null)),
                ),
              Row(
                children: [
                  IconButton(icon: const Icon(Icons.emoji_emotions_outlined), onPressed: () => setState(() => _showMediaPanel = !_showMediaPanel)),
                  IconButton(icon: const Icon(Icons.attach_file), onPressed: _sendFromGallery),
                  Expanded(child: TextField(controller: _msgCtrl, decoration: const InputDecoration(hintText: 'Сообщение'))),
                  IconButton(
                    icon: const Icon(Icons.send),
                    onPressed: () {
                      if (_replyingMessage != null) {
                        tgService.sendReplyMessage(widget.chatId, _msgCtrl.text, _replyingMessage!['id'] as int);
                        setState(() => _replyingMessage = null);
                      } else {
                        tgService.sendTextMessage(widget.chatId, _msgCtrl.text);
                      }
                      _msgCtrl.clear();
                    },
                  ),
                ],
              ),
              if (_showMediaPanel)
                SizedBox(
                  height: 220,
                  child: ChatMediaPanel(
                    tgService: tgService,
                    chatId: widget.chatId,
                    onSelectEmoji: (e) => _msgCtrl.text += e,
                    onSendSticker: (id) => tgService.sendStickerMessage(widget.chatId, id),
                    onSendGif: (id) => tgService.sendAnimationMessage(widget.chatId, id),
                    onSendPostcard: (card) async {
                      final p = await PostcardGenerator.generatePostcardFile(card);
                      tgService.sendPhotoMessage(widget.chatId, p, '🎁 ${card.title}');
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

class FullScreenImageViewer extends StatelessWidget {
  final String imagePath;
  const FullScreenImageViewer({super.key, required this.imagePath});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black),
      body: Center(child: InteractiveViewer(child: Image.file(File(imagePath)))),
    );
  }
}