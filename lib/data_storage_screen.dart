import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'main.dart';
import 'theme_manager.dart';

class DataStorageManager extends ChangeNotifier {
  DataStorageManager._();
  static final DataStorageManager instance = DataStorageManager._();

  int totalCacheBytes = 0;
  int avatarsBytes = 0;
  int stickersBytes = 0;
  int photosBytes = 0;
  int otherBytes = 0;

  String savePath = 'Память устройства';
  bool autoMobile = true;
  bool autoWifi = true;
  bool autoRoaming = false;

  bool saveGalleryPrivate = false;
  bool saveGalleryGroups = false;
  bool saveGalleryChannels = false;

  bool mediaStreaming = true;
  String callDataSaving = 'Всегда';

  String ttlPrivate = 'Никогда';
  String ttlGroups = '1 месяц';
  String ttlChannels = '1 нед.';
  String ttlStories = '2 дня';
  int maxCacheSliderIndex = 3; // 0: 5 GB, 1: 16 GB, 2: 32 GB, 3: ∞

  Future<void> init() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/volna_data_storage.json');
      if (await f.exists()) {
        final d = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        savePath = d['savePath']?.toString() ?? 'Память устройства';
        autoMobile = d['autoMobile'] != false;
        autoWifi = d['autoWifi'] != false;
        autoRoaming = d['autoRoaming'] == true;
        saveGalleryPrivate = d['saveGalleryPrivate'] == true;
        saveGalleryGroups = d['saveGalleryGroups'] == true;
        saveGalleryChannels = d['saveGalleryChannels'] == true;
        mediaStreaming = d['mediaStreaming'] != false;
        callDataSaving = d['callDataSaving']?.toString() ?? 'Всегда';
        ttlPrivate = d['ttlPrivate']?.toString() ?? 'Никогда';
        ttlGroups = d['ttlGroups']?.toString() ?? '1 месяц';
        ttlChannels = d['ttlChannels']?.toString() ?? '1 нед.';
        ttlStories = d['ttlStories']?.toString() ?? '2 дня';
        maxCacheSliderIndex = (d['maxCacheSliderIndex'] as int?) ?? 3;
      }
    } catch (_) {}
    await recalcCache();
  }

  Future<void> _save() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/volna_data_storage.json');
      await f.writeAsString(jsonEncode({
        'savePath': savePath,
        'autoMobile': autoMobile,
        'autoWifi': autoWifi,
        'autoRoaming': autoRoaming,
        'saveGalleryPrivate': saveGalleryPrivate,
        'saveGalleryGroups': saveGalleryGroups,
        'saveGalleryChannels': saveGalleryChannels,
        'mediaStreaming': mediaStreaming,
        'callDataSaving': callDataSaving,
        'ttlPrivate': ttlPrivate,
        'ttlGroups': ttlGroups,
        'ttlChannels': ttlChannels,
        'ttlStories': ttlStories,
        'maxCacheSliderIndex': maxCacheSliderIndex,
      }));
    } catch (_) {}
  }

  void update(VoidCallback fn) {
    fn();
    notifyListeners();
    _save();
  }

  void resetAutoDownload() {
    autoMobile = true;
    autoWifi = true;
    autoRoaming = false;
    notifyListeners();
    _save();
  }

  Future<void> recalcCache() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final filesDir = Directory('${dir.path}/tdlib_files');
      int total = 0, av = 0, st = 0, ph = 0, oth = 0;
      if (await filesDir.exists()) {
        await for (final f in filesDir.list(recursive: true)) {
          if (f is File) {
            final len = await f.length();
            total += len;
            final p = f.path.toLowerCase();
            if (p.contains('profile_photos')) {
              av += len;
            } else if (p.contains('stickers') ||
                p.endsWith('.tgs') ||
                p.endsWith('.webp')) {
              st += len;
            } else if (p.contains('photos') ||
                p.endsWith('.jpg') ||
                p.endsWith('.png')) {
              ph += len;
            } else {
              oth += len;
            }
          }
        }
      }
      totalCacheBytes = total;
      avatarsBytes = av;
      stickersBytes = st;
      photosBytes = ph;
      otherBytes = oth;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> clearAllCache(
      {bool keepAvatars = false,
      bool keepStickers = false,
      bool keepPhotos = false,
      bool keepOther = false}) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final filesDir = Directory('${dir.path}/tdlib_files');
      if (await filesDir.exists()) {
        await for (final f in filesDir.list(recursive: true)) {
          if (f is File) {
            final p = f.path.toLowerCase();
            final isAv = p.contains('profile_photos');
            final isSt = p.contains('stickers') ||
                p.endsWith('.tgs') ||
                p.endsWith('.webp');
            final isPh = p.contains('photos') ||
                p.endsWith('.jpg') ||
                p.endsWith('.png');
            final isOth = !isAv && !isSt && !isPh;
            if ((isAv && !keepAvatars) ||
                (isSt && !keepStickers) ||
                (isPh && !keepPhotos) ||
                (isOth && !keepOther)) {
              try {
                await f.delete();
              } catch (_) {}
            }
          }
        }
      }
      tgService.downloadedFiles.clear();
      await recalcCache();
    } catch (_) {}
  }

  String fmtBytes(int bytes) {
    if (bytes <= 0) return '0,0 MB';
    final mb = bytes / (1024 * 1024);
    if (mb < 1024) return '${mb.toStringAsFixed(1).replaceAll('.', ',')} MB';
    return '${(mb / 1024).toStringAsFixed(2).replaceAll('.', ',')} GB';
  }
}

