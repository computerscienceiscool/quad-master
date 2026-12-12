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
      // A streak with no recent completion is cleared on load.
      lastCompletedDate: streak > 0 ? DateTime.now() : null,
    );

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// The label expected for the week holding the calendar date of [local].
/// Worked out in UTC, where every day is 24 hours long, so it does not
/// depend on the host time zone.
String _expectedWeekLabel(DateTime local) {
  final day = DateTime.utc(local.year, local.month, local.day);
  final sunday = day.subtract(Duration(days: day.weekday % 7));
  final saturday = sunday.add(const Duration(days: 6));
  return '${_months[sunday.month - 1]} ${sunday.day} - '
      '${_months[saturday.month - 1]} ${saturday.day}';
}

/// Local dates in [year] after which the host time zone has a different UTC
/// offset, that is, its daylight saving changes. Empty for zones without
/// daylight saving, such as UTC.
List<DateTime> _offsetChanges(int year) {
  final changes = <DateTime>[];
  for (var day = DateTime(year);
      day.year == year;
      day = DateTime(day.year, day.month, day.day + 1)) {
    final next = DateTime(day.year, day.month, day.day + 1);
    if (day.timeZoneOffset != next.timeZoneOffset) changes.add(day);
  }
  return changes;
}

void main() {
  group('SummaryScreen.weekRangeLabel', () {
    // In US zones these dates sit next to the 2026 daylight saving changes.
    // The group below covers the changes of whatever zone the host uses.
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

  group('SummaryScreen.weekRangeLabel across daylight saving changes', () {
    // Counting back in 24-hour steps only goes wrong next to a daylight
    // saving change, and Dart takes local time from the host, so this test
    // finds the host zone's own changes. In a zone without any (a UTC
    // build agent, for example) it is skipped, not passed: run it there
    // with TZ=America/New_York (Linux and macOS).
    final changes = _offsetChanges(2026);

    test(
      'every day of the weeks around each change, near both midnights',
      () {
        for (final change in changes) {
          for (var offset = -7; offset <= 7; offset++) {
            for (final (hour, minute) in [
              (0, 0),
              (0, 30),
              (12, 0),
              (23, 30),
              (23, 59),
            ]) {
              final now = DateTime(
                change.year,
                change.month,
                change.day + offset,
                hour,
                minute,
              );
              expect(
                SummaryScreen.weekRangeLabel(now),
                _expectedWeekLabel(now),
                reason: '$now ${now.timeZoneName}',
              );
            }
          }
        }
      },
      skip: changes.isEmpty
          ? 'The host time zone has no daylight saving change in 2026. '
              'Run with one that has, for example: '
              'TZ=America/New_York flutter test '
              'test/screens/summary_screen_test.dart'
          : false,
    );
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
