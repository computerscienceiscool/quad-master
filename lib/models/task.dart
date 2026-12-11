import 'dart:math' as math;

enum TaskFrequency { daily, weekly }

class Task {
  final String id;
  final String quadrantId;
  String name;
  TaskFrequency frequency;
  bool isCompleted;
  DateTime? completedAt;

  // History tracking (new in v2)
  List<DateTime> completionHistory;
  int currentStreak;
  DateTime? lastCompletedDate;

  /// Every completion ever recorded. Unlike [completionHistory], which only
  /// keeps the last 90 days, this keeps counting.
  int totalCompletions;

  /// Days of completion history kept in storage.
  static const int historyDays = 90;

  Task({
    required this.id,
    required this.quadrantId,
    required this.name,
    required this.frequency,
    this.isCompleted = false,
    this.completedAt,
    List<DateTime>? completionHistory,
    this.currentStreak = 0,
    this.lastCompletedDate,
    int? totalCompletions,
  })  : completionHistory = completionHistory ?? [],
        totalCompletions = totalCompletions ?? completionHistory?.length ?? 0;

  // ============ Calendar arithmetic ============
  //
  // Days and weeks are local calendar dates, built with DateTime(y, m, d + n)
  // and compared by year, month and day. Subtracting a 24-hour Duration would
  // land on the wrong date next to a daylight saving change, when a day lasts
  // 23 or 25 hours.

