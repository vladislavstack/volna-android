import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;
import 'dart:io' as io;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:handy_tdlib_next/handy_tdlib_next.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'notification_service.dart';

class TelegramService extends ChangeNotifier {
  static const int apiId = 28924286;
  static const String apiHash = '45134d88df44dcd9b5969dd50408f42c';

  int? _clientId;
  Timer? _pollingTimer;
  Timer? _presenceTimer;
  bool _isAppForeground = true;
  bool _loadingMoreChats = false;
  int _lastRequestedOldestMsgId = -1;
  String? _lastPrivacyKey;

  String authState = 'loading';
  // Длина кода подтверждения из authorizationStateWaitCode (обычно 5, бывает 6)
  int codeLength = 5;
  bool _initializing = false;
  int _lockRetries = 0;
  String connectionStatus = 'connecting';
  String? errorMessage;
  String? emailPattern;

  Map<String, dynamic>? currentUser;
  List<Map<String, dynamic>> chats = [];
  List<Map<String, dynamic>> chatFolders = [];
  int selectedFolderId = 0;
  final Map<int, Map<String, dynamic>?> pinnedMessages = {};

  final Map<int, Map<String, dynamic>> usersCache = {};
  final Map<int, Map<String, dynamic>> supergroupsCache = {};
  final Map<int, Map<String, dynamic>> basicGroupsCache = {};
  final Set<int> _requestedUsers = {};
  final Set<int> _requestedSupergroups = {};
  List<int> contactUserIds = [];
  List<Map<String, dynamic>> stickerSets = [];
  List<Map<String, dynamic>> savedAnimations = [];

  List<Map<String, dynamic>> activeSessions = [];
  int inactiveSessionTtlDays = 365;
  int accountTtlDays = 548;
  final Map<String, String> privacyRules = {};

  int? activeChatId;
  List<Map<String, dynamic>> activeChatMessages = [];

  final Map<int, int> lastReadOutboxIds = {};
  final Map<int, String> downloadedFiles = {};
  // Кэш акцентных цветов чатов (извлекается из аватарки)
  final Map<int, Color> _accentCache = {};

