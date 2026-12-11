import 'package:flutter/material.dart';

/// Makes [child] a button for mouse, keyboard and screen readers without an
/// ink splash. It takes a Tab stop, runs [onTap] on Enter or Space, shows the
/// click cursor, draws [focusDecoration] over the child while keyboard focus
/// is shown, and reports itself as a button.
class FocusableTapTarget extends StatefulWidget {
  const FocusableTapTarget({
    super.key,
    required this.onTap,
    required this.child,
    this.semanticLabel,
    this.focusDecoration,
    this.onLongPress,
    this.onSecondaryTapUp,
    this.shortcuts,
    this.actions,
    this.focusNode,
  });

  final VoidCallback onTap;
  final Widget child;

  /// Replaces the semantics of [child] when given.
  final String? semanticLabel;

  /// Painted over [child] while it shows keyboard focus.
  final Decoration? focusDecoration;

  final GestureLongPressCallback? onLongPress;
  final GestureTapUpCallback? onSecondaryTapUp;

  /// Extra key bindings and their actions, active while this has focus.
  final Map<ShortcutActivator, Intent>? shortcuts;
  final Map<Type, Action<Intent>>? actions;

  final FocusNode? focusNode;

  @override
  State<FocusableTapTarget> createState() => _FocusableTapTargetState();
}

class _FocusableTapTargetState extends State<FocusableTapTarget> {
  bool _showFocus = false;

  void _activate() => widget.onTap();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: widget.semanticLabel,
      onTap: _activate,
      onLongPress: widget.onLongPress,
      child: FocusableActionDetector(
        focusNode: widget.focusNode,
        mouseCursor: SystemMouseCursors.click,
        shortcuts: widget.shortcuts,
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              _activate();
              return null;
            },
          ),
          ...?widget.actions,
        },
        onShowFocusHighlight: (value) {
          if (value != _showFocus) setState(() => _showFocus = value);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: _activate,
          onLongPress: widget.onLongPress,
          onSecondaryTapUp: widget.onSecondaryTapUp,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: _showFocus && widget.focusDecoration != null
                ? widget.focusDecoration!
                : const BoxDecoration(),
            child: ExcludeSemantics(
              excluding: widget.semanticLabel != null,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
