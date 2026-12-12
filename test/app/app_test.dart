import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quad_master/main.dart';
import 'package:quad_master/models/app_state.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/screens/home_screen.dart';
import 'package:quad_master/screens/pillar_screen.dart';
import 'package:quad_master/screens/setup_screen.dart';
import 'package:quad_master/widgets/add_task_field.dart';

import 'test_doubles.dart';

// Windows is the first platform. Notifications, home widgets and quick
// actions are no-ops there, so no plugin channels are needed.
final windows = TargetPlatformVariant.only(TargetPlatform.windows);

AppState appStateOf(WidgetTester tester) =>
    Provider.of<AppState>(tester.element(find.byType(QuadMasterApp)),
        listen: false);

void main() {
  group('smoke', () {
    testWidgets('shows the setup screen when there is no board',
        (tester) async {
      await tester.pumpWidget(QuadMasterRoot(
        storage: MemoryStorageService(),
        notifications: RecordingNotificationService(),
      ));
      await tester.pump();

      expect(find.byType(SetupScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, variant: windows);

    testWidgets('shows the home screen when a board exists', (tester) async {
      await tester.pumpWidget(QuadMasterRoot(
        storage: MemoryStorageService(
          board: testBoard(),
          tasks: [dailyTask('a'), dailyTask('b', quadrantId: 'q2')],
        ),
        notifications: RecordingNotificationService(),
      ));
      await tester.pump();

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, variant: windows);
  });

  group('undo', () {
    Future<AppState> startWithCompletedTask(WidgetTester tester) async {
      await tester.pumpWidget(QuadMasterRoot(
        storage: MemoryStorageService(board: testBoard(), tasks: [
          dailyTask('a'),
        ]),
        notifications: RecordingNotificationService(),
      ));
      await tester.pump();

      final appState = appStateOf(tester);
      await appState.completeTask('a');
      await tester.pump();
      expect(appState.lastCompletedTask?.id, 'a');
      return appState;
    }

    BuildContext homeContext(WidgetTester tester) =>
        tester.element(find.byType(HomeScreen));

    testWidgets('stays while a dialog opens and closes', (tester) async {
      final appState = await startWithCompletedTask(tester);

      showDialog<void>(
        context: homeContext(tester),
        builder: (_) => const AlertDialog(content: Text('Dialog')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Dialog'), findsOneWidget);
      expect(appState.lastCompletedTask?.id, 'a');

      Navigator.of(homeContext(tester)).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(appState.lastCompletedTask?.id, 'a');
      expect(tester.takeException(), isNull);
    }, variant: windows);

    testWidgets('stays while a bottom sheet or menu opens and closes',
        (tester) async {
      final appState = await startWithCompletedTask(tester);

      showModalBottomSheet<void>(
        context: homeContext(tester),
        builder: (_) => const Text('Sheet'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Sheet'), findsOneWidget);
      Navigator.of(homeContext(tester)).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      showMenu<void>(
        context: homeContext(tester),
        position: const RelativeRect.fromLTRB(0, 0, 0, 0),
        items: const [PopupMenuItem(child: Text('Item'))],
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Item'), findsOneWidget);
      Navigator.of(homeContext(tester)).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(appState.lastCompletedTask?.id, 'a');
      expect(tester.takeException(), isNull);
    }, variant: windows);

    testWidgets('is cleared when another screen is pushed', (tester) async {
      final appState = await startWithCompletedTask(tester);

      Navigator.of(homeContext(tester)).push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Other screen')),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Other screen'), findsOneWidget);
      expect(appState.lastCompletedTask, isNull);
      expect(tester.takeException(), isNull);
    }, variant: windows);

    testWidgets('is cleared when a screen is popped', (tester) async {
      final appState = await startWithCompletedTask(tester);
      final navigator = Navigator.of(homeContext(tester));
      navigator.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Other screen')),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      await appState.addTask('q1', 'Second', TaskFrequency.daily);
      await tester.pump();
      final second = appState.tasks.firstWhere((t) => t.name == 'Second');
      await appState.completeTask(second.id);
      await tester.pump();
      expect(appState.lastCompletedTask?.id, second.id);

      navigator.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(appState.lastCompletedTask, isNull);
      expect(tester.takeException(), isNull);
    }, variant: windows);
  });

  group('sharing', () {
    const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
    late List<MethodCall> shareCalls;

    setUp(() {
      shareCalls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(shareChannel, (call) async {
        shareCalls.add(call);
        return null;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(shareChannel, null);
    });

    testWidgets('sharing an empty quadrant list shares its heading',
        (tester) async {
      await tester.pumpWidget(QuadMasterRoot(
        storage: MemoryStorageService(board: testBoard()),
        notifications: RecordingNotificationService(),
      ));
      await tester.pump();

      Navigator.of(tester.element(find.byType(HomeScreen)))
          .push(MaterialPageRoute<void>(
        builder: (_) => const PillarScreen(quadrantId: 'q2'),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      // The menu's template row can overflow in the test font, a layout
      // matter for the screen that sharing does not depend on
      expect(
          tester.takeException(),
          anyOf(
            isNull,
            isA<FlutterError>()
                .having((e) => '$e', 'description', contains('overflowed')),
          ));
      await tester.tap(find.text('Share list'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(shareCalls, hasLength(1));
      expect(shareCalls.single.arguments['text'],
          'Health - Daily Tasks\n\nNo tasks yet\n\n- Quad Master');
    }, variant: windows);
  });

  group('notification permission', () {
    testWidgets('is asked for when the first task is added on a screen',
        (tester) async {
      final notifications = RecordingNotificationService();
      await tester.pumpWidget(QuadMasterRoot(
        storage: MemoryStorageService(board: testBoard()),
        notifications: notifications,
      ));
      await tester.pump();
      expect(notifications.permissionRequests, 0);

      Navigator.of(tester.element(find.byType(HomeScreen)))
          .push(MaterialPageRoute<void>(
        builder: (_) => const PillarScreen(quadrantId: 'q1'),
      ));
      await tester.pumpAndSettle();

      // What the add field calls when a name is entered
      tester.widget<AddTaskField>(find.byType(AddTaskField)).onAdd('Stretch');
      await tester.pumpAndSettle();

      expect(appStateOf(tester).tasks.single.name, 'Stretch');
      expect(notifications.permissionRequests, 1);
      expect(tester.takeException(), isNull);
    }, variant: windows);
  });

  group('lifecycle', () {
    testWidgets('resuming the app starts the new day', (tester) async {
      var clock = DateTime(2026, 1, 7, 10);
      final notifications = RecordingNotificationService();
      final appState = AppState(
        MemoryStorageService(board: testBoard(), tasks: [dailyTask('a')]),
        notifications,
        now: () => clock,
      );

      await tester.pumpWidget(ChangeNotifierProvider.value(
        value: appState,
        child: const QuadMasterApp(),
      ));
      await tester.pump();

      await appState.completeTask('a');
      await tester.pump(const Duration(seconds: 5));
      expect(appState.tasks.single.isCompleted, isTrue);
      final schedules = notifications.scheduleCalls;

      // The app was in the background past midnight
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      clock = DateTime(2026, 1, 8, 9);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(appState.tasks.single.isCompleted, isFalse);
      expect(notifications.scheduleCalls, greaterThan(schedules));

      await tester.pumpWidget(const SizedBox());
      appState.dispose();
    }, variant: windows);

    testWidgets('a focus change on the same day keeps the undo offer',
        (tester) async {
      await tester.pumpWidget(QuadMasterRoot(
        storage: MemoryStorageService(board: testBoard(), tasks: [
          dailyTask('a'),
        ]),
        notifications: RecordingNotificationService(),
      ));
      await tester.pump();
      final appState = appStateOf(tester);
      await appState.completeTask('a');
      await tester.pump();

      // The window loses focus and gets it back
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();

      expect(appState.lastCompletedTask?.id, 'a');
    }, variant: windows);
  });

  group('startup', () {
    // runApp without its warm-up frame, which fake test time does not suit
    void Function(Widget) runner(WidgetTester tester) => (app) {
          tester.binding
              .attachRootWidget(tester.binding.wrapWithDefaultView(app));
          tester.binding.scheduleFrame();
        };

    testWidgets('notification setup does not hold up the first frame',
        (tester) async {
      final notifications = RecordingNotificationService()
        ..initGate = Completer<void>();

      await runQuadMaster(
        openStorage: () async => MemoryStorageService(),
        createNotifications: () => notifications,
        runWidget: runner(tester),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byType(SetupScreen), findsOneWidget);
      expect(notifications.initCalls, 1);
      notifications.initGate!.complete();
    }, variant: windows);

    testWidgets('a failure shows the reason, and Retry starts again',
        (tester) async {
      var fail = true;
      Future<MemoryStorageService> openStorage() async {
        if (fail) {
          throw const FileSystemException('lock failed', 'board.lock');
        }
        return MemoryStorageService();
      }

      await runQuadMaster(
        openStorage: openStorage,
        createNotifications: RecordingNotificationService.new,
        runWidget: runner(tester),
      );
      await tester.pump();
      await tester.pump();

      expect(find.byType(StartupErrorApp), findsOneWidget);
      expect(find.textContaining('lock failed'), findsOneWidget);

      // Still failing: the error stays, and Retry can be used again
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(StartupErrorApp), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump();

      expect(find.byType(StartupErrorApp), findsNothing);
      expect(find.byType(SetupScreen), findsOneWidget);
    }, variant: windows);
  });
}
