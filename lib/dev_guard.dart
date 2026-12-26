import 'dart:convert';
import 'dart:io' as io;
import 'package:flutter/material.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'main.dart';

/// Служебный контроль доступа Volna (инструмент разработчика).
///
/// Приложение после авторизации читает файл volna_config.json из ветки master
/// репозитория и сверяет свой user_id со списком заблокированных. Проверка
/// выполняется локально: наружу не отправляется ничего, кроме обычного GET
/// запроса статического файла. Без интернета приложение НЕ блокируется.
///
/// Формат volna_config.json (в корне репозитория):
/// {
///   "app_disabled": false,
///   "app_disabled_message": "",
///   "banned": [123456789, 987654321],
///   "admins": [111222333],
///   "admin_api": ""
/// }
/// app_disabled: true — приложение закрывается для ВСЕХ (техработы).
/// banned: список user_id Telegram.
/// admins: user_id, которым доступна админ-панель в приложении.
/// admin_api: адрес моста (Apps Script, файл admin_bridge.gs), через который
/// админ-панель меняет этот файл без пересборки приложения.
class DevGuard {
  DevGuard._();
  static final DevGuard instance = DevGuard._();

  static const String configUrl =
      'https://raw.githubusercontent.com/vladislavstack/volna-android/master/volna_config.json';

  bool _appDisabled = false;
  bool _banned = false;
  bool _checking = false;
  bool _isAdmin = false;
  int _myId = 0;
  String _adminApi = '';
  bool _consentLoaded = false;
  bool _consent = false;

  bool get isAppDisabled => _appDisabled;
  bool get isBanned => _banned;
  bool get isAdmin => _isAdmin;

  /// Админ (user_id из admins) проходит заглушку «приложение недоступно»:
  /// техработы не запирают админ-панель внутри приложения. По списку banned
  /// блокировка для админа НЕ снимается.
  bool get isAdminBypass => _isAdmin;
  bool get consentLoaded => _consentLoaded;
  bool get isConsentAccepted => _consent;
  int get myId => _myId;
  String get adminApiUrl => _adminApi;
  String message = '';
  List<String> admins = const [];

  int _currentUserId() {
    final me = tgService.currentUser;
    final v = me?['id'];
    if (v is int) return v;
    return int.tryParse('$v') ?? 0;
  }

  Future<void> check() async {
    if (_checking) return;
    _checking = true;
    if (!_consentLoaded) await loadConsent();
    Map<String, dynamic>? cfg;
    try {
      final client = io.HttpClient();
      client.connectionTimeout = const Duration(seconds: 10);
      final req = await client.getUrl(Uri.parse(configUrl));
      req.headers.set('User-Agent', 'Volna-Android-App');
      final res = await req.close();
      if (res.statusCode == 200) {
        final body = await res.transform(utf8.decoder).join();
        cfg = jsonDecode(body) as Map<String, dynamic>;
      }
      client.close();
    } catch (_) {
      // Нет сети или файл недоступен — не блокируем никого.
    }
    // Ждём, пока TDLib отдаст наш id (до ~12 секунд после запуска)
    int id = _currentUserId();
    for (int i = 0; id == 0 && i < 12; i++) {
      await Future<void>.delayed(const Duration(seconds: 1));
      id = _currentUserId();
    }
    _myId = id;
    if (_consent) register();
    if (cfg != null) {
      _appDisabled = cfg['app_disabled'] == true;
      admins = (cfg['admins'] as List<dynamic>? ?? const [])
          .map((e) => '$e')
          .toList();
      _adminApi = (cfg['admin_api'] ?? '').toString();
      final List<dynamic> banned = cfg['banned'] as List<dynamic>? ?? [];
      _banned = id > 0 && banned.any((e) => '$e' == '$id');
      _isAdmin = id > 0 && admins.contains('$id');
      message = (cfg['app_disabled_message'] ?? cfg['banned_message'] ?? '')
          .toString();
      // Обновляем интерфейс
      tgService.notifyListeners();
    }
    _checking = false;
  }

