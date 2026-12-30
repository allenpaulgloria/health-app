import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../data/models/models.dart';

/// Schedules a repeating weekly Android push notification reminding the user
/// to record their weigh-in on a chosen weekday and time.
class WeighInReminderService {
  static const int reminderNotificationId = 1001;
  static const int testNotificationId = 1002;
  static const String _channelId = 'bigboy_weekly_weigh_in';
  static const String _channelName = 'Weekly Weigh-In Reminder';
  static const String _channelDesc =
      'Weekly reminder to step on the scale and log your weight in Big Boy.';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const Map<int, String> weekdayLabels = {
    DateTime.monday: 'Monday',
    DateTime.tuesday: 'Tuesday',
    DateTime.wednesday: 'Wednesday',
    DateTime.thursday: 'Thursday',
    DateTime.friday: 'Friday',
    DateTime.saturday: 'Saturday',
    DateTime.sunday: 'Sunday',
  };

  Future<void> initialize() async {
    if (_initialized || kIsWeb || !Platform.isAndroid) return;
    try {
      tz_data.initializeTimeZones();
      _configureLocalTimezone();

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      await _plugin.initialize(
        const InitializationSettings(android: androidInit),
      );
      _initialized = true;
    } catch (e) {
      debugPrint('WeighInReminderService init note: $e');
    }
  }

  /// Resolves the closest IANA timezone matching the device's current UTC offset
  /// without requiring an extra native Android plugin.
  void _configureLocalTimezone() {
    final now = DateTime.now();
    final targetOffsetMs = now.timeZoneOffset.inMilliseconds;
    tz.Location? matched;
    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.currentTimeZone.offset == targetOffsetMs) {
        matched = loc;
        // Prefer standard named region (not Etc/GMT) when available
        if (!loc.name.startsWith('Etc/')) break;
      }
    }
    tz.setLocalLocation(matched ?? tz.UTC);
  }

  Future<bool> requestPermissionIfNeeded() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    await initialize();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return false;
    final granted = await android.requestNotificationsPermission();
    return granted ?? true;
  }

  Future<void> syncSchedule(AppSettings settings) async {
    if (kIsWeb || !Platform.isAndroid) return;
    await initialize();
    if (!_initialized) return;

    if (!settings.weighInReminderEnabled) {
      await _plugin.cancel(reminderNotificationId);
      return;
    }

    final scheduled = nextInstanceOfWeekdayTime(
      weekday: settings.weighInReminderWeekday,
      hour: settings.weighInReminderHour,
      minute: settings.weighInReminderMinute,
    );

    await _plugin.zonedSchedule(
      reminderNotificationId,
      'Weekly Weigh-In Reminder',
      'Step on the scale and log your weight in Big Boy to track your weekly pace.',
      scheduled,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDesc,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
    );
  }

  Future<void> sendTestNotification() async {
    if (kIsWeb || !Platform.isAndroid) return;
    final permitted = await requestPermissionIfNeeded();
    if (!permitted) {
      throw StateError(
        'Notification permission was denied. Enable notifications for Big Boy in Android Settings.',
      );
    }
    await _plugin.show(
      testNotificationId,
      'Big Boy • Weigh-In Reminder Test',
      'Weekly weigh-in notifications are active and working!',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDesc,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }

  static tz.TZDateTime nextInstanceOfWeekdayTime({
    required int weekday,
    required int hour,
    required int minute,
    tz.TZDateTime? now,
  }) {
    final current = now ?? tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      current.year,
      current.month,
      current.day,
      hour,
      minute,
    );
    while (scheduled.weekday != weekday || !scheduled.isAfter(current)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}
