import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/quadrant.dart';
import '../models/task.dart';

/// The three daily reminder times, with their settings keys and defaults
enum _Slot {
  morning('enableMorning', 'morningHour', 'morningMinute', 8),
  midDay('enableMidDay', 'midDayHour', 'midDayMinute', 14),
  evening('enableEvening', 'eveningHour', 'eveningMinute', 17);

  const _Slot(this.enableKey, this.hourKey, this.minuteKey, this.defaultHour);

  final String enableKey;
  final String hourKey;
  final String minuteKey;
  final int defaultHour;
}

/// An enabled slot and its time of day
typedef _SlotTime = ({_Slot slot, int hour, int minute});

/// Reminders and streak notifications. Notifications work on Android and
/// iOS only (see [isSupported]); elsewhere every method does nothing.
///
/// Reminders are one-shot notifications in two sets. Today's reminders are
/// scheduled only while some task is open: they say how many daily tasks
/// are left, or, with only weekly tasks open, give no counts. Reminders
/// for the next [upcomingReminderDays] days start tomorrow, give no counts,
/// and are scheduled whenever the board has tasks. The app reschedules both
/// whenever its tasks change and when a new day starts.
class NotificationService {
  /// [now] supplies the current time (default: the system clock).
  NotificationService({DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  /// Days after today that get reminders. Three a day keeps the pending
  /// notifications below the 64 that iOS allows.
  static const int upcomingReminderDays = 14;

  // Today's reminders, one per slot. These were the ids of the old daily
  // repeating reminders, so rescheduling also cancels those.
  static const int _todayIdBase = 1;
  // Upcoming reminders: one per slot and day
  static const int _upcomingIdBase = 100;
  static const int _celebrationId = 99;
  static const int _testId = 0;

  static const NotificationDetails _reminderDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'quad_master_reminders',
      'Task Reminders',
      channelDescription: 'Daily task reminders and motivation',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    ),
  );

  Map<String, dynamic> _settings = {};

  Future<bool>? _ready;

  /// Whether tz.local is the device's time zone rather than the UTC fallback
  bool _hasLocalZone = false;

  /// Describes the upcoming reminders last scheduled in full, or null when
  /// they must be scheduled again
  String? _upcomingKey;

  /// Whether notifications work on this platform: Android and iOS, not web
  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Set up the plugin and the local time zone. It can be called more than
  /// once and never throws. The other methods wait for it, so the app does
  /// not need to wait before it starts.
  Future<void> init() async {
    await _ensureReady();
  }

  /// Initialise once. Returns whether notifications can be used.
  Future<bool> _ensureReady() => _ready ??= _initialize();

  Future<bool> _initialize() async {
    // kIsWeb is checked on its own so web builds leave out the time zone
    // data, which only this method loads
    if (kIsWeb || !isSupported) return false;
    try {
      // Decoding the time zone data takes a while. Let work already queued
      // run first: runApp attaches the app and draws the first frame in
      // zero-length timers, and the app starts this after runApp.
      await Future<void>.delayed(Duration.zero);
      tz_data.initializeTimeZones();
      await _updateLocalTimeZone();

      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // Permission is asked for later, through requestPermissions
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      await _notifications.initialize(settings);
      return true;
    } catch (e, stack) {
      debugPrint('NotificationService: could not initialise: $e\n$stack');
      return false;
    }
  }

