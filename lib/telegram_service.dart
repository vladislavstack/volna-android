
  static const int apiId = 28924286;
  static const String apiHash = '45134d88df44dcd9b5969dd50408f42c';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:handy_tdlib_next/handy_tdlib_next.dart';
import 'package:path_provider/path_provider.dart';

class TelegramService extends ChangeNotifier {
  static const int apiId = 12345678;
  static const String apiHash = 'вставьте_ваш_api_hash_сюда';

  int? _clientId;
  Timer? _pollingTimer;

  String authState = 'loading';
  String connectionStatus = 'connecting';
  String? errorMessage;
  String? emailPattern;

  Map<String, dynamic>? currentUser;
  List<Map<String, dynamic>> chats = [];
  final Map<int, Map<String, dynamic>> usersCache = {};
  final Set<int> _requestedUsers = {};
  List<int> contactUserIds = [];
  List<Map<String, dynamic>> stickerSets = [];
  List<Map<String, dynamic>> savedAnimations = [];

  int? activeChatId;
  List<Map<String, dynamic>> activeChatMessages = [];

  final Map<int, int> lastReadOutboxIds = {};
  final Map<int, String> downloadedFiles = {};
  final Set<int> _downloadingIds = {};
  final Map<String, List<Map<String, dynamic>>> persistentReactions = {};

  Completer<Map<String, dynamic>>? _pendingChatCompleter;

