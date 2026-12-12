import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/screens/home_screen.dart';
import 'package:quad_master/screens/pillar_screen.dart';
import 'package:quad_master/widgets/center_circle.dart';
import 'package:quad_master/widgets/quadrant_tile.dart';

import 'test_harness.dart';

/// Quadrant i (0-based) gets i + 1 open tasks, so badge i reads "${i + 1}".
FakeStorageService storageWithCounts() {
  final tasks = <Task>[];
  for (var i = 0; i < 4; i++) {
    for (var n = 0; n <= i; n++) {
      tasks.add(sampleTask('t$i$n', 'q${i + 1}'));
    }
  }
  return FakeStorageService(board: sampleBoard(), tasks: tasks);
}

Finder badgeOf(int index) => find.descendant(
      of: find.byType(QuadrantTile).at(index),
      matching: find.text('${index + 1}'),
    );

/// The visible pill around the count, not just its digits.
Finder badgeBoxOf(int index) => find
    .ancestor(of: badgeOf(index), matching: find.byType(DecoratedBox))
    .first;

Rect ringRect(WidgetTester tester) => tester.getRect(find.descendant(
      of: find.byType(CenterCircle),
      matching: find.byType(CircularProgressIndicator),
    ));

Rect innerCircleRect(WidgetTester tester) => tester.getRect(find.descendant(
      of: find.byType(CenterCircle),
      matching: find.byType(ClipOval),
    ));

bool isHitAt(WidgetTester tester, Finder finder, Offset point) {
  final target = tester.renderObject(finder);
  final result = tester.hitTestOnBinding(point);
  return result.path.any((entry) => entry.target == target);
}

void main() {
  setUpAll(mockPlatformChannels);

  group('quadrant count badges (062)', () {
    for (final size in layoutSizes) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
            'all four badges are clear of overlays and open their quadrant at '
            '${describeSurface(size, scale)}', (tester) async {
          setSurface(tester, size, textScale: scale);
          await pumpApp(tester, const HomeScreen(), storage: storageWithCounts());

          final window = Offset.zero & size;
          final menu = tester.getRect(find.widgetWithIcon(IconButton, Icons.menu));
          final fab = tester.getRect(find.byType(FloatingActionButton));
          final ring = ringRect(tester);

          for (var i = 0; i < 4; i++) {
            final badge = tester.getRect(badgeBoxOf(i));
            final tile = tester.getRect(find.byType(QuadrantTile).at(i));
            expect(window.expandToInclude(badge), window,
                reason: 'badge $i is outside the window');
            expect(tile.expandToInclude(badge), tile,
                reason: 'badge $i leaves its tile');
            expect(badge.overlaps(menu), isFalse,
                reason: 'badge $i is under the menu button');
            expect(badge.overlaps(fab), isFalse,
                reason: 'badge $i is under the add button');
            expect(rectTouchesCircle(badge, ring), isFalse,
                reason: 'badge $i is under the centre circle');
            expect(isHitAt(tester, badgeOf(i), badge.center), isTrue,
                reason: 'badge $i does not receive taps');
          }

          for (var i = 0; i < 4; i++) {
            await tester.tap(badgeOf(i));
            await tester.pumpAndSettle();
            expect(tester.widget<PillarScreen>(find.byType(PillarScreen)).quadrantId,
                'q${i + 1}');
            tester.state<NavigatorState>(find.byType(Navigator)).pop();
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('centre circle (083, 084)', () {
    final sizes = [...layoutSizes, const Size(1600, 500), const Size(360, 740)];
    for (final size in sizes) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets(
            'stays circular, sized from the shorter side, labels inside, at '
            '${describeSurface(size, scale)}', (tester) async {
          setSurface(tester, size, textScale: scale);
          // Two daily tasks with one done, so the percentage line shows.
          final storage = FakeStorageService(board: sampleBoard(), tasks: [
            sampleTask('a', 'q1'),
            sampleTask('b', 'q2', completed: true),
          ]);
          await pumpApp(tester, const HomeScreen(), storage: storage);
          expect(tester.takeException(), isNull);

          final ring = ringRect(tester);
          final inner = innerCircleRect(tester);
          expect(ring.width, moreOrLessEquals(ring.height, epsilon: 0.01),
              reason: 'progress ring is not circular');
          expect(inner.width, moreOrLessEquals(inner.height, epsilon: 0.01),
              reason: 'inner circle is not circular');
          expect(inner.width,
              moreOrLessEquals(size.shortestSide * 0.35, epsilon: 0.5));

          for (final label in ['Daily', 'Weekly', '50%']) {
            final rect = tester.getRect(find.text(label));
            expect(rectInsideCircle(rect, inner), isTrue,
                reason: '"$label" spills out of the circle');
          }
        });
      }
    }

    testWidgets('Weekly label meets 4.5:1 contrast on its half', (tester) async {
      setSurface(tester, smallPhone);
      await pumpApp(tester, const HomeScreen());

      Color textColor(String label) =>
          tester.renderObject<RenderParagraph>(find.text(label)).text.style!.color!;

      Color halfColor(String label) => tester
          .widget<ColoredBox>(find
              .ancestor(of: find.text(label), matching: find.byType(ColoredBox))
              .first)
          .color;

      expect(contrastRatio(textColor('Weekly'), halfColor('Weekly')),
          greaterThanOrEqualTo(4.5));
      expect(contrastRatio(textColor('Daily'), halfColor('Daily')),
          greaterThanOrEqualTo(4.5));
    });
  });
}
