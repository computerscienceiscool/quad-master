import 'package:flutter/material.dart';

/// Centres [child] in the available space, and scrolls instead of
/// overflowing when the space is shorter than the child (small windows,
/// large text, the keyboard open).
class ScrollWhenShort extends StatelessWidget {
  const ScrollWhenShort({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(child: child),
        ),
      ),
    );
  }
}
