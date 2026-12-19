import 'package:flutter/material.dart';
import 'telegram_service.dart';
import 'auth_flow.dart';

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
        title: const Text('VOLNA', style: TextStyle(color: Color(0xFF00F5D4), fontWeight: FontWeight.bold)),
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
            final msg = chat['last_message']?['content']?['text']?['text']?.toString() ?? '';
            return Card(
              color: const Color(0xFF131622),
              child: ListTile(
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => ChatScreen(chatId: chat['id'] as int, chatTitle: title),
                )),
                title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(msg, maxLines: 1, overflow: TextOverflow.ellipsis),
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
  const ChatScreen({super.key, required this.chatId, required this.chatTitle});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _msgCtrl = TextEditingController();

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

  void _sendCard() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131622),
      builder: (_) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          '🎁 Открытка Volna: Кибер-Кот ⚡',
          '🎁 Открытка Volna: С Днем Рождения 🎂',
          '🎁 Открытка Volna: Космический Привет 🚀',
        ].map((card) => ListTile(
          title: Text(card, style: const TextStyle(color: Color(0xFF00F5D4))),
          onTap: () {
            tgService.sendTextMessage(widget.chatId, card);
            Navigator.pop(context);
          },
        )).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: const Color(0xFF131622), title: Text(widget.chatTitle)),
      body: Column(
        children: [
          Expanded(
            child: ListenableBuilder(
              listenable: tgService,
              builder: (context, _) {
                final msgs = tgService.activeChatMessages;
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  itemCount: msgs.length,
                  itemBuilder: (context, i) {
                    final m = msgs[i];
                    final isMe = m['is_outgoing'] == true;
                    final text = m['content']?['text']?['text']?.toString() ?? '[Медиа]';
                    return Align(
                      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isMe ? const Color(0xFF13222A) : const Color(0xFF131622),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: isMe ? const Color(0xFF00F5D4) : const Color(0xFFB5179E)),
                        ),
                        child: Text(text),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Row(
            children: [
              IconButton(icon: const Icon(Icons.card_giftcard, color: Color(0xFFB5179E)), onPressed: _sendCard),
              Expanded(child: TextField(controller: _msgCtrl, decoration: const InputDecoration(hintText: 'Сообщение...'))),
              IconButton(
                icon: const Icon(Icons.send, color: Color(0xFF00F5D4)),
                onPressed: () {
                  tgService.sendTextMessage(widget.chatId, _msgCtrl.text);
                  _msgCtrl.clear();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class PostcardsTab extends StatelessWidget {
  const PostcardsTab({super.key});
  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('Витрина открыток Volna (отправка доступна внутри чатов)'));
  }
}

class VolnaPlusTab extends StatelessWidget {
  const VolnaPlusTab({super.key});
  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('Подписка Volna+ скоро откроется', style: TextStyle(color: Color(0xFF00F5D4), fontSize: 18)));
  }
}