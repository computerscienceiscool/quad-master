import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import 'board.dart';
import 'quadrant.dart';
import 'task.dart';
import 'task_template.dart';
import '../services/storage_service.dart';
import '../services/notification_service.dart';

/// The separately stored parts of the app state
enum _StoredPart { board, tasks, templates, reminderTime, notificationSettings }

class AppState extends ChangeNotifier {
  final StorageService _storage;
  final NotificationService _notifications;
  final DateTime Function() _now;
  final _uuid = const Uuid();

  /// How long a completion can be undone
  static const Duration undoWindow = Duration(seconds: 4);

  static const List<int> _streakMilestones = [7, 14, 30, 50, 100];

  static const TimeOfDay _defaultReminderTime = TimeOfDay(hour: 17, minute: 0);

  /// Reminder settings used when none are stored. These match the defaults
  /// in StorageService.loadNotificationSettings.
  static const Map<String, dynamic> defaultNotificationSettings = {
    'enableMorning': true,
    'enableMidDay': true,
    'enableEvening': true,
    'morningHour': 8,
    'morningMinute': 0,
    'midDayHour': 14,
    'midDayMinute': 0,
    'eveningHour': 17,
    'eveningMinute': 0,
  };

  bool _disposed = false;
  bool _isInitialized = false;
  Board? _board;
  List<Task> _tasks = [];
  List<TaskTemplate> _templates = [];
  TimeOfDay _reminderTime = _defaultReminderTime;
  Map<String, dynamic> _notificationSettings =
      Map.of(defaultNotificationSettings);

  String? _loadError;
  String? _lastSaveError;

  // Saves requested per stored part, and the latest of those known to be
  // written. Memory stays the source of truth: a part with unwritten
  // changes is written again by every later save until it succeeds.
  final Map<_StoredPart, int> _requestedSaves = {};
  final Map<_StoredPart, int> _completedSaves = {};

  // Recently completed task for undo
  Task? _lastCompletedTask;

  // Cancellable timer for undo timeout
  Timer? _undoTimer;

  // Fires at the next local midnight to start the new day
  Timer? _midnightTimer;

  // Reminder scheduling runs one request at a time (see _scheduleReminders)
  Future<void> _reminderQueue = Future.value();
  int _reminderRequest = 0;

  // Whether adding a task has asked for notification permission since the
  // app started (see _askForNotificationPermission)
  bool _askedOnTaskAdded = false;

  /// Settings keys that switch the reminders on and off
  static const List<String> _reminderSwitches = [
    'enableMorning',
    'enableMidDay',
    'enableEvening',
  ];

  /// [now] supplies the current time (default: the system clock).
  AppState(
    this._storage,
    this._notifications, {
    DateTime Function() now = DateTime.now,
  }) : _now = now {
    _init();
  }

  @override
  void dispose() {
    _disposed = true;
    _undoTimer?.cancel();
    _undoTimer = null;
    _midnightTimer?.cancel();
    _midnightTimer = null;
    super.dispose();
  }

  /// Notify listeners unless this state has been disposed. Saves and other
  /// async work can finish after dispose.
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // Getters
  bool get isInitialized => _isInitialized;
  bool get hasBoard => _board != null;
  Board? get board => _board;
  List<Task> get tasks => _tasks;
  List<TaskTemplate> get templates => _templates;
  TimeOfDay get reminderTime => _reminderTime;
  Task? get lastCompletedTask => _lastCompletedTask;

  /// Reminder settings (keys as in [defaultNotificationSettings]). Change
  /// them with updateNotificationSettings.
  Map<String, dynamic> get notificationSettings =>
      Map.unmodifiable(_notificationSettings);

  /// Why stored data could not be loaded, or null. When set, the app has
  /// started empty, and nothing is saved and reminders are left as they
  /// were, so the stored data is not overwritten. deleteAllData clears it.
  String? get loadError => _loadError;

  /// Why the last save failed, or null. The change is kept in memory and
  /// saved again with the next change; this is cleared once a save
  /// succeeds.
  String? get lastSaveError => _lastSaveError;

