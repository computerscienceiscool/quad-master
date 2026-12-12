import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quad_master/models/app_state.dart';
import 'package:quad_master/models/board.dart';
import 'package:quad_master/models/quadrant.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/models/task_template.dart';
import 'package:quad_master/services/notification_service.dart';
import 'package:quad_master/services/storage_service.dart';

/// In-memory storage for widget tests. Extends the real service so methods
/// added to it later are inherited instead of breaking the build.
class FakeStorageService extends StorageService {
  FakeStorageService({
    this.board,
    List<Task>? tasks,
    List<TaskTemplate>? templates,
  })  : tasks = tasks ?? <Task>[],
        templates = templates ?? <TaskTemplate>[];

  Board? board;
  List<Task> tasks;
  List<TaskTemplate> templates;
  TimeOfDay reminderTime = const TimeOfDay(hour: 17, minute: 0);
  Map<String, dynamic> notificationSettings = <String, dynamic>{};

  @override
  Future<void> init() async {}

  @override
  Future<void> saveBoard(Board board) async => this.board = board;

  @override
  Future<Board?> loadBoard() async => board;

  @override
  Future<void> deleteBoard() async => board = null;

  @override
  Future<void> saveTasks(List<Task> tasks) async => this.tasks = List.of(tasks);

  @override
  Future<List<Task>> loadTasks() async => List.of(tasks);

  @override
  Future<void> deleteTasks() async => tasks = <Task>[];

  @override
  Future<void> saveTemplates(List<TaskTemplate> templates) async =>
      this.templates = List.of(templates);

  @override
  Future<List<TaskTemplate>> loadTemplates() async => List.of(templates);

  @override
  Future<void> deleteTemplates() async => templates = <TaskTemplate>[];

  @override
  Future<void> saveReminderTime(TimeOfDay time) async => reminderTime = time;

  @override
  Future<TimeOfDay> loadReminderTime() async => reminderTime;

  @override
  Future<void> saveNotificationSettings(Map<String, dynamic> settings) async =>
      notificationSettings = settings;

  @override
  Future<Map<String, dynamic>> loadNotificationSettings() async =>
      notificationSettings;

  @override
  Future<void> clearAll() async {
    board = null;
    tasks = <Task>[];
    templates = <TaskTemplate>[];
  }

  @override
  Future<Map<String, dynamic>> exportAllData() async => <String, dynamic>{};

  @override
  Future<void> importData(Map<String, dynamic> data) async {}
}

/// Notification service that never reaches the platform plugin.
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

  // The optional [weekly] keeps this a valid override whether or not the
  // real method takes it.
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

/// Answers the home_widget plugin channels so HomeScreen can run in tests.
void mockPlatformChannels() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final name in ['home_widget', 'home_widget/updates']) {
    messenger.setMockMethodCallHandler(
      MethodChannel(name),
      (call) async => null,
    );
  }
}

/// Window sizes the layout must hold at.
const Size smallPhone = Size(320, 568);
const Size kindleLandscape = Size(1024, 600);
const Size desktop = Size(1280, 720);
const Size phoneLandscape = Size(780, 360);

const List<Size> layoutSizes = [smallPhone, kindleLandscape, desktop];

/// Sets the test window size, text scale and system insets.
void setSurface(
  WidgetTester tester,
  Size size, {
  double textScale = 1.0,
  FakeViewPadding padding = FakeViewPadding.zero,
  FakeViewPadding viewInsets = FakeViewPadding.zero,
}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  tester.view.viewInsets = viewInsets;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

String describeSurface(Size size, double textScale) =>
    '${size.width.toInt()}x${size.height.toInt()} at text scale $textScale';

const Color yellow = Color(0xFFFFEB3B);
const Color red = Color(0xFFF44336);
const Color green = Color(0xFF4CAF50);
const Color blue = Color(0xFF2196F3);

List<Quadrant> sampleQuadrants({List<String>? names}) {
  final n = names ?? const ['Health', 'Work', 'Family', 'Growth'];
  return [
    Quadrant(id: 'q1', name: n[0], color: yellow),
    Quadrant(id: 'q2', name: n[1], color: red),
    Quadrant(id: 'q3', name: n[2], color: green),
    Quadrant(id: 'q4', name: n[3], color: blue),
  ];
}

Board sampleBoard({List<String>? names}) =>
    Board(id: 'b1', name: 'Board', quadrants: sampleQuadrants(names: names));

Task sampleTask(
  String id,
  String quadrantId, {
  TaskFrequency frequency = TaskFrequency.daily,
  String? name,
  bool completed = false,
}) =>
    Task(
      id: id,
      quadrantId: quadrantId,
      name: name ?? 'Task $id',
      frequency: frequency,
      isCompleted: completed,
      completedAt: completed ? DateTime.now() : null,
    );

/// Builds the app around [home] with an AppState backed by [storage] and
/// waits for the state to finish loading.
///
/// The provider owns the AppState, so unmounting the tree disposes it and
/// cancels its timers. The test binding unmounts the tree when the test body
/// ends and only then checks for pending timers. The key is new on every
/// call, so a second call in one test replaces the first tree and disposes
/// its AppState instead of keeping it.
Future<AppState> pumpApp(
  WidgetTester tester,
  Widget home, {
  FakeStorageService? storage,
  TargetPlatform? platform,
}) async {
  final appState = AppState(
    storage ?? FakeStorageService(board: sampleBoard()),
    FakeNotificationService(),
  );
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>(
      key: UniqueKey(),
      create: (_) => appState,
      lazy: false,
      child: MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          platform: platform,
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.amber),
        ),
        home: home,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return appState;
}

/// Vertical scrollables, in tree order. The topmost route's comes last.
Finder verticalScrollables() => find.byWidgetPredicate((widget) =>
    widget is Scrollable &&
    axisDirectionToAxis(widget.axisDirection) == Axis.vertical);

/// True when a tap at the centre of [finder] reaches it.
bool isHitAt(WidgetTester tester, Finder finder) {
  final target = tester.renderObject(finder);
  final center = tester.getCenter(finder);
  return tester.hitTestOnBinding(center).path.any((e) => e.target == target);
}

/// True when [inner] lies fully inside the circle of [circle]'s bounds.
bool rectInsideCircle(Rect inner, Rect circle, {double tolerance = 0.5}) {
  final center = circle.center;
  final radius = circle.shortestSide / 2 + tolerance;
  for (final corner in [
    inner.topLeft,
    inner.topRight,
    inner.bottomLeft,
    inner.bottomRight,
  ]) {
    if ((corner - center).distance > radius) return false;
  }
  return true;
}

/// True when [rect] and the circle of [circle]'s bounds share any area.
bool rectTouchesCircle(Rect rect, Rect circle) {
  final center = circle.center;
  final radius = circle.shortestSide / 2;
  final nearest = Offset(
    center.dx.clamp(rect.left, rect.right),
    center.dy.clamp(rect.top, rect.bottom),
  );
  return (nearest - center).distance < radius;
}

/// WCAG contrast ratio between two opaque colours.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}
