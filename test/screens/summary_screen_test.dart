import 'package:flutter_test/flutter_test.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/screens/summary_screen.dart';

import 'screen_test_helpers.dart';

Task _task(
  String id,
  String quadrantId,
  TaskFrequency frequency,
  int streak,
) =>
    Task(
      id: id,
      quadrantId: quadrantId,
      name: id,
      frequency: frequency,
      currentStreak: streak,
    );

void main() {
  group('SummaryScreen.weekRangeLabel', () {
    // These cases sit next to the 2026 daylight saving changes. In a zone
    // that observes them (the suite's default zone does), counting back in
    // 24-hour steps lands on the wrong day.
    test('Wednesday after the spring change starts on Sunday', () {
      expect(
        SummaryScreen.weekRangeLabel(DateTime(2026, 3, 11, 0, 30)),
        'Mar 8 - Mar 14',
      );
    });

    test('Sunday of the autumn change ends on Saturday', () {
      expect(
        SummaryScreen.weekRangeLabel(DateTime(2026, 11, 1, 0, 30)),
        'Nov 1 - Nov 7',
      );
    });

    test('weeks crossing a year end', () {
      expect(
        SummaryScreen.weekRangeLabel(DateTime(2027, 1, 1, 12)),
        'Dec 27 - Jan 2',
      );
    });

    test('Sunday and Saturday belong to the same week', () {
      expect(
        SummaryScreen.weekRangeLabel(DateTime(2026, 12, 13)),
        'Dec 13 - Dec 19',
      );
      expect(
        SummaryScreen.weekRangeLabel(DateTime(2026, 12, 19, 23, 59)),
        'Dec 13 - Dec 19',
      );
    });
  });

  group('SummaryScreen streak labels', () {
    FakeStorageService storage() => FakeStorageService(
          board: testBoard(),
          tasks: [
            _task('read', 'q1', TaskFrequency.daily, 1),
            _task('plan', 'q1', TaskFrequency.weekly, 3),
            _task('run', 'q2', TaskFrequency.weekly, 1),
            _task('stretch', 'q3', TaskFrequency.daily, 2),
            _task('walk', 'q3', TaskFrequency.daily, 4),
          ],
        );

    for (final size in [phoneSize, desktopSize]) {
      testWidgets(
          '${size.width.toInt()}x${size.height.toInt()}: '
          'days for daily tasks, weeks for weekly tasks, singular for 1',
          (tester) async {
        await pumpScreen(
          tester,
          const SummaryScreen(),
          storage: storage(),
          size: size,
        );

        Future<void> expectShown(String text) async {
          await tester.scrollUntilVisible(find.text(text), 100);
          expect(find.text(text), findsOneWidget);
        }

        // Work: one daily task at 1 day, one weekly task at 3 weeks.
        await expectShown('Best Daily Streak: 1 day');
        await expectShown('Best Weekly Streak: 3 weeks');
        await expectShown('Average Daily Streak: 1 day');
        await expectShown('Average Weekly Streak: 3 weeks');

        // Health: a single weekly task at 1 week.
        await expectShown('Best Weekly Streak: 1 week');
        await expectShown('Average Weekly Streak: 1 week');

        // Personal: daily tasks at 2 and 4 days.
        await expectShown('Best Daily Streak: 4 days');
        await expectShown('Average Daily Streak: 3 days');

        expect(find.textContaining('1 days'), findsNothing);
        expect(find.textContaining('1 weeks'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a quadrant without streaks shows no streak lines',
        (tester) async {
      await pumpScreen(
        tester,
        const SummaryScreen(),
        storage: FakeStorageService(
          board: testBoard(),
          tasks: [_task('new', 'q1', TaskFrequency.daily, 0)],
        ),
        size: desktopSize,
      );

      expect(find.textContaining('Streak'), findsNothing);
    });
  });
}