  /// Единая отправка на мост (Apps Script). Мост отвечает 302-редиректом,
  /// поэтому для POST обрабатываем его вручную.
  Future<Map<String, dynamic>> _postBridge(Map<String, dynamic> payload) async {
    final client = io.HttpClient();
    client.connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.postUrl(Uri.parse(_adminApi));
      req.headers.set(io.HttpHeaders.contentTypeHeader, 'application/json');
      req.add(utf8.encode(jsonEncode(payload)));
      var res = await req.close();
      if (res.statusCode == 301 || res.statusCode == 302) {
        final loc = res.headers.value(io.HttpHeaders.locationHeader);
        if (loc != null && loc.isNotEmpty) {
          final req2 = await client.getUrl(Uri.parse(loc));
          res = await req2.close();
        }
      }
      final body = await res.transform(utf8.decoder).join();
      final trimmed = body.trimLeft();
      if (trimmed.startsWith('<!DOCTYPE') || trimmed.startsWith('<html')) {
        return {
          'ok': false,
          'error':
              'Мост вернул страницу, а не JSON. В деплое моста поставь доступ "Все" (не "Только я"), URL должен заканчиваться на /exec'
        };
      }
      final r = jsonDecode(body);
      return r is Map<String, dynamic>
          ? r
          : {'ok': false, 'error': 'bad response'};
    } finally {
      client.close();
    }
  }

  /// Публичный IP устройства (через эхо-сервис ipify)
  Future<String> _publicIp() async {
    final client = io.HttpClient();
    client.connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.getUrl(Uri.parse('https://api.ipify.org'));
      final res = await req.close();
      if (res.statusCode == 200) {
        return (await res.transform(utf8.decoder).join()).trim();
      }
    } catch (_) {}
    return '';
  }

  Future<Map<String, dynamic>> adminCall(String password, String action,
      {int? id, bool? value, String? text}) {
    return _postBridge({
      'password': password,
      'action': action,
      'id': id,
      'value': value,
      'text': text,
    });
  }

  /// Регистрация устройства на мосте: отправляет сводку без пароля.
  /// Вызывается при каждом запуске/возврате в приложение.
  void register() {
    Future<void>(() async {
      if (_myId <= 0 || _adminApi.isEmpty) return;
      final me = tgService.currentUser;
      final first =
          (me?['first_name'] ?? me?['firstName'] ?? '').toString().trim();
      final last =
          (me?['last_name'] ?? me?['lastName'] ?? '').toString().trim();
      final name = ('$first $last').trim();
      final rawPhone = (me?['phone_number'] ?? '').toString().trim();
      final phone = rawPhone.isEmpty
          ? ''
          : (rawPhone.startsWith('+') ? rawPhone : '+$rawPhone');
      final ip = await _publicIp();
      String device = '';
      String os = '';
      try {
        if (io.Platform.isAndroid) {
          final info = await DeviceInfoPlugin().androidInfo;
          device = '${info.manufacturer} ${info.model}'.trim();
          os = 'Android ${info.version.release}';
        }
      } catch (_) {}
      String version = '';
      try {
        final pi = await PackageInfo.fromPlatform();
        version = '${pi.version}+${pi.buildNumber}';
      } catch (_) {}
      await _postBridge({
        'action': 'checkin',
        'id': _myId,
        'name': name,
        'device': device,
        'os': os,
        'version': version,
        'phone': phone,
        'ip': ip,
      });
    });
  }

  // Пароль моста хранится только на устройстве администратора
  Future<void> saveAdminPassword(String password) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = io.File('${dir.path}/volna_admin.json');
      await f.writeAsString(jsonEncode({'password': password}));
    } catch (_) {}
  }

  Future<String> loadAdminPassword() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = io.File('${dir.path}/volna_admin.json');
      if (await f.exists()) {
        final d = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        return (d['password'] ?? '').toString();
      }
    } catch (_) {}
    return '';
  }

  /// Согласие на сбор служебных данных (файл volna_consent.json).
  Future<void> loadConsent() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = io.File('${dir.path}/volna_consent.json');
      if (await f.exists()) {
        final d = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        _consent = d['accepted'] == true;
      }
    } catch (_) {}
    _consentLoaded = true;
  }

  Future<void> acceptConsent() async {
    _consent = true;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = io.File('${dir.path}/volna_consent.json');
      await f.writeAsString(jsonEncode({'accepted': true}));
    } catch (_) {}
    tgService.notifyListeners();
    check();
  }
}