  /// Initialize state from storage
  Future<void> _init() async {
    try {
      final board = await _storage.loadBoard();
      final tasks = await _storage.loadTasks();
      final templates = await _storage.loadTemplates();
      final reminderTime = await _storage.loadReminderTime();
      final notificationSettings = await _storage.loadNotificationSettings();

      _board = board;
      _tasks = tasks;
      _templates = templates;
      _reminderTime = reminderTime;
      _notificationSettings = {
        ...defaultNotificationSettings,
        ...notificationSettings,
      };
    } catch (e, stack) {
      // Start empty rather than stay on the loading screen
      _loadError = '$e';
      debugPrint('AppState: could not load stored data: $e\n$stack');
    }

    _notifications.updateSettings(Map.of(_notificationSettings));

    // Reset tasks if needed
    final changed = _resetTasksIfNeeded();

    _isInitialized = true;
    _notify();

    _armMidnightTimer();

    // Schedule notification
    _scheduleReminders();

    if (changed) {
      await _save({_StoredPart.tasks});
      _notify();
    }
  }

  /// Save [parts], and any parts whose earlier save failed. Failures are
  /// recorded in lastSaveError instead of thrown, because screens call the
  /// mutators without awaiting them. Callers notify listeners afterwards.
  Future<void> _save(Set<_StoredPart> parts) async {
    if (_loadError != null) {
      _lastSaveError = 'Changes are not saved because stored data could '
          'not be loaded: $_loadError';
      return;
    }

    for (final part in parts) {
      _requestedSaves[part] = (_requestedSaves[part] ?? 0) + 1;
    }

    Object? error;
    for (final part in _StoredPart.values) {
      if (!_isUnsaved(part)) continue;
      final request = _requestedSaves[part]!;
      try {
        await _write(part);
        if (request > (_completedSaves[part] ?? 0)) {
          _completedSaves[part] = request;
        }
      } catch (e, stack) {
        error ??= e;
        debugPrint('AppState: could not save ${part.name}: $e\n$stack');
      }
    }

    if (!_StoredPart.values.any(_isUnsaved)) {
      _lastSaveError = null;
    } else if (error != null) {
      _lastSaveError = '$error';
    }
  }

  bool _isUnsaved(_StoredPart part) =>
      (_requestedSaves[part] ?? 0) > (_completedSaves[part] ?? 0);

  Future<void> _write(_StoredPart part) {
    switch (part) {
      case _StoredPart.board:
        final board = _board;
        return board == null
            ? _storage.deleteBoard()
            : _storage.saveBoard(board);
      case _StoredPart.tasks:
        return _storage.saveTasks(_tasks);
      case _StoredPart.templates:
        return _storage.saveTemplates(_templates);
      case _StoredPart.reminderTime:
        return _storage.saveReminderTime(_reminderTime);
      case _StoredPart.notificationSettings:
        return _storage.saveNotificationSettings(_notificationSettings);
    }
  }

  /// Bring the state up to date with the current day: clear the undo
  /// window, reset tasks whose day or week has ended, zero broken streaks,
  /// save if anything changed, notify listeners and reschedule reminders.
  /// Runs at every local midnight; also call it when the app resumes.
  Future<void> refreshForToday() async {
    if (_disposed || !_isInitialized) return;
    _armMidnightTimer();
    _clearUndo();

    if (_resetTasksIfNeeded()) await _save({_StoredPart.tasks});
    _notify();

    _scheduleReminders();
  }

  /// Arm a timer for the next local midnight that runs refreshForToday
  void _armMidnightTimer() {
    _midnightTimer?.cancel();
    if (_disposed) return;

    // Calendar arithmetic: a day can last 23 or 25 hours
    final now = _now();
    final midnight = DateTime(now.year, now.month, now.day + 1);
    _midnightTimer = Timer(midnight.difference(now), () {
      _midnightTimer = null;
      refreshForToday();
    });
  }