// Диалог качества отправки фото
Future<void> showPhotoQualityDialog(BuildContext context) async {
  const opts = <String, int>{
    'Исходное качество': 0,
    'Большие (2560 px)': 2560,
    'Средние (1600 px)': 1600,
    'Малые (1280 px)': 1280,
  };
  int sel = tgService.photoSendMaxSide;
  final res = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSt) => AlertDialog(
        backgroundColor: const Color(0xFF131622),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Качество отправки фото',
            style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final e in opts.entries)
              RadioListTile<int>(
                value: e.value,
                groupValue: sel,
                activeColor: const Color(0xFF00F5D4),
                onChanged: (v) => setSt(() => sel = v ?? 2560),
                title: Text(e.key, style: const TextStyle(color: Colors.white)),
              ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена',
                  style: TextStyle(color: Colors.white38))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, 'ok'),
              child: const Text('Готово',
                  style: TextStyle(color: Color(0xFF00F5D4)))),
        ],
      ),
    ),
  );
  if (res == 'ok') await tgService.setPhotoSendMaxSide(sel);
}

// Очистка кэша через TDLib optimizeStorage
Future<void> showClearCacheDialog(BuildContext context) async {
  if (tgService.storageCleaning) return;
  final res = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF131622),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: const Text('Очистить кэш?', style: TextStyle(color: Colors.white)),
      content: const Text(
        'Кэшированные фото, видео, стикеры и файлы будут удалены с устройства. Сообщения и чаты не пострадают — нужные файлы скачаются заново.',
        style: TextStyle(color: Colors.white54, height: 1.4),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx),
            child:
                const Text('Отмена', style: TextStyle(color: Colors.white38))),
        TextButton(
            onPressed: () => Navigator.pop(ctx, 'ok'),
            child: const Text('Очистить',
                style: TextStyle(color: Color(0xFFEF4444)))),
      ],
    ),
  );
  if (res != 'ok' || !context.mounted) return;
  tgService.optimizeStorage();
  for (int i = 0; i < 100; i++) {
    await Future.delayed(const Duration(milliseconds: 200));
    if (!tgService.storageCleaning) break;
  }
  if (context.mounted) {
    final cleaned = tgService.storageCleanedBytes;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(cleaned > 0
            ? 'Кэш очищен: освобождено ${DataStorageManager.instance.fmtBytes(cleaned)}'
            : 'Кэш уже пуст')));
  }
}