  /// Midnight at the start of the local calendar day of [date].
  static DateTime startOfDay(DateTime date) {
    final local = date.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  /// Start of the week containing [date]. Weeks start on Sunday.
  static DateTime startOfWeek(DateTime date) {
    final day = startOfDay(date);
    // Dart weekday: Mon=1 ... Sun=7, so weekday % 7 is the days since Sunday.
    return _addDays(day, -(day.weekday % 7));
  }

  static DateTime _addDays(DateTime day, int days) =>
      DateTime(day.year, day.month, day.day + days);

  static bool _isSameDay(DateTime a, DateTime b) {
    final x = a.toLocal();
    final y = b.toLocal();
    return x.year == y.year && x.month == y.month && x.day == y.day;
  }

  /// Start of the day (daily) or week (weekly) containing [date].
  DateTime _periodStart(DateTime date) => frequency == TaskFrequency.daily
      ? startOfDay(date)
      : startOfWeek(date);

  /// Start of the period before the one starting at [periodStart].
  DateTime _previousPeriodStart(DateTime periodStart) => _addDays(
      periodStart, frequency == TaskFrequency.daily ? -1 : -7);

  bool _isSamePeriod(DateTime a, DateTime b) =>
      _isSameDay(_periodStart(a), _periodStart(b));

  // ============ Completion ============

  /// Check if task should be reset based on current time
  bool shouldReset(DateTime now) {
    if (!isCompleted || completedAt == null) return false;

    // Reset if completed on a different day (daily) or in a different week
    // (weekly, weeks start on Sunday)
    return !_isSamePeriod(completedAt!, now);
  }

  /// Mark task as completed at [now] (default: the current time)
  void complete({DateTime? now}) {
    final at = now ?? DateTime.now();
    isCompleted = true;
    completedAt = at;

    // Add to history
    completionHistory.add(at);
    totalCompletions++;

    // Update streak
    _updateStreak(at);
  }

  /// Update streak calculation
  void _updateStreak(DateTime completionDate) {
    final last = lastCompletedDate;
    if (last == null) {
      // First completion
      currentStreak = 1;
    } else if (_isSamePeriod(last, completionDate)) {
      // Completed again in the same day or week: that period already
      // counts towards the streak.
      if (currentStreak < 1) currentStreak = 1;
    } else if (_isSameDay(_periodStart(last),
        _previousPeriodStart(_periodStart(completionDate)))) {
      // Completed yesterday (daily) or last week (weekly)
      currentStreak++;
    } else {
      // Streak broken
      currentStreak = 1;
    }

    lastCompletedDate = completionDate;
  }

  /// Reopen a completed task (undo). Removes this period's completion from
  /// the history and works out the streak as it was before it. [now]
  /// (default: the current time) decides whether that streak is still alive.
  void uncomplete({DateTime? now}) {
    if (!isCompleted) return;

    final streakBefore = currentStreak;
    final lastBefore = lastCompletedDate;
    final completion = completedAt ??
        (completionHistory.isEmpty ? null : completionHistory.reduce(_later));

    isCompleted = false;
    completedAt = null;

    // Remove this period's completion from history
    var removed = 0;
    if (completion != null) {
      final countBefore = completionHistory.length;
      completionHistory.removeWhere((d) => _isSamePeriod(d, completion));
      removed = countBefore - completionHistory.length;
    }
    totalCompletions = math.max(0, totalCompletions - math.max(1, removed));

    // Recalculate streak
    final run = _streakFromHistory(now ?? DateTime.now());
    lastCompletedDate = run.last;
    currentStreak = run.streak;

    // History only keeps 90 days. If the streak runs back past that, the
    // history cannot show how long it is, and the stored streak minus the
    // removed period is the better count.
    final removedHead = completion != null &&
        lastBefore != null &&
        _isSamePeriod(lastBefore, completion);
    if (run.truncated && removedHead) {
      currentStreak = math.max(currentStreak, streakBefore - 1);
    }
  }

  static DateTime _later(DateTime a, DateTime b) => a.isAfter(b) ? a : b;

  /// The streak ending at the latest completion in history, counting each
  /// day (daily) or week (weekly) once, or 0 if that completion is too old
  /// for the streak to be alive at [now]. [truncated] is true when the
  /// streak reaches back to the 90-day history limit, so it may be longer.
  ({int streak, DateTime? last, bool truncated}) _streakFromHistory(
      DateTime now) {
    if (completionHistory.isEmpty) {
      return (streak: 0, last: null, truncated: false);
    }

    // Sort history, then walk back from the most recent completion
    completionHistory.sort();
    final last = completionHistory.last;
    var period = _periodStart(last);
    var streak = 1;
    var broken = false;

    for (int i = completionHistory.length - 2; i >= 0; i--) {
      final previous = _periodStart(completionHistory[i]);
      if (_isSameDay(previous, period)) continue; // Same period counts once
      if (_isSameDay(previous, _previousPeriodStart(period))) {
        streak++;
        period = previous;
      } else {
        broken = true;
        break; // Streak broken
      }
    }

    if (!_isAliveAt(last, now)) {
      return (streak: 0, last: last, truncated: false);
    }

    // Completions before the cutoff have been trimmed, so a period that
    // starts before it may have had one.
    final cutoff = _addDays(startOfDay(now), -historyDays);
    final truncated =
        !broken && _previousPeriodStart(period).isBefore(cutoff);
    return (streak: streak, last: last, truncated: truncated);
  }

  /// Whether a streak whose last completion was [last] can still continue
  /// at [now]: the completion fell in the current period or the one before.
  bool _isAliveAt(DateTime last, DateTime now) {
    final previousPeriod = _previousPeriodStart(_periodStart(now));
    return !_periodStart(last).isBefore(previousPeriod);
  }

  /// Whether the streak is still alive at [now]: the task was last completed
  /// today or yesterday (daily), or this week or last week (weekly).
  bool isStreakAlive(DateTime now) {
    final last = lastCompletedDate;
    return last != null && _isAliveAt(last, now);
  }

  /// Set [currentStreak] to 0 if the streak is broken at [now]. Returns
  /// whether anything changed.
  bool clearBrokenStreak(DateTime now) {
    if (currentStreak == 0 || isStreakAlive(now)) return false;
    currentStreak = 0;
    return true;
  }

  /// Put back the completion state saved in [snapshot], a copy of this task
  /// taken before it was completed. The name and frequency stay as they are.
  void restoreCompletionFrom(Task snapshot) {
    isCompleted = snapshot.isCompleted;
    completedAt = snapshot.completedAt;
    completionHistory = List.of(snapshot.completionHistory);
    currentStreak = snapshot.currentStreak;
    lastCompletedDate = snapshot.lastCompletedDate;
    totalCompletions = snapshot.totalCompletions;
  }

  /// Reset task for new period
  void reset() {
    isCompleted = false;
    completedAt = null;
    // Keep history and streak
  }

  /// Get completion count for a specific period
  int getCompletionsInPeriod(DateTime start, DateTime end) {
    return completionHistory
        .where((date) => date.isAfter(start) && date.isBefore(end))
        .length;
  }

  /// Number of calendar days from [from] to [to], both included, on which
  /// the task was completed at least once.
  int completionDaysBetween(DateTime from, DateTime to) {
    final first = startOfDay(from);
    final last = startOfDay(to);
    final days = <DateTime>{};
    for (final date in completionHistory) {
      final day = startOfDay(date);
      if (!day.isBefore(first) && !day.isAfter(last)) days.add(day);
    }
    return days.length;
  }

  /// Get recent history (last 90 days to prevent storage bloat)
  List<DateTime> get recentHistory => _historySince(DateTime.now());

  /// Cleanup old history (keep only the last 90 calendar days before [now])
  void cleanupOldHistory({DateTime? now}) {
    completionHistory = _historySince(now ?? DateTime.now());
  }

  List<DateTime> _historySince(DateTime now) {
    final cutoff = _addDays(startOfDay(now), -historyDays);
    return completionHistory.where((d) => !d.isBefore(cutoff)).toList();
  }

  /// Convert to JSON for storage
  Map<String, dynamic> toJson() => {
        'id': id,
        'quadrantId': quadrantId,
        'name': name,
        'frequency': frequency.name,
        'isCompleted': isCompleted,
        'completedAt': completedAt?.toIso8601String(),
        'completionHistory': completionHistory.map((d) => d.toIso8601String()).toList(),
        'currentStreak': currentStreak,
        'lastCompletedDate': lastCompletedDate?.toIso8601String(),
        'totalCompletions': totalCompletions,
      };

  /// Create from JSON. Tasks stored before totalCompletions existed count
  /// their completion history.
  factory Task.fromJson(Map<String, dynamic> json) => Task(
        id: json['id'],
        quadrantId: json['quadrantId'],
        name: json['name'],
        frequency: TaskFrequency.values.byName(json['frequency']),
        isCompleted: json['isCompleted'] ?? false,
        completedAt: json['completedAt'] != null
            ? DateTime.parse(json['completedAt'])
            : null,
        completionHistory: json['completionHistory'] != null
            ? (json['completionHistory'] as List)
                .map((d) => DateTime.parse(d))
                .toList()
            : [],
        currentStreak: json['currentStreak'] ?? 0,
        lastCompletedDate: json['lastCompletedDate'] != null
            ? DateTime.parse(json['lastCompletedDate'])
            : null,
        totalCompletions: json['totalCompletions'] is int
            ? json['totalCompletions']
            : null,
      );

  /// Create a copy with optional new values
  Task copyWith({
    String? name,
    TaskFrequency? frequency,
    bool? isCompleted,
    DateTime? completedAt,
    List<DateTime>? completionHistory,
    int? currentStreak,
    DateTime? lastCompletedDate,
    int? totalCompletions,
  }) =>
      Task(
        id: id,
        quadrantId: quadrantId,
        name: name ?? this.name,
        frequency: frequency ?? this.frequency,
        isCompleted: isCompleted ?? this.isCompleted,
        completedAt: completedAt ?? this.completedAt,
        completionHistory: completionHistory ?? List.from(this.completionHistory),
        currentStreak: currentStreak ?? this.currentStreak,
        lastCompletedDate: lastCompletedDate ?? this.lastCompletedDate,
        totalCompletions: totalCompletions ?? this.totalCompletions,
      );
}
