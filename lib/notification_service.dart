import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'telegram_service.dart';

// Фоновый обработчик нажатий на кнопки "Ответить" и "Прочитано" в шторке уведомлений
@pragma('vm:entry-point')
void onBackgroundNotificationAction(NotificationResponse response) {
  NotificationService.handleActionStatic(response);
}

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  static TelegramService? _tgService;

  // Накопитель непрочитанных сообщений по каждому чату, чтобы разворачивать их списком (InboxStyle)
  static final Map<int, List<String>> _chatBuffers = {};
  static final Map<int, int> _lastMessageIds = {};

  static Future<void> init(TelegramService tgService) async {
    _tgService = tgService;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: handleActionStatic,
      onDidReceiveBackgroundNotificationResponse: onBackgroundNotificationAction,
    );

    // Запрашиваем разрешение на уведомления (Android 13+)
    final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.requestNotificationsPermission();
  }

  static void handleActionStatic(NotificationResponse response) {
    final String? payload = response.payload;
    if (payload == null || !payload.contains(':')) return;
    final parts = payload.split(':');
    final int chatId = int.tryParse(parts[0]) ?? 0;
    final int msgId = int.tryParse(parts[1]) ?? 0;
    if (chatId == 0) return;

    if (response.actionId == 'mark_read') {
      _chatBuffers.remove(chatId);
      _plugin.cancel(chatId.hashCode);
      _tgService?.markChatAsRead(chatId, msgId);
    } else if (response.actionId == 'reply_action') {
      final replyText = response.input?.trim() ?? '';
      if (replyText.isNotEmpty) {
        _chatBuffers.remove(chatId);
        _plugin.cancel(chatId.hashCode);
        _tgService?.markChatAsRead(chatId, msgId);
        _tgService?.sendTextMessage(chatId, replyText);
      }
    }
  }

  // ПОКАЗАТЬ УВЕДОМЛЕНИЕ О НОВОМ СООБЩЕНИИ (С АВАТАРКОЙ, РАЗВОРАЧИВАНИЕМ И КНОПКАМИ)
  static Future<void> showNewMessageNotification({
    required int chatId,
    required int messageId,
    required String senderTitle,
    required String messageText,
    String? avatarPath,
  }) async {
    final list = _chatBuffers.putIfAbsent(chatId, () => []);
    list.add(messageText);
    if (list.length > 7) list.removeAt(0);
    _lastMessageIds[chatId] = messageId;

    final int count = list.length;
    final bool hasAvatar = avatarPath != null && avatarPath.isNotEmpty && File(avatarPath).existsSync();

    // Стиль InboxStyle позволяет развернуть шторку и увидеть все последние сообщения чата
    final StyleInformation styleInfo = count > 1
        ? InboxStyleInformation(
            list,
            contentTitle: '$senderTitle ($count новых)',
            summaryText: 'Volna • $count сообщений',
          )
        : BigTextStyleInformation(
            messageText,
            contentTitle: senderTitle,
          );

    final androidDetails = AndroidNotificationDetails(
      'volna_messages_channel',
      'Сообщения Volna',
      channelDescription: 'Уведомления о новых сообщениях в чатах',
      importance: Importance.max,
      priority: Priority.high,
      color: const Color(0xFF00F5D4),
      largeIcon: hasAvatar ? FilePathAndroidBitmap(avatarPath) : null,
      styleInformation: styleInfo,
      number: count,
      actions: <AndroidNotificationAction>[
        const AndroidNotificationAction(
          'reply_action',
          'Ответить',
          showsUserInterface: false,
          inputs: <AndroidNotificationActionInput>[
            AndroidNotificationActionInput(label: 'Введите ответ...'),
          ],
        ),
        const AndroidNotificationAction(
          'mark_read',
          'Прочитано',
          showsUserInterface: false,
          cancelNotification: true,
        ),
      ],
    );

    await _plugin.show(
      chatId.hashCode,
      count > 1 ? '$senderTitle ($count)' : senderTitle,
      messageText,
      NotificationDetails(android: androidDetails),
      payload: '$chatId:$messageId',
    );
  }

  // ПОКАЗАТЬ УВЕДОМЛЕНИЕ О ТОМ, ЧТО ПОЛЬЗОВАТЕЛЬ ПОСТАВИЛ РЕАКЦИЮ
  static Future<void> showReactionNotification({
    required int chatId,
    required int messageId,
    required String reactorName,
    required String emoji,
    required String originalSnippet,
    String? avatarPath,
  }) async {
    final bool hasAvatar = avatarPath != null && avatarPath.isNotEmpty && File(avatarPath).existsSync();
    final String body = originalSnippet.isNotEmpty
        ? '$reactorName отреагировал(а) $emoji на: «$originalSnippet»'
        : '$reactorName поставил(а) реакцию $emoji на ваше сообщение';

    final androidDetails = AndroidNotificationDetails(
      'volna_reactions_channel',
      'Реакции Volna',
      channelDescription: 'Уведомления о реакциях на ваши сообщения',
      importance: Importance.high,
      priority: Priority.high,
      color: const Color(0xFFB5179E),
      largeIcon: hasAvatar ? FilePathAndroidBitmap(avatarPath) : null,
      styleInformation: BigTextStyleInformation(body, contentTitle: reactorName),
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
  }

  static void clearChatNotifications(int chatId) {
    _chatBuffers.remove(chatId);
    _plugin.cancel(chatId.hashCode);
  }
}