  /// Reset tasks whose day or week has ended, and zero streaks that are
  /// broken. Returns whether any task changed.
  bool _resetTasksIfNeeded() {
    final now = _now();
    bool changed = false;

    for (final task in _tasks) {
      if (task.shouldReset(now)) {
        task.reset();
        changed = true;
      }
      if (task.clearBrokenStreak(now)) changed = true;
    }

    return changed;
  }

  // ============ Board Management ============

  /// Create a new board
  Future<void> createBoard(String name, List<Quadrant> quadrants) async {
    _board = Board(
      id: _uuid.v4(),
      name: name,
      quadrants: quadrants,
    );
    
    // Create default templates for each quadrant
    _createDefaultTemplates();

    await _save({_StoredPart.board, _StoredPart.templates});
    _notify();
    _scheduleReminders();
  }

  /// Create default templates for new board
  void _createDefaultTemplates() {
    if (_board == null) return;
    
    final defaultTemplates = <TaskTemplate>[];
    
    for (final quadrant in _board!.quadrants) {
      // Add a few generic templates per quadrant
      defaultTemplates.addAll([
        TaskTemplate(
          id: _uuid.v4(),
          name: 'Quick task',
          quadrantId: quadrant.id,
          frequency: TaskFrequency.daily,
        ),
        TaskTemplate(
          id: _uuid.v4(),
          name: 'Weekly review',
          quadrantId: quadrant.id,
          frequency: TaskFrequency.weekly,
        ),
      ]);
    }
    
    _templates = defaultTemplates;
  }

  /// Update quadrant
  Future<void> updateQuadrant(String quadrantId,
      {String? name, Color? color}) async {
    if (_board == null) return;

    final index = _board!.quadrants.indexWhere((q) => q.id == quadrantId);
    if (index == -1) return;

    _board!.quadrants[index] = _board!.quadrants[index].copyWith(
      name: name,
      color: color,
    );

    await _save({_StoredPart.board});
    _notify();
  }

  // ============ Task Management ============

  /// Get tasks for a specific quadrant
  List<Task> getTasksForQuadrant(String quadrantId, TaskFrequency frequency) {
    return _tasks
        .where((t) =>
            t.quadrantId == quadrantId &&
            t.frequency == frequency &&
            !t.isCompleted)
        .toList();
  }

  /// Get all uncompleted daily tasks
  List<Task> get uncompletedDailyTasks {
    return _tasks
        .where((t) => t.frequency == TaskFrequency.daily && !t.isCompleted)
        .toList();
  }

  /// Get all weekly tasks (completed or not, for the week view)
  List<Task> get weeklyTasks {
    return _tasks
        .where((t) => t.frequency == TaskFrequency.weekly && !t.isCompleted)
        .toList();
  }

  /// Get all tasks for a quadrant (both daily and weekly, uncompleted)
  List<Task> getAllTasksForQuadrant(String quadrantId) {
    return _tasks
        .where((t) => t.quadrantId == quadrantId && !t.isCompleted)
        .toList();
  }

  /// Get completed tasks for a specific quadrant
  List<Task> getCompletedTasksForQuadrant(
      String quadrantId, TaskFrequency frequency) {
    return _tasks
        .where((t) =>
            t.quadrantId == quadrantId &&
            t.frequency == frequency &&
            t.isCompleted)
        .toList();
  }

  /// Get all daily tasks completed today
  List<Task> get completedDailyTasks {
    return _tasks
        .where((t) => t.frequency == TaskFrequency.daily && t.isCompleted)
        .toList();
  }

  /// Get all weekly tasks completed this week
  List<Task> get completedWeeklyTasks {
    return _tasks
        .where((t) => t.frequency == TaskFrequency.weekly && t.isCompleted)
        .toList();
  }

  /// Add a new task
  Future<void> addTask(
      String quadrantId, String name, TaskFrequency frequency) async {
    // Validate quadrantId exists
    if (_board?.getQuadrant(quadrantId) == null) return;

    final task = Task(
      id: _uuid.v4(),
      quadrantId: quadrantId,
      name: name,
      frequency: frequency,
    );

    _tasks.add(task);
    await _save({_StoredPart.tasks});
    _notify();
    _scheduleReminders();
    _askOnTaskAdded();
  }

