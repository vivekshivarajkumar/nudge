import '../voice/voice.dart';

import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    hide Message;

import '../stickers/sticker_data.dart';
import 'models.dart';
import 'transport.dart';

/// Phone notifications, made on the phone from messages our own server
/// delivered. No push company is involved.
class Alerts {
  final _plugin = FlutterLocalNotificationsPlugin();
  (bool, bool)? _tidied;

  /// The chat whose notification was tapped. Empty for a hidden one.
  final tapped = ValueNotifier<String?>(null);

  /// The app is not on screen.
  static bool get away =>
      WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed;

  Future<void> start() async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_heart'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) => tapped.value = r.payload,
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      tapped.value = launch!.notificationResponse?.payload;
    }
  }

  /// Shows the phone's own permission question, once.
  Future<void> askPermission() async {
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    await _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, sound: true);
  }

  /// Both [secret] and [nameless] say only that something arrived, not from
  /// whom. A tap on a [secret] one does not open the chat either.
  Future<void> show(
    Chat chat,
    Message m, {
    required bool secret,
    required bool nameless,
    required bool sound,
    required bool vibrate,
  }) async {
    final nudge = m.kind == MsgKind.nudge;
    final (title, body) = secret || nameless
        ? ('Nudge', 'You have a new notification')
        : (
            chat.title,
            chat.request && m.kind == MsgKind.hello
                ? 'wants to chat'
                : switch (chat.group?.members[m.from]?.name) {
                    final who? when nudge => '$who ${describe(m)}',
                    final who? => '$who: ${describe(m)}',
                    null => describe(m),
                  },
          );
    // Android fixes how a channel rings when it is made, so every choice has
    // its own. Only the ones in use are kept.
    String channel(String base, bool s, bool v) =>
        '$base${s ? '-sound' : ''}${v ? '-buzz' : ''}';
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (_tidied != (sound, vibrate)) {
      _tidied = (sound, vibrate);
      for (final base in ['messages', 'nudges']) {
        for (final s in [true, false]) {
          for (final v in [true, false]) {
            // From 1.0.3, too short for some phones to feel.
            if (v) {
              await android?.deleteNotificationChannel(
                channelId: '$base${s ? '-sound' : ''}-tap',
              );
            }
            if ((s, v) == (sound, vibrate)) continue;
            await android?.deleteNotificationChannel(
              channelId: channel(base, s, v),
            );
          }
        }
      }
    }
    await _plugin.show(
      id: secret ? 2 : chat.id.hashCode & 0x7fffffff,
      title: title,
      body: body,
      payload: secret ? '' : chat.id,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel(nudge ? 'nudges' : 'messages', sound, vibrate),
          nudge ? 'Nudges' : 'Messages',
          sound: RawResourceAndroidNotificationSound(nudge ? 'nudge' : 'bell'),
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.message,
          visibility: NotificationVisibility.private,
          color: const Color(0xFFF23B6C),
          playSound: sound,
          enableVibration: vibrate,
          vibrationPattern: Int64List.fromList(
            nudge ? [0, 50, 90, 50] : [0, 60],
          ),
          silent: !sound && !vibrate,
          // Goes with the message, also when the app is closed by then.
          timeoutAfter: m.life == null ? null : m.life! * 3600000,
        ),
        iOS: DarwinNotificationDetails(presentSound: sound),
      ),
    );
  }

  Future<void> clear(String chatId) =>
      _plugin.cancel(id: chatId.hashCode & 0x7fffffff);

  Future<void> clearAll() => _plugin.cancelAll();

  Future<void> clearSecret() => _plugin.cancel(id: 2);

  static String describe(Message m) => switch (m.kind) {
    MsgKind.nudge => 'nudged you 💗',
    MsgKind.sticker => 'Sticker: ${stickerById(m.body).caption}',
    MsgKind.words => wordsOf(m.body)?.$2 ?? 'New message',
    MsgKind.hello => 'is on Nudge now',
    MsgKind.nick => 'gave you a nickname',
    MsgKind.theme => 'changed the theme to ${m.body}',
    MsgKind.added => 'Sticker',
    MsgKind.document => 'File',
    MsgKind.named => 'Sticker: ${namedOf(m.body)?.$2 ?? ''}',
    MsgKind.voice => switch (Voice.parse(m.body)) {
      final v? => 'Voice message ${minutes(v.length)}',
      null => 'Voice message',
    },
    MsgKind.invited => 'invites you to ${groupInviteOf(m.body)?.$2}',
    MsgKind.event || MsgKind.text => m.body,
  };
}
