import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quad_master/models/board.dart';
import 'package:quad_master/models/quadrant.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/screens/summary_screen.dart';
import 'package:quad_master/utils/color_utils.dart';

import 'screen_test_helpers.dart';

/// WCAG contrast ratio between two colours.
double _contrast(Color a, Color b) {
  final la = ColorUtils.getLuminance(a);
  final lb = ColorUtils.getLuminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

const _green = Color(0xFF4CAF50);
const _orange = Color(0xFFFF9800);
const _cyan = Color(0xFF00BCD4);

void main() {
  group('ColorUtils.getContrastingTextColor', () {
    test('picks whichever of black and white contrasts more', () {
      for (final color in ColorUtils.quadrantColors) {
        final chosen = ColorUtils.getContrastingTextColor(color);
        final other = chosen == Colors.black ? Colors.white : Colors.black;
        expect(
          _contrast(chosen, color),
          greaterThanOrEqualTo(_contrast(other, color)),
          reason: 'background $color',
        );
      }
    });

    test('every palette colour reaches 4.5:1 for normal text', () {
      for (final color in ColorUtils.quadrantColors) {
        final chosen = ColorUtils.getContrastingTextColor(color);
        expect(
          _contrast(chosen, color),
          greaterThanOrEqualTo(4.5),
          reason: 'background $color',
        );
      }
    });

    test('green, orange and cyan get black text', () {
      for (final color in [_green, _orange, _cyan]) {
        expect(ColorUtils.getContrastingTextColor(color), Colors.black);
      }
    });

    test('dark colours keep white text', () {
      expect(ColorUtils.getContrastingTextColor(Colors.black), Colors.white);
      expect(
        ColorUtils.getContrastingTextColor(const Color(0xFF3F51B5)),
        Colors.white,
      );
    });

    test('isLight agrees with the text colour choice', () {
      for (final color in ColorUtils.quadrantColors) {
        expect(
          ColorUtils.isLight(color),
          ColorUtils.getContrastingTextColor(color) == Colors.black,
          reason: 'background $color',
        );
      }
    });
  });

  testWidgets('summary card on the default green quadrant uses black text',
      (tester) async {
    await pumpScreen(
      tester,
      const SummaryScreen(),
      storage: FakeStorageService(board: testBoard()),
    );

    // The third default quadrant is green.
    await tester.scrollUntilVisible(find.text('Personal'), 100);
    final title = tester.widget<Text>(find.text('Personal'));
    expect(title.style?.color, Colors.black);
  });

  // Four palette colours per board, so three boards cover the palette.
  for (var first = 0; first < ColorUtils.quadrantColors.length; first += 4) {
    final colors = ColorUtils.quadrantColors.sublist(first, first + 4);

    testWidgets(
        'summary card text reaches 4.5:1 on palette colours '
        '${first + 1} to ${first + 4}', (tester) async {
      final board = Board(
        id: 'board',
        name: 'My Board',
        quadrants: [
          for (var i = 0; i < 4; i++)
            Quadrant(id: 'q$i', name: 'Quadrant $i', color: colors[i]),
        ],
      );
      await pumpScreen(
        tester,
        const SummaryScreen(),
        storage: FakeStorageService(
          board: board,
          tasks: [
            for (var i = 0; i < 4; i++)
              Task(
                id: 't$i',
                quadrantId: 'q$i',
                name: 'Task $i',
                frequency: TaskFrequency.daily,
                currentStreak: 2,
                // A streak with no recent completion is cleared on load.
                lastCompletedDate: DateTime.now(),
              ),
          ],
        ),
        // Tall enough that every card is built.
        size: const Size(800, 3000),
      );

      final headerTexts = [
        for (var i = 0; i < 4; i++) find.text('Quadrant $i'),
        find.textContaining('Best Daily Streak'),
      ];
      var checked = 0;
      for (final finder in headerTexts) {
        for (final element in finder.evaluate()) {
          final text = element.widget as Text;
          final header = tester.widget<Container>(
            find
                .ancestor(
                  of: find.byWidget(text),
                  matching: find.byWidgetPredicate((widget) =>
                      widget is Container &&
                      widget.decoration is BoxDecoration &&
                      (widget.decoration as BoxDecoration).color != null),
                )
                .first,
          );
          final background = (header.decoration as BoxDecoration).color!;
          // What is painted: the text colour composited over the header.
          final painted = Color.alphaBlend(text.style!.color!, background);
          expect(
            _contrast(painted, background),
            greaterThanOrEqualTo(4.5),
            reason: '"${text.data}" on $background',
          );
          checked++;
        }
      }
      expect(checked, 8);
    });
  }
}