  /// Add task from template
  Future<void> addTaskFromTemplate(String templateId) async {
    final index = _templates.indexWhere((t) => t.id == templateId);
    if (index == -1) return;

    final template = _templates[index];

    // Validate template's quadrantId still exists
    if (_board?.getQuadrant(template.quadrantId) == null) return;

    final task = template.toTask(_uuid.v4());

    _tasks.add(task);
    await _save({_StoredPart.tasks});
    _notify();
    _scheduleReminders();
    _askOnTaskAdded();
  }

  /// Complete a task. A task that is already completed is left alone, so
  /// repeated taps and retries count once.
  Future<void> completeTask(String taskId) async {
    final index = _tasks.indexWhere((t) => t.id == taskId);
    if (index == -1) return;
    final task = _tasks[index];
    if (task.isCompleted) return;

    // Haptic feedback for completion
    HapticFeedback.mediumImpact();

    // Keep the state from before the completion for undo. The undo window
    // starts now, before the save, so a completion made while this one is
    // still saving replaces it cleanly.
    _startUndoWindow(task.copyWith());

    task.complete(now: _now());
    
    // Check for streak milestone and celebrate
    final streak = task.currentStreak;
    if (_streakMilestones.contains(streak)) {
      HapticFeedback.heavyImpact();
      _showStreakNotification(task.name, streak,
          weekly: task.frequency == TaskFrequency.weekly);
    }

    await _save({_StoredPart.tasks});
    _notify();

    // Update notifications
    _scheduleReminders();
  }

  /// Offer undo for [snapshot] for [undoWindow], replacing any earlier undo
  void _startUndoWindow(Task snapshot) {
    _undoTimer?.cancel();
    _lastCompletedTask = snapshot;

    late final Timer timer;
    timer = Timer(undoWindow, () {
      // Only clear the undo this timer was started for
      if (!identical(_undoTimer, timer)) return;
      _undoTimer = null;
      if (identical(_lastCompletedTask, snapshot)) {
        _lastCompletedTask = null;
        _notify();
      }
    });
    _undoTimer = timer;
  }

  void _clearUndo() {
    _undoTimer?.cancel();
    _undoTimer = null;
    _lastCompletedTask = null;
  }

  void _showStreakNotification(String taskName, int streak,
      {required bool weekly}) {
    _notifications
        .showStreakNotification(taskName, streak, weekly: weekly)
        .catchError((Object e) =>
            debugPrint('AppState: streak notification failed: $e'));
  }

  /// Undo last completion. Puts back the completion state from before it
  /// was completed, rather than recalculating it from history that saves
  /// trim to 90 days. The task keeps its current name.
  Future<void> undoComplete() async {
    final snapshot = _lastCompletedTask;
    if (snapshot == null) return;

    // Cancel undo timer
    _clearUndo();

    final index = _tasks.indexWhere((t) => t.id == snapshot.id);
    if (index == -1) {
      _notify();
      return;
    }

    // Light haptic for undo
    HapticFeedback.lightImpact();

    _tasks[index].restoreCompletionFrom(snapshot);

    await _save({_StoredPart.tasks});
    _notify();
    
    // Update notifications
    _scheduleReminders();
  }

  /// Clear the undo state (call when navigating away)
  void clearUndoState() {
    _clearUndo();
    _notify();
  }

  /// Reopen a task completed in the current day (daily) or week (weekly).
  /// Its completion is removed from the history, the streak is worked out
  /// again and totalCompletions goes down. Other tasks are left alone.
  Future<void> uncompleteTask(String taskId) async {
    final index = _tasks.indexWhere((t) => t.id == taskId);
    if (index == -1) return;
    final task = _tasks[index];
    final now = _now();
    if (!task.isCompleted || task.shouldReset(now)) return;

    // Light haptic for undo
    HapticFeedback.lightImpact();

    if (_lastCompletedTask?.id == taskId) _clearUndo();
    task.uncomplete(now: now);

    await _save({_StoredPart.tasks});
    _notify();

    // Update notifications
    _scheduleReminders();
  }

