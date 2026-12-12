import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/app_state.dart';
import '../models/quadrant.dart';
import '../models/task.dart';
import '../models/task_template.dart';
import '../utils/color_utils.dart';
import '../widgets/task_item.dart';
import '../widgets/add_task_field.dart';
import '../widgets/focusable_tap_target.dart';
import '../widgets/undo_toast.dart';

class PillarScreen extends StatefulWidget {
  final String quadrantId;

  const PillarScreen({super.key, required this.quadrantId});

  @override
  State<PillarScreen> createState() => _PillarScreenState();
}

class _PillarScreenState extends State<PillarScreen> {
  TaskFrequency _currentView = TaskFrequency.daily;

  // Keeps the header's state, such as its open menu, when it moves between
  // its fixed place above the list and the top of the scrolling list.
  final _headerKey = GlobalKey(debugLabel: 'pillar header');

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final quadrant = appState.board?.getQuadrant(widget.quadrantId);

    if (quadrant == null) {
      return const Scaffold(
        body: Center(child: Text('Quadrant not found')),
      );
    }

    final tasks = appState.getTasksForQuadrant(widget.quadrantId, _currentView);
    final templates = appState.getTemplatesForQuadrant(widget.quadrantId, _currentView);
    final viewName = _currentView == TaskFrequency.daily ? 'Daily' : 'Weekly';
    final otherView = _currentView == TaskFrequency.daily ? 'Weekly' : 'Daily';
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    // The footer is darker than the header, so pick its text colour for
    // the colour it actually paints.
    final footerColor = Color.lerp(quadrant.color, Colors.black, 0.2)!;
    final footerTextColor = ColorUtils.getContrastingTextColor(footerColor);