  Future<void> init() async {
    if (apiId == 12345678 || apiHash.contains('вставьте')) {
      authState = 'wait_phone';
      errorMessage = 'Впишите свои apiId и apiHash в lib/telegram_service.dart';
      notifyListeners();
      return;
    }

    try {
      await TdPlugin.initialize();
      _clientId = TdPlugin.instance.tdCreateClientId();
      TdPlugin.instance.tdExecute(jsonEncode({'@type': 'setLogVerbosityLevel', 'new_verbosity_level': 1}));

      _pollingTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (_clientId == null) return;
        for (int i = 0; i < 15; i++) {
          final raw = TdPlugin.instance.tdReceive(0.0);
          if (raw == null || raw.isEmpty) break;
          _handleUpdate(jsonDecode(raw) as Map<String, dynamic>);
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
    if (_clientId != null) TdPlugin.instance.tdSend(_clientId!, jsonEncode(req));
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
    final first = u['first_name']?.toString() ?? '';
    final last = u['last_name']?.toString() ?? '';
    return '$first $last'.trim();
  }

  String getChatSubtitle(Map<String, dynamic>? chat) {
    if (chat == null) return '';
    final type = chat['type'] as Map<String, dynamic>?;
    final typeName = type?['@type']?.toString() ?? '';

    if (typeName == 'chatTypePrivate') {
      final int userId = type?['user_id'] ?? 0;
      final user = usersCache[userId];
      if (user == null) {
        if (userId > 0 && !_requestedUsers.contains(userId)) {
          _requestedUsers.add(userId);
          _send({'@type': 'getUser', 'user_id': userId});
        }
        return 'в сети';
      }
      final status = user['status'] as Map<String, dynamic>?;
      final stType = status?['@type']?.toString() ?? '';
      if (stType == 'userStatusOnline') return 'в сети';
      if (stType == 'userStatusRecently') return 'был(а) недавно';
      if (stType == 'userStatusOffline') {
        final int wasOnline = status?['was_online'] ?? 0;
        if (wasOnline > 0) {
          final dt = DateTime.fromMillisecondsSinceEpoch(wasOnline * 1000);
          final hh = dt.hour.toString().padLeft(2, '0');
          final mm = dt.minute.toString().padLeft(2, '0');
          return 'был(а) в $hh:$mm';
        }
      }
      return 'был(а) недавно';
    } else if (typeName == 'chatTypeSupergroup') {
      return type?['is_channel'] == true ? 'канал' : 'группа';
    } else if (typeName == 'chatTypeBasicGroup') {
      return 'группа';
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
    if (downloadedFiles.containsKey(id)) {
      return downloadedFiles[id];
    }
    if (id > 0 && !_downloadingIds.contains(id)) {
      _downloadingIds.add(id);
      _send({'@type': 'downloadFile', 'file_id': id, 'priority': 16, 'offset': 0, 'limit': 0, 'synchronous': false});
    }
    return null;
  }

  void _sortChats() {
    chats.sort((a, b) {
      final posA = (a['positions'] as List<dynamic>? ?? []);
      final posB = (b['positions'] as List<dynamic>? ?? []);
      final orderA = posA.isNotEmpty ? (posA.first['order']?.toString() ?? '0') : '0';
      final orderB = posB.isNotEmpty ? (posB.first['order']?.toString() ?? '0') : '0';
      if (orderA.length != orderB.length) {
        return orderB.length.compareTo(orderA.length);
      }
      return orderB.compareTo(orderA);
    });
  }

  Future<void> _handleUpdate(Map<String, dynamic> u) async {
    final type = u['@type'];

    if (type == 'updateConnectionState') {
      final st = u['state']?['@type'];
      if (st == 'connectionStateWaitingForNetwork') {
        connectionStatus = 'waiting_network';
      } else if (st == 'connectionStateConnecting' || st == 'connectionStateConnectingToProxy') {
        connectionStatus = 'connecting';
      } else if (st == 'connectionStateUpdating') {
        connectionStatus = 'updating';
      } else if (st == 'connectionStateReady') {
        connectionStatus = 'ready';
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
          'use_message_database': true,
          'api_id': apiId,
          'api_hash': apiHash,
          'system_language_code': 'ru',
          'device_model': Platform.operatingSystem,
          'application_version': '1.1.0',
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
        notifyListeners();
      } else if (stType == 'authorizationStateWaitPassword') {
        authState = 'wait_password';
        notifyListeners();
      } else if (stType == 'authorizationStateReady') {
        authState = 'ready';
        notifyListeners();
        loadChats();
        loadMeAndContacts();
      } else if (stType == 'authorizationStateClosed') {
        chats.clear();
        contactUserIds.clear();
        currentUser = null;
        authState = 'loading';
        notifyListeners();
        await init();
      }
    } else if (type == 'updateUser') {
      final user = u['user'] as Map<String, dynamic>;
      usersCache[user['id'] as int] = user;
      if (currentUser != null && user['id'] == currentUser!['id']) {
        currentUser = user;
      }
      notifyListeners();
    } else if (type == 'user') {
      currentUser = u;
      usersCache[u['id'] as int] = u;
      notifyListeners();
    } else if (type == 'users') {
      final List<dynamic> ids = u['user_ids'] ?? [];
      contactUserIds = ids.map((e) => e as int).toList();
      for (final id in contactUserIds) {
        _send({'@type': 'getUser', 'user_id': id});
      }
      notifyListeners();
    } else if (type == 'stickerSets') {
      final List<dynamic> sets = u['sets'] ?? [];
      stickerSets = sets.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      for (final s in stickerSets.take(6)) {
        _send({'@type': 'getStickerSet', 'set_id': s['id']});
      }
      notifyListeners();
    } else if (type == 'stickerSet') {
      final int setId = u['id'] ?? 0;
      final idx = stickerSets.indexWhere((s) => s['id'] == setId);
      if (idx >= 0) {
        stickerSets[idx]['stickers'] = u['stickers'];
        notifyListeners();
      }
    } else if (type == 'animations') {
      final List<dynamic> anims = u['animations'] ?? [];
      savedAnimations = anims.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      notifyListeners();
    } else if (type == 'updateFile') {
      final file = u['file'] as Map<String, dynamic>?;
      if (file != null && file['local']?['is_downloading_completed'] == true) {
        final int id = file['id'] ?? 0;
        final String path = file['local']?['path']?.toString() ?? '';
        if (path.isNotEmpty) {
          downloadedFiles[id] = path;
          _downloadingIds.remove(id);
          notifyListeners();
        }
      }
    } else if (type == 'updateNewChat') {
      final chat = u['chat'] as Map<String, dynamic>;
      final int chatId = chat['id'] as int;
      if (chat['last_read_outbox_message_id'] != null) {
        lastReadOutboxIds[chatId] = chat['last_read_outbox_message_id'] as int;
      }
      final idx = chats.indexWhere((c) => c['id'] == chatId);
      if (idx >= 0) {
        chats[idx] = chat;
      } else {
        chats.add(chat);
    }
    notifyListeners();

    final reqType = isChosen ? 'removeMessageReaction' : 'addMessageReaction';
    _send({
      '@type': reqType,
      'chat_id': chatId,
      'message_id': messageId,
      'reaction_type': {'@type': 'reactionTypeEmoji', 'emoji': emoji},
      if (!isChosen) 'is_big': false,
      if (!isChosen) 'update_recent_reactions': true,
    });
  }

  void clearChatHistory(int chatId, {bool revoke = false}) {
    _send({'@type': 'deleteChatHistory', 'chat_id': chatId, 'remove_from_chat_list': false, 'revoke': revoke});
    if (activeChatId == chatId) {
      activeChatMessages.clear();
      notifyListeners();
    }
  }

  void deleteChat(int chatId) {
    _send({'@type': 'deleteChatHistory', 'chat_id': chatId, 'remove_from_chat_list': true, 'revoke': false});
    chats.removeWhere((c) => c['id'] == chatId);
    notifyListeners();
  }

  void setChatAutoDelete(int chatId, int ttlSeconds) {
    _send({'@type': 'setChatMessageAutoDeleteTime', 'chat_id': chatId, 'message_auto_delete_time': ttlSeconds});
  }

  void toggleChatMute(int chatId, bool mute) {
    _send({
      '@type': 'setChatNotificationSettings',
      'chat_id': chatId,
      'notification_settings': {
        '@type': 'chatNotificationSettings',
        'use_default_mute_for': false,
        'mute_for': mute ? 2147483647 : 0,
      },
    });
  }

  void updateBio(String newBio) {
    _send({'@type': 'setBio', 'bio': newBio.trim()});
  }

  void updateUsername(String newUsername) {
    _send({'@type': 'setUsername', 'username': newUsername.replaceAll('@', '').trim()});
  }

  void setProfilePhoto(String filePath) {
    _send({
      '@type': 'setProfilePhoto',
      'photo': {'@type': 'inputChatPhotoStatic', 'photo': {'@type': 'inputFileLocal', 'path': filePath}},
    });
  }

  void sendPhotoMessage(int chatId, String filePath, String caption) {
    _send({
      '@type': 'sendMessage',
      'chat_id': chatId,
      'input_message_content': {
        '@type': 'inputMessagePhoto',
        'photo': {'@type': 'inputFileLocal', 'path': filePath},
        'caption': {'@type': 'formattedText', 'text': caption},
      },
    });
  }

  void sendStickerMessage(int chatId, String remoteFileId) {
    _send({
      '@type': 'sendMessage',
      'chat_id': chatId,
      'input_message_content': {
        '@type': 'inputMessageSticker',
        'sticker': {'@type': 'inputFileRemote', 'id': remoteFileId},
        'width': 512,
        'height': 512,
      },
    });
  }

  void sendAnimationMessage(int chatId, String remoteFileId) {
    _send({
      '@type': 'sendMessage',
      'chat_id': chatId,
      'input_message_content': {
        '@type': 'inputMessageAnimation',
        'animation': {'@type': 'inputFileRemote', 'id': remoteFileId},
      },
    });
  }

  void sendVoiceMessage(int chatId, String filePath, int durationSec) {
    _send({
      '@type': 'sendMessage',
      'chat_id': chatId,
      'input_message_content': {
        '@type': 'inputMessageVoiceNote',
        'voice_note': {'@type': 'inputFileLocal', 'path': filePath},
        'duration': durationSec > 0 ? durationSec : 1,
      },
    });
  }

  void sendVideoNoteMessage(int chatId, String filePath, int durationSec) {
    _send({
      '@type': 'sendMessage',
      'chat_id': chatId,
      'input_message_content': {
        '@type': 'inputMessageVideoNote',
        'video_note': {'@type': 'inputFileLocal', 'path': filePath},
        'duration': durationSec > 0 ? durationSec : 1,
        'length': 384,
      },
    });
  }
}
