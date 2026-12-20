import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// One planned study reminder.
typedef Reminder = ({DateTime at, String title, String body});

/// The study reminder, planned on the phone: at most one a day, at the time the user chose.
abstract class Reminders {
  /// Asks for the system's permission. False when it is refused.
  Future<bool> ask();

  /// Replaces everything planned before with [plan].
  Future<void> schedule(List<Reminder> plan);

  /// The next [days] days at [minutes] past midnight. A day already studied is left out, and after
  /// a week without opening the app the reminders stop by themselves.
  static List<DateTime> times(DateTime now, int minutes, {required bool studiedToday, int days = 7}) => [
        for (var d = studiedToday ? 1 : 0; d < days; d++)
          if (DateTime(now.year, now.month, now.day + d, minutes ~/ 60, minutes % 60) case final at when at.isAfter(now)) at,
      ];
}

class LocalReminders implements Reminders {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  Future<void> _init() => _ready ??= _plugin
      .initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_reminder'),
          iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
        ),
      )
      .then((_) {});

  @override
  Future<bool> ask() async {
    try {
      await _init();
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) return await android.requestNotificationsPermission() ?? false;
      final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      return await ios?.requestPermissions(alert: true, sound: true) ?? false;
    } catch (e) {
      debugPrint('reminders: $e');
      return false;
    }
  }

  @override
  Future<void> schedule(List<Reminder> plan) async {
    try {
      await _init();
      await _plugin.cancelAllPendingNotifications();
      for (final (i, r) in plan.indexed) {
        await _plugin.zonedSchedule(
          id: 100 + i,
          title: r.title,
          body: r.body,
          // A fixed moment, so the phone's time zone name is not needed.
          scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails('study', '학습 알림', importance: Importance.defaultImportance),
            iOS: DarwinNotificationDetails(),
          ),
          // Around that time is enough; exact alarms need another permission.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (e) {
      debugPrint('reminders: $e');
    }
  }
}
