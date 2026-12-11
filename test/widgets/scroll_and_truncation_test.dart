import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/models/task_template.dart';
import 'package:quad_master/screens/home_screen.dart';
import 'package:quad_master/screens/pillar_screen.dart';

import 'test_harness.dart';

const longName = 'Career and Professional Growth Goals 2027'; // 41 characters

/// Vertical scrollables, in tree order. The topmost route's comes last.
Finder verticalScrollables() => find.byWidgetPredicate((widget) =>
    widget is Scrollable &&
    axisDirectionToAxis(widget.axisDirection) == Axis.vertical);

bool isHitAt(WidgetTester tester, Finder finder) {
  final target = tester.renderObject(finder);
  final center = tester.getCenter(finder);
  return tester.hitTestOnBinding(center).path.any((e) => e.target == target);
}

void main() {
  setUpAll(mockPlatformChannels);

  group('Quick Add dialog with the keyboard open (061)', () {
    final cases = <(Size, double, double)>[
      (kindleLandscape, 300, 1.0),
      (kindleLandscape, 300, 2.0),
      (smallPhone, 260, 1.0),
      (smallPhone, 260, 2.0),
      (const Size(360, 640), 280, 1.0),
      (desktop, 0, 1.0),
      (desktop, 0, 2.0),
    ];
    for (final (size, keyboard, scale) in cases) {
      testWidgets(
          'scrolls and keeps both pickers usable at '
          '${describeSurface(size, scale)} with a ${keyboard.toInt()} px keyboard',
          (tester) async {
        setSurface(tester, size, textScale: scale);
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

        await tester.tap(find.widgetWithText(ElevatedButton, 'Add'));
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
          await tester.tap(find.byType(DropdownButtonFormField<String>));
          await tester.pumpAndSettle();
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
