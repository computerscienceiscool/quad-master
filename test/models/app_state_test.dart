import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:quad_master/models/app_state.dart';
import 'package:quad_master/models/board.dart';
import 'package:quad_master/models/quadrant.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/models/task_template.dart';
import 'package:quad_master/services/storage_service.dart';
import 'package:quad_master/services/notification_service.dart';

/// Mock StorageService that stores data in memory.
/// Extends the real class so methods added later are inherited, not missing.
/// Tasks are stored as JSON copies, and history is trimmed on save as the
/// real service does, so memory and "disk" can be told apart.
class MockStorageService extends StorageService {
  MockStorageService({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  Board? _board;
  List<Map<String, dynamic>> _tasks = [];
  List<TaskTemplate> _templates = [];
  TimeOfDay _reminderTime = const TimeOfDay(hour: 17, minute: 0);
  Map<String, dynamic> _notificationSettings = {};

  /// While set, saveTasks waits for it before storing what it was given.
  Completer<void>? saveGate;
  int saveTasksCalls = 0;
  int clearAllCalls = 0;

  /// Thrown by every save method while set.
  Object? saveError;

  /// Thrown by saveBoard while set.
  Object? saveBoardError;

  /// Thrown by loadTasks while set.
  Object? loadError;

  /// Thrown by clearAll while set.
  Object? clearAllError;

  void _checkSave() {
    if (saveError != null) throw saveError!;
  }

  /// Tasks as they were last saved.
  List<Task> get storedTasks => _tasks.map(Task.fromJson).toList();
  set storedTasks(List<Task> tasks) =>
      _tasks = tasks.map((t) => t.toJson()).toList();

  @override
  Future<void> init() async {}

  @override
  Future<void> saveBoard(Board board) async {
    _checkSave();
    if (saveBoardError != null) throw saveBoardError!;
    _board = Board.fromJson(board.toJson());
  }

  @override
  Future<Board?> loadBoard() async =>
      _board == null ? null : Board.fromJson(_board!.toJson());

  /// The board as it was last saved.
  Board? get storedBoard => _board;

  @override
  Future<void> deleteBoard() async => _board = null;

  @override
  Future<void> saveTasks(List<Task> tasks) async {
    saveTasksCalls++;
    _checkSave();
    for (final task in tasks) {
      task.cleanupOldHistory(now: _now());
    }
    final data = tasks.map((t) => t.toJson()).toList();
    if (saveGate != null) await saveGate!.future;
    _tasks = data;
  }

  @override
  Future<List<Task>> loadTasks() async {
    if (loadError != null) throw loadError!;
    return storedTasks;
  }

  @override
  Future<void> deleteTasks() async => _tasks = [];

  @override
  Future<void> saveTemplates(List<TaskTemplate> templates) async {
    _checkSave();
    _templates = List.from(templates);
  }

  @override
  Future<List<TaskTemplate>> loadTemplates() async => List.from(_templates);

  @override
  Future<void> deleteTemplates() async => _templates = [];

  @override
  Future<void> saveReminderTime(TimeOfDay time) async {
    _checkSave();
    _reminderTime = time;
  }

  @override
  Future<TimeOfDay> loadReminderTime() async => _reminderTime;

  @override
  Future<void> saveNotificationSettings(Map<String, dynamic> settings) async {
    _checkSave();
    _notificationSettings = Map.of(settings);
  }

  @override
  Future<Map<String, dynamic>> loadNotificationSettings() async =>
      Map.of(_notificationSettings);

  /// Notification settings as they were last saved.
  Map<String, dynamic> get storedNotificationSettings => _notificationSettings;
  set storedNotificationSettings(Map<String, dynamic> settings) =>
      _notificationSettings = settings;

  @override
  Future<void> clearAll() async {
    clearAllCalls++;
    if (clearAllError != null) throw clearAllError!;
    _board = null;
    _tasks = [];
    _templates = [];
    _reminderTime = const TimeOfDay(hour: 17, minute: 0);
    _notificationSettings = {};
  }

  @override
  Future<Map<String, dynamic>> exportAllData() async => {};

  @override
  Future<void> importData(Map<String, dynamic> data) async {}
}

/// Mock NotificationService that records what it is asked to do.
/// Extends the real class so methods added later are inherited, not missing.
class MockNotificationService extends NotificationService {
  final List<String> log = [];
  final List<({String taskName, int streak, bool weekly})>
      streakNotifications = [];

  /// While set, scheduleAllReminders waits for it after logging the call.
  Completer<void>? scheduleGate;

  /// Thrown by scheduleAllReminders while set.
  Object? scheduleError;

  int _running = 0;
  int maxConcurrentSchedules = 0;

  /// The remaining-task counts scheduleAllReminders was called with.
  List<int> get scheduledCounts => [
        for (final entry in log)
          if (entry.startsWith('schedule ')) int.parse(entry.substring(9)),
      ];

  @override
  Future<void> init() async {}

  /// The settings last passed to updateSettings.
  Map<String, dynamic>? settings;

  bool permissionResult = true;
  Object? permissionError;

  /// While set, requestPermissions answers with it.
  Completer<bool>? permissionGate;

  @override
  void updateSettings(Map<String, dynamic> settings) {
    log.add('updateSettings');
    this.settings = Map.of(settings);
  }

  @override
  Future<bool> requestPermissions() async {
    log.add('requestPermissions');
    if (permissionError != null) throw permissionError!;
    if (permissionGate != null) return permissionGate!.future;
    return permissionResult;
  }

  @override
  Future<void> scheduleAllReminders(
    int remainingDailyTasks,
    List<Quadrant> quadrants,
    List<Task> allTasks,
  ) async {
    log.add('schedule $remainingDailyTasks');
    _running++;
    if (_running > maxConcurrentSchedules) maxConcurrentSchedules = _running;
    try {
      if (scheduleGate != null) await scheduleGate!.future;
      if (scheduleError != null) throw scheduleError!;
    } finally {
      _running--;
    }
  }

  @override
  Future<void> cancelAll() async => log.add('cancelAll');

  @override
  Future<void> showStreakNotification(
    String taskName,
    int streak, {
    bool weekly = false,
  }) async {
    streakNotifications
        .add((taskName: taskName, streak: streak, weekly: weekly));
  }

  @override
  Future<void> showTestNotification() async {}
}

List<Quadrant> createTestQuadrants() {
  return [
    Quadrant(id: 'q1', name: 'Work', color: Colors.red),
    Quadrant(id: 'q2', name: 'Health', color: Colors.green),
    Quadrant(id: 'q3', name: 'Personal', color: Colors.blue),
    Quadrant(id: 'q4', name: 'Learning', color: Colors.yellow),
  ];
}

Board testBoard() =>
    Board(id: 'b1', name: 'Test', quadrants: createTestQuadrants());

/// Let pending microtasks and zero-length timers run.
Future<void> settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// A stored task for seeding the mock storage.
Task storedTask(
  String id, {
  String quadrantId = 'q1',
  String name = 'Task',
  TaskFrequency frequency = TaskFrequency.daily,
  bool isCompleted = false,
  DateTime? completedAt,
  List<DateTime>? history,
  int currentStreak = 0,
  DateTime? lastCompletedDate,
  int? totalCompletions,
}) =>
    Task(
      id: id,
      quadrantId: quadrantId,
      name: name,
      frequency: frequency,
      isCompleted: isCompleted,
      completedAt: completedAt,
      completionHistory: history,
      currentStreak: currentStreak,
      lastCompletedDate: lastCompletedDate,
      totalCompletions: totalCompletions,
    );

/// [count] consecutive days ending on [lastDay], one completion each at noon.
List<DateTime> consecutiveDays(DateTime lastDay, int count) => [
      for (var i = count - 1; i >= 0; i--)
        DateTime(lastDay.year, lastDay.month, lastDay.day - i, 12),
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Wednesday 7 January 2026, 10:00. The week started on Sunday 4 January.
  late DateTime clock;
  late MockStorageService mockStorage;
  late MockNotificationService mockNotifications;
  late AppState appState;

  /// Seed storage, then start a fresh AppState on it.
  Future<AppState> start({
    Board? board,
    List<Task> tasks = const [],
  }) async {
    appState.dispose();
    if (board != null) await mockStorage.saveBoard(board);
    mockStorage.storedTasks = tasks;
    appState = AppState(mockStorage, mockNotifications, now: () => clock);
    await settle();
    return appState;
  }

  setUp(() async {
    clock = DateTime(2026, 1, 7, 10);
    mockStorage = MockStorageService(now: () => clock);
    mockNotifications = MockNotificationService();
    appState = AppState(mockStorage, mockNotifications, now: () => clock);

    // Wait for initialization
    await settle();
  });

  tearDown(() {
    appState.dispose();
  });

  group('AppState', () {
    group('initialization', () {
      test('starts with no board', () {
        expect(appState.hasBoard, false);
        expect(appState.board, isNull);
      });

      test('starts with empty tasks', () {
        expect(appState.tasks, isEmpty);
      });

      test('becomes initialized', () {
        expect(appState.isInitialized, true);
      });
    });

    group('board management', () {
      test('createBoard creates board with quadrants', () async {
        final quadrants = createTestQuadrants();

        await appState.createBoard('My Board', quadrants);

        expect(appState.hasBoard, true);
        expect(appState.board!.name, 'My Board');
        expect(appState.board!.quadrants, hasLength(4));
        expect(appState.board!.quadrants[0].name, 'Work');
      });

      test('createBoard creates default templates', () async {
        final quadrants = createTestQuadrants();

        await appState.createBoard('My Board', quadrants);

        // Default templates: 2 per quadrant (Quick task + Weekly review)
        expect(appState.templates, hasLength(8));
      });
    });

    group('task management', () {
      setUp(() async {
        await appState.createBoard('Test', createTestQuadrants());
      });

      test('addTask creates task in quadrant', () async {
        final quadrantId = appState.board!.quadrants[0].id;

        await appState.addTask(quadrantId, 'My Task', TaskFrequency.daily);

        expect(appState.tasks, hasLength(1));
        expect(appState.tasks.first.name, 'My Task');
        expect(appState.tasks.first.quadrantId, quadrantId);
        expect(appState.tasks.first.frequency, TaskFrequency.daily);
      });

      test('addTask with invalid quadrantId does nothing', () async {
        await appState.addTask('invalid-id', 'My Task', TaskFrequency.daily);

        expect(appState.tasks, isEmpty);
      });

      test('completeTask marks task completed', () async {
        final quadrantId = appState.board!.quadrants[0].id;
        await appState.addTask(quadrantId, 'Task', TaskFrequency.daily);

        final taskId = appState.tasks.first.id;
        await appState.completeTask(taskId);

        expect(appState.tasks.first.isCompleted, true);
      });

      test('completeTask stores last completed for undo', () async {
        final quadrantId = appState.board!.quadrants[0].id;
        await appState.addTask(quadrantId, 'Task', TaskFrequency.daily);

        final taskId = appState.tasks.first.id;
        await appState.completeTask(taskId);

        expect(appState.lastCompletedTask, isNotNull);
      });

      test('undoComplete restores task', () async {
        final quadrantId = appState.board!.quadrants[0].id;
        await appState.addTask(quadrantId, 'Task', TaskFrequency.daily);

        final taskId = appState.tasks.first.id;
        await appState.completeTask(taskId);
        await appState.undoComplete();

        expect(appState.tasks.first.isCompleted, false);
        expect(appState.lastCompletedTask, isNull);
      });

      test('deleteTask removes task', () async {
        final quadrantId = appState.board!.quadrants[0].id;
        await appState.addTask(quadrantId, 'Task', TaskFrequency.daily);

        final taskId = appState.tasks.first.id;
        await appState.deleteTask(taskId);

        expect(appState.tasks, isEmpty);
      });

      test('updateTask changes task name', () async {
        final quadrantId = appState.board!.quadrants[0].id;
        await appState.addTask(quadrantId, 'Old Name', TaskFrequency.daily);

        final taskId = appState.tasks.first.id;
        await appState.updateTask(taskId, name: 'New Name');

        expect(appState.tasks.first.name, 'New Name');
      });
    });

    group('task filtering', () {
      setUp(() async {
        await appState.createBoard('Test', createTestQuadrants());

        final q1 = appState.board!.quadrants[0].id;
        final q2 = appState.board!.quadrants[1].id;

        await appState.addTask(q1, 'Daily 1', TaskFrequency.daily);
        await appState.addTask(q1, 'Weekly 1', TaskFrequency.weekly);
        await appState.addTask(q2, 'Daily 2', TaskFrequency.daily);
      });

      test('uncompletedDailyTasks returns only uncompleted daily tasks', () {
        final dailyTasks = appState.uncompletedDailyTasks;

        expect(dailyTasks, hasLength(2));
        expect(dailyTasks.every((t) => t.frequency == TaskFrequency.daily), true);
      });

      test('weeklyTasks returns only uncompleted weekly tasks', () {
        final weeklyTasks = appState.weeklyTasks;

        expect(weeklyTasks, hasLength(1));
        expect(weeklyTasks.first.frequency, TaskFrequency.weekly);
      });

      test('getTasksForQuadrant returns tasks for quadrant and frequency', () {
        final q1 = appState.board!.quadrants[0].id;
        final tasks = appState.getTasksForQuadrant(q1, TaskFrequency.daily);

        expect(tasks, hasLength(1));
        expect(tasks.first.name, 'Daily 1');
      });
    });

    group('template management', () {
      setUp(() async {
        await appState.createBoard('Test', createTestQuadrants());
        // Clear default templates for cleaner tests
        for (final t in List.from(appState.templates)) {
          await appState.deleteTemplate(t.id);
        }
      });

      test('addTemplate creates template', () async {
        final quadrantId = appState.board!.quadrants[0].id;

        await appState.addTemplate(quadrantId, 'My Template', TaskFrequency.daily);

        expect(appState.templates, hasLength(1));
        expect(appState.templates.first.name, 'My Template');
      });

      test('addTaskFromTemplate creates task from template', () async {
        final quadrantId = appState.board!.quadrants[0].id;
        await appState.addTemplate(quadrantId, 'Template', TaskFrequency.daily);

        final templateId = appState.templates.first.id;
        await appState.addTaskFromTemplate(templateId);

        expect(appState.tasks, hasLength(1));
        expect(appState.tasks.first.name, 'Template');
      });

      test('saveTaskAsTemplate creates template from task', () async {
        final quadrantId = appState.board!.quadrants[0].id;
        await appState.addTask(quadrantId, 'My Task', TaskFrequency.weekly);

        final taskId = appState.tasks.first.id;
        await appState.saveTaskAsTemplate(taskId);

        expect(appState.templates, hasLength(1));
        expect(appState.templates.first.name, 'My Task');
        expect(appState.templates.first.frequency, TaskFrequency.weekly);
      });

      test('deleteTemplate removes template', () async {
        final quadrantId = appState.board!.quadrants[0].id;
        await appState.addTemplate(quadrantId, 'Template', TaskFrequency.daily);

        final templateId = appState.templates.first.id;
        await appState.deleteTemplate(templateId);

        expect(appState.templates, isEmpty);
      });
    });

    group('undo state', () {
      test('clearUndoState clears last completed', () async {
        await appState.createBoard('Test', createTestQuadrants());

        final quadrantId = appState.board!.quadrants[0].id;
        await appState.addTask(quadrantId, 'Task', TaskFrequency.daily);
        await appState.completeTask(appState.tasks.first.id);

        expect(appState.lastCompletedTask, isNotNull);

        appState.clearUndoState();

        expect(appState.lastCompletedTask, isNull);
      });
    });

    group('completion and undo', () {
      test('undo restores a streak longer than the 90-day history', () async {
        final yesterday = DateTime(2026, 1, 6, 12);
        await start(board: testBoard(), tasks: [
          storedTask('t1',
              history: consecutiveDays(yesterday, 90),
              currentStreak: 120,
              lastCompletedDate: yesterday,
              totalCompletions: 120),
        ]);

        await appState.completeTask('t1');
        expect(appState.tasks.single.currentStreak, 121);
        await appState.undoComplete();

        final task = appState.tasks.single;
        expect(task.isCompleted, false);
        expect(task.completedAt, isNull);
        expect(task.currentStreak, 120);
        expect(task.lastCompletedDate, yesterday);
        expect(task.totalCompletions, 120);
        expect(mockStorage.storedTasks.single.currentStreak, 120);
      });

      test('undo puts back the exact state from before the completion',
          () async {
        // A stored streak the history alone would not give.
        await start(board: testBoard(), tasks: [
          storedTask('t1',
              history: [DateTime(2026, 1, 5), DateTime(2026, 1, 6)],
              currentStreak: 6,
              lastCompletedDate: DateTime(2026, 1, 6),
              totalCompletions: 30),
        ]);

        await appState.completeTask('t1');
        await appState.undoComplete();

        final task = appState.tasks.single;
        expect(task.currentStreak, 6);
        expect(task.completionHistory,
            [DateTime(2026, 1, 5), DateTime(2026, 1, 6)]);
        expect(task.totalCompletions, 30);
      });

      test('undo keeps a name changed during the undo window', () async {
        await start(board: testBoard(), tasks: [storedTask('t1')]);

        await appState.completeTask('t1');
        await appState.updateTask('t1', name: 'Renamed');
        await appState.undoComplete();

        expect(appState.tasks.single.name, 'Renamed');
        expect(appState.tasks.single.isCompleted, false);
      });

      test('undo after the task was deleted clears the undo state', () async {
        await start(board: testBoard(), tasks: [storedTask('t1')]);

        await appState.completeTask('t1');
        await appState.deleteTask('t1');
        await appState.undoComplete();

        expect(appState.tasks, isEmpty);
        expect(appState.lastCompletedTask, isNull);
      });

      test('completeTask ignores a task that is already completed', () async {
        await start(board: testBoard(), tasks: [storedTask('t1')]);

        await appState.completeTask('t1');
        await appState.completeTask('t1');

        final task = appState.tasks.single;
        expect(task.completionHistory, hasLength(1));
        expect(task.currentStreak, 1);
        expect(task.totalCompletions, 1);

        // The undo snapshot is still the state from before the first tap.
        await appState.undoComplete();
        expect(appState.tasks.single.isCompleted, false);
        expect(appState.tasks.single.completionHistory, isEmpty);
      });

      test('overlapping completeTask calls count once', () async {
        await start(board: testBoard(), tasks: [storedTask('t1')]);
        mockStorage.saveGate = Completer<void>();

        final first = appState.completeTask('t1');
        final second = appState.completeTask('t1');
        mockStorage.saveGate!.complete();
        await Future.wait([first, second]);

        final task = appState.tasks.single;
        expect(task.completionHistory, hasLength(1));
        expect(task.currentStreak, 1);
        expect(mockStorage.saveTasksCalls, 1);
      });

      test('undo is available as soon as completeTask is called', () async {
        await start(board: testBoard(), tasks: [storedTask('t1')]);
        mockStorage.saveGate = Completer<void>();

        final done = appState.completeTask('t1');
        expect(appState.lastCompletedTask?.id, 't1');

        mockStorage.saveGate!.complete();
        await done;
      });
    });

    group('day rollover', () {
      test('refreshForToday resets daily tasks from an earlier day', () async {
        await start(board: testBoard(), tasks: [
          storedTask('t1',
              isCompleted: true,
              completedAt: DateTime(2026, 1, 7, 9),
              history: [DateTime(2026, 1, 7, 9)],
              currentStreak: 1,
              lastCompletedDate: DateTime(2026, 1, 7, 9)),
        ]);
        expect(appState.uncompletedDailyTasks, isEmpty);
        var notified = 0;
        appState.addListener(() => notified++);
        mockNotifications.log.clear();

        clock = DateTime(2026, 1, 8, 7);
        await appState.refreshForToday();
        await settle();

        expect(appState.uncompletedDailyTasks.map((t) => t.id), ['t1']);
        expect(appState.tasks.single.currentStreak, 1);
        expect(mockStorage.storedTasks.single.isCompleted, false);
        expect(notified, greaterThan(0));
        expect(mockNotifications.scheduledCounts, [1]);
      });

      test('refreshForToday resets weekly tasks when a new week starts',
          () async {
        await start(board: testBoard(), tasks: [
          storedTask('w1',
              frequency: TaskFrequency.weekly,
              isCompleted: true,
              completedAt: DateTime(2026, 1, 7, 9),
              history: [DateTime(2026, 1, 7, 9)],
              currentStreak: 1,
              lastCompletedDate: DateTime(2026, 1, 7, 9)),
        ]);

        clock = DateTime(2026, 1, 10, 23, 59);
        await appState.refreshForToday();
        expect(appState.tasks.single.isCompleted, true);

        clock = DateTime(2026, 1, 11, 0, 1);
        await appState.refreshForToday();
        expect(appState.tasks.single.isCompleted, false);
        expect(appState.weeklyTasks, hasLength(1));
      });

      test('refreshForToday clears the undo snapshot', () async {
        await start(board: testBoard(), tasks: [storedTask('t1')]);
        await appState.completeTask('t1');
        expect(appState.lastCompletedTask, isNotNull);

        await appState.refreshForToday();

        expect(appState.lastCompletedTask, isNull);
      });

      test('refreshForToday does not save when nothing changed', () async {
        await start(board: testBoard(), tasks: [storedTask('t1')]);
        final saves = mockStorage.saveTasksCalls;

        await appState.refreshForToday();

        expect(mockStorage.saveTasksCalls, saves);
      });

      test('broken streaks are zeroed when tasks are loaded', () async {
        await start(board: testBoard(), tasks: [
          // Daily, last done 1 January: broken by 7 January.
          storedTask('d-broken',
              history: [DateTime(2025, 12, 31), DateTime(2026, 1, 1)],
              currentStreak: 12,
              lastCompletedDate: DateTime(2026, 1, 1)),
          // Daily, last done yesterday: still alive.
          storedTask('d-alive',
              history: [DateTime(2026, 1, 6)],
              currentStreak: 4,
              lastCompletedDate: DateTime(2026, 1, 6)),
          // Weekly, last done in the week of 21 December: broken.
          storedTask('w-broken',
              frequency: TaskFrequency.weekly,
              history: [DateTime(2025, 12, 23)],
              currentStreak: 5,
              lastCompletedDate: DateTime(2025, 12, 23)),
          // Weekly, last done last week (week of 28 December): alive.
          storedTask('w-alive',
              frequency: TaskFrequency.weekly,
              history: [DateTime(2026, 1, 1)],
              currentStreak: 3,
              lastCompletedDate: DateTime(2026, 1, 1)),
        ]);

        int streakOf(String id) =>
            appState.tasks.firstWhere((t) => t.id == id).currentStreak;
        expect(streakOf('d-broken'), 0);
        expect(streakOf('d-alive'), 4);
        expect(streakOf('w-broken'), 0);
        expect(streakOf('w-alive'), 3);
        expect(
          mockStorage.storedTasks.firstWhere((t) => t.id == 'd-broken')
              .currentStreak,
          0,
        );
      });

      test('refreshForToday zeroes a streak that broke since the last check',
          () async {
        await start(board: testBoard(), tasks: [
          storedTask('t1',
              history: [DateTime(2026, 1, 6)],
              currentStreak: 3,
              lastCompletedDate: DateTime(2026, 1, 6)),
        ]);
        expect(appState.tasks.single.currentStreak, 3);

        clock = DateTime(2026, 1, 8, 0, 0, 1);
        await appState.refreshForToday();

        expect(appState.tasks.single.currentStreak, 0);
      });
    });

    group('reminder scheduling', () {
      test('reminders are rescheduled when tasks are added or deleted',
          () async {
        await appState.createBoard('Test', createTestQuadrants());
        await settle();
        expect(mockNotifications.scheduledCounts.last, 0);

        await appState.addTask('q1', 'One', TaskFrequency.daily);
        await settle();
        expect(mockNotifications.scheduledCounts.last, 1);

        final templateId = appState.templates
            .firstWhere((t) => t.frequency == TaskFrequency.daily)
            .id;
        await appState.addTaskFromTemplate(templateId);
        await settle();
        expect(mockNotifications.scheduledCounts.last, 2);

        await appState.deleteTask(appState.tasks.first.id);
        await settle();
        expect(mockNotifications.scheduledCounts.last, 1);
      });

      test('createBoard reschedules reminders', () async {
        mockNotifications.log.clear();

        await appState.createBoard('Test', createTestQuadrants());
        await settle();

        expect(mockNotifications.scheduledCounts, isNotEmpty);
      });

      test('reschedules run one at a time and the last request wins',
          () async {
        await start(board: testBoard(), tasks: [
          storedTask('t1'),
          storedTask('t2'),
          storedTask('t3'),
        ]);
        mockNotifications.log.clear();
        final gate = mockNotifications.scheduleGate = Completer<void>();

        await appState.completeTask('t1');
        await settle();
        await appState.completeTask('t2');
        await appState.completeTask('t3');
        await settle();
        // The first reschedule is still running; the others wait.
        expect(mockNotifications.scheduledCounts, [2]);

        mockNotifications.scheduleGate = null;
        gate.complete();
        await settle();

        // The request for t2 was overtaken by the one for t3, which ran
        // with the counts at the time it ran.
        expect(mockNotifications.scheduledCounts, [2, 0]);
        expect(mockNotifications.maxConcurrentSchedules, 1);
      });

      test('a failed reschedule does not stop later ones', () async {
        await start(board: testBoard(), tasks: [
          storedTask('t1'),
          storedTask('t2'),
        ]);
        mockNotifications.scheduleError = Exception('exact alarms denied');

        await appState.completeTask('t1');
        await settle();
        mockNotifications.scheduleError = null;
        mockNotifications.log.clear();
        await appState.completeTask('t2');
        await settle();

        expect(mockNotifications.scheduledCounts, [0]);
      });
    });

    group('load and save errors', () {
      test('starts empty and reports loadError when loading throws',
          () async {
        mockStorage.loadError = const FileSystemException('box is locked');
        await start(board: testBoard(), tasks: [storedTask('t1')]);

        expect(appState.isInitialized, true);
        expect(appState.hasBoard, false);
        expect(appState.tasks, isEmpty);
        expect(appState.templates, isEmpty);
        expect(appState.loadError, contains('box is locked'));
      });

      test('nothing is written while loadError is set', () async {
        mockStorage.loadError = const FileSystemException('box is locked');
        await start(board: testBoard(), tasks: [storedTask('t1')]);
        mockStorage.loadError = null;

        await appState.createBoard('New', createTestQuadrants());
        await appState.addTask('q1', 'New task', TaskFrequency.daily);

        expect(mockStorage.storedBoard!.name, 'Test');
        expect(mockStorage.storedTasks.map((t) => t.id), ['t1']);
        expect(appState.lastSaveError, isNotNull);
      });

      test('a failed save is reported to listeners instead of thrown',
          () async {
        await start(board: testBoard(), tasks: [storedTask('t1')]);
        var notified = 0;
        appState.addListener(() => notified++);
        mockStorage.saveError = const FileSystemException('disk full');

        await appState.completeTask('t1');

        expect(appState.lastSaveError, contains('disk full'));
        expect(notified, greaterThan(0));
        expect(appState.tasks.single.isCompleted, true);
        expect(mockStorage.storedTasks.single.isCompleted, false);
      });

      test('the next successful save writes the change and clears the error',
          () async {
        await start(board: testBoard(), tasks: [storedTask('t1')]);
        mockStorage.saveError = const FileSystemException('disk full');
        await appState.completeTask('t1');

        mockStorage.saveError = null;
        await appState.addTask('q1', 'Second', TaskFrequency.daily);

        expect(appState.lastSaveError, isNull);
        final stored = mockStorage.storedTasks;
        expect(stored, hasLength(2));
        expect(stored.firstWhere((t) => t.id == 't1').isCompleted, true);
      });

      test('a failed board save is retried by the next save', () async {
        await start(board: testBoard());
        mockStorage.saveBoardError = const FileSystemException('disk full');
        await appState.updateQuadrant('q1', name: 'Career');
        expect(appState.lastSaveError, isNotNull);

        mockStorage.saveBoardError = null;
        await appState.addTask('q1', 'Task', TaskFrequency.daily);

        expect(appState.lastSaveError, isNull);
        expect(mockStorage.storedBoard!.quadrants.first.name, 'Career');
      });

      test('an older save finishing late does not hide a newer failure',
          () async {
        await start(board: testBoard(), tasks: [storedTask('t1')]);
        final gate = mockStorage.saveGate = Completer<void>();
        final first = appState.completeTask('t1');
        await settle();

        mockStorage.saveGate = null;
        mockStorage.saveError = const FileSystemException('disk full');
        await appState.addTask('q1', 'Second', TaskFrequency.daily);
        mockStorage.saveError = null;
        gate.complete();
        await first;

        // The completion was written, the new task was not.
        expect(mockStorage.storedTasks, hasLength(1));
        expect(appState.lastSaveError, contains('disk full'));

        await appState.updateTask('t1', name: 'Renamed');
        expect(appState.lastSaveError, isNull);
        expect(mockStorage.storedTasks, hasLength(2));
      });

      test('a failed save while resetting on load is reported', () async {
        mockStorage.storedTasks = [
          storedTask('t1',
              isCompleted: true,
              completedAt: DateTime(2026, 1, 6, 9),
              history: [DateTime(2026, 1, 6, 9)],
              currentStreak: 1,
              lastCompletedDate: DateTime(2026, 1, 6, 9)),
        ];
        await mockStorage.saveBoard(testBoard());
        mockStorage.saveError = const FileSystemException('disk full');
        appState.dispose();
        appState = AppState(mockStorage, mockNotifications, now: () => clock);
        await settle();

        expect(appState.isInitialized, true);
        expect(appState.tasks.single.isCompleted, false);
        expect(appState.lastSaveError, contains('disk full'));
      });
    });

    group('notification settings', () {
      test('default to the StorageService defaults', () async {
        expect(appState.notificationSettings,
            AppState.defaultNotificationSettings);

        final dir =
            await Directory.systemTemp.createTemp('quad_master_app_state_');
        try {
          Hive.init(dir.path);
          final storage = StorageService();
          await storage.init();
          expect(await storage.loadNotificationSettings(),
              AppState.defaultNotificationSettings);
        } finally {
          await Hive.close();
          await dir.delete(recursive: true);
        }
      });

      test('stored settings are passed on before the first schedule',
          () async {
        mockStorage.storedNotificationSettings = {
          'enableMorning': false,
          'eveningHour': 20,
        };
        mockNotifications.log.clear();
        await start(board: testBoard(), tasks: [storedTask('t1')]);

        final settings = appState.notificationSettings;
        expect(settings['enableMorning'], false);
        expect(settings['eveningHour'], 20);
        expect(settings['enableMidDay'], true);
        expect(mockNotifications.settings, settings);
        final log = mockNotifications.log;
        expect(log.indexOf('updateSettings'), lessThan(log.indexOf('schedule 1')));
      });

      test('updateNotificationSettings saves, passes on and reschedules',
          () async {
        await start(board: testBoard(), tasks: [storedTask('t1')]);
        mockNotifications.log.clear();
        var notified = 0;
        appState.addListener(() => notified++);

        await appState.updateNotificationSettings({
          'enableEvening': false,
          'morningHour': 7,
        });
        await settle();

        expect(appState.notificationSettings['enableEvening'], false);
        expect(appState.notificationSettings['morningHour'], 7);
        expect(appState.notificationSettings['enableMorning'], true);
        expect(mockStorage.storedNotificationSettings['enableEvening'], false);
        expect(mockNotifications.settings!['morningHour'], 7);
        expect(mockNotifications.scheduledCounts, [1]);
        expect(notified, greaterThan(0));
      });

      test('notificationSettings cannot be changed from outside', () {
        expect(() => appState.notificationSettings['enableMorning'] = false,
            throwsUnsupportedError);
      });
    });

    group('notification permission', () {
      test('requestNotificationPermission asks the notification service',
          () async {
        mockNotifications.permissionResult = false;

        expect(await appState.requestNotificationPermission(), false);
        expect(mockNotifications.log, contains('requestPermissions'));
      });

      test('requestNotificationPermission returns false on error', () async {
        mockNotifications.permissionError = Exception('no activity');

        expect(await appState.requestNotificationPermission(), false);
      });

      int requests() => mockNotifications.log
          .where((entry) => entry == 'requestPermissions')
          .length;

      test('is not asked for at startup or when the board is created',
          () async {
        await start(board: testBoard(), tasks: [storedTask('t1')]);
        await appState.completeTask('t1');
        await appState.createBoard('Test', createTestQuadrants());
        await settle();

        expect(requests(), 0);
      });

      test('is asked for when a task is added, once per run', () async {
        await start(board: testBoard());

        await appState.addTask('q1', 'One', TaskFrequency.daily);
        await settle();
        expect(requests(), 1);

        await appState.addTask('q2', 'Two', TaskFrequency.weekly);
        await appState.addTemplate('q1', 'Three', TaskFrequency.daily);
        await appState.addTaskFromTemplate(appState.templates.last.id);
        await settle();
        expect(requests(), 1);
      });

      test('is asked for when a task is added from a template', () async {
        await start(board: testBoard());
        await appState.addTemplate('q1', 'One', TaskFrequency.daily);

        await appState.addTaskFromTemplate(appState.templates.single.id);
        await settle();

        expect(requests(), 1);
      });

      test('is asked for whenever a reminder is switched on', () async {
        await start(board: testBoard(), tasks: [storedTask('t1')]);

        await appState.updateNotificationSettings({'enableMorning': false});
        await appState.updateNotificationSettings({'morningHour': 7});
        await settle();
        expect(requests(), 0);

        await appState.updateNotificationSettings({'enableMorning': true});
        await settle();
        expect(requests(), 1);

        // Already on: nothing is switched on
        await appState.updateNotificationSettings({'enableMorning': true});
        await settle();
        expect(requests(), 1);

        // An explicit switch asks again, even after a task was added
        await appState.addTask('q1', 'One', TaskFrequency.daily);
        await appState.updateNotificationSettings({'enableEvening': false});
        await appState.updateNotificationSettings({'enableEvening': true});
        await settle();
        expect(requests(), 3);
      });

      for (final (name, answer, schedules) in [
        ('a grant reschedules reminders', () => Future.value(true), [1]),
        ('a refusal leaves reminders alone', () => Future.value(false), <int>[]),
        (
          'a failed request leaves reminders alone',
          () => Future<bool>.error(Exception('no activity')),
          <int>[],
        ),
      ]) {
        test(name, () async {
          await start(board: testBoard());
          final gate = mockNotifications.permissionGate = Completer<bool>();
          await appState.addTask('q1', 'One', TaskFrequency.daily);
          await settle();
          expect(requests(), 1);
          mockNotifications.log.clear();

          gate.complete(answer());
          await settle();

          expect(mockNotifications.scheduledCounts, schedules);
          expect(appState.tasks, hasLength(1));
        });
      }
    });

    group('deleteAllData', () {
      test('clears storage, memory and notifications', () async {
        await start(board: testBoard(), tasks: [storedTask('t1')]);
        await appState.completeTask('t1');
        await appState.updateNotificationSettings({'enableMorning': false});
        mockNotifications.log.clear();
        var notified = 0;
        appState.addListener(() => notified++);

        await appState.deleteAllData();

        expect(mockStorage.clearAllCalls, 1);
        expect(mockStorage.storedBoard, isNull);
        expect(appState.hasBoard, false);
        expect(appState.tasks, isEmpty);
        expect(appState.templates, isEmpty);
        expect(appState.lastCompletedTask, isNull);
        expect(appState.notificationSettings,
            AppState.defaultNotificationSettings);
        expect(mockNotifications.log, contains('cancelAll'));
        expect(notified, greaterThan(0));
      });

      test('clears loadError so the app can start over', () async {
        mockStorage.loadError = const FileSystemException('box is locked');
        await start(board: testBoard(), tasks: [storedTask('t1')]);
        mockStorage.loadError = null;

        await appState.deleteAllData();
        await appState.createBoard('Fresh', createTestQuadrants());

        expect(appState.loadError, isNull);
        expect(mockStorage.storedBoard!.name, 'Fresh');
      });

      test('reports a failure to clear storage', () async {
        await start(board: testBoard(), tasks: [storedTask('t1')]);
        mockStorage.clearAllError = const FileSystemException('read only');

        await appState.deleteAllData();

        expect(appState.hasBoard, false);
        expect(appState.lastSaveError, contains('read only'));

        // The next save writes the empty state over the old data.
        mockStorage.clearAllError = null;
        await appState.createBoard('Fresh', createTestQuadrants());
        expect(appState.lastSaveError, isNull);
        expect(mockStorage.storedTasks, isEmpty);
        expect(mockStorage.storedBoard!.name, 'Fresh');
      });
    });

    group('uncompleteTask', () {
      test('reopens a task completed today', () async {
        await start(board: testBoard(), tasks: [
          storedTask('t1',
              history: [DateTime(2026, 1, 6)],
              currentStreak: 1,
              lastCompletedDate: DateTime(2026, 1, 6),
              totalCompletions: 5),
        ]);
        await appState.completeTask('t1');
        expect(appState.tasks.single.currentStreak, 2);
        await settle();
        mockNotifications.log.clear();

        await appState.uncompleteTask('t1');
        await settle();

        final task = appState.tasks.single;
        expect(task.isCompleted, false);
        expect(task.completionHistory, [DateTime(2026, 1, 6)]);
        expect(task.currentStreak, 1);
        expect(task.totalCompletions, 5);
        expect(appState.lastCompletedTask, isNull);
        expect(mockStorage.storedTasks.single.isCompleted, false);
        expect(mockNotifications.scheduledCounts, [1]);
      });

      test('keeps a streak longer than the 90-day history', () async {
        final yesterday = DateTime(2026, 1, 6, 12);
        await start(board: testBoard(), tasks: [
          storedTask('t1',
              history: consecutiveDays(yesterday, 90),
              currentStreak: 120,
              lastCompletedDate: yesterday,
              totalCompletions: 120),
        ]);
        await appState.completeTask('t1');
        appState.clearUndoState();

        await appState.uncompleteTask('t1');

        expect(appState.tasks.single.currentStreak, 120);
        expect(appState.tasks.single.totalCompletions, 120);
      });

      test('reopens a weekly task completed this week', () async {
        await start(board: testBoard(), tasks: [
          storedTask('w1',
              frequency: TaskFrequency.weekly,
              isCompleted: true,
              completedAt: DateTime(2026, 1, 5),
              history: [DateTime(2025, 12, 30), DateTime(2026, 1, 5)],
              currentStreak: 2,
              lastCompletedDate: DateTime(2026, 1, 5)),
        ]);

        await appState.uncompleteTask('w1');

        expect(appState.tasks.single.isCompleted, false);
        expect(appState.tasks.single.currentStreak, 1);
        expect(appState.weeklyTasks, hasLength(1));
      });

      test('ignores a task completed in an earlier day', () async {
        await start(board: testBoard(), tasks: [storedTask('t1')]);
        await appState.completeTask('t1');
        clock = DateTime(2026, 1, 8, 9);

        await appState.uncompleteTask('t1');

        expect(appState.tasks.single.completionHistory, hasLength(1));
      });

      test('ignores a task that is not completed', () async {
        await start(board: testBoard(), tasks: [
          storedTask('t1',
              history: [DateTime(2026, 1, 6)],
              currentStreak: 1,
              lastCompletedDate: DateTime(2026, 1, 6)),
        ]);

        await appState.uncompleteTask('t1');

        expect(appState.tasks.single.completionHistory, hasLength(1));
        expect(appState.tasks.single.currentStreak, 1);
      });
    });

    group('completed task lists', () {
      test('list completed tasks by quadrant and frequency', () async {
        await start(board: testBoard(), tasks: [
          storedTask('d1'),
          storedTask('d2'),
          storedTask('d3', quadrantId: 'q2'),
          storedTask('w1', frequency: TaskFrequency.weekly),
          storedTask('w2', frequency: TaskFrequency.weekly),
        ]);
        await appState.completeTask('d1');
        await appState.completeTask('d3');
        await appState.completeTask('w2');

        List<String> ids(List<Task> tasks) => tasks.map((t) => t.id).toList();
        expect(ids(appState.getCompletedTasksForQuadrant(
            'q1', TaskFrequency.daily)), ['d1']);
        expect(ids(appState.getCompletedTasksForQuadrant(
            'q1', TaskFrequency.weekly)), ['w2']);
        expect(ids(appState.completedDailyTasks), ['d1', 'd3']);
        expect(ids(appState.completedWeeklyTasks), ['w2']);
      });
    });

    group('quadrant stats', () {
      test('getQuadrantStats returns correct counts', () async {
        await appState.createBoard('Test', createTestQuadrants());

        final q1 = appState.board!.quadrants[0].id;
        await appState.addTask(q1, 'Daily 1', TaskFrequency.daily);
        await appState.addTask(q1, 'Daily 2', TaskFrequency.daily);
        await appState.addTask(q1, 'Weekly 1', TaskFrequency.weekly);

        // Complete one daily task
        await appState.completeTask(appState.tasks[0].id);

        final stats = appState.getQuadrantStats(q1);

        // Wednesday: 4 days of the week so far for each daily task
        expect(stats['dailyTotal'], 8);
        expect(stats['dailyCompleted'], 1);
        expect(stats['weeklyTotal'], 1);
        expect(stats['weeklyCompleted'], 0);
      });

      test('daily figures count task-days this week from history', () async {
        await start(board: testBoard(), tasks: [
          // Done Sunday, Monday (twice) and Tuesday, not yet today.
          storedTask('d1', history: [
            DateTime(2026, 1, 4, 8),
            DateTime(2026, 1, 5, 8),
            DateTime(2026, 1, 5, 20),
            DateTime(2026, 1, 6, 8),
          ], currentStreak: 3, lastCompletedDate: DateTime(2026, 1, 6, 8)),
          // Done last Saturday, which is not this week, and today.
          storedTask('d2',
              isCompleted: true,
              completedAt: DateTime(2026, 1, 7, 9),
              history: [DateTime(2026, 1, 3), DateTime(2026, 1, 7, 9)],
              currentStreak: 1,
              lastCompletedDate: DateTime(2026, 1, 7, 9)),
          storedTask('other', quadrantId: 'q2', history: [
            DateTime(2026, 1, 5),
          ], lastCompletedDate: DateTime(2026, 1, 5)),
        ]);

        final stats = appState.getQuadrantStats('q1');

        expect(stats['dailyTotal'], 8);
        expect(stats['dailyCompleted'], 4);
      });

      test('on Sunday the daily figures cover today only', () async {
        clock = DateTime(2026, 1, 11, 18);
        await start(board: testBoard(), tasks: [
          storedTask('d1', history: [DateTime(2026, 1, 10)]),
          storedTask('d2',
              isCompleted: true,
              completedAt: DateTime(2026, 1, 11, 9),
              history: [DateTime(2026, 1, 11, 9)],
              currentStreak: 1,
              lastCompletedDate: DateTime(2026, 1, 11, 9)),
        ]);

        final stats = appState.getQuadrantStats('q1');

        expect(stats['dailyTotal'], 2);
        expect(stats['dailyCompleted'], 1);
      });

      test('weekly figures count weekly tasks done this week', () async {
        await start(board: testBoard(), tasks: [
          storedTask('w1',
              frequency: TaskFrequency.weekly,
              isCompleted: true,
              completedAt: DateTime(2026, 1, 5),
              history: [DateTime(2026, 1, 5)],
              currentStreak: 1,
              lastCompletedDate: DateTime(2026, 1, 5)),
          storedTask('w2', frequency: TaskFrequency.weekly),
        ]);

        final stats = appState.getQuadrantStats('q1');

        expect(stats['weeklyTotal'], 2);
        expect(stats['weeklyCompleted'], 1);
      });

      test('day and week streaks are reported separately', () async {
        await start(board: testBoard(), tasks: [
          storedTask('d30',
              history: [DateTime(2026, 1, 6)],
              currentStreak: 30,
              lastCompletedDate: DateTime(2026, 1, 6)),
          storedTask('d10',
              history: [DateTime(2026, 1, 6)],
              currentStreak: 10,
              lastCompletedDate: DateTime(2026, 1, 6)),
          storedTask('w2',
              frequency: TaskFrequency.weekly,
              history: [DateTime(2026, 1, 1)],
              currentStreak: 2,
              lastCompletedDate: DateTime(2026, 1, 1)),
          storedTask('w5',
              frequency: TaskFrequency.weekly,
              history: [DateTime(2026, 1, 1)],
              currentStreak: 5,
              lastCompletedDate: DateTime(2026, 1, 1)),
        ]);

        final stats = appState.getQuadrantStats('q1');

        expect(stats['averageStreak'], 20);
        expect(stats['bestStreak'], 30);
        expect(stats['averageDailyStreak'], 20);
        expect(stats['bestDailyStreak'], 30);
        expect(stats['averageWeeklyStreak'], 4);
        expect(stats['bestWeeklyStreak'], 5);
      });

      test('an empty quadrant reports zeros', () async {
        await start(board: testBoard());

        final stats = appState.getQuadrantStats('q3');

        expect(stats.values, everyElement(0));
        expect(stats.keys, containsAll(<String>[
          'dailyTotal', 'dailyCompleted', 'weeklyTotal', 'weeklyCompleted',
          'averageStreak', 'bestStreak', 'averageDailyStreak',
          'bestDailyStreak', 'averageWeeklyStreak', 'bestWeeklyStreak',
        ]));
      });

      test('getTaskStats reports totalCompletions beyond the history',
          () async {
        await start(board: testBoard(), tasks: [
          storedTask('t1',
              history: [DateTime(2026, 1, 6)],
              currentStreak: 1,
              lastCompletedDate: DateTime(2026, 1, 6),
              totalCompletions: 250),
        ]);

        expect(appState.getTaskStats('t1')!['totalCompletions'], 250);
      });
    });

    group('streak milestones', () {
      test('a daily milestone is announced in days', () async {
        await start(board: testBoard(), tasks: [
          storedTask('t1',
              name: 'Stretch',
              history: [DateTime(2026, 1, 6)],
              currentStreak: 6,
              lastCompletedDate: DateTime(2026, 1, 6)),
        ]);

        await appState.completeTask('t1');

        expect(mockNotifications.streakNotifications,
            [(taskName: 'Stretch', streak: 7, weekly: false)]);
      });

      test('a weekly milestone is announced in weeks', () async {
        await start(board: testBoard(), tasks: [
          storedTask('w1',
              name: 'Plan week',
              frequency: TaskFrequency.weekly,
              history: [DateTime(2026, 1, 1)],
              currentStreak: 6,
              lastCompletedDate: DateTime(2026, 1, 1)),
        ]);

        await appState.completeTask('w1');

        expect(mockNotifications.streakNotifications,
            [(taskName: 'Plan week', streak: 7, weekly: true)]);
      });
    });

    group('sharing', () {
      setUp(() async {
        await start(board: testBoard(), tasks: [
          storedTask('d1', name: 'Run'),
          storedTask('d2',
              name: 'Read',
              history: [DateTime(2026, 1, 6)],
              currentStreak: 2,
              lastCompletedDate: DateTime(2026, 1, 6)),
          storedTask('w1', name: 'Review', frequency: TaskFrequency.weekly),
        ]);
        await appState.completeTask('d2');
      });

      test('a list marks completed tasks as done', () {
        final text = appState.getShareableText('q1', TaskFrequency.daily);

        expect(text, 'Work - Daily Tasks\n\n'
            '\u2610 Run\n'
            '\u2611 Read \u{1F525}3\n\n'
            '- Quad Master');
      });

      // Share.share asserts that its text is not empty
      test('an empty list still has text to share', () {
        expect(appState.getShareableText('q2', TaskFrequency.weekly),
            'Health - Weekly Tasks\n\nNo tasks yet\n\n- Quad Master');
      });

      test('an unknown quadrant has nothing to share', () {
        expect(appState.getShareableText('gone', TaskFrequency.daily), '');
      });

      test('the board marks completed tasks and leaves out empty sections',
          () {
        final text = appState.getShareableBoardText();

        expect(text, contains('Work\n'));
        expect(text, contains('Daily:\n  \u2610 Run\n  \u2611 Read \u{1F525}3\n'));
        expect(text, contains('Weekly:\n  \u2610 Review\n'));
        // Health has no tasks, so it has no Daily or Weekly section.
        expect(text, contains('Health\n${'-' * 20}\n\nPersonal'));
        expect(text, endsWith('\n- Quad Master\n'));
      });

      test('share text has no em dashes', () {
        final texts = [
          appState.getShareableText('q1', TaskFrequency.daily),
          appState.getShareableBoardText(),
        ];

        for (final text in texts) {
          expect(text, isNot(contains('\u2014')));
        }
      });
    });
  });

  group('timers', () {
    testWidgets('undo expires after 4 seconds', (tester) async {
      final storage = MockStorageService(now: () => DateTime(2026, 1, 7, 10))
        ..storedTasks = [storedTask('t1')];
      await storage.saveBoard(testBoard());
      final state = AppState(storage, MockNotificationService(),
          now: () => DateTime(2026, 1, 7, 10));
      await tester.pump();

      await state.completeTask('t1');
      await tester.pump(const Duration(milliseconds: 3900));
      expect(state.lastCompletedTask, isNotNull);
      await tester.pump(const Duration(milliseconds: 200));
      expect(state.lastCompletedTask, isNull);

      state.dispose();
    });

    testWidgets('an earlier undo timer cannot clear a later undo',
        (tester) async {
      final storage = MockStorageService(now: () => DateTime(2026, 1, 7, 10))
        ..storedTasks = [storedTask('a'), storedTask('b'), storedTask('c')];
      await storage.saveBoard(testBoard());
      final state = AppState(storage, MockNotificationService(),
          now: () => DateTime(2026, 1, 7, 10));
      await tester.pump();

      // A and B are ticked while A's save is still in progress.
      storage.saveGate = Completer<void>();
      final a = state.completeTask('a');
      await tester.pump(const Duration(milliseconds: 5));
      final b = state.completeTask('b');
      storage.saveGate!.complete();
      storage.saveGate = null;
      await a;
      await b;

      // C is ticked shortly before A's and B's undo windows end.
      await tester.pump(const Duration(milliseconds: 3700));
      await state.completeTask('c');
      await tester.pump(const Duration(milliseconds: 500));
      expect(state.lastCompletedTask?.id, 'c');

      await tester.pump(const Duration(seconds: 4));
      expect(state.lastCompletedTask, isNull);

      state.dispose();
    });

    testWidgets('tasks reset at local midnight and the timer re-arms',
        (tester) async {
      var now = DateTime(2026, 1, 7, 23);
      final storage = MockStorageService(now: () => now)
        ..storedTasks = [
          storedTask('t1',
              isCompleted: true,
              completedAt: DateTime(2026, 1, 7, 9),
              history: [DateTime(2026, 1, 7, 9)],
              currentStreak: 1,
              lastCompletedDate: DateTime(2026, 1, 7, 9)),
        ];
      await storage.saveBoard(testBoard());
      final state =
          AppState(storage, MockNotificationService(), now: () => now);
      await tester.pump();
      expect(state.tasks.single.isCompleted, true);

      // One hour to midnight. Nothing happens a minute before it.
      now = DateTime(2026, 1, 7, 23, 59);
      await tester.pump(const Duration(minutes: 59));
      expect(state.tasks.single.isCompleted, true);

      now = DateTime(2026, 1, 8);
      await tester.pump(const Duration(minutes: 1));
      expect(state.tasks.single.isCompleted, false);

      // The timer is armed again for the following midnight.
      await state.completeTask('t1');
      await tester.pump(const Duration(seconds: 5));
      expect(state.tasks.single.isCompleted, true);
      now = DateTime(2026, 1, 9);
      await tester.pump(const Duration(hours: 24));
      expect(state.tasks.single.isCompleted, false);

      state.dispose();
    });

    testWidgets('the midnight timer uses the calendar day length',
        (tester) async {
      // 00:30 on 8 March 2026. With TZ=America/New_York that day has 23
      // hours, so midnight is 22.5 hours away, not 23.5.
      var now = DateTime(2026, 3, 8, 0, 30);
      final untilMidnight = DateTime(2026, 3, 9).difference(now);
      final storage = MockStorageService(now: () => now)
        ..storedTasks = [
          storedTask('t1',
              isCompleted: true,
              completedAt: DateTime(2026, 3, 8, 0, 10),
              history: [DateTime(2026, 3, 8, 0, 10)],
              currentStreak: 1,
              lastCompletedDate: DateTime(2026, 3, 8, 0, 10)),
        ];
      await storage.saveBoard(testBoard());
      final state =
          AppState(storage, MockNotificationService(), now: () => now);
      await tester.pump();

      now = DateTime(2026, 3, 9);
      await tester.pump(untilMidnight - const Duration(seconds: 1));
      expect(state.tasks.single.isCompleted, true);
      await tester.pump(const Duration(seconds: 1));
      expect(state.tasks.single.isCompleted, false);

      state.dispose();
    });

    testWidgets('dispose cancels the midnight timer', (tester) async {
      final storage = MockStorageService(now: () => DateTime(2026, 1, 7, 10));
      final state = AppState(storage, MockNotificationService(),
          now: () => DateTime(2026, 1, 7, 10));
      await tester.pump();

      state.dispose();
      // testWidgets fails the test if a timer is still pending here.
    });

    testWidgets('dispose cancels the undo timer', (tester) async {
      final storage = MockStorageService(now: () => DateTime(2026, 1, 7, 10))
        ..storedTasks = [storedTask('t1')];
      await storage.saveBoard(testBoard());
      final state = AppState(storage, MockNotificationService(),
          now: () => DateTime(2026, 1, 7, 10));
      await tester.pump();

      await state.completeTask('t1');
      state.dispose();
      // testWidgets fails the test if a timer is still pending here.
    });
  });
}