  /// Update a task
  Future<void> updateTask(String taskId, {String? name}) async {
    final index = _tasks.indexWhere((t) => t.id == taskId);
    if (index == -1) return;

    _tasks[index] = _tasks[index].copyWith(name: name);

    await _save({_StoredPart.tasks});
    _notify();
  }

  /// Delete a task
  Future<void> deleteTask(String taskId) async {
    // Light haptic for delete
    HapticFeedback.lightImpact();

    if (_lastCompletedTask?.id == taskId) _clearUndo();
    _tasks.removeWhere((t) => t.id == taskId);
    await _save({_StoredPart.tasks});
    _notify();
    _scheduleReminders();
  }

  /// Get task statistics
  Map<String, dynamic>? getTaskStats(String taskId) {
    final index = _tasks.indexWhere((t) => t.id == taskId);
    if (index == -1) return null;

    final task = _tasks[index];

    // Get completions in last 30 days
    final now = _now();
    final thirtyDaysAgo = DateTime(now.year, now.month, now.day - 30,
        now.hour, now.minute, now.second);
    final recentCompletions = task.getCompletionsInPeriod(
      thirtyDaysAgo,
      now,
    );

    return {
      'currentStreak': task.currentStreak,
      'totalCompletions': task.totalCompletions,
      'recentCompletions': recentCompletions,
      'lastCompleted': task.lastCompletedDate,
    };
  }

  // ============ Template Management ============

  /// Get templates for a specific quadrant
  List<TaskTemplate> getTemplatesForQuadrant(String quadrantId, TaskFrequency frequency) {
    return _templates
        .where((t) => t.quadrantId == quadrantId && t.frequency == frequency)
        .toList();
  }

  /// Add a new template
  Future<void> addTemplate(
      String quadrantId, String name, TaskFrequency frequency) async {
    final template = TaskTemplate(
      id: _uuid.v4(),
      name: name,
      quadrantId: quadrantId,
      frequency: frequency,
    );

    _templates.add(template);
    await _save({_StoredPart.templates});
    _notify();
  }

  /// Save current task as template
  Future<void> saveTaskAsTemplate(String taskId) async {
    final index = _tasks.indexWhere((t) => t.id == taskId);
    if (index == -1) return;

    final task = _tasks[index];

    final template = TaskTemplate(
      id: _uuid.v4(),
      name: task.name,
      quadrantId: task.quadrantId,
      frequency: task.frequency,
    );

    _templates.add(template);
    await _save({_StoredPart.templates});
    _notify();
  }

  /// Update a template
  Future<void> updateTemplate(String templateId, {String? name}) async {
    final index = _templates.indexWhere((t) => t.id == templateId);
    if (index == -1) return;

    _templates[index] = _templates[index].copyWith(name: name);

    await _save({_StoredPart.templates});
    _notify();
  }

  /// Delete a template
  Future<void> deleteTemplate(String templateId) async {
    _templates.removeWhere((t) => t.id == templateId);
    await _save({_StoredPart.templates});
    _notify();
  }

  // ============ Reminders ============

  /// Update reminder time
  Future<void> setReminderTime(TimeOfDay time) async {
    _reminderTime = time;
    await _save({_StoredPart.reminderTime});
    _scheduleReminders();
    _notify();
  }

  /// Change reminder settings. [settings] holds the keys to change, as in
  /// [defaultNotificationSettings]; other keys keep their values. The
  /// result is passed to the notification service, saved, and reminders
  /// are rescheduled. Switching a reminder on asks for notification
  /// permission.
  Future<void> updateNotificationSettings(
      Map<String, dynamic> settings) async {
    final switchedOn = _reminderSwitches.any(
        (key) => settings[key] == true && _notificationSettings[key] != true);
    _notificationSettings = {..._notificationSettings, ...settings};
    _notifications.updateSettings(Map.of(_notificationSettings));

    await _save({_StoredPart.notificationSettings});
    _notify();
    _scheduleReminders();
    if (switchedOn) _askForNotificationPermission();
  }

