import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/models/task_template.dart';
import 'package:quad_master/screens/daily_screen.dart';
import 'package:quad_master/screens/home_screen.dart';
import 'package:quad_master/screens/pillar_screen.dart';
import 'package:quad_master/screens/weekly_screen.dart';
import 'package:quad_master/widgets/add_task_field.dart';
import 'package:quad_master/widgets/center_circle.dart';
import 'package:quad_master/widgets/quadrant_tile.dart';
import 'package:quad_master/widgets/task_item.dart';

import 'test_harness.dart';

/// True when the primary focus is [finder]'s element or inside it.
bool focusIsIn(Finder finder) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null) return false;
  final targets = finder.evaluate().toSet();
  if (targets.contains(focused)) return true;
  var found = false;
  (focused as Element).visitAncestorElements((element) {
    if (targets.contains(element)) {
      found = true;
      return false;
    }
    return true;
  });
  return found;
}

/// True when the primary focus is an ancestor of [finder], such as the
/// menu item that holds a label.
bool focusHas(Finder finder) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null) return false;
  final targets = finder.evaluate().toSet();
  var found = false;
  void visit(Element element) {
    if (found) return;
    if (targets.contains(element)) {
      found = true;
    } else {
      element.visitChildren(visit);
    }
  }

  (focused as Element).visitChildren(visit);
  return found;
}

/// Presses Tab until [finder] holds focus. Fails after [limit] presses.
Future<void> tabTo(WidgetTester tester, Finder finder, {int limit = 30}) async {
  for (var i = 0; i < limit; i++) {
    if (focusIsIn(finder)) return;
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
  }
  expect(focusIsIn(finder), isTrue, reason: 'Tab never reached $finder');
}

/// One half of the centre circle: the Expanded slot that holds [label].
Finder half(String label) => find
    .ancestor(
      of: find.text(label),
      matching: find.descendant(
        of: find.byType(CenterCircle),
        matching: find.byType(Expanded),
      ),
    )
    .first;

Finder checkboxOf(String taskName) => find
    .descendant(
      of: find.widgetWithText(TaskItem, taskName),
      matching: find.byType(FocusableActionDetector),
    )
    .first;

