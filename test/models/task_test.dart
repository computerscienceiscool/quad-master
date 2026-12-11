import 'package:flutter_test/flutter_test.dart';
import 'package:quad_master/models/task.dart';

// All dates are local times passed in explicitly, so results do not depend
// on when the suite runs. Run this file with TZ=America/New_York as well:
// 8 March 2026 (23 hours) and 1 November 2026 (25 hours) are daylight saving
// changes there, so the 'daylight saving' groups then cover them.

Task dailyTask({
  bool isCompleted = false,
  DateTime? completedAt,
  List<DateTime>? history,
  int currentStreak = 0,
  DateTime? lastCompletedDate,
  int? totalCompletions,
}) =>
    Task(
      id: 'test-id',
      quadrantId: 'quad-1',
      name: 'Test Task',
      frequency: TaskFrequency.daily,
      isCompleted: isCompleted,
      completedAt: completedAt,
      completionHistory: history,
      currentStreak: currentStreak,
      lastCompletedDate: lastCompletedDate,
      totalCompletions: totalCompletions,
    );

Task weeklyTask({
  bool isCompleted = false,
  DateTime? completedAt,
  List<DateTime>? history,
  int currentStreak = 0,
  DateTime? lastCompletedDate,
}) =>
    Task(
      id: 'test-id',
      quadrantId: 'quad-1',
      name: 'Test Task',
      frequency: TaskFrequency.weekly,
      isCompleted: isCompleted,
      completedAt: completedAt,
      completionHistory: history,
      currentStreak: currentStreak,
      lastCompletedDate: lastCompletedDate,
    );

/// A task completed at the last entry of [history], with the streak and
/// last completion date that history implies.
Task completedTask(
  TaskFrequency frequency,
  List<DateTime> history,
  int streak,
) =>
    Task(
      id: 'test-id',
      quadrantId: 'quad-1',
      name: 'Test Task',
      frequency: frequency,
      isCompleted: true,
      completedAt: history.last,
      completionHistory: List.of(history),
      currentStreak: streak,
      lastCompletedDate: history.last,
    );

/// [count] consecutive days ending on [lastDay], one completion each at noon.
List<DateTime> consecutiveDays(DateTime lastDay, int count) => [
      for (var i = count - 1; i >= 0; i--)
        DateTime(lastDay.year, lastDay.month, lastDay.day - i, 12),
    ];

