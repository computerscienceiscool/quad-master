import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/models/task_template.dart';
import 'package:quad_master/screens/home_screen.dart';
import 'package:quad_master/screens/pillar_screen.dart';
import 'package:quad_master/widgets/undo_toast.dart';

import 'test_harness.dart';

const longName = 'Career and Professional Growth Goals 2027'; // 41 characters

void main() {
  setUpAll(mockPlatformChannels);

  group('Quick Add dialog with the keyboard open (061)', () {
    // Phones and tablets have a 24 px status bar; the desktop window has
    // none.
    final cases = <(Size, double, double, double)>[
      (kindleLandscape, 300, 1.0, 24),
      (kindleLandscape, 300, 2.0, 24),
      (smallPhone, 260, 1.0, 24),
      (smallPhone, 260, 2.0, 24),
      (const Size(360, 640), 280, 1.0, 24),
      (phoneLandscape, 200, 1.0, 24),
      (phoneLandscape, 200, 2.0, 24),
      (const Size(844, 390), 210, 1.0, 24),
      (desktop, 0, 1.0, 0),
      (desktop, 0, 2.0, 0),
      (const Size(1280, 300), 0, 1.0, 0),
    ];
    for (final (size, keyboard, scale, statusBar) in cases) {
      testWidgets(
          'scrolls and keeps both pickers usable at '
          '${describeSurface(size, scale)} with a ${keyboard.toInt()} px keyboard',
          (tester) async {
        setSurface(tester, size,
            textScale: scale, padding: FakeViewPadding(top: statusBar));
        final appState = await pumpApp(tester, const HomeScreen());

        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.enterText(find.byType(TextField), 'Stretch');
        // Let the field finish keeping its caret on screen before scrolling.
        await tester.pumpAndSettle();

        final frequency = find.byType(DropdownButtonFormField<TaskFrequency>);
        await tester.ensureVisible(frequency);
        await tester.pumpAndSettle();
        expect(isHitAt(tester, frequency), isTrue,
            reason: 'Frequency picker cannot be tapped');
        await tester.tap(frequency);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Weekly').last);
        await tester.pumpAndSettle();

        final quadrant = find.byType(DropdownButtonFormField<String>);
        await tester.ensureVisible(quadrant);
        await tester.pumpAndSettle();
        expect(isHitAt(tester, quadrant), isTrue,
            reason: 'Quadrant picker cannot be tapped');
        await tester.tap(quadrant);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Work').last);
        await tester.pumpAndSettle();

        final add = find.widgetWithText(ElevatedButton, 'Add');
        await tester.ensureVisible(add);
        await tester.pumpAndSettle();
        expect(isHitAt(tester, add), isTrue, reason: 'Add cannot be tapped');
        await tester.tap(add);
        await tester.pumpAndSettle();

        final added = appState.tasks.single;
        expect(added.name, 'Stretch');
        expect(added.frequency, TaskFrequency.weekly);
        expect(added.quadrantId, 'q2');
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('long quadrant names (078)', () {
    for (final size in [smallPhone, const Size(360, 640), ...layoutSizes.skip(1)]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
            'truncate in the Quick Add dropdown at ${describeSurface(size, scale)}',
            (tester) async {
          setSurface(tester, size, textScale: scale);
          await pumpApp(
            tester,
            const HomeScreen(),
            storage: FakeStorageService(
              board: sampleBoard(names: [longName, 'Health and Fitness Goals', 'B', 'C']),
            ),
          );
          await tester.tap(find.byType(FloatingActionButton));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          final selected = find.descendant(
            of: find.byType(DropdownButtonFormField<String>),
            matching: find.text(longName),
          );
          final text = tester.widget<Text>(selected);
          expect(text.maxLines, 1);
          expect(text.overflow, TextOverflow.ellipsis);

          // The open menu must not overflow either.
          final picker = find.byType(DropdownButtonFormField<String>);
          final secondName = find.text('Health and Fitness Goals');
          final closedCount = secondName.evaluate().length;
          await tester.ensureVisible(picker);
          await tester.pumpAndSettle();
          expect(isHitAt(tester, picker), isTrue,
              reason: 'Quadrant picker cannot be tapped');
          await tester.tap(picker);
          await tester.pumpAndSettle();
          expect(secondName.evaluate().length, greaterThan(closedCount),
              reason: 'the Quadrant menu did not open');
          expect(tester.takeException(), isNull);
        });

        testWidgets(
            'truncate in the Pillar footer at ${describeSurface(size, scale)}',
            (tester) async {
          setSurface(tester, size, textScale: scale);
          await pumpApp(
            tester,
            const PillarScreen(quadrantId: 'q1'),
            storage: FakeStorageService(
              board: sampleBoard(names: [longName, 'B', 'C', 'D']),
            ),
          );
          expect(tester.takeException(), isNull);

          final footer = find.text('Weekly $longName');
          expect(footer, findsOneWidget);
          final paragraph = tester.renderObject<RenderParagraph>(footer);
          expect(paragraph.maxLines, 1);
          expect(paragraph.overflow, TextOverflow.ellipsis);
          expect(tester.getRect(footer).right, lessThanOrEqualTo(size.width));
        });
      }
    }
  });

  group('Pillar screen with the keyboard open (080)', () {
    final cases = <(Size, double, double)>[
      (phoneLandscape, 200, 1.0),
      (phoneLandscape, 200, 1.5),
      (const Size(844, 390), 210, 1.0),
      (smallPhone, 260, 2.0),
      (kindleLandscape, 300, 1.0),
      (kindleLandscape, 300, 2.0),
      (desktop, 0, 2.0),
      (const Size(1280, 300), 0, 1.0),
    ];
    for (final (size, keyboard, scale) in cases) {
      testWidgets(
          'scrolls instead of overflowing at ${describeSurface(size, scale)} '
          'with a ${keyboard.toInt()} px keyboard', (tester) async {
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
        expect(tester.takeException(), isNull);

        // The field being typed into stays on screen above the keyboard.
        final field = find.byType(TextField);
        expect(tester.getRect(field).bottom,
            lessThanOrEqualTo(size.height - keyboard));

        // Every task can still be reached and completed.
        final last = find.text('Task 5');
        await tester.scrollUntilVisible(last, 40,
            scrollable: verticalScrollables().first);
        await tester.pumpAndSettle();
        expect(isHitAt(tester, last), isTrue);

        await tester.enterText(field, 'New one');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(appState.tasks.map((t) => t.name), contains('New one'));
        expect(tester.takeException(), isNull);
      });
    }
  });

  // The undo toast and the keyboard change the height left for the header
  // and list. Crossing the point where the header starts to scroll must not
  // rebuild the list or the header from scratch.
  group('Pillar keeps its list and header when the space changes (080)', () {
    FakeStorageService storageWith(int count) => FakeStorageService(
          board: sampleBoard(),
          tasks: [for (var i = 0; i < count; i++) sampleTask('$i', 'q1')],
          templates: [
            TaskTemplate(
              id: 'tpl',
              name: 'Drink water',
              quadrantId: 'q1',
              frequency: TaskFrequency.daily,
            ),
          ],
        );

    for (final size in [phoneLandscape, const Size(844, 390), const Size(1280, 320)]) {
      testWidgets(
          'the toast showing and clearing keeps the scroll position at '
          '${describeSurface(size, 1.0)}', (tester) async {
        setSurface(tester, size, padding: const FakeViewPadding(top: 24));
        final appState = await pumpApp(
          tester,
          const PillarScreen(quadrantId: 'q1'),
          storage: storageWith(14),
        );

        final list = tester.state<ScrollableState>(verticalScrollables().first);
        await tester.drag(verticalScrollables().first, const Offset(0, -120));
        await tester.pumpAndSettle();
        final offset = list.position.pixels;
        expect(offset, greaterThan(0));
        // A row near the top, which stays in view when the toast takes
        // height from the bottom.
        final row = find.text('Task 2');
        final rowTop = tester.getTopLeft(row).dy;

        // Complete a task below the visible rows, so none of them move.
        await appState.completeTask('13');
        await tester.pump();
        expect(find.byType(UndoToast), findsOneWidget);
        expect(tester.state<ScrollableState>(verticalScrollables().first),
            same(list),
            reason: 'the toast rebuilt the list');
        expect(list.position.pixels, offset);
        expect(tester.getTopLeft(row).dy, moreOrLessEquals(rowTop));

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(find.byType(UndoToast), findsNothing);
        expect(tester.state<ScrollableState>(verticalScrollables().first),
            same(list),
            reason: 'the toast clearing rebuilt the list');
        expect(tester.getTopLeft(row).dy, moreOrLessEquals(rowTop));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('Edit from the options sheet works after the toast clears',
        (tester) async {
      setSurface(tester, phoneLandscape, padding: const FakeViewPadding(top: 24));
      final appState = await pumpApp(
        tester,
        const PillarScreen(quadrantId: 'q1'),
        storage: storageWith(6),
      );

      await appState.completeTask('0');
      await tester.pump();
      await tester.longPress(find.text('Task 1'));
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);

      // The toast times out while the sheet is open.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.byType(UndoToast), findsNothing);

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Edit Task'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Task one');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(appState.tasks.firstWhere((t) => t.id == '1').name, 'Task one');
    });

    testWidgets('Edit from the options sheet works after the keyboard closes',
        (tester) async {
      setSurface(tester, phoneLandscape, padding: const FakeViewPadding(top: 24));
      await pumpApp(
        tester,
        const PillarScreen(quadrantId: 'q1'),
        storage: storageWith(6),
      );

      await tester.tap(find.text('add new'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Task 1'), 40,
          scrollable: verticalScrollables().first);
      await tester.pumpAndSettle();

      await tester.longPress(find.text('Task 1'));
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);

      // The sheet takes focus from the field, so the keyboard closes.
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Edit Task'), findsOneWidget);
    });

    testWidgets('the header menu works after the toast clears', (tester) async {
      setSurface(tester, phoneLandscape, padding: const FakeViewPadding(top: 24));
      final appState = await pumpApp(
        tester,
        const PillarScreen(quadrantId: 'q1'),
        storage: storageWith(6),
      );

      await appState.completeTask('0');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.byType(UndoToast), findsNothing);

      await tester.tap(find.text('Add from template').last);
      await tester.pumpAndSettle();
      expect(find.text('Add from Template'), findsOneWidget,
          reason: 'the menu choice was lost');
      await tester.tap(find.text('Drink water'));
      await tester.pumpAndSettle();
      expect(appState.tasks.map((t) => t.name), contains('Drink water'));
      expect(tester.takeException(), isNull);
    });
  });

  group('Add from Template sheet (081)', () {
    for (final size in [const Size(360, 640), ...layoutSizes]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('scrolls to every template at ${describeSurface(size, scale)}',
            (tester) async {
          setSurface(tester, size, textScale: scale);
          final storage = FakeStorageService(
            board: sampleBoard(),
            templates: [
              for (var i = 0; i < 14; i++)
                TaskTemplate(
                  id: 'tpl$i',
                  name: 'Template $i',
                  quadrantId: 'q1',
                  frequency: TaskFrequency.daily,
                ),
            ],
          );
          final appState = await pumpApp(
            tester,
            const PillarScreen(quadrantId: 'q1'),
            storage: storage,
          );

          await tester.tap(find.byIcon(Icons.more_vert));
          await tester.pumpAndSettle();
          // The menu sits above the empty state's own button.
          await tester.tap(find.text('Add from template').last);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          final last = find.text('Template 13');
          await tester.scrollUntilVisible(last, 60,
              scrollable: verticalScrollables().last);
          await tester.pumpAndSettle();
          expect(isHitAt(tester, last), isTrue);
          await tester.tap(last);
          await tester.pumpAndSettle();

          expect(appState.tasks.single.name, 'Template 13');
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
