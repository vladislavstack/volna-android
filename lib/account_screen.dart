import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'main.dart';
import 'theme_manager.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  late TextEditingController _firstNameCtrl;
  late TextEditingController _lastNameCtrl;
  late TextEditingController _bioCtrl;
  String _birthText = 'Указать день рождения';
  int? _personalChatId;

  @override
  void initState() {
    super.initState();
    final u = tgService.currentUser;
    _firstNameCtrl =
        TextEditingController(text: u?['first_name']?.toString() ?? '');
    _lastNameCtrl =
        TextEditingController(text: u?['last_name']?.toString() ?? '');
    _bioCtrl = TextEditingController();
    _bioCtrl.addListener(() => setState(() {}));
    final int meId = (tgService.currentUser?['id'] ?? 0) as int;
    if (meId > 0 && !tgService.userFullCache.containsKey(meId)) {
      tgService.requestUserFullInfo(meId);
    }
    _bioCtrl.text = _plain(tgService.userFullCache[meId]?['bio']);
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  String _plain(dynamic v) {
    if (v is Map<String, dynamic>) return (v['text'] ?? '').toString();
    return (v ?? '').toString();
  }

  void _saveProfileChanges() {
    if (_firstNameCtrl.text.trim().isNotEmpty) {
      tgService.updateName(_firstNameCtrl.text, _lastNameCtrl.text);
    }
    if (_bioCtrl.text.trim().isNotEmpty) {
      tgService.updateBio(_bioCtrl.text);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Изменения профиля сохранены')),
    );
  }

  void _editUsernameDialog(String currentUsername) {
    final ctrl = TextEditingController(text: currentUsername);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
        title: const Text('Имя пользователя'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration:
              const InputDecoration(prefixText: '@', hintText: 'username'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: VolnaThemeManager.instance.current.primary,
              foregroundColor: Colors.black,
            ),
            onPressed: () {
              tgService.updateUsername(ctrl.text);
              Navigator.pop(ctx);
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
  }

  Future<void> _pickBirthday() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(2000, 1, 1),
      firstDate: DateTime(1930),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      tgService.setBirthdate(picked.day, picked.month, picked.year);
      setState(() {
        _birthText =
            '${picked.day.toString().padLeft(2, '0')}.${picked.month.toString().padLeft(2, '0')}.${picked.year}';
      });
    }
  }

  void _pickPersonalChannel() {
    final theme = VolnaThemeManager.instance.current;
    final channels = tgService.mainChats.where((c) {
      final t = c['type'] as Map<String, dynamic>?;
      return t?['@type'] == 'chatTypeSupergroup' && t?['is_channel'] == true;
    }).toList();

    showModalBottomSheet(
      context: context,
      backgroundColor: theme.surfaceBg,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Личный канал',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: theme.primary)),
              const SizedBox(height: 8),
              if (channels.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child:
                      Text('У вас пока нет публичных каналов в списке чатов.'),
                )
              else
                ...channels.map((ch) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.campaign_outlined,
                          color: Color(0xFFF59E0B)),
                      title: Text(ch['title']?.toString() ?? 'Канал'),
                      onTap: () {
                        final int cId = ch['id'] as int;
                        tgService.setPersonalChannel(cId);
                        setState(() => _personalChatId = cId);
                        Navigator.pop(ctx);
                      },
                    )),
            ],
          ),
        ),
      ),
    );
  }

  Widget _badge(IconData icon, Color color) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Icon(icon, color: Colors.white, size: 19),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([tgService, VolnaThemeManager.instance]),
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        final subColor = theme.isDark ? Colors.white54 : Colors.black54;
        final u = tgService.currentUser;
        final fullName =
            '${u?['first_name'] ?? 'Пользователь'} ${u?['last_name'] ?? ''}'
                .trim();
        final phone = u?['phone_number']?.toString() ?? '';
        final username =
            u?['usernames']?['editable_username']?.toString() ?? '';
        final avatar = tgService.getFilePath(
            u?['profile_photo']?['small'] as Map<String, dynamic>?);
        final int remainingBio =
            (140 - _bioCtrl.text.length).clamp(0, 140) as int;

        final personalChannelTitle = _personalChatId == null
            ? 'Добавить'
            : (tgService.chats
                    .cast<Map<String, dynamic>?>()
                    .firstWhere((c) => c?['id'] == _personalChatId,
                        orElse: () => null)?['title']
                    ?.toString() ??
                'Выбран');

        return Scaffold(
          appBar: AppBar(
            title: const Text('Аккаунт',
                style: TextStyle(fontWeight: FontWeight.bold)),
            actions: [
              IconButton(
                icon: Icon(Icons.check, color: theme.primary),
                tooltip: 'Сохранить',
                onPressed: _saveProfileChanges,
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
            children: [
              // Аватар: загрузка новой фотографии профиля
              Center(
                child: GestureDetector(
                  onTap: () async {
                    final theme = VolnaThemeManager.instance.current;
                    await showModalBottomSheet(
                      context: context,
                      backgroundColor:
                          theme.isDark ? theme.surfaceBg : Colors.white,
                      shape: const RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.vertical(top: Radius.circular(20)),
                      ),
                      builder: (ctx) => SafeArea(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(height: 10),
                            ListTile(
                              leading: Icon(Icons.photo_outlined,
                                  color: theme.primary),
                              title: const Text('Фото профиля'),
                              onTap: () => Navigator.pop(ctx, 'photo'),
                            ),
                            ListTile(
                              leading: Icon(Icons.videocam_outlined,
                                  color: theme.primary),
                              subtitle: const Text(
                                  'Живая аватарка: короткое видео (до 10 секунд)',
                                  style: TextStyle(fontSize: 12)),
                              title: const Text('Видео-аватарка'),
                              onTap: () => Navigator.pop(ctx, 'video'),
                            ),
                            const SizedBox(height: 10),
                          ],
                        ),
                      ),
                    ).then((choice) async {
                      if (choice == 'photo') {
                        final picked = await ImagePicker().pickImage(
                            source: ImageSource.gallery, imageQuality: 90);
                        if (picked != null) {
                          tgService.setProfilePhoto(picked.path);
                          if (mounted) setState(() {});
                        }
                      } else if (choice == 'video') {
                        final picked = await ImagePicker().pickVideo(
                            source: ImageSource.gallery,
                            maxDuration: const Duration(seconds: 10));
                        if (picked != null) {
                          tgService.setProfilePhotoAnimated(picked.path);
                          if (mounted) setState(() {});
                        }
                      }
                    });
                  },
                  child: CircleAvatar(
                    radius: 46,
                    backgroundColor: theme.primary.withValues(alpha: 0.2),
                    backgroundImage:
                        avatar != null ? FileImage(File(avatar)) : null,
                    child: avatar == null
                        ? Text(
                            fullName.isNotEmpty
                                ? fullName[0].toUpperCase()
                                : 'V',
                            style: const TextStyle(
                                fontSize: 30, fontWeight: FontWeight.bold))
                        : null,
                  ),
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 10),
                  child: Text('Нажмите на фото, чтобы сменить',
                      style: TextStyle(color: subColor, fontSize: 12)),
                ),
              ),
              // Карточка: Ваше имя и Фамилия
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                decoration: BoxDecoration(
                  color: theme.surfaceBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                      color: theme.isDark ? Colors.white10 : Colors.black12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Ваше имя',
                        style: TextStyle(
                            color: theme.primary,
                            fontWeight: FontWeight.bold,
                            fontSize: 13)),
                    TextField(
                      controller: _firstNameCtrl,
                      decoration: const InputDecoration(
                          hintText: 'Имя', border: InputBorder.none),
                    ),
                    Divider(
                        height: 1,
                        color: theme.isDark ? Colors.white10 : Colors.black12),
                    TextField(
                      controller: _lastNameCtrl,
                      decoration: const InputDecoration(
                          hintText: 'Фамилия', border: InputBorder.none),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Карточка: О себе со счётчиком символов
              Container(
                padding: const EdgeInsets.fromLTRB(16, 6, 14, 6),
                decoration: BoxDecoration(
                  color: theme.surfaceBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                      color: theme.isDark ? Colors.white10 : Colors.black12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _bioCtrl,
                        maxLength: 140,
                        maxLines: 3,
                        minLines: 1,
                        decoration: const InputDecoration(
                          hintText: 'О себе',
                          counterText: '',
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                    Text('$remainingBio',
                        style: TextStyle(color: subColor, fontSize: 13)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                child: Text('Напишите немного о себе.',
                    style: TextStyle(color: subColor, fontSize: 12.5)),
              ),

              // Карточка: Информация о Вас
              Container(
                decoration: BoxDecoration(
                  color: theme.surfaceBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                      color: theme.isDark ? Colors.white10 : Colors.black12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                      child: Text('Информация о Вас',
                          style: TextStyle(
                              color: theme.primary,
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5)),
                    ),
                    ListTile(
                      leading: _badge(Icons.phone, const Color(0xFF22C55E)),
                      title: Text(phone.isNotEmpty ? '+$phone' : 'Номер скрыт',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                          'Нажмите, чтобы скопировать номер телефона',
                          style: TextStyle(color: subColor, fontSize: 12)),
                      onTap: () {
                        if (phone.isNotEmpty) {
                          Clipboard.setData(ClipboardData(text: '+$phone'));
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Номер скопирован')));
                        }
                      },
                    ),
                    ListTile(
                      leading: _badge(
                          Icons.alternate_email, const Color(0xFFF59E0B)),
                      title: Text(
                        username.isNotEmpty
                            ? '@$username'
                            : 'Добавить имя пользователя',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      onTap: () => _editUsernameDialog(username),
                    ),
                    ListTile(
                      leading:
                          _badge(Icons.cake_outlined, const Color(0xFF3B82F6)),
                      title: Text(_birthText,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      onTap: _pickBirthday,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                child: Text(
                  'Ваш день рождения могут видеть только контакты.',
                  style: TextStyle(color: subColor, fontSize: 12.5),
                ),
              ),

              // Карточка: Личный канал и Автоматизация чатов
              Container(
                decoration: BoxDecoration(
                  color: theme.surfaceBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                      color: theme.isDark ? Colors.white10 : Colors.black12),
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: _badge(Icons.campaign, const Color(0xFFF59E0B)),
                      title: const Text('Личный канал',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      trailing: Text(personalChannelTitle,
                          style: TextStyle(
                              color: theme.primary,
                              fontWeight: FontWeight.bold)),
                      onTap: _pickPersonalChannel,
                    ),
                    ListTile(
                      leading:
                          _badge(Icons.auto_awesome, const Color(0xFFA855F7)),
                      title: Row(
                        children: [
                          const Text('Автоматизация чатов',
                              style: TextStyle(fontWeight: FontWeight.w600)),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                                color: theme.primary,
                                borderRadius: BorderRadius.circular(6)),
                            child: Text(
                              'NEW',
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: theme.isDark
                                      ? Colors.black
                                      : Colors.white),
                            ),
                          ),
                        ],
                      ),
                      onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text(
                                'Подключение бизнес-ботов скоро появится в Volna')),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                child: Text(
                  'Подключите бота, который будет отвечать на сообщения от Вашего имени.',
                  style: TextStyle(color: subColor, fontSize: 12.5),
                ),
              ),

              // Карточка: Добавить аккаунт и текущий профиль
              Container(
                decoration: BoxDecoration(
                  color: theme.surfaceBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                      color: theme.isDark ? Colors.white10 : Colors.black12),
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(Icons.person_add_alt_1_outlined,
                          color: theme.primary),
                      title: Text('Добавить аккаунт',
                          style: TextStyle(
                              color: theme.primary,
                              fontWeight: FontWeight.w600)),
                      onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text(
                                'Мультиаккаунт: используйте «Выход» для смены номера')),
                      ),
                    ),
                    ListTile(
                      leading: CircleAvatar(
                        radius: 18,
                        backgroundColor: theme.secondary.withValues(alpha: 0.3),
                        backgroundImage:
                            avatar != null ? FileImage(File(avatar)) : null,
                        child: avatar == null
                            ? Text(fullName.isNotEmpty
                                ? fullName[0].toUpperCase()
                                : 'V')
                            : null,
                      ),
                      title: Text(fullName,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      trailing: Icon(Icons.chevron_right, color: subColor),
                      onTap: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Кнопка: Выход
              Container(
                decoration: BoxDecoration(
                  color: theme.surfaceBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.35)),
                ),
                child: ListTile(
                  leading: const Icon(Icons.logout, color: Colors.redAccent),
                  title: const Text('Выход',
                      style: TextStyle(
                          color: Colors.redAccent,
                          fontWeight: FontWeight.bold)),
                  onTap: () {
                    Navigator.pop(context);
                    tgService.logOut();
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