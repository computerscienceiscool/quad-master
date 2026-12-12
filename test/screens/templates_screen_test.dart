import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/models/task_template.dart';
import 'package:quad_master/screens/templates_screen.dart';

import 'screen_test_helpers.dart';

Finder get _createButton => find.text('Create New Template');

Finder get _dialog => find.byType(AlertDialog);

Finder _inDialog(Finder finder) =>
    find.descendant(of: _dialog, matching: finder);

Future<void> _openCreateDialog(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    _createButton,
    100,
    scrollable: find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(_createButton);
  await tester.pumpAndSettle();
}

void main() {
  group('Create Template dialog layout', () {
    final cases = <String, (Size, double)>{
      'phone 320x568 with keyboard': (phoneSize, phoneKeyboardHeight),
      'phone 360x640 with keyboard': (const Size(360, 640), 280),
      'desktop 1280x720': (desktopSize, 0),
      'desktop 1280x720 with keyboard': (desktopSize, 300),
    };

    cases.forEach((name, setup) {
      final (size, keyboard) = setup;
      testWidgets('$name: no overflow and every field is reachable',
          (tester) async {
        final appState = await pumpScreen(
          tester,
          const TemplatesScreen(),
          storage: FakeStorageService(
            board: testBoard(names: [
              'A quadrant name long enough to overflow a narrow dropdown',
              'Health',
              'Personal',
              'Learning',
            ]),
          ),
          size: size,
          keyboardHeight: keyboard,
        );

        await _openCreateDialog(tester);
        expect(tester.takeException(), isNull);
        expectFullyVisible(tester, _inDialog(find.text('Create')));

        await tester.enterText(_inDialog(find.byType(TextField)), 'Stretch');
        await tester.pumpAndSettle();

        final frequency = _inDialog(find.byType(DropdownButtonFormField<TaskFrequency>));
        await tester.ensureVisible(frequency);
        await tester.pumpAndSettle();
        expectFullyVisible(tester, frequency);
        await tester.tap(frequency);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Weekly').last);
        await tester.pumpAndSettle();

        await tester.tap(_inDialog(find.text('Create')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final created = appState.templates.where((t) => t.name == 'Stretch');
        expect(created, hasLength(1));
        expect(created.single.frequency, TaskFrequency.weekly);
      });
    });
  });

  group('Templates keyboard', () {
    testWidgets('Enter in Create Template creates it', (tester) async {
      final appState = await pumpScreen(
        tester,
        const TemplatesScreen(),
        storage: FakeStorageService(board: testBoard()),
      );

      await _openCreateDialog(tester);
      await tester.enterText(_inDialog(find.byType(TextField)), 'Stretch');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(_dialog, findsNothing);
      final created = appState.templates.where((t) => t.name == 'Stretch');
      expect(created, hasLength(1));
      expect(created.single.quadrantId, 'q1');
      expect(created.single.frequency, TaskFrequency.daily);
    });

    testWidgets('Enter with an empty name keeps the dialog open',
        (tester) async {
      final appState = await pumpScreen(
        tester,
        const TemplatesScreen(),
        storage: FakeStorageService(board: testBoard()),
      );

      await _openCreateDialog(tester);
      await tester.enterText(_inDialog(find.byType(TextField)), '  ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(_dialog, findsOneWidget);
      expect(appState.templates, isEmpty);
    });

    testWidgets('Enter in Edit Template saves the name', (tester) async {
      final appState = await pumpScreen(
        tester,
        const TemplatesScreen(),
        storage: FakeStorageService(
          board: testBoard(),
          templates: [
            TaskTemplate(
              id: 't1',
              name: 'Old name',
              quadrantId: 'q1',
              frequency: TaskFrequency.daily,
            ),
          ],
        ),
      );

      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(_inDialog(find.byType(TextField)), 'New name');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(_dialog, findsNothing);
      expect(appState.templates.single.name, 'New name');
    });
  });
}
