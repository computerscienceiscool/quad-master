import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/services/home_widget_service.dart';
import 'package:quad_master/services/quick_actions_service.dart';

const _homeWidget = MethodChannel('home_widget');
const _homeWidgetUpdates = MethodChannel('home_widget/updates');
const _quickActions = MethodChannel('plugins.flutter.io/quick_actions');

/// Run [body] and fail on any error it leaves unhandled, including errors
/// from futures nobody awaited.
Future<void> expectNoUncaughtErrors(Future<void> Function() body) async {
  final errors = <Object>[];
  await runZonedGuarded(() async {
    await body();
    // Let unawaited work finish
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }, (error, stack) => errors.add(error));
  expect(errors, isEmpty);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> calls;
  late bool fail;

  TestDefaultBinaryMessenger messenger() =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    calls = [];
    fail = false;
    for (final channel in [_homeWidget, _homeWidgetUpdates, _quickActions]) {
      messenger().setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (fail) throw PlatformException(code: 'error');
        return null;
      });
    }
  });

  tearDown(() {
    for (final channel in [_homeWidget, _homeWidgetUpdates, _quickActions]) {
      messenger().setMockMethodCallHandler(channel, null);
    }
    debugDefaultTargetPlatformOverride = null;
  });

  final tasks = [
    Task(id: 't', quadrantId: 'q1', name: 'Task', frequency: TaskFrequency.daily),
  ];

  Future<void> useEverything() async {
    final widgets = HomeWidgetService();
    await widgets.initialize();
    await widgets.updateWidget(
        allTasks: tasks, completedCount: 0, totalCount: 1);
    await widgets.requestPermission();

    final actions = QuickActionsService();
    await actions.initialize((_) {});
    await actions.clearShortcutItems();
  }

  for (final platform in [
    TargetPlatform.windows,
    TargetPlatform.linux,
    TargetPlatform.macOS,
    TargetPlatform.fuchsia,
  ]) {
    test('${platform.name}: home widget and quick actions do nothing',
        () async {
      debugDefaultTargetPlatformOverride = platform;
      expect(HomeWidgetService.isSupported, isFalse);
      expect(QuickActionsService.isSupported, isFalse);

      await expectNoUncaughtErrors(useEverything);
      expect(calls, isEmpty);
    });
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('${platform.name}: plugin failures are caught', () async {
      debugDefaultTargetPlatformOverride = platform;
      expect(HomeWidgetService.isSupported, isTrue);
      expect(QuickActionsService.isSupported, isTrue);
      fail = true;

      await expectNoUncaughtErrors(useEverything);
      expect(calls, isNotEmpty);
    });
  }

  test('android: sets up the plugins', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    await expectNoUncaughtErrors(useEverything);

    final methods = [for (final call in calls) call.method];
    expect(methods, containsAll(['setAppGroupId', 'saveWidgetData', 'updateWidget']));
    expect(methods, containsAll(['getLaunchAction', 'setShortcutItems']));
    final items = calls.firstWhere((c) => c.method == 'setShortcutItems').arguments
        as List;
    expect(items, hasLength(4));
  });
}