void main() {
  group('Task', () {
    group('creation', () {
      test('creates with required fields', () {
        final task = Task(
          id: 'test-id',
          quadrantId: 'quad-1',
          name: 'Test Task',
          frequency: TaskFrequency.daily,
        );

        expect(task.id, 'test-id');
        expect(task.quadrantId, 'quad-1');
        expect(task.name, 'Test Task');
        expect(task.frequency, TaskFrequency.daily);
        expect(task.isCompleted, false);
        expect(task.completedAt, isNull);
        expect(task.completionHistory, isEmpty);
        expect(task.currentStreak, 0);
        expect(task.lastCompletedDate, isNull);
        expect(task.totalCompletions, 0);
      });

      test('creates with optional fields', () {
        final completedAt = DateTime(2026, 1, 10);
        final history = [DateTime(2026, 1, 9), DateTime(2026, 1, 10)];

        final task = Task(
          id: 'test-id',
          quadrantId: 'quad-1',
          name: 'Test Task',
          frequency: TaskFrequency.daily,
          isCompleted: true,
          completedAt: completedAt,
          completionHistory: history,
          currentStreak: 2,
          lastCompletedDate: completedAt,
          totalCompletions: 40,
        );

        expect(task.isCompleted, true);
        expect(task.completedAt, completedAt);
        expect(task.completionHistory, history);
        expect(task.currentStreak, 2);
        expect(task.totalCompletions, 40);
      });

      test('totalCompletions defaults to the history length', () {
        final task = dailyTask(
          history: [DateTime(2026, 1, 9), DateTime(2026, 1, 10)],
        );

        expect(task.totalCompletions, 2);
      });
    });

    group('calendar helpers', () {
      test('startOfDay is local midnight of the same date', () {
        expect(Task.startOfDay(DateTime(2026, 1, 10, 23, 59)),
            DateTime(2026, 1, 10));
        expect(Task.startOfDay(DateTime(2026, 1, 10)), DateTime(2026, 1, 10));
      });

      test('startOfWeek is the Sunday on or before the date', () {
        // 4 January 2026 is a Sunday.
        expect(Task.startOfWeek(DateTime(2026, 1, 4, 8)), DateTime(2026, 1, 4));
        expect(Task.startOfWeek(DateTime(2026, 1, 7)), DateTime(2026, 1, 4));
        expect(Task.startOfWeek(DateTime(2026, 1, 10, 23, 59)),
            DateTime(2026, 1, 4));
        expect(Task.startOfWeek(DateTime(2026, 1, 11)), DateTime(2026, 1, 11));
      });

      test('startOfWeek crosses month and year boundaries', () {
        expect(Task.startOfWeek(DateTime(2026, 1, 2)), DateTime(2025, 12, 28));
        expect(Task.startOfWeek(DateTime(2026, 3, 3)), DateTime(2026, 3, 1));
      });
    });

    group('shouldReset', () {
      test('returns false when not completed', () {
        expect(dailyTask().shouldReset(DateTime(2026, 1, 10)), false);
      });

      test('daily task resets on different day', () {
        final task = dailyTask(
          isCompleted: true,
          completedAt: DateTime(2026, 1, 10, 15, 0),
        );

        // Same day - should not reset
        expect(task.shouldReset(DateTime(2026, 1, 10, 23, 59)), false);

        // Next day - should reset
        expect(task.shouldReset(DateTime(2026, 1, 11, 0, 1)), true);
      });

      test('daily task resets across a year boundary', () {
        final task = dailyTask(
          isCompleted: true,
          completedAt: DateTime(2026, 12, 31, 23, 59),
        );

        expect(task.shouldReset(DateTime(2027, 1, 1)), true);
      });

      test('weekly task resets on different week', () {
        // Jan 5, 2026 is Monday (week of Jan 4 Sunday)
        final task = weeklyTask(
          isCompleted: true,
          completedAt: DateTime(2026, 1, 5),
        );

        // Same week - Jan 10 is Saturday, same week as Jan 5
        expect(task.shouldReset(DateTime(2026, 1, 10)), false);

        // Next week - Jan 11 is Sunday (new week starts)
        expect(task.shouldReset(DateTime(2026, 1, 11)), true);
      });
    });

    group('complete', () {
      test('marks task completed at the given time', () {
        final now = DateTime(2026, 1, 10, 9, 30);
        final task = dailyTask();

        task.complete(now: now);

        expect(task.isCompleted, true);
        expect(task.completedAt, now);
        expect(task.completionHistory, [now]);
        expect(task.currentStreak, 1);
        expect(task.lastCompletedDate, now);
        expect(task.totalCompletions, 1);
      });

      test('uses the current time by default', () {
        final task = dailyTask();
        final before = DateTime.now();

        task.complete();

        expect(task.completedAt, isNotNull);
        expect(task.completedAt!.isBefore(before), false);
        expect(task.currentStreak, 1);
      });

      test('totalCompletions keeps counting past the trimmed history', () {
        final task = dailyTask(
          history: [DateTime(2026, 1, 9)],
          totalCompletions: 250,
          currentStreak: 1,
          lastCompletedDate: DateTime(2026, 1, 9),
        );

        task.complete(now: DateTime(2026, 1, 10));

        expect(task.totalCompletions, 251);
      });
    });

    group('daily streak', () {
      test('increments for consecutive days', () {
        final yesterday = DateTime(2026, 1, 9, 20);
        final task = dailyTask(
          history: [yesterday],
          currentStreak: 1,
          lastCompletedDate: yesterday,
        );

        task.complete(now: DateTime(2026, 1, 10, 8));

        expect(task.currentStreak, 2);
      });

      test('increments across a year boundary', () {
        final task = dailyTask(
          history: [DateTime(2026, 12, 31, 23, 59)],
          currentStreak: 5,
          lastCompletedDate: DateTime(2026, 12, 31, 23, 59),
        );

        task.complete(now: DateTime(2027, 1, 1, 0, 1));

        expect(task.currentStreak, 6);
      });

      test('resets after gap', () {
        final twoDaysAgo = DateTime(2026, 1, 8);
        final task = dailyTask(
          history: [twoDaysAgo],
          currentStreak: 5,
          lastCompletedDate: twoDaysAgo,
        );

        task.complete(now: DateTime(2026, 1, 10));

        expect(task.currentStreak, 1);
      });

      test('same day re-completion keeps the streak without double counting',
          () {
        final earlierToday = DateTime(2026, 1, 10, 8);
        final task = dailyTask(
          history: [earlierToday],
          currentStreak: 1,
          lastCompletedDate: earlierToday,
        );

        task.complete(now: DateTime(2026, 1, 10, 18));

        // The day already counts towards the streak, so it stays at 1,
        // which is also what recalculating from the history gives.
        expect(task.currentStreak, 1);
        expect(task.lastCompletedDate, DateTime(2026, 1, 10, 18));
      });
    });

    group('weekly streak', () {
      test('first completion sets streak to 1', () {
        final task = weeklyTask();

        task.complete(now: DateTime(2026, 1, 7));

        expect(task.currentStreak, 1);
      });

      test('increments for consecutive weeks', () {
        // Wednesday 7 January, then Monday 12 January of the next week.
        final task = weeklyTask(
          history: [DateTime(2026, 1, 7)],
          currentStreak: 3,
          lastCompletedDate: DateTime(2026, 1, 7),
        );

        task.complete(now: DateTime(2026, 1, 12));

        expect(task.currentStreak, 4);
      });

      test('Saturday then Sunday is two consecutive weeks', () {
        final task = weeklyTask(
          history: [DateTime(2026, 1, 10, 23)],
          currentStreak: 1,
          lastCompletedDate: DateTime(2026, 1, 10, 23),
        );

        task.complete(now: DateTime(2026, 1, 11, 1));

        expect(task.currentStreak, 2);
      });

      test('increments across a year boundary', () {
        // Tuesday 30 December 2025 is in the week of Sunday 28 December;
        // Monday 5 January 2026 is in the next week.
        final task = weeklyTask(
          history: [DateTime(2025, 12, 30)],
          currentStreak: 2,
          lastCompletedDate: DateTime(2025, 12, 30),
        );

        task.complete(now: DateTime(2026, 1, 5));

        expect(task.currentStreak, 3);
      });

      test('same week re-completion keeps the streak', () {
        final task = weeklyTask(
          history: [DateTime(2026, 1, 5)],
          currentStreak: 2,
          lastCompletedDate: DateTime(2026, 1, 5),
        );

        task.complete(now: DateTime(2026, 1, 10));

        expect(task.currentStreak, 2);
      });

      test('resets after a skipped week', () {
        final task = weeklyTask(
          history: [DateTime(2026, 1, 5)],
          currentStreak: 4,
          lastCompletedDate: DateTime(2026, 1, 5),
        );

        task.complete(now: DateTime(2026, 1, 19));

        expect(task.currentStreak, 1);
      });
    });

    group('daylight saving', () {
      test('weekly task done just after midnight on a Monday does not reset '
          'the same week', () {
        final task = weeklyTask(
          isCompleted: true,
          completedAt: DateTime(2026, 3, 9, 0, 30),
        );

        expect(task.shouldReset(DateTime(2026, 3, 9, 10)), false);
        expect(task.shouldReset(DateTime(2026, 3, 11, 0, 30)), false);
        expect(task.shouldReset(DateTime(2026, 3, 14, 23, 59)), false);
        expect(task.shouldReset(DateTime(2026, 3, 15)), true);
      });

      test('weekly task done just after midnight on a Saturday stays done', () {
        final task = weeklyTask(
          isCompleted: true,
          completedAt: DateTime(2026, 3, 14, 0, 30),
        );

        expect(Task.startOfWeek(DateTime(2026, 3, 14, 0, 30)),
            DateTime(2026, 3, 8));
        expect(task.shouldReset(DateTime(2026, 3, 14, 12)), false);
      });

      test('week start after the autumn change', () {
        expect(Task.startOfWeek(DateTime(2026, 11, 7, 23, 30)),
            DateTime(2026, 11, 1));
        expect(Task.startOfWeek(DateTime(2026, 11, 1, 23, 30)),
            DateTime(2026, 11, 1));
      });

      test('daily streak continues across the spring change', () {
        final task = dailyTask(
          history: [DateTime(2026, 3, 8, 22)],
          currentStreak: 1,
          lastCompletedDate: DateTime(2026, 3, 8, 22),
        );

        task.complete(now: DateTime(2026, 3, 9, 0, 30));

        expect(task.currentStreak, 2);
      });

      test('daily streak continues across the autumn change', () {
        final task = dailyTask(
          history: [DateTime(2026, 10, 31, 23, 30)],
          currentStreak: 1,
          lastCompletedDate: DateTime(2026, 10, 31, 23, 30),
        );

        task.complete(now: DateTime(2026, 11, 1, 23, 30));

        expect(task.currentStreak, 2);
      });

      test('recalculating a daily streak across the spring change', () {
        final task = completedTask(TaskFrequency.daily, [
          DateTime(2026, 3, 7, 21),
          DateTime(2026, 3, 8, 22),
          DateTime(2026, 3, 9, 0, 30),
          DateTime(2026, 3, 10, 9),
        ], 4);

        task.uncomplete(now: DateTime(2026, 3, 10, 10));

        expect(task.currentStreak, 3);
      });

      test('recalculating a daily streak across the autumn change', () {
        final task = completedTask(TaskFrequency.daily, [
          DateTime(2026, 10, 30, 21),
          DateTime(2026, 10, 31, 22),
          DateTime(2026, 11, 1, 23, 30),
          DateTime(2026, 11, 2, 8),
        ], 4);

        task.uncomplete(now: DateTime(2026, 11, 2, 9));

        expect(task.currentStreak, 3);
      });

      test('daily streak is alive until the end of the next day', () {
        final task = dailyTask(
          currentStreak: 3,
          lastCompletedDate: DateTime(2026, 3, 8, 22),
        );

        expect(task.isStreakAlive(DateTime(2026, 3, 9, 23, 59)), true);
        expect(task.isStreakAlive(DateTime(2026, 3, 10)), false);
      });
    });

    group('uncomplete', () {
      test('marks task not completed', () {
        final task = completedTask(
            TaskFrequency.daily, [DateTime(2026, 1, 10, 9)], 1);

        task.uncomplete(now: DateTime(2026, 1, 10, 10));

        expect(task.isCompleted, false);
        expect(task.completedAt, isNull);
      });

      test('removes last completion from history', () {
        final history = [
          DateTime(2026, 1, 9),
          DateTime(2026, 1, 10),
        ];
        final task = completedTask(TaskFrequency.daily, history, 2);

        task.uncomplete(now: DateTime(2026, 1, 10, 12));

        expect(task.completionHistory, hasLength(1));
        expect(task.completionHistory.first, history.first);
      });

      test('recalculates streak after undo', () {
        final history = [
          DateTime(2026, 1, 9),
          DateTime(2026, 1, 10),
          DateTime(2026, 1, 11),
        ];
        final task = completedTask(TaskFrequency.daily, history, 3);

        task.uncomplete(now: DateTime(2026, 1, 11, 12));

        expect(task.currentStreak, 2);
        expect(task.lastCompletedDate, history[1]);
      });

      test('streak becomes 0 when history empty', () {
        final task = completedTask(
            TaskFrequency.daily, [DateTime(2026, 1, 10, 9)], 1);

        task.uncomplete(now: DateTime(2026, 1, 10, 10));

        expect(task.currentStreak, 0);
        expect(task.lastCompletedDate, isNull);
      });

      test('decrements totalCompletions', () {
        final task = completedTask(
            TaskFrequency.daily, [DateTime(2026, 1, 10, 9)], 1)
          ..totalCompletions = 30;

        task.uncomplete(now: DateTime(2026, 1, 10, 10));

        expect(task.totalCompletions, 29);
      });

      test('counts several completions on one day as one', () {
        final task = completedTask(TaskFrequency.daily, [
          DateTime(2026, 1, 9),
          DateTime(2026, 1, 10, 8),
          DateTime(2026, 1, 10, 18),
          DateTime(2026, 1, 11),
        ], 3);

        task.uncomplete(now: DateTime(2026, 1, 11, 12));

        expect(task.currentStreak, 2);
      });

      test('does not bring back a streak that had already ended', () {
        final task = completedTask(TaskFrequency.daily, [
          DateTime(2026, 1, 1),
          DateTime(2026, 1, 2),
          DateTime(2026, 1, 3),
          DateTime(2026, 1, 20, 9),
        ], 1);

        task.uncomplete(now: DateTime(2026, 1, 20, 10));

        expect(task.currentStreak, 0);
        expect(task.lastCompletedDate, DateTime(2026, 1, 3));
      });

      test('keeps a streak longer than the 90 days of history', () {
        // 120-day streak, trimmed to today and the 90 days before it.
        final today = DateTime(2026, 6, 30, 12);
        final task =
            completedTask(TaskFrequency.daily, consecutiveDays(today, 91), 120);

        task.uncomplete(now: DateTime(2026, 6, 30, 13));

        expect(task.currentStreak, 119);
      });

      test('keeps a weekly streak longer than the 90 days of history', () {
        // 20-week streak; 13 weeks are left after the 90-day trim.
        final thisWeek = DateTime(2026, 6, 30, 12);
        final history = [
          for (var i = 12; i >= 0; i--)
            DateTime(thisWeek.year, thisWeek.month, thisWeek.day - 7 * i, 12),
        ];
        final task = completedTask(TaskFrequency.weekly, history, 20);

        task.uncomplete(now: DateTime(2026, 6, 30, 13));

        expect(task.currentStreak, 19);
      });

      test('trusts the history over the stored streak when it is complete',
          () {
        // A stored streak of 6 over three days of history, as left by older
        // versions that counted a day twice.
        final task = completedTask(TaskFrequency.daily, [
          DateTime(2026, 1, 9),
          DateTime(2026, 1, 10),
          DateTime(2026, 1, 11),
        ], 6);

        task.uncomplete(now: DateTime(2026, 1, 11, 12));

        expect(task.currentStreak, 2);
      });

      test('recalculates a weekly streak across a year boundary', () {
        final task = completedTask(TaskFrequency.weekly, [
          DateTime(2025, 12, 23),
          DateTime(2025, 12, 30),
          DateTime(2026, 1, 6),
          DateTime(2026, 1, 13),
        ], 4);

        task.uncomplete(now: DateTime(2026, 1, 13, 12));

        expect(task.currentStreak, 3);
        expect(task.lastCompletedDate, DateTime(2026, 1, 6));
      });

      test('does nothing when the task is not completed', () {
        final task = dailyTask(
          history: [DateTime(2026, 1, 9)],
          currentStreak: 1,
          lastCompletedDate: DateTime(2026, 1, 9),
        );

        task.uncomplete(now: DateTime(2026, 1, 10));

        expect(task.completionHistory, hasLength(1));
        expect(task.currentStreak, 1);
        expect(task.totalCompletions, 1);
      });
    });

    group('broken streaks', () {
      test('daily streak is alive on the day of and the day after', () {
        final task = dailyTask(
          currentStreak: 3,
          lastCompletedDate: DateTime(2026, 1, 9, 23),
        );

        expect(task.isStreakAlive(DateTime(2026, 1, 9, 23, 30)), true);
        expect(task.isStreakAlive(DateTime(2026, 1, 10, 23, 59)), true);
        expect(task.isStreakAlive(DateTime(2026, 1, 11)), false);
      });

      test('weekly streak is alive this week and next week', () {
        // Saturday 3 January is in the week of Sunday 28 December.
        final task = weeklyTask(
          currentStreak: 3,
          lastCompletedDate: DateTime(2026, 1, 3),
        );

        expect(task.isStreakAlive(DateTime(2026, 1, 3, 12)), true);
        expect(task.isStreakAlive(DateTime(2026, 1, 10, 23, 59)), true);
        expect(task.isStreakAlive(DateTime(2026, 1, 11)), false);
      });

      test('clearBrokenStreak zeroes a broken daily streak', () {
        final task = dailyTask(
          history: [DateTime(2026, 1, 1), DateTime(2026, 1, 2)],
          currentStreak: 12,
          lastCompletedDate: DateTime(2026, 1, 2),
        );

        expect(task.clearBrokenStreak(DateTime(2026, 1, 12)), true);
        expect(task.currentStreak, 0);
        expect(task.completionHistory, hasLength(2));
        expect(task.lastCompletedDate, DateTime(2026, 1, 2));
      });

      test('clearBrokenStreak zeroes a broken weekly streak', () {
        final task = weeklyTask(
          currentStreak: 5,
          lastCompletedDate: DateTime(2026, 1, 5),
        );

        expect(task.clearBrokenStreak(DateTime(2026, 1, 18)), true);
        expect(task.currentStreak, 0);
      });

      test('clearBrokenStreak keeps a live streak', () {
        final task = dailyTask(
          currentStreak: 4,
          lastCompletedDate: DateTime(2026, 1, 9),
        );

        expect(task.clearBrokenStreak(DateTime(2026, 1, 10)), false);
        expect(task.currentStreak, 4);
      });

      test('clearBrokenStreak reports no change for a zero streak', () {
        final task = dailyTask(lastCompletedDate: DateTime(2026, 1, 1));

        expect(task.clearBrokenStreak(DateTime(2026, 1, 10)), false);
      });

      test('a streak without a last completion date is broken', () {
        final task = dailyTask(currentStreak: 2);

        expect(task.clearBrokenStreak(DateTime(2026, 1, 10)), true);
        expect(task.currentStreak, 0);
      });
    });

    group('reset', () {
      test('clears completion but keeps history', () {
        final history = [DateTime(2026, 1, 9), DateTime(2026, 1, 10)];
        final task = completedTask(TaskFrequency.daily, history, 2);

        task.reset();

        expect(task.isCompleted, false);
        expect(task.completedAt, isNull);
        expect(task.completionHistory, hasLength(2));
        expect(task.currentStreak, 2);
      });
    });

    group('restoreCompletionFrom', () {
      test('puts back completion fields and keeps the current name', () {
        final task = dailyTask(
          history: [DateTime(2026, 1, 9)],
          currentStreak: 1,
          lastCompletedDate: DateTime(2026, 1, 9),
          totalCompletions: 7,
        );
        final snapshot = task.copyWith();

        task.complete(now: DateTime(2026, 1, 10));
        task.name = 'Renamed';
        task.restoreCompletionFrom(snapshot);

        expect(task.name, 'Renamed');
        expect(task.isCompleted, false);
        expect(task.completedAt, isNull);
        expect(task.completionHistory, [DateTime(2026, 1, 9)]);
        expect(task.currentStreak, 1);
        expect(task.lastCompletedDate, DateTime(2026, 1, 9));
        expect(task.totalCompletions, 7);
      });

      test('copies the history instead of sharing it', () {
        final task = dailyTask(history: [DateTime(2026, 1, 9)]);
        final snapshot = task.copyWith();

        task.restoreCompletionFrom(snapshot);
        task.completionHistory.add(DateTime(2026, 1, 10));

        expect(snapshot.completionHistory, hasLength(1));
      });
    });

    group('getCompletionsInPeriod', () {
      test('counts completions in date range', () {
        final history = [
          DateTime(2026, 1, 5),
          DateTime(2026, 1, 10),
          DateTime(2026, 1, 15),
          DateTime(2026, 1, 20),
        ];

        final task = dailyTask(history: history);

        final count = task.getCompletionsInPeriod(
          DateTime(2026, 1, 8),
          DateTime(2026, 1, 18),
        );

        expect(count, 2);
      });
    });

    group('completionDaysBetween', () {
      test('counts distinct days with a completion, both ends included', () {
        final task = dailyTask(history: [
          DateTime(2026, 1, 3, 23), // before the range
          DateTime(2026, 1, 4, 0, 5),
          DateTime(2026, 1, 6, 8),
          DateTime(2026, 1, 6, 20), // same day again
          DateTime(2026, 1, 8, 23, 59),
          DateTime(2026, 1, 9), // after the range
        ]);

        expect(
          task.completionDaysBetween(
              DateTime(2026, 1, 4), DateTime(2026, 1, 8, 9)),
          3,
        );
      });

      test('is 0 without history', () {
        expect(
          dailyTask().completionDaysBetween(
              DateTime(2026, 1, 4), DateTime(2026, 1, 8)),
          0,
        );
      });
    });

    group('JSON serialization', () {
      test('toJson includes all fields', () {
        final completedAt = DateTime(2026, 1, 10, 15, 30);
        final history = [DateTime(2026, 1, 9), DateTime(2026, 1, 10)];

        final task = Task(
          id: 'test-id',
          quadrantId: 'quad-1',
          name: 'Test Task',
          frequency: TaskFrequency.daily,
          isCompleted: true,
          completedAt: completedAt,
          completionHistory: history,
          currentStreak: 2,
          lastCompletedDate: completedAt,
          totalCompletions: 12,
        );

        final json = task.toJson();

        expect(json['id'], 'test-id');
        expect(json['quadrantId'], 'quad-1');
        expect(json['name'], 'Test Task');
        expect(json['frequency'], 'daily');
        expect(json['isCompleted'], true);
        expect(json['completedAt'], completedAt.toIso8601String());
        expect(json['completionHistory'], hasLength(2));
        expect(json['currentStreak'], 2);
        expect(json['totalCompletions'], 12);
      });

      test('fromJson creates equivalent task', () {
        final original = Task(
          id: 'test-id',
          quadrantId: 'quad-1',
          name: 'Test Task',
          frequency: TaskFrequency.weekly,
          isCompleted: true,
          completedAt: DateTime(2026, 1, 10),
          completionHistory: [DateTime(2026, 1, 3), DateTime(2026, 1, 10)],
          currentStreak: 2,
          lastCompletedDate: DateTime(2026, 1, 10),
          totalCompletions: 15,
        );

        final json = original.toJson();
        final restored = Task.fromJson(json);

        expect(restored.id, original.id);
        expect(restored.quadrantId, original.quadrantId);
        expect(restored.name, original.name);
        expect(restored.frequency, original.frequency);
        expect(restored.isCompleted, original.isCompleted);
        expect(restored.currentStreak, original.currentStreak);
        expect(restored.completionHistory, hasLength(2));
        expect(restored.totalCompletions, 15);
      });

      test('fromJson handles null optional fields', () {
        final json = {
          'id': 'test-id',
          'quadrantId': 'quad-1',
          'name': 'Test Task',
          'frequency': 'daily',
        };

        final task = Task.fromJson(json);

        expect(task.isCompleted, false);
        expect(task.completedAt, isNull);
        expect(task.completionHistory, isEmpty);
        expect(task.currentStreak, 0);
        expect(task.totalCompletions, 0);
      });

      test('fromJson without totalCompletions uses the history length', () {
        final task = Task.fromJson({
          'id': 'test-id',
          'quadrantId': 'quad-1',
          'name': 'Test Task',
          'frequency': 'daily',
          'completionHistory': [
            DateTime(2026, 1, 9).toIso8601String(),
            DateTime(2026, 1, 10).toIso8601String(),
          ],
        });

        expect(task.totalCompletions, 2);
      });

      test('fromJson ignores a totalCompletions that is not an integer', () {
        final task = Task.fromJson({
          'id': 'test-id',
          'quadrantId': 'quad-1',
          'name': 'Test Task',
          'frequency': 'daily',
          'completionHistory': [DateTime(2026, 1, 9).toIso8601String()],
          'totalCompletions': 'many',
        });

        expect(task.totalCompletions, 1);
      });
    });

    group('copyWith', () {
      test('creates copy with updated fields', () {
        final original = Task(
          id: 'test-id',
          quadrantId: 'quad-1',
          name: 'Original Name',
          frequency: TaskFrequency.daily,
          currentStreak: 5,
          totalCompletions: 9,
        );

        final copy = original.copyWith(
          name: 'New Name',
          frequency: TaskFrequency.weekly,
        );

        expect(copy.id, original.id);
        expect(copy.quadrantId, original.quadrantId);
        expect(copy.name, 'New Name');
        expect(copy.frequency, TaskFrequency.weekly);
        expect(copy.currentStreak, 5);
        expect(copy.totalCompletions, 9);
      });

      test('creates independent copy of history', () {
        final original = dailyTask(history: [DateTime(2026, 1, 10)]);

        final copy = original.copyWith();
        copy.completionHistory.add(DateTime(2026, 1, 11));

        expect(original.completionHistory, hasLength(1));
        expect(copy.completionHistory, hasLength(2));
      });
    });

    group('cleanupOldHistory', () {
      test('removes entries older than 90 days', () {
        final now = DateTime(2026, 6, 30, 12);
        DateTime daysAgo(int days) =>
            DateTime(now.year, now.month, now.day - days, 12);
        final task = dailyTask(history: [
          daysAgo(100),
          daysAgo(95),
          daysAgo(50),
          daysAgo(10),
        ]);

        task.cleanupOldHistory(now: now);

        expect(task.completionHistory, [daysAgo(50), daysAgo(10)]);
      });

      test('keeps the whole of the 90th day back', () {
        final now = DateTime(2026, 6, 30, 12);
        final task = dailyTask(history: [
          DateTime(2026, 4, 1, 23, 59), // 90 days before 30 June is 1 April
          DateTime(2026, 4, 1, 0, 0),
          DateTime(2026, 3, 31, 23, 59),
        ]);

        task.cleanupOldHistory(now: now);

        expect(task.completionHistory, [
          DateTime(2026, 4, 1, 23, 59),
          DateTime(2026, 4, 1, 0, 0),
        ]);
      });

      test('does not change totalCompletions', () {
        final task = dailyTask(
          history: [DateTime(2026, 1, 1)],
          totalCompletions: 1,
        );

        task.cleanupOldHistory(now: DateTime(2026, 6, 30));

        expect(task.completionHistory, isEmpty);
        expect(task.totalCompletions, 1);
      });
    });
  });
}