  /// Акцентный цвет чата: средний цвет аватарки, доведённый до сочного оттенка.
  Future<Color> chatAccentColor(int chatId, String? avatarPath,
      {Color fallback = const Color(0xFF00F5D4)}) async {
    final cached = _accentCache[chatId];
    if (cached != null) return cached;
    Color result = fallback;
    try {
      if (avatarPath != null &&
          avatarPath.isNotEmpty &&
          io.File(avatarPath).existsSync()) {
        final bytes = await io.File(avatarPath).readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes,
            targetWidth: 24, targetHeight: 24);
        final frame = await codec.getNextFrame();
        final data =
            await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (data != null && data.lengthInBytes >= 4) {
          double rs = 0, gs = 0, bs = 0;
          final int n = data.lengthInBytes ~/ 4;
          for (int i = 0; i < data.lengthInBytes; i += 4) {
            rs += data.getUint8(i);
            gs += data.getUint8(i + 1);
            bs += data.getUint8(i + 2);
          }
          final c = Color.fromARGB(
              255, (rs / n).round(), (gs / n).round(), (bs / n).round());
          final hsl = HSLColor.fromColor(c);
          if (hsl.saturation >= 0.12) {
            result = hsl.withSaturation(0.65).withLightness(0.58).toColor();
          }
        }
      }
    } catch (_) {}
    _accentCache[chatId] = result;
    return result;
  }

  final Set<int> _downloadingIds = {};
  final Map<int, List<Completer<String>>> _fileWaiters = {};
  final Map<String, List<Map<String, dynamic>>> persistentReactions = {};
  final List<Map<String, dynamic>> _offlineQueue = [];
  Completer<Map<String, dynamic>>? _pendingChatCompleter;
  // «Печатает...»: chatId -> userId, с автоочисткой через 5 секунд
  final Map<int, int> typingUsers = {};
  final Map<int, Timer> _typingTimers = {};
  // Избранное (Saved Messages): чат с самим собой
  int? selfChatId;
  Map<String, int>? _pendingSaved;
  // Серверный поиск по чату
  List<Map<String, dynamic>> searchResults = [];
  // Чёрный список: чаты, которые Я заблокировал (по updateChatBlockList)
  final Set<int> blockedChatIds = {};
  // Чаты, где МЕНЯ заблокировали (из ошибки USER_IS_BLOCKED при отправке)
  final Set<int> blockedByPeerChatIds = {};
  // Фото профиля других пользователей: userId -> список chatPhoto
  final Map<int, List<Map<String, dynamic>>> profilePhotosCache = {};
  // Закреплённые и архивные чаты (локальный флаг + серверный вызов)
  final Set<int> pinnedChatIds = {};
  final Set<int> archivedChatIds = {};
  // Ожидающие ответов getChatHistory для превью аватаров (без отметки прочитанным)
  final Map<String, Completer<List<Map<String, dynamic>>>> _historyWaiters = {};

  // Кэш профиля чата: участники, админы, файлы, медиа, полная информация
  final Map<int, List<Map<String, dynamic>>> membersCache = {};
  final Map<int, List<Map<String, dynamic>>> adminsCache = {};
  final Map<int, List<Map<String, dynamic>>> chatDocFiles = {};
  final Map<int, List<Map<String, dynamic>>> chatMediaFiles = {};
  final Map<int, Map<String, dynamic>> supergroupFullCache = {};
  final Map<int, Map<String, dynamic>> userFullCache = {};
  // Вкладки профиля: публикации (истории), ссылки и музыка из чата
  final Map<int, List<Map<String, dynamic>>> chatStoriesCache = {};

  /// Последняя ошибка загрузки публикаций канала (для таба «Публикации»)
  final Map<int, String> chatStoriesError = {};

  /// Последние ошибки поиска для табов профиля (ключ = @extra запроса)
  final Map<String, String> searchErrors = {};
  final Map<int, List<Map<String, dynamic>>> chatLinkFiles = {};
  final Map<int, List<Map<String, dynamic>>> chatAudioFiles = {};
  final Map<int, List<Map<String, dynamic>>> chatPollFiles = {};

  Future<void> init() async {
    // Двойной init создаёт второй клиент на ту же базу ->
    // TDLib отвечает "Can't lock file ... already in use".
    if (_initializing) return;
    _initializing = true;
    try {
      await _initInternal();
    } finally {
      _initializing = false;
    }
  }

  Future<void> _initInternal() async {
    await loadOfflineQueue();
    if (apiId == 12345678 || apiHash.contains('вставьте')) {
      authState = 'wait_phone';
      errorMessage = 'Впишите свои apiId и apiHash в lib/telegram_service.dart';
      notifyListeners();
      return;
    }
    try {
      await TdPlugin.initialize();
      _clientId = TdPlugin.instance.tdCreateClientId();
      TdPlugin.instance.tdExecute(jsonEncode(
          {'@type': 'setLogVerbosityLevel', 'new_verbosity_level': 1}));

      _pollingTimer?.cancel();
      _pollingTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
        if (_clientId == null) return;
        for (int i = 0; i < 30; i++) {
          final raw = TdPlugin.instance.tdReceive(0.0);
          if (raw == null || raw.isEmpty) break;
          _handleUpdate(jsonDecode(raw) as Map<String, dynamic>);
        }
      });

      _presenceTimer?.cancel();
      _presenceTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        if (authState == 'ready' && _isAppForeground) {
          setOnlineStatus(true);
        }
      });

      _send({'@type': 'getAuthorizationState'});
    } catch (e) {
      authState = 'wait_phone';
      errorMessage = 'Ошибка ядра: $e';
      notifyListeners();
    }
  }

  void _send(Map<String, dynamic> req) {
    if (_clientId != null)
      TdPlugin.instance.tdSend(_clientId!, jsonEncode(req));
  }

  void setOnlineStatus(bool online) {
    _isAppForeground = online;
    if (_clientId != null && authState == 'ready') {
      _send({
        '@type': 'setOption',
        'name': 'online',
        'value': {'@type': 'optionValueBoolean', 'value': online},
      });
    }
  }

  void syncNow() {
    if (_clientId == null || authState != 'ready') return;
    setOnlineStatus(true);
    loadChats(limit: 100);
    if (activeChatId != null) {
      _lastRequestedOldestMsgId = -1;
      _send({
        '@type': 'getChatHistory',
        'chat_id': activeChatId,
        'from_message_id': 0,
        'offset': 0,
        'limit': 50,
        'only_local': false
      });
    }
  }

  String getUserName(int userId) {
    final u = usersCache[userId];
    if (u == null) {
      if (userId > 0 && !_requestedUsers.contains(userId)) {
        _requestedUsers.add(userId);
        _send({'@type': 'getUser', 'user_id': userId});
      }
      return '';
    }
    return '${u['first_name'] ?? ''} ${u['last_name'] ?? ''}'.trim();
  }

  String _formatLastSeen(int wasOnline) {
    if (wasOnline <= 0) return 'был(а) недавно';
    final dt = DateTime.fromMillisecondsSinceEpoch(wasOnline * 1000);
    final now = DateTime.now();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return 'был(а) в $hh:$mm';
    }
    final yesterday = now.subtract(const Duration(days: 1));
    if (dt.year == yesterday.year &&
        dt.month == yesterday.month &&
        dt.day == yesterday.day) {
      return 'был(а) вчера в $hh:$mm';
    }
    return 'был(а) ${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')} в $hh:$mm';
  }

  String getChatSubtitle(Map<String, dynamic>? chat) {
    if (chat == null) return '';
    final type = chat['type'] as Map<String, dynamic>?;
    final typeName = type?['@type']?.toString() ?? '';
    if (typeName == 'chatTypePrivate') {
      final int userId = type?['user_id'] ?? 0;
      // Если юзер заблокировал нас: статус всегда «был(а) давно»
      if (blockedByPeerChatIds.contains(chat['id'])) return 'был(а) давно';
      final user = usersCache[userId];
      if (user == null) {
        if (userId > 0 && !_requestedUsers.contains(userId)) {
          _requestedUsers.add(userId);
          _send({'@type': 'getUser', 'user_id': userId});
        }
        return 'обновление...';
      }
      // Боты всегда показываются как «бот», а не как «в сети»
      final userType = user['type'] as Map<String, dynamic>?;
      if (userType?['@type'] == 'userTypeBot') return 'бот';
      final status = user['status'] as Map<String, dynamic>?;
      final stType = status?['@type']?.toString() ?? '';
      if (stType == 'userStatusOnline') return 'в сети';
      if (stType == 'userStatusOffline') {
        return _formatLastSeen(status?['was_online'] ?? 0);
      }
      if (stType == 'userStatusRecently') return 'был(а) недавно';
      if (stType == 'userStatusLastWeek') return 'был(а) на этой неделе';
      if (stType == 'userStatusLastMonth') return 'был(а) в этом месяце';
      return 'был(а) недавно';
    } else if (typeName == 'chatTypeSupergroup') {
      final int sgId = type?['supergroup_id'] ?? 0;
      final sg = supergroupsCache[sgId];
      if (sg == null && sgId > 0 && !_requestedSupergroups.contains(sgId)) {
        _requestedSupergroups.add(sgId);
        _send({'@type': 'getSupergroup', 'supergroup_id': sgId});
      }
      final int count = sg?['member_count'] ?? 0;
      final bool isChannel = type?['is_channel'] == true;
      if (count > 0) {
        return isChannel ? '$count подписчиков' : '$count участников';
      }
      return isChannel ? 'канал' : 'группа';
    } else if (typeName == 'chatTypeBasicGroup') {
      final int bgId = type?['basic_group_id'] ?? 0;
      final bg = basicGroupsCache[bgId];
      final int count = bg?['member_count'] ?? 0;
      return count > 0 ? '$count участников' : 'группа';
    }
    return '';
  }

  String? getFilePath(Map<String, dynamic>? fileObj) {
    if (fileObj == null) return null;
    final int id = fileObj['id'] ?? 0;
    final local = fileObj['local'];
    if (local != null && local['is_downloading_completed'] == true) {
      final path = local['path']?.toString();
      if (path != null && path.isNotEmpty) {
        downloadedFiles[id] = path;
        return path;
      }
    }
    if (downloadedFiles.containsKey(id)) return downloadedFiles[id];
    if (id > 0 && !_downloadingIds.contains(id)) {
      _downloadingIds.add(id);
      _send({
        '@type': 'downloadFile',
        'file_id': id,
        'priority': 16,
        'offset': 0,
        'limit': 0,
        'synchronous': false
      });
    }
    return null;
  }

  /// Ждёт скачивания файла (для открытия документов): если уже скачан — путь
  /// сразу, иначе инициирует загрузку и ждёт updateFile до 3 минут.
  Future<String?> ensureFileDownloaded(Map<String, dynamic>? fileObj) async {
    final done = getFilePath(fileObj);
    if (done != null) return done;
    if (fileObj == null) return null;
    final int id = fileObj['id'] ?? 0;
    if (id <= 0) return null;
    final completer = Completer<String>();
    final list = _fileWaiters.putIfAbsent(id, () => []);
    if (list.length > 20) return null;
    list.add(completer);
    getFilePath(fileObj);
    try {
      return await completer.future
          .timeout(const Duration(minutes: 3), onTimeout: () => '');
    } catch (_) {
      return null;
    } finally {
      final l = _fileWaiters[id];
      l?.remove(completer);
      if (l != null && l.isEmpty) _fileWaiters.remove(id);
    }
  }

  void _sortChats() {
    chats.sort((a, b) {
      final posA = (a['positions'] as List<dynamic>? ?? []);
      final posB = (b['positions'] as List<dynamic>? ?? []);
      final orderA =
          posA.isNotEmpty ? (posA.first['order']?.toString() ?? '0') : '0';
      final orderB =
          posB.isNotEmpty ? (posB.first['order']?.toString() ?? '0') : '0';
      if (orderA.length != orderB.length)
        return orderB.length.compareTo(orderA.length);
      return orderB.compareTo(orderA);
    });
  }

  void selectChatFolder(int folderId) {
    selectedFolderId = folderId;
    if (folderId == 0) {
      _send({
        '@type': 'loadChats',
        'chat_list': {'@type': 'chatListMain'},
        'limit': 100
      });
    } else {
      _send({
        '@type': 'loadChats',
        'chat_list': {'@type': 'chatListFolder', 'chat_folder_id': folderId},
        'limit': 100
      });
    }
    notifyListeners();
  }

  /// Чат присутствует в основном списке (у TDLib есть позиция chatListMain).
  /// Чаты без позиции — «мёртвые» записи базы TDLib (публичные каналы без
  /// подписки, обсуждения и т.п.), их не показываем в списке чатов.
  bool chatInMainList(Map<String, dynamic> c) {
    final positions = c['positions'] as List<dynamic>? ?? [];
    return positions.any((p) => p['list']?['@type'] == 'chatListMain');
  }

  /// Только реальные чаты основного списка.
  List<Map<String, dynamic>> get mainChats =>
      chats.where(chatInMainList).toList();

  List<Map<String, dynamic>> getFilteredChats() {
    if (selectedFolderId == 0) return mainChats;
    return chats.where((c) {
      final positions = c['positions'] as List<dynamic>? ?? [];
      return positions.any((p) =>
          p['list']?['@type'] == 'chatListFolder' &&
          p['list']?['chat_folder_id'] == selectedFolderId);
    }).toList();
  }

  Future<void> _handleUpdate(Map<String, dynamic> u) async {
    final type = u['@type'];
    if (type == 'updateConnectionState') {
      final st = u['state']?['@type'];
      if (st == 'connectionStateWaitingForNetwork') {
        connectionStatus = 'waiting_network';
      } else if (st == 'connectionStateConnecting' ||
          st == 'connectionStateConnectingToProxy') {
        connectionStatus = 'connecting';
      } else if (st == 'connectionStateUpdating') {
        connectionStatus = 'updating';
      } else if (st == 'connectionStateReady') {
        connectionStatus = 'ready';
        if (_isAppForeground) setOnlineStatus(true);
        _flushOfflineQueue();
        loadChats(limit: 100);
      }
      notifyListeners();
    } else if (type == 'updateAuthorizationState') {
      final st = u['authorization_state'];
      final stType = st['@type'];
      if (stType == 'authorizationStateWaitTdlibParameters') {
        final dir = await getApplicationDocumentsDirectory();
        _send({
          '@type': 'setTdlibParameters',
          'database_directory': '${dir.path}/tdlib_db',
          'files_directory': '${dir.path}/tdlib_files',
          'use_file_database': true,
          'use_chat_info_database': true,
          'use_message_database': true,
          'api_id': apiId,
          'api_hash': apiHash,
          'system_language_code': 'ru',
          'device_model': io.Platform.operatingSystem,
          'application_version': '4.3.0',
        });
      } else if (stType == 'authorizationStateWaitPhoneNumber') {
        authState = 'wait_phone';
        notifyListeners();
      } else if (stType == 'authorizationStateWaitEmailCode') {
        authState = 'wait_email_code';
        emailPattern = st['code_info']?['email_address_pattern']?.toString();
        notifyListeners();
      } else if (stType == 'authorizationStateWaitCode') {
        authState = 'wait_code';
        codeLength =
            (st['code_info']?['type']?['length'] as num?)?.toInt() ?? 5;
        notifyListeners();
      } else if (stType == 'authorizationStateWaitPassword') {
        authState = 'wait_password';
        notifyListeners();
      } else if (stType == 'authorizationStateReady') {
        authState = 'ready';
        setOnlineStatus(true);
        notifyListeners();
        loadMeAndContacts();
        loadChats(limit: 100);
        _flushOfflineQueue();
        _lockRetries = 0;
        loadStickerSets();
      } else if (stType == 'authorizationStateClosed') {
        chats.clear();
        chatFolders.clear();
        contactUserIds.clear();
        currentUser = null;
        authState = 'loading';
        notifyListeners();
        // Ядро ещё не освободило файл базы: повторный init сразу же
        // ловит "Can't lock file ... already in use". Даём паузу.
        await Future.delayed(const Duration(seconds: 2));
        await init();
      }
    } else if (type == 'ok') {
      if (_loadingMoreChats) {
        _loadingMoreChats = false;
        Future.delayed(const Duration(milliseconds: 120), () {
          if (authState == 'ready' && chats.length < 300) {
            loadChats(limit: 100);
          }
        });
      }
    } else if (type == 'updateUserFullInfo') {
      final int uid = (u['user_id'] ?? 0) as int;
      final full = u['user_full_info'] as Map<String, dynamic>?;
      if (uid > 0 && full != null) {
        userFullCache[uid] = full;
        notifyListeners();
      }
    } else if (type == 'updateUserStatus') {
      final int userId = u['user_id'] ?? 0;
      if (userId > 0) {
        final existing = usersCache[userId];
        if (existing != null) {
          existing['status'] = u['status'];
          notifyListeners();
        } else if (!_requestedUsers.contains(userId)) {
          _requestedUsers.add(userId);
          _send({'@type': 'getUser', 'user_id': userId});
        }
      }
    } else if (type == 'updateSupergroup') {
      final sg = u['supergroup'] as Map<String, dynamic>?;
      if (sg != null) {
        supergroupsCache[sg['id'] as int] = sg;
        notifyListeners();
      }
    } else if (type == 'updateBasicGroup') {
      final bg = u['basic_group'] as Map<String, dynamic>?;
      if (bg != null) {
        basicGroupsCache[bg['id'] as int] = bg;
        notifyListeners();
      }
    } else if (type == 'updateChatFolders') {
      chatFolders = (u['chat_folders'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      for (final f in chatFolders) {
        final int fId = f['id'] ?? 0;
        if (fId != 0) {
          _send({
            '@type': 'loadChats',
            'chat_list': {'@type': 'chatListFolder', 'chat_folder_id': fId},
            'limit': 50
          });
        }
      }
      notifyListeners();
    } else if (type == 'updateChatPinnedMessage') {
      final int cId = u['chat_id'] ?? 0;
      final int pId = u['pinned_message_id'] ?? 0;
      if (pId == 0) {
        pinnedMessages[cId] = null;
        notifyListeners();
      } else {
        _send({'@type': 'getChatPinnedMessage', 'chat_id': cId});
      }
    } else if (type == 'message') {
      final int cId = u['chat_id'] ?? 0;
      if (u['is_pinned'] == true) {
        pinnedMessages[cId] = u;
        notifyListeners();
      }
    } else if (type == 'updateUser') {
      final user = u['user'] as Map<String, dynamic>;
      usersCache[user['id'] as int] = user;
      if (currentUser != null && user['id'] == currentUser!['id']) {
        currentUser = user;
      }
      notifyListeners();
    } else if (type == 'user') {
      usersCache[u['id'] as int] = u;
      if (currentUser == null || u['id'] == currentUser!['id']) {
        currentUser = u;
      }
      notifyListeners();
    } else if (type == 'users') {
      contactUserIds =
          (u['user_ids'] as List<dynamic>? ?? []).map((e) => e as int).toList();
      for (final id in contactUserIds) {
        _send({'@type': 'getUser', 'user_id': id});
      }
      notifyListeners();
    } else if (type == 'stickerSets') {
      // Ответ getAllInstalledStickerSets (есть не во всех версиях TDLib).
      // id набора — int64 и приходит СТРОКОЙ, парсим безопасно.
      final List<Map<String, dynamic>> incoming =
          (u['sets'] as List<dynamic>? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
      final bool isAnimated =
          u['sticker_type']?['@type'] == 'stickerTypeAnimated';
      final Map<int, Map<String, dynamic>> merged = {};
      for (final st in [...stickerSets, ...incoming]) {
        final bool anim = st['sticker_type']?['@type'] == 'stickerTypeAnimated';
        if (anim == isAnimated) merged[_int64Of(st['id'])] = st;
      }
      stickerSets = merged.values.toList();
      for (final st in stickerSets) {
        st['id'] = _int64Of(st['id']);
      }
      _loadMissingStickerSets();
      notifyListeners();
    } else if (type == 'stickerSetIds') {
      // Ответ getInstalledStickerSets — список id наборов (в любой TDLib).
      // Добираем каждый набор целиком.
      int requested = 0;
      for (final raw in (u['sticker_set_ids'] as List<dynamic>? ?? [])) {
        if (requested >= 60) break;
        final int sid = _int64Of(raw);
        if (sid <= 0) continue;
        final known = stickerSets
            .any((s) => _int64Of(s['id']) == sid && s['stickers'] != null);
        if (!known) {
          _send({'@type': 'getStickerSet', 'set_id': sid});
          requested++;
        }
      }
      notifyListeners();
    } else if (type == 'stickerSet') {
      // id набора — строка (int64): сравнение только через _int64Of,
      // иначе набор не найдётся и стикеры не отрисуются.
      final int sid = _int64Of(u['id']);
      if (sid > 0) {
        final obj = Map<String, dynamic>.from(u);
        obj['id'] = sid;
        final idx = stickerSets.indexWhere((s) => _int64Of(s['id']) == sid);
        if (idx >= 0) {
          stickerSets[idx] = obj;
        } else {
          stickerSets.add(obj);
        }
        // Превью стикеров качаем сразу, чтобы панель показала картинки
        for (final stRaw in (u['stickers'] as List<dynamic>? ?? []).take(30)) {
          final st = stRaw as Map<String, dynamic>?;
          getFilePath(st?['thumbnail']?['file'] as Map<String, dynamic>?);
        }
        notifyListeners();
      }
    } else if (type == 'animations') {
      savedAnimations = (u['animations'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      // Превью GIF качаем сразу
      for (final a in savedAnimations.take(24)) {
        getFilePath(a['thumbnail']?['file'] as Map<String, dynamic>?);
      }
      notifyListeners();
    } else if (type == 'updateFile') {
      final file = u['file'] as Map<String, dynamic>?;
      if (file != null && file['local']?['is_downloading_completed'] == true) {
        final String path = file['local']?['path']?.toString() ?? '';
        if (path.isNotEmpty) {
          downloadedFiles[file['id'] ?? 0] = path;
          _downloadingIds.remove(file['id'] ?? 0);
          final waiters = _fileWaiters.remove(file['id'] ?? 0);
          if (waiters != null) {
            for (final w in waiters) {
              if (!w.isCompleted) w.complete(path);
            }
          }
          notifyListeners();
        }
      }
    } else if (type == 'updateChatDraftMessage') {
      final int cid = _int64Of(u['chat_id']);
      final draft = u['draft'] as Map<String, dynamic>?;
      final txt =
          ((draft?['text'] as Map<String, dynamic>?)?['text'])?.toString() ??
              '';
      drafts[cid] = txt;
      notifyListeners();
    } else if (type == 'storageStatistics') {
      // Результат optimizeStorage: суммарный объём удалённых кэш-файлов
      storageCleanedBytes = _int64Of(u['size']);
      storageCleaning = false;
      notifyListeners();
    } else if (type == 'updateNewChat') {
      final chat = u['chat'] as Map<String, dynamic>;
      final int chatId = chat['id'] as int;
      if (chat['last_read_outbox_message_id'] != null) {
        lastReadOutboxIds[chatId] = chat['last_read_outbox_message_id'] as int;
      }
      final chatType = chat['type'] as Map<String, dynamic>?;
      if (chatType?['@type'] == 'chatTypePrivate') {
        final int uId = chatType?['user_id'] ?? 0;
        if (uId > 0 &&
            !usersCache.containsKey(uId) &&
            !_requestedUsers.contains(uId)) {
          _requestedUsers.add(uId);
          _send({'@type': 'getUser', 'user_id': uId});
        }
        if (uId > 0) _markFirstSeen(uId);
      } else if (chatType?['@type'] == 'chatTypeSupergroup') {
        final int sgId = chatType?['supergroup_id'] ?? 0;
        if (sgId > 0 &&
            !supergroupsCache.containsKey(sgId) &&
            !_requestedSupergroups.contains(sgId)) {
          _requestedSupergroups.add(sgId);
          _send({'@type': 'getSupergroup', 'supergroup_id': sgId});
        }
      }
      if ((chat['positions'] as List<dynamic>? ?? [])
          .any((p) => p['list']?['@type'] == 'chatListArchive')) {
        archivedChatIds.add(chatId);
      }
      final idx = chats.indexWhere((c) => c['id'] == chatId);
      if (idx >= 0) {
        chats[idx] = chat;
      } else {
        chats.add(chat);
      }
      _sortChats();
      notifyListeners();
    } else if (type == 'updateChatLastMessage') {
      final idx = chats.indexWhere((c) => c['id'] == u['chat_id']);
      if (idx >= 0) {
        chats[idx]['last_message'] = u['last_message'];
        if (u['positions'] != null) chats[idx]['positions'] = u['positions'];
        _sortChats();
        notifyListeners();
      }
    } else if (type == 'updateChatPosition') {
      final idx = chats.indexWhere((c) => c['id'] == u['chat_id']);
      if (idx >= 0 && u['position'] != null) {
        final existing =
            List<dynamic>.from(chats[idx]['positions'] as List<dynamic>? ?? []);
        final newPos = u['position'] as Map<String, dynamic>;
        existing.removeWhere((p) =>
            p['list']?['@type'] == newPos['list']?['@type'] &&
            p['list']?['chat_folder_id'] == newPos['list']?['chat_folder_id']);
        if ((newPos['order']?.toString() ?? '0') != '0') {
          existing.add(newPos);
          // Чат ушёл в архив / вернулся из архива
          if (newPos['list']?['@type'] == 'chatListArchive') {
            archivedChatIds.add(u['chat_id'] as int);
          } else if (newPos['list']?['@type'] == 'chatListMain') {
            archivedChatIds.remove(u['chat_id'] as int);
          }
        }
        chats[idx]['positions'] = existing;
        _sortChats();
        notifyListeners();
      }
    } else if (type == 'updateChatReadInbox') {
      final idx = chats.indexWhere((c) => c['id'] == u['chat_id']);
      if (idx >= 0) {
        chats[idx]['unread_count'] = u['unread_count'] ?? 0;
        notifyListeners();
      }
    } else if (type == 'updateChatMessageAutoDeleteTime') {
      final idx = chats.indexWhere((c) => c['id'] == u['chat_id']);
      if (idx >= 0) {
        chats[idx]['message_auto_delete_time'] =
            _int64Of(u['message_auto_delete_time']);
        notifyListeners();
      }
    } else if (type == 'chatMembers') {
      final String extra = u['@extra']?.toString() ?? '';
      final List<Map<String, dynamic>> list =
          (u['members'] as List<dynamic>? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
      int? cId;
      if (extra.startsWith('members_')) cId = int.tryParse(extra.substring(8));
      if (extra.startsWith('admins_')) cId = int.tryParse(extra.substring(7));
      if (cId != null && cId != 0) {
        if (extra.startsWith('members_')) {
          membersCache[cId] = list;
        } else {
          adminsCache[cId] = list;
        }
        for (final mm in list) {
          final int uId = (mm['member_id']?['user_id'] ?? 0) as int;
          if (uId > 0 &&
              !usersCache.containsKey(uId) &&
              !_requestedUsers.contains(uId)) {
            _requestedUsers.add(uId);
            _send({'@type': 'getUser', 'user_id': uId});
          }
        }
        notifyListeners();
      }
    } else if (type == 'supergroupFullInfo') {
      final String extra = u['@extra']?.toString() ?? '';
      if (extra.startsWith('sgfull_')) {
        final int cId = int.tryParse(extra.substring(7)) ?? 0;
        final chat = chats
            .cast<Map<String, dynamic>?>()
            .firstWhere((c) => c?['id'] == cId, orElse: () => null);
        final int sgId = (chat?['type']?['supergroup_id'] ?? 0) as int;
        if (sgId > 0) {
          final data = Map<String, dynamic>.from(u);
          data.remove('@extra');
          supergroupFullCache[sgId] = data;
          notifyListeners();
        }
      }
    } else if (type == 'chat' &&
        (u['@extra']?.toString() ?? '') == 'selfchat') {
      final int cId = u['id'] ?? 0;
      if (cId > 0) selfChatId = cId;
      final pending = _pendingSaved;
      _pendingSaved = null;
      if (cId > 0 && pending != null) {
        forwardMessages(cId, pending['from']!, [pending['mid']!]);
      }
      notifyListeners();
    } else if (type == 'userFullInfo') {
      final String extra = u['@extra']?.toString() ?? '';
      if (extra.startsWith('userfull_')) {
        final int uId = int.tryParse(extra.substring(9)) ?? 0;
        if (uId > 0) {
          final data = Map<String, dynamic>.from(u);
          data.remove('@type');
          data.remove('@extra');
          userFullCache[uId] = data;
          notifyListeners();
        }
      }
    } else if (type == 'chat') {
      _pendingChatCompleter?.complete({
        'id': u['id'],
        'title': u['title'] ?? 'Чат',
        'avatar': getFilePath(u['photo']?['small'])
      });
      _pendingChatCompleter = null;
    } else if (type == 'updateChatBlockList') {
      final int cId = (u['chat_id'] ?? 0) as int;
      final bl = u['block_list'] as Map<String, dynamic>?;
      if (bl?['@type'] == 'blockListMain') {
        blockedChatIds.add(cId);
      } else {
        blockedChatIds.remove(cId);
      }
      notifyListeners();
    } else if (type == 'chatPhotos') {
      final String extra = u['@extra']?.toString() ?? '';
      if (extra.startsWith('pphot_')) {
        final int uId = int.tryParse(extra.substring(6)) ?? 0;
        if (uId > 0) {
          profilePhotosCache[uId] = (u['photos'] as List<dynamic>? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          notifyListeners();
        }
      }
    } else if (type == 'updateChatReadOutbox') {
      lastReadOutboxIds[u['chat_id'] as int] =
          u['last_read_outbox_message_id'] as int;
      notifyListeners();
    } else if (type == 'messages' &&
        (u['@extra']?.toString() ?? '').startsWith('docs_')) {
      final int cId = int.tryParse((u['@extra'] as String).substring(5)) ?? 0;
      if (cId != 0) {
        chatDocFiles[cId] = (u['messages'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        searchErrors.remove(u['@extra']?.toString() ?? '');
        notifyListeners();
      }
    } else if (type == 'messages' &&
        (u['@extra']?.toString() ?? '').startsWith('media_')) {
      final int cId = int.tryParse((u['@extra'] as String).substring(6)) ?? 0;
      if (cId != 0) {
        chatMediaFiles[cId] = (u['messages'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        searchErrors.remove(u['@extra']?.toString() ?? '');
        notifyListeners();
      }
    } else if (type == 'messages' &&
        (u['@extra']?.toString() ?? '').startsWith('links_')) {
      final int cId = int.tryParse((u['@extra'] as String).substring(6)) ?? 0;
      if (cId != 0) {
        chatLinkFiles[cId] = (u['messages'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        searchErrors.remove(u['@extra']?.toString() ?? '');
        notifyListeners();
      }
    } else if (type == 'messages' &&
        (u['@extra']?.toString() ?? '').startsWith('audio_')) {
      final int cId = int.tryParse((u['@extra'] as String).substring(6)) ?? 0;
      if (cId != 0) {
        chatAudioFiles[cId] = (u['messages'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        searchErrors.remove(u['@extra']?.toString() ?? '');
        notifyListeners();
      }
    } else if (type == 'messages' &&
        (u['@extra']?.toString() ?? '').startsWith('polls_')) {
      final int cId = int.tryParse((u['@extra'] as String).substring(6)) ?? 0;
      if (cId != 0) {
        chatPollFiles[cId] = (u['messages'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .where((m) => m['content']?['@type']?.toString() == 'messagePoll')
            .toList();
        searchErrors.remove(u['@extra']?.toString() ?? '');
        notifyListeners();
      }
    } else if (type == 'stories' &&
        (u['@extra']?.toString() ?? '').startsWith('stories_')) {
      final int cId = int.tryParse((u['@extra'] as String).substring(8)) ?? 0;
      if (cId != 0) {
        chatStoriesCache[cId] = (u['stories'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        chatStoriesError.remove(cId);
        searchErrors.remove(u['@extra']?.toString() ?? '');
        notifyListeners();
      }
    } else if (type == 'messages' &&
        (u['@extra']?.toString() ?? '') == 'srch') {
      searchResults = (u['messages'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      notifyListeners();
    } else if (type == 'messages' &&
        (u['@extra']?.toString() ?? '').startsWith('hist_')) {
      final List<Map<String, dynamic>> list =
          (u['messages'] as List<dynamic>? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
      final w = _historyWaiters.remove((u['@extra'] as String));
      if (w != null && !w.isCompleted) w.complete(list);
    } else if (type == 'messages') {
      final list = (u['messages'] as List<dynamic>? ?? []);
      for (var m in list) {
        final msg = m as Map<String, dynamic>;
        if (msg['chat_id'] == activeChatId &&
            !activeChatMessages.any((x) => x['id'] == msg['id'])) {
          activeChatMessages.add(msg);
        }
      }
      activeChatMessages
          .sort((a, b) => (b['id'] as int).compareTo(a['id'] as int));
      notifyListeners();

      if (activeChatId != null &&
          list.isNotEmpty &&
          activeChatMessages.length < 40) {
        final int oldestId = activeChatMessages.last['id'] as int;
        if (oldestId > 0 && oldestId != _lastRequestedOldestMsgId) {
          _lastRequestedOldestMsgId = oldestId;
          _send({
            '@type': 'getChatHistory',
            'chat_id': activeChatId,
            'from_message_id': oldestId,
            'offset': 0,
            'limit': 50,
            'only_local': false,
          });
        }
      }
    } else if (type == 'updateNewMessage') {
      final msg = u['message'] as Map<String, dynamic>;
      final int cId = msg['chat_id'] as int;
      if (cId == activeChatId) {
        if (!activeChatMessages.any((x) => x['id'] == msg['id'])) {
          activeChatMessages.insert(0, msg);
          activeChatMessages
              .sort((a, b) => (b['id'] as int).compareTo(a['id'] as int));
          notifyListeners();
        }
      } else if (msg['is_outgoing'] != true) {
        final chatObj = chats
            .cast<Map<String, dynamic>?>()
            .firstWhere((c) => c?['id'] == cId, orElse: () => null);
        final title = chatObj?['title']?.toString() ?? 'Новое сообщение';
        final avatar =
            getFilePath(chatObj?['photo']?['small'] as Map<String, dynamic>?);
        final c = msg['content'] as Map<String, dynamic>?;
        final cType = c?['@type']?.toString() ?? '';
        final text = cType == 'messageText'
            ? (c?['text']?['text']?.toString() ?? 'Сообщение')
            : (cType == 'messagePhoto'
                ? 'Фотография'
                : (cType == 'messageVoiceNote'
                    ? 'Голосовое сообщение'
                    : ((cType == 'messageVideoNote' || cType == 'messageVideo')
                        ? 'Видеосообщение'
                        : (cType == 'messageDocument'
                            ? (c?['document']?['file_name']?.toString() ??
                                'Файл')
                            : (cType == 'messageAudio'
                                ? (c?['audio']?['title']?.toString() ??
                                    c?['audio']?['file_name']?.toString() ??
                                    'Аудиозапись')
                                : (cType == 'messageSticker'
                                    ? '${c?['sticker']?['emoji'] ?? '😊'} Стикер'
                                    : (cType == 'messageAnimation'
                                        ? 'GIF-анимация'
                                        : 'Вложение')))))));
        NotificationService.showNewMessageNotification(
          chatId: cId,
          messageId: msg['id'] as int,
          senderTitle: title,
          messageText: text,
          avatarPath: avatar,
        );
      }
    } else if (type == 'updateMessageSendSucceeded') {
      final idx =
          activeChatMessages.indexWhere((m) => m['id'] == u['old_message_id']);
      if (idx >= 0) {
        activeChatMessages[idx] = u['message'] as Map<String, dynamic>;
        notifyListeners();
      }
    } else if (type == 'updateMessageContent') {
      if (u['chat_id'] == activeChatId) {
        final idx =
            activeChatMessages.indexWhere((m) => m['id'] == u['message_id']);
        if (idx >= 0) {
          activeChatMessages[idx]['content'] = u['new_content'];
          activeChatMessages[idx]['edit_date'] =
              DateTime.now().millisecondsSinceEpoch ~/ 1000;
          notifyListeners();
        }
      }
    } else if (type == 'updateMessageInteractionInfo') {
      final int cId = u['chat_id'] ?? 0;
      final int mId = u['message_id'] ?? 0;
      if (cId == activeChatId) {
        final idx = activeChatMessages.indexWhere((m) => m['id'] == mId);
        if (idx >= 0) {
          activeChatMessages[idx]['interaction_info'] = u['interaction_info'];
          notifyListeners();
        }
      }
      final reactions =
          u['interaction_info']?['reactions']?['reactions'] as List<dynamic>? ??
              [];
      if (reactions.isNotEmpty) {
        final lastR = reactions.last as Map<String, dynamic>;
        if (lastR['is_chosen'] != true) {
          final chatObj = chats
              .cast<Map<String, dynamic>?>()
              .firstWhere((c) => c?['id'] == cId, orElse: () => null);
          final title = chatObj?['title']?.toString() ?? 'Пользователь';
          final avatar =
              getFilePath(chatObj?['photo']?['small'] as Map<String, dynamic>?);
          final emoji = lastR['type']?['emoji']?.toString() ?? '❤️';
          NotificationService.showReactionNotification(
            chatId: cId,
            messageId: mId,
            reactorName: title,
            emoji: emoji,
            originalSnippet: '',
            avatarPath: avatar,
          );
        }
      }
    } else if (type == 'updateDeleteMessages') {
      if (u['chat_id'] == activeChatId && u['is_permanent'] == true) {
        activeChatMessages.removeWhere((m) =>
            (u['message_ids'] as List<dynamic>? ?? []).contains(m['id']));
        notifyListeners();
      }
    } else if (type == 'updateChatUserTyping') {
      final int cId = u['chat_id'] ?? 0;
      final sender = u['sender_id'] as Map<String, dynamic>?;
      final int uid = ((sender?['user_id'] ?? 0) as int?) ?? 0;
      typingUsers[cId] = uid;
      _typingTimers[cId]?.cancel();
      _typingTimers[cId] = Timer(const Duration(seconds: 5), () {
        typingUsers.remove(cId);
        notifyListeners();
      });
      notifyListeners();
    } else if (type == 'sessions') {
      activeSessions = (u['sessions'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      inactiveSessionTtlDays = u['inactive_session_ttl_days'] ?? 365;
      notifyListeners();
    } else if (type == 'accountTtl') {
      accountTtlDays = u['days'] ?? 548;
      notifyListeners();
    } else if (type == 'userPrivacySettingRules') {
      final rules = u['rules'] as List<dynamic>? ?? [];
      final firstType =
          rules.isNotEmpty ? (rules.first['@type']?.toString() ?? '') : '';
      final val = firstType == 'userPrivacySettingRuleAllowAll'
          ? 'Все'
          : (firstType == 'userPrivacySettingRuleAllowContacts'
              ? 'Контакты'
              : 'Никто');
      if (_lastPrivacyKey != null) privacyRules[_lastPrivacyKey!] = val;
      notifyListeners();
    } else if (type == 'error') {
      _loadingMoreChats = false;
      final msg = u['message']?.toString() ?? '';
      final String exErr = (u['@extra']?.toString() ?? '');
      const List<String> searchPrefixes = [
        'docs_',
        'media_',
        'links_',
        'audio_',
        'polls_'
      ];
      final bool isSearchErr =
          exErr.startsWith('stories_') || searchPrefixes.any(exErr.startsWith);
      if (isSearchErr) {
        // Ошибки табов профиля: показываем их прямо в табе
        searchErrors[exErr] = msg;
        if (exErr.startsWith('stories_')) {
          final int sId = int.tryParse(exErr.substring(8)) ?? 0;
          if (sId != 0) chatStoriesError[sId] = msg;
        }
        notifyListeners();
      } else if (msg.contains('USER_IS_BLOCKED') && activeChatId != null) {
        // Меня заблокировали: чат показывает баннер вместо поля ввода
        blockedByPeerChatIds.add(activeChatId!);
        notifyListeners();
      } else if (authState != 'ready' && msg == 'Unauthorized') {
        // Шум от запросов, ушедших до завершения входа, не показываем.
      } else if (msg.contains("Can't lock file") && _lockRetries < 5) {
        // База занята другим экземпляром ядра: закрываем текущего клиента
        // и через паузу поднимаем ядро заново.
        _lockRetries++;
        _send({'@type': 'close'});
        _clientId = null;
        authState = 'loading';
        notifyListeners();
        await Future.delayed(const Duration(seconds: 2));
        await init();
      } else if (msg != 'Chat list is empty' && msg != 'Not Found') {
        errorMessage = msg;
        notifyListeners();
      }
    }
  }

  Future<Map<String, dynamic>> createPrivateChat(int userId) {
    _pendingChatCompleter = Completer<Map<String, dynamic>>();
    _send({'@type': 'createPrivateChat', 'user_id': userId, 'force': false});
    return _pendingChatCompleter!.future;
  }

  Future<Map<String, dynamic>?> openSavedMessages() async {
    final int myId = currentUser?['id'] ?? 0;
    return myId == 0 ? null : await createPrivateChat(myId);
  }

  void sendPhoneNumber(String phone) {
    errorMessage = null;
    notifyListeners();
    _send({
      '@type': 'setAuthenticationPhoneNumber',
      'phone_number': phone.trim()
    });
  }

  void sendEmailCode(String code) {
    errorMessage = null;
    notifyListeners();
    _send({
      '@type': 'checkAuthenticationEmailCode',
      'code': {'@type': 'emailAddressAuthenticationCode', 'code': code.trim()},
    });
  }

  void sendAuthCode(String code) {
    errorMessage = null;
    notifyListeners();
    _send({'@type': 'checkAuthenticationCode', 'code': code.trim()});
  }

  void resendAuthCode() {
    errorMessage = null;
    notifyListeners();
    _send({'@type': 'resendAuthenticationCode'});
  }

  void sendPassword(String pwd) {
    errorMessage = null;
    notifyListeners();
    _send({'@type': 'checkAuthenticationPassword', 'password': pwd});
  }

  void resetToPhone() {
    authState = 'wait_phone';
    errorMessage = null;
    notifyListeners();
  }

  void logOut() => _send({'@type': 'logOut'});

  void loadChats({int limit = 100}) {
    // loadChats требует авторизацию: без неё TDLib вернёт 401 "Unauthorized",
    // который раньше висел красной строкой на экране входа.
    if (authState != 'ready') return;
    _loadingMoreChats = true;
    _send({
      '@type': 'loadChats',
      'chat_list': {'@type': 'chatListMain'},
      'limit': limit
    });
  }

  void loadMeAndContacts() {
    _loadPhotoQuality();
    _loadFirstSeen();
    currentUser = null;
    _send({'@type': 'getMe'});
    Future.delayed(const Duration(milliseconds: 250), () {
      _send({'@type': 'getContacts'});
      _send({
        '@type': 'getInstalledStickerSets',
        'sticker_type': {'@type': 'stickerTypeRegular'}
      });
      _send({
        '@type': 'getInstalledStickerSets',
        'sticker_type': {'@type': 'stickerTypeAnimated'}
      });
      _send({'@type': 'getSavedAnimations'});
    });
  }

  void openChat(int chatId) {
    activeChatId = chatId;
    _lastRequestedOldestMsgId = -1;
    activeChatMessages = [];

    final chatObj = chats
        .cast<Map<String, dynamic>?>()
        .firstWhere((c) => c?['id'] == chatId, orElse: () => null);
    final lastMsg = chatObj?['last_message'] as Map<String, dynamic>?;
    if (lastMsg != null) {
      activeChatMessages.add(lastMsg);
    }

    for (final item in _offlineQueue.where((x) => x['chat_id'] == chatId)) {
      activeChatMessages.insert(0, {
        'id': item['temp_id'],
        'chat_id': chatId,
        'is_outgoing': true,
        'is_offline_pending': true,
        'date': item['date'] ?? (DateTime.now().millisecondsSinceEpoch ~/ 1000),
        'content': {
          '@type': 'messageText',
          'text': {'@type': 'formattedText', 'text': item['text']},
        },
      });
    }
    NotificationService.clearChatNotifications(chatId);
    notifyListeners();

    final chatType = chatObj?['type'] as Map<String, dynamic>?;
    if (chatType?['@type'] == 'chatTypePrivate') {
      final int uId = chatType?['user_id'] ?? 0;
      if (uId > 0) _send({'@type': 'getUser', 'user_id': uId});
    } else if (chatType?['@type'] == 'chatTypeSupergroup') {
      final int sgId = chatType?['supergroup_id'] ?? 0;
      if (sgId > 0) _send({'@type': 'getSupergroup', 'supergroup_id': sgId});
    }

    _send({'@type': 'openChat', 'chat_id': chatId});
    _send({'@type': 'getChatPinnedMessage', 'chat_id': chatId});
    _send({
      '@type': 'getChatHistory',
      'chat_id': chatId,
      'from_message_id': 0,
      'offset': 0,
      'limit': 50,
      'only_local': false
    });
  }

  // История чата для превью (НЕ отмечает сообщения прочитанными)
  Future<List<Map<String, dynamic>>> fetchHistoryPreview(
      int chatId, int limit) {
    final String extra =
        'hist_${chatId}_${DateTime.now().millisecondsSinceEpoch}';
    final Completer<List<Map<String, dynamic>>> c =
        Completer<List<Map<String, dynamic>>>();
    _historyWaiters[extra] = c;
    _send({
      '@type': 'getChatHistory',
      'chat_id': chatId,
      'from_message_id': 0,
      'offset': 0,
      'limit': limit,
      'only_local': false,
      '@extra': extra
    });
    return c.future;
  }

  void markChatAsRead(int chatId, int messageId) {
    if (messageId > 0) {
      _send({
        '@type': 'viewMessages',
        'chat_id': chatId,
        'message_ids': [messageId],
        'force_read': true
      });
    }
  }

  void closeChat() {
    if (activeChatId != null) {
      _send({'@type': 'closeChat', 'chat_id': activeChatId});
      activeChatId = null;
    }
  }

  Future<void> _saveOfflineQueue() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = io.File('${dir.path}/volna_offline_queue.json');
      await f.writeAsString(jsonEncode(_offlineQueue));
    } catch (_) {}
  }

  Future<void> loadOfflineQueue() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = io.File('${dir.path}/volna_offline_queue.json');
      if (await f.exists()) {
        final list = jsonDecode(await f.readAsString()) as List<dynamic>;
        _offlineQueue.clear();
        _offlineQueue
            .addAll(list.map((e) => Map<String, dynamic>.from(e as Map)));
      }
    } catch (_) {}
  }

  Future<void> _flushOfflineQueue() async {
    if (_offlineQueue.isEmpty) return;
    if (authState != 'ready') return;
    final items = List<Map<String, dynamic>>.from(_offlineQueue);
    _offlineQueue.clear();
    await _saveOfflineQueue();
    for (final item in items) {
      final int cId = item['chat_id'] as int;
      final int tempId = item['temp_id'] as int;
      final String text = item['text']?.toString() ?? '';
      if (cId == activeChatId) {
        activeChatMessages.removeWhere((m) => m['id'] == tempId);
      }
      sendTextMessage(cId, text);
    }
    notifyListeners();
  }

  void sendTextMessage(int chatId, String text) {
    if (text.trim().isEmpty) return;
    if (connectionStatus != 'ready') {
      final int tempId = -DateTime.now().millisecondsSinceEpoch;
      final int nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final offlineMsg = {
        'id': tempId,
        'chat_id': chatId,
        'is_outgoing': true,
        'is_offline_pending': true,
        'date': nowSec,
        'content': {
          '@type': 'messageText',
          'text': {'@type': 'formattedText', 'text': text.trim()},
        },
      };
      _offlineQueue.add({
        'temp_id': tempId,
        'chat_id': chatId,
        'text': text.trim(),
        'date': nowSec
      });
      _saveOfflineQueue();
      if (chatId == activeChatId) {
        activeChatMessages.insert(0, offlineMsg);
        notifyListeners();
      }
      return;
    }
    _send({
      '@type': 'sendMessage',
      'chat_id': chatId,
      'input_message_content': {
        '@type': 'inputMessageText',
        'text': {'@type': 'formattedText', 'text': text.trim()}
      },
    });
  }

  void sendReplyMessage(int chatId, String text, int replyId) {
    if (text.trim().isEmpty) return;
    _send({
      '@type': 'sendMessage',
      'chat_id': chatId,
      'reply_to': {
        '@type': 'inputMessageReplyToMessage',
        'message_id': replyId
      },
      'input_message_content': {
        '@type': 'inputMessageText',
        'text': {'@type': 'formattedText', 'text': text.trim()}
      },
    });
  }

  void editTextMessage(int chatId, int msgId, String text) {
    if (text.trim().isEmpty) return;
    _send({
      '@type': 'editMessageText',
      'chat_id': chatId,
      'message_id': msgId,
      'input_message_content': {
        '@type': 'inputMessageText',
        'text': {'@type': 'formattedText', 'text': text.trim()}
      },
    });
  }

  void deleteMessages(int chatId, List<int> ids, {bool revoke = true}) {
    _send({
      '@type': 'deleteMessages',
      'chat_id': chatId,
      'message_ids': ids,
      'revoke': revoke
    });
    activeChatMessages.removeWhere((m) => ids.contains(m['id']));
    notifyListeners();
  }

  void pinMessage(int chatId, int msgId) {
    _send({
      '@type': 'pinChatMessage',
      'chat_id': chatId,
      'message_id': msgId,
      'disable_notification': false,
      'only_for_self': false
    });
    final idx = activeChatMessages.indexWhere((m) => m['id'] == msgId);
    if (idx >= 0) {
      pinnedMessages[chatId] = activeChatMessages[idx];
      notifyListeners();
    }
  }

  void unpinMessage(int chatId, int msgId) {
    _send(
        {'@type': 'unpinChatMessage', 'chat_id': chatId, 'message_id': msgId});
    pinnedMessages[chatId] = null;
    notifyListeners();
  }

  void forwardMessages(int toChatId, int fromChatId, List<int> ids) => _send({
        '@type': 'forwardMessages',
        'chat_id': toChatId,
        'from_chat_id': fromChatId,
        'message_ids': ids,
        'send_copy': false,
        'remove_caption': false
      });

  List<dynamic> getReactionsForMessage(Map<String, dynamic> msg) {
    final key = '${msg['chat_id'] ?? 0}_${msg['id'] ?? 0}';
    final srv =
        msg['interaction_info']?['reactions']?['reactions'] as List<dynamic>?;
    if (srv != null && srv.isNotEmpty) {
      persistentReactions[key] =
          srv.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      return srv;
    }
    return persistentReactions[key] ?? [];
  }

  void toggleReaction(int chatId, int messageId, String emoji, bool isChosen) {
    final key = '${chatId}_$messageId';
    final msgIdx = activeChatMessages.indexWhere((m) => m['id'] == messageId);
    final list = msgIdx >= 0
        ? getReactionsForMessage(activeChatMessages[msgIdx])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList()
        : List<Map<String, dynamic>>.from(persistentReactions[key] ?? []);
    final rIdx = list.indexWhere((r) => r['type']?['emoji'] == emoji);
    if (isChosen) {
      if (rIdx >= 0) {
        final cnt = (list[rIdx]['total_count'] ?? 1) - 1;
        if (cnt <= 0) {
          list.removeAt(rIdx);
        } else {
          list[rIdx]['total_count'] = cnt;
          list[rIdx]['is_chosen'] = false;
        }
      }
    } else {
      if (rIdx >= 0) {
        list[rIdx]['total_count'] = (list[rIdx]['total_count'] ?? 1) + 1;
        list[rIdx]['is_chosen'] = true;
      } else {
        list.add({
          '@type': 'messageReaction',
          'type': {'@type': 'reactionTypeEmoji', 'emoji': emoji},
          'total_count': 1,
          'is_chosen': true,
        });
      }
    }
    persistentReactions[key] = list;
    if (msgIdx >= 0) {
      activeChatMessages[msgIdx]['interaction_info'] = {
        '@type': 'messageInteractionInfo',
        'reactions': {'@type': 'messageReactions', 'reactions': list},
      };
    }
    notifyListeners();
    _send({
      '@type': isChosen ? 'removeMessageReaction' : 'addMessageReaction',
      'chat_id': chatId,
      'message_id': messageId,
      'reaction_type': {'@type': 'reactionTypeEmoji', 'emoji': emoji},
      if (!isChosen) 'is_big': false,
      if (!isChosen) 'update_recent_reactions': true,
    });
  }

  void clearChatHistory(int chatId, {bool revoke = false}) {
    _send({
      '@type': 'deleteChatHistory',
      'chat_id': chatId,
      'remove_from_chat_list': false,
      'revoke': revoke
    });
    if (activeChatId == chatId) {
      activeChatMessages.clear();
      notifyListeners();
    }
  }

  void deleteChat(int chatId) {
    _send({
      '@type': 'deleteChatHistory',
      'chat_id': chatId,
      'remove_from_chat_list': true,
      'revoke': false
    });
    chats.removeWhere((c) => c['id'] == chatId);
    notifyListeners();
  }

  void setChatAutoDelete(int chatId, int ttl) => _send({
        '@type': 'setChatMessageAutoDeleteTime',
        'chat_id': chatId,
        'message_auto_delete_time': ttl
      });

  void toggleChatMute(int chatId, bool mute) => _send({
        '@type': 'setChatNotificationSettings',
        'chat_id': chatId,
        'notification_settings': {
          '@type': 'chatNotificationSettings',
          'use_default_mute_for': false,
          'mute_for': mute ? 2147483647 : 0,
        },
      });

  void requestChatMembers(int chatId) {
    if (membersCache.containsKey(chatId)) return;
    _send({
      '@type': 'searchChatMembers',
      'chat_id': chatId,
      'filter': {'@type': 'chatMembersFilterMembers'},
      'limit': 200,
      '@extra': 'members_$chatId',
    });
  }

  void requestChatAdmins(int chatId) {
    if (adminsCache.containsKey(chatId)) return;
    _send({
      '@type': 'searchChatMembers',
      'chat_id': chatId,
      'filter': {'@type': 'chatMembersFilterAdministrators'},
      'limit': 50,
      '@extra': 'admins_$chatId',
    });
  }

  void requestChatDocuments(int chatId) {
    if (chatDocFiles.containsKey(chatId)) return;
    _send({
      '@type': 'searchChatMessages',
      'chat_id': chatId,
      'query': '',
      'filter': {'@type': 'searchMessagesFilterDocument'},
      'limit': 100,
      '@extra': 'docs_$chatId',
    });
  }

  void requestChatMedia(int chatId) {
    if (chatMediaFiles.containsKey(chatId)) return;
    _send({
      '@type': 'searchChatMessages',
      'chat_id': chatId,
      'query': '',
      'filter': {'@type': 'searchMessagesFilterPhotoAndVideo'},
      'limit': 100,
      '@extra': 'media_$chatId',
    });
  }

  void requestChatLinks(int chatId) {
    if (chatLinkFiles.containsKey(chatId)) return;
    _send({
      '@type': 'searchChatMessages',
      'chat_id': chatId,
      'query': '',
      'filter': {'@type': 'searchMessagesFilterUrl'},
      'limit': 100,
      '@extra': 'links_$chatId',
    });
  }

  void requestChatAudio(int chatId) {
    if (chatAudioFiles.containsKey(chatId)) return;
    _send({
      '@type': 'searchChatMessages',
      'chat_id': chatId,
      'query': '',
      'filter': {'@type': 'searchMessagesFilterAudio'},
      'limit': 100,
      '@extra': 'audio_$chatId',
    });
  }

  /// Опросы чата (вкладка «Опросы» в профиле канала).
  void requestChatPolls(int chatId) {
    if (chatPollFiles.containsKey(chatId)) return;
    _send({
      '@type': 'searchChatMessages',
      'chat_id': chatId,
      'query': '',
      'limit': 100,
      '@extra': 'polls_$chatId',
    });
  }

  /// Истории, опубликованные в профиле чата (вкладка «Публикации»).
  void requestChatStories(int chatId) {
    if (chatStoriesCache.containsKey(chatId)) return;
    // Пустой кэш сразу, чтобы не ретраить при ошибке (например, нет премиума)
    chatStoriesCache[chatId] = [];
    _send({
      '@type': 'getChatPostedToChatPageStories',
      'chat_id': chatId,
      'from_story_id': 0,
      'limit': 20,
      '@extra': 'stories_$chatId',
    });
  }

  /// Повторная загрузка публикаций канала после ошибки.
  void retryChatStories(int chatId) {
    chatStoriesCache.remove(chatId);
    chatStoriesError.remove(chatId);
    requestChatStories(chatId);
  }

  void requestSupergroupFull(int chatId) {
    final chat = chats
        .cast<Map<String, dynamic>?>()
        .firstWhere((c) => c?['id'] == chatId, orElse: () => null);
    final int sgId = (chat?['type']?['supergroup_id'] ?? 0) as int;
    if (sgId <= 0 || supergroupFullCache.containsKey(sgId)) return;
    _send({
      '@type': 'getSupergroupFullInfo',
      'supergroup_id': sgId,
      '@extra': 'sgfull_$chatId'
    });
  }

  void requestUserFullInfo(int userId) {
    if (userId <= 0 || userFullCache.containsKey(userId)) return;
    _send({
      '@type': 'getUserFullInfo',
      'user_id': userId,
      '@extra': 'userfull_$userId'
    });
  }

  /// Возвращает chat_id связанного чата обсуждения (для каналов) или null.
  int? getLinkedChatId(int chatId) {
    final chat = chats
        .cast<Map<String, dynamic>?>()
        .firstWhere((c) => c?['id'] == chatId, orElse: () => null);
    final int sgId = (chat?['type']?['supergroup_id'] ?? 0) as int;
    final int? linked = supergroupFullCache[sgId]?['linked_chat_id'] as int?;
    if (linked == null || linked == 0) return null;
    for (final c in chats) {
      if ((c['type']?['supergroup_id'] ?? -1) == linked) return c['id'] as int;
    }
    return -1000000000000 - linked;
  }

  /// Покинуть канал (или выйти из группы).
  void leaveChat(int chatId) =>
      _send({'@type': 'leaveChat', 'chat_id': chatId});

  /// Убирает чат из списка чатов (например, публичный канал без подписки):
  /// история очищается только локально, на сервере остаётся.
  void removeChatFromList(int chatId) {
    _send({
      '@type': 'deleteChatHistory',
      'chat_id': chatId,
      'remove_from_chat_list': true,
      'revoke': false,
    });
  }

  void setChatTitle(int chatId, String title) {
    if (title.trim().isEmpty) return;
    _send({'@type': 'setChatTitle', 'chat_id': chatId, 'title': title.trim()});
  }

  void setChatDescription(int chatId, String description) => _send({
        '@type': 'setChatDescription',
        'chat_id': chatId,
        'description': description.trim(),
      });

  void updateName(String firstName, String lastName) => _send({
        '@type': 'setName',
        'first_name': firstName.trim(),
        'last_name': lastName.trim(),
      });

  void setBirthdate(int day, int month, int year) => _send({
        '@type': 'setBirthdate',
        'birthdate': {
          '@type': 'birthdate',
          'day': day,
          'month': month,
          'year': year
        },
      });

  void setPersonalChannel(int chatId) => _send({
        '@type': 'setPersonalChat',
        'chat_id': chatId,
      });

  void updateBio(String bio) => _send({'@type': 'setBio', 'bio': bio.trim()});
  void updateUsername(String u) =>
      _send({'@type': 'setUsername', 'username': u.replaceAll('@', '').trim()});
  void setProfilePhoto(String path) => _send({
        '@type': 'setProfilePhoto',
        'photo': {
          '@type': 'inputChatPhotoStatic',
          'photo': {'@type': 'inputFileLocal', 'path': path}
        },
      });

  /// Живая аватарка: короткое видео (до 10 секунд).
  void setProfilePhotoAnimated(String path) => _send({
        '@type': 'setProfilePhoto',
        'photo': {
          '@type': 'inputChatPhotoAnimation',
          'video': {'@type': 'inputFileLocal', 'path': path},
          'main_frame_timestamp': 0.0,
        },
      });

  void loadActiveSessions() => _send({'@type': 'getActiveSessions'});

  void terminateSession(int sessionId) {
    _send({'@type': 'terminateSession', 'session_id': sessionId});
    activeSessions.removeWhere((s) => s['id'] == sessionId);
    notifyListeners();
  }

  void terminateAllOtherSessions() {
    _send({'@type': 'terminateAllOtherSessions'});
    activeSessions.removeWhere((s) => s['is_current'] != true);
    notifyListeners();
  }

  void setInactiveSessionTtl(int days) {
    inactiveSessionTtlDays = days;
    _send(
        {'@type': 'setInactiveSessionTtl', 'inactive_session_ttl_days': days});
    notifyListeners();
  }

  void loadPrivacySettings() {
    _send({'@type': 'getAccountTtl'});
    for (final k in [
      'userPrivacySettingShowPhoneNumber',
      'userPrivacySettingShowStatus',
      'userPrivacySettingShowProfilePhoto',
      'userPrivacySettingShowLinkInForwardedMessages',
      'userPrivacySettingAllowCalls',
      'userPrivacySettingAllowChatInvites',
      'userPrivacySettingShowBirthdate',
      'userPrivacySettingShowBio',
    ]) {
      _lastPrivacyKey = k;
      _send({
        '@type': 'getUserPrivacySettingRules',
        'setting': {'@type': k}
      });
    }
  }

  void setPrivacyRule(String settingType, String mode) {
    privacyRules[settingType] = mode;
    final ruleType = mode == 'Все'
        ? 'userPrivacySettingRuleAllowAll'
        : (mode == 'Контакты'
            ? 'userPrivacySettingRuleAllowContacts'
            : 'userPrivacySettingRuleRestrictAll');
    _send({
      '@type': 'setUserPrivacySettingRules',
      'setting': {'@type': settingType},
      'rules': {
        '@type': 'userPrivacySettingRules',
        'rules': [
          {'@type': ruleType}
        ],
      },
    });
    notifyListeners();
  }

  void setAccountTtl(int days) {
    accountTtlDays = days;
    _send({
      '@type': 'setAccountTtl',
      'ttl': {'@type': 'accountTtl', 'days': days}
    });
    notifyListeners();
  }

  void createNewChatFolder(String title, List<int> includedChatIds,
      {bool contacts = false,
      bool groups = false,
      bool channels = false,
      bool bots = false}) {
    _send({
      '@type': 'createChatFolder',
      'folder': {
        '@type': 'chatFolder',
        'title': title.trim(),
        'included_chat_ids': includedChatIds,
        'excluded_chat_ids': <int>[],
        'pinned_chat_ids': <int>[],
        'exclude_muted': false,
        'exclude_read': false,
        'exclude_archived': false,
        'include_contacts': contacts,
        'include_non_contacts': false,
        'include_bots': bots,
        'include_groups': groups,
        'include_channels': channels,
      },
    });
  }

  void deleteChatFolderById(int folderId) {
    _send({
      '@type': 'deleteChatFolder',
      'chat_folder_id': folderId,
      'leave_chat_ids': <int>[]
    });
    chatFolders.removeWhere((f) => f['id'] == folderId);
    if (selectedFolderId == folderId) selectedFolderId = 0;
    notifyListeners();
  }

  void reorderFolders(List<int> folderIds) {
    _send({
      '@type': 'reorderChatFolders',
      'chat_folder_ids': folderIds,
      'main_chat_list_position': 0
    });
  }

  void sendPhotoMessage(int chatId, String path, String cap) => _send({
        '@type': 'sendMessage',
        'chat_id': chatId,
        'input_message_content': {
          '@type': 'inputMessagePhoto',
          'photo': {'@type': 'inputFileLocal', 'path': path},
          'caption': {'@type': 'formattedText', 'text': cap},
        },
      });

  // Загружаем установленные наборы стикеров (обычные и анимированные) и сохранённые GIF
  void loadStickerSets() {
    // Надёжная схема для любой версии TDLib: сначала список id наборов
    // (getInstalledStickerSets -> stickerSetIds), затем каждый набор
    // целиком через getStickerSet. GIF берутся из getSavedAnimations.
    _send({
      '@type': 'getInstalledStickerSets',
      'sticker_type': {'@type': 'stickerTypeRegular'}
    });
    _send({
      '@type': 'getInstalledStickerSets',
      'sticker_type': {'@type': 'stickerTypeAnimated'}
    });
    _send({'@type': 'getSavedAnimations'});
  }

  // Добираем наборы, у которых ещё нет стикеров (не больше 40 за раз)
  void _loadMissingStickerSets() {
    int requested = 0;
    for (final st in stickerSets) {
      if (st['stickers'] != null) continue;
      final int sid = _int64Of(st['id']);
      if (sid <= 0) continue;
      if (requested >= 40) break;
      _send({'@type': 'getStickerSet', 'set_id': sid});
      requested++;
    }
  }

  /// Безопасное чтение int64/int53: TDLib присылает такие числа строками.
  int _int64Of(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  // ===== Сохранить в Избранное (Saved Messages) =====
  void saveToSavedMessages(int fromChatId, int messageId) {
    final int meId = (currentUser?['id'] ?? 0) as int;
    if (selfChatId != null && selfChatId! > 0) {
      forwardMessages(selfChatId!, fromChatId, [messageId]);
      return;
    }
    if (meId > 0) {
      _pendingSaved = {'from': fromChatId, 'mid': messageId};
      _send({
        '@type': 'createPrivateChat',
        'user_id': meId,
        'force': true,
        '@extra': 'selfchat'
      });
      return;
    }
    _send({'@type': 'getMe'});
  }

  // ===== Серверный поиск по всему чату =====
  void searchChatMessages(int chatId, String query) {
    if (query.trim().isEmpty) return;
    _send({
      '@type': 'searchChatMessages',
      'chat_id': chatId,
      'query': query,
      'limit': 40,
      '@extra': 'srch'
    });
  }

  void clearSearchResults() {
    if (searchResults.isEmpty) return;
    searchResults = [];
    notifyListeners();
  }

  // ===== Чаты: закрепление, звук, архив =====
  void toggleChatPinned(int chatId, bool pinned) {
    if (pinned) {
      pinnedChatIds.add(chatId);
    } else {
      pinnedChatIds.remove(chatId);
    }
    _send({
      '@type': 'toggleChatIsPinned',
      'chat_id': chatId,
      'is_pinned': pinned,
      'chat_list': {'@type': 'chatListMain'}
    });
    notifyListeners();
  }

  void setChatMuted(int chatId, bool muted) => _send({
        '@type': 'setChatNotificationSettings',
        'chat_id': chatId,
        'notification_settings': {
          '@type': 'chatNotificationSettings',
          'use_default_mute_for': false,
          'mute_for': muted ? -1 : 0,
          'use_default_sound': true,
          'use_default_show_preview': true,
          'use_default_disable_pinned_message_notifications': true,
          'use_default_disable_mention_notifications': true,
        },
      });

  // ===== Блокировка пользователя (чёрный список) =====
  void setMessageSenderBlocked(int userId, bool blocked) {
    _send({
      '@type': 'setMessageSenderBlockList',
      'message_sender': {'@type': 'messageSenderUser', 'user_id': userId},
      'block_list': blocked ? {'@type': 'blockListMain'} : null,
    });
  }

  // ===== Контакты: редактировать / удалить =====
  void editContact(
      String firstName, String lastName, String phone, int userId) {
    _send({
      '@type': 'addContact',
      'contact': {
        '@type': 'contact',
        'phone_number': phone.startsWith('+') ? phone : '+$phone',
        'first_name': firstName,
        'last_name': lastName,
        'vcard': '',
        'user_id': userId
      },
      'share_phone_number': false
    });
  }

  void removeContact(int userId) {
    _send({
      '@type': 'removeContacts',
      'user_ids': [userId]
    });
  }

  // ===== Фото профиля пользователя =====
  void requestUserProfilePhotos(int userId) {
    if (userId <= 0) return;
    if (profilePhotosCache.containsKey(userId)) {
      notifyListeners();
      return;
    }
    _send({
      '@type': 'getUserProfilePhotos',
      'user_id': userId,
      'offset': 0,
      'limit': 30,
      '@extra': 'pphot_$userId'
    });
  }

  // ===== Альбом фотографий (группировка в одном сообщении) =====
  void sendPhotoAlbum(int chatId, List<String> paths, String caption) {
    if (paths.isEmpty) return;
    if (paths.length == 1) {
      sendPhotoMessage(chatId, paths.first, caption);
      return;
    }
    _send({
      '@type': 'sendMessageAlbum',
      'chat_id': chatId,
      'message_thread_id': 0,
      'input_message_contents': [
        for (final p in paths)
          {
            '@type': 'inputMessagePhoto',
            'photo': {'@type': 'inputFileLocal', 'path': p},
            'caption': {
              '@type': 'formattedText',
              'text': p == paths.first ? caption : ''
            },
          }
      ]
    });
  }

  void setChatArchived(int chatId, bool archived) {
    if (archived) {
      archivedChatIds.add(chatId);
    } else {
      archivedChatIds.remove(chatId);
    }
    _send(archived
        ? {
            '@type': 'addChatToList',
            'chat_id': chatId,
            'chat_list': {'@type': 'chatListArchive'}
          }
        : {
            '@type': 'removeChatFromList',
            'chat_id': chatId,
            'chat_list': {'@type': 'chatListArchive'}
          });
    notifyListeners();
  }

  // ===== Создание групп и каналов =====
  void createNewGroup(List<int> userIds, String title) => _send(
      {'@type': 'createNewBasicGroup', 'user_ids': userIds, 'title': title});

  void createNewChannel(String title, {bool isChannel = true}) => _send({
        '@type': 'createNewSupergroup',
        'title': title,
        'is_channel': isChannel,
        'is_megagroup': !isChannel,
        'for_import': false
      });

  // ===== Редактирование подписи фото =====
  void editMessageCaption(int chatId, int msgId, String caption) => _send({
        '@type': 'editMessageCaption',
        'chat_id': chatId,
        'message_id': msgId,
        'caption': {'@type': 'formattedText', 'text': caption},
      });

  // ===== Докачка истории при скролле =====
  void loadOlderMessages() {
    final chatId = activeChatId;
    if (chatId == null || activeChatMessages.isEmpty) return;
    final int oldestId = activeChatMessages.last['id'] as int;
    if (oldestId <= 0 || oldestId == _lastRequestedOldestMsgId) return;
    _lastRequestedOldestMsgId = oldestId;
    _send({
      '@type': 'getChatHistory',
      'chat_id': chatId,
      'from_message_id': oldestId,
      'offset': 0,
      'limit': 50,
      'only_local': false
    });
  }

  void sendStickerMessage(int chatId, String remoteId) => _send({
        '@type': 'sendMessage',
        'chat_id': chatId,
        'input_message_content': {
          '@type': 'inputMessageSticker',
          'sticker': {'@type': 'inputFileRemote', 'id': remoteId},
          'width': 512,
          'height': 512,
        },
      });

  void sendAnimationMessage(int chatId, String remoteId) => _send({
        '@type': 'sendMessage',
        'chat_id': chatId,
        'input_message_content': {
          '@type': 'inputMessageAnimation',
          'animation': {'@type': 'inputFileRemote', 'id': remoteId},
        },
      });

  void sendVoiceMessage(int chatId, String path, int dur, {int? replyToId}) =>
      _send({
        '@type': 'sendMessage',
        'chat_id': chatId,
        if (replyToId != null)
          'reply_to': {
            '@type': 'inputMessageReplyToMessage',
            'message_id': replyToId
          },
        'input_message_content': {
          '@type': 'inputMessageVoiceNote',
          'voice_note': {'@type': 'inputFileLocal', 'path': path},
          'duration': dur > 0 ? dur : 1,
        },
      });

  void sendVideoNoteMessage(int chatId, String path, int dur,
          {int? replyToId}) =>
      _send({
        '@type': 'sendMessage',
        'chat_id': chatId,
        if (replyToId != null)
          'reply_to': {
            '@type': 'inputMessageReplyToMessage',
            'message_id': replyToId
          },
        'input_message_content': {
          '@type': 'inputMessageVideo',
          'video': {'@type': 'inputFileLocal', 'path': path},
          'duration': dur > 0 ? dur : 3,
          'width': 480,
          'height': 480,
          'supports_streaming': true,
        },
      });
  void sendDocumentMessage(int chatId, String path, String fileName) => _send({
        '@type': 'sendMessage',
        'chat_id': chatId,
        'input_message_content': {
          '@type': 'inputMessageDocument',
          'document': {'@type': 'inputFileLocal', 'path': path},
          'caption': {'@type': 'formattedText', 'text': ''},
        },
      });

  void sendAudioMessage(int chatId, String path, String title) => _send({
        '@type': 'sendMessage',
        'chat_id': chatId,
        'input_message_content': {
          '@type': 'inputMessageAudio',
          'audio': {'@type': 'inputFileLocal', 'path': path},
          'caption': {'@type': 'formattedText', 'text': ''},
        },
      });

  void sendLocationMessage(int chatId, double latitude, double longitude) =>
      _send({
        '@type': 'sendMessage',
        'chat_id': chatId,
        'input_message_content': {
          '@type': 'inputMessageLocation',
          'location': {
            '@type': 'location',
            'latitude': latitude,
            'longitude': longitude
          },
        },
      });

  void sendContactMessage(
          int chatId, String phone, String firstName, String lastName) =>
      _send({
        '@type': 'sendMessage',
        'chat_id': chatId,
        'input_message_content': {
          '@type': 'inputMessageContact',
          'contact': {
            '@type': 'contact',
            'phone_number': phone,
            'first_name': firstName,
            'last_name': lastName,
          },
        },
      });

  void sendPollMessage(int chatId, String question, List<String> options) {
    if (question.trim().isEmpty || options.isEmpty) return;
    _send({
      '@type': 'sendMessage',
      'chat_id': chatId,
      'input_message_content': {
        '@type': 'inputMessagePoll',
        'question': {'@type': 'formattedText', 'text': question.trim()},
        'options': [
          for (final o in options)
            if (o.trim().isNotEmpty)
              {
                '@type': 'pollOption',
                'text': {'@type': 'formattedText', 'text': o.trim()}
              }
        ],
        'type': {'@type': 'pollTypeRegular'},
        'is_anonymous': true,
      },
    });
  }

  // ===== Качество отправки фото =====
  // 0 = исходное; 2560 / 1600 / 1280 = максимальная сторона в пикселях
  int photoSendMaxSide = 2560;

  Future<void> setPhotoSendMaxSide(int v) async {
    photoSendMaxSide = v;
    notifyListeners();
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = io.File('${dir.path}/volna_send_quality.json');
      await f.writeAsString(jsonEncode({'max_side': v}));
    } catch (_) {}
  }

  Future<void> _loadPhotoQuality() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = io.File('${dir.path}/volna_send_quality.json');
      if (await f.exists()) {
        final d = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        photoSendMaxSide = (d['max_side'] as num?)?.toInt() ?? 2560;
      }
    } catch (_) {}
  }

  /// Сжимает фото перед отправкой по настройке качества.
  /// Возвращает путь к сжатому файлу или исходный путь при ошибке.
  Future<String> preparePhotoForSend(String path) async {
    final maxSide = photoSendMaxSide;
    if (maxSide <= 0) return path;
    try {
      final dir = await getTemporaryDirectory();
      final out =
          '${dir.path}/volna_send_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final ok = await FlutterImageCompress.compressAndGetFile(path, out,
          quality: 88,
          minWidth: maxSide,
          minHeight: maxSide,
          keepExif: true,
          format: CompressFormat.jpeg);
      return ok?.path ?? path;
    } catch (_) {
      return path;
    }
  }

  // ===== Черновики сообщений (через TDLib — синхронизируются между устройствами) =====
  final Map<int, String> drafts = {};

  void saveDraft(int chatId, String text) {
    if (chatId == 0) return;
    drafts[chatId] = text;
    _send({
      '@type': 'setChatDraftMessage',
      'chat_id': chatId,
      'message_thread_id': 0,
      'draft': text.trim().isEmpty
          ? null
          : {
              '@type': 'inputMessageText',
              'text': {'@type': 'formattedText', 'text': text},
            },
    });
  }

  String draftText(int chatId) {
    final v = drafts[chatId];
    return v is String ? v : '';
  }

  // ===== Таймер автоудаления сообщений чата =====
  void setAutoDeleteTime(int chatId, int seconds) {
    _send({
      '@type': 'setChatMessageAutoDeleteTime',
      'chat_id': chatId,
      'message_auto_delete_time': seconds,
    });
  }

  int autoDeleteTimeOf(int chatId) {
    final chat = chats
        .cast<Map<String, dynamic>?>()
        .firstWhere((c) => c?['id'] == chatId, orElse: () => null);
    return _int64Of(chat?['message_auto_delete_time']);
  }

  // ===== Очистка кэша (TDLib optimizeStorage) =====
  int storageCleanedBytes = -1; // -1 = очистка не запускалась
  bool storageCleaning = false;

  void optimizeStorage() {
    if (storageCleaning) return;
    storageCleaning = true;
    storageCleanedBytes = -1;
    notifyListeners();
    // Подстраховка: если TDLib не ответит за 20 секунд — снимаем флаг
    Timer(const Duration(seconds: 20), () {
      if (storageCleaning) {
        storageCleaning = false;
        notifyListeners();
      }
    });
    _send({
      '@type': 'optimizeStorage',
      'by_chat': [],
      'by_type': [],
      'chat_ids': [],
      'exclude_chat_ids': [],
      'return_deleted_file_statistics': false,
      'return_file_statistics': false,
    });
  }

  // ===== «В Волне с …»: локальная дата первого знакомства =====
  final Map<int, String> userFirstSeen = {};
  bool _firstSeenLoaded = false;

  Future<void> _loadFirstSeen() async {
    if (_firstSeenLoaded) return;
    _firstSeenLoaded = true;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = io.File('${dir.path}/volna_first_seen.json');
      if (await f.exists()) {
        final d = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        d.forEach((k, v) {
          final id = int.tryParse(k);
          if (id != null && id > 0) userFirstSeen[id] = v.toString();
        });
      }
    } catch (_) {}
  }

  Future<void> _markFirstSeen(int uid) async {
    if (uid <= 0 || userFirstSeen.containsKey(uid)) return;
    await _loadFirstSeen();
    if (userFirstSeen.containsKey(uid)) return;
    final now = DateTime.now();
    final s =
        '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}';
    userFirstSeen[uid] = s;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = io.File('${dir.path}/volna_first_seen.json');
      await f.writeAsString(
          jsonEncode(userFirstSeen.map((k, v) => MapEntry(k.toString(), v))));
    } catch (_) {}
    notifyListeners();
  }

  String firstSeenDate(int uid) {
    if (uid <= 0) return '';
    return userFirstSeen[uid] ?? '';
  }

  Map<String, dynamic>? getReplyTarget(Map<String, dynamic> msg) {
    final rId =
        msg['reply_to']?['message_id'] ?? msg['reply_to_message_id'] ?? 0;
    if (rId == 0) return null;
    return activeChatMessages.cast<Map<String, dynamic>?>().firstWhere(
          (m) => m?['id'] == rId,
          orElse: () => null,
        );
  }
}