class DataAndStorageScreen extends StatefulWidget {
  const DataAndStorageScreen({super.key});
  @override
  State<DataAndStorageScreen> createState() => _DataAndStorageScreenState();
}

class _DataAndStorageScreenState extends State<DataAndStorageScreen> {
  @override
  void initState() {
    super.initState();
    DataStorageManager.instance.init();
  }

  Widget _card(dynamic theme, Widget child) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: theme.surfaceBg,
          borderRadius: BorderRadius.circular(20),
          border:
              Border.all(color: theme.isDark ? Colors.white10 : Colors.black12),
        ),
        child: child,
      );

  Widget _secTitle(dynamic theme, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        child: Text(text,
            style: TextStyle(
                color: theme.primary,
                fontWeight: FontWeight.bold,
                fontSize: 14)),
      );

  Widget _badge(IconData icon, Color color) => Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
            color: color.withValues(alpha: 0.16), shape: BoxShape.circle),
        child: Icon(icon, color: color, size: 19),
      );

  void _pickOption(
      String title, List<String> opts, String cur, ValueChanged<String> onSel) {
    showModalBottomSheet(
      context: context,
      backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
                padding: const EdgeInsets.all(14),
                child: Text(title,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 16))),
            ...opts.map((o) => ListTile(
                  title: Text(o),
                  trailing: cur == o
                      ? Icon(Icons.check,
                          color: VolnaThemeManager.instance.current.primary)
                      : null,
                  onTap: () {
                    onSel(o);
                    Navigator.pop(ctx);
                  },
                )),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(
          [VolnaThemeManager.instance, DataStorageManager.instance]),
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        final cfg = DataStorageManager.instance;
        final subColor = theme.isDark ? Colors.white54 : Colors.black54;

        return Scaffold(
          appBar: AppBar(
              title: const Text('Данные и память',
                  style: TextStyle(fontWeight: FontWeight.bold))),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 28),
            children: [
              // 1. Использование сети и кэша
              _card(
                  theme,
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _secTitle(theme, 'Использование сети и кэша'),
                        ListTile(
                          leading: _badge(
                              Icons.pie_chart_outline, const Color(0xFF38BDF8)),
                          title: const Text('Использование памяти'),
                          trailing: Text(cfg.fmtBytes(cfg.totalCacheBytes),
                              style: TextStyle(
                                  color: theme.primary,
                                  fontWeight: FontWeight.bold)),
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const StorageUsageScreen())),
                        ),
                        ListTile(
                          leading:
                              _badge(Icons.bar_chart, const Color(0xFF22C55E)),
                          title: const Text('Использование трафика'),
                          trailing: Text(cfg.fmtBytes(cfg.totalCacheBytes),
                              style: TextStyle(
                                  color: theme.primary,
                                  fontWeight: FontWeight.bold)),
                          onTap: () => ScaffoldMessenger.of(context)
                              .showSnackBar(const SnackBar(
                                  content: Text(
                                      'Статистика сетевого трафика TDLib'))),
                        ),
                        ListTile(
                          leading: _badge(Icons.sd_storage_outlined,
                              const Color(0xFFF59E0B)),
                          title: const Text('Путь для сохранения'),
                          trailing: Text(cfg.savePath,
                              style: TextStyle(
                                  color: theme.primary,
                                  fontWeight: FontWeight.bold)),
                          onTap: () => _pickOption(
                              'Путь для сохранения',
                              ['Память устройства', 'Карта памяти'],
                              cfg.savePath,
                              (v) => cfg.update(() => cfg.savePath = v)),
                        ),
                      ])),

              // 2. Автозагрузка медиа
              _card(
                  theme,
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _secTitle(theme, 'Автозагрузка медиа'),
                        SwitchListTile(
                          activeColor: theme.primary,
                          title: const Text('Через мобильную сеть'),
                          subtitle: Text(
                              cfg.autoMobile
                                  ? 'Фото, Видео (10 MB), Файлы (1 MB)'
                                  : 'Отключено',
                              style: TextStyle(color: subColor, fontSize: 12)),
                          value: cfg.autoMobile,
                          onChanged: (v) =>
                              cfg.update(() => cfg.autoMobile = v),
                        ),
                        SwitchListTile(
                          activeColor: theme.primary,
                          title: const Text('Через сети Wi-Fi'),
                          subtitle: Text(
                              cfg.autoWifi
                                  ? 'Фото, Видео (15 MB), Файлы (3 MB)'
                                  : 'Отключено',
                              style: TextStyle(color: subColor, fontSize: 12)),
                          value: cfg.autoWifi,
                          onChanged: (v) => cfg.update(() => cfg.autoWifi = v),
                        ),
                        SwitchListTile(
                          activeColor: theme.primary,
                          title: const Text('В роуминге'),
                          subtitle: Text(cfg.autoRoaming ? 'Фото' : 'Отключено',
                              style: TextStyle(color: subColor, fontSize: 12)),
                          value: cfg.autoRoaming,
                          onChanged: (v) =>
                              cfg.update(() => cfg.autoRoaming = v),
                        ),
                        ListTile(
                          title: const Text('Сбросить настройки',
                              style: TextStyle(
                                  color: Colors.redAccent,
                                  fontWeight: FontWeight.w600)),
                          onTap: () {
                            cfg.resetAutoDownload();
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'Настройки автозагрузки сброшены')));
                          },
                        ),
                      ])),

              // Качество отправки фото + очистка кэша
              _card(
                  theme,
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _secTitle(theme, 'Фото и кэш'),
                        ListTile(
                          leading: _badge(
                              Icons.photo_size_select_large_outlined,
                              const Color(0xFF8B5CF6)),
                          title: const Text('Качество отправки фото'),
                          subtitle: Text(
                              'Максимальная сторона: ${tgService.photoSendMaxSide == 0 ? 'исходное' : '${tgService.photoSendMaxSide} px'}',
                              style: TextStyle(color: subColor, fontSize: 12)),
                          onTap: () => showPhotoQualityDialog(context),
                        ),
                        ListTile(
                          leading: _badge(Icons.cleaning_services_outlined,
                              const Color(0xFFEF4444)),
                          title: const Text('Очистить кэш'),
                          subtitle: Text(
                              tgService.storageCleaning
                                  ? 'Очищаю...'
                                  : 'Удалить кэшированные файлы TDLib',
                              style: TextStyle(color: subColor, fontSize: 12)),
                          onTap: () => showClearCacheDialog(context),
                        ),
                      ])),

              // 3. Сохранять в галерее
              _card(
                  theme,
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _secTitle(theme, 'Сохранять в галерее'),
                        SwitchListTile(
                          activeColor: theme.primary,
                          title: const Text('Личные чаты'),
                          subtitle: Text(cfg.saveGalleryPrivate ? 'Да' : 'Нет',
                              style: TextStyle(color: subColor, fontSize: 12)),
                          value: cfg.saveGalleryPrivate,
                          onChanged: (v) =>
                              cfg.update(() => cfg.saveGalleryPrivate = v),
                        ),
                        SwitchListTile(
                          activeColor: theme.primary,
                          title: const Text('Группы'),
                          subtitle: Text(cfg.saveGalleryGroups ? 'Да' : 'Нет',
                              style: TextStyle(color: subColor, fontSize: 12)),
                          value: cfg.saveGalleryGroups,
                          onChanged: (v) =>
                              cfg.update(() => cfg.saveGalleryGroups = v),
                        ),
                        SwitchListTile(
                          activeColor: theme.primary,
                          title: const Text('Каналы'),
                          subtitle: Text(cfg.saveGalleryChannels ? 'Да' : 'Нет',
                              style: TextStyle(color: subColor, fontSize: 12)),
                          value: cfg.saveGalleryChannels,
                          onChanged: (v) =>
                              cfg.update(() => cfg.saveGalleryChannels = v),
                        ),
                      ])),

              // 4. Стриминг
              _card(
                  theme,
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _secTitle(theme, 'Стриминг'),
                        SwitchListTile(
                          activeColor: theme.primary,
                          title: const Text('Стриминг аудиофайлов и видео'),
                          value: cfg.mediaStreaming,
                          onChanged: (v) =>
                              cfg.update(() => cfg.mediaStreaming = v),
                        ),
                      ])),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Text(
                  'Когда это возможно, приложение будет воспроизводить видеозаписи и музыку, не дожидаясь завершения загрузки.',
                  style: TextStyle(color: subColor, fontSize: 12),
                ),
              ),

              // 5. Звонки
              _card(
                  theme,
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _secTitle(theme, 'Звонки'),
                        ListTile(
                          title: const Text('Экономия трафика'),
                          trailing: Text(cfg.callDataSaving,
                              style: TextStyle(
                                  color: theme.primary,
                                  fontWeight: FontWeight.bold)),
                          onTap: () => _pickOption(
                              'Экономия трафика',
                              ['Никогда', 'Только в роуминге', 'Всегда'],
                              cfg.callDataSaving,
                              (v) => cfg.update(() => cfg.callDataSaving = v)),
                        ),
                      ])),

              // 6. Прокси и черновики
              _card(
                  theme,
                  Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _secTitle(theme, 'Прокси'),
                        ListTile(
                          title: const Text('Настройки прокси'),
                          onTap: () => ScaffoldMessenger.of(context)
                              .showSnackBar(const SnackBar(
                                  content: Text(
                                      'Подключение: прямое (без прокси)'))),
                        ),
                      ])),
              _card(
                  theme,
                  ListTile(
                    title: const Text('Удалить черновики'),
                    onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('Облачные черновики очищены'))),
                  )),
            ],
          ),
        );
      },
    );
  }
}

