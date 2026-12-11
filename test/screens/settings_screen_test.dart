import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quad_master/screens/settings_screen.dart';
import 'package:quad_master/utils/color_utils.dart';

import 'screen_test_helpers.dart';

const _shareChannel = MethodChannel('dev.fluttercommunity.plus/share');

/// Records share_plus calls and answers them with [result].
List<MethodCall> _mockShare(
  WidgetTester tester, {
  Future<Object?> Function()? result,
}) {
  final calls = <MethodCall>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_shareChannel, (call) async {
    calls.add(call);
    return result == null ? null : await result();
  });
  addTearDown(() => messenger.setMockMethodCallHandler(_shareChannel, null));
  return calls;
}

Finder get _shareTile => find.widgetWithText(ListTile, 'Share Entire Board');

Finder _quadrantTile(String name) => find.widgetWithText(ListTile, name);

/// Scrolls the settings list until [finder] is built and on screen.
Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    100,
    scrollable: find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openQuadrantEditor(WidgetTester tester, String name) async {
  await _reveal(tester, _quadrantTile(name));
  await tester.tap(_quadrantTile(name));
  await tester.pumpAndSettle();
}

void main() {
  group('Share Entire Board', () {
    for (final size in [phoneSize, desktopSize]) {
      testWidgets(
          '${size.width.toInt()}x${size.height.toInt()}: '
          'passes the tapped tile as sharePositionOrigin', (tester) async {
        final calls = _mockShare(tester);
        await pumpScreen(
          tester,
          const SettingsScreen(),
          storage: FakeStorageService(board: testBoard()),
          size: size,
        );

        await _reveal(tester, _shareTile);
        await tester.tap(_shareTile);
        await tester.pumpAndSettle();

        expect(calls, hasLength(1));
        expect(calls.single.method, 'share');
        final args = Map<String, dynamic>.from(calls.single.arguments as Map);
        final tileRect = tester.getRect(_shareTile);
        expect(args['originX'], tileRect.left);
        expect(args['originY'], tileRect.top);
        expect(args['originWidth'], tileRect.width);
        expect(args['originHeight'], tileRect.height);
        expect(args['originWidth'], greaterThan(0));
        expect(args['originHeight'], greaterThan(0));
      });
    }

    testWidgets('shows a message when the share sheet cannot open',
        (tester) async {
      _mockShare(
        tester,
        result: () async => throw PlatformException(code: 'error'),
      );
      await pumpScreen(
        tester,
        const SettingsScreen(),
        storage: FakeStorageService(board: testBoard()),
      );

      await _reveal(tester, _shareTile);
      await tester.tap(_shareTile);
      await tester.pumpAndSettle();

      expect(find.text('Could not open the share sheet'), findsOneWidget);
    });
  });

  group('Edit quadrant', () {
    testWidgets('changes the colour with the setup palette', (tester) async {
      final storage = FakeStorageService(board: testBoard());
      final appState = await pumpScreen(
        tester,
        const SettingsScreen(),
        storage: storage,
      );
      final purple = ColorUtils.quadrantColors[4];

      await _openQuadrantEditor(tester, 'Work');
      expect(find.text('Edit Quadrant'), findsOneWidget);
      for (final color in ColorUtils.quadrantColors) {
        expect(find.byKey(ValueKey<Color>(color)), findsOneWidget);
      }

      await tester.ensureVisible(find.byKey(ValueKey<Color>(purple)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey<Color>(purple)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      final quadrant = appState.board!.quadrants.first;
      expect(quadrant.color, purple);
      expect(quadrant.name, 'Work');
      expect(storage.board!.quadrants.first.color, purple);
    });

    testWidgets('Cancel keeps the old colour', (tester) async {
      final appState = await pumpScreen(
        tester,
        const SettingsScreen(),
        storage: FakeStorageService(board: testBoard()),
      );
      final original = appState.board!.quadrants.first.color;

      await _openQuadrantEditor(tester, 'Work');
      await tester.tap(find.byKey(ValueKey<Color>(ColorUtils.quadrantColors[4])));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(appState.board!.quadrants.first.color, original);
    });

    testWidgets('Enter saves the new name', (tester) async {
      final appState = await pumpScreen(
        tester,
        const SettingsScreen(),
        storage: FakeStorageService(board: testBoard()),
      );

      await _openQuadrantEditor(tester, 'Health');
      await tester.enterText(find.byType(TextField), 'Fitness');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      expect(appState.board!.quadrants[1].name, 'Fitness');
    });

    final layouts = <String, (Size, double)>{
      'phone 320x568 with keyboard': (phoneSize, phoneKeyboardHeight),
      'desktop 1280x720': (desktopSize, 0),
    };
    layouts.forEach((name, setup) {
      final (size, keyboard) = setup;
      testWidgets('$name: dialog fits and every swatch is reachable',
          (tester) async {
        final appState = await pumpScreen(
          tester,
          const SettingsScreen(),
          storage: FakeStorageService(board: testBoard()),
          size: size,
          keyboardHeight: keyboard,
        );

        await _openQuadrantEditor(tester, 'Personal');
        expect(tester.takeException(), isNull);
        expectFullyVisible(tester, find.text('Save'));

        final last = ColorUtils.quadrantColors.last;
        await tester.ensureVisible(find.byKey(ValueKey<Color>(last)));
        await tester.pumpAndSettle();
        expectFullyVisible(tester, find.byKey(ValueKey<Color>(last)));
        await tester.tap(find.byKey(ValueKey<Color>(last)));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(appState.board!.quadrants[2].color, last);
      });
    });
  });
}
