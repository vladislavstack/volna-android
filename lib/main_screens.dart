import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'telegram_service.dart';
import 'postcard_generator.dart';
import 'main.dart';

// ПОЛНОЭКРАННЫЙ ПОИСК КАК НА ВИДЕО (С ФИЛЬТРАМИ ЧАТЫ, КАНАЛЫ, МЕДИА, ФАЙЛЫ)
class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({super.key});
  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  final _ctrl = TextEditingController();
  int _filterIdx = 0;
  static const List<String> _filters = ['Чаты', 'Каналы', 'Группы', 'Контакты', 'Медиа', 'Файлы'];

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _ctrl.text.trim().toLowerCase();

    return Scaffold(
      backgroundColor: const Color(0xFF0A0B10),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 12, 6),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF131622),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: const Color(0xFF00F5D4).withValues(alpha: 0.45)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.search, color: Color(0xFF00F5D4), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _ctrl,
                              autofocus: true,
                              style: const TextStyle(color: Colors.white),
                              decoration: const InputDecoration(
                                hintText: 'Поиск чатов и контактов',
                                hintStyle: TextStyle(color: Colors.white38),
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                          if (q.isNotEmpty)
                            GestureDetector(
                              onTap: () => _ctrl.clear(),
                              child: const Icon(Icons.close, color: Colors.white54, size: 19),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // КАПСУЛЫ ФИЛЬТРОВ КАК НА ВИДЕО
            SizedBox(
              height: 38,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: _filters.length,
                itemBuilder: (_, i) {
                  final selected = _filterIdx == i;
                  return GestureDetector(
                    onTap: () => setState(() => _filterIdx = i),
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                      decoration: BoxDecoration(
                        color: selected ? const Color(0xFF00F5D4).withValues(alpha: 0.2) : const Color(0xFF131622),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: selected ? const Color(0xFF00F5D4) : Colors.white12),
                      ),
                      child: Text(
                        _filters[i],
                        style: TextStyle(
                          color: selected ? const Color(0xFF00F5D4) : Colors.white70,
                          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const Divider(color: Colors.white10, height: 16),
            // РЕЗУЛЬТАТЫ ПОИСКА
            Expanded(
              child: ListenableBuilder(
                listenable: tgService,
                builder: (context, _) {
                  final filtered = tgService.chats.where((c) {
                    final title = (c['title']?.toString() ?? '').toLowerCase();
                    if (q.isNotEmpty && !title.contains(q)) return false;
                    final type = c['type']?['@type']?.toString() ?? '';
                    final isChannel = c['type']?['is_channel'] == true;
                    if (_filterIdx == 1) return type == 'chatTypeSupergroup' && isChannel;
                    if (_filterIdx == 2) return type == 'chatTypeBasicGroup' || (type == 'chatTypeSupergroup' && !isChannel);
                    if (_filterIdx == 3) return type == 'chatTypePrivate';
                    return true;
                  }).toList();

                  if (filtered.isEmpty) {
                    return const Center(child: Text('Ничего не найдено', style: TextStyle(color: Colors.white54)));
                  }

                  return ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final chat = filtered[i];
                      final title = chat['title']?.toString() ?? 'Чат';
                      final avatarPath = tgService.getFilePath(chat['photo']?['small'] as Map<String, dynamic>?);
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: const Color(0xFFB5179E).withValues(alpha: 0.3),
                          backgroundImage: avatarPath != null ? FileImage(File(avatarPath)) : null,
                          child: avatarPath == null ? Text(title.isNotEmpty ? title[0].toUpperCase() : '?') : null,
                        ),
                        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                        onTap: () {
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ChatScreen(chatId: chat['id'] as int, chatTitle: title, avatarPath: avatarPath),
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ОБНОВЛЁННАЯ ВКЛАДКА НАСТРОЕК (С КАРТОЧКОЙ АККАУНТА И ПУНКТАМИ КАК НА ВИДЕО)
class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

  void _showInfoSheet(BuildContext context, String title, String description) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF131622),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Color(0xFF00F5D4))),
            const SizedBox(height: 12),
            Text(description, style: const TextStyle(fontSize: 14.5, color: Colors.white70, height: 1.4)),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: tgService,
      builder: (context, _) {
        final user = tgService.currentUser;
        final fullName = '${user?['first_name'] ?? 'Пользователь'} ${user?['last_name'] ?? ''}'.trim();
        final phone = user?['phone_number']?.toString() ?? '';
        final avatarPath = tgService.getFilePath(user?['profile_photo']?['small'] as Map<String, dynamic>?);

        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            // ВЕРХНИЙ БЛОК АВАТАРА И ТЕЛЕФОНА КАК НА ВИДЕО
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF131622),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFF00F5D4).withValues(alpha: 0.3)),
              ),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 40,
                    backgroundColor: const Color(0xFFB5179E).withValues(alpha: 0.3),
                    backgroundImage: avatarPath != null ? FileImage(File(avatarPath)) : null,
                    child: avatarPath == null
                        ? Text(fullName.isNotEmpty ? fullName[0].toUpperCase() : 'V',
                            style: const TextStyle(fontSize: 30, color: Color(0xFF00F5D4), fontWeight: FontWeight.bold))
                        : null,
                  ),
                  const SizedBox(height: 10),
                  Text(fullName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  if (phone.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text('+$phone', style: const TextStyle(color: Colors.white54, fontSize: 14)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ОСНОВНЫЕ РАЗДЕЛЫ НАСТРОЕК КАК НА ВИДЕО
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF131622),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              children: [
                _settingsItem(Icons.person_outline, 'Аккаунт', 'Номер, имя пользователя, «О себе»', const Color(0xFF00F5D4), () {
                  _showInfoSheet(context, 'Аккаунт Volna', 'Ваш аккаунт синхронизирован с серверами Telegram. Изменить имя пользователя и описание можно во вкладке «Профиль».');
                }),
                _settingsItem(Icons.chat_bubble_outline, 'Настройки чатов', 'Обои, неоновый режим, анимации', Colors.lightBlueAccent, () {
                  _showInfoSheet(context, 'Настройки чатов', 'Вы можете менять неоновые обои внутри каждого чата через меню ⋮ → Изменить обои.');
                }),
                _settingsItem(Icons.lock_outline, 'Конфиденциальность', 'Время захода, устройства, ключи доступа', Colors.greenAccent, () {
                  _showInfoSheet(context, 'Конфиденциальность', 'Используется официальное шифрование MTProto / TDLib. Все ваши сообщения защищены.');
                }),
                _settingsItem(Icons.notifications_none, 'Уведомления', 'Звуки, звонки, счётчик сообщений', Colors.redAccent, () {
                  _showInfoSheet(context, 'Уведомления', 'Уведомления включены для всех личных чатов и групп.');
                }),
                _settingsItem(Icons.pie_chart_outline, 'Данные и память', 'Настройки загрузки медиафайлов', Colors.cyanAccent, () {
                  _showInfoSheet(context, 'Данные и память', 'Автозагрузка фото и аватарок активна по Wi-Fi и мобильной сети.');
                }),
                _settingsItem(Icons.folder_outlined, 'Папки с чатами', 'Сортировка чатов по папкам', Colors.amberAccent, () {
                  _showInfoSheet(context, 'Папки с чатами', 'Закреплённые чаты автоматически отображаются в самом верху списка.');
                }),
                _settingsItem(Icons.devices_outlined, 'Устройства', 'Управление активными сеансами', Colors.orangeAccent, () {
                  _showInfoSheet(context, 'Устройства', 'Текущая сессия: Volna Android v3.30.0.');
                }),
                _settingsItem(Icons.language, 'Язык', 'Русский', Colors.purpleAccent, () {
                  _showInfoSheet(context, 'Язык интерфейса', 'Выбран язык: Русский.');
                }),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // VOLNA+ И ОТПРАВКА ОТКРЫТКИ
          Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF131622), Color(0xFF231136)]),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF00F5D4).withValues(alpha: 0.6)),
            ),
            child: Column(
              children: [
                _settingsItem(Icons.star_border, 'Подписка Volna+', 'Оплата подписки скоро откроется', const Color(0xFFB5179E), () {
                  _showInfoSheet(context, 'Volna+', 'Подписка Volna+ скоро откроется и даст доступ к эксклюзивным открыткам и значкам профиля.');
                }),
                _settingsItem(Icons.card_giftcard, 'Каталог открыток Volna', 'Доступно ${volnaPostcards.length} открытки', const Color(0xFF00F5D4), () {
                  _showInfoSheet(context, 'Открытки Volna', 'Нажмите на иконку подарка 🎁 слева от поля ввода в любом чате, чтобы отправить неоновую открытку.');
                }),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Center(child: Text('Volna Messenger для Android v3.30.0', style: TextStyle(color: Colors.white38, fontSize: 12.5))),
          const SizedBox(height: 12),
        ],
      );
    },
  );
}

  Widget _settingsItem(IconData icon, String title, String sub, Color color, VoidCallback onTap) {
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: color.withValues(alpha: 0.16),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
      subtitle: Text(sub, style: const TextStyle(color: Colors.white54, fontSize: 12)),
      trailing: const Icon(Icons.chevron_right, color: Colors.white30, size: 20),
    );
  }
}

