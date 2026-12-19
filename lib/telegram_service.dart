import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:handy_tdlib_next/handy_tdlib_next.dart';
import 'package:path_provider/path_provider.dart';

class TelegramService extends ChangeNotifier {
  static const int apiId = 28924286;
  static const String apiHash = '45134d88df44dcd9b5969dd50408f42c';

  int? _clientId;
  Timer? _pollingTimer;

  String authState = 'loading';
  String? errorMessage;
  String? emailPattern;
  List<Map<String, dynamic>> chats = [];
  int? activeChatId;
  List<Map<String, dynamic>> activeChatMessages = [];

  // ID последнего прочитанного собеседником сообщения для каждого чата
  final Map<int, int> lastReadOutboxIds = {};
  final Map<int, String> downloadedFiles = {};
  final Set<int> _downloadingIds = {};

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

  Future<void> _handleUpdate(Map<String, dynamic> u) async {
    final type = u['@type'];
    if (type == 'updateAuthorizationState') {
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
          'application_version': '1.0.0',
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
      }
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
    } else if (type == 'updateChatReadOutbox') {
      final int chatId = u['chat_id'] as int;
      final int lastReadId = u['last_read_outbox_message_id'] as int;
      lastReadOutboxIds[chatId] = lastReadId;
      notifyListeners();
    } else if (type == 'messages') {
      for (var m in (u['messages'] ?? [])) {
        final msg = m as Map<String, dynamic>;
        if (msg['chat_id'] == activeChatId && !activeChatMessages.any((x) => x['id'] == msg['id'])) {
          activeChatMessages.add(msg);
        }
      }
      activeChatMessages.sort((a, b) => (b['date'] as int).compareTo(a['date'] as int));
      notifyListeners();
    } else if (type == 'updateNewMessage') {
      final msg = u['message'] as Map<String, dynamic>;
      if (msg['chat_id'] == activeChatId) {
        activeChatMessages.insert(0, msg);
        notifyListeners();
      }
    } else if (type == 'updateMessageSendSucceeded') {
      final oldId = u['old_message_id'];
      final newMsg = u['message'] as Map<String, dynamic>;
      final idx = activeChatMessages.indexWhere((m) => m['id'] == oldId);
      if (idx >= 0) {
        activeChatMessages[idx] = newMsg;
        notifyListeners();
      }
    } else if (type == 'error') {
      errorMessage = u['message']?.toString();
      notifyListeners();
    }
  }

  void sendPhoneNumber(String phone) {
    errorMessage = null;
    notifyListeners();
    _send({'@type': 'setAuthenticationPhoneNumber', 'phone_number': phone.trim()});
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

  void loadChats() => _send({'@type': 'loadChats', 'limit': 30});

  void openChat(int chatId) {
    activeChatId = chatId;
    activeChatMessages = [];
    notifyListeners();
    _send({'@type': 'openChat', 'chat_id': chatId});
    _send({'@type': 'getChatHistory', 'chat_id': chatId, 'from_message_id': 0, 'offset': 0, 'limit': 50, 'only_local': false});
  }

  void closeChat() {
    if (activeChatId != null) {
      _send({'@type': 'closeChat', 'chat_id': activeChatId});
      activeChatId = null;
    }
  }

  void sendTextMessage(int chatId, String text) {
    if (text.trim().isEmpty) return;
    _send({
      '@type': 'sendMessage',
      'chat_id': chatId,
      'input_message_content': {'@type': 'inputMessageText', 'text': {'@type': 'formattedText', 'text': text.trim()}},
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
}