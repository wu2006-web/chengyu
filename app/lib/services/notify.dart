/// 本地提醒：每天固定时间提醒打卡（不联网，不做营销推送）。
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class ReminderService {
  ReminderService._();
  static final ReminderService instance = ReminderService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// 每天的提醒时间
  int hour = 19;
  int minute = 30;

  Future<void> init() async {
    if (_ready) return;
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: android);
    try {
      await _plugin.initialize(settings);
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (e) {
      debugPrint('提醒初始化失败：$e');
    }
  }

  /// 开启每日提醒
  Future<void> scheduleDaily() async {
    await init();
    try {
      await _plugin.cancelAll();
      await _plugin.periodicallyShow(
        1001,
        '该打卡啦',
        '今天的成语在等你，点亮今天吧！',
        RepeatInterval.daily,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'daily_reminder',
            '每日学习提醒',
            channelDescription: '每天固定时间提醒完成当天的成语学习',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (e) {
      debugPrint('提醒设置失败：$e');
    }
  }

  Future<void> cancel() async {
    await init();
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }

}
