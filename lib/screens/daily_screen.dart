import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_state.dart';
import '../models/task.dart';
import '../widgets/scroll_when_short.dart';
import '../widgets/task_item.dart';
import '../widgets/undo_toast.dart';

class DailyScreen extends StatelessWidget {
  const DailyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final tasks = appState.uncompletedDailyTasks;
    final board = appState.board;

    final hasDailyTasks =
        appState.tasks.any((t) => t.frequency == TaskFrequency.daily);

    return Scaffold(
      body: Column(
        children: [
          // Header
          Container(
            color: Colors.black,
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top + 8,
              bottom: 16,
              left: 16,
              right: 16,
            ),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                  onPressed: () {
                    appState.clearUndoState();
                    Navigator.pop(context);
                  },
                ),
                const Expanded(
                  child: Text(
                    'Daily Tasks',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(width: 48), // Balance the back button
              ],
            ),
          ),

          // Task list
          Expanded(
            child: tasks.isEmpty
                ? ScrollWhenShort(
                    child: hasDailyTasks
                        ? _buildAllDone()
                        : _buildNoTasks(context, appState),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: tasks.length,
                    itemBuilder: (context, index) {
                      final task = tasks[index];
                      final quadrant = board?.getQuadrant(task.quadrantId);

                      return TaskItem(
                        task: task,
                        quadrantColor: quadrant?.color ?? Colors.grey,
                        showQuadrantLabel: true,
                        quadrantName: quadrant?.name,
                        onComplete: () => appState.completeTask(task.id),
                        onEdit: () => _editTask(context, appState, task),
                        onDelete: () => appState.deleteTask(task.id),
                      );
                    },
                  ),
          ),

          // Undo toast, below the list so it never covers the last rows
          if (appState.lastCompletedTask != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: UndoToast(
                taskName: appState.lastCompletedTask!.name,
                onUndo: () => appState.undoComplete(),
              ),
            ),

          // Bottom padding
          SizedBox(height: MediaQuery.of(context).padding.bottom),
        ],
      ),
    );
  }

  /// Shown when every daily task is done for today.
  Widget _buildAllDone() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.check_circle_outline,
            size: 64,
            color: Colors.green[300],
          ),
          const SizedBox(height: 16),
          const Text(
            'All done for today!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Great job completing your daily tasks.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  /// Shown when no daily task exists yet: says so and points to where
  /// tasks are added.
  Widget _buildNoTasks(BuildContext context, AppState appState) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.check_circle_outline,
            size: 64,
            color: Colors.grey[400],
          ),
          const SizedBox(height: 16),
          const Text(
            'No daily tasks yet',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Add one with the + button on Home, or open a quadrant and '
            'tap "add new".',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () {
              appState.clearUndoState();
              Navigator.of(context).popUntil((route) => route.isFirst);
            },
            child: const Text('Back to Home'),
          ),
        ],
      ),
    );
  }

  void _editTask(BuildContext context, AppState appState, Task task) {
    final controller = TextEditingController(text: task.name);

    showDialog(
      context: context,
      builder: (context) {
        void save() {
          if (controller.text.trim().isNotEmpty) {
            appState.updateTask(task.id, name: controller.text.trim());
          }
          Navigator.pop(context);
        }

        return AlertDialog(
          title: const Text('Edit Task'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Task name',
            ),
            // Enter saves, like the Save button.
            onSubmitted: (_) => save(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: save,
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }
}