  /// Ask the platform for permission to show notifications. Returns false
  /// if the request fails.
  Future<bool> requestNotificationPermission() async {
    try {
      return await _notifications.requestPermissions();
    } catch (e) {
      debugPrint('AppState: notification permission request failed: $e');
      return false;
    }
  }

  /// Ask for notification permission the first time a task is added after
  /// the app starts, when reminders become useful
  void _askOnTaskAdded() {
    if (_askedOnTaskAdded) return;
    _askedOnTaskAdded = true;
    _askForNotificationPermission();
  }

  /// Ask for notification permission without waiting for the answer, and
  /// reschedule reminders once it is granted. iOS prompts only until the
  /// user answers, and Android 13 and later until the user has refused
  /// twice; after that the platform answers without a prompt. Android 12
  /// and earlier need no permission.
  void _askForNotificationPermission() {
    unawaited(() async {
      if (await requestNotificationPermission() && !_disposed) {
        _scheduleReminders();
      }
    }());
  }

  /// Reschedule all reminders from the current tasks. Requests run one at
  /// a time. A request still waiting when a newer one arrives is skipped,
  /// so the last request wins, and the counts are read when it runs.
  Future<void> _scheduleReminders() => _queueReminderWork(() async {
        // Without the stored data, leave the scheduled reminders alone
        if (_loadError != null) return;
        await _notifications.scheduleAllReminders(
          uncompletedDailyTasks.length,
          List.of(_board?.quadrants ?? const <Quadrant>[]),
          List.of(_tasks),
        );
      });

  /// Run [work] after earlier reminder work, unless newer work is queued
  /// by then. Errors are logged so later work still runs.
  Future<void> _queueReminderWork(Future<void> Function() work) {
    final request = ++_reminderRequest;
    return _reminderQueue = _reminderQueue.then((_) async {
      if (request != _reminderRequest || _disposed) return;
      try {
        await work();
      } catch (e) {
        debugPrint('AppState: reminder scheduling failed: $e');
      }
    });
  }

  // ============ Data ============

  /// Delete everything: clear all storage, cancel all notifications and
  /// start again with no board. A failure to clear storage is reported in
  /// lastSaveError.
  Future<void> deleteAllData() async {
    _clearUndo();
    _board = null;
    _tasks = [];
    _templates = [];
    _reminderTime = _defaultReminderTime;
    _notificationSettings = Map.of(defaultNotificationSettings);
    _loadError = null;
    _notifications.updateSettings(Map.of(_notificationSettings));

    try {
      await _storage.clearAll();
      _completedSaves.addAll(_requestedSaves);
      _lastSaveError = null;
    } catch (e, stack) {
      // Write the empty state with the next save
      for (final part in _StoredPart.values) {
        _requestedSaves[part] = (_requestedSaves[part] ?? 0) + 1;
      }
      _lastSaveError = '$e';
      debugPrint('AppState: could not clear stored data: $e\n$stack');
    }
    _notify();

    await _queueReminderWork(_notifications.cancelAll);
  }

  // ============ Weekly Summary ============