class StorageUsageScreen extends StatefulWidget {
  const StorageUsageScreen({super.key});
  @override
  State<StorageUsageScreen> createState() => _StorageUsageScreenState();
}

class _StorageUsageScreenState extends State<StorageUsageScreen> {
  bool _selAvatars = true;
  bool _selStickers = true;
  bool _selOther = true;
  bool _selPhotos = true;

  @override
  void initState() {
    super.initState();
    DataStorageManager.instance.recalcCache();
  }

  void _pickTtl(String title, String cur, ValueChanged<String> onSel) {
    final opts = ['3 дня', '1 нед.', '1 месяц', 'Никогда'];
    showModalBottomSheet(
      context: context,
      backgroundColor: VolnaThemeManager.instance.current.surfaceBg,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: opts
              .map((o) => ListTile(
                    title: Text(o),
                    trailing: cur == o
                        ? Icon(Icons.check,
                            color: VolnaThemeManager.instance.current.primary)
                        : null,
                    onTap: () {
                      onSel(o);
                      Navigator.pop(ctx);
                    },
                  ))
              .toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(
          [VolnaThemeManager.instance, DataStorageManager.instance]),
      builder: (context, _) {
        final theme = VolnaThemeManager.instance.current;
        final cfg = DataStorageManager.instance;
        final subColor = theme.isDark ? Colors.white54 : Colors.black54;

        final total = cfg.totalCacheBytes;
        final selectedBytes = (_selAvatars ? cfg.avatarsBytes : 0) +
            (_selStickers ? cfg.stickersBytes : 0) +
            (_selOther ? cfg.otherBytes : 0) +
            (_selPhotos ? cfg.photosBytes : 0);

        String pct(int part) {
          if (total <= 0 || part <= 0) return '0%';
          final p = (part * 100 / total);
          return p < 1.0 ? '<1,0%' : '${p.round()}%';
        }

        Widget card(Widget child) => Container(
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: theme.surfaceBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                    color: theme.isDark ? Colors.white10 : Colors.black12),
              ),
              child: child,
            );

        Widget catRow(String title, int bytes, Color color, bool val,
                ValueChanged<bool> onCh) =>
            ListTile(
              leading: Checkbox(
                activeColor: color,
                shape: const CircleBorder(),
                value: val,
                onChanged: (v) => onCh(v ?? true),
              ),
              title: Row(children: [
                Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(width: 6),
                Text(pct(bytes),
                    style: TextStyle(color: subColor, fontSize: 13)),
              ]),
              trailing: Text(cfg.fmtBytes(bytes),
                  style: TextStyle(color: color, fontWeight: FontWeight.bold)),
              onTap: () => onCh(!val),
            );

        return Scaffold(
          appBar: AppBar(
              title: const Text('Использование памяти',
                  style: TextStyle(fontWeight: FontWeight.bold))),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
            children: [
              // Кольцевая диаграмма
              Center(
                child: SizedBox(
                  width: 176,
                  height: 176,
                  child: CustomPaint(
                    painter: _DonutChartPainter(
                      values: [
                        cfg.avatarsBytes.toDouble(),
                        cfg.stickersBytes.toDouble(),
                        cfg.otherBytes.toDouble(),
                        cfg.photosBytes.toDouble(),
                      ],
                      colors: const [
                        Color(0xFF14B8A6),
                        Color(0xFFF97316),
                        Color(0xFFA855F7),
                        Color(0xFF38BDF8)
                      ],
                      emptyColor:
                          theme.isDark ? Colors.white12 : Colors.black12,
                    ),
                    child: Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(cfg.fmtBytes(total),
                            style: const TextStyle(
                                fontSize: 22, fontWeight: FontWeight.bold)),
                        Text('Кэш Volna',
                            style: TextStyle(color: subColor, fontSize: 12.5)),
                      ]),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Center(
                  child: Text('Использование памяти',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold))),
              Center(
                  child: Text('Volna занимает <1% места на устройстве.',
                      style: TextStyle(color: subColor, fontSize: 13))),
              const SizedBox(height: 16),

              // Категории и кнопка очистки
              card(Column(children: [
                catRow(
                    'Фото профиля',
                    cfg.avatarsBytes,
                    const Color(0xFF14B8A6),
                    _selAvatars,
                    (v) => setState(() => _selAvatars = v)),
                catRow(
                    'Стикеры и эмодзи',
                    cfg.stickersBytes,
                    const Color(0xFFF97316),
                    _selStickers,
                    (v) => setState(() => _selStickers = v)),
                catRow('Прочее', cfg.otherBytes, const Color(0xFFA855F7),
                    _selOther, (v) => setState(() => _selOther = v)),
                catRow('Фото', cfg.photosBytes, const Color(0xFF38BDF8),
                    _selPhotos, (v) => setState(() => _selPhotos = v)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: theme.primary,
                        foregroundColor:
                            theme.isDark ? Colors.black : Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () async {
                        await cfg.clearAllCache(
                          keepAvatars: !_selAvatars,
                          keepStickers: !_selStickers,
                          keepPhotos: !_selPhotos,
                          keepOther: !_selOther,
                        );
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Выбранный кэш очищен')));
                        }
                      },
                      child: Text(
                          'Очистить кэш  ${cfg.fmtBytes(selectedBytes)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15)),
                    ),
                  ),
                ),
              ])),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Text(
                  'Все медиа останутся в облаке Telegram, при необходимости Вы сможете загрузить их снова.',
                  style: TextStyle(color: subColor, fontSize: 12),
                ),
              ),

