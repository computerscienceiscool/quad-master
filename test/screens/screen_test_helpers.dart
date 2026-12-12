import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quad_master/models/app_state.dart';
import 'package:quad_master/models/board.dart';
import 'package:quad_master/models/quadrant.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/models/task_template.dart';
import 'package:quad_master/services/notification_service.dart';
import 'package:quad_master/services/storage_service.dart';

/// Small phone (iPhone SE first generation) in logical pixels.
const Size phoneSize = Size(320, 568);

/// Common desktop window in logical pixels.
const Size desktopSize = Size(1280, 720);

/// Height of a soft keyboard on a small phone, in logical pixels.
const double phoneKeyboardHeight = 260;

/// In-memory storage that never touches Hive.
class FakeStorageService extends StorageService {
  FakeStorageService({
    this.board,
    List<Task>? tasks,
    List<TaskTemplate>? templates,
  })  : tasks = tasks ?? [],
        templates = templates ?? [];

  Board? board;
  List<Task> tasks;
  List<TaskTemplate> templates;
  TimeOfDay reminderTime = const TimeOfDay(hour: 17, minute: 0);
  int boardSaves = 0;

  @override
  Future<void> init() async {}

  @override
  Future<void> saveBoard(Board board) async {
    this.board = board;
    boardSaves++;
  }

  @override
  Future<Board?> loadBoard() async => board;

  @override
  Future<void> deleteBoard() async => board = null;

  @override
  Future<void> saveTasks(List<Task> tasks) async => this.tasks = List.of(tasks);

  @override
  Future<List<Task>> loadTasks() async => List.of(tasks);

  @override
  Future<void> deleteTasks() async => tasks = [];

  @override
  Future<void> saveTemplates(List<TaskTemplate> templates) async =>
      this.templates = List.of(templates);

  @override
  Future<List<TaskTemplate>> loadTemplates() async => List.of(templates);

  @override
  Future<void> deleteTemplates() async => templates = [];

  @override
  Future<void> saveReminderTime(TimeOfDay time) async => reminderTime = time;

  @override
  Future<TimeOfDay> loadReminderTime() async => reminderTime;

  @override
  Future<void> saveNotificationSettings(Map<String, dynamic> settings) async {}

  @override
  Future<Map<String, dynamic>> loadNotificationSettings() async => {};

  @override
  Future<void> clearAll() async {
    board = null;
    tasks = [];
    templates = [];
  }
}

/// Notification service that schedules and shows nothing.
class FakeNotificationService extends NotificationService {
  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermissions() async => true;

  @override
  Future<void> scheduleAllReminders(
    int remainingDailyTasks,
    List<Quadrant> quadrants,
    List<Task> allTasks,
  ) async {}

  @override
  Future<void> showStreakNotification(
    String taskName,
    int streak, {
    bool weekly = false,
  }) async {}

  @override
  Future<void> cancelAll() async {}

  @override
  Future<void> showTestNotification() async {}
}

/// A board with four quadrants in the default palette order.
Board testBoard({List<String>? names}) {
  final quadrantNames = names ?? ['Work', 'Health', 'Personal', 'Learning'];
  const colors = [
    Color(0xFFFFEB3B),
    Color(0xFFF44336),
    Color(0xFF4CAF50),
    Color(0xFF2196F3),
  ];
  return Board(
    id: 'board',
    name: 'My Board',
    quadrants: List.generate(
      4,
      (i) => Quadrant(id: 'q${i + 1}', name: quadrantNames[i], color: colors[i]),
    ),
  );
}

/// Sets the test window to [size] at a device pixel ratio of 1, with a soft
/// keyboard of [keyboardHeight] covering the bottom of the window.
void setWindow(
  WidgetTester tester,
  Size size, {
  double keyboardHeight = 0,
}) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  tester.view.viewInsets = FakeViewPadding(bottom: keyboardHeight);
  addTearDown(tester.view.reset);
}

/// Pumps [screen] inside a MaterialApp backed by a real AppState that uses
/// the fake services, and returns that AppState once it has loaded.
Future<AppState> pumpScreen(
  WidgetTester tester,
  Widget screen, {
  FakeStorageService? storage,
  Size size = phoneSize,
  double keyboardHeight = 0,
}) async {
  setWindow(tester, size, keyboardHeight: keyboardHeight);
  final appState = AppState(
    storage ?? FakeStorageService(),
    FakeNotificationService(),
  );
  // The provider owns the AppState, so unmounting the tree disposes it and
  // cancels its midnight and undo timers before the test ends.
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>(
      key: UniqueKey(),
      create: (_) => appState,
      lazy: false,
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pump();
  expect(appState.isInitialized, isTrue);
  return appState;
}

/// The rectangle of the window that the keyboard does not cover.
Rect visibleArea(WidgetTester tester) {
  final view = tester.view;
  final size = view.physicalSize / view.devicePixelRatio;
  final keyboard = view.viewInsets.bottom / view.devicePixelRatio;
  return Rect.fromLTWH(0, 0, size.width, size.height - keyboard);
}

/// Expects the widget found by [finder] to lie fully inside the part of the
/// window the keyboard does not cover.
void expectFullyVisible(WidgetTester tester, Finder finder) {
  final rect = tester.getRect(finder);
  final area = visibleArea(tester);
  expect(
    area.contains(rect.topLeft) && area.contains(rect.bottomRight - const Offset(0.01, 0.01)),
    isTrue,
    reason: '$rect is not inside the visible area $area',
  );
}