  /// Get completion stats for a quadrant for the week so far (weeks start
  /// on Sunday).
  ///
  /// 'dailyCompleted' and 'dailyTotal' count task-days: the days this week,
  /// today included, on which each daily task was completed, out of the
  /// number of daily tasks times the days so far. 'weeklyCompleted' counts
  /// weekly tasks done this week, out of 'weeklyTotal'. 'averageStreak' and
  /// 'bestStreak' are for daily tasks, in days, the same as
  /// 'averageDailyStreak' and 'bestDailyStreak'. 'averageWeeklyStreak' and
  /// 'bestWeeklyStreak' are for weekly tasks, in weeks.
  Map<String, dynamic> getQuadrantStats(String quadrantId) {
    final quadrantTasks =
        _tasks.where((t) => t.quadrantId == quadrantId).toList();

    final dailyTasks =
        quadrantTasks.where((t) => t.frequency == TaskFrequency.daily).toList();
    final weeklyTasks = quadrantTasks
        .where((t) => t.frequency == TaskFrequency.weekly)
        .toList();

    // Days of this week so far, today included (Sunday is day 1)
    final now = _now();
    final weekStart = Task.startOfWeek(now);
    final daysSoFar = Task.startOfDay(now).weekday % 7 + 1;

    final dailyCompleted = dailyTasks.fold<int>(
        0, (sum, t) => sum + t.completionDaysBetween(weekStart, now));
    final weeklyCompleted = weeklyTasks.where((t) => t.isCompleted).length;
    
    final dailyStreaks = dailyTasks.map((t) => t.currentStreak).toList();
    final weeklyStreaks = weeklyTasks.map((t) => t.currentStreak).toList();

    return {
      'dailyTotal': dailyTasks.length * daysSoFar,
      'dailyCompleted': dailyCompleted,
      'weeklyTotal': weeklyTasks.length,
      'weeklyCompleted': weeklyCompleted,
      'averageStreak': _averageStreak(dailyStreaks),
      'bestStreak': _bestStreak(dailyStreaks),
      'averageDailyStreak': _averageStreak(dailyStreaks),
      'bestDailyStreak': _bestStreak(dailyStreaks),
      'averageWeeklyStreak': _averageStreak(weeklyStreaks),
      'bestWeeklyStreak': _bestStreak(weeklyStreaks),
    };
  }

  static int _averageStreak(List<int> streaks) => streaks.isEmpty
      ? 0
      : (streaks.reduce((a, b) => a + b) / streaks.length).round();

  static int _bestStreak(List<int> streaks) =>
      streaks.isEmpty ? 0 : streaks.reduce(math.max);

  // ============ Sharing ============

  /// One task in share text: a checked box when it is done this day or
  /// week, then its name and streak
  String _shareLine(Task t) {
    final box = t.isCompleted ? '☑' : '☐';
    final streak = t.currentStreak > 0 ? ' 🔥${t.currentStreak}' : '';
    return '$box ${t.name}$streak';
  }

  /// Generate shareable text for a quadrant's tasks. A list without tasks
  /// says so, as Share.share does not take empty text. Returns an empty
  /// string only when the quadrant does not exist.
  String getShareableText(String quadrantId, TaskFrequency frequency) {
    final quadrant = _board?.getQuadrant(quadrantId);
    if (quadrant == null) return '';

    final tasks = _tasks
        .where((t) => t.quadrantId == quadrantId && t.frequency == frequency)
        .toList();

    final frequencyName =
        frequency == TaskFrequency.daily ? 'Daily' : 'Weekly';
    final taskList =
        tasks.isEmpty ? 'No tasks yet' : tasks.map(_shareLine).join('\n');

    return '${quadrant.name} - $frequencyName Tasks\n\n$taskList\n\n- Quad Master';
  }

  /// Generate shareable text for entire board
  String getShareableBoardText() {
    if (_board == null) return '';

    final buffer = StringBuffer();
    buffer.writeln('${_board!.name}');
    buffer.writeln('=' * 30);

    for (final quadrant in _board!.quadrants) {
      buffer.writeln('\n${quadrant.name}');
      buffer.writeln('-' * 20);

      final dailyTasks = _tasks
          .where((t) =>
              t.quadrantId == quadrant.id &&
              t.frequency == TaskFrequency.daily)
          .map((t) => '  ${_shareLine(t)}')
          .join('\n');

      final weeklyTasks = _tasks
          .where((t) =>
              t.quadrantId == quadrant.id &&
              t.frequency == TaskFrequency.weekly)
          .map((t) => '  ${_shareLine(t)}')
          .join('\n');

      // Sections without tasks are left out
      if (dailyTasks.isNotEmpty) {
        buffer.writeln('Daily:');
        buffer.writeln(dailyTasks);
      }

      if (weeklyTasks.isNotEmpty) {
        buffer.writeln('Weekly:');
        buffer.writeln(weeklyTasks);
      }
    }

    buffer.writeln('\n- Quad Master');
    return buffer.toString();
  }
}
