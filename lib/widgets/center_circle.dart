import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'focusable_tap_target.dart';

class CenterCircle extends StatelessWidget {
  final VoidCallback onDailyTap;
  final VoidCallback onWeeklyTap;
  final double dailyCompletionPercentage; // 0.0 to 1.0

  /// Label colour on the white Weekly half. Amber on white is about 1.6:1,
  /// so a dark brown is used to reach well over 4.5:1.
  static final Color weeklyLabelColor = Colors.brown.shade700;

  const CenterCircle({
    super.key,
    required this.onDailyTap,
    required this.onWeeklyTap,
    this.dailyCompletionPercentage = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Size from the shorter side of the space we are given (the SafeArea
        // body on Home), so the circle stays round in short, wide windows.
        final window = MediaQuery.sizeOf(context);
        final width =
            constraints.hasBoundedWidth ? constraints.maxWidth : window.width;
        final height =
            constraints.hasBoundedHeight ? constraints.maxHeight : window.height;
        final size = math.min(width, height) * 0.35;

        return _buildCircle(size);
      },
    );
  }

  Widget _buildCircle(double size) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // Progress ring (outer)
        SizedBox(
          width: size + 16,
          height: size + 16,
          child: CircularProgressIndicator(
            value: dailyCompletionPercentage,
            strokeWidth: 6,
            backgroundColor: Colors.grey[300],
            valueColor: AlwaysStoppedAnimation(
              _getProgressColor(dailyCompletionPercentage),
            ),
          ),
        ),

        // Inner circle with Daily/Weekly split
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 10,
                spreadRadius: 2,
              ),
            ],
          ),
          child: ClipOval(
            child: Column(
              children: [
                // Top half - Daily (black)
                Expanded(
                  child: FocusableTapTarget(
                    onTap: onDailyTap,
                    semanticLabel: dailyCompletionPercentage > 0
                        ? 'Daily tasks, ${(dailyCompletionPercentage * 100).round()}% done'
                        : 'Daily tasks',
                    focusDecoration: BoxDecoration(
                      border: Border.all(color: Colors.amber, width: 3),
                    ),
                    child: Container(
                      color: Colors.black,
                      child: _label(
                        size,
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Daily',
                              style: TextStyle(
                                color: Colors.amber,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (dailyCompletionPercentage > 0)
                              Text(
                                '${(dailyCompletionPercentage * 100).round()}%',
                                style: TextStyle(
                                  color: Colors.amber.withValues(alpha: 0.7),
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Bottom half - Weekly (white)
                Expanded(
                  child: FocusableTapTarget(
                    onTap: onWeeklyTap,
                    semanticLabel: 'Weekly tasks',
                    focusDecoration: BoxDecoration(
                      border: Border.all(color: weeklyLabelColor, width: 3),
                    ),
                    child: Container(
                      color: Colors.white,
                      child: _label(
                        size,
                        Text(
                          'Weekly',
                          style: TextStyle(
                            color: weeklyLabelColor,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Centres [content] in a half and scales it down when it would not fit.
  /// The box is 0.52 x 0.34 of the diameter, which keeps its corners inside
  /// the circle, so large text shrinks instead of overflowing or being clipped.
  Widget _label(double size, Widget content) {
    return Center(
      child: SizedBox(
        width: size * 0.52,
        height: size * 0.34,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: content,
        ),
      ),
    );
  }

  Color _getProgressColor(double percentage) {
    if (percentage >= 0.8) return Colors.green;
    if (percentage >= 0.5) return Colors.amber;
    if (percentage >= 0.2) return Colors.orange;
    return Colors.red;
  }
}
