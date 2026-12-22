import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'main.dart';
import 'theme_manager.dart';
import 'update_and_video.dart';
import 'chat_screen.dart';

class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key});
  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  bool _notificationsEnabled = true;
  bool _soundEnabled = true;
  bool _vibrationEnabled = true;
  bool _autoDownloadPhotos = true;
  bool _autoDownloadVoice = true;
  bool _showOnlineStatus = true;
  String _selectedLanguage = 'Русский';
  String _cacheSizeText = 'Подсчёт...';

  @override
  void initState() {
    super.initState();
    _calcCacheSize();
  }

  Future<void> _calcCacheSize() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final filesDir = Directory('${dir.path}/tdlib_files');
      int bytes = 0;
      if (await filesDir.exists()) {
        await for (final f in filesDir.list(recursive: true)) {
          if (f is File) bytes += await f.length();
        }
      }
      if (mounted) {
        setState(() => _cacheSizeText = '${(bytes / (1024 * 1024)).toStringAsFixed(1)} МБ');
      }
    } catch (_) {
      if (mounted) setState(() => _cacheSizeText = '0.0 МБ');
    }
  }

  Future<void> _clearCache() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final filesDir = Directory('${dir.path}/tdlib_files');
      if (await filesDir.exists()) {
        await filesDir.delete(recursive: true);
        await filesDir.create(recursive: true);
      }
      tgService.downloadedFiles.clear();
      await _calcCacheSize();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Кэш медиафайлов очищен')));
      }
    } catch (_) {}
  }

  Widget _iconBadge(IconData icon, Color color) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        shape: BoxShape.circle,
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }

  void _editFieldDialog(String title, String initial, void Function(String) onSave) {
    final ctrl = TextEditingController(text: initial);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
        title: Text(title),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: VolnaThemeManager.instance.current.primary,
              foregroundColor: Colors.black,
            ),
            onPressed: () {
              onSave(ctrl.text);
              Navigator.pop(ctx);
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
  }

  void _openAccountSheet() {
    final theme = VolnaThemeManager.instance.current;
    final u = tgService.currentUser;
    final phone = u?['phone_number']?.toString() ?? '';
    final username = u?['usernames']?['editable_username']?.toString() ?? '';

    showModalBottomSheet(
      context: context,
      backgroundColor: theme.surfaceBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Аккаунт', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: theme.primary)),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.phone_outlined, color: theme.primary),
                title: Text(phone.isNotEmpty ? '+$phone' : 'Номер скрыт'),
                subtitle: const Text('Номер телефона'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.alternate_email, color: theme.primary),
                title: Text(username.isNotEmpty ? '@$username' : 'Указать имя пользователя'),
                subtitle: const Text('Имя пользователя'),
                onTap: () {
                  Navigator.pop(ctx);
                  _editFieldDialog('Имя пользователя', username, tgService.updateUsername);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.info_outline, color: theme.primary),
                title: const Text('О себе'),
                subtitle: const Text('Нажмите, чтобы изменить описание профиля'),
                onTap: () {
                  Navigator.pop(ctx);
                  _editFieldDialog('О себе', '', tgService.updateBio);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openChatThemesSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) {
        return ListenableBuilder(
          listenable: VolnaThemeManager.instance,
          builder: (ctx, __) {
            final tm = VolnaThemeManager.instance;
            final theme = tm.current;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Настройки чатов и темы', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: theme.primary)),
                    const SizedBox(height: 6),
                    Text('Выберите цветовую тему оформления приложения:', style: TextStyle(fontSize: 13, color: theme.isDark ? Colors.white60 : Colors.black54)),
                    const SizedBox(height: 12),
                    ...VolnaThemeManager.presets.map((preset) {
                      final bool selected = theme.id == preset.id;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: [preset.primary, preset.secondary]),
                            border: Border.all(color: selected ? (theme.isDark ? Colors.white : Colors.black) : Colors.transparent, width: 2.5),
                          ),
                        ),
                        title: Text(preset.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        trailing: selected
                            ? Icon(Icons.check_circle, color: theme.primary)
                            : Icon(Icons.circle_outlined, color: theme.isDark ? Colors.white24 : Colors.black26),
                        onTap: () => tm.setTheme(preset),
                      );
                    }),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _openPrivacySheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final theme = VolnaThemeManager.instance.current;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Конфиденциальность', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: theme.primary)),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: theme.primary,
                    title: const Text('Показывать время захода и «в сети»'),
                    value: _showOnlineStatus,
                    onChanged: (v) {
                      setState(() => _showOnlineStatus = v);
                      setModalState(() {});
                    },
                  ),
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.key_outlined),
                    title: Text('Ключи доступа и облачный пароль'),
                    subtitle: Text('Защищено шифрованием Telegram MTProto'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
  void _openNotificationsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final theme = VolnaThemeManager.instance.current;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Уведомления и звуки', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: theme.primary)),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: theme.primary,
                    title: const Text('Уведомления о сообщениях'),
                    value: _notificationsEnabled,
                    onChanged: (v) {
                      setState(() => _notificationsEnabled = v);
                      setModalState(() {});
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: theme.primary,
                    title: const Text('Звук уведомлений'),
                    value: _soundEnabled,
                    onChanged: _notificationsEnabled
                        ? (v) {
                            setState(() => _soundEnabled = v);
                            setModalState(() {});
                          }
                        : null,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: theme.primary,
                    title: const Text('Вибрация и счётчик'),
                    value: _vibrationEnabled,
                    onChanged: _notificationsEnabled
                        ? (v) {
                            setState(() => _vibrationEnabled = v);
                            setModalState(() {});
                          }
                        : null,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openDataSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final theme = VolnaThemeManager.instance.current;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Данные и память', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: theme.primary)),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: theme.primary,
                    title: const Text('Автозагрузка фотографий'),
                    value: _autoDownloadPhotos,
                    onChanged: (v) {
                      setState(() => _autoDownloadPhotos = v);
                      setModalState(() {});
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: theme.primary,
                    title: const Text('Автозагрузка голосовых и кружочков'),
                    value: _autoDownloadVoice,
                    onChanged: (v) {
                      setState(() => _autoDownloadVoice = v);
                      setModalState(() {});
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.cleaning_services_outlined, color: Colors.orangeAccent),
                    title: const Text('Очистить кэш медиафайлов'),
                    subtitle: Text('Занято: $_cacheSizeText'),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await _clearCache();
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openFoldersSheet() {
    final theme = VolnaThemeManager.instance.current;
    showModalBottomSheet(
      context: context,
      backgroundColor: theme.surfaceBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Папки с чатами', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: theme.primary)),
              const SizedBox(height: 8),
              if (tgService.chatFolders.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('У вас пока нет пользовательских папок в Telegram. Создайте папку в настройках Telegram, и она появится здесь.'),
                )
              else
                ...tgService.chatFolders.map((f) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.folder_outlined, color: theme.primary),
                      title: Text(f['title']?.toString() ?? 'Папка'),
                      onTap: () {
                        tgService.selectChatFolder(f['id'] ?? 0);
                        Navigator.pop(ctx);
                      },
                    )),
            ],
          ),
        ),
      ),
    );
  }

  void _openPostcardsCatalog() {
    final theme = VolnaThemeManager.instance.current;
    showModalBottomSheet(
      context: context,
      backgroundColor: theme.surfaceBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Каталог открыток Volna', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: theme.primary)),
              const SizedBox(height: 6),
              Text('Отправляйте фирменные открытки прямо из панели эмодзи в любом чате!', style: TextStyle(fontSize: 13, color: theme.isDark ? Colors.white60 : Colors.black54)),
              const SizedBox(height: 12),
              const ListTile(leading: Text('🎉', style: TextStyle(fontSize: 28)), title: Text('С праздником!')),
              const ListTile(leading: Text('❤️', style: TextStyle(fontSize: 28)), title: Text('Люблю тебя')),
              const ListTile(leading: Text('🎂', style: TextStyle(fontSize: 28)), title: Text('С Днём Рождения!')),
              const ListTile(leading: Text('✨', style: TextStyle(fontSize: 28)), title: Text('Удачи и вдохновения')),
            ],
          ),
        ),
      ),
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
        final name = '${u?['first_name'] ?? 'Пользователь'} ${u?['last_name'] ?? ''}'.trim();
        final phone = u?['phone_number']?.toString() ?? '';
        final avatar = tgService.getFilePath(u?['profile_photo']?['small'] as Map<String, dynamic>?);

        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
          children: [
            // Аватарка и имя пользователя в шапке настроек
            Center(
              child: GestureDetector(
                onTap: () async {
                  final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
                  if (img != null) tgService.setProfilePhoto(img.path);
                },
                child: Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    CircleAvatar(
                      radius: 46,
                      backgroundColor: theme.secondary.withValues(alpha: 0.25),
                      backgroundImage: avatar != null ? FileImage(File(avatar)) : null,
                      child: avatar == null
                          ? Text(
                              name.isNotEmpty ? name[0].toUpperCase() : 'V',
                              style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: theme.primary),
                            )
                          : null,
                    ),
                    CircleAvatar(
                      radius: 15,
                      backgroundColor: theme.primary,
                      child: Icon(Icons.camera_alt, size: 16, color: theme.isDark ? Colors.black : Colors.white),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Center(child: Text(name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
            if (phone.isNotEmpty)
              Center(child: Text('+$phone', style: TextStyle(color: subColor, fontSize: 13.5))),
            const SizedBox(height: 14),

            // Основная карточка настроек с пунктом "Аккаунт"
            Container(
              decoration: BoxDecoration(
                color: theme.surfaceBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: theme.isDark ? Colors.white10 : Colors.black12),
              ),
              child: Column(
                children: [
                  ListTile(
                    leading: _iconBadge(Icons.person_outline, const Color(0xFF0EA5E9)),
                    title: const Text('Аккаунт', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
                    subtitle: Text('Номер, имя пользователя, «О себе»', style: TextStyle(color: subColor, fontSize: 12.5)),
                    trailing: Icon(Icons.chevron_right, color: subColor, size: 20),
                    onTap: _openAccountSheet,
                  ),
                  ListTile(
                    leading: _iconBadge(Icons.chat_bubble_outline, const Color(0xFF38BDF8)),
                    title: const Text('Настройки чатов', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
                    subtitle: Text('Обои, неоновый режим, тема: ${theme.name}', style: TextStyle(color: subColor, fontSize: 12.5)),
                    trailing: Icon(Icons.chevron_right, color: subColor, size: 20),
                    onTap: _openChatThemesSheet,
                  ),
                  ListTile(
                    leading: _iconBadge(Icons.lock_outline, const Color(0xFF34D399)),
                    title: const Text('Конфиденциальность', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
                    subtitle: Text('Время захода, устройства, ключи доступа', style: TextStyle(color: subColor, fontSize: 12.5)),
                    trailing: Icon(Icons.chevron_right, color: subColor, size: 20),
                    onTap: _openPrivacySheet,
                  ),
                  ListTile(
                    leading: _iconBadge(Icons.notifications_none, const Color(0xFFFB7185)),
                    title: const Text('Уведомления', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
                    subtitle: Text('Звуки, звонки, счётчик сообщений', style: TextStyle(color: subColor, fontSize: 12.5)),
                    trailing: Icon(Icons.chevron_right, color: subColor, size: 20),
                    onTap: _openNotificationsSheet,
                  ),
                  ListTile(
                    leading: _iconBadge(Icons.pie_chart_outline, const Color(0xFF2DD4BF)),
                    title: const Text('Данные и память', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
                    subtitle: Text('Настройки загрузки медиафайлов ($_cacheSizeText)', style: TextStyle(color: subColor, fontSize: 12.5)),
                    trailing: Icon(Icons.chevron_right, color: subColor, size: 20),
                    onTap: _openDataSheet,
                  ),
                  ListTile(
                    leading: _iconBadge(Icons.folder_outlined, const Color(0xFFFACC15)),
                    title: const Text('Папки с чатами', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
                    subtitle: Text('Сортировка чатов по папкам', style: TextStyle(color: subColor, fontSize: 12.5)),
                    trailing: Icon(Icons.chevron_right, color: subColor, size: 20),
                    onTap: _openFoldersSheet,
                  ),
                  ListTile(
                    leading: _iconBadge(Icons.devices_outlined, const Color(0xFFFB923C)),
                    title: const Text('Устройства', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
                    subtitle: Text('Управление активными сеансами', style: TextStyle(color: subColor, fontSize: 12.5)),
                    trailing: Icon(Icons.chevron_right, color: subColor, size: 20),
                    onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Активный сеанс: Volna Android (TDLib)')),
                    ),
                  ),
                  ListTile(
                    leading: _iconBadge(Icons.language, const Color(0xFFC084FC)),
                    title: const Text('Язык', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
                    subtitle: Text(_selectedLanguage, style: TextStyle(color: subColor, fontSize: 12.5)),
                    trailing: Icon(Icons.chevron_right, color: subColor, size: 20),
                    onTap: () => setState(() => _selectedLanguage = _selectedLanguage == 'Русский' ? 'English' : 'Русский'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: theme.surfaceBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: theme.primary.withValues(alpha: 0.45)),
              ),
              child: Column(
                children: [
                  ListTile(
                    leading: _iconBadge(Icons.star_border, const Color(0xFFD946EF)),
                    title: const Text('Подписка Volna+', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
                    subtitle: Text('Оплата подписки скоро откроется', style: TextStyle(color: subColor, fontSize: 12.5)),
                    trailing: Icon(Icons.chevron_right, color: subColor, size: 20),
                    onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Volna+ скоро станет доступна для всех пользователей')),
                    ),
                  ),
                  ListTile(
                    leading: _iconBadge(Icons.card_giftcard, theme.primary),
                    title: const Text('Каталог открыток Volna', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
                    subtitle: Text('Доступно 4 открытки', style: TextStyle(color: subColor, fontSize: 12.5)),
                    trailing: Icon(Icons.chevron_right, color: subColor, size: 20),
                    onTap: _openPostcardsCatalog,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            GestureDetector(
              onTap: () => VolnaUpdater.checkForUpdates(context, showNoUpdatesToast: true),
              child: Center(
                child: Text(
                  'Volna Messenger для Android v${VolnaUpdater.currentVersion}',
                  style: TextStyle(color: subColor, fontSize: 13),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class ProfileTab extends StatelessWidget {
  final VoidCallback onOpenSettings;
  const ProfileTab({super.key, required this.onOpenSettings});

  void _editFieldDialog(BuildContext context, String title, String initial, void Function(String) onSave) {
    final ctrl = TextEditingController(text: initial);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
        title: Text(title),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: VolnaThemeManager.instance.current.primary,
              foregroundColor: Colors.black,
            ),
            onPressed: () {
              onSave(ctrl.text);
              Navigator.pop(ctx);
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
      listenable: Listenable.merge([tgService, VolnaThemeManager.instance]),
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        final u = tgService.currentUser;
        final name = '${u?['first_name'] ?? 'Пользователь'} ${u?['last_name'] ?? ''}'.trim();
        final phone = u?['phone_number']?.toString() ?? '';
        final username = u?['usernames']?['editable_username']?.toString() ?? '';
        final avatar = tgService.getFilePath(u?['profile_photo']?['small'] as Map<String, dynamic>?);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: GestureDetector(
                onTap: () async {
                  final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
                  if (img != null) tgService.setProfilePhoto(img.path);
                },
                child: Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    CircleAvatar(
                      radius: 52,
                      backgroundColor: theme.secondary.withValues(alpha: 0.3),
                      backgroundImage: avatar != null ? FileImage(File(avatar)) : null,
                      child: avatar == null
                          ? Text(
                              name.isNotEmpty ? name[0].toUpperCase() : 'V',
                              style: TextStyle(fontSize: 38, fontWeight: FontWeight.bold, color: theme.primary),
                            )
                          : null,
                    ),
                    CircleAvatar(
                      radius: 17,
                      backgroundColor: theme.primary,
                    child: const Icon(Icons.camera_alt, size: 18, color: Colors.black),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Center(child: Text(name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold))),
          if (phone.isNotEmpty)
            Center(
              child: Text(
                '+$phone',
                style: TextStyle(color: theme.isDark ? Colors.white60 : Colors.black54, fontSize: 14),
              ),
            ),
          const SizedBox(height: 20),
          Card(
            color: theme.surfaceBg,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.alternate_email, color: theme.primary),
                  title: Text(username.isNotEmpty ? '@$username' : 'Указать имя пользователя'),
                  subtitle: const Text('Имя пользователя'),
                  onTap: () => _editFieldDialog(context, 'Имя пользователя', username, tgService.updateUsername),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(Icons.info_outline, color: theme.primary),
                  title: const Text('О себе'),
                  subtitle: const Text('Нажмите, чтобы изменить описание профиля'),
                  onTap: () => _editFieldDialog(context, 'О себе', '', tgService.updateBio),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(Icons.palette_outlined, color: theme.primary),
                  title: const Text('Настройки и темы'),
                  onTap: onOpenSettings,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.redAccent,
              side: const BorderSide(color: Colors.redAccent),
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            icon: const Icon(Icons.logout),
            label: const Text('Выйти из аккаунта', style: TextStyle(fontWeight: FontWeight.bold)),
            onPressed: () => tgService.logOut(),
          ),
        ],
      );
    },
  );
  }
}

class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({super.key});
  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  final _ctrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = VolnaThemeManager.instance.current;
    final results = tgService.chats.where((c) {
      final title = (c['title']?.toString() ?? '').toLowerCase();
      return _query.isEmpty || title.contains(_query.toLowerCase());
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Поиск чатов...', border: InputBorder.none),
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
        actions: [
          if (_query.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () {
                _ctrl.clear();
                setState(() => _query = '');
              },
            ),
        ],
      ),
      body: ListView.builder(
        itemCount: results.length,
        itemBuilder: (context, i) {
          final chat = results[i];
          final int chatId = chat['id'] as int;
          final String title = chat['title']?.toString() ?? 'Чат';
          final avatar = tgService.getFilePath(chat['photo']?['small'] as Map<String, dynamic>?);
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: theme.secondary.withValues(alpha: 0.25),
              backgroundImage: avatar != null ? FileImage(File(avatar)) : null,
              child: avatar == null ? Text(title.isNotEmpty ? title[0].toUpperCase() : '?') : null,
            ),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            onTap: () => Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => ChatScreen(chatId: chatId, chatTitle: title, avatarPath: avatar)),
            ),
          );
        },
      ),
    );
  }
}