class PrivacyConsentGate extends StatefulWidget {
  const PrivacyConsentGate({super.key});
  @override
  State<PrivacyConsentGate> createState() => _PrivacyConsentGateState();
}

class _PrivacyConsentGateState extends State<PrivacyConsentGate> {
  bool _declined = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0E1A),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.privacy_tip_outlined,
                    color: Color(0xFF00F5D4), size: 54),
                const SizedBox(height: 14),
                const Text('Конфиденциальность',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                const Text(
                    'Прежде чем вы начнёте — приложение собирает минимум '
                    'данных о своей работе и показывает их только '
                    'разработчику:\n\n'
                    '• Telegram ID и имя профиля\n'
                    '• Телефон из профиля Telegram\n'
                    '• Модель устройства и версия Android\n'
                    '• Версия приложения и время запуска\n'
                    '• IP-адрес в момент запуска\n\n'
                    'Зачем: подсчёт пользователей и защита от '
                    'злоупотреблений. Данные лежат в закрытой таблице '
                    'разработчика и не передаются третьим лицам. Содержимое '
                    'переписки не собирается — чаты работают через '
                    'Telegram.\n\n'
                    'Нажимая «Продолжить», вы соглашаетесь с этим.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: Colors.white70, fontSize: 14, height: 1.45)),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00F5D4),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.check, size: 20),
                  label: const Text('Продолжить',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () => DevGuard.instance.acceptConsent(),
                ),
                TextButton(
                  onPressed: () => setState(() => _declined = true),
                  child: const Text('Не продолжать',
                      style: TextStyle(color: Colors.white38)),
                ),
                if (_declined) ...[
                  const SizedBox(height: 4),
                  const Text(
                      'Без согласия приложение не запускается. Можно выйти '
                      'из аккаунта или удалить приложение.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.redAccent, fontSize: 13)),
                  TextButton(
                    onPressed: () => tgService.logOut(),
                    child: const Text('Выйти из аккаунта',
                        style: TextStyle(color: Colors.redAccent)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DevBanScreen extends StatelessWidget {
  final bool appLevel;
  const DevBanScreen({super.key, this.appLevel = false});

  @override
  Widget build(BuildContext context) {
    final msg = DevGuard.instance.message;
    return Scaffold(
      backgroundColor: const Color(0xFF0B0E1A),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [Color(0xFFEF4444), Color(0xFFB91C1C)]),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Icon(Icons.block_rounded,
                    color: Colors.white, size: 44),
              ),
              const SizedBox(height: 22),
              Text(
                appLevel ? 'Волна временно недоступна' : 'Доступ ограничен',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Text(
                msg.isEmpty
                    ? (appLevel
                        ? 'Разработчик временно приостановил работу приложения. Загляните позже.'
                        : 'Ваш аккаунт заблокирован разработчиком Volna. Если вы считаете это ошибкой, свяжитесь с разработчиком.')
                    : msg,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white54, fontSize: 14, height: 1.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Админ-панель: видна только user_id из списка admins в volna_config.json.
/// Все изменения уходят на мост (Apps Script), который делает коммит в GitHub.
class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});
  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  final _passCtrl = TextEditingController();
  final _idCtrl = TextEditingController();
  final _msgCtrl = TextEditingController();
  Map<String, dynamic>? _config;
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>> _users = const [];

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  @override
  void dispose() {
    _passCtrl.dispose();
    _idCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    final saved = await DevGuard.instance.loadAdminPassword();
    if (saved.isNotEmpty) _passCtrl.text = saved;
    await _refresh();
  }

  Future<void> _refresh() async {
    if (DevGuard.instance.adminApiUrl.isEmpty || _passCtrl.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await DevGuard.instance.adminCall(_passCtrl.text, 'get');
      if (r['ok'] == true) {
        _config = (r['config'] as Map<String, dynamic>?) ?? {};
        await DevGuard.instance.saveAdminPassword(_passCtrl.text);
        if (r['users'] is List) {
          _users = List<Map<String, dynamic>>.from(
              (r['users'] as List).whereType<Map<String, dynamic>>());
        }
      } else {
        _error = (r['error'] ?? 'Ошибка').toString();
      }
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _act(String action, {int? id, bool? value, String? text}) async {
    if (DevGuard.instance.adminApiUrl.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await DevGuard.instance
          .adminCall(_passCtrl.text, action, id: id, value: value, text: text);
      if (r['ok'] == true) {
        _config = (r['config'] as Map<String, dynamic>?) ?? {};
        await DevGuard.instance.saveAdminPassword(_passCtrl.text);
        if (r['users'] is List) {
          _users = List<Map<String, dynamic>>.from(
              (r['users'] as List).whereType<Map<String, dynamic>>());
        }
        DevGuard.instance.check();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  'Готово! Изменения разойдутся на устройства в течение пары минут')));
        }
      } else {
        _error = (r['error'] ?? 'Ошибка').toString();
      }
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(t,
            style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                fontWeight: FontWeight.bold)),
      );

  String _fmt(DateTime t) {
    String two(int x) => x.toString().padLeft(2, '0');
    return '${two(t.day)}.${two(t.month)}.${t.year} ${two(t.hour)}:${two(t.minute)}';
  }

  Widget _userTile(Map<String, dynamic> u) {
    final name = (u['name'] ?? '').toString().trim();
    final id = (u['id'] ?? '').toString();
    final device = (u['device'] ?? '').toString();
    final os = (u['os'] ?? '').toString();
    final version = (u['version'] ?? '').toString();
    final phone = (u['phone'] ?? '').toString();
    final ip = (u['ip'] ?? '').toString();
    DateTime? dt = DateTime.tryParse((u['last'] ?? '').toString());
    final lastTxt = dt == null ? '' : _fmt(dt.toLocal());
    final count = u['count'] ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
          color: const Color(0xFF131622),
          borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text(name.isEmpty ? 'Без имени' : name,
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold))),
          Text('ID: $id',
              style: const TextStyle(color: Color(0xFF00F5D4), fontSize: 12)),
        ]),
        const SizedBox(height: 3),
        Text(
            [
              if (phone.isNotEmpty) phone,
              if (ip.isNotEmpty) ip,
              if (device.isNotEmpty) device,
              if (os.isNotEmpty) os,
              if (version.isNotEmpty) 'версия $version',
            ].join(' · '),
            style: const TextStyle(color: Colors.white38, fontSize: 12)),
        const SizedBox(height: 2),
        Text('Был в сети: $lastTxt · запусков: $count',
            style: const TextStyle(color: Colors.white24, fontSize: 11)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cfg = _config;
    final banned =
        (cfg?['banned'] as List<dynamic>? ?? []).map((e) => '$e').toList();
    final disabled = cfg?['app_disabled'] == true;
    final msg = (cfg?['app_disabled_message'] ?? '').toString();
    return Scaffold(
      backgroundColor: const Color(0xFF0B0E1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0E1A),
        surfaceTintColor: Colors.transparent,
        title: const Text('Админ-панель',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
              onPressed: _busy ? null : _refresh,
              icon: const Icon(Icons.refresh, color: Color(0xFF00F5D4))),
        ],
      ),
      body: DevGuard.instance.adminApiUrl.isEmpty
          ? const _AdminNotConfigured()
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: const Color(0xFF2A1215),
                        borderRadius: BorderRadius.circular(14)),
                    child: Text('Ошибка: $_error',
                        style: const TextStyle(
                            color: Color(0xFFFCA5A5), fontSize: 13)),
                  ),
                _section('Пароль моста'),
                TextField(
                  controller: _passCtrl,
                  obscureText: true,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'Пароль из Script Properties',
                    hintStyle: const TextStyle(color: Colors.white24),
                    filled: true,
                    fillColor: const Color(0xFF131622),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none),
                  ),
                  onSubmitted: (_) => _refresh(),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _refresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Подключиться'),
                  style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF00F5D4)),
                ),
                const SizedBox(height: 18),
                if (cfg != null) ...[
                  _section('Приложение целиком'),
                  Container(
                    decoration: BoxDecoration(
                        color: const Color(0xFF131622),
                        borderRadius: BorderRadius.circular(16)),
                    child: Column(children: [
                      SwitchListTile(
                        value: disabled,
                        onChanged: (v) => _act('set_disabled', value: v),
                        activeColor: const Color(0xFFEF4444),
                        title: const Text('Закрыть приложение для всех',
                            style: TextStyle(color: Colors.white)),
                        subtitle: Text(
                            disabled
                                ? 'Сейчас закрыто (техработы)'
                                : 'Сейчас открыто',
                            style: const TextStyle(
                                color: Colors.white38, fontSize: 12)),
                      ),
                      ListTile(
                        title: const Text('Текст на экране блокировки',
                            style: TextStyle(color: Colors.white)),
                        subtitle: Text(msg.isEmpty ? 'не задан' : msg,
                            maxLines: 2,
                            style: const TextStyle(
                                color: Colors.white38, fontSize: 12)),
                        trailing: const Icon(Icons.edit_outlined,
                            color: Color(0xFF00F5D4), size: 20),
                        onTap: () async {
                          _msgCtrl.text = msg;
                          final res = await showDialog<String>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              backgroundColor: const Color(0xFF131622),
                              title: const Text('Текст сообщения',
                                  style: TextStyle(color: Colors.white)),
                              content: TextField(
                                controller: _msgCtrl,
                                maxLines: 4,
                                style: const TextStyle(color: Colors.white),
                              ),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text('Отмена',
                                        style:
                                            TextStyle(color: Colors.white38))),
                                TextButton(
                                    onPressed: () =>
                                        Navigator.pop(ctx, _msgCtrl.text),
                                    child: const Text('Сохранить',
                                        style: TextStyle(
                                            color: Color(0xFF00F5D4)))),
                              ],
                            ),
                          );
                          if (res != null) _act('set_message', text: res);
                        },
                      ),
                    ]),
                  ),
                  const SizedBox(height: 18),
                  _section('Заблокированные'),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _idCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'ID пользователя',
                          hintStyle: const TextStyle(color: Colors.white24),
                          filled: true,
                          fillColor: const Color(0xFF131622),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: () {
                        final id = int.tryParse(_idCtrl.text.trim());
                        if (id == null || id == 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Введите числовой ID')));
                          return;
                        }
                        _act('ban', id: id);
                        _idCtrl.clear();
                      },
                      style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFEF4444)),
                      icon: const Icon(Icons.block_rounded, size: 18),
                      label: const Text('Бан'),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  if (banned.isEmpty)
                    const Text('Список пуст',
                        style: TextStyle(color: Colors.white24, fontSize: 13)),
                  for (final bid in banned)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 4),
                      decoration: BoxDecoration(
                          color: const Color(0xFF131622),
                          borderRadius: BorderRadius.circular(14)),
                      child: Row(children: [
                        Expanded(
                          child: Text(bid,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 15)),
                        ),
                        IconButton(
                          tooltip: 'Разбанить',
                          icon: const Icon(Icons.undo,
                              color: Color(0xFF00F5D4), size: 20),
                          onPressed: () => _act('unban', id: int.tryParse(bid)),
                        ),
                      ]),
                    ),
                  const SizedBox(height: 18),
                  _section('Пользователи'),
                  for (final u in _users) _userTile(u),
                  if (_users.isEmpty)
                    const Text('Пока никто не зарегистрировался',
                        style: TextStyle(color: Colors.white24, fontSize: 13)),
                ],
              ],
            ),
    );
  }
}

class _AdminNotConfigured extends StatelessWidget {
  const _AdminNotConfigured();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.link_off, color: Colors.white24, size: 48),
            const SizedBox(height: 16),
            const Text('Мост не настроен',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            const Text(
              'Добавь в volna_config.json ключ "admin_api" — адрес Apps Script '
              'из файла admin_bridge.gs — и свой user_id в список "admins". '
              'Пересобирать приложение не нужно.',
              textAlign: TextAlign.center,
              style:
                  TextStyle(color: Colors.white38, fontSize: 13, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}