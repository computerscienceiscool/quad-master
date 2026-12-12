import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../models/task.dart';
import 'focusable_tap_target.dart';

enum _TaskOption { edit, saveAsTemplate, delete }

/// Opens the task options from the keyboard.
class _ShowTaskOptionsIntent extends Intent {
  const _ShowTaskOptionsIntent();
}

class TaskItem extends StatelessWidget {
  final Task task;
  final Color quadrantColor;
  final bool showQuadrantLabel;
  final String? quadrantName;
  final VoidCallback onComplete;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onSaveAsTemplate;

  const TaskItem({
    super.key,
    required this.task,
    required this.quadrantColor,
    this.showQuadrantLabel = false,
    this.quadrantName,
    required this.onComplete,
    required this.onEdit,
    required this.onDelete,
    this.onSaveAsTemplate,
  });

  @override
  Widget build(BuildContext context) {
    return Slidable(
      key: ValueKey(task.id),
      startActionPane: ActionPane(
        motion: const ScrollMotion(),
        children: [
          SlidableAction(
            onPressed: (_) => onComplete(),
            backgroundColor: Colors.green,
            foregroundColor: Colors.white,
            icon: Icons.check,
            label: 'Complete',
            borderRadius: BorderRadius.circular(8),
          ),
        ],
      ),
      endActionPane: ActionPane(
        motion: const ScrollMotion(),
        children: [
          if (onSaveAsTemplate != null)
            SlidableAction(
              onPressed: (_) => onSaveAsTemplate!(),
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
              icon: Icons.library_add,
              label: 'Template',
              borderRadius: BorderRadius.circular(8),
            ),
          SlidableAction(
            onPressed: (_) => _confirmDelete(context),
            backgroundColor: Colors.red,
            foregroundColor: Colors.white,
            icon: Icons.delete,
            label: 'Delete',
            borderRadius: BorderRadius.circular(8),
          ),
        ],
      ),
      // Options open on long-press (touch) or right-click at the pointer
      // (mouse). The whole row responds, not only its text.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onLongPress: () => _showOptions(context),
        onSecondaryTapUp: (details) =>
            _showOptionsMenu(context, details.globalPosition),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: [
              // Checkbox: a Tab stop that completes on Enter or Space and
              // opens the options with the menu key or Shift+F10.
              FocusableTapTarget(
                onTap: onComplete,
                semanticLabel: 'Complete ${task.name}',
                focusDecoration: BoxDecoration(
                  border: Border.all(color: quadrantColor, width: 2),
                  borderRadius: BorderRadius.circular(10),
                ),
                shortcuts: const {
                  SingleActivator(LogicalKeyboardKey.contextMenu):
                      _ShowTaskOptionsIntent(),
                  SingleActivator(LogicalKeyboardKey.f10, shift: true):
                      _ShowTaskOptionsIntent(),
                },
                actions: {
                  _ShowTaskOptionsIntent:
                      CallbackAction<_ShowTaskOptionsIntent>(
                    onInvoke: (_) {
                      _showOptionsMenu(context, _keyboardMenuAnchor(context));
                      return null;
                    },
                  ),
                },
                child: Container(
                  width: 44, // Increased from 32 for better touch target
                  height: 44,
                  alignment: Alignment.center,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: quadrantColor,
                        width: 2,
                      ),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
              ),

              // Task content
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            task.name,
                            style: const TextStyle(
                              fontSize: 16,
                            ),
                          ),
                        ),
                        // Streak indicator
                        if (task.currentStreak > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _getStreakColor(task.currentStreak).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _getStreakColor(task.currentStreak),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _getStreakEmoji(task.currentStreak),
                                  style: const TextStyle(fontSize: 12),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${task.currentStreak}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: _getStreakColor(task.currentStreak),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    if (showQuadrantLabel && quadrantName != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.only(right: 4),
                              decoration: BoxDecoration(
                                color: quadrantColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            Flexible(
                              child: Text(
                                quadrantName!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey[600],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _getStreakColor(int streak) {
    if (streak >= 30) return Colors.purple;
    if (streak >= 14) return Colors.orange;
    if (streak >= 7) return Colors.green;
    return Colors.blue;
  }

  String _getStreakEmoji(int streak) {
    if (streak >= 30) return '🏆';
    if (streak >= 14) return '⭐';
    if (streak >= 7) return '💪';
    return '🔥';
  }

  /// Where the options menu opens from the keyboard: under the checkbox.
  Offset _keyboardMenuAnchor(BuildContext context) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return Offset.zero;
    return box.localToGlobal(Offset(60, box.size.height));
  }

  /// Desktop options menu, opened at [globalPosition].
  Future<void> _showOptionsMenu(
    BuildContext context,
    Offset globalPosition,
  ) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final anchor = overlay.globalToLocal(globalPosition);
    final choice = await showMenu<_TaskOption>(
      context: context,
      position: RelativeRect.fromRect(
        anchor & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        const PopupMenuItem(
          value: _TaskOption.edit,
          child: Text('Edit'),
        ),
        if (onSaveAsTemplate != null)
          const PopupMenuItem(
            value: _TaskOption.saveAsTemplate,
            child: Text('Save as Template'),
          ),
        const PopupMenuItem(
          value: _TaskOption.delete,
          child: Text('Delete', style: TextStyle(color: Colors.red)),
        ),
      ],
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case _TaskOption.edit:
        onEdit();
      case _TaskOption.saveAsTemplate:
        onSaveAsTemplate?.call();
      case _TaskOption.delete:
        _confirmDelete(context);
    }
  }

  void _showOptions(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Edit'),
              onTap: () {
                Navigator.pop(context);
                onEdit();
              },
            ),
            if (onSaveAsTemplate != null)
              ListTile(
                leading: const Icon(Icons.library_add),
                title: const Text('Save as Template'),
                onTap: () {
                  Navigator.pop(context);
                  onSaveAsTemplate!();
                },
              ),
            if (task.currentStreak > 0)
              ListTile(
                leading: Icon(
                  Icons.info_outline,
                  color: _getStreakColor(task.currentStreak),
                ),
                title: Text(
                  '${task.currentStreak} ${task.frequency == TaskFrequency.daily ? "day" : "week"} streak!',
                ),
                subtitle: task.completionHistory.isNotEmpty
                    ? Text(
                        'Total completions: ${task.completionHistory.length}',
                        style: TextStyle(color: Colors.grey[600]),
                      )
                    : null,
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text('Delete', style: TextStyle(color: Colors.red)),
              onTap: () {
                Navigator.pop(context);
                _confirmDelete(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(BuildContext context) {
    showDialog(
      context: context,
      // Delete has focus so a new press of Enter or Space confirms. Repeats
      // from a key already held down do not: holding the key that chose
      // Delete in the options menu must not also confirm it.
      builder: (context) => Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false):
              ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.numpadEnter, includeRepeats: false):
              ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space, includeRepeats: false):
              ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.enter): DoNothingIntent(),
          SingleActivator(LogicalKeyboardKey.numpadEnter): DoNothingIntent(),
          SingleActivator(LogicalKeyboardKey.space): DoNothingIntent(),
        },
        child: _buildDeleteDialog(context),
      ),
    );
  }

  Widget _buildDeleteDialog(BuildContext context) {
    return AlertDialog(
      title: const Text('Delete Task?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Are you sure you want to delete "${task.name}"?'),
          if (task.currentStreak > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.orange),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber, color: Colors.orange, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'You have a ${task.currentStreak} ${task.frequency == TaskFrequency.daily ? "day" : "week"} streak!',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.orange,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          // Focused so Enter confirms; Escape still cancels.
          autofocus: true,
          onPressed: () {
            Navigator.pop(context);
            onDelete();
          },
          style: TextButton.styleFrom(foregroundColor: Colors.red),
          child: const Text('Delete'),
        ),
      ],
    );
  }
}