  /// Point tz.local at the device's time zone. If it cannot be found, keep
  /// the zone found earlier, or use UTC.
  Future<void> _updateLocalTimeZone() async {
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name));
      _hasLocalZone = true;
    } catch (e) {
      debugPrint('NotificationService: device time zone not found: $e');
      if (!_hasLocalZone) tz.setLocalLocation(tz.UTC);
    }
  }

  /// Update notification settings. They apply from the next
  /// scheduleAllReminders call.
  void updateSettings(Map<String, dynamic> settings) {
    _settings = Map.of(settings);
  }

  /// Ask the user for permission to show notifications. Returns whether it
  /// was granted, and false where notifications are not supported. Once it
  /// is granted, the next scheduleAllReminders redoes every reminder, as
  /// ones scheduled before may not have been taken.
  Future<bool> requestPermissions() async {
    if (!isSupported) return false;
    await _ensureReady();
    final bool granted;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = _notifications.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        granted = await android?.requestNotificationsPermission() ?? false;
      } else {
        final ios = _notifications.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        granted = await ios?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
    } catch (e) {
      debugPrint('NotificationService: permission request failed: $e');
      return false;
    }
    if (granted) _upcomingKey = null;
    return granted;
  }

  /// Replace the scheduled reminders. [remainingDailyTasks] is the number of
  /// daily tasks still open today, [allTasks] every task on the board, with
  /// tasks whose day or week has ended already reset.
  ///
  /// Only the reminder ids are cancelled, so a streak notification on
  /// screen stays. A reminder that fails to schedule does not stop the
  /// others; failures are logged.
  Future<void> scheduleAllReminders(
    int remainingDailyTasks,
    List<Quadrant> quadrants,
    List<Task> allTasks,
  ) async {
    if (!await _ensureReady()) return;
    // The device may have moved to another time zone
    await _updateLocalTimeZone();

    final now = _now();
    final today = DateTime(now.year, now.month, now.day);
    final slots = _enabledSlots();

    // Today: the slots still to come, while any task is open. A new day
    // moves the upcoming reminders on by a day, so these are all that day
    // keeps.
    for (final slot in _Slot.values) {
      await _cancel(_todayId(slot));
    }
    final weeklyOpen = allTasks.any(
        (t) => t.frequency == TaskFrequency.weekly && !t.isCompleted);
    if (remainingDailyTasks > 0 || weeklyOpen) {
      for (final time in slots) {
        final at = DateTime(
            now.year, now.month, now.day, time.hour, time.minute);
        if (!at.isAfter(now)) continue;
        await _schedule(
          _todayId(time.slot),
          remainingDailyTasks > 0
              ? _todayMessage(
                  time.slot, remainingDailyTasks, quadrants, allTasks)
              : _upcomingMessage(time.slot),
          today,
          time,
        );
      }
    }

    // The days after today. They do not depend on today's progress, so
    // they are only redone when the day, the settings, the time zone or
    // whether there are tasks has changed.
    final hasTasks = allTasks.isNotEmpty;
    final key = [
      '${today.year}-${today.month}-${today.day}',
      tz.local.name,
      _hasLocalZone,
      hasTasks,
      for (final time in slots) '${time.slot.name}@${time.hour}:${time.minute}',
    ].join(' ');
    if (key == _upcomingKey) return;
    _upcomingKey = null;

    var complete = true;
    for (var day = 1; day <= upcomingReminderDays; day++) {
      for (final slot in _Slot.values) {
        if (!await _cancel(_upcomingId(day, slot))) complete = false;
      }
    }
    if (hasTasks) {
      for (var day = 1; day <= upcomingReminderDays; day++) {
        final date = DateTime(today.year, today.month, today.day + day);
        for (final time in slots) {
          final scheduled = await _schedule(
            _upcomingId(day, time.slot),
            _upcomingMessage(time.slot),
            date,
            time,
          );
          if (!scheduled) complete = false;
        }
      }
    }
    // After a failure, the next call tries again
    if (complete) _upcomingKey = key;
  }

  static int _todayId(_Slot slot) => _todayIdBase + slot.index;

  static int _upcomingId(int day, _Slot slot) =>
      _upcomingIdBase + (day - 1) * _Slot.values.length + slot.index;

  /// The enabled slots and their times. Missing or unreadable settings use
  /// the defaults.
  List<_SlotTime> _enabledSlots() => [
        for (final slot in _Slot.values)
          if (_boolSetting(slot.enableKey, true))
            (
              slot: slot,
              hour: _intSetting(slot.hourKey, slot.defaultHour, 23),
              minute: _intSetting(slot.minuteKey, 0, 59),
            ),
      ];

  bool _boolSetting(String key, bool fallback) {
    final value = _settings[key];
    return value is bool ? value : fallback;
  }

  int _intSetting(String key, int fallback, int max) {
    final value = _settings[key];
    return value is int && value >= 0 && value <= max ? value : fallback;
  }

  /// [time] on [date] in the local time zone. The calendar fields are given
  /// to the plugin, rather than a time with days added, so the time of day
  /// holds across daylight saving changes.
  tz.TZDateTime _zonedTime(DateTime date, _SlotTime time) {
    if (_hasLocalZone) {
      return tz.TZDateTime(
          tz.local, date.year, date.month, date.day, time.hour, time.minute);
    }
    // Without the zone's name, schedule the instant the device clock gives
    return tz.TZDateTime.from(
      DateTime(date.year, date.month, date.day, time.hour, time.minute),
      tz.UTC,
    );
  }

  /// Schedule a one-shot reminder. Returns whether it was scheduled.
  Future<bool> _schedule(
    int id,
    String body,
    DateTime date,
    _SlotTime time,
  ) async {
    try {
      await _notifications.zonedSchedule(
        id,
        'Quad Master',
        body,
        _zonedTime(date, time),
        _reminderDetails,
        // Reminders need no minute precision, and inexact alarms need no
        // exact-alarm permission on Android 12 and later
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
      return true;
    } catch (e) {
      debugPrint('NotificationService: could not schedule reminder $id: $e');
      return false;
    }
  }

  /// Cancel one notification. Returns whether that worked.
  Future<bool> _cancel(int id) async {
    try {
      await _notifications.cancel(id);
      return true;
    } catch (e) {
      debugPrint('NotificationService: could not cancel $id: $e');
      return false;
    }
  }

  static String _taskCount(int count) => count == 1 ? '1 task' : '$count tasks';

  String _todayMessage(
    _Slot slot,
    int remaining,
    List<Quadrant> quadrants,
    List<Task> allTasks,
  ) {
    switch (slot) {
      case _Slot.morning:
        return _morningMessage(remaining, quadrants, allTasks);
      case _Slot.midDay:
        if (remaining <= 2) {
          return 'Almost there! Only ${_taskCount(remaining)} left. '
              'You got this! 🎯';
        }
        if (remaining <= 5) {
          return '${_taskCount(remaining)} remaining. Quick wins ahead! ⚡';
        }
        return 'Mid-day check: ${_taskCount(remaining)} to go. '
            'Keep pushing! 💪';
      case _Slot.evening:
        if (remaining == 1) return 'One more task! Finish strong! 🌟';
        if (remaining <= 3) {
          return 'Evening reminder: ${_taskCount(remaining)} left. '
              'Almost done! 🌅';
        }
        return 'You have ${_taskCount(remaining)} remaining today 📋';
    }
  }

  /// Names the quadrant with the most open daily tasks
  String _morningMessage(
    int remaining,
    List<Quadrant> quadrants,
    List<Task> allTasks,
  ) {
    final openByQuadrant = <String, int>{};
    for (final task in allTasks) {
      if (!task.isCompleted && task.frequency == TaskFrequency.daily) {
        openByQuadrant[task.quadrantId] =
            (openByQuadrant[task.quadrantId] ?? 0) + 1;
      }
    }

    Quadrant? top;
    var topCount = 0;
    for (final quadrant in quadrants) {
      final count = openByQuadrant[quadrant.id] ?? 0;
      if (count > topCount) {
        top = quadrant;
        topCount = count;
      }
    }

    if (top == null) {
      return 'Good morning! You have ${_taskCount(remaining)} today.';
    }
    return 'Good morning! Focus on ${top.name} today - '
        '${_taskCount(topCount)} waiting. 💪';
  }

  /// Text for a day that has not started yet. It gives no counts, which
  /// would be out of date by then.
  static String _upcomingMessage(_Slot slot) {
    switch (slot) {
      case _Slot.morning:
        return 'Good morning! Your four corners are ready for today. 💪';
      case _Slot.midDay:
        return 'Mid-day check-in: a few quick wins keep your streaks going. ⚡';
      case _Slot.evening:
        return 'Evening reminder: wrap up the day and keep your streaks '
            'alive. 🌅';
    }
  }

  /// Show streak celebration notification. [weekly] marks a streak counted
  /// in weeks rather than days.
  Future<void> showStreakNotification(
    String taskName,
    int streak, {
    bool weekly = false,
  }) async {
    if (!await _ensureReady()) return;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'quad_master_celebrations',
        'Celebrations',
        channelDescription: 'Streak and achievement notifications',
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    String emoji = '🔥';
    if (streak >= 30) {
      emoji = '🏆';
    } else if (streak >= 14) {
      emoji = '⭐';
    } else if (streak >= 7) {
      emoji = '💪';
    }

    final unit = weekly ? 'Week' : 'Day';

    try {
      await _notifications.show(
        _celebrationId,
        '$emoji $streak $unit Streak!',
        '"$taskName" - You\'re on fire!',
        details,
      );
    } catch (e) {
      debugPrint('NotificationService: could not show streak: $e');
    }
  }

  /// Cancel all notifications, scheduled and shown
  Future<void> cancelAll() async {
    if (!await _ensureReady()) return;
    _upcomingKey = null;
    try {
      await _notifications.cancelAll();
    } catch (e) {
      debugPrint('NotificationService: could not cancel all: $e');
    }
  }

  /// Show an immediate notification (for testing)
  Future<void> showTestNotification() async {
    if (!await _ensureReady()) return;

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'quad_master_test',
        'Test Notifications',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );

    try {
      await _notifications.show(
        _testId,
        'Quad Master',
        'Test notification - everything is working! ✅',
        details,
      );
    } catch (e) {
      debugPrint('NotificationService: could not show test: $e');
    }
  }
}