    final undoTask = appState.lastCompletedTask;
    final toast = undoTask == null
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: UndoToast(
              taskName: undoTask.name,
              onUndo: () => appState.undoComplete(),
            ),
          );

    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (context, constraints) => _buildHeaderAndList(
                      appState,
                      quadrant,
                      tasks,
                      templates,
                      viewName,
                      headerScrolls: constraints.maxHeight <
                          _minFixedHeaderHeight(context),
                    ),
                  ),
                ),
                // With the keyboard up there is little height to spare, so
                // the undo toast floats just above the add bar instead of
                // taking that height from the list.
                if (toast != null && keyboardOpen)
                  Positioned(left: 0, right: 0, bottom: 0, child: toast),
              ],
            ),
          ),

          // Otherwise the undo toast sits in the column, so it never covers
          // the add bar or the last rows, whatever the bottom inset.
          if (toast != null && !keyboardOpen) toast,

          // Add task field. Keyed so it keeps its text and focus while
          // the rows around it come and go.
          AddTaskField(
            key: const ValueKey('add-task-field'),
            onAdd: (name) => appState.addTask(
              widget.quadrantId,
              name,
              _currentView,
            ),
            onTemplateTap: templates.isNotEmpty
                ? () => _showTemplates(appState, templates)
                : null,
          ),

          // Footer toggle, hidden while the keyboard is up so the list
          // keeps some room.
          if (!keyboardOpen)
            FocusableTapTarget(
              onTap: () => setState(() {
                _currentView = _currentView == TaskFrequency.daily
                    ? TaskFrequency.weekly
                    : TaskFrequency.daily;
              }),
              focusDecoration: BoxDecoration(
                border: Border.all(color: footerTextColor, width: 2),
              ),
              child: Container(
                color: footerColor,
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(context).padding.bottom + 12,
                  top: 12,
                  left: 16,
                  right: 16,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        '$otherView ${quadrant.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: footerTextColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.swap_horiz,
                      color: footerTextColor,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Height below which the header scrolls with the list: the header with up
  /// to two lines of title, plus room for about two task rows.
  double _minFixedHeaderHeight(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final header = MediaQuery.paddingOf(context).top +
        24 +
        math.max(48.0, textScaler.scale(20) * 2.4);
    return header + textScaler.scale(120);
  }

  /// The header and the task list. The header normally stays put above the
  /// list. When [headerScrolls], because the space is too short (phone
  /// landscape with the keyboard up or the undo toast showing, or a very
  /// short window), it becomes the top of the list and scrolls with it.
  ///
  /// The list is the same scroll view either way and the header keeps its
  /// state through [_headerKey], so crossing that point keeps the scroll
  /// position, the rows and any menu or sheet opened from them.
  Widget _buildHeaderAndList(
    AppState appState,
    Quadrant quadrant,
    List<Task> tasks,
    List<TaskTemplate> templates,
    String viewName, {
    required bool headerScrolls,
  }) {
    final header = KeyedSubtree(
      key: _headerKey,
      child: _buildHeader(appState, quadrant, viewName, templates),
    );

    return Column(
      children: [
        if (!headerScrolls) header,
        Expanded(
          key: const ValueKey('task-list'),
          child: CustomScrollView(
            slivers: [
              if (headerScrolls) SliverToBoxAdapter(child: header),
              if (tasks.isEmpty)
                // Centred in the space left, and scrolls when that is
                // shorter than the empty state.
                SliverFillRemaining(
                  key: const ValueKey('empty-state'),
                  hasScrollBody: false,
                  child: Center(
                    child: _buildEmptyState(
                      appState,
                      quadrant,
                      viewName,
                      templates,
                    ),
                  ),
                )
              else
                SliverPadding(
                  key: const ValueKey('task-rows'),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (_, index) =>
                          _buildTaskItem(appState, quadrant, tasks[index]),
                      childCount: tasks.length,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(
    AppState appState,
    Quadrant quadrant,
    String viewName,
    List<TaskTemplate> templates,
  ) {
    return Container(
      color: quadrant.color,
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 8,
        bottom: 16,
        left: 16,
        right: 16,
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(Icons.arrow_back, color: quadrant.textColor),
            onPressed: () {
              appState.clearUndoState();
              Navigator.pop(context);
            },
          ),
          Expanded(
            child: Text(
              '${quadrant.name} $viewName Tasks',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: quadrant.textColor,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: quadrant.textColor),
            onSelected: (value) {
              if (value == 'share') {
                _shareList(appState);
              } else if (value == 'templates') {
                _showTemplates(appState, templates);
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'templates',
                child: Row(
                  children: [
                    Icon(Icons.library_books),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Add from template',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'share',
                child: Row(
                  children: [
                    Icon(Icons.share),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Share list',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    AppState appState,
    Quadrant quadrant,
    String viewName,
    List<TaskTemplate> templates,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.check_circle_outline,
            size: 64,
            color: quadrant.color.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 16),
          Text(
            'No $viewName tasks yet',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w500,
              color: Colors.grey[700],
            ),
          ),
          const SizedBox(height: 8),
          if (templates.isNotEmpty)
            TextButton.icon(
              onPressed: () => _showTemplates(appState, templates),
              icon: const Icon(Icons.library_books),
              label: const Text('Add from template'),
            )
          else
            Text(
              'Tap "add new" below to get started',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.grey[500],
              ),
            ),
        ],
      ),
    );
  }

  // Dialogs, sheets and snack bars open from the screen's own context, which
  // lasts as long as the screen. A row's context can end while its options
  // sheet or menu is still open.
  Widget _buildTaskItem(AppState appState, Quadrant quadrant, Task task) {
    return TaskItem(
      task: task,
      quadrantColor: quadrant.color,
      onComplete: () => appState.completeTask(task.id),
      onEdit: () => _editTask(appState, task),
      onDelete: () => appState.deleteTask(task.id),
      onSaveAsTemplate: () => _saveAsTemplate(appState, task),
    );
  }

  void _showTemplates(AppState appState, List<TaskTemplate> templates) {
    if (!mounted) return;
    if (templates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No templates yet. Create one from Settings > Templates'),
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Add from Template',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const Divider(height: 1),
            // The sheet is capped at part of the screen height, so the
            // templates scroll once there are more than fit.
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final template in templates)
                    ListTile(
                      leading: const Icon(Icons.library_books),
                      title: Text(template.name),
                      onTap: () {
                        appState.addTaskFromTemplate(template.id);
                        Navigator.pop(sheetContext);
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Added "${template.name}"'),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _shareList(AppState appState) {
    final text = appState.getShareableText(widget.quadrantId, _currentView);
    Share.share(text);
  }

  void _editTask(AppState appState, Task task) {
    if (!mounted) return;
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

  void _saveAsTemplate(AppState appState, Task task) {
    appState.saveTaskAsTemplate(task.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('"${task.name}" saved as template'),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}
