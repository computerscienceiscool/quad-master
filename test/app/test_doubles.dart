import 'dart:async';

import 'package:flutter/material.dart';
import 'package:quad_master/models/board.dart';
import 'package:quad_master/models/quadrant.dart';
import 'package:quad_master/models/task.dart';
import 'package:quad_master/models/task_template.dart';
import 'package:quad_master/services/notification_service.dart';
import 'package:quad_master/services/storage_service.dart';

/// StorageService that keeps everything in memory. Extends the real class
/// so methods added to it later are inherited rather than missing.
class MemoryStorageService extends StorageService {
  MemoryStorageService({this.board, List<Task>? tasks})
      : tasks = tasks ?? [];

  Board? board;
  List<Task> tasks;
  List<TaskTemplate> templates = [];
  TimeOfDay reminderTime = const TimeOfDay(hour: 17, minute: 0);
  Map<String, dynamic> notificationSettings = {};

  @override
  Future<void> init() async {}

  @override
  Future<void> saveBoard(Board board) async =>
      this.board = Board.fromJson(board.toJson());

  @override
  Future<Board?> loadBoard() async =>
      board == null ? null : Board.fromJson(board!.toJson());

  @override
  Future<void> deleteBoard() async => board = null;

  @override
  Future<void> saveTasks(List<Task> tasks) async =>
      this.tasks = [for (final t in tasks) Task.fromJson(t.toJson())];

  @override
  Future<List<Task>> loadTasks() async =>
      [for (final t in tasks) Task.fromJson(t.toJson())];

  @override
  Future<void> deleteTasks() async => tasks = [];

  @override
  Future<void> saveTemplates(List<TaskTemplate> templates) async =>
      this.templates = List.of(templates);

  @override
  Future<List<TaskTemplate>> loadTemplates() async => List.of(templates);

  @override
  Future<void> deleteTemplates() async => templates = [];

  @override
  Future<void> saveReminderTime(TimeOfDay time) async => reminderTime = time;

  @override
  Future<TimeOfDay> loadReminderTime() async => reminderTime;

  @override
  Future<void> saveNotificationSettings(Map<String, dynamic> settings) async =>
      notificationSettings = Map.of(settings);

  @override
  Future<Map<String, dynamic>> loadNotificationSettings() async =>
      Map.of(notificationSettings);

  @override
  Future<void> clearAll() async {
    board = null;
    tasks = [];
    templates = [];
    notificationSettings = {};
  }

  @override
  Future<Map<String, dynamic>> exportAllData() async => {};

  @override
  Future<void> importData(Map<String, dynamic> data) async {}
}

/// NotificationService that records calls instead of using the plugin.
/// Extends the real class so methods added to it later are inherited.
class RecordingNotificationService extends NotificationService {
  int initCalls = 0;
  int scheduleCalls = 0;
  int permissionRequests = 0;

  /// While set, init waits for it.
  Completer<void>? initGate;

  @override
  Future<void> init() async {
    initCalls++;
    if (initGate != null) await initGate!.future;
  }

  @override
  void updateSettings(Map<String, dynamic> settings) {}

  @override
  Future<bool> requestPermissions() async {
    permissionRequests++;
    return true;
  }

  @override
  Future<void> scheduleAllReminders(
    int remainingDailyTasks,
    List<Quadrant> quadrants,
    List<Task> allTasks,
  ) async {
    scheduleCalls++;
  }

  @override
  Future<void> showStreakNotification(
    String taskName,
    int streak, {
    bool weekly = false,
  }) async {}

  @override
  Future<void> cancelAll() async {}

  @override
  Future<void> showTestNotification() async {}
}

Board testBoard() => Board(id: 'b1', name: 'Test', quadrants: [
      Quadrant(id: 'q1', name: 'Work', color: Colors.red),
      Quadrant(id: 'q2', name: 'Health', color: Colors.green),
      Quadrant(id: 'q3', name: 'Personal', color: Colors.blue),
      Quadrant(id: 'q4', name: 'Learning', color: Colors.yellow),
    ]);

Task dailyTask(String id, {String quadrantId = 'q1'}) => Task(
      id: id,
      quadrantId: quadrantId,
      name: 'Task $id',
      frequency: TaskFrequency.daily,
    );
