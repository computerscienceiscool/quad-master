import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:quad_master/models/board.dart';
import 'package:quad_master/models/quadrant.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/models/task_template.dart';
import 'package:quad_master/services/storage_service.dart';
import 'package:quad_master/utils/color_utils.dart';

// These tests run the real StorageService on real Hive files in a temporary
// directory. They use plain test() rather than testWidgets(), because the
// fake async zone of testWidgets stalls real file I/O.

Board sampleBoard() => Board(
      id: 'b1',
      name: 'Life',
      quadrants: [
        Quadrant(id: 'q1', name: 'Work', color: const Color(0xFFE53935)),
        Quadrant(id: 'q2', name: 'Health', color: const Color(0xFF43A047)),
        Quadrant(id: 'q3', name: 'Home', color: const Color(0xFF1E88E5)),
        Quadrant(id: 'q4', name: 'Learning', color: const Color(0xFFFDD835)),
      ],
    );

Task sampleTask(String id, {String name = 'Task'}) => Task(
      id: id,
      quadrantId: 'q1',
      name: name,
      frequency: TaskFrequency.daily,
    );

/// Every key in [boxName] that holds a backup copy, with its value.
Map<String, dynamic> backupsIn(String boxName) {
  final box = Hive.box(boxName);
  return {
    for (final key in box.keys.whereType<String>())
      if (key.contains('.backup.')) key: box.get(key),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('quad_master_storage_test_');
    Hive.init('${root.path}${Platform.pathSeparator}hive');
  });

  tearDown(() async {
    // Hive keeps global state, so close every box before the next test.
    await Hive.close();
    await root.delete(recursive: true);
  });

  group('initHive', () {
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    late Directory supportDir;
    late Directory documentsDir;

    setUp(() async {
      supportDir = await Directory('${root.path}${Platform.pathSeparator}support')
          .create();
      documentsDir =
          await Directory('${root.path}${Platform.pathSeparator}documents')
              .create();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'getApplicationSupportDirectory':
            return supportDir.path;
          case 'getApplicationDocumentsDirectory':
            return documentsDir.path;
        }
        return null;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('stores the boxes in the application support directory', () async {
      await StorageService.initHive();
      final storage = StorageService();
      await storage.init();
      await storage.saveTasks([sampleTask('t1')]);

      final supportFiles = supportDir
          .listSync()
          .map((e) => e.uri.pathSegments.last)
          .toSet();
      expect(
        supportFiles,
        containsAll(
            ['board.hive', 'tasks.hive', 'settings.hive', 'templates.hive']),
      );
      expect(documentsDir.listSync(), isEmpty);
    });
  });

  group('StorageService', () {
    late StorageService storage;

    setUp(() async {
      storage = StorageService();
      await storage.init();
    });

    /// Simulate an app restart: close every box and open them again.
    Future<StorageService> restart() async {
      await Hive.close();
      final reopened = StorageService();
      await reopened.init();
      return reopened;
    }

    /// Write [value] straight into a box, bypassing StorageService, then
    /// restart so the next load reads it back from disk.
    Future<StorageService> restartWith(
        String boxName, String key, Object? value) async {
      await Hive.box(boxName).put(key, value);
      return restart();
    }

    group('round trip', () {
      test('empty storage loads defaults', () async {
        expect(await storage.loadBoard(), isNull);
        expect(await storage.loadTasks(), isEmpty);
        expect(await storage.loadTemplates(), isEmpty);
        expect(await storage.loadReminderTime(),
            const TimeOfDay(hour: 17, minute: 0));
        final settings = await storage.loadNotificationSettings();
        expect(settings['enableMorning'], isTrue);
        expect(settings['morningHour'], 8);
        expect(settings['eveningHour'], 17);
        expect(storage.corruptDataBackups, isEmpty);
      });

      test('board', () async {
        await storage.saveBoard(sampleBoard());

        final board = await (await restart()).loadBoard();

        expect(board, isNotNull);
        expect(board!.id, 'b1');
        expect(board.name, 'Life');
        expect(board.quadrants.map((q) => q.id), ['q1', 'q2', 'q3', 'q4']);
        expect(board.quadrants.map((q) => q.name),
            ['Work', 'Health', 'Home', 'Learning']);
        expect(
          board.quadrants.map((q) => ColorUtils.toArgb32(q.color)),
          [0xFFE53935, 0xFF43A047, 0xFF1E88E5, 0xFFFDD835],
        );
      });

      test('tasks with history', () async {
        final now = DateTime.now();
        final twoDaysAgo = now.subtract(const Duration(days: 2));
        final yesterday = now.subtract(const Duration(days: 1));
        final daily = Task(
          id: 't1',
          quadrantId: 'q1',
          name: 'Run',
          frequency: TaskFrequency.daily,
          isCompleted: true,
          completedAt: yesterday,
          completionHistory: [twoDaysAgo, yesterday],
          currentStreak: 2,
          lastCompletedDate: yesterday,
        );
        final weekly = Task(
          id: 't2',
          quadrantId: 'q2',
          name: 'Review',
          frequency: TaskFrequency.weekly,
        );
        await storage.saveTasks([daily, weekly]);

        final tasks = await (await restart()).loadTasks();

        expect(tasks, hasLength(2));
        final a = tasks[0];
        expect(a.id, 't1');
        expect(a.quadrantId, 'q1');
        expect(a.name, 'Run');
        expect(a.frequency, TaskFrequency.daily);
        expect(a.isCompleted, isTrue);
        expect(a.completedAt, yesterday);
        expect(a.completionHistory, [twoDaysAgo, yesterday]);
        expect(a.currentStreak, 2);
        expect(a.lastCompletedDate, yesterday);
        final b = tasks[1];
        expect(b.id, 't2');
        expect(b.frequency, TaskFrequency.weekly);
        expect(b.isCompleted, isFalse);
        expect(b.completedAt, isNull);
        expect(b.completionHistory, isEmpty);
        expect(b.currentStreak, 0);
        expect(b.lastCompletedDate, isNull);
      });

      test('history older than 90 days is trimmed on save', () async {
        final now = DateTime.now();
        final old = now.subtract(const Duration(days: 100));
        final recent = now.subtract(const Duration(days: 1));
        final task = sampleTask('t1')..completionHistory = [old, recent];
        await storage.saveTasks([task]);

        final tasks = await (await restart()).loadTasks();

        expect(tasks.single.completionHistory, [recent]);
      });

      test('templates', () async {
        final created = DateTime(2026, 3, 4, 5, 6, 7);
        await storage.saveTemplates([
          TaskTemplate(
            id: 'tpl1',
            name: 'Stretch',
            quadrantId: 'q2',
            frequency: TaskFrequency.daily,
            createdAt: created,
          ),
          TaskTemplate(
            id: 'tpl2',
            name: 'Plan week',
            quadrantId: 'q1',
            frequency: TaskFrequency.weekly,
            createdAt: created,
          ),
        ]);

        final templates = await (await restart()).loadTemplates();

        expect(templates.map((t) => t.id), ['tpl1', 'tpl2']);
        expect(templates.map((t) => t.name), ['Stretch', 'Plan week']);
        expect(templates.map((t) => t.quadrantId), ['q2', 'q1']);
        expect(templates.map((t) => t.frequency),
            [TaskFrequency.daily, TaskFrequency.weekly]);
        expect(templates.map((t) => t.createdAt), [created, created]);
      });

      test('reminder time', () async {
        await storage.saveReminderTime(const TimeOfDay(hour: 7, minute: 45));

        final time = await (await restart()).loadReminderTime();

        expect(time, const TimeOfDay(hour: 7, minute: 45));
      });

      test('notification settings', () async {
        final saved = <String, dynamic>{
          'enableMorning': false,
          'enableMidDay': true,
          'enableEvening': false,
          'morningHour': 6,
          'morningMinute': 30,
          'midDayHour': 12,
          'midDayMinute': 15,
          'eveningHour': 21,
          'eveningMinute': 5,
        };
        await storage.saveNotificationSettings(saved);

        final loaded = await (await restart()).loadNotificationSettings();

        expect(loaded, saved);
      });
    });

    group('corrupt records', () {
      test('a bad task is skipped and the good ones still load', () async {
        final raw = jsonEncode([
          sampleTask('t1', name: 'Good one').toJson(),
          {...sampleTask('t2').toJson(), 'frequency': 'monthly'},
          'not an object',
          {'quadrantId': 'q1', 'name': 'No id', 'frequency': 'daily'},
          {...sampleTask('t3').toJson(), 'completedAt': 'not a date'},
          sampleTask('t4', name: 'Good two').toJson(),
        ]);
        storage = await restartWith('tasks', 'all', raw);

        final tasks = await storage.loadTasks();

        expect(tasks.map((t) => t.id), ['t1', 't4']);
        expect(backupsIn('tasks').values, [raw]);
        expect(storage.corruptDataBackups, hasLength(1));
        expect(storage.corruptDataBackups.single, startsWith('tasks/all.'));
      });

      test('the backup survives the next save', () async {
        final raw = jsonEncode([
          sampleTask('t1').toJson(),
          {...sampleTask('t2').toJson(), 'frequency': 'monthly'},
        ]);
        storage = await restartWith('tasks', 'all', raw);
        final tasks = await storage.loadTasks();
        await storage.saveTasks([...tasks, sampleTask('t5')]);

        storage = await restart();

        expect((await storage.loadTasks()).map((t) => t.id), ['t1', 't5']);
        expect(backupsIn('tasks').values, [raw]);
      });

      test('loading the same bad data again keeps a single backup', () async {
        final raw = jsonEncode([
          {...sampleTask('t1').toJson(), 'frequency': 'monthly'},
        ]);
        storage = await restartWith('tasks', 'all', raw);
        await storage.loadTasks();
        storage = await restart();
        await storage.loadTasks();

        expect(backupsIn('tasks'), hasLength(1));
        expect(storage.corruptDataBackups, hasLength(1));
      });

      test('a bad template is skipped and the good ones still load', () async {
        final good = TaskTemplate(
          id: 'tpl1',
          name: 'Stretch',
          quadrantId: 'q2',
          frequency: TaskFrequency.daily,
        ).toJson();
        final raw = jsonEncode([
          good,
          {...good, 'id': 'tpl2', 'createdAt': null},
          42,
        ]);
        storage = await restartWith('templates', 'all', raw);

        final templates = await storage.loadTemplates();

        expect(templates.map((t) => t.id), ['tpl1']);
        expect(backupsIn('templates').values, [raw]);
      });

      test('clean data writes no backup', () async {
        await storage.saveBoard(sampleBoard());
        await storage.saveTasks([sampleTask('t1')]);
        storage = await restart();

        await storage.loadBoard();
        await storage.loadTasks();
        await storage.loadTemplates();
        await storage.loadReminderTime();
        await storage.loadNotificationSettings();

        expect(backupsIn('board'), isEmpty);
        expect(backupsIn('tasks'), isEmpty);
        expect(storage.corruptDataBackups, isEmpty);
      });
    });

    group('corrupt box', () {
      test('truncated task JSON loads as no tasks and is backed up', () async {
        const raw = '[{"id": "t1", "name"';
        storage = await restartWith('tasks', 'all', raw);

        expect(await storage.loadTasks(), isEmpty);
        expect(backupsIn('tasks').values, [raw]);
      });

      test('task value that is not a list loads as no tasks', () async {
        const raw = '{"id": "t1"}';
        storage = await restartWith('tasks', 'all', raw);

        expect(await storage.loadTasks(), isEmpty);
        expect(backupsIn('tasks').values, [raw]);
      });

      test('task value that is not a string loads as no tasks', () async {
        storage = await restartWith('tasks', 'all', 42);

        expect(await storage.loadTasks(), isEmpty);
        expect(backupsIn('tasks').values, [42]);
      });

      test('undecodable board loads as no board and is backed up', () async {
        const raw = 'not json';
        storage = await restartWith('board', 'current', raw);

        expect(await storage.loadBoard(), isNull);
        expect(backupsIn('board').values, [raw]);
      });

      test('board without four quadrants loads as no board', () async {
        final json = sampleBoard().toJson();
        json['quadrants'] = (json['quadrants'] as List).take(3).toList();
        final raw = jsonEncode(json);
        storage = await restartWith('board', 'current', raw);

        expect(await storage.loadBoard(), isNull);
        expect(backupsIn('board').values, [raw]);
      });

      test('board with a malformed quadrant loads as no board', () async {
        final json = sampleBoard().toJson();
        (json['quadrants'] as List)[2] = {'id': 'q3', 'name': 'Home', 'color': 'blue'};
        final raw = jsonEncode(json);
        storage = await restartWith('board', 'current', raw);

        expect(await storage.loadBoard(), isNull);
        expect(backupsIn('board').values, [raw]);
      });

      test('a new board does not overwrite the backup', () async {
        const raw = 'not json';
        storage = await restartWith('board', 'current', raw);
        expect(await storage.loadBoard(), isNull);
        await storage.saveBoard(sampleBoard());

        storage = await restart();

        expect((await storage.loadBoard())!.id, 'b1');
        expect(backupsIn('board').values, [raw]);
      });

      test('undecodable templates load as no templates', () async {
        const raw = '[[[';
        storage = await restartWith('templates', 'all', raw);

        expect(await storage.loadTemplates(), isEmpty);
        expect(backupsIn('templates').values, [raw]);
      });

      test('undecodable reminder time falls back to the default', () async {
        const raw = 'garbage';
        storage = await restartWith('settings', 'reminderTime', raw);

        expect(await storage.loadReminderTime(),
            const TimeOfDay(hour: 17, minute: 0));
        expect(backupsIn('settings').values, [raw]);
      });

      test('out of range reminder time falls back to the default', () async {
        final raw = jsonEncode({'hour': 25, 'minute': 0});
        storage = await restartWith('settings', 'reminderTime', raw);

        expect(await storage.loadReminderTime(),
            const TimeOfDay(hour: 17, minute: 0));
        expect(backupsIn('settings').values, [raw]);
      });

      test('bad notification settings keep the good values', () async {
        final raw = jsonEncode({
          'enableMorning': false,
          'enableEvening': 'yes',
          'morningHour': 'eight',
          'eveningHour': 99,
          'eveningMinute': 30,
        });
        storage = await restartWith('settings', 'notificationSettings', raw);

        final settings = await storage.loadNotificationSettings();

        expect(settings['enableMorning'], isFalse);
        expect(settings['enableEvening'], isTrue);
        expect(settings['morningHour'], 8);
        expect(settings['eveningHour'], 17);
        expect(settings['eveningMinute'], 30);
        expect(backupsIn('settings').values, [raw]);
      });

      test('undecodable notification settings fall back to defaults',
          () async {
        const raw = '{"enableMorning": fal';
        storage = await restartWith('settings', 'notificationSettings', raw);

        final settings = await storage.loadNotificationSettings();

        expect(settings['enableMorning'], isTrue);
        expect(settings['morningHour'], 8);
        expect(backupsIn('settings').values, [raw]);
      });

      test('corrupt schema version does not stop init', () async {
        storage = await restartWith('settings', 'schemaVersion', 'two');

        expect(Hive.box('settings').get('schemaVersion'),
            StorageService.CURRENT_SCHEMA_VERSION);
      });
    });

    group('schema', () {
      test('fresh storage records the current schema version', () async {
        expect(Hive.box('settings').get('schemaVersion'),
            StorageService.CURRENT_SCHEMA_VERSION);
      });

      test('v1 tasks are migrated and a bad record does not block the rest',
          () async {
        final completedAt = DateTime.now().subtract(const Duration(days: 1));
        await Hive.box('settings').put('schemaVersion', 1);
        final raw = jsonEncode([
          {
            'id': 't1',
            'quadrantId': 'q1',
            'name': 'Old task',
            'frequency': 'daily',
            'isCompleted': true,
            'completedAt': completedAt.toIso8601String(),
          },
          'junk',
        ]);
        storage = await restartWith('tasks', 'all', raw);

        expect(Hive.box('settings').get('schemaVersion'),
            StorageService.CURRENT_SCHEMA_VERSION);
        final tasks = await storage.loadTasks();
        expect(tasks.single.id, 't1');
        expect(tasks.single.completionHistory, [completedAt]);
        expect(tasks.single.lastCompletedDate, completedAt);
      });
    });

    group('clearAll', () {
      test('removes all stored data', () async {
        await storage.saveBoard(sampleBoard());
        await storage.saveTasks([sampleTask('t1')]);
        await storage.saveTemplates([
          TaskTemplate(
            id: 'tpl1',
            name: 'Stretch',
            quadrantId: 'q2',
            frequency: TaskFrequency.daily,
          ),
        ]);
        await storage.saveReminderTime(const TimeOfDay(hour: 6, minute: 0));
        await storage.saveNotificationSettings({'enableMorning': false});

        await storage.clearAll();
        storage = await restart();

        expect(await storage.loadBoard(), isNull);
        expect(await storage.loadTasks(), isEmpty);
        expect(await storage.loadTemplates(), isEmpty);
        expect(await storage.loadReminderTime(),
            const TimeOfDay(hour: 17, minute: 0));
        expect((await storage.loadNotificationSettings())['enableMorning'],
            isTrue);
        expect(Hive.box('board').isEmpty, isTrue);
        expect(Hive.box('tasks').isEmpty, isTrue);
        expect(Hive.box('templates').isEmpty, isTrue);
        expect(Hive.box('settings').keys, ['schemaVersion']);
      });

      test('also removes backups', () async {
        storage = await restartWith('tasks', 'all', 'not json');
        await storage.loadTasks();
        expect(storage.corruptDataBackups, hasLength(1));

        await storage.clearAll();

        expect(Hive.box('tasks').isEmpty, isTrue);
        expect(storage.corruptDataBackups, isEmpty);
      });
    });

    group('save errors', () {
      test('are not swallowed', () async {
        await Hive.close();

        await expectLater(
          storage.saveTasks([sampleTask('t1')]),
          throwsA(isA<HiveError>()),
        );
        await expectLater(
          storage.saveBoard(sampleBoard()),
          throwsA(isA<HiveError>()),
        );
      });
    });
  });
}
