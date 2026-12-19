import 'dart:io';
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

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});
  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _idx = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [const ChatsTab(), const PostcardsTab(), const VolnaPlusTab()];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0B10),
        title: const Text('VOLNA', style: TextStyle(color: Color(0xFF00F5D4), fontWeight: FontWeight.bold, letterSpacing: 2)),
      ),
      body: pages[_idx],
      bottomNavigationBar: BottomNavigationBar(
        backgroundColor: const Color(0xFF131622),
        currentIndex: _idx,
        selectedItemColor: const Color(0xFF00F5D4),
        onTap: (i) => setState(() => _idx = i),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.chat_bubble_outline), label: 'Чаты'),
          BottomNavigationBarItem(icon: Icon(Icons.card_giftcard), label: 'Открытки'),
          BottomNavigationBarItem(icon: Icon(Icons.bolt), label: 'Volna+'),
        ],
      ),
    );
  }
}

class ChatsTab extends StatelessWidget {
  const ChatsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tgService,
      builder: (context, _) {
        if (tgService.chats.isEmpty) {
          return const Center(child: Text('Загрузка чатов...'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: tgService.chats.length,
          itemBuilder: (context, i) {
            final chat = tgService.chats[i];
            final title = chat['title']?.toString() ?? 'Чат';
            final content = chat['last_message']?['content'];
            String subtitle = '';
            if (content != null && content['@type'] == 'messageText') {
              subtitle = content['text']?['text']?.toString() ?? '';
            } else if (content != null && content['@type'] == 'messagePhoto') {
              subtitle = '🖼 Открытка / Фото';
            }

            final photoFile = chat['photo']?['small'] as Map<String, dynamic>?;
            final avatarPath = tgService.getFilePath(photoFile);

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF131622),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white10),
              ),
              child: ListTile(
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => ChatScreen(chatId: chat['id'] as int, chatTitle: title, avatarPath: avatarPath),
                )),
                leading: CircleAvatar(
                  radius: 24,
                  backgroundColor: const Color(0xFFB5179E).withValues(alpha: 0.25),
                  backgroundImage: avatarPath != null ? FileImage(File(avatarPath)) : null,
                  child: avatarPath == null
                      ? Text(title.isNotEmpty ? title[0].toUpperCase() : '?',
                          style: const TextStyle(color: Color(0xFF00F5D4), fontWeight: FontWeight.bold, fontSize: 18))
                      : null,
                ),
                title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60)),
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
  final ImagePicker _picker = ImagePicker();
  bool _sendingMedia = false;

  @override
  void initState() {
    super.initState();
    tgService.openChat(widget.chatId);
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
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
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
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF131622),
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: const Color(0xFFB5179E).withValues(alpha: 0.3),
              backgroundImage: widget.avatarPath != null ? FileImage(File(widget.avatarPath!)) : null,
              child: widget.avatarPath == null ? Text(widget.chatTitle[0].toUpperCase()) : null,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(widget.chatTitle, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17))),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_sendingMedia) const LinearProgressIndicator(color: Color(0xFF00F5D4)),
          Expanded(
            child: ListenableBuilder(
              listenable: tgService,
              builder: (context, _) {
                final msgs = tgService.activeChatMessages;
                final lastReadId = tgService.lastReadOutboxIds[widget.chatId] ?? 0;

                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  itemCount: msgs.length,
                  itemBuilder: (context, i) {
                    final m = msgs[i];
                    final int msgId = m['id'] ?? 0;
                    final bool isMe = m['is_outgoing'] == true;
                    final bool isRead = isMe && msgId <= lastReadId && msgId > 0;
                    final String timeStr = _formatTime(m['date'] as int?);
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
                                borderRadius: BorderRadius.circular(10),
                                child: Image.file(File(photoPath), width: 220, fit: BoxFit.cover),
                              ),
                            )
                          else
                            const Padding(
                              padding: EdgeInsets.all(20),
                              child: CircularProgressIndicator(color: Color(0xFF00F5D4)),
                            ),
                          if (caption.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(caption, style: const TextStyle(fontSize: 14)),
                          ],
                        ],
                      );
                    } else {
                      final text = content?['text']?['text']?.toString() ?? '[Вложение]';
                      bodyWidget = Text(text, style: const TextStyle(fontSize: 15));
                    }

                    return Align(
                      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                        decoration: BoxDecoration(
                          color: isMe ? const Color(0xFF13222A) : const Color(0xFF131622),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: isMe ? const Color(0xFF00F5D4) : const Color(0xFFB5179E)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Align(alignment: Alignment.centerLeft, child: bodyWidget),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(timeStr, style: const TextStyle(fontSize: 11, color: Colors.white54)),
                                if (isMe) ...[
                                  const SizedBox(width: 4),
                                  Icon(
                                    isRead ? Icons.done_all : Icons.done,
                                    size: 16,
                                    color: isRead ? const Color(0xFF00F5D4) : Colors.white54,
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            color: const Color(0xFF131622),
            child: SafeArea(
              child: Row(
                children: [
                  IconButton(icon: const Icon(Icons.card_giftcard, color: Color(0xFFB5179E)), onPressed: _openPostcardPicker),
                  IconButton(icon: const Icon(Icons.attach_file, color: Color(0xFF00F5D4)), onPressed: _pickGalleryImage),
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      decoration: const InputDecoration(hintText: 'Сообщение...', border: InputBorder.none),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.send, color: Color(0xFF00F5D4)),
                    onPressed: () {
                      tgService.sendTextMessage(widget.chatId, _msgCtrl.text);
                      _msgCtrl.clear();
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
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

class PostcardsTab extends StatelessWidget {
  const PostcardsTab({super.key});
  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: volnaPostcards.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 0.9,
      ),
      itemBuilder: (_, i) {
        final card = volnaPostcards[i];
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF131622),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: card.accentColor),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(card.emoji, style: const TextStyle(fontSize: 48)),
              const SizedBox(height: 12),
              Text(card.title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
        );
      },
    );
  }
}

class VolnaPlusTab extends StatelessWidget {
  const VolnaPlusTab({super.key});
  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('Подписка Volna+ скоро откроется', style: TextStyle(color: Color(0xFF00F5D4), fontSize: 18)));
  }
}
