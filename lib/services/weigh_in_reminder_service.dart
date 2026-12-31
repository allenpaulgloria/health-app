import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../data/models/models.dart';

/// Unified Android local notification scheduler for:
/// - Weekly Weigh-In Reminder (ID 1001)
/// - Per-Item Medications & Supplements Reminders (ID 2000 + medItem.id)
class WeighInReminderService {
  static const int reminderNotificationId = 1001;
  static const int testNotificationId = 1002;
  static const int medNotificationIdOffset = 2000;

  static const String _weighInChannelId = 'bigboy_weekly_weigh_in';
  static const String _weighInChannelName = 'Weekly Weigh-In Reminder';
  static const String _weighInChannelDesc =
      'Weekly reminder to step on the scale and log your weight in Big Boy.';

  static const String _medsChannelId = 'bigboy_meds_reminders';
  static const String _medsChannelName = 'Meds & Supplements Reminders';
  static const String _medsChannelDesc =
      'Scheduled reminders for your medications and supplements in Big Boy.';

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

  void _configureLocalTimezone() {
    final now = DateTime.now();
    final targetOffsetMs = now.timeZoneOffset.inMilliseconds;
    tz.Location? matched;
    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.currentTimeZone.offset == targetOffsetMs) {
        matched = loc;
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
          _weighInChannelId,
          _weighInChannelName,
          channelDescription: _weighInChannelDesc,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
    );
  }

  Future<void> syncMedReminders(List<MedItem> items) async {
    if (kIsWeb || !Platform.isAndroid) return;
    await initialize();
    if (!_initialized) return;

    // Cancel any pending med notifications that are no longer active/present
    final pending = await _plugin.pendingNotificationRequests();
    final activeIds = items
        .where((m) => m.id != null && m.reminderEnabled)
        .map((m) => medNotificationIdOffset + m.id!)
        .toSet();

    for (final req in pending) {
      if (req.id >= medNotificationIdOffset && !activeIds.contains(req.id)) {
        await _plugin.cancel(req.id);
      }
    }

    for (final item in items) {
      if (item.id == null || !item.reminderEnabled) continue;
      final notifId = medNotificationIdOffset + item.id!;
      final isWeekly = item.cadence == MedCadence.weekly;
      final scheduled = isWeekly
          ? nextInstanceOfWeekdayTime(
              weekday: item.reminderWeekday,
              hour: item.reminderHour,
              minute: item.reminderMinute,
            )
          : nextInstanceOfDailyTime(
              hour: item.reminderHour,
              minute: item.reminderMinute,
            );

      final dosagePart = item.dosage.isNotEmpty ? ' (${item.dosage})' : '';
      await _plugin.zonedSchedule(
        notifId,
        '${item.category.label} Reminder',
        'Time to take ${item.name}$dosagePart',
        scheduled,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _medsChannelId,
            _medsChannelName,
            channelDescription: _medsChannelDesc,
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: isWeekly
            ? DateTimeComponents.dayOfWeekAndTime
            : DateTimeComponents.time,
      );
    }
  }

  Future<void> cancelMedReminder(int medItemId) async {
    if (kIsWeb || !Platform.isAndroid) return;
    await initialize();
    if (!_initialized) return;
    await _plugin.cancel(medNotificationIdOffset + medItemId);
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
      'Big Boy • Reminder Test',
      'Notifications are active and working for Weigh-Ins and Meds!',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _weighInChannelId,
          _weighInChannelName,
          channelDescription: _weighInChannelDesc,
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

  static tz.TZDateTime nextInstanceOfDailyTime({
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
    if (!scheduled.isAfter(current)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}
