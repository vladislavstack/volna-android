import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'main.dart';
import 'theme_manager.dart';

class NotificationsSettingsManager extends ChangeNotifier {
  NotificationsSettingsManager._();
  static final NotificationsSettingsManager instance = NotificationsSettingsManager._();

  bool allAccounts = true;
  bool privateChats = true;
  bool groups = true;
  bool channels = true;
  bool stories = false;
  bool reactions = true;

  String callVibration = 'По умолчанию';
  String callRingtone = 'По умолчанию';

  bool showBadge = true;
  bool includeMutedChats = false;
  bool countUnreadMessages = true;

  bool inAppSound = true;
  bool inAppVibrate = true;
  bool inAppPreview = true;
  bool inChatSound = true;
  bool inAppPopup = true;

  bool contactJoined = true;
  bool pinnedMessages = true;

  bool keepAliveService = true;
  bool backgroundConnection = true;
  String repeatNotifications = '1 час';

  Future<void> init() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/volna_notifications_cfg.json');
      if (await f.exists()) {
        final d = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        allAccounts = d['allAccounts'] != false;
        privateChats = d['privateChats'] != false;
        groups = d['groups'] != false;
        channels = d['channels'] != false;
        stories = d['stories'] == true;
        reactions = d['reactions'] != false;
        callVibration = d['callVibration']?.toString() ?? 'По умолчанию';
        callRingtone = d['callRingtone']?.toString() ?? 'По умолчанию';
        showBadge = d['showBadge'] != false;
        includeMutedChats = d['includeMutedChats'] == true;
        countUnreadMessages = d['countUnreadMessages'] != false;
        inAppSound = d['inAppSound'] != false;
        inAppVibrate = d['inAppVibrate'] != false;
        inAppPreview = d['inAppPreview'] != false;
        inChatSound = d['inChatSound'] != false;
        inAppPopup = d['inAppPopup'] != false;
        contactJoined = d['contactJoined'] != false;
        pinnedMessages = d['pinnedMessages'] != false;
        keepAliveService = d['keepAliveService'] != false;
        backgroundConnection = d['backgroundConnection'] != false;
        repeatNotifications = d['repeatNotifications']?.toString() ?? '1 час';
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/volna_notifications_cfg.json');
      await f.writeAsString(jsonEncode({
        'allAccounts': allAccounts,
        'privateChats': privateChats,
        'groups': groups,
        'channels': channels,
        'stories': stories,
        'reactions': reactions,
        'callVibration': callVibration,
        'callRingtone': callRingtone,
        'showBadge': showBadge,
        'includeMutedChats': includeMutedChats,
        'countUnreadMessages': countUnreadMessages,
        'inAppSound': inAppSound,
        'inAppVibrate': inAppVibrate,
        'inAppPreview': inAppPreview,
        'inChatSound': inChatSound,
        'inAppPopup': inAppPopup,
        'contactJoined': contactJoined,
        'pinnedMessages': pinnedMessages,
        'keepAliveService': keepAliveService,
        'backgroundConnection': backgroundConnection,
        'repeatNotifications': repeatNotifications,
      }));
    } catch (_) {}
  }

  void update(VoidCallback fn) {
    fn();
    notifyListeners();
    _save();
  }

  void resetAll() {
    allAccounts = true;
    privateChats = true;
    groups = true;
    channels = true;
    stories = false;
    reactions = true;
    callVibration = 'По умолчанию';
    callRingtone = 'По умолчанию';
    showBadge = true;
    includeMutedChats = false;
    countUnreadMessages = true;
    inAppSound = true;
    inAppVibrate = true;
    inAppPreview = true;
    inChatSound = true;
    inAppPopup = true;
    contactJoined = true;
    pinnedMessages = true;
    keepAliveService = true;
    backgroundConnection = true;
    repeatNotifications = '1 час';
    notifyListeners();
    _save();
  }
}

class NotificationsSettingsScreen extends StatefulWidget {
  const NotificationsSettingsScreen({super.key});
  @override
  State<NotificationsSettingsScreen> createState() => _NotificationsSettingsScreenState();
}

