import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../models/task.dart';

/// Home screen widget data. Home screen widgets exist on Android and iOS
/// only (see [isSupported]); elsewhere every method does nothing.
class HomeWidgetService {
  static const String widgetName = 'QuadMasterWidget';

  /// Whether home screen widgets work on this platform: Android and iOS,
  /// not web
  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Update home screen widget with current task data. Never throws.
  Future<void> updateWidget({
    required List<Task> allTasks,
    required int completedCount,
    required int totalCount,
  }) async {
    if (!isSupported) return;
    try {
      // Get uncompleted daily tasks
      final dailyTasks = allTasks
          .where((t) => t.frequency == TaskFrequency.daily && !t.isCompleted)
          .take(5)
          .toList();

      // Prepare task list for widget
      final taskList = dailyTasks.map((task) => {
        'name': task.name,
        'streak': task.currentStreak,
      }).toList();

      // Save data to widget
      await HomeWidget.saveWidgetData<int>('completed_count', completedCount);
      await HomeWidget.saveWidgetData<int>('total_count', totalCount);
      await HomeWidget.saveWidgetData<String>('task_list', jsonEncode(taskList));
      await HomeWidget.saveWidgetData<int>('remaining_count', totalCount - completedCount);

      // Calculate completion percentage
      final percentage = totalCount > 0 ? (completedCount / totalCount * 100).round() : 0;
      await HomeWidget.saveWidgetData<int>('completion_percentage', percentage);

      // Update the widget
      await HomeWidget.updateWidget(
        name: widgetName,
        iOSName: widgetName,
        androidName: widgetName,
      );
    } catch (e) {
      // Widget updates are non-critical
      debugPrint('HomeWidgetService: could not update widget: $e');
    }
  }

  /// Initialize widget (call on app start). Never throws.
  Future<void> initialize() async {
    if (!isSupported) return;

    try {
      await HomeWidget.setAppGroupId('group.com.quadmaster.app');
    } catch (e) {
      // Widget initialization is non-critical
      debugPrint('HomeWidgetService: could not set app group: $e');
    }

    try {
      // Handle widget taps (opens app)
      HomeWidget.widgetClicked.listen(
        (uri) {
          if (uri != null) {
            _handleWidgetClick(uri);
          }
        },
        onError: (Object e) =>
            debugPrint('HomeWidgetService: widget click failed: $e'),
      );
    } catch (e) {
      debugPrint('HomeWidgetService: could not listen for clicks: $e');
    }
  }

  void _handleWidgetClick(Uri uri) {
    // Handle different widget actions based on uri.path
    // e.g., '/daily', '/weekly', '/add_task'
  }

  /// Request widget update permission (iOS 14+). Never throws.
  Future<void> requestPermission() async {
    if (!isSupported) return;
    try {
      // Note: Actual permission handling depends on platform
      await HomeWidget.updateWidget(
        name: widgetName,
        iOSName: widgetName,
      );
    } catch (e) {
      // Permission request is non-critical
      debugPrint('HomeWidgetService: could not request permission: $e');
    }
  }
}
