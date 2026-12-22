import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'theme_manager.dart';

class ChatAppearanceManager extends ChangeNotifier {
  ChatAppearanceManager._();
  static final ChatAppearanceManager instance = ChatAppearanceManager._();

  double messageFontSize = 15.0;
  double bubbleRadius = 18.0;
  int wallpaperIndex = 0;
  Color nameColor = const Color(0xFF0EA5E9);
  bool threeLineChatList = false;
  int appIconIndex = 0;
  String swipeAction = 'Сменить папку';
  bool autoNightTheme = false;
  bool inAppBrowser = true;
  bool animationsEnabled = true;
  bool tapToBrowseMedia = true;
  bool raiseToListen = true;
  bool raiseToSpeak = false;
  bool pauseMusicOnRecord = true;
  bool pauseMusicOnMedia = false;
  bool directShare = true;
  bool showSensitiveContent = false;
  bool sendByEnter = false;
  String distanceUnit = 'Автоматически';

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      messageFontSize = prefs.getDouble('chat_font_size') ?? 15.0;
      bubbleRadius = prefs.getDouble('chat_bubble_radius') ?? 18.0;
      wallpaperIndex = prefs.getInt('chat_wallpaper_idx') ?? 0;
      threeLineChatList = prefs.getBool('chat_three_line') ?? false;
      swipeAction = prefs.getString('chat_swipe_action') ?? 'Сменить папку';
      inAppBrowser = prefs.getBool('chat_in_app_browser') ?? true;
      sendByEnter = prefs.getBool('chat_send_by_enter') ?? false;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('chat_font_size', messageFontSize);
      await prefs.setDouble('chat_bubble_radius', bubbleRadius);
      await prefs.setInt('chat_wallpaper_idx', wallpaperIndex);
      await prefs.setBool('chat_three_line', threeLineChatList);
      await prefs.setString('chat_swipe_action', swipeAction);
      await prefs.setBool('chat_in_app_browser', inAppBrowser);
      await prefs.setBool('chat_send_by_enter', sendByEnter);
    } catch (_) {}
  }

  void update(VoidCallback fn) {
    fn();
    notifyListeners();
    _save();
  }
}

class ChatSettingsScreen extends StatefulWidget {
  const ChatSettingsScreen({super.key});
  @override
  State<ChatSettingsScreen> createState() => _ChatSettingsScreenState();
}

class _ChatSettingsScreenState extends State<ChatSettingsScreen> {
  static const List<Color> _nameColors = [
    Color(0xFF0EA5E9),
    Color(0xFFEF4444),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
    Color(0xFFA855F7),
    Color(0xFFEC4899),
  ];

  static const List<String> _swipeOptions = [
    'Сменить папку',
    'Закрепить',
    'Прочитать',
    'Архивировать',
    'Удалить',
  ];

