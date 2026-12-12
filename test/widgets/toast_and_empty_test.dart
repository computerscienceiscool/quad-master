import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/screens/daily_screen.dart';
import 'package:quad_master/screens/home_screen.dart';
import 'package:quad_master/screens/pillar_screen.dart';
import 'package:quad_master/screens/weekly_screen.dart';
import 'package:quad_master/widgets/add_task_field.dart';
import 'package:quad_master/widgets/task_item.dart';
import 'package:quad_master/widgets/undo_toast.dart';

import 'test_harness.dart';

/// Scrolls the task list to its end and returns the last row's rect.
Future<Rect> lastRowAfterScrolling(WidgetTester tester, String lastName) async {
  await tester.scrollUntilVisible(find.text(lastName), 80,
      scrollable: verticalScrollables().first);
  await tester.drag(verticalScrollables().first, const Offset(0, -2000));
  await tester.pump();
  return tester.getRect(find.widgetWithText(TaskItem, lastName));
}

void main() {
  setUpAll(mockPlatformChannels);

  group('undo toast placement (079)', () {
    final cases = <(Size, double, double)>[
      (const Size(393, 851), 0, 1.0),
      (const Size(393, 851), 34, 1.0),
      (const Size(393, 851), 48, 1.0),
      (smallPhone, 34, 2.0),
      (kindleLandscape, 0, 1.0),
      (kindleLandscape, 24, 2.0),
      (desktop, 0, 1.0),
      (desktop, 0, 2.0),
    ];

    for (final (size, inset, scale) in cases) {
      final surface = '${describeSurface(size, scale)} with a '
          '${inset.toInt()} px bottom inset';

      testWidgets('Pillar: clear of the add bar and the last row at $surface',
          (tester) async {
        setSurface(tester, size,
            textScale: scale, padding: FakeViewPadding(bottom: inset));
        final storage = FakeStorageService(
          board: sampleBoard(),
          tasks: [for (var i = 0; i < 14; i++) sampleTask('$i', 'q1')],
        );
        final appState = await pumpApp(
          tester,
          const PillarScreen(quadrantId: 'q1'),
          storage: storage,
        );

        await appState.completeTask('0');
        await tester.pump();
        final toast = tester.getRect(find.byType(UndoToast));
        final bar = tester.getRect(find.byType(AddTaskField));
        expect(toast.overlaps(bar), isFalse, reason: 'toast $toast covers bar $bar');

        final lastRow = await lastRowAfterScrolling(tester, 'Task 13');
        expect(lastRow.bottom, lessThanOrEqualTo(toast.top + 0.5),
            reason: 'toast $toast covers the last row $lastRow');

        // A tap on "add new" reaches the bar while the toast shows.
        await tester.tap(find.text('add new'));
        await tester.pump();
        expect(find.byType(TextField), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        expect(tester.takeException(), isNull);
      });

      for (final weekly in [false, true]) {
        final name = weekly ? 'Weekly' : 'Daily';
        testWidgets('$name: clear of the last row and the inset at $surface',
            (tester) async {
          setSurface(tester, size,
              textScale: scale, padding: FakeViewPadding(bottom: inset));
          final frequency = weekly ? TaskFrequency.weekly : TaskFrequency.daily;
          final storage = FakeStorageService(
            board: sampleBoard(),
            tasks: [
              for (var i = 0; i < 14; i++)
                sampleTask('$i', 'q${i % 4 + 1}', frequency: frequency),
            ],
          );
          final appState = await pumpApp(
            tester,
            weekly ? const WeeklyScreen() : const DailyScreen(),
            storage: storage,
          );

          await appState.completeTask('0');
          await tester.pump();
          final toast = tester.getRect(find.byType(UndoToast));
          expect(toast.bottom, lessThanOrEqualTo(size.height - inset),
              reason: 'toast sits in the bottom inset');

          final lastRow = await lastRowAfterScrolling(tester, 'Task 13');
          expect(lastRow.bottom, lessThanOrEqualTo(toast.top + 0.5),
              reason: 'toast $toast covers the last row $lastRow');

          await tester.pump(const Duration(seconds: 5));
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('undo toast with the keyboard open (079, 080)', () {
    final cases = <(Size, double, double)>[
      (phoneLandscape, 200, 1.0),
      (const Size(844, 390), 210, 1.0),
      (smallPhone, 260, 1.0),
      (kindleLandscape, 300, 1.0),
      (kindleLandscape, 300, 2.0),
    ];

    for (final (size, keyboard, scale) in cases) {
      testWidgets(
          'Pillar: sits just above the add bar without shrinking the list at '
          '${describeSurface(size, scale)} with a ${keyboard.toInt()} px keyboard',
          (tester) async {
        setSurface(tester, size,
            textScale: scale, padding: const FakeViewPadding(top: 24));
        final storage = FakeStorageService(
          board: sampleBoard(),
          tasks: [for (var i = 0; i < 6; i++) sampleTask('$i', 'q1')],
        );
        final appState = await pumpApp(
          tester,
          const PillarScreen(quadrantId: 'q1'),
          storage: storage,
        );

        await tester.tap(find.text('add new'));
        await tester.pumpAndSettle();
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        await tester.pumpAndSettle();
        final listBefore = tester.getRect(verticalScrollables().first);

        await appState.completeTask('0');
        await tester.pump();
        final toast = tester.getRect(find.byType(UndoToast));
        final bar = tester.getRect(find.byType(AddTaskField));
        final list = tester.getRect(verticalScrollables().first);
        expect(list.height, moreOrLessEquals(listBefore.height),
            reason: 'the toast shrank the list from $listBefore to $list');
        expect(toast.overlaps(bar), isFalse, reason: 'toast $toast covers bar $bar');
        expect(bar.top - toast.bottom, inInclusiveRange(0, 16),
            reason: 'toast $toast is not just above the bar $bar');

        // The field being typed into stays above the keyboard, and Undo
        // can be reached.
        expect(tester.getRect(find.byType(TextField)).bottom,
            lessThanOrEqualTo(size.height - keyboard));
        expect(isHitAt(tester, find.text('UNDO')), isTrue);
        await tester.tap(find.text('UNDO'));
        await tester.pump();
        expect(appState.tasks.firstWhere((t) => t.id == '0').isCompleted, isFalse);

        await tester.pump(const Duration(seconds: 5));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Daily and Weekly with no tasks (077)', () {
    for (final weekly in [false, true]) {
      final name = weekly ? 'Weekly' : 'Daily';
      final word = weekly ? 'weekly' : 'daily';

      testWidgets('$name says there are no $word tasks and leads back Home',
          (tester) async {
        setSurface(tester, smallPhone);
        // Only tasks of the other frequency exist.
        final storage = FakeStorageService(board: sampleBoard(), tasks: [
          sampleTask('x', 'q1',
              frequency: weekly ? TaskFrequency.daily : TaskFrequency.weekly),
        ]);
        await pumpApp(tester, const HomeScreen(), storage: storage);
        await tester.tap(find.text(name));
        await tester.pumpAndSettle();

        expect(find.text('No $word tasks yet'), findsOneWidget);
        expect(find.textContaining('done'), findsNothing);
        expect(find.textContaining('Great job'), findsNothing);
        expect(find.textContaining('completed everything'), findsNothing);
        // No icon beyond the back arrow: the empty state adds none, and in
        // particular no "done" glyph.
        expect(
          find.descendant(
            of: find.byType(weekly ? WeeklyScreen : DailyScreen),
            matching: find.byWidgetPredicate(
                (widget) => widget is Icon && widget.icon != Icons.arrow_back),
          ),
          findsNothing,
        );

        await tester.tap(find.text('Back to Home'));
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.byType(weekly ? WeeklyScreen : DailyScreen), findsNothing);
      });

      testWidgets('$name still celebrates when every $word task is done',
          (tester) async {
        setSurface(tester, smallPhone);
        final storage = FakeStorageService(board: sampleBoard(), tasks: [
          sampleTask('x', 'q1',
              frequency: weekly ? TaskFrequency.weekly : TaskFrequency.daily,
              completed: true),
        ]);
        await pumpApp(tester, weekly ? const WeeklyScreen() : const DailyScreen(),
            storage: storage);
        expect(find.text(weekly ? 'All weekly tasks done!' : 'All done for today!'),
            findsOneWidget);
        expect(find.text('No $word tasks yet'), findsNothing);
      });

      for (final size in layoutSizes) {
        for (final scale in [1.0, 2.0]) {
          testWidgets(
              '$name empty states fit at ${describeSurface(size, scale)}',
              (tester) async {
            setSurface(tester, size, textScale: scale);
            await pumpApp(tester, weekly ? const WeeklyScreen() : const DailyScreen());
            expect(tester.takeException(), isNull);

            final storage = FakeStorageService(board: sampleBoard(), tasks: [
              sampleTask('x', 'q1',
                  frequency: weekly ? TaskFrequency.weekly : TaskFrequency.daily,
                  completed: true),
            ]);
            await pumpApp(tester, weekly ? const WeeklyScreen() : const DailyScreen(),
                storage: storage);
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });
}
