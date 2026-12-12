// The pillar footer is darker than the quadrant colour, so its label must
// pick its own text colour to stay readable (TODO 083).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quad_master/models/board.dart';
import 'package:quad_master/models/quadrant.dart';
import 'package:quad_master/screens/pillar_screen.dart';
import 'package:quad_master/utils/color_utils.dart';

import 'screen_test_helpers.dart';

double _contrast(Color a, Color b) {
  final la = ColorUtils.getLuminance(a);
  final lb = ColorUtils.getLuminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  for (final color in ColorUtils.quadrantColors) {
    testWidgets('footer text on $color reaches 4.5:1', (tester) async {
      final board = Board(
        id: 'board',
        name: 'My Board',
        quadrants: [
          Quadrant(id: 'q1', name: 'Work', color: color),
          ...testBoard().quadrants.skip(1),
        ],
      );
      await pumpScreen(
        tester,
        const PillarScreen(quadrantId: 'q1'),
        storage: FakeStorageService(board: board),
      );
      final label = find.textContaining('Weekly Work');
      final text = tester.widget<Text>(label);
      final footer = tester.widget<Container>(
        find.ancestor(of: label, matching: find.byType(Container)).first,
      );
      final ratio = _contrast(text.style!.color!, footer.color!);
      expect(ratio, greaterThanOrEqualTo(4.5),
          reason: 'text ${text.style!.color} on ${footer.color}: '
              '${ratio.toStringAsFixed(2)}');
    });
  }
}
