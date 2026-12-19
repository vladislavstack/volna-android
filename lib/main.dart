import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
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
        primaryColor: const Color(0xFF00F5D4),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF00F5D4),
          secondary: Color(0xFFB5179E),
          surface: Color(0xFF131622),
        ),
      ),
      home: const AuthScreen(),
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final TextEditingController _phoneController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF00F5D4).withValues(alpha: 0.35),
                    blurRadius: 35,
                    spreadRadius: 5,
                  ),
                ],
              ),
              child: const Icon(Icons.waves, size: 72, color: Color(0xFF00F5D4)),
            ),
            const SizedBox(height: 16),
            const Text(
              'VOLNA',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                letterSpacing: 4,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Мессенджер нового поколения',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white54, fontSize: 14),
            ),
            const SizedBox(height: 40),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              style: const TextStyle(color: Colors.white, fontSize: 18),
              decoration: InputDecoration(
                hintText: '+7 (999) 000-00-00',
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: const Color(0xFF131622),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: Color(0xFF00F5D4), width: 1),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: Color(0xFFB5179E), width: 2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00F5D4),
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: const Text(
                'ВОЙТИ В TELEGRAM',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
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
  int _currentIndex = 0;

  final List<Widget> _pages = const [
    ChatsTab(),
    PostcardsTab(),
    VolnaPlusTab(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0B10),
        elevation: 0,
        title: const Text(
          'VOLNA',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
            color: Color(0xFF00F5D4),
          ),
        ),
      ),
      body: _pages[_currentIndex],
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: const Color(0xFF00F5D4).withValues(alpha: 0.2)),
          ),
        ),
        child: BottomNavigationBar(
          backgroundColor: const Color(0xFF131622),
          currentIndex: _currentIndex,
          selectedItemColor: const Color(0xFF00F5D4),
          unselectedItemColor: Colors.white38,
          onTap: (index) => setState(() => _currentIndex = index),
          items: const [
            BottomNavigationBarItem(icon: Icon(Icons.chat_bubble_outline), label: 'Чаты'),
            BottomNavigationBarItem(icon: Icon(Icons.card_giftcard), label: 'Открытки'),
            BottomNavigationBarItem(icon: Icon(Icons.bolt), label: 'Volna+'),
          ],
        ),
      ),
    );
  }
}

class ChatsTab extends StatelessWidget {
  const ChatsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final demoChats = [
      {'name': 'Избранное', 'msg': 'Ваши заметки и файлы', 'time': '12:45'},
      {'name': 'Алексей', 'msg': 'Привет! Зацени новый клиент Volna', 'time': '11:20'},
      {'name': 'Канал новостей', 'msg': 'Обновление дизайна уже доступно', 'time': 'Вчера'},
    ];

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: demoChats.length,
      itemBuilder: (context, index) {
        final chat = demoChats[index];
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF131622),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10),
          ),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: const Color(0xFFB5179E).withValues(alpha: 0.2),
              child: Text(
                chat['name']![0],
                style: const TextStyle(color: Color(0xFF00F5D4), fontWeight: FontWeight.bold),
              ),
            ),
            title: Text(chat['name']!, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(chat['msg']!, style: const TextStyle(color: Colors.white60)),
            trailing: Text(chat['time']!, style: const TextStyle(color: Colors.white38, fontSize: 12)),
          ),
        );
      },
    );
  }
}

class PostcardsTab extends StatelessWidget {
  const PostcardsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final cards = [
      {'title': 'Неоновый Кибер-Кот', 'price': '99 ₽', 'icon': Icons.pets},
      {'title': 'С Днем Рождения VIP', 'price': '149 ₽', 'icon': Icons.cake},
      {'title': 'Космический Привет', 'price': '79 ₽', 'icon': Icons.rocket_launch},
      {'title': 'Золотое Сердце', 'price': '199 ₽', 'icon': Icons.favorite},
    ];

    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.85,
      ),
      itemCount: cards.length,
      itemBuilder: (context, index) {
        final card = cards[index];
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF131622),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFB5179E).withValues(alpha: 0.5)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFB5179E).withValues(alpha: 0.15),
                blurRadius: 15,
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(card['icon'] as IconData, size: 54, color: const Color(0xFF00F5D4)),
              Text(
                card['title'] as String,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              ElevatedButton(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Переход к оплате: ${card['title']}')),
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFB5179E),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text('Купить ${card['price']}'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class VolnaPlusTab extends StatelessWidget {
  const VolnaPlusTab({super.key});

  Future<void> _openPaymentLink(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF131622), Color(0xFF231136)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFF00F5D4), width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF00F5D4).withValues(alpha: 0.2),
                  blurRadius: 25,
                ),
              ],
            ),
            child: const Column(
              children: [
                Icon(Icons.bolt, size: 60, color: Color(0xFF00F5D4)),
                SizedBox(height: 12),
                Text(
                  'ПОДПИСКА VOLNA+',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, letterSpacing: 1.5),
                ),
                SizedBox(height: 16),
                Text('✓ Режим невидимки при чтении сообщений', style: TextStyle(fontSize: 15)),
                SizedBox(height: 8),
                Text('✓ Эксклюзивные неоновые темы оформления', style: TextStyle(fontSize: 15)),
                SizedBox(height: 8),
                Text('✓ Безлимитная отправка авторских открыток', style: TextStyle(fontSize: 15)),
              ],
            ),
          ),
          const Spacer(),
          ElevatedButton(
            onPressed: () {
              _openPaymentLink('https://yookassa.ru');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00F5D4),
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            child: const Text(
              'ОПЛАТИТЬ ПО СБП / КАРТОЙ РФ (299 ₽)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () {
              _openPaymentLink('ton://transfer/UQВашАдресКошелька?amount=1000000000&text=volna_sub');
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF00F5D4),
              side: const BorderSide(color: Color(0xFF00F5D4)),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            child: const Text(
              'ОПЛАТИТЬ В TON (1 TON)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}