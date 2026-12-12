import 'package:flutter/material.dart';

import '../models/quadrant.dart';
import 'focusable_tap_target.dart';

class QuadrantTile extends StatelessWidget {
  final Quadrant quadrant;
  final VoidCallback onTap;
  final int taskCount;

  /// Corner of the tile that holds the task-count badge. Home picks a corner
  /// away from the menu button, the add button and the centre circle.
  final Alignment badgeAlignment;

  const QuadrantTile({
    super.key,
    required this.quadrant,
    required this.onTap,
    this.taskCount = 0,
    this.badgeAlignment = Alignment.topLeft,
  });

  @override
  Widget build(BuildContext context) {
    final taskWord = taskCount == 1 ? 'task' : 'tasks';
    return FocusableTapTarget(
      onTap: onTap,
      semanticLabel: taskCount > 0
          ? '${quadrant.name}, $taskCount $taskWord'
          : quadrant.name,
      focusDecoration: BoxDecoration(
        border: Border.all(color: quadrant.textColor, width: 3),
      ),
      child: Container(
        color: quadrant.color,
        child: Stack(
          children: [
            // Quadrant name (centered)
            Center(
              child: Text(
                quadrant.name,
                style: TextStyle(
                  color: quadrant.textColor,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            
            // Task count badge
            if (taskCount > 0)
              Align(
                alignment: badgeAlignment,
                child: Container(
                  margin: const EdgeInsets.all(12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.2),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Text(
                    '$taskCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
