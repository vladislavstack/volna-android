import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'main.dart';
import 'theme_manager.dart';
import 'update_and_video.dart';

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
  double _messageFontSize = 15.0;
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
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Кэш медиафайлов очищен')),
        );
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: VolnaThemeManager.instance,
      builder: (context, _) {
        final tm = VolnaThemeManager.instance;
        final theme = tm.current;

        return ListView(
          padding: const EdgeInsets.all(14),
          children: [
            Card(
              color: theme.surfaceBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: theme.primary.withValues(alpha: 0.3)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.palette_outlined, color: theme.primary),
                        const SizedBox(width: 10),
                        const Text('Тема оформления', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ...VolnaThemeManager.presets.map((preset) {
                      final bool selected = theme.id == preset.id;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: [preset.primary, preset.secondary]),
                            border: Border.all(
                              color: selected ? (theme.isDark ? Colors.white : Colors.black) : Colors.transparent,
                              width: 2.5,
                            ),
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
            ),
            const SizedBox(height: 10),
            Card(
              color: theme.surfaceBg,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                    child: Text('Уведомления и звуки', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                  SwitchListTile(
                    activeColor: theme.primary,
                    secondary: Icon(Icons.notifications_active_outlined, color: theme.primary),
                    title: const Text('Уведомления о сообщениях'),
                    subtitle: const Text('Всплывающие баннеры и быстрый ответ'),
                    value: _notificationsEnabled,
                    onChanged: (v) => setState(() => _notificationsEnabled = v),
                  ),
                  SwitchListTile(
                    activeColor: theme.primary,
                    secondary: Icon(Icons.volume_up_outlined, color: theme.primary),
                    title: const Text('Звук уведомлений'),
                    value: _soundEnabled,
                    onChanged: _notificationsEnabled ? (v) => setState(() => _soundEnabled = v) : null,
                  ),
                  SwitchListTile(
                    activeColor: theme.primary,
                    secondary: Icon(Icons.vibration, color: theme.primary),
                    title: const Text('Вибрация'),
                    value: _vibrationEnabled,
                    onChanged: _notificationsEnabled ? (v) => setState(() => _vibrationEnabled = v) : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Card(
              color: theme.surfaceBg,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                    child: Text('Чаты и внешний вид', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                  ListTile(
                    leading: Icon(Icons.text_fields, color: theme.primary),
                    title: Text('Размер текста сообщений: ${_messageFontSize.toInt()}'),
                    subtitle: Slider(
                      activeColor: theme.primary,
                      min: 12,
                      max: 22,
                      divisions: 10,
                      value: _messageFontSize,
                      onChanged: (v) => setState(() => _messageFontSize = v),
                    ),
                  ),
                  SwitchListTile(
                    activeColor: theme.primary,
                    secondary: Icon(Icons.visibility_outlined, color: theme.primary),
                    title: const Text('Показывать статус «в сети»'),
                    value: _showOnlineStatus,
                    onChanged: (v) => setState(() => _showOnlineStatus = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Card(
              color: theme.surfaceBg,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                    child: Text('Данные и память', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                  SwitchListTile(
                    activeColor: theme.primary,
                    secondary: Icon(Icons.photo_outlined, color: theme.primary),
                    title: const Text('Автозагрузка фото'),
                    value: _autoDownloadPhotos,
                    onChanged: (v) => setState(() => _autoDownloadPhotos = v),
                  ),
                  SwitchListTile(
                    activeColor: theme.primary,
                    secondary: Icon(Icons.mic_none, color: theme.primary),
                    title: const Text('Автозагрузка голосовых и кружочков'),
                    value: _autoDownloadVoice,
                    onChanged: (v) => setState(() => _autoDownloadVoice = v),
                  ),
                  ListTile(
                    leading: const Icon(Icons.cleaning_services_outlined, color: Colors.orangeAccent),
                    title: const Text('Очистить кэш медиа'),
                    subtitle: Text('Занято на устройстве: $_cacheSizeText'),
                    onTap: _clearCache,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Card(
              color: theme.surfaceBg,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(Icons.system_update, color: theme.primary),
                    title: const Text('Проверить обновления Volna'),
                    subtitle: const Text('Текущая версия: ${VolnaUpdater.currentVersion}'),
                    onTap: () => VolnaUpdater.checkForUpdates(context, showNoUpdatesToast: true),
                  ),
                  const Divider(height: 1, indent: 56),
                  ListTile(
                    leading: Icon(Icons.info_outline, color: theme.secondary),
                    title: const Text('О приложении Volna'),
                    subtitle: const Text('Клиент Telegram на базе TDLib • Сборка без границ'),
                  ),
                ],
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
                    title: const Text('Темы и настройки'),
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
