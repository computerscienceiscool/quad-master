import 'package:flutter/foundation.dart';
import 'package:quick_actions/quick_actions.dart';

/// App icon shortcuts. They exist on Android and iOS only (see
/// [isSupported]); elsewhere every method does nothing.
class QuickActionsService {
  final QuickActions _quickActions = const QuickActions();

  /// Whether quick actions work on this platform: Android and iOS, not web
  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Initialize quick actions (call on app start). Never throws.
  Future<void> initialize(Function(String) onActionTap) async {
    if (!isSupported) return;

    // Handle quick action taps, including the one that launched the app
    try {
      await _quickActions.initialize((String shortcutType) {
        onActionTap(shortcutType);
      });
    } catch (e) {
      debugPrint('QuickActionsService: could not initialise: $e');
    }

    // Set up the quick actions
    try {
      await _quickActions.setShortcutItems([
        const ShortcutItem(
          type: 'action_add_task',
          localizedTitle: 'Add Task',
          icon: 'ic_add',
        ),
        const ShortcutItem(
          type: 'action_view_daily',
          localizedTitle: 'Daily Tasks',
          icon: 'ic_daily',
        ),
        const ShortcutItem(
          type: 'action_view_weekly',
          localizedTitle: 'Weekly Tasks',
          icon: 'ic_weekly',
        ),
        const ShortcutItem(
          type: 'action_view_summary',
          localizedTitle: 'Weekly Summary',
          icon: 'ic_chart',
        ),
      ]);
    } catch (e) {
      debugPrint('QuickActionsService: could not set shortcuts: $e');
    }
  }

  /// Clear all quick actions. Never throws.
  Future<void> clearShortcutItems() async {
    if (!isSupported) return;
    try {
      await _quickActions.clearShortcutItems();
    } catch (e) {
      debugPrint('QuickActionsService: could not clear shortcuts: $e');
    }
  }
}
