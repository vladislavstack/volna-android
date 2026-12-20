import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'telegram_service.dart';

@pragma('vm:entry-point')
void onBackgroundNotificationAction(NotificationResponse response) {
  NotificationService.handleActionStatic(response);
}

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static TelegramService? _tgService;
  static bool _initialized = false;

  static final Map<int, List<Message>> _chatMessages = {};

  static Future<void> init(TelegramService tgService) async {
    _tgService = tgService;
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidInit);

      await _plugin.initialize(
        initSettings,
        onDidReceiveNotificationResponse: handleActionStatic,
        onDidReceiveBackgroundNotificationResponse: onBackgroundNotificationAction,
      );
      _initialized = true;

      // Запускаем тихий фоновый сервис, чтобы Android не убивал TDLib при сворачивании приложения
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.requestNotificationsPermission();
      await androidImpl?.startForegroundService(
        1001,
        'Volna',
        'Подключение к сети Volna',
        notificationDetails: const AndroidNotificationDetails(
          'volna_bg_service',
          'Фоновая работа Volna',
          channelDescription: 'Поддержание связи для мгновенных уведомлений',
          importance: Importance.min,
          priority: Priority.min,
          ongoing: true,
          showWhen: false,
        ),
      );
    } catch (e) {
      debugPrint('NotificationService init error: $e');
    }
  }

  static void handleActionStatic(NotificationResponse response) {
    final String? payload = response.payload;
    if (payload == null || !payload.contains(':')) return;
    final parts = payload.split(':');
    final int chatId = int.tryParse(parts[0]) ?? 0;
    final int msgId = int.tryParse(parts[1]) ?? 0;
    if (chatId == 0) return;

    if (response.actionId == 'mark_read') {
      _chatMessages.remove(chatId);
      _plugin.cancel(chatId.hashCode);
      _tgService?.markChatAsRead(chatId, msgId);
    } else if (response.actionId == 'reply_action') {
      final replyText = response.input?.trim() ?? '';
      if (replyText.isNotEmpty) {
        _chatMessages.remove(chatId);
        _plugin.cancel(chatId.hashCode);
        _tgService?.markChatAsRead(chatId, msgId);
        _tgService?.sendTextMessage(chatId, replyText);
      }
    }
  }

  // ТОЧНЫЙ СТИЛЬ КАК НА СКРИНШОТЕ: КРУГЛАЯ АВАТАРКА + ИМЯ + ВРЕМЯ + СПИСОК СООБЩЕНИЙ + РАЗВОРАЧИВАНИЕ
  static Future<void> showNewMessageNotification({
    required int chatId,
    required int messageId,
    required String senderTitle,
    required String messageText,
    String? avatarPath,
  }) async {
    if (!_initialized) return;
    try {
      final bool hasAvatar = avatarPath != null && avatarPath.isNotEmpty && File(avatarPath).existsSync();
      final sender = Person(
        name: senderTitle,
        key: 'user_$chatId',
        icon: hasAvatar ? BitmapFilePathAndroidIcon(avatarPath) : null,
      );

      final list = _chatMessages.putIfAbsent(chatId, () => []);
      list.add(Message(messageText, DateTime.now(), sender));
      if (list.length > 8) list.removeAt(0);

      final messagingStyle = MessagingStyleInformation(
        const Person(name: 'Вы', key: 'me'),
        conversationTitle: list.length > 1 ? senderTitle : null,
        groupConversation: false,
        messages: list,
      );

      final androidDetails = AndroidNotificationDetails(
        'volna_messages_channel',
        'Сообщения Volna',
        channelDescription: 'Уведомления о новых сообщениях',
        importance: Importance.max,
        priority: Priority.high,
        color: const Color(0xFF00F5D4),
        largeIcon: hasAvatar ? FilePathAndroidBitmap(avatarPath) : null,
        styleInformation: messagingStyle,
        number: list.length,
        actions: const <AndroidNotificationAction>[
          AndroidNotificationAction(
            'reply_action',
            'Ответить',
            showsUserInterface: false,
            inputs: <AndroidNotificationActionInput>[
              AndroidNotificationActionInput(label: 'Введите ответ...'),
            ],
          ),
          AndroidNotificationAction(
            'mark_read',
            'Прочитано',
            showsUserInterface: false,
            cancelNotification: true,
          ),
        ],
      );

      await _plugin.show(
        chatId.hashCode,
        senderTitle,
        messageText,
        NotificationDetails(android: androidDetails),
        payload: '$chatId:$messageId',
      );
    } catch (e) {
      debugPrint('Show message notification error: $e');
    }
  }

  static Future<void> showReactionNotification({
    required int chatId,
    required int messageId,
    required String reactorName,
    required String emoji,
    required String originalSnippet,
    String? avatarPath,
  }) async {
    if (!_initialized) return;
    try {
      final bool hasAvatar = avatarPath != null && avatarPath.isNotEmpty && File(avatarPath).existsSync();
      final sender = Person(
        name: reactorName,
        key: 'react_$chatId',
        icon: hasAvatar ? BitmapFilePathAndroidIcon(avatarPath) : null,
      );
      final body = 'Поставил(а) реакцию $emoji на ваше сообщение';
      final style = MessagingStyleInformation(
        const Person(name: 'Вы', key: 'me'),
        messages: [Message(body, DateTime.now(), sender)],
      );

      final androidDetails = AndroidNotificationDetails(
        'volna_reactions_channel',
        'Реакции Volna',
        channelDescription: 'Уведомления о реакциях',
        importance: Importance.high,
        priority: Priority.high,
        color: const Color(0xFFB5179E),
        largeIcon: hasAvatar ? FilePathAndroidBitmap(avatarPath) : null,
        styleInformation: style,
        actions: const <AndroidNotificationAction>[
          AndroidNotificationAction(
            'mark_read',
            'Прочитано',
            showsUserInterface: false,
            cancelNotification: true,
          ),
        ],
      );

      await _plugin.show(
        'react_${chatId}_$messageId'.hashCode,
        reactorName,
        body,
        NotificationDetails(android: androidDetails),
        payload: '$chatId:$messageId',
      );
    } catch (e) {
      debugPrint('Show reaction notification error: $e');
    }
  }

  static void clearChatNotifications(int chatId) {
    if (!_initialized) return;
    try {
      _chatMessages.remove(chatId);
      _plugin.cancel(chatId.hashCode);
    } catch (_) {}
  }
}