class _NotificationsSettingsScreenState extends State<NotificationsSettingsScreen> {
  Widget _card(dynamic theme, Widget child) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: theme.surfaceBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: theme.isDark ? Colors.white10 : Colors.black12),
        ),
        child: child,
      );

  Widget _secTitle(dynamic theme, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        child: Text(text, style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
      );

  Widget _sw(dynamic theme, String title, String? sub, bool val, ValueChanged<bool> onChanged) => SwitchListTile(
        activeColor: theme.primary,
        title: Text(title),
        subtitle: sub != null ? Text(sub, style: TextStyle(color: theme.isDark ? Colors.white54 : Colors.black54, fontSize: 12)) : null,
        value: val,
        onChanged: onChanged,
      );

  void _pickOption(String title, List<String> opts, String current, ValueChanged<String> onSelect) {
    showModalBottomSheet(
      context: context,
      backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            ...opts.map((o) => ListTile(
                  title: Text(o),
                  trailing: current == o ? Icon(Icons.check, color: VolnaThemeManager.instance.current.primary) : null,
                  onTap: () {
                    onSelect(o);
                    Navigator.pop(ctx);
                  },
                )),
          ],
        ),
      ),
    );
  }

  void _openCategorySheet(String title, bool enabled, ValueChanged<bool> onToggle) {
    showModalBottomSheet(
      context: context,
      backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final theme = VolnaThemeManager.instance.current;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: theme.primary)),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeColor: theme.primary,
                    title: const Text('Показывать уведомления'),
                    value: enabled,
                    onChanged: (v) {
                      enabled = v;
                      onToggle(v);
                      setModal(() {});
                    },
                  ),
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Предпросмотр сообщений'),
                    trailing: Text('Вкл.', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Звук и вибросигнал'),
                    trailing: Text('По умолчанию', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([VolnaThemeManager.instance, NotificationsSettingsManager.instance]),
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        final cfg = NotificationsSettingsManager.instance;
        final subColor = theme.isDark ? Colors.white54 : Colors.black54;

        return Scaffold(
          appBar: AppBar(title: const Text('Уведомления и звуки', style: TextStyle(fontWeight: FontWeight.bold))),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
            children: [
              // 1. Показывать уведомления
              _card(
                theme,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _secTitle(theme, 'Показывать уведомления'),
                    _sw(theme, 'Всех аккаунтов', null, cfg.allAccounts, (v) => cfg.update(() => cfg.allAccounts = v)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Text(
                  'Отключите, если хотите получать только уведомления активного аккаунта.',
                  style: TextStyle(color: subColor, fontSize: 12),
                ),
              ),

              // 2. Уведомления из чатов
              _card(
                theme,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _secTitle(theme, 'Уведомления из чатов'),
                    ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: const Text('Личные чаты'),
                      subtitle: Text('Нажмите для изменения', style: TextStyle(color: subColor, fontSize: 12)),
                      trailing: Switch(
                        activeColor: theme.primary,
                        value: cfg.privateChats,
                        onChanged: (v) => cfg.update(() => cfg.privateChats = v),
                      ),
                      onTap: () => _openCategorySheet('Личные чаты', cfg.privateChats, (v) => cfg.update(() => cfg.privateChats = v)),
                    ),
                    ListTile(
                      leading: const Icon(Icons.group_outlined),
                      title: const Text('Группы'),
                      subtitle: Text('Нажмите для изменения', style: TextStyle(color: subColor, fontSize: 12)),
                      trailing: Switch(
                        activeColor: theme.primary,
                        value: cfg.groups,
                        onChanged: (v) => cfg.update(() => cfg.groups = v),
                      ),
                      onTap: () => _openCategorySheet('Группы', cfg.groups, (v) => cfg.update(() => cfg.groups = v)),
                    ),
                    ListTile(
                      leading: const Icon(Icons.campaign_outlined),
                      title: const Text('Каналы'),
                      subtitle: Text(cfg.channels ? 'Включены' : 'Отключены', style: TextStyle(color: subColor, fontSize: 12)),
                      trailing: Switch(
                        activeColor: theme.primary,
                        value: cfg.channels,
                        onChanged: (v) => cfg.update(() => cfg.channels = v),
                      ),
                      onTap: () => _openCategorySheet('Каналы', cfg.channels, (v) => cfg.update(() => cfg.channels = v)),
                    ),
                    ListTile(
                      leading: const Icon(Icons.play_circle_outline),
                      title: const Text('Истории'),
                      subtitle: Text(cfg.stories ? 'Включены' : 'Отключены', style: TextStyle(color: subColor, fontSize: 12)),
                      trailing: Switch(
                        activeColor: theme.primary,
                        value: cfg.stories,
                        onChanged: (v) => cfg.update(() => cfg.stories = v),
                      ),
                      onTap: () => _openCategorySheet('Истории', cfg.stories, (v) => cfg.update(() => cfg.stories = v)),
                    ),
                    ListTile(
                      leading: const Icon(Icons.favorite_border),
                      title: const Text('Реакции'),
                      subtitle: Text('Сообщения, Истории', style: TextStyle(color: subColor, fontSize: 12)),
                      trailing: Switch(
                        activeColor: theme.primary,
                        value: cfg.reactions,
                        onChanged: (v) => cfg.update(() => cfg.reactions = v),
                      ),
                      onTap: () => _openCategorySheet('Реакции', cfg.reactions, (v) => cfg.update(() => cfg.reactions = v)),
                    ),
                  ],
                ),
              ),

              // 3. Звонки
              _card(
                theme,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _secTitle(theme, 'Звонки'),
                    ListTile(
                      title: const Text('Вибросигнал'),
                      trailing: Text(cfg.callVibration, style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                      onTap: () => _pickOption(
                        'Вибросигнал',
                        ['По умолчанию', 'Короткий', 'Длинный', 'Выкл.'],
                        cfg.callVibration,
                        (v) => cfg.update(() => cfg.callVibration = v),
                      ),
                    ),
                    ListTile(
                      title: const Text('Рингтон'),
                      trailing: Text(cfg.callRingtone, style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                      onTap: () => _pickOption(
                        'Рингтон',
                        ['По умолчанию', 'Volna Wave', 'Классический', 'Без звука'],
                        cfg.callRingtone,
                        (v) => cfg.update(() => cfg.callRingtone = v),
                      ),
                    ),
                  ],
                ),
              ),

              // 4. Счётчик сообщений
              _card(
                theme,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _secTitle(theme, 'Счётчик сообщений'),
                    _sw(theme, 'Показывать счётчик', null, cfg.showBadge, (v) => cfg.update(() => cfg.showBadge = v)),
                    _sw(theme, 'Чаты без уведомлений', null, cfg.includeMutedChats, (v) => cfg.update(() => cfg.includeMutedChats = v)),
                    _sw(theme, 'Число сообщений', null, cfg.countUnreadMessages, (v) => cfg.update(() => cfg.countUnreadMessages = v)),
                  ],
                ),
              ),

              // 5. В приложении
              _card(
                theme,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _secTitle(theme, 'В приложении'),
                    _sw(theme, 'Звук', null, cfg.inAppSound, (v) => cfg.update(() => cfg.inAppSound = v)),
                    _sw(theme, 'Вибросигнал', null, cfg.inAppVibrate, (v) => cfg.update(() => cfg.inAppVibrate = v)),
                    _sw(theme, 'Показывать текст', null, cfg.inAppPreview, (v) => cfg.update(() => cfg.inAppPreview = v)),
                    _sw(theme, 'Звук в чате', null, cfg.inChatSound, (v) => cfg.update(() => cfg.inChatSound = v)),
                    _sw(
                      theme,
                      'Всплывающие окна',
                      'Показывать всплывающие окна, когда приложение открыто.',
                      cfg.inAppPopup,
                      (v) => cfg.update(() => cfg.inAppPopup = v),
                    ),
                  ],
                ),
              ),

              // 6. События
              _card(
                theme,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _secTitle(theme, 'События'),
                    _sw(theme, 'Контакт присоединился к Telegram', null, cfg.contactJoined, (v) => cfg.update(() => cfg.contactJoined = v)),
                    _sw(theme, 'Закреплённые сообщения', null, cfg.pinnedMessages, (v) => cfg.update(() => cfg.pinnedMessages = v)),
                  ],
                ),
              ),

              // 7. Другое
              _card(
                theme,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _secTitle(theme, 'Другое'),
                    _sw(
                      theme,
                      'Перезапуск при закрытии',
                      'Перезапускать приложение, если оно закрыто. Обеспечивает надёжность уведомлений.',
                      cfg.keepAliveService,
                      (v) => cfg.update(() => cfg.keepAliveService = v),
                    ),
                    _sw(
                      theme,
                      'Фоновое соединение',
                      'Поддерживать минимальное фоновое соединение с Telegram, чтобы получать уведомления. Обеспечивает надёжность уведомлений.',
                      cfg.backgroundConnection,
                      (v) => cfg.update(() => cfg.backgroundConnection = v),
                    ),
                    ListTile(
                      title: const Text('Повтор уведомлений'),
                      trailing: Text(cfg.repeatNotifications, style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                      onTap: () => _pickOption(
                        'Повтор уведомлений',
                        ['Никогда', '5 минут', '15 минут', '30 минут', '1 час', '2 часа'],
                        cfg.repeatNotifications,
                        (v) => cfg.update(() => cfg.repeatNotifications = v),
                      ),
                    ),
                  ],
                ),
              ),

              // 8. Сброс
              _card(
                theme,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _secTitle(theme, 'Сброс'),
                    ListTile(
                      title: const Text('Сбросить настройки уведомлений', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        'Сбросить все особые настройки уведомлений для отдельных контактов, групп и каналов.',
                        style: TextStyle(color: subColor, fontSize: 12),
                      ),
                      onTap: () {
                        cfg.resetAll();
                        tgService.syncNow();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Настройки уведомлений сброшены по умолчанию')),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
