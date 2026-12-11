import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quad_master/screens/setup_screen.dart';

import 'screen_test_helpers.dart';

Finder get _nameField => find.byType(TextField);

Finder _primaryButton(String label) =>
    find.widgetWithText(ElevatedButton, label);

bool _nameFieldHasFocus(WidgetTester tester) =>
    tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;

void main() {
  group('SetupScreen layout', () {
    final cases = <String, (Size, double)>{
      'phone 320x568': (phoneSize, 0),
      'phone 320x568 with keyboard': (phoneSize, phoneKeyboardHeight),
      'desktop 1280x720': (desktopSize, 0),
      'desktop 1280x720 with keyboard': (desktopSize, 300),
    };

    cases.forEach((name, setup) {
      final (size, keyboard) = setup;

      testWidgets('$name: no overflow and every step can be finished',
          (tester) async {
        final appState = await pumpScreen(
          tester,
          const SetupScreen(),
          size: size,
          keyboardHeight: keyboard,
        );
        expect(tester.takeException(), isNull);

        final names = ['Work', 'Health', 'Home', 'Learning'];
        for (var step = 0; step < 4; step++) {
          await tester.enterText(_nameField, names[step]);
          // Let the field finish scrolling its caret into view first.
          await tester.pumpAndSettle();

          final label = step < 3 ? 'Next' : 'Create Board';
          await tester.ensureVisible(_primaryButton(label));
          await tester.pumpAndSettle();
          expectFullyVisible(tester, _primaryButton(label));
          expect(tester.takeException(), isNull);

          await tester.tap(_primaryButton(label));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        expect(appState.hasBoard, isTrue);
        expect(
          appState.board!.quadrants.map((q) => q.name).toList(),
          names,
        );
      });
    });

    testWidgets('desktop 1280x720: Next sits at the bottom without scrolling',
        (tester) async {
      await pumpScreen(tester, const SetupScreen(), size: desktopSize);
      expectFullyVisible(tester, _primaryButton('Next'));
      // 24 px of page padding plus 24 px of spacing below the buttons.
      expect(
        tester.getRect(_primaryButton('Next')).bottom,
        closeTo(desktopSize.height - 48, 0.5),
      );
    });
  });

  group('SetupScreen keyboard', () {
    testWidgets('Enter advances each step and keeps the field focused',
        (tester) async {
      final appState = await pumpScreen(tester, const SetupScreen());
      await tester.pump();
      expect(_nameFieldHasFocus(tester), isTrue);

      const names = ['Work', 'Health', 'Home', 'Learning'];
      const nextTitles = [
        'Name your second quadrant',
        'Name your third quadrant',
        'Name your fourth quadrant',
      ];

      for (var step = 0; step < 3; step++) {
        await tester.enterText(_nameField, names[step]);
        await tester.testTextInput.receiveAction(TextInputAction.next);
        await tester.pumpAndSettle();
        expect(find.text(nextTitles[step]), findsOneWidget);
        expect(_nameFieldHasFocus(tester), isTrue);
      }

      await tester.enterText(_nameField, names[3]);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(appState.hasBoard, isTrue);
      expect(appState.board!.quadrants.map((q) => q.name).toList(), names);
    });

    testWidgets('Enter on an empty name stays on the step', (tester) async {
      await pumpScreen(tester, const SetupScreen());
      await tester.enterText(_nameField, '   ');
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();

      expect(find.text('Name your first quadrant'), findsOneWidget);
      expect(_nameFieldHasFocus(tester), isTrue);
    });
  });
}
