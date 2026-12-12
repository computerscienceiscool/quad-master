import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quad_master/models/quadrant.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/services/notification_service.dart';
import 'package:timezone/timezone.dart' as tz;

import 'plugin_channels.dart';

final _quadrants = [
  Quadrant(id: 'q1', name: 'Work', color: Colors.red),
  Quadrant(id: 'q2', name: 'Health', color: Colors.green),
  Quadrant(id: 'q3', name: 'Personal', color: Colors.blue),
  Quadrant(id: 'q4', name: 'Learning', color: Colors.yellow),
];

Task _task(
  String id, {
  String quadrantId = 'q1',
  TaskFrequency frequency = TaskFrequency.daily,
  bool isCompleted = false,
}) =>
    Task(
      id: id,
      quadrantId: quadrantId,
      name: 'Task $id',
      frequency: frequency,
      isCompleted: isCompleted,
    );

/// Daily tasks that are still open
List<Task> _openDaily(int count, {String quadrantId = 'q1'}) => [
      for (var i = 0; i < count; i++)
        _task('$quadrantId-$i', quadrantId: quadrantId),
    ];

String _two(int n) => n.toString().padLeft(2, '0');

/// The local date and time sent to the plugin for [date] at [hour]:[minute]
String _wallClock(DateTime date, int hour, int minute) =>
    '${date.year}-${_two(date.month)}-${_two(date.day)}'
    'T${_two(hour)}:${_two(minute)}:00';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // All schedules are next year, so the plugin accepts them as future dates
  final year = DateTime.now().year + 1;

  late PluginChannels channels;
  late DateTime clock;

  NotificationService createService({Map<String, dynamic>? settings}) {
    final service = NotificationService(now: () => clock);
    if (settings != null) service.updateSettings(settings);
    return service;
  }

  setUpAll(() {
    // The plugin picks its Android implementation on first use
    FlutterLocalNotificationsPlugin();
  });

  setUp(() {
    channels = PluginChannels()..install();
    // Thursday 7 January, 10:00
    clock = DateTime(year, 1, 7, 10, 0);
  });

  tearDown(() {
    channels.uninstall();
    debugDefaultTargetPlatformOverride = null;
  });

  group('unsupported platforms', () {
    for (final platform in [
      TargetPlatform.windows,
      TargetPlatform.linux,
      TargetPlatform.macOS,
      TargetPlatform.fuchsia,
    ]) {
      test('${platform.name}: every method is a no-op that does not throw',
          () async {
        debugDefaultTargetPlatformOverride = platform;
        final service = createService();

        await service.init();
        await service.scheduleAllReminders(
            2, _quadrants, [..._openDaily(2), _task('w', frequency: TaskFrequency.weekly)]);
        await service.showStreakNotification('Task', 7);
        await service.showTestNotification();
        await service.cancelAll();
        expect(await service.requestPermissions(), isFalse);

        expect(NotificationService.isSupported, isFalse);
        // Nothing reaches the plugin, and the time zone is not looked up
        expect(channels.calls, isEmpty);
      });
    }

    test('Android and iOS are supported', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(NotificationService.isSupported, isTrue);
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(NotificationService.isSupported, isTrue);
    });
  });

  group('init', () {
    test('sets tz.local from the device time zone', () async {
      channels.timeZone = 'America/New_York';
      await createService().init();
      expect(tz.local.name, 'America/New_York');
    });

    test('falls back to UTC when the time zone cannot be found', () async {
      channels.timeZoneError =
          PlatformException(code: 'error', message: 'no time zone');
      await createService().init();
      expect(tz.local.name, 'UTC');
    });

    test('falls back to UTC for a zone name the database does not know',
        () async {
      channels.timeZone = 'Etc/Unknown';
      await createService().init();
      expect(tz.local.name, 'UTC');
    });

    test('does not throw when the plugin fails', () async {
      channels.failMethods.add('initialize');
      await createService().init();
    });

    test('initialises the plugin once, however often it is called',
        () async {
      final service = createService();
      await Future.wait([service.init(), service.init()]);
      await service.init();
      expect(channels.methods.where((m) => m == 'initialize'), hasLength(1));
    });

    // runApp attaches the widget tree and draws the first frame in
    // zero-length timers, so main calls init after them. Decoding the time
    // zone data before those run would hold up the first frame.
    for (final (name, start) in [
      ('init', (NotificationService s) => s.init()),
      (
        'a first schedule',
        (NotificationService s) =>
            s.scheduleAllReminders(2, _quadrants, _openDaily(2)),
      ),
    ]) {
      test('$name decodes the time zone data after work already queued',
          () async {
        tz.timeZoneDatabase.clear();
        bool? decodedBeforeFrame;
        Timer.run(
            () => decodedBeforeFrame = tz.timeZoneDatabase.isInitialized);

        final done = start(createService());
        expect(tz.timeZoneDatabase.isInitialized, isFalse);
        await done;

        expect(decodedBeforeFrame, isFalse);
        expect(tz.timeZoneDatabase.isInitialized, isTrue);
      });
    }

    test('other methods wait for it, so it can run after the app starts',
        () async {
      final service = createService();
      await service.scheduleAllReminders(2, _quadrants, _openDaily(2));

      final initialize = channels.methods.indexOf('initialize');
      expect(initialize, isNot(-1));
      expect(channels.methods.indexOf('getLocalTimezone'),
          lessThan(initialize));
      expect(channels.methods.indexOf('zonedSchedule'),
          greaterThan(initialize));
    });
  });

  group('requestPermissions', () {
    test('returns the Android result', () async {
      final service = createService();

      channels.permissionResult = false;
      expect(await service.requestPermissions(), isFalse);

      channels.permissionResult = true;
      expect(await service.requestPermissions(), isTrue);

      expect(channels.methods, contains('requestNotificationsPermission'));
    });

    test('returns false when Android gives no answer', () async {
      channels.permissionResult = null;
      expect(await createService().requestPermissions(), isFalse);
    });

    test('returns false when the request fails', () async {
      channels.failMethods.add('requestNotificationsPermission');
      expect(await createService().requestPermissions(), isFalse);
    });

    // Reminders scheduled before the grant may not have been taken
    test('a grant makes the next schedule redo every reminder', () async {
      final service = createService();
      final tomorrow = DateTime(year, 1, 8);
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));

      channels.permissionResult = false;
      await service.requestPermissions();
      channels.calls.clear();
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));
      expect(channels.schedulesOn(tomorrow), isEmpty);

      channels.permissionResult = true;
      await service.requestPermissions();
      channels.calls.clear();
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));
      expect(channels.schedulesOn(tomorrow), hasLength(3));
    });
  });

  group('scheduleAllReminders', () {
    test('uses inexact alarms, which need no exact-alarm permission',
        () async {
      final service = createService();
      await service.scheduleAllReminders(2, _quadrants, _openDaily(2));

      final schedules = channels.schedules;
      expect(schedules, isNotEmpty);
      for (final call in schedules) {
        final specifics = call.arguments['platformSpecifics'] as Map;
        expect(specifics['scheduleMode'], 'inexactAllowWhileIdle');
      }
    });

    test('one failed schedule does not stop the others', () async {
      final service = createService();
      // Fail the first reminder only
      var failed = false;
      channels.failWhen = (call) {
        if (call.method != 'zonedSchedule' || failed) return false;
        failed = true;
        return true;
      };

      await service.scheduleAllReminders(2, _quadrants, _openDaily(2));

      expect(failed, isTrue);
      // Mid-day and evening today, and every slot on the upcoming days
      expect(channels.schedules,
          hasLength(2 + 3 * NotificationService.upcomingReminderDays));
    });

    test('a failed cancel does not stop scheduling', () async {
      channels.failMethods.add('cancel');
      final service = createService();
      await service.scheduleAllReminders(2, _quadrants, _openDaily(2));
      expect(channels.schedules, isNotEmpty);
    });

    test('never cancels everything, so the streak notification stays',
        () async {
      final service = createService();
      await service.showStreakNotification('Task', 7);
      await service.scheduleAllReminders(2, _quadrants, _openDaily(2));
      await service.scheduleAllReminders(1, _quadrants, _openDaily(1));
      await service.scheduleAllReminders(0, _quadrants, [
        _task('a', isCompleted: true),
      ]);
      await service.scheduleAllReminders(0, _quadrants, const []);

      expect(channels.methods, isNot(contains('cancelAll')));
      final shown = channels.callsTo('show').single.arguments['id'] as int;
      expect(channels.cancelledIds, isNot(contains(shown)));
    });

    test('every reminder is one-shot, so its text cannot go stale',
        () async {
      final service = createService();
      await service.scheduleAllReminders(5, _quadrants, _openDaily(5));

      for (final call in channels.schedules) {
        expect((call.arguments as Map).containsKey('matchDateTimeComponents'),
            isFalse);
      }
    });

    test('cancels each reminder id before it is scheduled again', () async {
      final service = createService();
      await service.scheduleAllReminders(2, _quadrants, _openDaily(2));
      final firstIds = channels.scheduledIds.toSet();
      channels.calls.clear();

      // A new day redoes every reminder
      clock = DateTime(year, 1, 8, 7, 0);
      await service.scheduleAllReminders(2, _quadrants, _openDaily(2));

      expect(channels.cancelledIds.toSet(), containsAll(firstIds));
      for (final id in channels.scheduledIds) {
        final cancel = channels.calls.indexWhere(
            (c) => c.method == 'cancel' && c.arguments['id'] == id);
        final schedule = channels.calls.indexWhere(
            (c) => c.method == 'zonedSchedule' && c.arguments['id'] == id);
        expect(cancel, lessThan(schedule), reason: 'id $id');
      }
    });

    test('schedules today only for slots that have not passed', () async {
      final service = createService();
      // 10:00: the 08:00 morning slot has passed
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));

      final today = channels.schedulesOn(clock);
      expect(today.map((c) => c.arguments['scheduledDateTime']), [
        _wallClock(clock, 14, 0),
        _wallClock(clock, 17, 0),
      ]);
    });

    test("today's text gives the remaining count", () async {
      final service = createService();
      clock = DateTime(year, 1, 7, 7, 0);
      await service.scheduleAllReminders(8, _quadrants, [
        ..._openDaily(6, quadrantId: 'q2'),
        ..._openDaily(2, quadrantId: 'q1'),
      ]);

      final bodies =
          channels.schedulesOn(clock).map((c) => c.arguments['body']).toList();
      expect(bodies, hasLength(3));
      expect(bodies[0], contains('Focus on Health today - 6 tasks waiting'));
      expect(bodies[1], contains('8 tasks to go'));
      expect(bodies[2], contains('8 tasks remaining today'));
    });

    test("today's text says 'task' for one", () async {
      final service = createService();
      clock = DateTime(year, 1, 7, 7, 0);
      await service.scheduleAllReminders(1, _quadrants, _openDaily(1));

      final bodies = channels
          .schedulesOn(clock)
          .map((c) => c.arguments['body'] as String)
          .toList();
      expect(bodies, hasLength(3));
      expect(bodies[0], contains('1 task waiting'));
      expect(bodies[1], contains('Only 1 task left'));
      expect(bodies[2], contains('One more task'));
      for (final body in bodies) {
        expect(body, isNot(contains('1 tasks')));
      }
    });

    test('with no daily tasks left today, reminders start tomorrow',
        () async {
      final service = createService();
      clock = DateTime(year, 1, 7, 7, 0);
      await service.scheduleAllReminders(0, _quadrants, [
        _task('a', isCompleted: true),
        _task('b', isCompleted: true),
      ]);

      expect(channels.schedulesOn(clock), isEmpty);
      final tomorrow = DateTime(year, 1, 8);
      expect(channels.schedulesOn(tomorrow), hasLength(3));
      expect(channels.schedules,
          hasLength(3 * NotificationService.upcomingReminderDays));
    });

    test("open weekly tasks keep today's reminders, without counts",
        () async {
      final service = createService();
      // 10:00: mid-day and evening are still to come
      await service.scheduleAllReminders(0, _quadrants, [
        _task('a', isCompleted: true),
        _task('w', frequency: TaskFrequency.weekly),
      ]);

      final today = channels.pendingOn(clock);
      expect(today.map((c) => c.arguments['scheduledDateTime']), [
        _wallClock(clock, 14, 0),
        _wallClock(clock, 17, 0),
      ]);
      for (final call in today) {
        expect(call.arguments['body'], isNot(matches(RegExp(r'\d'))));
      }
      expect(channels.pendingOn(DateTime(year, 1, 8)), hasLength(3));
    });

    test('with every task done, today has no reminders', () async {
      final service = createService();
      await service.scheduleAllReminders(0, _quadrants, [
        _task('a', isCompleted: true),
        _task('w', frequency: TaskFrequency.weekly, isCompleted: true),
      ]);

      expect(channels.pendingOn(clock), isEmpty);
      expect(channels.pendingOn(DateTime(year, 1, 8)), hasLength(3));
    });

    // The app reschedules when a new day starts (at midnight or on resume).
    // That moves the upcoming reminders on by a day, so the new day keeps
    // reminders only through today's.
    for (final (name, remaining, tasks, counts) in [
      (
        'a board with only weekly tasks',
        0,
        [_task('w', frequency: TaskFrequency.weekly)],
        false,
      ),
      ('a board with open daily tasks', 2, _openDaily(2), true),
    ]) {
      test('$name keeps reminders on the next day after a reschedule',
          () async {
        final service = createService();
        await service.scheduleAllReminders(remaining, _quadrants, tasks);
        final day2 = DateTime(year, 1, 8);
        expect(channels.pendingOn(day2), hasLength(3));

        clock = DateTime(year, 1, 8, 7, 0);
        await service.scheduleAllReminders(remaining, _quadrants, tasks);

        final pending = channels.pendingOn(day2);
        expect(pending.map((c) => c.arguments['scheduledDateTime']), [
          _wallClock(day2, 8, 0),
          _wallClock(day2, 14, 0),
          _wallClock(day2, 17, 0),
        ]);
        for (final call in pending) {
          expect(call.arguments['body'],
              counts ? matches(RegExp(r'\d')) : isNot(matches(RegExp(r'\d'))));
        }
        final last = DateTime(
            year, 1, 8 + NotificationService.upcomingReminderDays);
        expect(channels.pendingOn(last), hasLength(3));
      });
    }

    test('a board without tasks gets no reminders, and old ones are cancelled',
        () async {
      final service = createService();
      await service.scheduleAllReminders(2, _quadrants, _openDaily(2));
      final scheduled = channels.scheduledIds.toSet();
      channels.calls.clear();

      await service.scheduleAllReminders(0, _quadrants, const []);

      expect(channels.schedules, isEmpty);
      expect(channels.cancelledIds.toSet(), containsAll(scheduled));
    });

    test('upcoming reminders cover the next days and give no counts',
        () async {
      final service = createService();
      await service.scheduleAllReminders(7, _quadrants, _openDaily(7));

      for (var day = 1; day <= NotificationService.upcomingReminderDays; day++) {
        final date = DateTime(year, 1, 7 + day);
        final calls = channels.schedulesOn(date);
        expect(calls.map((c) => c.arguments['scheduledDateTime']), [
          _wallClock(date, 8, 0),
          _wallClock(date, 14, 0),
          _wallClock(date, 17, 0),
        ]);
        for (final call in calls) {
          expect(call.arguments['body'], isNot(matches(RegExp(r'\d'))));
        }
      }
      final last = DateTime(
          year, 1, 7 + NotificationService.upcomingReminderDays + 1);
      expect(channels.schedulesOn(last), isEmpty);
    });

    test('stays within the 64 pending notifications iOS allows', () async {
      final service = createService();
      clock = DateTime(year, 1, 7, 0, 30);
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));
      expect(channels.scheduledIds.toSet().length, lessThanOrEqualTo(60));
    });

    test('later calls on the same day only redo today', () async {
      final service = createService();
      clock = DateTime(year, 1, 7, 7, 0);
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));
      channels.calls.clear();

      await service.scheduleAllReminders(2, _quadrants, _openDaily(2));

      expect(channels.schedules, hasLength(3));
      expect(channels.schedulesOn(clock), hasLength(3));
      expect(channels.cancelledIds, hasLength(3));
    });

    test('cancelAll makes the next call redo every reminder', () async {
      final service = createService();
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));
      await service.cancelAll();
      channels.calls.clear();

      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));

      expect(channels.schedulesOn(DateTime(year, 1, 8)), hasLength(3));
    });

    test('a failed upcoming schedule is retried by the next call', () async {
      final service = createService();
      var failed = false;
      channels.failWhen = (call) {
        if (call.method != 'zonedSchedule' || failed) return false;
        if (!(call.arguments['scheduledDateTime'] as String)
            .startsWith('$year-01-08')) {
          return false;
        }
        failed = true;
        return true;
      };
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));
      expect(failed, isTrue);
      channels.calls.clear();

      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));

      expect(channels.schedulesOn(DateTime(year, 1, 8)), hasLength(3));
    });

    test('respects the enable flags and times from updateSettings',
        () async {
      final service = createService(settings: {
        'enableMorning': false,
        'enableMidDay': true,
        'enableEvening': true,
        'midDayHour': 12,
        'midDayMinute': 30,
        'eveningHour': 21,
        'eveningMinute': 15,
      });
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));

      final tomorrow = DateTime(year, 1, 8);
      expect(
          channels.schedulesOn(tomorrow).map((c) => c.arguments['scheduledDateTime']),
          [_wallClock(tomorrow, 12, 30), _wallClock(tomorrow, 21, 15)]);
      expect(
          channels.schedulesOn(clock).map((c) => c.arguments['scheduledDateTime']),
          [_wallClock(clock, 12, 30), _wallClock(clock, 21, 15)]);
    });

    test('a settings change takes effect on the next call', () async {
      final service = createService();
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));
      channels.calls.clear();

      service.updateSettings({'enableMidDay': false, 'eveningHour': 19});
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));

      final tomorrow = DateTime(year, 1, 8);
      expect(
          channels.schedulesOn(tomorrow).map((c) => c.arguments['scheduledDateTime']),
          [_wallClock(tomorrow, 8, 0), _wallClock(tomorrow, 19, 0)]);
    });

    test('unreadable settings fall back to the defaults', () async {
      final service = createService(settings: {
        'enableMorning': 'yes',
        'morningHour': 25,
        'morningMinute': 'x',
        'midDayHour': null,
      });
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));

      final tomorrow = DateTime(year, 1, 8);
      expect(
          channels.schedulesOn(tomorrow).map((c) => c.arguments['scheduledDateTime']),
          [
            _wallClock(tomorrow, 8, 0),
            _wallClock(tomorrow, 14, 0),
            _wallClock(tomorrow, 17, 0),
          ]);
    });

    test('schedules in the device time zone', () async {
      channels.timeZone = 'America/New_York';
      final service = createService();
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));

      final call = channels.schedulesOn(DateTime(year, 1, 8)).first;
      expect(call.arguments['timeZoneName'], 'America/New_York');
      expect(call.arguments['scheduledDateTimeISO8601'],
          endsWith('08:00:00.000-0500'));
    });

    test('keeps the local time of day across a daylight saving change',
        () async {
      channels.timeZone = 'America/New_York';
      // Clocks go forward on the second Sunday of March, within 14 days
      clock = DateTime(year, 3, 6, 20, 0);
      final service = createService();
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));

      final offsets = <String>{};
      for (var day = 1; day <= NotificationService.upcomingReminderDays; day++) {
        final date = DateTime(year, 3, 6 + day);
        final morning = channels.schedulesOn(date).first;
        expect(morning.arguments['scheduledDateTime'], _wallClock(date, 8, 0));
        final iso = morning.arguments['scheduledDateTimeISO8601'] as String;
        offsets.add(iso.substring(iso.length - 5));
      }
      expect(offsets, {'-0500', '-0400'});
    });

    test('without the device time zone, schedules the right instant in UTC',
        () async {
      channels.timeZoneError = PlatformException(code: 'error');
      final service = createService();
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));

      final morning = DateTime(year, 1, 8, 8, 0);
      final expected = tz.TZDateTime.from(morning, tz.UTC);
      final call = channels.schedules.firstWhere((c) =>
          c.arguments['scheduledDateTimeISO8601'] == expected.toIso8601String());
      expect(call.arguments['timeZoneName'], 'UTC');
    });

    test('follows the device to a new time zone', () async {
      channels.timeZone = 'America/New_York';
      final service = createService();
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));
      channels.calls.clear();

      channels.timeZone = 'Europe/Paris';
      await service.scheduleAllReminders(3, _quadrants, _openDaily(3));

      final call = channels.schedulesOn(DateTime(year, 1, 8)).first;
      expect(call.arguments['timeZoneName'], 'Europe/Paris');
      expect(call.arguments['scheduledDateTime'],
          _wallClock(DateTime(year, 1, 8), 8, 0));
    });
  });

  group('showStreakNotification', () {
    test('says Week Streak for weekly tasks', () async {
      final service = createService();
      await service.showStreakNotification('Run', 7, weekly: true);
      await service.showStreakNotification('Read', 14);

      final titles =
          channels.callsTo('show').map((c) => c.arguments['title']).toList();
      expect(titles[0], contains('7 Week Streak!'));
      expect(titles[1], contains('14 Day Streak!'));
    });

    test('does not throw when the plugin fails', () async {
      channels.failMethods.add('show');
      await createService().showStreakNotification('Run', 7);
    });
  });

  group('cancelAll', () {
    test('cancels every notification', () async {
      final service = createService();
      await service.cancelAll();
      expect(channels.methods, contains('cancelAll'));
    });

    test('does not throw when the plugin fails', () async {
      channels.failMethods.add('cancelAll');
      await createService().cancelAll();
    });
  });
}