// ОБНОВЛЁННЫЙ ПРОФИЛЬ КАК НА ВИДЕО (3 КНОПКИ, ТЕЛЕФОН, "О СЕБЕ", МЕНЮ ⋮)
class ProfileTab extends StatefulWidget {
  final VoidCallback onOpenSettings;
  const ProfileTab({super.key, required this.onOpenSettings});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  final ImagePicker _picker = ImagePicker();
  String _localBio = 'The developer of the Volna messenger 🌐';

  Future<void> _pickNewAvatar() async {
    final XFile? img = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (img != null) {
      tgService.setProfilePhoto(img.path);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Фото профиля обновляется...')));
      }
    }
  }

  void _editBioDialog() {
    final ctrl = TextEditingController(text: _localBio);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF131622),
        title: const Text('Изменить «О себе»'),
        content: TextField(
          controller: ctrl,
          maxLength: 70,
          decoration: const InputDecoration(hintText: 'Напишите пару слов о себе'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          TextButton(
            onPressed: () {
              setState(() => _localBio = ctrl.text.trim());
              tgService.updateBio(ctrl.text);
              Navigator.pop(ctx);
            },
            child: const Text('Сохранить', style: TextStyle(color: Color(0xFF00F5D4))),
          ),
        ],
      ),
    );
  }

  void _editUsernameDialog(String currentUsername) {
    final ctrl = TextEditingController(text: currentUsername);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF131622),
        title: const Text('Задать имя пользователя'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(prefixText: '@', hintText: 'username'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          TextButton(
            onPressed: () {
              tgService.updateUsername(ctrl.text);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Имя пользователя отправлено на сохранение')));
            },
            child: const Text('Сохранить', style: TextStyle(color: Color(0xFF00F5D4))),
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
        final user = tgService.currentUser;
        final fullName = '${user?['first_name'] ?? 'Пользователь'} ${user?['last_name'] ?? ''}'.trim();
        final phone = user?['phone_number']?.toString() ?? '';
        final username = user?['usernames']?['editable_username']?.toString() ?? '';
        final avatarPath = tgService.getFilePath(user?['profile_photo']?['small'] as Map<String, dynamic>?);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ВЕРХНЯЯ КНОПКА МЕНЮ ⋮ СПРАВА КАК НА ВИДЕО
            Align(
              alignment: Alignment.topRight,
              child: PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: Colors.white),
                color: const Color(0xFF131622),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: const Color(0xFF00F5D4).withValues(alpha: 0.4)),
                ),
                onSelected: (v) {
                  if (v == 'username') _editUsernameDialog(username);
                  if (v == 'bio') _editBioDialog();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'bio', child: Text('✏️ Изменить «О себе»')),
                  PopupMenuItem(value: 'username', child: Text('🆔 Задать имя пользователя')),
                ],
              ),
            ),
            Center(
              child: CircleAvatar(
                radius: 48,
                backgroundColor: const Color(0xFF131622),
                backgroundImage: avatarPath != null ? FileImage(File(avatarPath)) : null,
                child: avatarPath == null
                    ? Text(fullName.isNotEmpty ? fullName[0].toUpperCase() : 'V',
                        style: const TextStyle(fontSize: 36, color: Color(0xFF00F5D4), fontWeight: FontWeight.bold))
                    : null,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(fullName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(width: 6),
                const Icon(Icons.verified, color: Color(0xFF00F5D4), size: 20),
              ],
            ),
            const Center(child: Text('в сети', style: TextStyle(color: Color(0xFF00F5D4), fontSize: 13.5))),
            const SizedBox(height: 16),

            // 3 КНОПКИ В РЯД КАК НА ВИДЕО: ВЫБРАТЬ ФОТО, ИЗМЕНИТЬ, НАСТРОЙКИ
            Row(
              children: [
                _topBtn(Icons.add_a_photo_outlined, 'Выбрать фото', _pickNewAvatar),
                const SizedBox(width: 8),
                _topBtn(Icons.edit_outlined, 'Изменить', _editBioDialog),
                const SizedBox(width: 8),
                _topBtn(Icons.settings_outlined, 'Настройки', widget.onOpenSettings),
              ],
            ),
            const SizedBox(height: 16),

            // КАРТОЧКА ТЕЛЕФОНА И "О СЕБЕ" С МЕНЮ КОПИРОВАТЬ / ИЗМЕНИТЬ КАК НА ВИДЕО
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF131622),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white10),
              ),
              child: Column(
                children: [
                  PopupMenuButton<String>(
                    color: const Color(0xFF131622),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    onSelected: (v) {
                      if (v == 'copy' && phone.isNotEmpty) {
                        Clipboard.setData(ClipboardData(text: '+$phone'));
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Номер телефона скопирован')));
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'copy', child: Text('📋 Копировать')),
                    ],
                    child: ListTile(
                      title: Text(phone.isNotEmpty ? '+$phone' : 'Скрыт', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: const Text('Телефон', style: TextStyle(color: Colors.white54, fontSize: 12)),
                    ),
                  ),
                  const Divider(color: Colors.white10, height: 1),
                  PopupMenuButton<String>(
                    color: const Color(0xFF131622),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    onSelected: (v) {
                      if (v == 'copy') {
                        Clipboard.setData(ClipboardData(text: _localBio));
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Текст «О себе» скопирован')));
                      } else if (v == 'edit') {
                        _editBioDialog();
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'copy', child: Text('📋 Копировать')),
                      PopupMenuItem(value: 'edit', child: Text('✏️ Изменить «О себе»')),
                    ],
                    child: ListTile(
                      title: Text(_localBio, style: const TextStyle(fontSize: 14.5)),
                      subtitle: const Text('О себе', style: TextStyle(color: Colors.white54, fontSize: 12)),
                    ),
                  ),
                  if (username.isNotEmpty) ...[
                    const Divider(color: Colors.white10, height: 1),
                    ListTile(
                      onTap: () => _editUsernameDialog(username),
                      title: Text('@$username', style: const TextStyle(color: Color(0xFF00F5D4), fontWeight: FontWeight.bold)),
                      subtitle: const Text('Имя пользователя', style: TextStyle(color: Colors.white54, fontSize: 12)),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              onPressed: () => tgService.logOut(),
              icon: const Icon(Icons.logout, color: Colors.redAccent),
              label: const Text('ВЫЙТИ ИЗ АККАУНТА', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Colors.redAccent),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _topBtn(IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF131622),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF00F5D4).withValues(alpha: 0.25)),
          ),
          child: Column(
            children: [
              Icon(icon, color: const Color(0xFF00F5D4), size: 22),
              const SizedBox(height: 4),
              Text(label, style: const TextStyle(fontSize: 12, color: Colors.white)),
            ],
          ),
        ),
      ),
    );
  }
}