Future<void> rightClick(WidgetTester tester, Offset position) async {
  await tester.tapAt(position,
      buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
  await tester.pumpAndSettle();
}

FakeStorageService pillarStorage() => FakeStorageService(
      board: sampleBoard(),
      tasks: [
        sampleTask('a', 'q1', name: 'Stretch'),
        sampleTask('b', 'q1', name: 'Read'),
      ],
    );

void main() {
  setUpAll(mockPlatformChannels);

  group('Home keyboard access (063)', () {
    testWidgets('Tab reaches all four tiles and both circle halves',
        (tester) async {
      setSurface(tester, desktop);
      await pumpApp(tester, const HomeScreen(), platform: TargetPlatform.windows);

      for (var i = 0; i < 4; i++) {
        await tabTo(tester, find.byType(QuadrantTile).at(i));
      }
      await tabTo(tester, half('Daily'));
      await tabTo(tester, half('Weekly'));
    });

    testWidgets('Enter on a tile opens its quadrant', (tester) async {
      setSurface(tester, desktop);
      await pumpApp(tester, const HomeScreen(), platform: TargetPlatform.windows);

      await tabTo(tester, find.byType(QuadrantTile).at(2));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(tester.widget<PillarScreen>(find.byType(PillarScreen)).quadrantId, 'q3');
    });

    testWidgets('Space on the circle halves opens Daily and Weekly',
        (tester) async {
      setSurface(tester, desktop);
      await pumpApp(tester, const HomeScreen(), platform: TargetPlatform.windows);

      await tabTo(tester, half('Daily'));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(find.byType(DailyScreen), findsOneWidget);

      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();

      await tabTo(tester, half('Weekly'));
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(find.byType(WeeklyScreen), findsOneWidget);
    });

    testWidgets('tiles and halves are buttons with a click cursor',
        (tester) async {
      final semantics = tester.ensureSemantics();
      setSurface(tester, desktop);
      await pumpApp(tester, const HomeScreen(), platform: TargetPlatform.windows);

      final targets = [
        for (var i = 0; i < 4; i++) find.byType(QuadrantTile).at(i),
        half('Daily'),
        half('Weekly'),
      ];
      for (final target in targets) {
        expect(
          tester.getSemantics(target),
          containsSemantics(isButton: true, isFocusable: true, hasTapAction: true),
        );
        expect(
          find.descendant(
            of: target,
            matching: find.byWidgetPredicate((widget) =>
                widget is MouseRegion && widget.cursor == SystemMouseCursors.click),
          ),
          findsWidgets,
        );
      }
      semantics.dispose();
    });
  });

  group('task options by mouse and keyboard (063)', () {
    testWidgets('right-click opens Edit, Save as Template and Delete at the pointer',
        (tester) async {
      setSurface(tester, desktop);
      final appState = await pumpApp(tester, const PillarScreen(quadrantId: 'q1'),
          storage: pillarStorage(), platform: TargetPlatform.windows);

      // Right-click on empty space in the row, well past the task name.
      final row = tester.getRect(find.widgetWithText(TaskItem, 'Stretch'));
      final point = Offset(row.center.dx + 100, row.center.dy);
      await rightClick(tester, point);

      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Save as Template'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      final items = find.byWidgetPredicate((widget) => widget is PopupMenuItem);
      final menu = items
          .evaluate()
          .map((e) => tester.getRect(find.byElementPredicate((x) => x == e)))
          .reduce((a, b) => a.expandToInclude(b));
      // Flutter grows the menu away from the nearer screen edge, so the
      // pointer sits at its top-left or top-right corner.
      final nearest = [menu.topLeft, menu.topRight]
          .map((corner) => (corner - point).distance)
          .reduce((a, b) => a < b ? a : b);
      expect(nearest, lessThan(24),
          reason: 'menu at $menu does not open at the pointer $point');

      await tester.tap(find.text('Save as Template'));
      await tester.pumpAndSettle();
      expect(appState.templates.map((t) => t.name), contains('Stretch'));

      await rightClick(tester, point);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Stretch well');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing, reason: 'Enter did not save');
      expect(appState.tasks.first.name, 'Stretch well');

      await rightClick(tester, point);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(appState.tasks.map((t) => t.name), isNot(contains('Stretch well')));

      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('right-click on Daily offers no template option', (tester) async {
      setSurface(tester, desktop);
      await pumpApp(tester, const DailyScreen(),
          storage: pillarStorage(), platform: TargetPlatform.windows);
      await rightClick(tester, tester.getCenter(find.text('Read')));
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      expect(find.text('Save as Template'), findsNothing);
    });

    testWidgets('long-press still opens the options sheet', (tester) async {
      setSurface(tester, smallPhone);
      await pumpApp(tester, const PillarScreen(quadrantId: 'q1'),
          storage: pillarStorage());
      await tester.longPress(find.text('Stretch'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
    });

    testWidgets('the checkbox takes focus, Enter completes, the menu key opens options',
        (tester) async {
      final semantics = tester.ensureSemantics();
      setSurface(tester, desktop);
      final appState = await pumpApp(tester, const PillarScreen(quadrantId: 'q1'),
          storage: pillarStorage(), platform: TargetPlatform.windows);

      expect(
        tester.getSemantics(checkboxOf('Read')),
        containsSemantics(isButton: true, isFocusable: true, hasTapAction: true),
      );

      await tabTo(tester, checkboxOf('Read'));
      await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsNothing);

      await tabTo(tester, checkboxOf('Read'));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      await tabTo(tester, checkboxOf('Read'));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(appState.tasks.firstWhere((t) => t.id == 'b').isCompleted, isTrue);

      await tester.pump(const Duration(seconds: 5));
      semantics.dispose();
    });
  });

  group('add bar (082)', () {
    testWidgets('a click anywhere on the collapsed bar opens it', (tester) async {
      setSurface(tester, desktop);
      await pumpApp(tester, const PillarScreen(quadrantId: 'q1'),
          storage: pillarStorage(), platform: TargetPlatform.windows);

      final bar = tester.getRect(find.byType(AddTaskField));
      for (final point in [
        bar.center,
        Offset(bar.left + 4, bar.top + 3),
        Offset(bar.center.dx + 200, bar.bottom - 3),
      ]) {
        expect(find.byType(TextField), findsNothing);
        await tester.tapAt(point, kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsOneWidget,
            reason: 'click at $point did not open the bar');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
    });

    testWidgets('Escape collapses the open bar and Enter on it reopens',
        (tester) async {
      setSurface(tester, desktop);
      final appState = await pumpApp(tester, const PillarScreen(quadrantId: 'q1'),
          storage: pillarStorage(), platform: TargetPlatform.windows);

      await tabTo(tester, find.byType(AddTaskField));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(focusIsIn(find.byType(TextField)), isTrue);

      await tester.enterText(find.byType(TextField), 'Walk');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(appState.tasks.map((t) => t.name), contains('Walk'));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.text('add new'), findsOneWidget);
      expect(focusIsIn(find.byType(AddTaskField)), isTrue,
          reason: 'focus should stay on the bar after Escape');
    });

    testWidgets('the templates chip stays at the right edge and opens templates',
        (tester) async {
      setSurface(tester, desktop);
      final storage = pillarStorage()
        ..templates = [
          TaskTemplate(
              id: 't', name: 'Quick task', quadrantId: 'q1', frequency: TaskFrequency.daily),
        ];
      await pumpApp(tester, const PillarScreen(quadrantId: 'q1'),
          storage: storage, platform: TargetPlatform.windows);

      final bar = tester.getRect(find.byType(AddTaskField));
      final chip = tester.getRect(find.text('templates'));
      expect(bar.right - chip.right, lessThan(48));

      await tester.tap(find.text('templates'));
      await tester.pumpAndSettle();
      expect(find.text('Add from Template'), findsOneWidget);
      expect(find.byType(TextField), findsNothing,
          reason: 'the chip should not also open the bar');
    });

    testWidgets('the footer toggle is keyboard reachable', (tester) async {
      setSurface(tester, desktop);
      await pumpApp(tester, const PillarScreen(quadrantId: 'q1'),
          storage: pillarStorage(), platform: TargetPlatform.windows);
      final footer = find.ancestor(
        of: find.text('Weekly Health'),
        matching: find.byType(FocusableActionDetector),
      );
      await tabTo(tester, footer);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Daily Health'), findsOneWidget);
    });
  });

  group('Enter submits dialogs (082)', () {
    testWidgets('Quick Add', (tester) async {
      setSurface(tester, desktop);
      final appState = await pumpApp(tester, const HomeScreen(),
          platform: TargetPlatform.windows);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Plan week');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(appState.tasks.single.name, 'Plan week');
    });

    testWidgets('Quick Add ignores Enter with an empty name', (tester) async {
      setSurface(tester, desktop);
      final appState = await pumpApp(tester, const HomeScreen(),
          platform: TargetPlatform.windows);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(appState.tasks, isEmpty);
    });

    testWidgets('Delete Task confirms on Enter and cancels on Escape',
        (tester) async {
      setSurface(tester, desktop);
      final appState = await pumpApp(tester, const PillarScreen(quadrantId: 'q1'),
          storage: pillarStorage(), platform: TargetPlatform.windows);

      Future<void> openDelete() async {
        await rightClick(tester, tester.getCenter(find.text('Read')));
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(find.text('Delete Task?'), findsOneWidget);
      }

      await openDelete();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Delete Task?'), findsNothing);
      expect(appState.tasks.map((t) => t.name), contains('Read'));

      await openDelete();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Delete Task?'), findsNothing);
      expect(appState.tasks.map((t) => t.name), isNot(contains('Read')));
    });

    for (final (key, name) in [
      (LogicalKeyboardKey.enter, 'Enter'),
      (LogicalKeyboardKey.space, 'Space'),
    ]) {
      testWidgets(
          'Delete Task ignores the held $name that chose Delete '
          'in the options menu', (tester) async {
        setSurface(tester, desktop);
        final appState = await pumpApp(tester, const PillarScreen(quadrantId: 'q1'),
            storage: pillarStorage(), platform: TargetPlatform.windows);

        await tabTo(tester, checkboxOf('Read'));
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
        await tester.sendKeyEvent(LogicalKeyboardKey.f10);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
        await tester.pumpAndSettle();
        expect(find.text('Edit'), findsOneWidget);

        // Arrow down to Delete, the last item. The menu itself holds every
        // label, so an item has focus once only Delete is inside it.
        bool onDelete() =>
            focusHas(find.text('Delete')) && !focusHas(find.text('Edit'));
        for (var i = 0; i < 5 && !onDelete(); i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pump();
        }
        expect(onDelete(), isTrue);

        // The press picks Delete; holding the key sends repeats once the
        // confirmation is up.
        await tester.sendKeyDownEvent(key);
        await tester.pumpAndSettle();
        expect(find.text('Delete Task?'), findsOneWidget);
        for (var i = 0; i < 5; i++) {
          await tester.sendKeyRepeatEvent(key);
          await tester.pump(const Duration(milliseconds: 33));
        }
        await tester.pumpAndSettle();
        expect(find.text('Delete Task?'), findsOneWidget,
            reason: 'a held key confirmed the delete');
        expect(appState.tasks.map((t) => t.name), contains('Read'));
        await tester.sendKeyUpEvent(key);
        await tester.pump();

        // A new press still confirms.
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
        expect(find.text('Delete Task?'), findsNothing);
        expect(appState.tasks.map((t) => t.name), isNot(contains('Read')));
      });
    }

    for (final screen in [const DailyScreen(), const WeeklyScreen()]) {
      testWidgets('Edit Task on ${screen.runtimeType}', (tester) async {
        setSurface(tester, desktop);
        final storage = FakeStorageService(board: sampleBoard(), tasks: [
          sampleTask('a', 'q1', name: 'Stretch'),
          sampleTask('w', 'q1', name: 'Stretch', frequency: TaskFrequency.weekly),
        ]);
        final appState = await pumpApp(tester, screen,
            storage: storage, platform: TargetPlatform.windows);
        await rightClick(tester, tester.getCenter(find.text('Stretch')));
        await tester.tap(find.text('Edit'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Stretch more');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(appState.tasks.map((t) => t.name), contains('Stretch more'));
      });
    }
  });
}
