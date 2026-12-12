import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quad_master/models/quadrant.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/services/notification_service.dart';

import 'plugin_channels.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final year = DateTime.now().year + 1;
  late PluginChannels channels;

  setUpAll(() {
    // The plugin picks its iOS implementation on first use
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    FlutterLocalNotificationsPlugin();
  });

  tearDownAll(() => debugDefaultTargetPlatformOverride = null);

  setUp(() => channels = PluginChannels()..install());
  tearDown(() => channels.uninstall());

  test('init does not ask for permission', () async {
    await NotificationService().init();

    final args = channels.callsTo('initialize').single.arguments as Map;
    expect(args['requestAlertPermission'], isFalse);
    expect(args['requestBadgePermission'], isFalse);
    expect(args['requestSoundPermission'], isFalse);
  });

  test('requestPermissions asks for alerts, badges and sounds', () async {
    final service = NotificationService();

    channels.permissionResult = false;
    expect(await service.requestPermissions(), isFalse);

    channels.permissionResult = true;
    expect(await service.requestPermissions(), isTrue);

    final args = channels.callsTo('requestPermissions').last.arguments as Map;
    expect(args['alert'], isTrue);
    expect(args['badge'], isTrue);
    expect(args['sound'], isTrue);
  });

  test('requestPermissions returns false when the request fails', () async {
    channels.failMethods.add('requestPermissions');
    expect(await NotificationService().requestPermissions(), isFalse);
  });

  test('schedules one-shot reminders', () async {
    final service = NotificationService(now: () => DateTime(year, 1, 7, 7));
    await service.scheduleAllReminders(1, [
      Quadrant(id: 'q1', name: 'Work', color: Colors.red),
    ], [
      Task(id: 't', quadrantId: 'q1', name: 'Task', frequency: TaskFrequency.daily),
    ]);

    expect(channels.schedules,
        hasLength(3 + 3 * NotificationService.upcomingReminderDays));
    for (final call in channels.schedules) {
      expect((call.arguments as Map).containsKey('matchDateTimeComponents'),
          isFalse);
    }
    expect(channels.methods, isNot(contains('cancelAll')));
  });
}
