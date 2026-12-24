import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'theme_manager.dart';
import 'main.dart';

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
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/volna_chat_appearance.json');
      if (await f.exists()) {
        final d = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        messageFontSize = (d['messageFontSize'] as num?)?.toDouble() ?? 15.0;
        bubbleRadius = (d['bubbleRadius'] as num?)?.toDouble() ?? 18.0;
        wallpaperIndex = (d['wallpaperIndex'] as int?) ?? 0;
        threeLineChatList = d['threeLineChatList'] == true;
        swipeAction = d['swipeAction']?.toString() ?? 'Сменить папку';
        inAppBrowser = d['inAppBrowser'] != false;
        sendByEnter = d['sendByEnter'] == true;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/volna_chat_appearance.json');
      await f.writeAsString(jsonEncode({
        'messageFontSize': messageFontSize,
        'bubbleRadius': bubbleRadius,
        'wallpaperIndex': wallpaperIndex,
        'threeLineChatList': threeLineChatList,
        'swipeAction': swipeAction,
        'inAppBrowser': inAppBrowser,
        'sendByEnter': sendByEnter,
      }));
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
  static const _colors = [Color(0xFF0EA5E9), Color(0xFFEF4444), Color(0xFF10B981), Color(0xFFF59E0B), Color(0xFFA855F7), Color(0xFFEC4899)];
  static const _swipes = ['Сменить папку', 'Закрепить', 'Прочитать', 'Архивировать', 'Удалить'];

  Widget _card(dynamic theme, Widget child) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(color: theme.surfaceBg, borderRadius: BorderRadius.circular(20), border: Border.all(color: theme.isDark ? Colors.white10 : Colors.black12)),
        child: child,
      );

  Widget _sw(dynamic theme, String title, String? sub, bool val, ValueChanged<bool> onChanged) => SwitchListTile(
        activeColor: theme.primary,
        title: Text(title),
        subtitle: sub != null ? Text(sub, style: TextStyle(color: theme.isDark ? Colors.white54 : Colors.black54, fontSize: 12)) : null,
        value: val,
        onChanged: onChanged,
      );

  void _pickNameColor() {
    final cfg = ChatAppearanceManager.instance;
    showModalBottomSheet(
      context: context,
      backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Wrap(
            spacing: 14,
            children: _colors.map((c) => GestureDetector(
              onTap: () { cfg.update(() => cfg.nameColor = c); Navigator.pop(ctx); },
              child: CircleAvatar(radius: 22, backgroundColor: c, child: cfg.nameColor == c ? const Icon(Icons.check, color: Colors.white) : null),
            )).toList(),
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
          [theme.primary.withValues(alpha: 0.18), theme.secondary.withValues(alpha: 0.18)],
        ];

        return Scaffold(
          appBar: AppBar(title: const Text('Настройки чатов', style: TextStyle(fontWeight: FontWeight.bold))),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
            children: [
              _card(theme, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text('Размер текста сообщений', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
                    Text('${cfg.messageFontSize.toInt()}', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold, fontSize: 15)),
                  ]),
                ),
                Slider(activeColor: theme.primary, min: 12, max: 22, divisions: 10, value: cfg.messageFontSize, onChanged: (v) => cfg.update(() => cfg.messageFontSize = v)),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), gradient: LinearGradient(colors: bgPreview[cfg.wallpaperIndex % bgPreview.length])),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
                        decoration: BoxDecoration(gradient: LinearGradient(colors: theme.peerBubbleGradient), borderRadius: BorderRadius.circular(cfg.bubbleRadius), border: Border.all(color: theme.secondary.withValues(alpha: 0.45))),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Vlad', style: TextStyle(color: cfg.nameColor, fontWeight: FontWeight.bold, fontSize: 12)),
                          Text('Знаешь, который час?  11:06', style: TextStyle(fontSize: cfg.messageFontSize)),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
                        decoration: BoxDecoration(gradient: LinearGradient(colors: theme.myBubbleGradient), borderRadius: BorderRadius.circular(cfg.bubbleRadius), border: Border.all(color: theme.primary.withValues(alpha: 0.55))),
                        child: Text('В Токио утро 😎  11:21 ✓✓', style: TextStyle(fontSize: cfg.messageFontSize)),
                      ),
                    ),
                  ]),
                ),
                ListTile(
                  leading: Icon(Icons.wallpaper_outlined, color: theme.primary),
                  title: Text('Изменить обои', style: TextStyle(color: theme.primary, fontWeight: FontWeight.w600)),
                  trailing: Text('${(cfg.wallpaperIndex % 4) + 1}/4', style: TextStyle(color: subColor)),
                  subtitle: cfg.wallpaperIndex % 4 == 3 ? const Text('Амбиент — живой градиент', style: TextStyle(fontSize: 11.5)) : null,
                  onTap: () => cfg.update(() => cfg.wallpaperIndex = (cfg.wallpaperIndex + 1) % 4),
                ),
                ListTile(
                  leading: Icon(Icons.color_lens_outlined, color: theme.primary),
                  title: Text('Изменить цвет имени', style: TextStyle(color: theme.primary, fontWeight: FontWeight.w600)),
                  trailing: CircleAvatar(radius: 13, backgroundColor: cfg.nameColor),
                  onTap: _pickNameColor,
                ),
              ])),
              _card(theme, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 8), child: Text('Цветовая тема', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold))),
                SizedBox(
                  height: 84,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    itemCount: VolnaThemeManager.presets.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final p = VolnaThemeManager.presets[i];
                      final sel = p.id == theme.id;
                      return GestureDetector(
                        onTap: () => tm.setTheme(p),
                        child: Container(
                          width: 78,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: p.scaffoldBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: sel ? theme.primary : Colors.white12, width: sel ? 2.5 : 1)),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
CircleAvatar(radius: 12, backgroundColor: p.primary),
const SizedBox(height: 6),
Text(p.name.split(' ').first, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: p.isDark ? Colors.white : Colors.black87)),
]),
),
);
},
),
),
ListTile(
leading: Icon(theme.isDark ? Icons.wb_sunny_outlined : Icons.nightlight_round, color: theme.primary),
title: Text(theme.isDark ? 'Переключить на дневную тему' : 'Переключить на ночную тему', style: TextStyle(color: theme.primary, fontWeight: FontWeight.w600)),
onTap: () => tm.setTheme(theme.isDark ? VolnaThemeManager.presets.last : VolnaThemeManager.presets.first),
),
SwitchListTile(
value: tm.autoDark,
activeColor: theme.primary,
title: Text('Авто-тёмная тема (19:00–08:00)', style: TextStyle(color: theme.primary, fontWeight: FontWeight.w600)),
subtitle: Text('Тема меняется сама: ночью тёмная, днём светлая', style: TextStyle(color: theme.isDark ? Colors.white38 : Colors.black38, fontSize: 11.5)),
onChanged: (v) => tm.setAutoDark(v),
),
SwitchListTile(
value: tm.useDynamic,
activeColor: theme.primary,
title: Text('Тема под обои системы (Android 12+)', style: TextStyle(color: theme.primary, fontWeight: FontWeight.w600)),
subtitle: Text('Интерфейс красится в цвета обоев телефона', style: TextStyle(color: theme.isDark ? Colors.white38 : Colors.black38, fontSize: 11.5)),
onChanged: (v) => tm.setUseDynamic(v),
),
])),
_card(theme, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
Padding(
padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
child: Text('Блокировка приложения', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
),
SwitchListTile(
value: AppLockStore.instance.enabled,
activeColor: theme.primary,
title: Text('Блокировать при запуске', style: TextStyle(color: theme.primary, fontWeight: FontWeight.w600)),
subtitle: Text('PIN-код и отпечаток пальца / распознавание лица', style: TextStyle(color: theme.isDark ? Colors.white38 : Colors.black38, fontSize: 11.5)),
onChanged: (v) async {
  if (!v) {
    AppLockStore.instance.enabled = false;
    await AppLockStore.instance.save();
    if (context.mounted) setState(() {});
    return;
  }
  final c1 = TextEditingController();
  final c2 = TextEditingController();
  final String? pin = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: theme.isDark ? const Color(0xFF131622) : Colors.white,
      title: Text('Задайте PIN-код', style: TextStyle(color: theme.isDark ? Colors.white : Colors.black87)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(controller: c1, obscureText: true, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'PIN-код')),
          TextField(controller: c2, obscureText: true, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'Повторите PIN-код')),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
        TextButton(
          onPressed: () {
            if (c1.text.trim().length < 4 || c1.text.trim() != c2.text.trim()) return;
            Navigator.pop(ctx, c1.text.trim());
          },
          child: const Text('Готово'),
        ),
      ],
    ),
  );
  if (pin != null) {
    AppLockStore.instance.setPin(pin);
    await AppLockStore.instance.save();
    if (context.mounted) setState(() {});
  }
},
),
])),
_card(theme, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
Padding(
padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
Text('Углы блоков с сообщениями', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
Text('${cfg.bubbleRadius.toInt()}', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
]),
),
Slider(activeColor: theme.primary, min: 4, max: 24, divisions: 20, value: cfg.bubbleRadius, onChanged: (v) => cfg.update(() => cfg.bubbleRadius = v)),
])),
_card(theme, Padding(
padding: const EdgeInsets.all(14),
child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
Text('Список чатов', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
const SizedBox(height: 10),
Row(children: [
Expanded(child: ChoiceChip(label: const Center(child: Text('Двухстрочный')), selected: !cfg.threeLineChatList, selectedColor: theme.primary, onSelected: (_) => cfg.update(() => cfg.threeLineChatList = false))),
const SizedBox(width: 10),
Expanded(child: ChoiceChip(label: const Center(child: Text('Трёхстрочный')), selected: cfg.threeLineChatList, selectedColor: theme.primary, onSelected: (_) => cfg.update(() => cfg.threeLineChatList = true))),
]),
]),
)),
_card(theme, Padding(
padding: const EdgeInsets.all(14),
child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
Text('Иконка приложения', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
const SizedBox(height: 10),
Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
_iconItem(theme, cfg, 0, 'Океан', const Color(0xFF00F5D4), Icons.waves),
_iconItem(theme, cfg, 1, 'Premium', const Color(0xFFA855F7), Icons.star),
_iconItem(theme, cfg, 2, 'Турбо', const Color(0xFF38BDF8), Icons.bolt),
_iconItem(theme, cfg, 3, 'Ночь', const Color(0xFF1E293B), Icons.nightlight_round),
]),
]),
)),
_card(theme, Padding(
padding: const EdgeInsets.all(14),
child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
Text('Смахивание влево в списке чатов', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
const SizedBox(height: 8),
Wrap(spacing: 8, children: _swipes.map((o) => ChoiceChip(label: Text(o), selected: cfg.swipeAction == o, selectedColor: theme.primary, onSelected: (_) => cfg.update(() => cfg.swipeAction = o))).toList()),
]),
)),
_card(theme, Column(children: [
_sw(theme, 'Смена темы ночью', cfg.autoNightTheme ? 'Включена' : 'Выключена', cfg.autoNightTheme, (v) => cfg.update(() => cfg.autoNightTheme = v)),
_sw(theme, 'Встроенный браузер', 'Открывать ссылки в приложении', cfg.inAppBrowser, (v) => cfg.update(() => cfg.inAppBrowser = v)),
_sw(theme, 'Анимации', 'Настройки для экономии заряда', cfg.animationsEnabled, (v) => cfg.update(() => cfg.animationsEnabled = v)),
ListTile(leading: const Icon(Icons.emoji_emotions_outlined), title: const Text('Стикеры и эмодзи'), subtitle: Text('Синхронизированы с Telegram', style: TextStyle(color: subColor, fontSize: 12))),
ListTile(leading: const Icon(Icons.mic_none), title: const Text('Расшифровка звука'), subtitle: Text('Диктовка и субтитры', style: TextStyle(color: subColor, fontSize: 12))),
])),
_card(theme, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 4), child: Text('Медиафайлы и звук', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold))),
_sw(theme, 'Листать медиафайлы по нажатию', 'Листать нажатием у края экрана', cfg.tapToBrowseMedia, (v) => cfg.update(() => cfg.tapToBrowseMedia = v)),
_sw(theme, 'Поднести и слушать', 'Переключаться на верхний динамик у уха', cfg.raiseToListen, (v) => cfg.update(() => cfg.raiseToListen = v)),
_sw(theme, 'Поднести и говорить', 'Записывать голосовое у уха', cfg.raiseToSpeak, (v) => cfg.update(() => cfg.raiseToSpeak = v)),
_sw(theme, 'Пауза музыки при записи', 'Останавливать музыку при записи видеосообщения', cfg.pauseMusicOnRecord, (v) => cfg.update(() => cfg.pauseMusicOnRecord = v)),
_sw(theme, 'Пауза музыки при запуске медиа', null, cfg.pauseMusicOnMedia, (v) => cfg.update(() => cfg.pauseMusicOnMedia = v)),
ListTile(title: const Text('Микрофон'), trailing: Text('Встроенный', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold))),
])),
_card(theme, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 4), child: Text('Прочие настройки', style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold))),
_sw(theme, 'Direct Share', 'Показывать недавние чаты в меню', cfg.directShare, (v) => cfg.update(() => cfg.directShare = v)),
_sw(theme, 'Показывать материалы 18+', 'Не скрывать медиа 18+', cfg.showSensitiveContent, (v) => cfg.update(() => cfg.showSensitiveContent = v)),
_sw(theme, 'Отправка по Enter', null, cfg.sendByEnter, (v) => cfg.update(() => cfg.sendByEnter = v)),
ListTile(
title: const Text('Мера расстояния'),
trailing: Text(cfg.distanceUnit, style: TextStyle(color: theme.primary, fontWeight: FontWeight.bold)),
onTap: () => cfg.update(() => cfg.distanceUnit = cfg.distanceUnit == 'Автоматически' ? 'Километры' : 'Автоматически'),
),
])),
],
),
);
},
);
}

Widget _iconItem(dynamic theme, ChatAppearanceManager cfg, int idx, String title, Color color, IconData icon) {
final sel = cfg.appIconIndex == idx;
return GestureDetector(
onTap: () => cfg.update(() => cfg.appIconIndex = idx),
child: Column(children: [
Container(width: 48, height: 48, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14), border: Border.all(color: sel ? theme.primary : Colors.transparent, width: 2.5)), child: Icon(icon, color: Colors.white)),
const SizedBox(height: 4),
Text(title, style: TextStyle(fontSize: 11.5, color: sel ? theme.primary : null)),
]),
);
}
}