  Widget _card(VolnaTheme theme, Widget child) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: theme.surfaceBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.isDark ? Colors.white10 : Colors.black12),
      ),
      child: child,
    );
  }

  void _pickNameColor() {
    final cfg = ChatAppearanceManager.instance;
    showModalBottomSheet(
      context: context,
      backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Цвет Вашего имени', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 14),
              Wrap(
                spacing: 14,
                children: _nameColors.map((c) {
                  return GestureDetector(
                    onTap: () {
                      cfg.update(() => cfg.nameColor = c);
                      Navigator.pop(ctx);
                    },
                    child: CircleAvatar(
                      radius: 22,
                      backgroundColor: c,
                      child: cfg.nameColor == c ? const Icon(Icons.check, color: Colors.white) : null,
                    ),
                  );
                }).toList(),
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
      listenable: Listenable.merge([VolnaThemeManager.instance, ChatAppearanceManager.instance]),
      builder: (context, _) {
        final tm = VolnaThemeManager.instance;
        final theme = tm.current;
        final cfg = ChatAppearanceManager.instance;
        final subColor = theme.isDark ? Colors.white54 : Colors.black54;

        final bgPreview = [
          [theme.scaffoldBg, theme.surfaceBg],
          [theme.scaffoldBg, theme.primary.withValues(alpha: 0.22)],
          [theme.secondary.withValues(alpha: 0.25), theme.primary.withValues(alpha: 0.22)],
        ];

        return Scaffold(
          appBar: AppBar(
            title: const Text('Настройки чатов', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
            children: [
              // 1. Размер текста + живое превью пузырей сообщений
              _card(
                theme,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Размер текста сообщений', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
                          Text('${cfg.messageFontSize.toInt()}', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 15)),
                        ],
                      ),
                    ),
                    Slider(
                      activeColor: theme.primary,
                      min: 12,
                      max: 22,
                      divisions: 10,
                      value: cfg.messageFontSize,
                      onChanged: (v) => cfg.update(() => cfg.messageFontSize = v),
                    ),
                    // Превью диалога
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        gradient: LinearGradient(
                          colors: bgPreview[cfg.wallpaperIndex % bgPreview.length],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(colors: theme.peerBubbleGradient),
                                borderRadius: BorderRadius.only(
                                  topLeft: Radius.circular(cfg.bubbleRadius),
                                  topRight: Radius.circular(cfg.bubbleRadius),
                                  bottomLeft: const Radius.circular(5),
                                  bottomRight: Radius.circular(cfg.bubbleRadius),
                                ),
                                border: Border.all(color: theme.secondary.withValues(alpha: 0.45)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.only(left: 6),
                                    decoration: BoxDecoration(
                                      border: Border(left: BorderSide(color: cfg.nameColor, width: 2.5)),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text('Vlad', style: TextStyle(color: cfg.nameColor, fontWeight: FontWeight.bold, fontSize: 12)),
                                        Text('Доброе утро! 👋', style: TextStyle(fontSize: cfg.messageFontSize - 2, color: subColor)),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text('Знаешь, который час?', style: TextStyle(fontSize: cfg.messageFontSize)),
                                      const SizedBox(width: 8),
                                      Text('11:06', style: TextStyle(fontSize: 10.5, color: subColor)),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(colors: theme.myBubbleGradient),
                                borderRadius: BorderRadius.only(
                                  topLeft: Radius.circular(cfg.bubbleRadius),
                                  topRight: Radius.circular(cfg.bubbleRadius),
                                  bottomLeft: Radius.circular(cfg.bubbleRadius),
                                  bottomRight: const Radius.circular(5),
                                ),
                                border: Border.all(color: theme.primary.withValues(alpha: 0.55)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text('В Токио утро 😎', style: TextStyle(fontSize: cfg.messageFontSize)),
                                  const SizedBox(width: 8),
                                  Text('11:21', style: TextStyle(fontSize: 10.5, color: subColor)),
                                  const SizedBox(width: 3),
                                  Icon(Icons.done_all, size: 14, color: theme.primary),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ListTile(
                      leading: Icon(Icons.wallpaper_outlined, color: theme.primary),
                      title: Text('Изменить обои', style: TextStyle(color: theme.primary, fontWeight: FontWeight.w600)),
                      subtitle: Text('Вариант ${(cfg.wallpaperIndex % 3) + 1} из 3', style: TextStyle(color: subColor, fontSize: 12)),
                      onTap: () => cfg.update(() => cfg.wallpaperIndex = (cfg.wallpaperIndex + 1) % 3),
                    ),
                    ListTile(
                      leading: Icon(Icons.color_lens_outlined, color: theme.primary),
                      title: Text('Изменить цвет имени', style: TextStyle(color: theme.primary, fontWeight: FontWeight.w600)),
                      trailing: CircleAvatar(radius: 13, backgroundColor: cfg.nameColor),
                      onTap: _pickNameColor,
                    ),
                  ],
                ),
              ),

              // 2. Цветовая тема
              _card(
                theme,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                      child: Text('Цветовая тема', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
                    ),
                    SizedBox(
                      height: 112,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        itemCount: VolnaThemeManager.presets.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (_, i) {
                          final preset = VolnaThemeManager.presets[i];
                          final selected = preset.id == theme.id;
                          return GestureDetector(
                            onTap: () => tm.setTheme(preset),
                            child: Container(
                              width: 82,
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: preset.scaffoldBg,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: selected ? theme.primary : Colors.white12,
                                  width: selected ? 2.5 : 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Container(
                                      height: 16,
                                      width: 44,
                                      decoration: BoxDecoration(color: preset.surfaceBg, borderRadius: BorderRadius.circular(8)),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: Container(
                                      height: 16,
                                      width: 48,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(colors: preset.myBubbleGradient),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    preset.name.split(' ').first,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: preset.isDark ? Colors.white : Colors.black87,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 6),
                    ListTile(
                      leading: Icon(theme.isDark ? Icons.wb_sunny_outlined : Icons.nightlight_round, color: theme.primary),
                      title: Text(
                        theme.isDark ? 'Переключить на дневную тему' : 'Переключить на ночную тему',
                        style: TextStyle(color: theme.primary, fontWeight: FontWeight.w600),
                      ),
                      onTap: () {
                        final target = theme.isDark
                            ? VolnaThemeManager.presets.firstWhere((p) => !p.isDark, orElse: () => VolnaThemeManager.presets.last)
                            : VolnaThemeManager.presets.first;
                        tm.setTheme(target);
                      },
                    ),
                  ],
                ),
              ),

              // 3. Углы блоков с сообщениями
              _card(
                theme,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Углы блоков с сообщениями', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
                          Text('${cfg.bubbleRadius.toInt()}', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 15)),
                        ],
                      ),
                    ),
                    Slider(
                      activeColor: theme.primary,
                      min: 4,
                      max: 24,
                      divisions: 20,
                      value: cfg.bubbleRadius,
                      onChanged: (v) => cfg.update(() => cfg.bubbleRadius = v),
                    ),
                  ],
                ),
              ),

              // 4. Список чатов (Двухстрочный / Трёхстрочный)
              _card(
                theme,
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Список чатов', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => cfg.update(() => cfg.threeLineChatList = false),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: !cfg.threeLineChatList ? theme.primary : Colors.white12, width: 2),
                                ),
                                child: Column(
                                  children: [
                                    Icon(Icons.view_agenda_outlined, color: !cfg.threeLineChatList ? theme.primary : subColor),
                                    const SizedBox(height: 6),
                                    const Text('Двухстрочный', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => cfg.update(() => cfg.threeLineChatList = true),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: cfg.threeLineChatList ? theme.primary : Colors.white12, width: 2),
                                ),
                                child: Column(
                                  children: [
                                    Icon(Icons.view_stream_outlined, color: cfg.threeLineChatList ? theme.primary : subColor),
                                    const SizedBox(height: 6),
                                    const Text('Трёхстрочный', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // 5. Иконка приложения
              _card(
                theme,
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Иконка приложения', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _appIconItem(theme, cfg, 0, 'Океан', const Color(0xFF00F5D4), Icons.waves),
                          _appIconItem(theme, cfg, 1, 'Premium', const Color(0xFFA855F7), Icons.star),
                          _appIconItem(theme, cfg, 2, 'Турбо', const Color(0xFF38BDF8), Icons.bolt),
                          _appIconItem(theme, cfg, 3, 'Ночь', const Color(0xFF1E293B), Icons.nightlight_round),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // 6. Смахивание влево в списке чатов
              _card(
                theme,
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Смахивание влево в списке чатов', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _swipeOptions.map((opt) {
                          final sel = cfg.swipeAction == opt;
                          return ChoiceChip(
                            label: Text(opt),
                            selected: sel,
                            selectedColor: theme.primary,
                            labelStyle: TextStyle(
                              color: sel ? (theme.isDark ? Colors.black : Colors.white) : null,
                              fontWeight: FontWeight.bold,
                            ),
                            onSelected: (_) => cfg.update(() => cfg.swipeAction = opt),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),

              // 7. Переключатели поведения
              _card(
                theme,
                Column(
                  children: [
                    SwitchListTile(
                      activeColor: theme.primary,
                      secondary: const Icon(Icons.brightness_auto_outlined),
                      title: const Text('Смена темы ночью'),
                      subtitle: Text(cfg.autoNightTheme ? 'Включена' : 'Выключена', style: TextStyle(color: subColor, fontSize: 12)),
                      value: cfg.autoNightTheme,
                      onChanged: (v) => cfg.update(() => cfg.autoNightTheme = v),
                    ),
                    SwitchListTile(
                      activeColor: theme.primary,
                      secondary: const Icon(Icons.language),
                      title: const Text('Встроенный браузер'),
                      subtitle: Text('Открывать ссылки в приложении', style: TextStyle(color: subColor, fontSize: 12)),
                      value: cfg.inAppBrowser,
                      onChanged: (v) => cfg.update(() => cfg.inAppBrowser = v),
                    ),
                    SwitchListTile(
                      activeColor: theme.primary,
                      secondary: const Icon(Icons.play_circle_outline),
                      title: const Text('Анимации'),
                      subtitle: Text('Настройки для экономии заряда', style: TextStyle(color: subColor, fontSize: 12)),
                      value: cfg.animationsEnabled,
                      onChanged: (v) => cfg.update(() => cfg.animationsEnabled = v),
                    ),
                    ListTile(
                      leading: const Icon(Icons.emoji_emotions_outlined),
                      title: const Text('Стикеры и эмодзи'),
                      subtitle: Text('Настройки стикеров, эмодзи и реакций', style: TextStyle(color: subColor, fontSize: 12)),
                      onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Наборы стикеров синхронизированы с Telegram')),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.mic_none),
                      title: const Text('Расшифровка звука'),
                      subtitle: Text('Диктовка и субтитры', style: TextStyle(color: subColor, fontSize: 12)),
                      onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Распознавание речи готово к работе')),
                      ),
                    ),
                  ],
                ),
              ),

              // 8. Медиафайлы и звук
              _card(
                theme,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                      child: Text('Медиафайлы и звук', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
                    ),
                    SwitchListTile(
                      activeColor: theme.primary,
                      title: const Text('Листать медиафайлы по нажатию'),
                      subtitle: Text('Листать нажатием у края экрана в режиме просмотра', style: TextStyle(color: subColor, fontSize: 12)),
                      value: cfg.tapToBrowseMedia,
                      onChanged: (v) => cfg.update(() => cfg.tapToBrowseMedia = v),
                    ),
                    SwitchListTile(
                      activeColor: theme.primary,
                      title: const Text('Поднести и слушать'),
                      subtitle: Text('Переключаться на верхний динамик у уха', style: TextStyle(color: subColor, fontSize: 12)),
                      value: cfg.raiseToListen,
                      onChanged: (v) => cfg.update(() => cfg.raiseToListen = v),
                    ),
                    SwitchListTile(
                      activeColor: theme.primary,
                      title: const Text('Поднести и говорить'),
                      subtitle: Text('Записывать голосовое, когда подносите телефон к уху', style: TextStyle(color: subColor, fontSize: 12)),
                      value: cfg.raiseToSpeak,
                      onChanged: (v) => cfg.update(() => cfg.raiseToSpeak = v),
                    ),
                    SwitchListTile(
                      activeColor: theme.primary,
                      title: const Text('Пауза музыки при записи'),
                      subtitle: Text('Останавливать музыку на время записи видеосообщения', style: TextStyle(color: subColor, fontSize: 12)),
                      value: cfg.pauseMusicOnRecord,
                      onChanged: (v) => cfg.update(() => cfg.pauseMusicOnRecord = v),
                    ),
                    SwitchListTile(
                      activeColor: theme.primary,
                      title: const Text('Пауза музыки при запуске медиа'),
                      value: cfg.pauseMusicOnMedia,
                      onChanged: (v) => cfg.update(() => cfg.pauseMusicOnMedia = v),
                    ),
                    ListTile(
                      title: const Text('Микрофон'),
                      trailing: Text('Встроенный', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),

              // 9. Прочие настройки
              _card(
                theme,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                      child: Text('Прочие настройки', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 14)),
                    ),
                    SwitchListTile(
                      activeColor: theme.primary,
                      title: const Text('Direct Share'),
                      subtitle: Text('Показывать недавние чаты в меню', style: TextStyle(color: subColor, fontSize: 12)),
                      value: cfg.directShare,
                      onChanged: (v) => cfg.update(() => cfg.directShare = v),
                    ),
                    SwitchListTile(
                      activeColor: theme.primary,
                      title: const Text('Показывать материалы 18+'),
                      subtitle: Text('Не скрывать медиа, предназначенные только для взрослых', style: TextStyle(color: subColor, fontSize: 12)),
                      value: cfg.showSensitiveContent,
                      onChanged: (v) => cfg.update(() => cfg.showSensitiveContent = v),
                    ),
                    SwitchListTile(
                      activeColor: theme.primary,
                      title: const Text('Отправка по Enter'),
                      value: cfg.sendByEnter,
                      onChanged: (v) => cfg.update(() => cfg.sendByEnter = v),
                    ),
                    ListTile(
                      title: const Text('Мера расстояния'),
                      trailing: Text(cfg.distanceUnit, style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                      onTap: () => cfg.update(() {
                        cfg.distanceUnit = cfg.distanceUnit == 'Автоматически'
                            ? 'Километры'
                            : (cfg.distanceUnit == 'Километры' ? 'Мили' : 'Автоматически');
                      }),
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

  Widget _appIconItem(VolnaTheme theme, ChatAppearanceManager cfg, int idx, String title, Color color, IconData icon) {
    final bool selected = cfg.appIconIndex == idx;
    return GestureDetector(
      onTap: () => cfg.update(() => cfg.appIconIndex = idx),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? theme.primary : Colors.transparent, width: 2.5),
            ),
            child: Icon(icon, color: Colors.white, size: 28),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            style: TextStyle(fontSize: 12, fontWeight: selected ? FontWeight.bold : FontWeight.normal, color: selected ? theme.primary : null),
          ),
        ],
      ),
    );
  }
}