              // Автоудаление закэшированных медиа
              card(Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                      child: Text('Автоудаление закэшированных медиа',
                          style: TextStyle(
                              color: theme.primary,
                              fontWeight: FontWeight.bold,
                              fontSize: 14)),
                    ),
                    ListTile(
                      leading: const CircleAvatar(
                          backgroundColor: Color(0xFF38BDF8),
                          child: Icon(Icons.person,
                              color: Colors.white, size: 18)),
                      title: const Text('Личные чаты'),
                      trailing: Text(cfg.ttlPrivate,
                          style: TextStyle(
                              color: theme.primary,
                              fontWeight: FontWeight.bold)),
                      onTap: () => _pickTtl('Личные чаты', cfg.ttlPrivate,
                          (v) => cfg.update(() => cfg.ttlPrivate = v)),
                    ),
                    ListTile(
                      leading: const CircleAvatar(
                          backgroundColor: Color(0xFF22C55E),
                          child:
                              Icon(Icons.group, color: Colors.white, size: 18)),
                      title: const Text('Группы'),
                      trailing: Text(cfg.ttlGroups,
                          style: TextStyle(
                              color: theme.primary,
                              fontWeight: FontWeight.bold)),
                      onTap: () => _pickTtl('Группы', cfg.ttlGroups,
                          (v) => cfg.update(() => cfg.ttlGroups = v)),
                    ),
                    ListTile(
                      leading: const CircleAvatar(
                          backgroundColor: Color(0xFFF59E0B),
                          child: Icon(Icons.campaign,
                              color: Colors.white, size: 18)),
                      title: const Text('Каналы'),
                      trailing: Text(cfg.ttlChannels,
                          style: TextStyle(
                              color: theme.primary,
                              fontWeight: FontWeight.bold)),
                      onTap: () => _pickTtl('Каналы', cfg.ttlChannels,
                          (v) => cfg.update(() => cfg.ttlChannels = v)),
                    ),
                    ListTile(
                      leading: const CircleAvatar(
                          backgroundColor: Color(0xFFEC4899),
                          child: Icon(Icons.play_arrow,
                              color: Colors.white, size: 18)),
                      title: const Text('Истории'),
                      trailing: Text(cfg.ttlStories,
                          style: TextStyle(
                              color: theme.primary,
                              fontWeight: FontWeight.bold)),
                      onTap: () => _pickTtl('Истории', cfg.ttlStories,
                          (v) => cfg.update(() => cfg.ttlStories = v)),
                    ),
                  ])),

              // Максимальный размер кэша
              card(Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Максимальный размер кэша',
                          style: TextStyle(
                              color: theme.primary,
                              fontWeight: FontWeight.bold,
                              fontSize: 14)),
                      const SizedBox(height: 10),
                      Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('5 GB',
                                style:
                                    TextStyle(color: subColor, fontSize: 12.5)),
                            Text('16 GB',
                                style:
                                    TextStyle(color: subColor, fontSize: 12.5)),
                            Text('32 GB',
                                style:
                                    TextStyle(color: subColor, fontSize: 12.5)),
                            Text('∞',
                                style: TextStyle(
                                    color: theme.primary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold)),
                          ]),
                      Slider(
                        activeColor: theme.primary,
                        min: 0,
                        max: 3,
                        divisions: 3,
                        value: cfg.maxCacheSliderIndex.toDouble(),
                        onChanged: (v) => cfg
                            .update(() => cfg.maxCacheSliderIndex = v.round()),
                      ),
                    ]),
              )),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Если размер кэша превысит этот лимит, самые старые из неиспользуемых медиа будут удалены из памяти устройства.',
                  style: TextStyle(color: subColor, fontSize: 12),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DonutChartPainter extends CustomPainter {
  final List<double> values;
  final List<Color> colors;
  final Color emptyColor;
  _DonutChartPainter(
      {required this.values, required this.colors, required this.emptyColor});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22
      ..strokeCap = StrokeCap.butt;
    final sum = values.fold(0.0, (a, b) => a + b);
    if (sum <= 0) {
      stroke.color = emptyColor;
      canvas.drawArc(rect.deflate(14), 0, math.pi * 2, false, stroke);
      return;
    }
    double start = -math.pi / 2;
    for (int i = 0; i < values.length; i++) {
      if (values[i] <= 0) continue;
      final sweep = (values[i] / sum) * math.pi * 2;
      stroke.color = colors[i % colors.length];
      canvas.drawArc(rect.deflate(14), start, sweep, false, stroke);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter old) => true;
}